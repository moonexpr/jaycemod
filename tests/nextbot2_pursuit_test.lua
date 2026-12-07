-- nextbot2.extensions.pursuit: what becomes of a walker's path (Decide) once a search for its
-- goal found no way. A route the parts' check breaks is such a search (Model.Checked answers no
-- path, and sv_locomotion's Plan starts the FAIL wait): the goal is held, not searched again
-- every tick, until the wait is out or the goal moves away.
local T = dofile ("tests/harness.lua")
local Pursuit = nextbot2.extensions.pursuit

local function Failed (fields)
	local path = { valid = false, mode = nil, moved = 0, distance = 1000, age = math.huge, failing = true }
	for key, value in pairs (fields or {}) do path [key] = value end
	return path
end

T.test ("a goal no search reached is held while its wait lasts, not planned again", function ()
	for _, name in ipairs ({ "follow", "chase", "precise" }) do
		T.eq (Pursuit.Decide (Pursuit.Mode (name), Failed ()), "keep", name)
	end
end)

T.test ("a goal no search reached is planned again once its wait is out", function ()
	T.eq (Pursuit.Decide (Pursuit.Mode ("follow"), Failed ({ failing = false })), "plan")
end)

T.test ("a goal no search reached is planned again at once when it moves away", function ()
	local mode = Pursuit.Mode ("follow")
	local away = math.max (mode.repathDistance, mode.repathShare * 1000) + 1
	T.eq (Pursuit.Decide (mode, Failed ({ moved = away })), "plan")
	T.eq (Pursuit.Decide (mode, Failed ({ moved = away - 2 })), "keep", "just short of away")
end)

T.test ("the wait grows with the goal's distance and is capped", function ()
	T.eq (Pursuit.FailWait (100) < Pursuit.FailWait (200), true)
	T.eq (Pursuit.FailWait (1e9),                          Pursuit.FAIL_WAIT_MAX)
	T.eq (Pursuit.FailWait (1000) > 0, true, "a goal a search refuses waits, however near")
end)

T.finish ()
