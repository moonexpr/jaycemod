-- Whether an agent's hull fits a nav area and crosses a link, traced under a mask and kept for the
-- hull until the mesh changes (Clear): New(entity, mask, traceHull, vector[, climb]) -> a
-- clearance with Area(area) and Link(from, to); FitsLines(lines, mins, maxs, mask, traceHull,
-- vector). A body that climbs (climb, how high) crosses a link over what stands across it no
-- higher than that: an obstacle the mesh was made without, which it climbs as it meets it.
-- A player is measured by its standing hull: its collision bounds follow its posture.
--
-- A verdict costs traces, and a path search that meets areas and links with none has each traced
-- there and then, hundreds in one tick over a mesh not yet measured. So a clearance is warmed
-- before it is searched with: WarmUp(areas, clock, seconds) measures every area of the list and
-- every link to those beside it (GetAdjacentAreas) for as long as `seconds` of `clock` last, at
-- least one a call, and answers whether all are measured (IsWarm() after); WarmNext(areas, clock,
-- seconds) does so for the first clearance made that is not warm, and answers whether none is
-- left. navgenplus.mesh runs it a tick's budget at a time.
local NavGaps = navgenplus.gaps
local band = bit.band
local STATIC_BRUSHES = { func_brush = true, func_wall = true }
local ipairs, setmetatable = ipairs, setmetatable
local ceil, max, sqrt = math.ceil, math.max, math.sqrt
module ("navgenplus.clearance")

-- Source's NAV_MESH_CROUCH: an area a walker must crouch in.
local NAV_MESH_CROUCH = 1

local function MustCrouch (attributes)
	return band (attributes, NAV_MESH_CROUCH) ~= 0
end

local function StaticMap (ent)
	return ent:IsWorld () or STATIC_BRUSHES [ent:GetClass ()] == true
end

-- How thick the sole of a body is measured when finding where it rests.
local SOLE = 1

local function StepMins (mins, maxs, vector)
	local step = NavGaps.STEP_HEIGHT
	local halfHeight = (maxs.z - mins.z) / 2
	if step > halfHeight then step = halfHeight end
	return vector (mins.x, mins.y, mins.z + step)
end

-- A body as the traces measure it. It stands where its box comes to rest, not
-- on the nav mesh's floor: a body wider than a stair's tread, or across a
-- slope, rides on what stands highest under its footprint, feet and head
-- together, as far above the floor as that lifts it (a tank in a gorge: a
-- hundred and more). What it clears is measured above a step, which it steps
-- over.
local Body = {}
Body.__index = Body

local function NewBody (mins, maxs, mask, traceHull, vector)
	return setmetatable (
		{
			mins = StepMins (mins, maxs, vector),
			maxs = maxs,
			soleMins = mins,
			soleMaxs = vector (maxs.x, maxs.y, mins.z + SOLE),
			height = maxs.z - mins.z - SOLE,
			mask = mask,
			traceHull = traceHull,
			vector = vector
		}, Body)
end

function Body:Clear (from, to)
	local trace = self.traceHull (
		{
			start = from,
			endpos = to,
			mins = self.mins,
			maxs = self.maxs,
			mask = self.mask,
			filter = StaticMap
		}
	)
	return not trace.Hit and not trace.StartSolid
end

-- The height the body's sole comes down to at (x, y), dropped from `above` no
-- further than `floor`; nil when solid stands in the way at `above`.
function Body:Rest (x, y, above, floor)
	local trace = self.traceHull (
		{
			start = self.vector (x, y, above),
			endpos = self.vector (x, y, floor),
			mins = self.soleMins,
			maxs = self.soleMaxs,
			mask = self.mask,
			filter = StaticMap
		}
	)
	if trace.StartSolid then return nil end
	return trace.Hit and trace.HitPos.z or floor
end

-- Whether the body stands over this floor, on it or on what lifts it. It starts
-- from a body's height over the floor: a ceiling lower than the body refuses it
-- however it rests.
function Body:Stands (x, y, floor)
	local onFloor = self.vector (x, y, floor + 1)
	if self:Clear (onFloor, onFloor) then return true end
	local rest = self:Rest (x, y, floor + self.height, floor)
	if not rest then return false end
	local standing = self.vector (x, y, rest + 1)
	return self:Clear (standing, standing)
