-- nextbot2.locomotion.straight_walk: where the floor under a straight walk is looked for, and the
-- computed path that is only the engine's trivial one.
local T = dofile ("tests/harness.lua")
local StraightWalk = nextbot2.locomotion.straight_walk

for _, name in ipairs ({ "RADIUS", "FOOTING_SPACING", "FOOTING_MAX" }) do
	T.test ("the tuning is defined: " .. name, function () T.defined (StraightWalk [name], name) end)
end

local function P (x) return { x = x, y = 0, z = 0 } end

T.test ("the body's own spot and a goal far off are the engine's trivial path, no route", function ()
	local here = P (0)
	T.eq (StraightWalk.Trivial ({ P (0), P (1000) }, here, 256), true, "its start and the goal, straight across the map")
	T.eq (StraightWalk.Trivial ({ P (0), P (200) }, here, 256), false, "a goal near: a straight walk is the route")
	T.eq (StraightWalk.Trivial ({ P (0), P (500), P (1000) }, here, 256), false, "a turn between: a route")
	T.eq (StraightWalk.Trivial ({ P (300), P (1000) }, here, 256), false, "starting at a waypoint, not where it stands")
	T.eq (StraightWalk.Trivial ({ P (0) }, here, 256), false, "already there")
end)

T.test ("the floor is looked for along the line, evenly, the ends left out", function ()
	local from, to = { x = 0, y = 0, z = 0 }, { x = StraightWalk.FOOTING_SPACING * 4, y = 0, z = 40 }
	local points = StraightWalk.Footing (from, to)
	T.eq (#points, 3, "between the ends")
	for i, p in ipairs (points) do
		T.near (p.x, StraightWalk.FOOTING_SPACING * i, 1e-9, "spaced " .. i)
		T.near (p.z, 10 * i,                           1e-9, "at the line's height " .. i)
	end
end)

T.test ("a walk shorter than the spacing looks for no floor between", function ()
	T.eq (#StraightWalk.Footing ({ x = 0, y = 0, z = 0 }, { x = StraightWalk.FOOTING_SPACING / 2, y = 0, z = 0 }), 0, "none")
end)

T.test ("a long walk is looked at no more than FOOTING_MAX times, still evenly", function ()
	local far = { x = StraightWalk.FOOTING_SPACING * StraightWalk.FOOTING_MAX * 3, y = 0, z = 0 }
	local points = StraightWalk.Footing ({ x = 0, y = 0, z = 0 }, far)
	T.eq (#points, StraightWalk.FOOTING_MAX, "capped")
	local step = far.x / (StraightWalk.FOOTING_MAX + 1)
	T.near (points [1].x,       step,         1e-9, "first")
	T.near (points [#points].x, far.x - step, 1e-9, "last")
end)

T.finish ()
