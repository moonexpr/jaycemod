-- Corner heights as the floor says they are. GMod's generator raises an area's corner where a
-- seed stood in the air (TF2's spawns stand 16 units up), a spike in an otherwise flat floor
-- that tilts the area and throws a walker's footing. A corner off the plane of its other three,
-- where the floor traced just inside it lies on that plane, goes back down onto the floor. A
-- corner the floor itself rises to stays (the ground is uneven there), as does a flight of
-- stairs (NAV_MESH_STAIRS: its corners stand on treads).
--
-- PlanCorners(areas, floorAt) -> { { id, z = { nw, ne, se, sw } } }, one for each area with a corner
--   put back. An area is { id, lo, hi, z = { nw, ne, se, sw }, attributes }; nw is its lowest
--   x and y, ne the highest x, sw the highest y, se both. floorAt(x, y, z) -> the floor's height
--   under (x, y), looked for from z, or nil.
local band = bit.band
local abs, ipairs = math.abs, ipairs
module ("navgenplus.corners")

SPIKE = 4 -- a corner this far off the plane of the other three, or nearer, is on it
INSET = 2 -- how far inside a corner its floor is looked for: the corner's edge is a wall's foot
NAV_MESH_STAIRS = 0x1000

local CORNERS = { "nw", "ne", "se", "sw" }
-- each corner's two neighbours and the one across from it: on a plane, a corner's height is
-- its neighbours' less the one across
local NEIGHBOURS = { nw = { "ne", "sw", "se" }, ne = { "nw", "se", "sw" }, se = { "ne", "sw", "nw" }, sw = { "nw", "se", "ne" } }

local function At (area, corner)
	local x = (corner == "nw" or corner == "sw") and area.lo.x + INSET or area.hi.x - INSET
	local y = (corner == "nw" or corner == "ne") and area.lo.y + INSET or area.hi.y - INSET
	return x, y
end

function PlanCorners (areas, floorAt)
	local plan = {}
	for _, area in ipairs (areas) do
		if band (area.attributes or 0, NAV_MESH_STAIRS) == 0 then
			-- one spike puts every corner off the plane of the other three: the floor says which
			-- it is, and the area once a plane again asks no more
			local z, changed = area.z, nil
			for _, corner in ipairs (CORNERS) do
				z = changed or area.z
				local n = NEIGHBOURS [corner]
				local onPlane = z [n [1]] + z [n [2]] - z [n [3]]
				if abs (z [corner] - onPlane) > SPIKE then
					local x, y = At (area, corner)
					local floor = floorAt (x, y, z [corner])
					if floor and abs (floor - onPlane) <= SPIKE then
						changed = changed or { nw = z.nw, ne = z.ne, se = z.se, sw = z.sw }
						changed [corner] = floor
					end
				end
			end
			if changed then plan [#plan + 1] = { id = area.id, z = changed } end
		end
	end
	return plan
end
