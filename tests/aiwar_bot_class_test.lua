-- The AI war's bot player as a NextBot2 player class (player_class/bot_soldier.lua): the quota
-- makes its bots of it, and the bot carries what was the war's hooks over every bot: its keys
-- each tick, a new life enlisted, hurt and killed. Over the real nextbot2.player, a fake engine
-- and a fake war.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player

local SOURCE = T.ROOT .. "player_class/bot_soldier.lua"
local QUOTA = T.ROOT .. "features/aiwar/sv_bot_quota.lua"
local BOTS = T.ROOT .. "features/aiwar/sv_bots.lua"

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
	local engine = { inserted = {}, puppeted = {} }
	function engine.Insert (bot, action, me) engine.inserted [#engine.inserted + 1] = action end
	function engine.End () end
	function engine.Stack () return {} end
	function engine.GroupStack () return {} end
	function engine.Actor (bot, kind) engine.puppeted [kind] = true return {} end
	return engine
end

-- The war as the class reaches it (WS.Feature ("aiwar")), recording what it is told.
local function FakeWar ()
	local war = { war = {}, paused = false, told = {} }
	function war:EnlistBot (ply) self.told [#self.told + 1] = { "EnlistBot", ply } end
	function war:Fallen (ply, attacker) self.told [#self.told + 1] = { "Fallen", ply, attacker } end
	function war:Discharge (ply) self.told [#self.told + 1] = { "Discharge", ply } end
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
local war = FakeWar ()
local timers = {}
local environment = setmetatable (
	{
		WS =
		{
			require = T.require,
			Feature = function (name)
				assert (name == "aiwar", "the class reaches the war alone, not " .. tostring (name))
				return war
			end
		},
		GetConVar = function (name)
			assert (name == "bot_mimic", "a convar the class does not read: " .. name)
			return { GetBool = function () return mimic end }
		end,
		timer = { Simple = function (delay, fn) timers [#timers + 1] = { delay = delay, fn = fn } end },
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		IsValid = function (ent) return ent ~= nil and ent.gone ~= true end
	}, { __index = _G })

local Class = setfenv (assert (loadfile (SOURCE)), environment) ()

local engine = FakeEngine ()
Player.Install (
	{
		CreateBot = function (name) return FakePlayer (name) end,
		Engine = engine,
		Now = function () return 1 end,
		Angle = function (p, y, r) return { p = p, y = y, r = r } end,
		RunConCommand = function () return true end,
		AddHook = function () end
	}
)

-- A bot of the class, and the entry the war enlisted it with: its soldier port and its orders.
local function Enlisted (driven)
	local ply = Player.Create (Class.NAME, "Bot")
	local entry =
	{
		soldier = { driven = driven, hurtBy = {}, vision = {} },
		npc = { events = {} }
	}
	function entry.soldier.vision:Hurt (attacker) entry.soldier.hurtBy [#entry.soldier.hurtBy + 1] = attacker end
	function entry.npc:Event (...) self.events [#self.events + 1] = { ... } end
	ply:Enlisted (entry)
	return ply, entry
end

T.test ("its class is on NextBot2's base, its tree left to the war and its components to the engine", function ()
	local before = #engine.inserted
	local ply = Player.Create (Class.NAME, "Bot")
	T.eq (Player.Of (ply),              Class.NAME,        "a bot of it")
	T.eq (#engine.inserted,             before,            "no root of its own: the war inserts each life's tree")
	T.eq (next (engine.puppeted),       nil,               "its components the engine's own")
	T.eq (rawget (Class.CLASS, "Base"), Player.ROOT_CLASS, "on base_nextbot_player")
end)

T.test ("the quota makes its bots of the class, and no hook of the war's reaches a bot", function ()
	local quota, bots = ReadFile (QUOTA), ReadFile (BOTS)
	T.eq (quota:find ("nextbot2.player.Create (", 1, true) ~= nil,               true, "made of the class")
	T.eq (quota:find ("player.CreateNextBot2 or player.CreateNextBot", 1, true), nil,  "not bare")
	for _, name in ipairs ({ "StartCommand", "PlayerSpawn", "PlayerHurt" }) do
		T.eq (bots:find ("hook.Add (\"" .. name .. "\"", 1, true), nil, name .. " is the class's")
	end
end)

T.test ("each tick, an undriven bot presses what its body means, a driven one is left to the engine", function ()
	local ply = Enlisted (false)
	local drove
	function ply:DriveKeys (cmd) drove = cmd end
	local cmd = FakeCmd ()
	ply:StartCommand (cmd)
	T.eq (cmd.cleared.buttons and cmd.cleared.movement, true, "the engine's own command cleared")
	T.eq (drove,                                        cmd,  "its keys pressed")

	local driven = Enlisted (true)
	function driven:DriveKeys () error ("a driven bot's keys are the engine's") end
	cmd = FakeCmd ()
	driven:StartCommand (cmd)
	T.eq (next (cmd.cleared), nil, "left as the engine made it")
end)

T.test ("a bot with no orders presses nothing, and bot_mimic leaves its keys to copy the host's", function ()
	local idle = Player.Create (Class.NAME, "Bot")
	function idle:DriveKeys () error ("no orders, no keys") end
	local cmd = FakeCmd ()
	idle:StartCommand (cmd)
	T.eq (cmd.cleared.buttons, true, "not enlisted: nothing pressed")

	local ply = Enlisted (false)
	function ply:DriveKeys () error ("paused, no keys") end
	war.paused = true
	cmd = FakeCmd ()
	ply:StartCommand (cmd)
	war.paused = false
	T.eq (cmd.cleared.buttons, true, "paused: nothing pressed")

	ply.alive = false
	cmd = FakeCmd ()
	ply:StartCommand (cmd)
	ply.alive = true
	T.eq (cmd.cleared.buttons, true, "dead: nothing pressed")

	mimic = true
	cmd = FakeCmd ()
	ply:StartCommand (cmd)
	mimic = false
	T.eq (next (cmd.cleared), nil, "bot_mimic: untouched")
end)

T.test ("a new life is enlisted on the next tick, after the gamemode's own spawn, while the war runs", function ()
	local ply = Player.Create (Class.NAME, "Bot")
	timers, war.told = {}, {}
	ply:OnSpawn ()
	T.eq (#timers,   1, "deferred")
	T.eq (#war.told, 0, "not yet")
	timers [1].fn ()
	T.eq (war.told [1] and war.told [1] [1], "EnlistBot", "enlisted")
	T.eq (war.told [1] and war.told [1] [2], ply,         "itself")

	timers, war.told = {}, {}
	ply:OnSpawn ()
	war.war = nil
	timers [1].fn ()
	war.war = {}
	T.eq (#war.told, 0, "the war over by then: not enlisted")
	ply.gone = true
	timers, war.told = {}, {}
	ply:OnSpawn ()
	timers [1].fn ()
	T.eq (#war.told, 0, "gone by then: not enlisted")

	local idle = Player.Create (Class.NAME, "Bot")
	war.war = nil
	timers = {}
	idle:OnSpawn ()
	war.war = {}
	T.eq (#timers,               0,    "no war: nothing")
	T.eq (idle.state.life.alive, true, "its life begun all the same (base_nextbot_player's)")
end)

T.test ("hurt, whoever hurt it is noticed and its orders hear it; hurting itself, only its orders", function ()
	local ply, entry = Enlisted (false)
	local attacker = FakePlayer ("enemy")
	ply:OnHurt (attacker, 40, 60)
	T.eq (entry.soldier.hurtBy [1], attacker,    "noticed whichever way it faces")
	T.eq (entry.npc.events [1] [1], "OnInjured", "its orders told")
	T.eq (entry.npc.events [1] [2], attacker,    "by whom")
	T.eq (entry.npc.events [1] [3], 60,          "how much")
	ply:OnHurt (ply, 30, 10)
	T.eq (#entry.soldier.hurtBy, 1, "not itself")
	T.eq (#entry.npc.events,     2, "its orders told all the same")

	local idle = Player.Create (Class.NAME, "Bot")
	T.eq (pcall (idle.OnHurt, idle, attacker, 40, 60), true, "not enlisted: nothing to tell")
end)

T.test ("killed, the war hears it fell and discharges it; not enlisted, it hears nothing", function ()
	local ply = Enlisted (false)
	local attacker = FakePlayer ("enemy")
	war.told = {}
	ply:OnDied ("inflictor", attacker)
	T.eq (war.told [1] and war.told [1] [1], "Fallen",    "fallen first")
	T.eq (war.told [1] and war.told [1] [3], attacker,    "to whom")
	T.eq (war.told [2] and war.told [2] [1], "Discharge", "then discharged")

	local idle = Player.Create (Class.NAME, "Bot")
	war.told = {}
	idle:OnDied ("inflictor", attacker)
	T.eq (#war.told, 0, "not enlisted")
	ply:Enlisted ({ soldier = {}, npc = {} })
	war.war, war.told = nil, {}
	ply:OnDied ("inflictor", attacker)
	war.war = {}
	T.eq (#war.told, 0, "no war")
end)

T.test ("its file run again (dev.reload) reaches the bots already in the game", function ()
	local ply, entry = Enlisted (false)
	local reloaded = setfenv (assert (loadfile (SOURCE)), environment) ()
	T.eq (ply.StartCommand == reloaded.CLASS.StartCommand, true,  "its new methods")
	T.eq (ply.StartCommand == Class.CLASS.StartCommand,    false, "not the old")
	T.eq (ply:Enlistment (),                               entry, "its orders kept")
end)

T.test ("discharged, it has no orders until enlisted again", function ()
	local ply, entry = Enlisted (false)
	T.eq (ply:Enlistment (), entry, "its entry")
	ply:Discharged ()
	T.eq (ply:Enlistment (), nil, "none")
end)

T.finish ()
