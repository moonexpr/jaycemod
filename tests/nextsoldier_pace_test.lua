-- nextsoldier.behavior.pace: how fast a member's legs move it, STOP, WALK or RUN, from what it
-- is exposed to and how its group moves, as L4D2's survivors pace themselves (SurvivorBot::GetPace):
-- told to hurry it runs; moving against its view it walks; a leader exposed to much ground walks;
-- a buddy strayed past the danger range makes it run, one running for longer than its reaction
-- makes it run, one sneaking makes it walk.
local T = dofile ("tests/harness.lua")
local Pace = nextsoldier.behavior.pace
local PACE = Pace.PACE

local function Situation (fields)
	local situation = { hurry = false, movingBackward = false, leading = false, exposedArea = 0, reaction = 0.3 }
	for key, value in pairs (fields or {}) do situation [key] = value end
	return situation
end

T.test ("the tuning is defined", function ()
	for _, name in ipairs ({ "EXPOSURE_WALK", "SEPARATION_RANGE", "SEPARATION_DANGER" }) do T.defined (Pace [name], name) end
	T.eq (PACE.STOP < PACE.WALK and PACE.WALK < PACE.RUN, true, "a faster pace is a greater number")
end)

T.test ("at ease a member runs", function ()
	T.eq (Pace.Choose (Situation ()), PACE.RUN)
end)

T.test ("told to hurry it runs whatever else holds", function ()
	T.eq (Pace.Choose (Situation ({ hurry = true, movingBackward = true, buddySneaking = true, buddyRange = 50 })), PACE.RUN)
end)

T.test ("moving against its view it walks", function ()
	T.eq (Pace.Choose (Situation ({ movingBackward = true })), PACE.WALK)
end)

T.test ("a leader exposed to much ground walks; a follower exposed to as much does not", function ()
	T.eq (Pace.Choose (Situation ({ leading = true, exposedArea = Pace.EXPOSURE_WALK + 1 })), PACE.WALK)
	T.eq (Pace.Choose (Situation ({ leading = true, exposedArea = Pace.EXPOSURE_WALK })), PACE.RUN, "at the threshold it still runs")
	T.eq (Pace.Choose (Situation ({ leading = false, exposedArea = Pace.EXPOSURE_WALK * 10 })), PACE.RUN)
end)

T.test ("a buddy strayed past the danger range makes it run, even while it would walk", function ()
	T.eq (Pace.Choose (Situation ({ movingBackward = true, buddyRange = Pace.SEPARATION_DANGER + 1 })), PACE.RUN)
end)

T.test ("a buddy close by running for longer than its reaction makes it run", function ()
	local close = Pace.SEPARATION_RANGE - 1
	T.eq (Pace.Choose (Situation ({ movingBackward = true, buddyRange = close, buddyRunningFor = 0.5 })), PACE.RUN)
	T.eq (Pace.Choose (Situation ({ movingBackward = true, buddyRange = close, buddyRunningFor = 0.2 })), PACE.WALK, "not yet noticed")
end)

T.test ("a buddy close by sneaking makes it walk", function ()
	T.eq (Pace.Choose (Situation ({ buddyRange = Pace.SEPARATION_RANGE - 1, buddySneaking = true })), PACE.WALK)
	T.eq (Pace.Choose (Situation ({ buddyRange = Pace.SEPARATION_RANGE + 1, buddySneaking = true })), PACE.RUN, "too far off to follow its lead")
end)

T.test ("a pace is a gait for the legs", function ()
	local GAIT = nextsoldier.behavior.gib_behaviors.GAIT
	T.eq (Pace.GaitOf (PACE.RUN),  GAIT.RUN)
	T.eq (Pace.GaitOf (PACE.WALK), GAIT.WALK)
	T.eq (Pace.GaitOf (PACE.STOP), GAIT.REST)
end)

T.finish ()
