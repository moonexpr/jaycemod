-- base_nextbot2's locomotion model: a hard landing slows a body to IMPACT_SPEED while it
-- recovers, its gait given back after.
local T = dofile ("tests/harness.lua")
-- base_nextbot2's locomotion model (locomotion/sv_model.lua), whose rules these are
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

T.defined (Locomotion.IMPACT_RECOVERY, "IMPACT_RECOVERY")

T.test ("a body slowed by an impact is 100 units a second, a player's walk after a fall", function ()
	T.eq (Locomotion.IMPACT_SPEED, 100)
end)

T.test ("no impact leaves its gait alone", function ()
	T.eq (Locomotion.Recovering (250, 10, nil), 250)
end)

T.test ("while it recovers a body is held to IMPACT_SPEED", function ()
	T.eq (Locomotion.Recovering (500, 10, 10.1), Locomotion.IMPACT_SPEED)
end)

T.test ("a gait already slower than that stays as it is", function ()
	T.eq (Locomotion.Recovering (Locomotion.IMPACT_SPEED - 20, 10, 10.1), Locomotion.IMPACT_SPEED - 20)
end)

T.test ("recovered, it has its gait back", function ()
	T.eq (Locomotion.Recovering (500, 10.1, 10.1), 500)
	T.eq (Locomotion.Recovering (500, 11, 10.1),   500)
end)

-- Its fall is the locomotion's own to notice: the fastest it fell since it left the ground, and
-- the speed it lands at once it is on it again. No class tells a bot that it fell.
T.test ("a fall keeps the fastest it fell, and lands at that speed", function ()
	local fall, impact = Locomotion.Fall (0, false, 120)
	T.eq (fall,   120, "falling")
	T.eq (impact, nil, "not landed")
	fall, impact = Locomotion.Fall (fall, false, 400)
	T.eq (fall, 400, "faster")
	fall, impact = Locomotion.Fall (fall, false, 250)
	T.eq (fall, 400, "the fastest kept, slowed by a rope or not")
	fall, impact = Locomotion.Fall (fall, true, 0)
	T.eq (fall,   0,   "landed: its fall begins again")
	T.eq (impact, 400, "at the fastest it fell")
end)

T.test ("standing, or rising, is no fall and no landing", function ()
	local fall, impact = Locomotion.Fall (0, true, 0)
	T.eq (fall,   0,   "on the ground")
	T.eq (impact, nil, "nothing landed")
	fall, impact = Locomotion.Fall (0, false, -300)
	T.eq (fall, 0, "going up is no fall")
end)

T.test ("a landing is hard from the speed a player's view is punched at", function ()
	local Noise = nextbot2.body.noise
	T.eq (Locomotion.LandsHard (Noise.HARD_LANDING_SPEED),     true,  "at it")
	T.eq (Locomotion.LandsHard (Noise.HARD_LANDING_SPEED - 1), false, "under it")
end)

T.finish ()
