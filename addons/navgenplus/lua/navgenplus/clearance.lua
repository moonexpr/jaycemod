-- Whether an agent's hull fits somewhere along an opening between two nav areas, traced under a
-- mask: FitsLines(lines, mins, maxs, mask, traceHull, vector), each line a crossing from `start`
-- to `finish` at the floors' heights. What NavGen+ judges the links it lays and walks by
-- (navgenplus.mesh.walker's BodyFits). A bot's own hull over the whole mesh is measured apart, by
-- what walks it (NextBot2's, in its binary).
local NavGaps = navgenplus.gaps
local STATIC_BRUSHES = { func_brush = true, func_wall = true }
local setmetatable = setmetatable
local ceil, max, sqrt = math.ceil, math.max, math.sqrt
module ("navgenplus.clearance")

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

function FitsLines (lines, mins, maxs, mask, traceHull, vector)
	local body = NewBody (mins, maxs, mask, traceHull, vector)
	for i = 1, #lines do
		local line = lines [i]
		if body:Crosses (line.start, line.finish, line.start.z, line.finish.z) then return true end
	end
	return false
end
