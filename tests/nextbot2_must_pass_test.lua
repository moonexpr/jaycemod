-- base_nextbot2's must_pass annotations in its route (addons/nextsoldier/docs/nav-annotations-plan.md):
-- of those binding it and not yet visited, the next its route goes through is the one whose two
-- legs, here to it and it to the goal, cost least; one is visited once the bot stands in its radius.
local T = dofile ("tests/harness.lua")
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

local function Note (x, y, radius) return { pos = { x = x, y = y, z = 0 }, radius = radius or 50 } end

local HERE, GOAL = { x = 0, y = 0, z = 0 }, { x = 1000, y = 0, z = 0 }

T.test ("with none binding it, its route goes straight to its goal", function ()
	T.eq (Locomotion.NextWaypoint ({}, {}, HERE, GOAL), nil, "no waypoint")
end)

T.test ("the next is the one whose two legs cost least, not the nearest", function ()
	local near = Note (100, 400) -- 412 + 985: 1397
	local onway = Note (600, 50) -- 602 + 403: 1005
	T.eq (Locomotion.NextWaypoint ({ near, onway }, {}, HERE, GOAL), onway, "the one on the way")
end)

T.test ("the legs are priced by the cost it is given", function ()
	local a, b = Note (500, 0), Note (100, 0)
	local function Cost (from, to) return (to == b.pos or from == b.pos) and 1 or 1000 end
	T.eq (Locomotion.NextWaypoint ({ a, b }, {}, HERE, GOAL, Cost), b, "the cheaper by the cost given")
end)

T.test ("one is visited once it stands in its radius, and passed by after", function ()
	local first, second = Note (10, 0, 50), Note (500, 0)
	local visited = {}
	T.eq (Locomotion.NextWaypoint ({ first, second }, visited, HERE, GOAL), second, "standing in the first")
	T.eq (visited [first],                                                  true,   "the first visited")
	T.eq (Locomotion.NextWaypoint ({ first, second }, visited, { x = 2000, y = 0, z = 0 }, GOAL), second,
		"the first stays visited when it has left it")
end)

T.test ("with every one visited, its route goes to its goal", function ()
	local only = Note (500, 0)
	local visited = { [only] = true }
	T.eq (Locomotion.NextWaypoint ({ only }, visited, HERE, GOAL), nil, "done")
end)

T.test ("of two costing alike, the earlier", function ()
	local a, b = Note (500, 100), Note (500, -100)
	T.eq (Locomotion.NextWaypoint ({ a, b }, {}, HERE, GOAL), a, "the first given")
end)

T.finish ()
