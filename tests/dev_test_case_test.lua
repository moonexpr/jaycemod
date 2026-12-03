-- The dev workbench's test kit (addons/sandcastle_dev/lua/entities/): info_test_case runs one
-- scenario a map lays out: it spawns its bot at its info_test_playerstart, drives it along its
-- info_test_waypoint chain, and passes or fails it by the map's triggers (their activator its
-- bot), its timeout, or its own inputs; each result reported as data.
local T = dofile ("tests/harness.lua")

local ENTITIES = "addons/sandcastle_dev/lua/entities/"

local function World ()
	local world = { now = 0, named = {}, fired = {}, spawned = {}, driven = {}, reports = {}, announced = {}, cues = {} }
	world.NULL = { removed = true }
	local classes = {}
	local env = setmetatable (
		{
			SERVER = true,
			NULL = world.NULL,
			IsValid = function (ent) return ent ~= nil and ent ~= world.NULL and not ent.removed end,
			CurTime = function () return world.now end,
			tonumber = tonumber,
			ents = { FindByName = function (name) return { world.named [name] } end }
		},
		{ __index = _G }
	)
	for _, class in ipairs ({ "info_test_playerstart", "info_test_waypoint", "info_test_case" }) do
		env.ENT = {}
		setfenv (assert (loadfile (ENTITIES .. class .. ".lua")), env) ()
		classes [class] = env.ENT
	end
	-- the case's ports: what it does in the world, here written down
	classes.info_test_case.Ports =
	{
		Spawn = function (class, pos, angles)
			local bot = { class = class, pos = pos, angles = angles }
			function bot:GetPos () return self.pos end
			function bot:Remove () self.removed = true end
			world.spawned [#world.spawned + 1] = bot
			return bot
		end,
		Drive = function (bot, points) world.driven [#world.driven + 1] = { bot = bot, points = points } end,
		Report = function (name, result) world.reports [name] = result end,
		Announce = function (text, cue)
			world.announced [#world.announced + 1] = text
			world.cues [#world.announced] = cue or "none"
		end
	}
	function world.New (class, name, pos, keyvalues)
		local ent = setmetatable ({ name = name, pos = pos }, { __index = classes [class] })
		function ent:GetName () return self.name end
		function ent:GetPos () return self.pos end
		function ent:GetAngles () return { p = 0, y = 90, r = 0 } end
		function ent:NextThink () end
		function ent:StoreOutput () end
		function ent:TriggerOutput (output, activator, data)
			world.fired [#world.fired + 1] = { ent = self.name, output = output, data = data }
		end
		for key, value in pairs (keyvalues or {}) do ent:KeyValue (key, value) end
		if ent.Initialize then ent:Initialize () end
		world.named [name] = ent
		return ent
	end
	function world.Fired (name, output)
		for _, fired in ipairs (world.fired) do
			if fired.ent == name and fired.output == output then return fired end
		end
	end
	return world
end

local function Pos (x, y, z) return { x = x, y = y, z = z or 0 } end

-- A case on a start and three waypoints, a to c.
local function Case (world, keyvalues)
	world.New ("info_test_playerstart", "swim_start", Pos (0, 0),   { class = "npc_pathfollower" })
	world.New ("info_test_waypoint",    "swim_a",     Pos (100, 0), { next = "swim_b" })
	world.New ("info_test_waypoint",    "swim_b",     Pos (200, 0), { next = "swim_c", tolerance = "40" })
	world.New ("info_test_waypoint", "swim_c", Pos (300, 0))
	local fields = { title = "Swim the lake", start = "swim_start", waypoint = "swim_a", timeout = "30" }
	for key, value in pairs (keyvalues or {}) do fields [key] = value end
	return world.New ("info_test_case", "case_swim", Pos (0, 0), fields)
end

T.test ("Start spawns its bot at its start, of its class, and drives it along its waypoints in order", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil, nil, "")
	local bot = world.spawned [1]
	T.eq (bot.class,            "npc_pathfollower", "the start's class")
	T.eq (bot.pos.x,            0,                  "at the start")
	T.eq (world.driven [1].bot, bot,                "driven")
	local xs = {}
	for _, point in ipairs (world.driven [1].points) do xs [#xs + 1] = point.x end
	T.eq (table.concat (xs, " "),                      "100 200 300", "a, b, c")
	T.eq (world.Fired ("case_swim", "OnStart") ~= nil, true,          "OnStart")
	T.eq (case:Result ().status,                       "running",     "running")
end)

T.test ("a waypoint its bot comes within reach of fires OnReached, once, and is noted", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil, nil, "")
	local bot = world.spawned [1]
	bot.pos = Pos (180, 0)
	case:Think ()
	T.eq (world.Fired ("swim_a", "OnReached"), nil, "not a: it must be reached in order")
	bot.pos = Pos (90, 10)
	case:Think ()
	T.eq (world.Fired ("swim_a", "OnReached") ~= nil, true, "a, within the default reach")
	bot.pos = Pos (165, 0)
	case:Think ()
	T.eq (world.Fired ("swim_b", "OnReached") ~= nil, true, "b, within its own tolerance")
	case:Think ()
	local reached = 0
	for _, fired in ipairs (world.fired) do
		if fired.ent == "swim_b" and fired.output == "OnReached" then reached = reached + 1 end
	end
	T.eq (reached,                            1,                 "once")
	T.eq (case:Result ().objectives [1].name, "waypoint swim_a", "noted")
end)

T.test ("Pass from its bot passes it, reported; from anything else it is not its", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil, nil, "")
	world.now = 12
	case:AcceptInput ("Pass", { removed = false }, nil, "")
	T.eq (case:Result ().status, "running", "another's touch")
	case:AcceptInput ("Pass", world.spawned [1], nil, "")
	local result = case:Result ()
	T.eq (result.status,                              "passed", "passed")
	T.eq (result.elapsed,                             12,       "in 12 seconds")
	T.eq (world.Fired ("case_swim", "OnPass") ~= nil, true,     "OnPass")
	T.eq (world.reports.case_swim.status,             "passed", "reported")
	case:AcceptInput ("Fail", world.spawned [1], nil, "late")
	T.eq (case:Result ().status, "passed", "settled once")
end)

T.test ("Fail from its bot fails it with the reason given", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil,               nil, "")
	case:AcceptInput ("Fail",  world.spawned [1], nil, "fell in")
	T.eq (case:Result ().status,                      "failed",  "failed")
	T.eq (case:Result ().reason,                      "fell in", "why")
	T.eq (world.Fired ("case_swim", "OnFail") ~= nil, true,      "OnFail")
end)

T.test ("past its timeout it fails, firing OnTimeout and OnFail", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil, nil, "")
	world.now = 29
	case:Think ()
	T.eq (case:Result ().status, "running", "in time")
	world.now = 30
	case:Think ()
	T.eq (case:Result ().status,                         "failed",  "timed out")
	T.eq (case:Result ().reason,                         "timeout", "why")
	T.eq (world.Fired ("case_swim", "OnTimeout") ~= nil, true,      "OnTimeout")
	T.eq (world.Fired ("case_swim", "OnFail") ~= nil,    true,      "OnFail")
end)

T.test ("an objective its bot meets is noted, by name and time; another's is not", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil, nil, "")
	world.now = 4
	case:AcceptInput ("Objective", world.spawned [1], nil, "in the water")
	case:AcceptInput ("Objective", {},                nil, "someone else")
	local objectives = case:Result ().objectives
	T.eq (#objectives,         1,              "one")
	T.eq (objectives [1].name, "in the water", "its name")
	T.eq (objectives [1].at,   4,              "when")
end)

T.test ("Start again starts afresh, its last bot removed", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil,               nil, "")
	case:AcceptInput ("Fail",  world.spawned [1], nil, "")
	case:AcceptInput ("Start", nil,               nil, "")
	T.eq (world.spawned [1].removed,  true,      "the last bot gone")
	T.eq (case:Result ().status,      "running", "running again")
	T.eq (#case:Result ().objectives, 0,         "nothing carried over")
end)

T.test ("a bot class the server cannot make fails the case as it starts, naming the class", function ()
	local world = World ()
	local case = Case (world)
	case.Ports = setmetatable ({ Spawn = function () return world.NULL end }, { __index = case.Ports })
	case:AcceptInput ("Start", nil, nil, "")
	T.eq (case:Result ().status, "failed", "failed")
	assert (case:Result ().reason:find ("npc_pathfollower", 1, true), case:Result ().reason)
	T.eq (#world.driven, 0, "nothing driven")
end)

T.test ("a case naming no start, or a waypoint not there, fails as it starts, saying which", function ()
	local world = World ()
	local case = Case (world, { start = "nowhere" })
	case:AcceptInput ("Start", nil, nil, "")
	T.eq (case:Result ().status, "failed", "failed")
	assert (case:Result ().reason:find ("nowhere", 1, true), case:Result ().reason)
	T.eq (#world.spawned, 0, "no bot")
	case = Case (World (), { waypoint = "lost" })
	case:AcceptInput ("Start", nil, nil, "")
	assert (case:Result ().reason:find ("lost", 1, true), case:Result ().reason)
end)

-- What it shows players, at the centre of their screens, as it runs: each message names the case.
T.test ("it announces its start, each waypoint and objective, and how it ended, by its title", function ()
	local world = World ()
	local case = Case (world)
	case:AcceptInput ("Start", nil, nil, "")
	T.eq (world.announced [1], "Swim the lake: started", "started")
	world.spawned [1].pos = Pos (100, 0)
	case:Think ()
	T.eq (world.announced [2], "Swim the lake: waypoint swim_a (1/3)", "a waypoint, and how far along")
	world.now = 4
	case:AcceptInput ("Objective", world.spawned [1], nil, "in the water")
	T.eq (world.announced [3], "Swim the lake: in the water", "an objective")
	world.now = 12.3
	case:AcceptInput ("Pass", world.spawned [1], nil, "")
	T.eq (world.announced [4],            "Swim the lake: PASSED in 12.3 s", "passed, in how long")
	T.eq (#world.announced,               4, "nothing else")
	T.eq (table.concat (world.cues, " "), "start none none pass", "a sound as it starts and ends, none between")
end)

T.test ("a failure is announced with its reason; a case with no title by its name", function ()
	local world = World ()
	local case = Case (world, { title = "" })
	case:AcceptInput ("Start", nil,               nil, "")
	case:AcceptInput ("Fail",  world.spawned [1], nil, "fell in")
	T.eq (world.announced [2], "case_swim: FAILED (fell in)", "the name, and why")
	T.eq (world.cues [2],      "fail",                        "a failure's sound")
	world = World ()
	case = Case (world, { start = "nowhere" })
	case:AcceptInput ("Start", nil, nil, "")
	T.eq (table.concat (world.cues, " "), "start fail", "one that cannot start starts and fails")
end)

T.finish ()
