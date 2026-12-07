-- Corner heights (navgenplus.corners): the generator raises an area's corner where a seed
-- stood in the air (TF2's spawns, 16 units up), a spike in an otherwise flat floor. A corner
-- off the plane of its other three, where the floor traced under it lies on that plane, goes
-- back down onto the floor; a corner the floor agrees with stays, as does a flight of stairs.
local T = dofile ("tests/harness.lua")
local Corners = navgenplus.corners

local function Area (id, z, attributes)
	return { id = id, lo = { x = 0, y = 0 }, hi = { x = 100, y = 100 }, z = z, attributes = attributes or 0 }
end

-- The floor at every point: flat at 0.
local function Flat () return 0 end

T.test ("a corner raised off a flat floor, the floor flat under it, goes back onto the floor", function ()
	local plan = Corners.PlanCorners ({ Area (7, { nw = 0, ne = 16, se = 0, sw = 0 }) }, Flat)
	T.eq (#plan,         1)
	T.eq (plan [1].id,   7)
	T.eq (plan [1].z.ne, 0)
	T.eq (plan [1].z.nw, 0, "the others kept")
end)

T.test ("a flat area, or a planar slope, is left alone", function ()
	T.eq (#Corners.PlanCorners ({ Area (1, { nw = 0, ne = 0, se = 0, sw = 0 }) }, Flat), 0)
	-- rising 10 toward +x: nw 0, ne 10, se 10, sw 0
	local function Ramp (x) return x / 10 end
	T.eq (#Corners.PlanCorners ({ Area (2, { nw = 0, ne = 10, se = 10, sw = 0 }) }, Ramp), 0)
end)

T.test ("a corner the floor itself rises to stays: the ground is uneven there", function ()
	local function Bump (x, y) return (x > 90 and y < 10) and 16 or 0 end
	T.eq (#Corners.PlanCorners ({ Area (3, { nw = 0, ne = 16, se = 0, sw = 0 }) }, Bump), 0)
end)

T.test ("no floor found under the corner, nothing is changed", function ()
	T.eq (#Corners.PlanCorners ({ Area (4, { nw = 0, ne = 16, se = 0, sw = 0 }) }, function () return nil end), 0)
end)

T.test ("a corner within the tolerance of the plane is no spike", function ()
	T.eq (#Corners.PlanCorners ({ Area (5, { nw = 0, ne = Corners.SPIKE, se = 0, sw = 0 }) }, Flat), 0)
end)

T.test ("a stairs area is a flight, not a spike, and is left alone", function ()
	T.eq (#Corners.PlanCorners ({ Area (6, { nw = 0, ne = 16, se = 0, sw = 0 }, Corners.NAV_MESH_STAIRS) }, Flat), 0)
end)

T.test ("the floor is looked for just inside the corner, from above it", function ()
	local asked = {}
	Corners.PlanCorners ({ Area (8, { nw = 0, ne = 16, se = 0, sw = 0 }) }, function (x, y, z)
		asked [#asked + 1] = { x = x, y = y, z = z }
		return 0
	end)
	-- a spike puts every corner off the others' plane: the floor says which it is, and once the
	-- area is a plane again no more are asked
	T.eq (#asked, 2, "nw, which the floor says is right, then ne")
	local ne = asked [2]
	T.eq (ne.x < 100 and ne.x > 90, true, "inside its high x")
	T.eq (ne.y > 0 and ne.y < 10,   true, "inside its low y")
	T.eq (ne.z,                     16,   "from the corner as it stands")
end)

T.finish ()
