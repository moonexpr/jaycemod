-- Areas grown out to the walls the generator stopped short of. GMod's generator samples the
-- floor every 25 units and ends an area where a sample fails, so an area often stops a step or
-- more before the wall or pillar it runs along, and beside a pillar it can leave no floor at
-- all, the only way past over the pillar's top (dev_nb2_lake's case_corners). A flat area's
-- side grows a STEP at a time, up to MAX_GROW, into floor no area at a walkable height covers,
-- while a walker stands all over the strip (the caller's traces say); it stops at another
-- area's edge, and is then linked to it.
--
-- PlanNotches(areas, clear) -> { { id, lo, hi, z, links (ids it now touches, not linked before) } },
--   one for each area grown, sides in the order north, east, south, west, areas in order: an
--   area sees what those before it grew into. An area is { id, lo, hi, z = { nw, ne, se, sw },
--   links? (ids) }; clear(lo, hi, z) -> whether a walker stands all over the box at height z.
local abs, ipairs, max, min = math.abs, ipairs, math.max, math.min
module ("navgenplus.notches")

STEP = 25 -- GenerationStepSize: the generator's sample spacing
MAX_GROW = 100 -- how far a side grows at most: four samples
STEP_HEIGHT = 18 -- an area this far above or below another, or nearer, is on its floor
FLAT = 1 -- corners this close in height are a flat area
TOUCH = 0.5 -- edges this close are one

-- the sides: the axis across them, and which way is out
local SIDES = { { axis = "y", out = -1 }, { axis = "x", out = 1 }, { axis = "y", out = 1 }, { axis = "x", out = -1 } }
local OTHER = { x = "y", y = "x" }

local function Height (area) return area.z.nw end

local function Flat (area)
	local z = area.z
	return max (z.nw, z.ne, z.se, z.sw) - min (z.nw, z.ne, z.se, z.sw) <= FLAT
end

local function Overlap (alo, ahi, blo, bhi) return min (ahi, bhi) - max (alo, blo) end

-- How deep the strip off a side may go, up to depth, before an area on this floor: 0 when one
-- covers its start.
local function Room (area, side, depth, areas)
	local axis, across, z = side.axis, OTHER [side.axis], Height (area)
	local edge = side.out > 0 and area.hi [axis] or area.lo [axis]
	for _, other in ipairs (areas) do
		if other ~= area and abs (Height (other) - z) <= STEP_HEIGHT
			and Overlap (area.lo [across], area.hi [across], other.lo [across], other.hi [across]) > 0 then
			local gap = side.out > 0 and other.lo [axis] - edge or edge - other.hi [axis]
			local beyond = side.out > 0 and other.hi [axis] > edge + TOUCH or other.lo [axis] < edge - TOUCH
			if beyond and gap < depth then depth = max (gap, 0) end
		end
	end
	return depth
end

local function Strip (area, side, depth)
	local axis = side.axis
	local lo, hi = { x = area.lo.x, y = area.lo.y }, { x = area.hi.x, y = area.hi.y }
	if side.out > 0 then lo [axis], hi [axis] = hi [axis], hi [axis] + depth
	else lo [axis], hi [axis] = lo [axis] - depth, lo [axis] end
	return lo, hi
end

local function Touches (a, b)
	if abs (Height (a) - Height (b)) > STEP_HEIGHT then return false end
	for _, axis in ipairs ({ "x", "y" }) do
		local across = OTHER [axis]
		if (abs (a.hi [axis] - b.lo [axis]) <= TOUCH or abs (b.hi [axis] - a.lo [axis]) <= TOUCH)
			and Overlap (a.lo [across], a.hi [across], b.lo [across], b.hi [across]) > TOUCH then
			return true
		end
	end
	return false
end

function PlanNotches (areas, clear)
	-- worked on copies, so an area sees what those before it grew into
	local work = {}
	for i, area in ipairs (areas) do
		work [i] =
		{
			id = area.id, z = area.z, links = area.links or {}, source = area,
			lo = { x = area.lo.x, y = area.lo.y }, hi = { x = area.hi.x, y = area.hi.y }
		}
	end
	local grown = {}
	for _, area in ipairs (work) do
		if Flat (area) then
			for _, side in ipairs (SIDES) do
				local total = 0
				while total < MAX_GROW do
					local depth = Room (area, side, min (STEP, MAX_GROW - total), work)
					if depth <= 0 then break end
					local lo, hi = Strip (area, side, depth)
					if not clear (lo, hi, Height (area)) then break end
					area.lo, area.hi = { x = min (area.lo.x, lo.x), y = min (area.lo.y, lo.y) },
					{ x = max (area.hi.x, hi.x), y = max (area.hi.y, hi.y) }
					total = total + depth
					grown [area] = true
				end
			end
		end
	end
	local plan = {}
	for _, area in ipairs (work) do
		if grown [area] then
			local linked, links = {}, {}
			for _, id in ipairs (area.links) do linked [id] = true end
			for _, other in ipairs (work) do
				if other ~= area and not linked [other.id] and Touches (area, other) then links [#links + 1] = other.id end
			end
			plan [#plan + 1] = { id = area.id, lo = area.lo, hi = area.hi, z = area.z, links = links }
		end
	end
	return plan
end
