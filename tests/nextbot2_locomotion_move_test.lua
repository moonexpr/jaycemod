-- nextbot2.locomotion.move: the move a behaviour asks its locomotion for, and the events that
-- settle it (OnMoveToSuccess, OnMoveToFailure), each carrying the move it settles.
local T = dofile ("tests/harness.lua")
local Move = nextbot2.locomotion.move

-- a mover whose events are kept in order, as { name, move, reason }
-- a mover whose body takes the routes default, retreat and errand
local ROUTES = { default = true, retreat = true, errand = true }

local function Mover ()
	local told = {}
	local function Tell (name, move, reason) told [#told + 1] = { name = name, move = move, reason = reason } end
	return Move.Mover (Tell, ROUTES), told
end

local HERE = { x = 1, y = 2, z = 3 }
local THERE = { x = 100, y = 0, z = 0 }

T.test ("a move started is the current one, and answers what it was asked", function ()
	local mover = Mover ()
	local move = mover:Start (Move.FOLLOW, HERE, { tolerance = 16, route = "retreat" })
	T.eq (mover:Current (), move,        "current")
	T.eq (move.kind,        Move.FOLLOW, "its kind")
	T.eq (move.goal,        HERE,        "its goal")
	T.eq (move.tolerance,   16,          "its tolerance")
	T.eq (move.route,       "retreat",   "its route")
end)

T.test ("a move with no options has no tolerance and the default route", function ()
	local mover = Mover ()
	local move = mover:Start (Move.FOLLOW, HERE)
	T.eq (move.tolerance, nil,                "none: its locomotion's own")
	T.eq (move.route,     Move.DEFAULT_ROUTE, "the default route")
end)

T.test ("asking again for the same move hands back the one under way", function ()
	local mover = Mover ()
	local move = mover:Start (Move.FOLLOW, HERE, { route = "retreat" })
	T.eq (mover:Start (Move.FOLLOW, HERE, { route = "retreat" }), move, "the same goal, kind and route")
	T.eq (mover:Start (Move.FOLLOW, { x = 1, y = 2, z = 3 }, { route = "retreat" }), move, "a point equal by value")
	T.eq (mover:Start (Move.FOLLOW, HERE, { route = "errand" }) ~= move, true, "another route is another move")
	local current = mover:Current ()
	T.eq (mover:Start (Move.PRECISE, HERE, { route = "errand" }) ~= current, true, "another kind is another move")
end)

T.test ("a move replaced ends quietly: no event is told of it", function ()
	local mover, told = Mover ()
	local first = mover:Start (Move.FOLLOW, HERE)
	local second = mover:Start (Move.FOLLOW, THERE)
	T.eq (second ~= first,  true,   "a new move")
	T.eq (#told,            0,      "nothing told")
	T.eq (mover:Current (), second, "the new one is current")
end)

T.test ("reached settles the move as a success, told once with the move", function ()
	local mover, told = Mover ()
	local move = mover:Start (Move.FOLLOW, HERE)
	mover:Settle ("moving")
	T.eq (#told, 0, "under way: nothing")
	mover:Settle ("reached")
	T.eq (#told,            1,            "told")
	T.eq (told [1].name,    Move.SUCCESS, "OnMoveToSuccess")
	T.eq (told [1].move,    move,         "with the move")
	T.eq (mover:Current (), nil,          "settled: no move under way")
	mover:Settle ("reached")
	T.eq (#told, 1, "a settled move is told no more")
end)

T.test ("unreachable settles the move as a failure: no path exists", function ()
	local mover, told = Mover ()
	local move = mover:Start (Move.CHASE, THERE)
	mover:Settle ("unreachable")
	T.eq (told [1].name,    Move.FAILURE,             "OnMoveToFailure")
	T.eq (told [1].move,    move,                     "with the move")
	T.eq (told [1].reason,  Move.FAIL_NO_PATH_EXISTS, "no path exists")
	T.eq (mover:Current (), nil,                      "settled")
end)

T.test ("a failure may name its own reason", function ()
	local mover, told = Mover ()
	mover:Start (Move.FOLLOW, THERE)
	mover:Settle ("failed", Move.FAIL_STUCK)
	T.eq (told [1].reason, Move.FAIL_STUCK, "stuck")
end)

T.test ("obstacle settles the move as a failure: stuck on the way", function ()
	local mover, told = Mover ()
	local move = mover:Start (Move.FOLLOW, THERE)
	mover:Settle ("obstacle")
	T.eq (told [1].name,    Move.FAILURE,    "OnMoveToFailure")
	T.eq (told [1].move,    move,            "with the move")
	T.eq (told [1].reason,  Move.FAIL_STUCK, "stuck")
	T.eq (mover:Current (), nil,             "settled")
end)

T.test ("what is no arrival and no failure settles nothing", function ()
	local mover, told = Mover ()
	local move = mover:Start (Move.FOLLOW, THERE)
	for _, status in ipairs ({ "moving", "hopped", "vaulted" }) do mover:Settle (status) end
	T.eq (#told,            0,    "nothing told")
	T.eq (mover:Current (), move, "still under way")
end)

T.test ("a status no locomotion answers is refused as our bug", function ()
	local mover = Mover ()
	mover:Start (Move.FOLLOW, THERE)
	local ok, err = pcall (mover.Settle, mover, "arrivedd")
	T.eq (ok, false, "refused")
	assert (tostring (err):find ("arrivedd", 1, true), tostring (err))
end)

T.test ("with no move under way, a status settles nothing", function ()
	local mover, told = Mover ()
	mover:Settle ("reached")
	T.eq (#told, 0, "nothing told")
end)

T.test ("a stopped move ends quietly", function ()
	local mover, told = Mover ()
	mover:Start (Move.FOLLOW, THERE)
	mover:Stop ()
	T.eq (mover:Current (), nil, "none under way")
	mover:Settle ("reached")
	T.eq (#told, 0, "nothing told")
end)

T.test ("a kind no locomotion knows is refused as the caller's mistake", function ()
	local mover = Mover ()
	local ok, err = pcall (mover.Start, mover, "teleport", THERE)
	T.eq (ok, false, "refused")
	assert (tostring (err):find ("teleport", 1, true), tostring (err))
end)

T.test ("a route its body does not take is refused as the caller's mistake", function ()
	local mover = Move.Mover (function () end, { default = true, retreat = true })
	T.eq (mover:Start (Move.FOLLOW, THERE, { route = "retreat" }).route, "retreat", "one it takes")
	local ok, err = pcall (mover.Start, mover, Move.FOLLOW, THERE, { route = "flank" })
	T.eq (ok, false, "refused")
	assert (tostring (err):find ("flank", 1, true), tostring (err))
end)

T.test ("with no routes given, a mover takes only the default", function ()
	local mover = Move.Mover (function () end)
	T.eq (mover:Start (Move.FOLLOW, THERE).route,                                Move.DEFAULT_ROUTE, "the default")
	T.eq (pcall (mover.Start, mover, Move.FOLLOW, THERE, { route = "retreat" }), false,              "no other")
end)

T.test ("an event told settles the move before the listener hears it, so it may start the next", function ()
	local mover
	local next
	mover = Move.Mover (function (name)
		if name == Move.SUCCESS then next = mover:Start (Move.FOLLOW, THERE) end
	end)
	mover:Start (Move.FOLLOW, HERE)
	mover:Settle ("reached")
	T.eq (mover:Current (), next, "the move started by the listener is current")
end)

T.finish ()