end

-- Whether the body crosses from `start` over a floor at fromZ to `finish` over
-- one at toZ: level at the higher floor, else walked stride by stride, rising
-- no more than a step in each, so a slope carries it up and a crate stops it.
function Body:Crosses (start, finish, fromZ, toZ)
	local vector = self.vector
	local level = max (fromZ, toZ) + 1
	if self:Clear (vector (start.x, start.y, level), vector (finish.x, finish.y, level)) then return true end
	local floor = (fromZ < toZ and fromZ or toZ) - 1
	local z = self:Rest (start.x, start.y, fromZ + self.height, floor)
	if not z then return false end
	local step = NavGaps.STEP_HEIGHT
	local dx, dy = finish.x - start.x, finish.y - start.y
	local strides = max (1, ceil (sqrt (dx * dx + dy * dy) / step))
	local x, y = start.x, start.y
	for i = 1, strides do
		local nextX, nextY = start.x + dx * i / strides, start.y + dy * i / strides
		local nextZ = self:Rest (nextX, nextY, z + step, floor)
		if not nextZ then return false end
		level = max (z, nextZ) + 1
		if not self:Clear (vector (x, y, level), vector (nextX, nextY, level)) then return false end
		x, y, z = nextX, nextY, nextZ
	end
	return true
end

-- Whether the body crosses from `start` to `finish` over what stands between them no higher than
-- `climb` above the higher floor: room to rise there at the start, and clear across at that height.
function Body:CrossesOver (start, finish, fromZ, toZ, climb)
	local vector = self.vector
	local low, high = fromZ + 1, max (fromZ, toZ) + climb + 1
	return self:Clear (vector (start.x, start.y, low), vector (start.x, start.y, high))
		and self:Clear (vector (start.x, start.y, high), vector (finish.x, finish.y, high))
end

function FitsLines (lines, mins, maxs, mask, traceHull, vector)
	local body = NewBody (mins, maxs, mask, traceHull, vector)
	for i = 1, #lines do
		local line = lines [i]
		if body:Crosses (line.start, line.finish, line.start.z, line.finish.z) then return true end
	end
	return false
end

local Clearance = {}
Clearance.__index = Clearance
local clearances = {}

-- A body that crouches (its CrouchHeight) passes a crouch area crouched, as
-- it walks there (OnNavAreaChanged); elsewhere it is measured by its hull. One that climbs
-- (climb, how high; nil: it does not) crosses a link over what stands no higher.
-- The hull a body is measured by: a player's standing one, whatever its posture as it asks (its
-- collision bounds are its ducked hull while it ducks); any other entity's collision bounds.
local function HullOf (entity)
	if entity.GetHull then return entity:GetHull () end
	return entity:GetCollisionBounds ()
end

