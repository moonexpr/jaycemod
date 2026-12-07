-- nextbot2.locomotion.retreat_search: L4D2's RetreatPathBuilder over nav_route's mesh port: the
-- reachable area farthest from a threat, within range, never beyond the threat, and the walk
-- there priced by its length, its climbs and how near the threat it passes.
local T = dofile ("tests/harness.lua")
local Retreat = nextbot2.locomotion.retreat_search

T.defined (Retreat.DANGER_RANGE,  "DANGER_RANGE")
T.defined (Retreat.DANGER_WEIGHT, "DANGER_WEIGHT")
T.defined (Retreat.CLIMB_WEIGHT,  "CLIMB_WEIGHT")

-- Flat cells of a 100-unit grid by id: their rectangle, height and neighbours.
local function Cell (i, j, links, z)
	return { lo = { i * 100, j * 100 }, hi = { (i + 1) * 100, (j + 1) * 100 }, z = z or 0, links = links }
end

-- S P R R2 R3 in a row, Q over S and Z over P, and W beside S on the far side from P:
--   Q Z
-- W S P R R2 R3
local S, P, Q, Z, R, R2, R3, W = 1, 2, 3, 4, 5, 6, 7, 8
local function Areas (zOfZ)
	return
	{
		[S]  = Cell (0, 0, { P, Q, W }),
		[P]  = Cell (1, 0, { S, Z, R }),
		[Q]  = Cell (0, 1, { S, Z }),
		[Z]  = Cell (1, 1, { P, Q, R }, zOfZ),
		[R]  = Cell (2, 0, { P, Z, R2 }),
		[R2] = Cell (3, 0, { R, R3 }),
		[R3] = Cell (4, 0, { R2 }),
		[W]  = Cell (-1, 0, { S })
	}
end

local function Clamp (v, lo, hi) return math.max (lo, math.min (hi, v)) end

local function Mesh (areas)
	local mesh = {}
	function mesh:AreaAt (p)
		for id, area in pairs (areas) do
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
local me = { x = 50, y = 50, z = 0 }

local function Walk (areas) return table.concat (areas, ",") end

local function At (p) return p and string.format ("%g %g %g", p.x, p.y, p.z) or "nil" end

T.test ("it retreats to the reachable area farthest from the threat, by the walk that keeps farthest from it", function ()
	local threat = { x = 50, y = -50, z = 0 }
	local point, areas = Retreat.PlanRetreat (Mesh (Areas ()), me, threat, 150, LIMITS)
	T.eq (At (point),   At ({ x = 150, y = 150, z = 0 }), "Z's centre: 224 from the threat, Q 200 and P 141")
	T.eq (Walk (areas), Walk ({ S, Q, Z }),               "round by Q, the way farther from the threat, not by P")
end)

T.test ("it never enters the threat's area nor one beyond the threat, however far from it", function ()
	local threat = { x = 150, y = 50, z = 0 }
	local point, areas = Retreat.PlanRetreat (Mesh (Areas ()), me, threat, 1000, LIMITS)
	T.eq (At (point), At ({ x = -50, y = 50, z = 0 }), "W: R3 lies farther off but beyond the threat, and P is the threat's own")
	T.eq (Walk (areas), Walk ({ S, W }))
end)

T.test ("it keeps within range of where it stands", function ()
	local threat = { x = -50, y = 50, z = 0 }
	local point = Retreat.PlanRetreat (Mesh (Areas ()), me, threat, 120, LIMITS)
	T.eq (At (point), At ({ x = 150, y = 50, z = 0 }), "P, at 100; Z at 141 is out of range")
end)

T.test ("a rise over the climb, or a fall past the drop, is no way out", function ()
	local threat = { x = -50, y = 50, z = 0 }
	local point = Retreat.PlanRetreat (Mesh (Areas (40)), me, threat, 150, LIMITS)
	T.eq (At (point), At ({ x = 150, y = 50, z = 0 }), "P, 200 off: Z, farther, is a ledge")
	local high = { x = 150, y = 150, z = 40 }
	local down = Retreat.PlanRetreat (Mesh (Areas (40)), high, threat, 400, { climb = 18, drop = 30 })
	T.eq (At (down), At (nil), "on the ledge, every way down is too far a fall")
end)

T.test ("off the mesh, or with nowhere to go, there is no retreat", function ()
	local threat = { x = -50, y = 50, z = 0 }
	T.eq (Retreat.PlanRetreat (Mesh (Areas ()), { x = 900, y = 900, z = 0 }, threat, 400, LIMITS), nil, "off the mesh")
	T.eq (Retreat.PlanRetreat (Mesh (Areas ()), me, threat, 10, LIMITS), nil, "nowhere within range")
end)

T.test ("a threat off the mesh still has a far side", function ()
	local threat = { x = -250, y = 50, z = 0 }
	local point = Retreat.PlanRetreat (Mesh (Areas ()), me, threat, 400, LIMITS)
	T.eq (At (point), At ({ x = 450, y = 50, z = 0 }), "R3, farthest; W, nearest the threat, is no area of its")
end)

T.test ("a mesh lacking a method is refused", function ()
	local mesh = Mesh (Areas ())
	mesh.Closest = nil
	T.eq (pcall (Retreat.PlanRetreat, mesh, me, { x = -50, y = 50, z = 0 }, 400, LIMITS), false)
end)

T.finish ()
