-- base_nextbot2's ladder climb (locomotion/sv_ladder.lua): its curve along the ladder's points and
-- how long it takes at a player's ladder speed. On a server math.curve is its native twin, a
-- userdata that takes no new fields, so the duration comes back beside the curve, not on it.
local T = dofile ("tests/harness.lua")

local Ladder = dofile (T.File ("entities/base_nextbot2/locomotion/sv_ladder.lua"))

local function Point (x, y, z) return { x = x, y = y, z = z } end

T.test ("a climb is a curve along the points and its duration at the ladder's speed", function ()
	local points = { Point (0, 0, 0), Point (0, 0, 150), Point (0, 30, 150) }
	local climb, duration = Ladder.Climb (points)
	T.eq (duration, 180 / Ladder.SPEED, "its length over the speed")
	local top = climb:At (1)
	T.eq (top.y,          30,  "it ends at the last point")
	T.eq (top.z,          150, "on the lip")
	T.eq (climb:At (0).z, 0,   "it starts at the first")
end)

T.finish ()