function New (entity, mask, traceHull, vector, climb)
	local mins, maxs = HullOf (entity)
	local crouchHeight = entity.CrouchHeight
	for _, clearance in ipairs (clearances) do
		local cachedMins, cachedMaxs = clearance.hullMins, clearance.hullMaxs
		if clearance.mask == mask and clearance.crouchHeight == crouchHeight and clearance.climb == climb
			and clearance.traceHull == traceHull and clearance.vector == vector
			and cachedMins.x == mins.x and cachedMins.y == mins.y and cachedMins.z == mins.z
			and cachedMaxs.x == maxs.x and cachedMaxs.y == maxs.y and cachedMaxs.z == maxs.z then
			return clearance
		end
	end
	local crouchMaxs = maxs
	if crouchHeight and crouchHeight < maxs.z then crouchMaxs = vector (maxs.x, maxs.y, crouchHeight) end
	local clearance =
	{
		hullMins = mins,
		hullMaxs = maxs,
		standing = NewBody (mins, maxs, mask, traceHull, vector),
		crouched = NewBody (mins, crouchMaxs, mask, traceHull, vector),
		crouchHeight = crouchHeight,
		climb = climb,
		mask = mask,
		traceHull = traceHull,
		vector = vector,
		areas = {},
		links = {}
	}
	clearance.Area, clearance.Link = Clearance.Area, Clearance.Link
	clearance.WarmUp, clearance.IsWarm = Clearance.WarmUp, Clearance.IsWarm
	clearances [#clearances + 1] = clearance
	return clearance
end

function Clear ()
	clearances = {}
end

-- The first clearance made that is not warm, warmed for `seconds` of `clock` over `areas`:
-- whether none is left to warm.
function WarmNext (areas, clock, seconds)
	for _, clearance in ipairs (clearances) do
		if not clearance:IsWarm () then return clearance:WarmUp (areas, clock, seconds) and false end
	end
	return true
end

function Clearance:IsWarm ()
	return self.warm == true
end

-- Measures the areas of `areas` and each one's links to those beside it, from where the last
-- call left off (from the first, handed another list), until `seconds` of `clock` have gone: at
-- least one measure a call. Whether every one is measured.
function Clearance:WarmUp (areas, clock, seconds)
	if self.warmAreas ~= areas then
		self.warmAreas, self.warmAt, self.warmBeside, self.warmLink = areas, 1, nil, 0
		self.warm = false
	end
	if self.warm then return true end
	local deadline = clock () + seconds
	repeat
		local area = areas [self.warmAt]
		if not area then
			self.warm, self.warmBeside = true, nil
			return true
		end
		local beside = self.warmBeside
		if not beside then
			self:Area (area)
			self.warmBeside, self.warmLink = area:GetAdjacentAreas (), 1
		elseif beside [self.warmLink] then
			self:Link (area, beside [self.warmLink])
			self.warmLink = self.warmLink + 1
		else
			self.warmAt, self.warmBeside = self.warmAt + 1, nil
		end
	until clock () >= deadline
	return false
end

function Clearance:Area (area)
	local id = area:GetID ()
	local known = self.areas [id]
	if known ~= nil then return known end
	local center = area:GetCenter ()
	local body = MustCrouch (area:GetAttributes ()) and self.crouched or self.standing
	local fits = body:Stands (center.x, center.y, area:GetZ (center))
	self.areas [id] = fits
	return fits
end

function Clearance:Link (from, to)
	local fromId, toId = from:GetID (), to:GetID ()
	local links = self.links [fromId]
	if not links then
		links = {}
		self.links [fromId] = links
	end
	local known = links [toId]
	if known ~= nil then return known end

	local side
	for dir = 0, 3 do
		if from:IsConnectedAtSide (to, dir) then
			side = dir
			break
		end
	end

	local crouched = MustCrouch (from:GetAttributes ()) or MustCrouch (to:GetAttributes ())
	local body = crouched and self.crouched or self.standing
	local vector, climb = self.vector, self.climb
	local function LineFits (line)
		local start, finish = vector (line.start.x, line.start.y, 0), vector (line.finish.x, line.finish.y, 0)
		local fromZ, toZ = from:GetZ (start), to:GetZ (finish)
		return body:Crosses (start, finish, fromZ, toZ)
			or climb ~= nil and body:CrossesOver (start, finish, fromZ, toZ, climb)
	end

	local fits = false
	if side == nil then
		fits = LineFits (
			{
				start = from:GetClosestPointOnArea (to:GetCenter ()),
				finish = to:GetClosestPointOnArea (from:GetCenter ())
			}
		)
	else
		local extent, other = from:GetExtentInfo (), to:GetExtentInfo ()
		local lines = NavGaps.FitLines (
			{ x = extent.lo.x, y = extent.lo.y },
			{ x = extent.hi.x, y = extent.hi.y },
			side,
			{ x = other.lo.x, y = other.lo.y },
			{ x = other.hi.x, y = other.hi.y },
			0
		)
		for i = 1, #lines do
			if LineFits (lines [i]) then
				fits = true
				break
			end
		end
	end
	links [toId] = fits
	return fits
end
