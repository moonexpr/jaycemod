-- The AI war's bot player as a NextBot2 player class (WetSands' entities/nextbots/player_beachbot/):
-- the quota makes its bots of it, and each bot's input controller carries what was the war's hooks over every
-- bot: its keys each tick, a new life enlisted, hurt and killed, each handed the player. Over the
-- real nextbot2.player and its loader, a fake engine and a fake war.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player

local NAME, ROOT = "player_beachbot", "wetsands/entities/nextbots/"
local QUOTA = T.ROOT .. "battle_brawlers/sv_bot_quota.lua"
local BOTS = T.ROOT .. "battle_brawlers/sv_bots.lua"

local function ReadFile (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- A bot player as the engine makes one.
local function FakePlayer (name)
	local ply = { alive = true }
	function ply:GetTable () return self end
	function ply:Nick () return name end
	function ply:IsPlayer () return true end
	function ply:GetClass () return "player" end
	function ply:Alive () return self.alive end
	return ply
end

local function FakeEngine ()
	local engine = { inserted = {}, puppeted = {}, did = {} }
	-- its legs' tree ended, and its keys made natively: noted in did, in order
	function engine.EndGroup (bot) engine.did [#engine.did + 1] = "EndGroup" end
	function engine.DispatchVInputs () end
	function engine.ComputePath () end
	function engine.Insert (bot, action, me) engine.inserted [#engine.inserted + 1] = action end
	function engine.End () end
	function engine.Stack () return {} end
	function engine.GroupStack () return {} end
	function engine.OverrideComponent (bot, kind) engine.puppeted [kind] = true return {} end
	return engine
end

-- The war director as the class reaches it (battle_brawlers.FindDirector), recording what it is told.
local function FakeWar ()
	local war = { war = {}, paused = false, told = {} }
	function war:EnlistBot (ply) self.told [#self.told + 1] = { "EnlistBot", ply } end
	function war:ReportFallen (ply, attacker) self.told [#self.told + 1] = { "Fallen", ply, attacker } end
	function war:DischargeSoldier (ply) self.told [#self.told + 1] = { "Discharge", ply } end
	function war:IsPaused () return self.paused end
	return war
end

-- A user command, recording what is done to it.
local function FakeCmd ()
	local cmd = { cleared = {} }
	function cmd:ClearButtons () self.cleared.buttons = true end
	function cmd:ClearMovement () self.cleared.movement = true end
	return cmd
end

local mimic = false
-- tf_bot_difficulty, and what its player class was run for (player_manager.RunClass), in order
local difficulty = 1
local classRuns = {}
local war = FakeWar ()
-- The director this map has registered: the war, or none (a map that fights no war).
local registered = war
local loads = 0
local timers = {}
local FakeNpc, GiveLegs, EngineDid
-- The features' models required through WS.require, by name: a class loaded on every map requires
-- none as it loads, nor on a map that fights no war.
local required = {}
local function FeaturesRequired ()
	local names = {}
	for name in pairs (required) do names [#names + 1] = name end
	table.sort (names)
	return table.concat (names, " ")
end
local environment = setmetatable (
	{
		WS =
		{
			require = function (name)
				if name:match ("^features%.") then required [name] = true end
				return T.require (name)
			end,
			-- the feature loader: the class asks the library, which loads nothing for it
			Feature = function (name)
				loads = loads + 1
				error ("the class loaded the feature " .. tostring (name))
			end
		},
		battle_brawlers =
		{
			FindDirector = function () return registered end,
			IsRunning = function () return registered ~= nil and registered.war ~= nil end
		},
		CreateConVar = function () return { GetBool = function () return false end } end,
		GetConVar = function (name)
			if name == "tf_bot_difficulty" then return { GetInt = function () return difficulty end } end
			assert (name == "bot_mimic", "a convar the class does not read: " .. name)
			return { GetBool = function () return mimic end }
		end,
		-- its vision and its body, as the engine and NextBot2 would make them
		nextbot2 = setmetatable (
			{
				vision = { Vision = function (_, host) return { host = host, SetUrgency = function () end } end },
				body = setmetatable ({ player_body = { New = function () return {} end } }, { __index = nextbot2.body })
			}, { __index = nextbot2 }),
		-- the soldier's tree as the class makes one: what Npc.New was handed, its Start and Destroy
		-- noted in the engine's order
		npc = setmetatable ({ nextbot = setmetatable ({ Npc = { New = function (...) return FakeNpc (...) end } },
			{ __index = npc.nextbot }) }, { __index = npc }),
		-- its legs given, noted with what they were given
		nextsoldier = setmetatable (
			{
				behavior = setmetatable (
					{ group_identity = { Give = function (...) return GiveLegs (...) end } }, { __index = nextsoldier.behavior })
			}, { __index = nextsoldier }),
		-- its player class, which dresses and arms it
		player_manager = { RunClass = function (ply, method) classRuns [#classRuns + 1] = method end },
		timer = { Simple = function (delay, fn) timers [#timers + 1] = { delay = delay, fn = fn } end },
		CurTime = function () return 1 end,
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		IsValid = function (ent) return ent ~= nil and ent.gone ~= true end
	}, { __index = _G })

-- A soldier's tree in place of npc.nextbot's Npc: what it was made of, and its Start and Destroy
-- noted in the engine's order (the engine made below).
function FakeNpc (variant, config, actor, behavior)
	local intention = { variant = variant, config = config, actor = actor, behavior = behavior }
	function intention:Start () EngineDid ("Start") end
	function intention:Destroy () EngineDid ("Destroy") end
	return intention
end

-- The class loaded as the game loads it, its file run under the fakes.
local function Load () return Player.LoadClass (T.NextBotLoader (environment), ROOT, NAME) end
local Class = Load ()
local requiredLoading = FeaturesRequired ()

T.test ("its folder, loaded as NextBot2 loads it on every map, requires none of the features' models", function ()
	T.eq (requiredLoading, "", "required as its five files ran")
end)

local engine = FakeEngine ()
function EngineDid (what) engine.did [#engine.did + 1] = what end
-- Its legs as they were last given (nextsoldier.behavior.group_identity.Give).
local legs
function GiveLegs (ply, lowEngine, soldierEngine, soldier, action)
	legs = { ply = ply, engine = lowEngine, soldier = soldier, action = action }
	EngineDid ("Give")
end
-- The game's hooks as nextbot2.player adds them, by event.
local gameHooks = {}
Player.Install (
	{
		CreateBot = function (name) return FakePlayer (name) end,
		Engine = engine,
		Now = function () return 1 end,
		Angle = function (p, y, r) return { p = p, y = y, r = r } end,
		RunConCommand = function () return true end,
		AddHook = function (event, _, run) gameHooks [event] = run end
	}
)

-- A bot of the class and its input controller.
local function Made ()
	local ply = Player.Create (NAME, "Bot")
	return ply, Player.InputController (ply)
end

-- A bot of the class, the entry the war enlisted it with (its soldier port and its orders), and
-- its input controller.
local function Enlisted ()
	local ply, inputController = Made ()
	local entry =
	{
		soldier = { hurtBy = {}, vision = {} },
		intention = { events = {} }
	}
	function entry.soldier.vision:Hurt (attacker) entry.soldier.hurtBy [#entry.soldier.hurtBy + 1] = attacker end
	function entry.intention:Event (...) self.events [#self.events + 1] = { ... } end
	function entry.soldier:ForgetBodyMeasures () end
	inputController:Enlisted (ply, entry)
	return ply, entry, inputController
end

T.test ("its class is on NextBot2's base, its tree left to the war and its components to the engine", function ()
	local before = #engine.inserted
	local ply = Made ()
	T.eq (Player.Of (ply), NAME, "a bot of it")
	T.eq (#engine.inserted, before, "no root of its own: the war inserts each life's tree")
	T.eq (next (engine.puppeted), nil, "its components the engine's own")
	T.eq (rawget (Class, "Base"), "player_nextsoldier", "on NextSoldier's soldier bot")
	T.eq (rawget (Player.Get ("player_nextsoldier"), "Base"), Player.ROOT_CLASS, "itself on base_nextbot_player")
	T.eq (Class.Folder, ROOT .. NAME, "from WetSands' nextbots/")
end)

-- The folder's files: init.lua, and the bot's half of the soldier port it includes by lines written
-- by hand, in this order (the port class, then what extends it: its walks, its legs, its threats).
local FOLDER = "addons/sandcastle/gamemodes/wetsands/entities/nextbots/" .. NAME .. "/"
local PORT_PARTS = { "sv_port.lua", "sv_walk.lua", "sv_legs.lua", "sv_threats.lua" }

T.test ("its folder is the server's alone: init.lua and the port's parts it includes", function ()
	local files = {}
	local list = assert (io.popen ("ls -1 '" .. FOLDER .. "'"))
	for file in list:lines () do files [#files + 1] = file end
	list:close ()
	T.eq (table.concat (files, " "), "init.lua sv_legs.lua sv_port.lua sv_threats.lua sv_walk.lua", "its files")
	local init, at = ReadFile (FOLDER .. "init.lua"), 0
	for _, part in ipairs (PORT_PARTS) do
		local found = init:find ("\ninclude (\"" .. part .. "\")\n", 1, true)
		T.eq (found ~= nil and found > at, true, "includes " .. part .. " by a line of its own, in order")
		at = found or at
	end
	T.eq (io.open (FOLDER .. "shared.lua"),                              nil, "no shared.lua")
	T.eq (io.open (FOLDER .. "cl_init.lua"),                             nil, "no cl_init.lua")
	T.eq (io.open (T.ROOT .. "player_class/bot_soldier.lua"),            nil, "gone from player_class/")
	T.eq (ReadFile (T.ROOT .. "init.lua"):find ("bot_soldier", 1, true), nil, "no line of the gamemode's includes it")
	for _, file in ipairs (files) do
		T.eq (ReadFile (FOLDER .. file):find ("AddCSLuaFile", 1, true), nil, file .. " sends nothing to clients")
	end
end)

-- The bot's port was the war's: two parts of its controller and two modules of the behaviours'
-- folder, extended onto a class the controller kept. None of it may come back there.
T.test ("the war's feature holds nothing of a bot's port, nor the behaviours' folder its legs or threats", function ()
	local aiwar = T.ROOT .. "battle_brawlers/"
	for _, gone in ipairs ({ aiwar .. "sv_bot_soldier.lua", aiwar .. "sv_bot_walk.lua" }) do
		T.eq (io.open (gone), nil, gone .. " is the class's")
	end
	local soldier = "addons/sandcastle/gamemodes/wetsands/entities/soldier/"
	for _, gone in ipairs ({ soldier .. "bot_legs.lua", soldier .. "bot_threats.lua" }) do
		T.eq (io.open (gone), nil, gone .. " is the class's")
	end
	local list = assert (io.popen ("find '" .. aiwar .. "' -name '*.lua' | sort"))
	for path in list:lines () do
		local code = ReadFile (path):gsub ("%-%-[^\n]*", "")
		T.eq (code:match ("%f[%w_]BotSoldier%f[^%w_]"), nil, path .. " names the bot's port class")
		for _, name in ipairs ({ "NewBotSoldier", "KitBot", "RunClass" }) do
			T.eq (code:find (name, 1, true), nil, path .. ": " .. name .. " is the bot class's")
		end
	end
	list:close ()
end)

T.test ("the bot's port class is the class's own, warPort, with its walks, its legs and its threats", function ()
	local port = rawget (Class, "warPort")
	T.eq (type (port), "table", "BOT.warPort")
	for _, method in ipairs ({ "New", "Steer", "Enemy", "CanWalkTo", "Hop", "LegsOrder", "Driving", "ThreatTier" }) do
		T.eq (type (rawget (port, method)), "function", "its " .. method)
	end
	T.eq (getmetatable (port), nil, "no metatable: nothing of the war's beneath it")
end)

T.test ("the quota makes its bots of the class, and no hook of the war's reaches a bot", function ()
	local quota, bots = ReadFile (QUOTA), ReadFile (BOTS)
	T.eq (quota:find ("nextbot2.player.Create (", 1, true) ~= nil, true, "made of the class")
	T.eq (quota:find ("player.CreateNextBot", 1, true),            nil,  "not bare")
	T.eq (quota:find ("nextbot2.player.NO_SLOT", 1, true) ~= nil,  true, "a refusal told apart from a full server")
	for _, name in ipairs ({ "StartCommand", "PlayerSpawn", "PlayerHurt" }) do
		T.eq (bots:find ("hook.Add (\"" .. name .. "\"", 1, true), nil, name .. " is the class's")
	end
end)

T.test ("each tick, an enlisted bot's command is left as the engine made it: no key is pressed in Lua", function ()
	local ply, _, inputController = Enlisted ()
	local cmd = FakeCmd ()
	inputController:StartCommand (ply, cmd)
	T.eq (next (cmd.cleared),        nil, "left as the engine made it")
	T.eq (inputController.DriveKeys, nil, "and the class has no keys of its own to press")
end)

T.test ("a bot with no orders presses nothing, and bot_mimic leaves its keys to copy the host's", function ()
	local idle, idleController = Made ()
	local cmd = FakeCmd ()
	idleController:StartCommand (idle, cmd)
	T.eq (cmd.cleared.buttons, true, "not enlisted: nothing pressed")

	local ply, _, inputController = Enlisted ()
	war.paused = true
	cmd = FakeCmd ()
	inputController:StartCommand (ply, cmd)
	war.paused = false
	T.eq (cmd.cleared.buttons, true, "paused: nothing pressed")

	ply.alive = false
	cmd = FakeCmd ()
	inputController:StartCommand (ply, cmd)
	ply.alive = true
	T.eq (cmd.cleared.buttons, true, "dead: nothing pressed")

	mimic = true
	cmd = FakeCmd ()
	inputController:StartCommand (ply, cmd)
	mimic = false
	T.eq (next (cmd.cleared), nil, "bot_mimic: untouched")
end)

T.test ("a new life is enlisted on the next tick, after the gamemode's own spawn, while the war runs", function ()
	local ply, inputController = Made ()
	timers, war.told = {}, {}
	inputController:OnSpawn (ply)
	T.eq (#timers,   1, "deferred")
	T.eq (#war.told, 0, "not yet")
	timers [1].fn ()
	T.eq (war.told [1] and war.told [1] [1], "EnlistBot", "enlisted")
	T.eq (war.told [1] and war.told [1] [2], ply,         "itself")

	timers, war.told = {}, {}
	inputController:OnSpawn (ply)
	war.war = nil
	timers [1].fn ()
	war.war = {}
	T.eq (#war.told, 0, "the war over by then: not enlisted")
	ply.gone = true
	timers, war.told = {}, {}
	inputController:OnSpawn (ply)
	timers [1].fn ()
	T.eq (#war.told, 0, "gone by then: not enlisted")

	local idle, idleController = Made ()
	war.war = nil
	timers = {}
	idleController:OnSpawn (idle)
	war.war = {}
	T.eq (#timers,                         0,    "no war: nothing")
	T.eq (idleController.state.life.alive, true, "its life begun all the same (base_nextbot_player's)")
end)

T.test ("hurt, whoever hurt it is noticed and its orders hear it; hurting itself, only its orders", function ()
	local ply, entry, inputController = Enlisted ()
	local attacker = FakePlayer ("enemy")
	inputController:OnHurt (ply, attacker, 40, 60)
	T.eq (entry.soldier.hurtBy [1],       attacker,    "noticed whichever way it faces")
	T.eq (entry.intention.events [1] [1], "OnInjured", "its orders told")
	T.eq (entry.intention.events [1] [2], attacker,    "by whom")
	T.eq (entry.intention.events [1] [3], 60,          "how much")
	inputController:OnHurt (ply, ply, 30, 10)
	T.eq (#entry.soldier.hurtBy,   1, "not itself")
	T.eq (#entry.intention.events, 2, "its orders told all the same")

	local idle, idleController = Made ()
	T.eq (pcall (idleController.OnHurt, idleController, idle, attacker, 40, 60), true, "not enlisted: nothing to tell")
end)

T.test ("killed, the war hears it fell and discharges it; not enlisted, it hears nothing", function ()
	local ply, _, inputController = Enlisted ()
	local attacker = FakePlayer ("enemy")
	war.told = {}
	inputController:OnDied (ply, "inflictor", attacker)
	T.eq (war.told [1] and war.told [1] [1], "Fallen",    "fallen first")
	T.eq (war.told [1] and war.told [1] [2], ply,         "the player")
	T.eq (war.told [1] and war.told [1] [3], attacker,    "to whom")
	T.eq (war.told [2] and war.told [2] [1], "Discharge", "then discharged")

	local idle, idleController = Made ()
	war.told = {}
	idleController:OnDied (idle, "inflictor", attacker)
	T.eq (#war.told, 0, "not enlisted")
	inputController:Enlisted (ply, { soldier = {}, intention = {} })
	war.war, war.told = nil, {}
	inputController:OnDied (ply, "inflictor", attacker)
	war.war = {}
	T.eq (#war.told, 0, "no war")
end)

T.test ("on a map with no war director, a bot's life, keys and death tell nothing and load no feature", function ()
	local ply, _, inputController = Enlisted ()
	registered, timers, war.told, loads = nil, {}, {}, 0
	local cmd = FakeCmd ()
	local ok, err = pcall (function ()
		inputController:OnSpawn (ply)
		inputController:StartCommand (ply, cmd)
		inputController:OnHurt (ply, FakePlayer ("enemy"), 40, 60)
		inputController:OnDied (ply, "inflictor", FakePlayer ("enemy"))
	end)
	registered = war
	T.eq (ok,                  true, tostring (err))
	T.eq (#timers,             0,    "no enlistment deferred")
	T.eq (cmd.cleared.buttons, true, "nothing pressed")
	T.eq (#war.told,           0,    "nothing told")
	T.eq (loads,               0,    "no feature loaded")
	T.eq (FeaturesRequired (), "",   "none of the features' models required")
end)

T.test ("the class reaches the war through the library's two that load nothing", function ()
	local source = ReadFile ("addons/sandcastle/gamemodes/wetsands/entities/nextbots/" .. NAME .. "/init.lua")
	T.eq (source:find ("WS.Feature", 1, true),   nil, "no feature read")
	T.eq (source:find ("LoadDirector", 1, true), nil, "nor the library's loading door")
	T.eq (loads,                                 0,   "none loaded by the tests above")
end)

T.test ("its file loaded again (dev.reload) reaches the input controllers of the bots already in the game", function ()
	local ply, entry, inputController = Enlisted ()
	local reloaded = Load ()
	T.eq (inputController.StartCommand == reloaded.StartCommand, true,            "its new methods")
	T.eq (inputController.StartCommand == Class.StartCommand,    false,           "not the old")
	T.eq (inputController:Enlistment (ply),                      entry,           "its orders kept")
	T.eq (Player.InputController (ply),                          inputController, "the same input controller")
end)

-- A port is another object than the input controller, with the port class its metatable: unless
-- that table is kept and filled again in place, a reload reaches a bot's keys and not its port.
T.test ("its files loaded again reach a live bot's port: the port class is one table, filled again", function ()
	local before = rawget (Player.Get (NAME), "warPort")
	local port = setmetatable ({}, before)
	local hop, steer, legs, threat = port.Hop, port.Steer, port.LegsOrder, port.ThreatTier
	local reloaded = Load ()
	T.eq (rawequal (rawget (reloaded, "warPort"), before), true, "the same table on the class loaded again")
	T.eq (port.Hop ~= hop and port.Hop ~= nil,             true, "the live port's Hop is the second load's")
	T.eq (port.Steer ~= steer,                             true, "its port's own methods")
	T.eq (port.LegsOrder ~= legs,                          true, "its legs'")
	T.eq (port.ThreatTier ~= threat,                       true, "its threats'")
	T.eq (port.Hop == rawget (reloaded, "warPort").Hop,    true, "read off the class's")
	before.Stale = function () end
	T.eq (rawget (rawget (Load (), "warPort"), "Stale"), nil, "what a load no longer defines is gone")
end)

T.test ("it makes its own port: its marksmanship the difficulty's, shifted by its name's personality", function ()
	local Marksmanship, Personalities = T.require ("battle_brawlers.marksmanship"), system.personalities
	local name = Personalities.CharacterNames () [1]
	local ply = Player.Create (NAME, name)
	local inputController = Player.InputController (ply)
	difficulty = 3
	local soldier = inputController:CreateSoldierPort (ply, war, 2, false)
	local profile = Personalities.ProfileFor (name)
	local skill = Marksmanship.MarksmanshipFor (3, profile.skills)
	T.eq (getmetatable (soldier),           rawget (Player.Get (NAME), "warPort"), "a port of its class's")
	T.eq (soldier.ent,                      ply,                                   "over the player")
	T.eq (soldier.director,                 war,                                   "the director it asks")
	T.eq (soldier.team,                     2,                                     "its team")
	T.eq (soldier.profile,                  profile,                               "its name's personality")
	T.eq (soldier.skill.reaction,           skill.reaction,                        "its reaction")
	T.eq (soldier.reaction,                 skill.reaction,                        "which its pace reads")
	T.eq (soldier.sniper,                   false,                                 "no sniper")
	T.eq (type (soldier.vision.host.range), "number",                              "its sight made")
	difficulty = 0
	local easy = inputController:CreateSoldierPort (ply, war, 2, true)
	difficulty = 1
	local easySkill = Marksmanship.MarksmanshipFor (0, profile.skills)
	T.eq (easy.skill.reaction,                                easySkill.reaction, "read afresh: a vote reaches it")
	T.eq (easy.skill.reaction ~= soldier.skill.reaction,      true,               "the difficulty's own")
	T.eq (easy.sniper,                                        true,               "a sniper")
	T.eq (easy.vision.host.range > soldier.vision.host.range, true,               "which sees farther")
end)

T.test ("armed anew, its player class dresses and arms it, and its next look picks its weapon afresh", function ()
	local ply, entry, inputController = Enlisted ()
	entry.soldier.thresholds = { 100 }
	classRuns = {}
	inputController:EquipKit (ply)
	T.eq (table.concat (classRuns, " "), "SetModel Loadout", "its player class dresses and arms it")
	T.eq (entry.soldier.thresholds,      nil,                "whatever band it was in")
	local idle, idleController = Made ()
	classRuns = {}
	T.eq (pcall (idleController.EquipKit, idleController, idle), true, "not enlisted: dressed and armed all the same")
	T.eq (#classRuns,                                            2,    "by its player class")
end)

T.test ("its debug subject is its own: its intention's stack, its port's vision and vision parameters", function ()
	local ply, entry, inputController = Enlisted ()
	entry.intention.Stack = function () return { "BeachBotMonitor" } end
	local watched
	entry.intention.Watch = function (_, log) watched = log end
	local subject = inputController:DebugSubject (ply)
	local visionParameters = rawget (Player.Get (NAME), "warPort").VISION
	T.eq (subject:Stack () [1],           "BeachBotMonitor",    "its intention's stack")
	T.eq (subject:Vision (),              entry.soldier.vision, "its port's vision")
	T.eq (subject:GetVisionParameters (), visionParameters,     "its port class's vision parameters")
	T.eq (subject:Look (),                nil,                  "its head turns where its keys aim")
	T.eq (subject:PathWatch (),           nil,                  "its searches the mode's debugger's")
	subject:Watch ("log")
	T.eq (watched,                            "log",   "its intention watched")
	T.eq (inputController:DebugSubject (ply), subject, "one subject an enlistment")
	local idle, idleController = Made ()
	T.eq (idleController:DebugSubject (idle), nil, "not enlisted: none")
end)

-- The war director as CreateEnlistment reads it: its model, its registry of behaviours.
local function Directing ()
	local director = FakeWar ()
	director.behaviors = {}
	return director
end

T.test ("it makes its own enlistment: its port, its intention, the entry kept and started, then its legs", function ()
	local ply, inputController = Made ()
	local director, member = Directing (), { team = 2 }
	local enlisted = inputController.Enlisted
	function inputController:Enlisted (me, entry)
		EngineDid ("Enlisted")
		return enlisted (self, me, entry)
	end
	engine.did, legs = {}, nil
	local entry = inputController:CreateEnlistment (ply, director, 2, member)
	local soldier, intention = entry.soldier, entry.intention
	T.eq (table.concat (engine.did, ", "), "Enlisted, Start, EndGroup, Give", "kept, started, then its legs afresh")
	T.eq (inputController:Enlistment (ply), entry, "the entry it answers by")
	T.eq (getmetatable (soldier), rawget (Player.Get (NAME), "warPort"), "its port, of its class's")
	T.eq (soldier.director, director, "over the director")
	T.eq (soldier.team, 2, "on its team")
	T.eq (soldier.sniper, false, "no mission to snipe: no sniper")
	T.eq (soldier.legsOrder, nil, "and no order on its legs")
	T.eq (intention.variant, T.require ("entities.soldier.intention"), "the soldier's intention")
	T.eq (intention.config.war, director.war, "on the director's model")
	T.eq (intention.config.member, member, "its member the one handed in")
	T.eq (intention.config.behaviors, director.behaviors, "its behaviours the director's registry")
	T.eq (intention.actor, soldier, "over its port")
	T.eq (type (intention.behavior), "function", "run by the engine")
	T.eq (legs.ply == ply and legs.soldier == soldier and legs.engine == engine, true, "its legs' port its soldier's")
	T.eq (legs.action ~= nil, true, "at ease")
end)

T.test ("a sniper's mission, on its member, makes it a sniper with the mission its legs' order", function ()
	local ply, inputController = Made ()
	local mission = {}
	local entry = inputController:CreateEnlistment (ply, Directing (), 2, { team = 2, snipe = mission })
	T.eq (entry.soldier.sniper,    true,    "a sniper")
	T.eq (entry.soldier.legsOrder, mission, "its legs' order")
end)

T.test ("its enlistment ended, its tree is destroyed and its legs end after it", function ()
	local ply, inputController = Made ()
	local entry = inputController:CreateEnlistment (ply, Directing (), 2, { team = 2 })
	engine.did = {}
	inputController:EndEnlistment (ply, entry)
	T.eq (table.concat (engine.did, ", "), "Destroy, EndGroup", "its tree, then its legs")
	local gone, goneController = Made ()
	local last = goneController:CreateEnlistment (gone, Directing (), 2, { team = 2 })
	gone.gone = true
	engine.did = {}
	goneController:EndEnlistment (gone, last)
	T.eq (table.concat (engine.did, ", "), "Destroy", "a player gone has no legs to end")
end)

-- The hooks on EntityRemoved run in no order, so the engine's may have let the bot go before.
T.test ("let go by the engine first, its enlistment ends without an error; another error is raised", function ()
	local ply, inputController = Made ()
	local entry = inputController:CreateEnlistment (ply, Directing (), 2, { team = 2 })
	function entry.intention:Destroy () error ("player 1 was not made with player.CreateNextBot2") end
	engine.did = {}
	local ok, why = pcall (inputController.EndEnlistment, inputController, ply, entry)
	T.eq (ok,                              true,       "no error: " .. tostring (why))
	T.eq (table.concat (engine.did, ", "), "EndGroup", "its legs end")
	function entry.intention:Destroy () error ("an action's own") end
	ok, why = pcall (inputController.EndEnlistment, inputController, ply, entry)
	T.eq (ok,                                                      false, "another error")
	T.eq (tostring (why):find ("an action's own", 1, true) ~= nil, true,  "is raised as it was")
end)

T.test ("removed, the war discharges it while its input controller still answers", function ()
	local ply, _, inputController = Enlisted ()
	local reached
	local discharge = war.DischargeSoldier
	war.told = {}
	function war:DischargeSoldier (who)
		reached = Player.InputController (who)
		discharge (self, who)
	end
	gameHooks.EntityRemoved (ply)
	war.DischargeSoldier = discharge
	T.eq (war.told [1] and war.told [1] [1], "Discharge",     "discharged")
	T.eq (#war.told,                         1,               "once")
	T.eq (reached,                           inputController, "by its input controller")
	T.eq (Player.InputController (ply),      nil,             "which is then let go")
end)

T.test ("discharged, it has no orders until enlisted again", function ()
	local ply, entry, inputController = Enlisted ()
	T.eq (inputController:Enlistment (ply), entry, "its entry")
	inputController:Discharged (ply)
	T.eq (inputController:Enlistment (ply), nil, "none")
end)

T.test ("the war reaches a bot's input controller, handing it the player, never a method on the player", function ()
	local bots, enlist = ReadFile (BOTS), ReadFile (T.ROOT .. "battle_brawlers/sv_enlist.lua")
	T.eq (bots:find ("InputController (ply):LookAround (ply, now)", 1, true) ~= nil,    true, "its look")
	T.eq (bots:find ("InputController (ply):TellSight (ply,", 1, true) ~= nil,          true, "what it saw")
	T.eq (enlist:find ("InputController (ent):CreateEnlistment (ent,", 1, true) ~= nil, true, "its enlistment made")
	T.eq (enlist:find ("inputController:EndEnlistment (ent,", 1, true) ~= nil,          true, "and ended")
	-- the bot's branch of Enlist (an NPC's entity, not a player, makes its enlistment itself)
	local botBranch = assert (enlist:match ("\n\tif bot then\n.-\n\telse\n"), "Enlist's bot branch")
	local onPlayer = bots:find ("ply:LookAround", 1, true) or botBranch:find ("ent:CreateEnlistment", 1, true)
	T.eq (onPlayer, nil, "none on the player")
end)

T.finish ()
