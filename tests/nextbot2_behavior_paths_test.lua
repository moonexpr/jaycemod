local T = dofile ("tests/harness.lua")

-- The paths a bot follows: its locomotion's, and each action's own kept as self.path, found
-- through the engine's stack, whose frames carry their action's Lua table.
local Action = nextbot2.behavior.action

local function Path (valid) return { IsValid = function () return valid end } end
local function Frame (name, action) return { name = name, depth = 1, started = true, action = action } end

T.test ("the locomotion's path comes first, as the locomotion's", function ()
	local walk = Path (true)
	local paths = Action.Paths ({}, walk)
	T.eq (#paths,          1,            "one path")
	T.eq (paths [1].path,  walk,         "its locomotion's")
	T.eq (paths [1].owner, "locomotion", "named for it")
end)

T.test ("each action's self.path is found, under the action's name", function ()
	local chase, flank = Path (true), Path (true)
	local frames = { Frame ("Monitor", {}), Frame ("Chase", { path = chase }), Frame ("Flank", { path = flank }) }
	local paths = Action.Paths (frames)
	T.eq (#paths,          2,       "the two holding one")
	T.eq (paths [1].owner, "Chase", "outermost first")
	T.eq (paths [2].path,  flank,   "then the next")
end)

T.test ("an engine's PathFollower, a userdata, is a path", function ()
	local follower = newproxy (true)
	getmetatable (follower).__index = { IsValid = function () return true end }
	local paths = Action.Paths ({ Frame ("Walk", { path = follower }) }, follower)
	T.eq (#paths,          1,            "one path")
	T.eq (paths [1].path,  follower,     "the follower")
	T.eq (paths [1].owner, "locomotion", "its locomotion's")
end)

T.test ("an invalid path, or none, is left out", function ()
	local frames = { Frame ("Stale", { path = Path (false) }), Frame ("Native", nil), Frame ("Odd", { path = 7 }) }
	T.eq (#Action.Paths (frames, Path (false)), 0, "nothing to follow")
end)

T.test ("an action holding its locomotion's path is not counted twice", function ()
	local walk = Path (true)
	local paths = Action.Paths ({ Frame ("Travel", { path = walk }) }, walk)
	T.eq (#paths,          1,            "one path")
	T.eq (paths [1].owner, "locomotion", "kept as the locomotion's")
end)

T.test ("frames are not changed", function ()
	local action = { path = Path (true) }
	local frames = { Frame ("Chase", action) }
	Action.Paths (frames)
	T.eq (frames [1].action, action, "the frame keeps its action")
end)

T.finish ()
