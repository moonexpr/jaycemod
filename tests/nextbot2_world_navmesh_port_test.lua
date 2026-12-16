-- nextbot2.world.navmesh_port: GMod's nav mesh as retreat_search's port, over a fake navmesh.
local T = dofile ("tests/harness.lua")
local NavmeshPort = nextbot2.world.navmesh_port
local RetreatSearch = nextbot2.locomotion.retreat_search

local function Vec (x, y, z) return { x = x, y = y, z = z } end

-- Two areas, 1 at the origin and 2 beside it, each knowing its neighbour.
local areas = {}
local function Area (id, center, adjacent)
	local area = { id = id, center = center, adjacent = adjacent }
	function area:GetID () return self.id end
	function area:GetCenter () return self.center end
	function area:GetAdjacentAreas ()
		local found = {}
		for i, other in ipairs (self.adjacent) do found [i] = areas [other] end
		return found
	end
	function area:GetClosestPointOnArea (p) return Vec (p.x, p.y, self.center.z) end
	return area
end
areas [1] = Area (1, Vec (50, 50, 0), { 2 })
areas [2] = Area (2, Vec (150, 50, 10), { 1 })

local asked = {}
local navmesh = {}
function navmesh.GetNavAreaByID (id) return areas [id] end
function navmesh.GetNearestNavArea (p, _, reach)
	asked [#asked + 1] = { p = p, reach = reach }
	if p.x > 1000 then return nil end
	return p.x < 100 and areas [1] or areas [2]
end

local mesh = NavmeshPort.MeshPort (navmesh, Vec, 200)

T.test ("it answers every method retreat_search's mesh port names", function ()
	for _, method in ipairs (RetreatSearch.MESH) do T.eq (type (mesh [method]), "function", method) end
end)

T.test ("an area under a point is found within the reach given, by id; none off the mesh", function ()
	T.eq (mesh:AreaAt ({ x = 20, y = 20, z = 0 }),   1,   "the first")
	T.eq (mesh:AreaAt ({ x = 120, y = 20, z = 0 }),  2,   "the second")
	T.eq (mesh:AreaAt ({ x = 2000, y = 20, z = 0 }), nil, "off the mesh")
	T.eq (asked [1].reach,                           200, "within the reach given")
	T.eq (asked [1].p.x,                             20,  "as a Vector of the point")
end)

T.test ("neighbours are ids, a centre the area's, the closest point the area's for a point", function ()
	T.eq (table.concat (mesh:Neighbors (1), ","), "2")
	T.eq (mesh:Center (2).z,                      10)
	T.eq (mesh:Closest (2, { x = 5, y = 5, z = 0 }).z, 10, "on the area's floor")
end)

T.finish ()
