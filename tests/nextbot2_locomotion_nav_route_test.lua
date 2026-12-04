-- nextbot2.locomotion.nav_route: a route over a nav mesh for a walker that is not a NextBot (a
-- bot player), its areas found by graph.pathfinder and its points laid where one area meets the
-- next. Over a fake mesh of flat rectangles.
local T = dofile ("tests/harness.lua")
local Route = nextbot2.locomotion.nav_route

-- Flat areas by id: their rectangle, height and neighbours.
local AREAS =
{
	{ lo = { 0, 0 },     hi = { 100, 100 }, z = 0,  links = { 2 } },
	{ lo = { 100, 0 },   hi = { 200, 100 }, z = 0,  links = { 1, 3, 4 } },
	-- a ledge, above a step's reach of area 2
	{ lo = { 200, 0 },   hi = { 300, 100 }, z = 40, links = { 2 } },
	-- a step up from area 2
	{ lo = { 100, 100 }, hi = { 200, 200 }, z = 10, links = { 2 } },
	-- an island, linked to nothing
	{ lo = { 500, 500 }, hi = { 600, 600 }, z = 0,  links = {} }
}

local function Clamp (v, lo, hi) return math.max (lo, math.min (hi, v)) end

local function Mesh (areas)
	local mesh = {}
	function mesh:AreaAt (p)
		for id, area in ipairs (areas) do
			if p.x >= area.lo [1] and p.x <= area.hi [1] and p.y >= area.lo [2] and p.y <= area.hi [2] then return id end
		end
	end
	function mesh:Neighbors (id) return areas [id].links end
	function mesh:Center (id)
		local area = areas [id]
		return { x = (area.lo [1] + area.hi [1]) / 2, y = (area.lo [2] + area.hi [2]) / 2, z = area.z }
	end
	function mesh:Closest (id, p)
		local area = areas [id]
		return { x = Clamp (p.x, area.lo [1], area.hi [1]), y = Clamp (p.y, area.lo [2], area.hi [2]), z = area.z }
	end
	return mesh
end

local LIMITS = { climb = 18, drop = 200 }

T.test ("a route across areas passes where each meets the next and ends at the goal", function ()
	local goal = { x = 150, y = 150, z = 10 }
	local points, areas = Route.Plan (Mesh (AREAS), { x = 50, y = 50, z = 0 }, goal, LIMITS)
	T.eq (table.concat (areas, ","), "1,2,4", "its areas")
	T.eq (points [#points], goal, "its last point the goal")
	local crossed = false
	for _, p in ipairs (points) do
		if p.x == 100 then crossed = true end
	end
	T.eq (crossed, true, "a point where area 1 meets area 2")
	for i = 1, #points - 1 do
		T.eq (points [i].y <= 100, true, "no point cuts the corner off area 2: " .. i)
	end
end)

T.test ("within one area, the route is the goal alone", function ()
	local goal = { x = 80, y = 20, z = 0 }
	local points = Route.Plan (Mesh (AREAS), { x = 10, y = 10, z = 0 }, goal, LIMITS)
	T.eq (#points,     1)
	T.eq (points [1], goal)
end)

T.test ("a rise above the climb at an area's edge has no route", function ()
	T.eq (Route.Plan (Mesh (AREAS), { x = 50, y = 50, z = 0 }, { x = 250, y = 50, z = 40 }, LIMITS), nil, "too high")
	local higher = { climb = 58, drop = 200 }
	T.eq (#Route.Plan (Mesh (AREAS), { x = 50, y = 50, z = 0 }, { x = 250, y = 50, z = 40 }, higher) > 0, true, "climbable")
end)

T.test ("a fall past the drop has no route", function ()
	local low = { climb = 58, drop = 30 }
	T.eq (Route.Plan (Mesh (AREAS), { x = 250, y = 50, z = 40 }, { x = 50, y = 50, z = 0 }, low), nil)
end)

T.test ("nowhere on the mesh, or cut off from it, has no route", function ()
	T.eq (Route.Plan (Mesh (AREAS), { x = 50, y = 50, z = 0 }, { x = 900, y = 900, z = 0 }, LIMITS), nil, "off the mesh")
	T.eq (Route.Plan (Mesh (AREAS), { x = 50, y = 50, z = 0 }, { x = 550, y = 550, z = 0 }, LIMITS), nil, "an island")
end)

T.test ("a mesh lacking a method is refused", function ()
	local mesh = Mesh (AREAS)
	mesh.Closest = nil
	T.eq (pcall (Route.Plan, mesh, { x = 0, y = 0, z = 0 }, { x = 1, y = 1, z = 0 }, LIMITS), false)
end)

T.finish ()
