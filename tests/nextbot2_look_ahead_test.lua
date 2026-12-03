-- base_nextbot2's look-ahead after it sticks (locomotion/sv_model.lua's LooksAhead): an obstacle
-- its nav mesh does not know (an entity enabled after the mesh was made) holds its path up, and
-- a class that climbs (ClimbLedges) then looks ahead for a while for a way over it, as TF2's
-- PathFollower::Climbing looks each update; once the while is over it no longer does, so a bot
-- walking free traces nothing ahead of it.
local T = dofile ("tests/harness.lua")
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

T.test ("the look-ahead lasts a while, defined", function ()
	T.defined (Locomotion.LOOK_AHEAD, "how long it looks ahead once stuck")
	T.eq (Locomotion.LOOK_AHEAD > 0, true, "some while")
end)

T.test ("a class that climbs looks ahead from when it stuck until the while is over", function ()
	local stuckAt = 10
	T.eq (Locomotion.LooksAhead (true, stuckAt, stuckAt),                             true,  "at once")
	T.eq (Locomotion.LooksAhead (true, stuckAt, stuckAt + Locomotion.LOOK_AHEAD / 2), true,  "for a while")
	T.eq (Locomotion.LooksAhead (true, stuckAt, stuckAt + Locomotion.LOOK_AHEAD),     false, "not past it")
end)

T.test ("a class that does not climb, or one never stuck, does not look ahead", function ()
	T.eq (Locomotion.LooksAhead (false, 10, 10), false, "no climbing")
	T.eq (Locomotion.LooksAhead (true, nil, 10), false, "never stuck")
end)

T.finish ()
