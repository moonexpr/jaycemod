-- The map's ladders as nav ladders. GMod's generator builds none: they are read off the map's
-- ladder entities (func_ladder, func_useableladder and info_ladder from the map file's entity
-- lump, with info_ladder_dismount saying which way each faces; func_simpleladder, which GMod
-- spawns but its generator builds nothing of, off the live entities), created over the mesh
-- and connected to the areas at their feet and tops, as Valve's CNavMesh::BuildLadders does,
-- then saved. GMod's generator changes level once it has saved the mesh, so a run's work after
-- it is lost: the ladders the mesh lacks are built again as it loads (Build).
--   Marks() -> the map's ladders: { top, bottom, width?, direction?, id }s (direction nil: no
--     cardinal facing found; a func_simpleladder with no side has top nil)
--   Create(ladders) -> created, skipped: each made a nav ladder, connected, the mesh saved when
--     any was
--   Build() -> the ladders the mesh lacks (none at their feet) built; how many
--   Reconnect() -> each ladder listed by the areas at its ends, where one lists it nowhere (its
--     foot's ladders up, its top's down, as Valve's CNavArea::ConnectTo lists a ladder): a
--     search takes a ladder only from an area that lists it. How many ends were listed; the mesh
--     saved where any was
--   Rebuild(say) -> every nav ladder removed and the map's built again over the mesh as it
--     stands, its areas kept and the map not reset; saved, as a generation saves them. A
--     ladder removed does not go at once, its areas holding it till then, so the new ones wait
--   REBUILD_TIMER
local Host = navgenplus.host
local Walker = navgenplus.mesh.walker
local abs, huge, max, min, sqrt = math.abs, math.huge, math.max, math.min, math.sqrt
local format, match, lower = string.format, string.match, string.lower

local Ladders = {}
navgenplus.mesh.ladders = Ladders

Ladders.REBUILD_TIMER = "navgenplus_ladders"

local LADDER_CLASSES = { func_ladder = true, func_useableladder = true, info_ladder = true }
local SIMPLE_LADDER = "func_simpleladder"
local LADDER_WIDTH = 32
local LADDER_TOP_ADJUST = 128
local LADDER_DISMOUNT_REACH = 128
local LADDER_AREA_REACH = 128
-- How far off a ladder's brush its wall is looked for (GenerationStepSize).
local LADDER_WALL_STEP = 25
-- How far over its wall a ladder's upper floor is looked for.
local LADDER_OVER = 32
-- How far down a hanging ladder's floor is looked for.
local FLOOR_DEPTH = 1000
-- A ladder's foot this near a func_simpleladder's (across the ground, and in height) is its.
local SAME_FOOT = 32

local function ParseVector (value)
	local x, y, z = match (value or "", "^%s*(%S+)%s+(%S+)%s+(%S+)%s*$")
	x, y, z = tonumber (x), tonumber (y), tonumber (z)
	if not x or not y or not z or x ~= x or y ~= y or z ~= z
		or abs (x) == huge or abs (y) == huge or abs (z) == huge then
		return nil
	end
	return Vector (x, y, z)
end

local function Cardinal (vector)
	if not vector then return nil end
	if abs (vector.x) >= abs (vector.y) and abs (vector.x) > 0 then
		return Vector (vector.x > 0 and 1 or -1, 0, 0)
	elseif abs (vector.y) > 0 then
		return Vector (0, vector.y > 0 and 1 or -1, 0)
	end
	return nil
end

local function ParseBounds (values)
	local function Coordinate (key)
		local value = tonumber (values [key])
		if not value or value ~= value or abs (value) == huge then return nil end
		return value
	end
	local minX, minY, minZ = Coordinate ("mins.x"), Coordinate ("mins.y"), Coordinate ("mins.z")
	local maxX, maxY, maxZ = Coordinate ("maxs.x"), Coordinate ("maxs.y"), Coordinate ("maxs.z")
	if not (minX and minY and minZ and maxX and maxY and maxZ) then return nil end
	local mins, maxs = Vector (minX, minY, minZ), Vector (maxX, maxY, maxZ)
	if mins.x > maxs.x or mins.y > maxs.y or mins.z >= maxs.z then return nil end
	return mins, maxs
end

local function BoundsDistance (pos, mins, maxs)
	local x = max (mins.x - pos.x, 0, pos.x - maxs.x)
	local y = max (mins.y - pos.y, 0, pos.y - maxs.y)
	local z = max (mins.z - pos.z, 0, pos.z - maxs.z)
	return sqrt (x * x + y * y + z * z)
end

local function BoundsDirection (mins, maxs, dismounts)
	local xSize, ySize = maxs.x - mins.x, maxs.y - mins.y
	local axis = xSize <= ySize and "x" or "y"
	local center = (mins [axis] + maxs [axis]) / 2
	local nearest, nearestDistance
	for _, pos in ipairs (dismounts) do
		local distance = BoundsDistance (pos, mins, maxs)
		if not nearestDistance or distance < nearestDistance then
			nearest, nearestDistance = pos, distance
		end
	end
	if not nearest or nearestDistance > LADDER_DISMOUNT_REACH then return nil end
	local offset = nearest [axis] - center
	if offset == 0 then return nil end
	if axis == "x" then return Vector (offset > 0 and 1 or -1, 0, 0) end
	return Vector (0, offset > 0 and 1 or -1, 0)
end

-- A ladder's facing with no dismount beside it (any plain CS map), as
-- CNavMesh::BuildLadders finds it: a line up each side of the brush, one step
-- off and clear of the floor and ceiling. The side that hits is its wall, and
-- it faces the other; both or neither says nothing.
local function WallFacing (mins, maxs)
	local axis = maxs.x - mins.x <= maxs.y - mins.y and "x" or "y"
	local center = Vector ((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, 0)
	local function Walled (sign)
		local from, to = Vector (center.x, center.y, mins.z + LADDER_WALL_STEP / 2), Vector (center.x, center.y, maxs.z - LADDER_WALL_STEP / 2)
		from [axis], to [axis] = center [axis] + sign * LADDER_WALL_STEP, center [axis] + sign * LADDER_WALL_STEP
		local trace = util.TraceLine ({ start = from, endpos = to, mask = MASK_NPCSOLID_BRUSHONLY })
		return trace.Hit or trace.StartSolid
	end
	local plus, minus = Walled (1), Walled (-1)
	if plus == minus then return nil end
	local away = plus and -1 or 1
	if axis == "x" then return Vector (away, 0, 0) end
	return Vector (0, away, 0)
end

-- func_simpleladder's Open (1 or -1: the side of its thin axis it is climbed from), read as the
-- map's keyvalues arrive: GMod spawns the class built in, so no Lua entity of the name reads it.
local opens = setmetatable ({}, { __mode = "k" })

hook.Add ("EntityKeyValue", "moonexpr/navgenplus/simpleladder-open", function (ent, key, value)
	if ent:GetClass () ~= SIMPLE_LADDER or lower (key) ~= "open" then return end
	local open = tonumber (value)
	opens [ent] = (open == 1 or open == -1) and open or nil
end)

-- A func_simpleladder as Valve's CNavMesh::BuildLadders makes it: up the face of its volume
-- it is climbed from (its Open, else the side away from its wall), centred across it.
local function SimpleLadder (ent)
	local mins, maxs = ent:WorldSpaceAABB ()
	local axis = maxs.x - mins.x <= maxs.y - mins.y and "x" or "y"
	local across = axis == "x" and "y" or "x"
	local open = opens [ent]
	if not open then
		local facing = WallFacing (mins, maxs)
		open = facing and facing [axis] or nil
	end
	local id = SIMPLE_LADDER .. " " .. ent:MapCreationID ()
	if not open then return { id = id } end
	local function At (z)
		local p = Vector (0, 0, z)
		p [axis], p [across] = open > 0 and maxs [axis] or mins [axis], (mins [across] + maxs [across]) / 2
		return p
	end
	local direction = Vector (0, 0, 0)
	direction [axis] = open
	return { top = At (maxs.z), bottom = At (mins.z), width = maxs [across] - mins [across], direction = direction, id = id }
end

local function SimpleLadders ()
	local ladders = {}
	for _, ent in ipairs (ents.FindByClass (SIMPLE_LADDER)) do ladders [#ladders + 1] = SimpleLadder (ent) end
	return ladders
end

local function BoundedLadder (values, dismounts)
	local mins, maxs = ParseBounds (values)
	if not (mins and maxs) then return nil end
	return
	{
		top = Vector ((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxs.z),
		bottom = Vector ((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, mins.z),
		width = max (maxs.x - mins.x, maxs.y - mins.y),
		direction = BoundsDirection (mins, maxs, dismounts) or WallFacing (mins, maxs),
		mins = mins,
		maxs = maxs,
		id = values.hammerid or values.targetname or values.classname
	}
end

-- Whether a ladder between two points stands within an info_ladder's bounds already read.
local function DuplicatesBounds (top, bottom, ladders)
	local middle = Vector ((top.x + bottom.x) / 2, (top.y + bottom.y) / 2, (top.z + bottom.z) / 2)
	for _, ladder in ipairs (ladders) do
		if ladder.mins then
			local overlap = min (top.z, ladder.maxs.z) - max (bottom.z, ladder.mins.z)
			if overlap > 0 and BoundsDistance (middle, ladder.mins, ladder.maxs) <= LADDER_WIDTH then return true end
		end
	end
	return false
end

local function PointLadder (values, dismounts, ladders)
	local first, second = ParseVector (values.point0), ParseVector (values.point1)
	if not (first and second) or first.z == second.z then return nil end
	local top, bottom = first, second
	if top.z < bottom.z then top, bottom = bottom, top end
	if DuplicatesBounds (top, bottom, ladders) then return nil end
	local midpoint = (top + bottom) / 2
	local nearest, nearestDistance
	for _, pos in ipairs (dismounts) do
		local distance = pos:DistToSqr (midpoint)
		if not nearestDistance or distance < nearestDistance then
			nearest, nearestDistance = pos, distance
		end
	end
	local towardDismount = nearestDistance and nearestDistance <= LADDER_DISMOUNT_REACH * LADDER_DISMOUNT_REACH
		and Cardinal (nearest - midpoint) or nil
	return
	{
		top = top,
		bottom = bottom,
		direction = Cardinal (ParseVector (values.normal)) or towardDismount,
		id = values.hammerid or values.targetname or values.classname
	}
end

function Ladders.Marks ()
	local entities = Host.Current ().MapFile ({ "ENTITIES" }).ENTITIES
	local ladders, dismounts, records = {}, {}, {}
	for _, pairs in ipairs (entities) do
		local values = {}
		for _, pair in ipairs (pairs) do values [pair.key] = pair.value end
		if values.classname == "info_ladder_dismount" then
			local pos = ParseVector (values.origin)
			if pos then dismounts [#dismounts + 1] = pos end
		elseif LADDER_CLASSES [values.classname] then
			records [#records + 1] = values
		end
	end
	for _, values in ipairs (records) do
		if values.classname == "info_ladder" then ladders [#ladders + 1] = BoundedLadder (values, dismounts) end
	end
	for _, values in ipairs (records) do
		if values.classname ~= "info_ladder" then ladders [#ladders + 1] = PointLadder (values, dismounts, ladders) end
	end
	for _, ladder in ipairs (SimpleLadders ()) do ladders [#ladders + 1] = ladder end
	return ladders
end

local function LadderArea (pos)
	local area = navmesh.GetNearestNavArea (pos, true, LADDER_AREA_REACH, false, false)
	if not IsValid (area) or area:GetClosestPointOnArea (pos):DistToSqr (pos) > LADDER_AREA_REACH * LADDER_AREA_REACH then
		return nil
	end
	return area
end

local function TopConnected (native)
	return IsValid (native:GetTopForwardArea ()) or IsValid (native:GetTopLeftArea ())
		or IsValid (native:GetTopRightArea ()) or IsValid (native:GetTopBehindArea ())
end

-- The area a ladder's foot stands on: the nearest below its middle, else, for
-- one hanging over a floor far beneath, the floor under it out from its wall.
local function FootArea (ladder, middle)
	local nearest = LadderArea (ladder.bottom)
	if IsValid (nearest) and nearest:GetCenter ().z < middle then return nearest end
	local out = ladder.direction
	local from = Vector (ladder.bottom.x + out.x * LADDER_OVER, ladder.bottom.y + out.y * LADDER_OVER, ladder.bottom.z)
	local floor = util.TraceLine ({ start = from, endpos = Vector (from.x, from.y, from.z - FLOOR_DEPTH), mask = MASK_NPCSOLID_BRUSHONLY })
	local beneath = LadderArea (floor.HitPos)
	if IsValid (beneath) and beneath:GetCenter ().z < middle then return beneath end
	return nil
end

-- The engine connects a ladder as it creates it, both ways, to the areas it
-- finds; those stand (the area nearest a foot can be a nook no body walks out
-- of), but for a foot above the ladder's middle, the floor over a hanging
-- ladder, which moves to the floor beneath. An end it left gets the nearest
-- area on that side of the middle: the upper floor looked for over the wall,
-- behind the ladder.
local function Connect (native, ladder)
	local middle = (ladder.top.z + ladder.bottom.z) / 2
	local bottom = native:GetBottomArea ()
	if not IsValid (bottom) or bottom:GetCenter ().z >= middle then
		local foot = FootArea (ladder, middle)
		if not foot then return false end
		if IsValid (bottom) then bottom:Disconnect (native) end
		native:ConnectTo (foot)
		foot:ConnectTo (native)
	end
	if not TopConnected (native) then
		local over = ladder.direction
		local top = LadderArea (Vector (ladder.top.x - over.x * LADDER_OVER, ladder.top.y - over.y * LADDER_OVER, ladder.top.z))
		if not IsValid (top) or top == native:GetBottomArea () or top:GetCenter ().z <= middle then return false end
		native:ConnectTo (top)
		top:ConnectTo (native)
	end
	return IsValid (native:GetBottomArea ()) and TopConnected (native)
end

function Ladders.Create (ladders)
	local created, skipped = 0, 0
	for _, ladder in ipairs (ladders) do
		if ladder.direction then
			local native = navmesh.CreateNavLadder (ladder.top, ladder.bottom, ladder.width or LADDER_WIDTH, ladder.direction, LADDER_TOP_ADJUST)
			if not IsValid (native) then
				skipped = skipped + 1
				print ("Navigation mesh: could not create ladder " .. ladder.id)
			elseif Connect (native, ladder) then
				created = created + 1
			else
				skipped = skipped + 1
				native:Remove ()
				print ("Navigation mesh: could not connect ladder " .. ladder.id .. " to nav areas")
			end
		else
			skipped = skipped + 1
			print ("Navigation mesh: ladder " .. ladder.id .. " has no cardinal facing direction")
		end
	end
	if created > 0 then navmesh.Save () end
	return created, skipped
end

-- The mesh's ladders, each once, found from its areas (GMod lists no ladders whole).
local function Existing ()
	local ladders, seen = {}, {}
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		for _, ladder in ipairs (area:GetLadders ()) do
			if not seen [ladder] then
				seen [ladder] = true
				ladders [#ladders + 1] = ladder
			end
		end
	end
	return ladders
end

local function Stands (foot, ladder)
	return abs (foot.x - ladder.bottom.x) <= SAME_FOOT and abs (foot.y - ladder.bottom.y) <= SAME_FOOT
		and abs (foot.z - ladder.bottom.z) <= SAME_FOOT
end

-- The sides of an area a ladder is listed at (CNavLadder's LADDER_UP and LADDER_DOWN), and the
-- ends of a ladder each is listed at.
local LADDER_UP, LADDER_DOWN = 0, 1
local TOP_AREAS = { "GetTopForwardArea", "GetTopLeftArea", "GetTopRightArea", "GetTopBehindArea" }

local function Lists (area, side, ladder)
	for _, listed in ipairs (area:GetLaddersAtSide (side)) do
		if listed:GetID () == ladder:GetID () then return true end
	end
	return false
end

function Ladders.Reconnect ()
	local joined = 0
	for _, ladder in ipairs (Existing ()) do
		local ends = { { ladder:GetBottomArea (), LADDER_UP } }
		for _, name in ipairs (TOP_AREAS) do ends [#ends + 1] = { ladder [name] (ladder), LADDER_DOWN } end
		for _, at in ipairs (ends) do
			local area, side = at [1], at [2]
			if IsValid (area) and not Lists (area, side, ladder) then
				area:ConnectTo (ladder)
				-- the engine picks the side it lists the ladder on: an end it listed on the other
				-- is not joined, and counting it would save the mesh at every load
				if Lists (area, side, ladder) then joined = joined + 1 end
			end
		end
	end
	if joined > 0 then
		navmesh.Save ()
		print (format ("Navigation mesh: %d ladder ends listed by their areas", joined))
	end
	return joined
end

function Ladders.Build ()
	local marks = Ladders.Marks ()
	if #marks == 0 then return 0 end
	local feet, missing = {}, {}
	for i, ladder in ipairs (Existing ()) do feet [i] = ladder:GetBottom () end
	for _, ladder in ipairs (marks) do
		local found = false
		if ladder.bottom then
			for _, foot in ipairs (feet) do
				if Stands (foot, ladder) then
					found = true
					break
				end
			end
		end
		if not found then missing [#missing + 1] = ladder end
	end
	if #missing == 0 then return 0 end
	local created = Ladders.Create (missing)
	print (format ("Navigation mesh: %d of %d missing ladders built", created, #missing))
	return created
end

function Ladders.Rebuild (say)
	for _, ladder in ipairs (Existing ()) do ladder:Remove () end
	timer.Create (Ladders.REBUILD_TIMER, Walker.REMOVED_WAIT, 1, function ()
		local ladders = Ladders.Marks ()
		local created, skipped = Ladders.Create (ladders)
		say ("Navigation mesh: " .. created .. " ladders built, " .. skipped .. " skipped of the map's " .. #ladders)
	end)
end
