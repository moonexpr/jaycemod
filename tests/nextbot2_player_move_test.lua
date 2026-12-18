-- base_nextbot_player's kept move: BOT:FollowPath, ChasePath, PrecisePath, StopMoving, GetMove,
-- the bot player's half of nextbot2.locomotion.move's contract. The bot asks once; its input
-- controller searches, dispatches its VInputs to the engine's follower along the path and tells
-- its behaviours how the move ended (OnMoveToSuccess (me, move), OnMoveToFailure (me, move,
-- reason)), as base_nextbot2's locomotion does. Over fakes of the services, the player and the binary.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player
local Move = nextbot2.locomotion.move

Vector = Vector or function (x, y, z) return { x = x, y = y, z = z } end
engine = engine or {}
engine.TickInterval = engine.TickInterval or function () return 1 / 66 end

local function FakePlayer (name)
	local ply = { name = name, pos = { x = 0, y = 0, z = 0 }, alive = true }
	function ply:GetTable () return self end
	function ply:Nick () return self.name end
	function ply:GetClass () return "player" end
	function ply:Alive () return self.alive end
	function ply:GetPos () return self.pos end
	function ply:IsOnGround () return true end
	return ply
end

-- The binary's engine: what it was told, in order; outcome is what PathOutcome answers.
local function FakeEngine ()
	local fake = { told = {}, events = {}, outcome = nil }
	-- events told a bot of an earlier test are not this one's
	local function Tell (...) fake.told [#fake.told + 1] = { ... } end
	function fake.Insert () end
	function fake.End () end
	function fake.Stack () return {} end
	function fake.GroupStack () return {} end
	function fake.OverrideComponent () return {} end
	function fake.ComputePath () end
	function fake.SetBodyMeasures (ply, measures) Tell ("SetBodyMeasures", ply, measures) end
	-- refusing commands as the binary reads them (native/src/nb_player/vinputs_bind.rs, commands_at):
	-- its time, tick and speed, and a pan
	function fake.DispatchVInputs (ply, commands)
		for _, name in ipairs ({ "now", "interval", "speed" }) do
			if type (commands [name]) ~= "number" then error ("the commands' " .. name .. " is not a number", 2) end
		end
		local pan = commands.pan
		if pan == nil then error ("the commands have no pan", 2) end
		for _, name in ipairs ({ "frequency", "damping", "pursuit" }) do
			if type (pan [name]) ~= "number" then error ("the commands' pan has no " .. name, 2) end
		end
		Tell ("DispatchVInputs", ply, commands)
	end
	function fake.StopDispatchingVInputs (ply) Tell ("StopDispatchingVInputs", ply) end
	function fake.PathOutcome () return fake.outcome end
	-- whether the binary has a bot its dispatch left on a ladder jump off it this tick
	function fake.LettingGoOfLadder (ply) return fake.lettingGo == ply end
	function fake.Event (ply, name, ...)
		if ply == fake.ply then fake.events [#fake.events + 1] = { name = name, ... } end
	end
	return fake
end

-- The search: found, or nil (the tick's budget spent); each search recorded.
local search = { answer = true, asked = {} }
local Pursuit = nextbot2.extensions.pursuit
Path =
{
	ComputeBudgeted = function (path, bot, goal, spec)
		search.asked [#search.asked + 1] = { path = path, goal = goal, spec = spec }
		path.valid = search.answer == true
		return search.answer
	end,
	Mode = Pursuit.Mode,
	-- nextbot2.extensions.path's, onto the fake follower
	Calibrate = function (path, mode, tolerance)
		path:SetMinLookAheadDistance (mode.lookahead)
		path:SetGoalTolerance (tolerance or mode.tolerance)
		return path
	end
}

local function FakePath ()
	local path = { valid = false }
	function path:IsValid () return self.valid end
	function path:SetGoalTolerance (tolerance) self.tolerance = tolerance end
	function path:SetMinLookAheadDistance (lookahead) self.lookahead = lookahead end
	return path
end

local MEASURES = { stepHeight = 18 }
Player.Register ("test_mover",
	{
		Base = Player.ROOT_CLASS,
		Routes = { [Move.DEFAULT_ROUTE] = true, retreat = true },
		NewPath = function () return FakePath () end,
		GetBodyMeasures = function () return MEASURES end,
		PathClearance = function () return "clearance" end,
		GetPricedAnnotations = function () return nil end
	}
)

-- The last test's bot, removed as the next is made, so it no longer ticks.
local previous

local function Made ()
	if previous then previous.services.hooks.EntityRemoved (previous.ply) end
	local services = { hooks = {}, now = 10 }
	function services.CreateBot (name) return FakePlayer (name) end
	services.Engine = FakeEngine ()
	function services.Now () return services.now end
	function services.Angle (p, y, r) return { p = p, y = y, r = r } end
	function services.RunConCommand () return false end
	function services.AddHook (name, _, fn) services.hooks [name] = fn end
	Player.Install (services)
	search.answer, search.asked = true, {}
	local ply = Player.Create ("test_mover", "Mover")
	services.Engine.ply = ply
	previous = { ply = ply, services = services }
	return ply, Player.InputController (ply), services
end

local function Tick (services)
	services.now = services.now + 0.1
	services.hooks.Think ()
end

-- Bots of earlier tests still tick on the shared Think hook: count only ply's.
local function Count (told, name, ply)
	local n = 0
	for _, call in ipairs (told) do
		if call [1] == name and call [2] == ply then n = n + 1 end
	end
	return n
end

local function Last (told, name)
	for i = #told, 1, -1 do
		if told [i] [1] == name then return told [i] end
	end
end

local GOAL = { x = 300, y = 0, z = 0 }

T.test ("FollowPath returns its move and searches nothing until the next tick", function ()
	local ply, bot = Made ()
	local move = bot:FollowPath (ply, GOAL)
	T.eq (move.kind,         Move.FOLLOW,        "a follow")
	T.eq (move.route,        Move.DEFAULT_ROUTE, "on its default route")
	T.eq (bot:GetMove (ply), move,               "kept")
	T.eq (#search.asked,     0,                  "no search yet")
end)

T.test ("asked the same again, the move under way answers", function ()
	local ply, bot = Made ()
	local move = bot:FollowPath (ply, GOAL)
	T.eq (bot:FollowPath (ply, GOAL), move, "the same move")
end)

T.test ("its tick gives the body its measures once, searches, and dispatches its VInputs along the path", function ()
	local ply, bot, services = Made ()
	bot:FollowPath (ply, GOAL)
	Tick (services)
	Tick (services)
	local fake = services.Engine
	T.eq (Count (fake.told, "SetBodyMeasures", ply),    1,                     "measures given once")
	T.eq (Last (fake.told, "SetBodyMeasures") [3],      MEASURES,              "its own")
	T.eq (#search.asked,                                1,                     "one search")
	T.eq (search.asked [1].spec.fit,                    MEASURES,              "laid where its body fits")
	T.eq (search.asked [1].spec.clearance,              "clearance",           "its clearance priced")
	T.eq (search.asked [1].goal.x,                      300,                   "to its goal")
	T.eq (Last (fake.told, "DispatchVInputs") [3].path, search.asked [1].path, "dispatched along it")
	T.eq (#fake.events,                                 0,                     "under way: nothing told")
end)

T.test ("the tick's budget spent, it searches again the next", function ()
	local ply, bot, services = Made ()
	bot:FollowPath (ply, GOAL)
	search.answer = nil
	Tick (services)
	T.eq (Count (services.Engine.told, "DispatchVInputs", ply), 0, "nothing dispatched")
	search.answer = true
	Tick (services)
	T.eq (#search.asked,                                        2, "asked again")
	T.eq (Count (services.Engine.told, "DispatchVInputs", ply), 1, "then dispatched")
end)

T.test ("no way there: OnMoveToFailure with its move and FAIL_NO_PATH_EXISTS", function ()
	local ply, bot, services = Made ()
	local move = bot:FollowPath (ply, GOAL)
	search.answer = false
	Tick (services)
	local event = services.Engine.events [1]
	T.eq (event.name,        Move.FAILURE,             "failure told")
	T.eq (event [1],         move,                     "its move")
	T.eq (event [2],         Move.FAIL_NO_PATH_EXISTS, "no path")
	T.eq (bot:GetMove (ply), nil,                      "let go")
end)

T.test ("arrived: OnMoveToSuccess with its move, the follower let go", function ()
	local ply, bot, services = Made ()
	local move = bot:FollowPath (ply, GOAL)
	Tick (services)
	services.Engine.outcome = "arrived"
	Tick (services)
	local event = services.Engine.events [1]
	T.eq (event.name,                                                  Move.SUCCESS, "success told")
	T.eq (event [1],                                                   move,         "its move")
	T.eq (bot:GetMove (ply),                                           nil,          "let go")
	T.eq (Count (services.Engine.told, "StopDispatchingVInputs", ply), 1,            "its keys its own again")
end)

T.test ("the follower failed on the way: OnMoveToFailure with FAIL_STUCK", function ()
	local ply, bot, services = Made ()
	local move = bot:FollowPath (ply, GOAL)
	Tick (services)
	services.Engine.outcome = "failed"
	Tick (services)
	local event = services.Engine.events [1]
	T.eq (event.name, Move.FAILURE,    "failure told")
	T.eq (event [1],  move,            "its move")
	T.eq (event [2],  Move.FAIL_STUCK, "stuck")
end)

T.test ("given up stuck past its limit: OnMoveToFailure with FAIL_STUCK, the follower let go", function ()
	local ply, bot, services = Made ()
	local move = bot:FollowPath (ply, GOAL)
	Tick (services)
	services.Engine.outcome = "stuck"
	Tick (services)
	local event = services.Engine.events [1]
	T.eq (event.name,                                                  Move.FAILURE,    "failure told")
	T.eq (event [1],                                                   move,            "its move")
	T.eq (event [2],                                                   Move.FAIL_STUCK, "stuck")
	T.eq (bot:GetMove (ply),                                           nil,             "let go")
	T.eq (Count (services.Engine.told, "StopDispatchingVInputs", ply), 1,               "its keys its own again")
end)

T.test ("stopped, the move ends quietly and its VInputs are no longer dispatched", function ()
	local ply, bot, services = Made ()
	bot:FollowPath (ply, GOAL)
	Tick (services)
	bot:StopMoving (ply)
	services.Engine.outcome = "arrived"
	Tick (services)
	T.eq (#services.Engine.events,                                     0,   "nothing told")
	T.eq (bot:GetMove (ply),                                           nil, "none kept")
	T.eq (Count (services.Engine.told, "StopDispatchingVInputs", ply), 1,   "no longer dispatched")
end)

T.test ("a new move replaces the old quietly and is searched for afresh", function ()
	local ply, bot, services = Made ()
	bot:FollowPath (ply, GOAL)
	Tick (services)
	local second = bot:FollowPath (ply, { x = 0, y = 500, z = 0 })
	Tick (services)
	T.eq (#search.asked,           2,      "searched again")
	T.eq (search.asked [2].goal.y, 500,    "for the new goal")
	T.eq (#services.Engine.events, 0,      "the first told nothing")
	T.eq (bot:GetMove (ply),       second, "the new one kept")
end)

T.test ("a route names what the class prices: its spec is asked with it", function ()
	local ply, bot, services = Made ()
	local asked
	bot.GetPathSpec = function (self, me, route)
		asked = route
		return Player.Get (Player.ROOT_CLASS).GetPathSpec (self, me, route)
	end
	bot:FollowPath (ply, GOAL, { route = "retreat" })
	Tick (services)
	T.eq (asked,                                                         "retreat", "the spec asked for its route")
	T.eq (pcall (bot.FollowPath, bot, ply, GOAL, { route = "nowhere" }), false, "a route it does not take is refused")
end)

T.test ("a chase plans again once its target has moved on", function ()
	local ply, bot, services = Made ()
	local target = { pos = { x = 300, y = 0, z = 0 } }
	function target:GetPos () return self.pos end
	local move = bot:ChasePath (ply, target)
	T.eq (move.kind, Move.CHASE, "a chase")
	Tick (services)
	Tick (services)
	T.eq (#search.asked, 1, "the target still: no new search")
	target.pos = { x = 600, y = 0, z = 0 }
	services.now = services.now + 1
	Tick (services)
	T.eq (#search.asked,           2,   "planned again")
	T.eq (search.asked [2].goal.x, 600, "to where it is now")
end)

T.test ("PrecisePath keeps a precise move", function ()
	local ply, bot = Made ()
	T.eq (bot:PrecisePath (ply, GOAL).kind, Move.PRECISE, "precise")
end)

T.test ("a precise move's path is laid to the precise mode's tolerance and lookahead", function ()
	local ply, bot, services = Made ()
	bot:PrecisePath (ply, GOAL)
	Tick (services)
	local path = Last (services.Engine.told, "DispatchVInputs") [3].path
	T.eq (path.tolerance, Pursuit.Mode ("precise").tolerance, "its tolerance")
	T.eq (path.lookahead, Pursuit.Mode ("precise").lookahead, "its lookahead")
end)

T.test ("a move's own tolerance is the one its path is laid to", function ()
	local ply, bot, services = Made ()
	bot:PrecisePath (ply, GOAL, { tolerance = 2 })
	Tick (services)
	T.eq (Last (services.Engine.told, "DispatchVInputs") [3].path.tolerance, 2, "the move's")
end)

T.test ("a follow after a precise move lays the one kept path to the follow mode again", function ()
	local ply, bot, services = Made ()
	bot:PrecisePath (ply, GOAL)
	Tick (services)
	bot:FollowPath (ply, { x = 0, y = 500, z = 0 })
	Tick (services)
	local path = Last (services.Engine.told, "DispatchVInputs") [3].path
	T.eq (path.tolerance, Pursuit.Mode ("follow").tolerance, "follow's tolerance")
	T.eq (path.lookahead, Pursuit.Mode ("follow").lookahead, "follow's lookahead")
end)

T.test ("a death ends its move quietly", function ()
	local ply, bot, services = Made ()
	bot:FollowPath (ply, GOAL)
	Tick (services)
	bot:OnKilled (ply, { GetAttacker = function () end })
	T.eq (bot:GetMove (ply),                                           nil, "none kept")
	T.eq (#services.Engine.events,                                     0,   "nothing told")
	T.eq (Count (services.Engine.told, "StopDispatchingVInputs", ply), 1,   "no longer dispatched")
end)

T.test ("while its move's VInputs are dispatched, its keys are the engine's: no command is composed", function ()
	local ply, bot, services = Made ()
	local composed = 0
	bot.ComposeUserCmd = function ()
		composed = composed + 1
		return nextbot2.player.usercmd.New ({})
	end
	local cmd = setmetatable ({}, { __index = function () return function () end end })
	bot:FollowPath (ply, GOAL)
	Tick (services)
	bot:StartCommand (ply, cmd)
	T.eq (composed, 0, "none while dispatched")
	bot:StopMoving (ply)
	bot:StartCommand (ply, cmd)
	T.eq (composed, 1, "its own again once let go")
end)

T.test ("a bot its dispatch left on a ladder jumps off it whatever its class's command says", function ()
	local ply, bot, services = Made ()
	bot.ComposeUserCmd = function () return nextbot2.player.usercmd.New ({ forward = 100 }) end
	bot.OnUserCmd = function () return nextbot2.player.usercmd.New ({ forward = 100 }) end
	local pressed
	local cmd = setmetatable ({ SetButtons = function (_, buttons) pressed = buttons end },
		{ __index = function () return function () end end })
	local JUMP = nextbot2.player.usercmd.BUTTONS.jump
	bot:StartCommand (ply, cmd)
	T.eq (bit.band (pressed, JUMP), 0, "no jump of its own")
	services.Engine.lettingGo = ply
	bot:StartCommand (ply, cmd)
	T.eq (bit.band (pressed, JUMP), JUMP, "the ladder's let go pressed over its class's last word")
end)

T.finish ()
