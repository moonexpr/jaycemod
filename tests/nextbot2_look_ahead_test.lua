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

-- Stalled on its path: GMod's IsStuck takes about ten seconds to say so, so a body following its
-- path that makes no headway across the ground (STALL_DISTANCE) for STALL_TIME counts as stuck
-- sooner (sv_model's Progress), and looks ahead from then.
T.test ("a body making no headway on its path for a while stalls; one moving on does not", function ()
	T.defined (Locomotion.STALL_TIME,     "how long without headway")
	T.defined (Locomotion.STALL_DISTANCE, "how far is headway")
	local here, step = { x = 0, y = 0, z = 0 }, Locomotion.STALL_TIME / 4
	local mark, stalled = Locomotion.Progress (nil, here, 10, nil)
	T.eq (stalled, false, "just begun")
	local now = 10
	for _ = 1, 3 do
		now = now + step
		mark, stalled = Locomotion.Progress (mark, { x = 1, y = 0, z = 40 }, now, now - step)
		T.eq (stalled, false, "not yet: rising in place is no headway, but the while is not over")
	end
	now = now + step
	mark, stalled = Locomotion.Progress (mark, here, now, now - step)
	T.eq (stalled, true, "the while is over")
	now = now + step
	local _, again = Locomotion.Progress (mark, here, now, now - step)
	T.eq (again, false, "counted again from when it stalled")
	local moved = { x = Locomotion.STALL_DISTANCE, y = 0, z = 0 }
	local fresh = Locomotion.Progress (nil, here, 10, nil)
	local later, on = Locomotion.Progress (fresh, moved, 10 + Locomotion.STALL_TIME, 10 + Locomotion.STALL_TIME - step)
	T.eq (on,       false,                      "moved on: headway")
	T.eq (later.at, 10 + Locomotion.STALL_TIME, "counted from where it got to")
end)

T.test ("a body not following its path in between (a climb, a taunt) begins counting again", function ()
	local here = { x = 0, y = 0, z = 0 }
	local mark = Locomotion.Progress (nil, here, 10, nil)
	local now = 10 + Locomotion.STALL_TIME * 2
	local _, stalled = Locomotion.Progress (mark, here, now, 10)
	T.eq (stalled, false, "the time it was not following is not counted")
end)

T.finish ()
