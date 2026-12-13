-- tf_populator loaded in a fake GMod: a popfile's waves carried out on the map's players. The
-- population's rules are population_test's and populator_test's; here, the entity as their world.
local T = dofile ("tests/harness.lua")

local ROOT = "addons/sandcastle/gamemodes/"
local SOURCE = ROOT .. "sandcastle/entities/entities/tf_populator.lua"
local RED, BLU = TEAM_RED, TEAM_BLUE

local POPFILE = [[
WaveSchedule
{
	Wave
	{
		StartWaveOutput { Target wave_start_relay Action Trigger }
		WaveSpawn
		{
			Where spawnbot
			TotalCount 2
			MaxActive 2
			SpawnCount 1
			FirstSpawnWarningSound "Announcer.Incoming"
			TFBot { Class Scout Health 650 Scale 1.5 }
		}
	}
	Wave
	{
		WaveSpawn
		{
			Where spawnbot
			TotalCount 1
			TFBot { Class Soldier }
		}
	}
}
]]

local function Player (name, teamIndex)
	local ply = { name = name, team = teamIndex, alive = false, spawns = 0 }
	function ply:Team () return self.team end
	function ply:Alive () return self.alive end
	function ply:Nick () return self.name end
	function ply:Spawn ()
		self.alive = true
		self.spawns = self.spawns + 1
		self.world.hooks.PlayerSpawn (self)
	end
	function ply:KillSilent () self.alive = false end
	function ply:SetPos (pos) self.pos = pos end
	function ply:SetEyeAngles (angles) self.angles = angles end
	function ply:SetHealth (health) self.health = health end
	function ply:SetMaxHealth (health) self.maxHealth = health end
	function ply:SetModelScale (scale) self.scale = scale end
	function ply:SetWalkSpeed (speed) self.walkSpeed = speed end
	function ply:SetRunSpeed (speed) self.runSpeed = speed end
	return ply
end

local function Named (name, pos)
	local ent = { name = name, pos = pos, fired = {} }
	function ent:GetPos () return self.pos end
	function ent:GetAngles () return "angles of " .. self.name end
	function ent:Fire (action, param, delay) self.fired [#self.fired + 1] = { action, param, delay } end
	return ent
end

-- tf_populator as the server loads it. w: players, named (the map's entities), files (popfile
-- text by name), map, rules, keyvalues, gameplay, now; and what it records: hooks, sounds,
-- printed, done (the PopulationWaveDone hooks run), spawned (PopulationSpawned).
local function Load (w)
	w.players = w.players or {}
	w.named = w.named or { Named ("spawnbot", "the gate") }
	w.files = w.files or { ["scripts/population/mvm_test.pop"] = POPFILE }
	w.now = w.now or 0
	w.hooks, w.sounds, w.printed, w.done, w.spawned, w.proxies = {}, {}, {}, {}, {}, w.proxies or {}
	w.messages, w.traces, w.blocked, w.made = {}, {}, w.blocked or {}, {}
	if w.gameplay == nil then w.gameplay = true end
	for _, ply in ipairs (w.players) do ply.world = w end
	local world = { EmitSound = function (_, name, level) w.sounds [#w.sounds + 1] = { name, level } end }
	local env
	env = setmetatable (
		{
			ENT = {},
			SERVER = true,
			include = function (path) return setfenv (assert (loadfile (ROOT .. path)), env) () end,
			round_manager = { Preserve = function (class) w.preserved = class end },
			game_manager =
			{
				GetCurrentScenario = function ()
					return { GetRules = function () return w.rules or { PopulationTeam = BLU } end }
				end
			},
			game = { GetMap = function () return w.map or "mvm_test" end, GetWorld = function () return world end },
			file = { Read = function (path, where) return where == "GAME" and w.files [path] or nil end },
			team =
			{
				GetPlayers = function (t)
					local on = {}
					for _, ply in ipairs (w.players) do if ply.team == t then on [#on + 1] = ply end end
					return on
				end
			},
			ents =
			{
				-- a tank_boss, made with a route where w.routes is not false
				Create = function (class)
					local made = { class = class, spawned = false, removed = false }
					function made:SetPopulation (populator, order)
						self.populator, self.order = populator, order
						return w.routes ~= false
					end
					function made:Spawn () self.spawned = true end
					function made:Remove () self.removed = true end
					w.made [#w.made + 1] = made
					return made
				end,
				FindByName = function (name)
					local found = {}
					for _, ent in ipairs (w.named) do if ent.name == name then found [#found + 1] = ent end end
					return found
				end
			},
			scripted_ents =
			{
				GetMember = function (_, member)
					if member == "All" then return function () return w.proxies end end
					return function (spawn)
						for _, proxy in ipairs (w.proxies) do if proxy.spawn == spawn then return proxy end end
					end
				end
			},
			hook =
			{
				Add = function (event, id, fn) w.hooks [event] = function (...) return fn (id, ...) end end,
				Run = function (event, a, b, c)
					if event == "PopulationWaveDone" then w.done [#w.done + 1] = { wave = b, over = c } end
					if event == "PopulationSpawned" then w.spawned [#w.spawned + 1] = { ply = a, order = b } end
				end
			},
			timer = { Simple = function (_, fn) fn () end },
			player_manager =
			{
				SetPlayerClass = function (ply, class) ply.class, ply.classBeforeSpawn = class, ply.spawns end
			},
			Vector = function (x, y, z) return { x = x, y = y, z = z } end,
			MASK_PLAYERSOLID = 33636363,
			-- a hull traced where it stands hits a place w.blocked names, or a living player there
			util =
			{
				TraceHull = function (trace)
					w.traces [#w.traces + 1] = trace
					local hit = w.blocked [trace.start] == true
					for _, ply in ipairs (w.players) do
						if ply.alive and ply.pos == trace.start then hit = true end
					end
					return { Hit = hit, StartSolid = hit }
				end
			},
			math = setmetatable ({ random = function (low) return low end }, { __index = math }),
			ErrorNoHalt = function (text) w.printed [#w.printed + 1] = text end,
			MsgN = function (...) w.messages [#w.messages + 1] = table.concat ({ ... }) end,
			CurTime = function () return w.now end,
			ROUND_ACTIVE = 2,
			IsValid = function (v) return v ~= nil end,
			GAMEMODE =
			{
				IsGameplay = function () return w.gameplay end,
				GetRoundState = function () return w.round or 2 end,
				Include = function (_, name) return env.include ("sandcastle/gamemode/includes/" .. name .. ".lua") end
			}
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	local ent = setmetatable ({}, { __index = env.ENT })
	function ent:NextThink (at) self.nextThink = at end
	function ent:Remove () self.removed = true end
	for key, value in pairs (w.keyvalues or {}) do ent:KeyValue (key, value) end
	ent:Initialize ()
	return ent
end

local function Proxy (spawn, teamIndex, disabled)
	local proxy = { spawn = spawn, team = teamIndex, disabled = disabled == true }
	function proxy:GetSpawn () return self.spawn end
	function proxy:IsDisabled () return self.disabled end
	function proxy:Serves (t) return not self.disabled and self.team == t end
	return proxy
end

T.test ("the populator outlives a round's map reset", function ()
	local w = {}
	Load (w)
	T.eq (w.preserved, "tf_populator")
end)

T.test ("a wave begun spawns the map's invaders where the popfile says, as its spawner says", function ()
	local a, b, defender = Player ("a", BLU), Player ("b", BLU), Player ("d", RED)
	local relay = Named ("wave_start_relay", "nowhere")
	local w = { players = { a, b, defender }, named = { Named ("spawnbot", "the gate"), relay } }
	local ent = Load (w)
	ent:Think ()
	T.eq (a.spawns, 0, "nothing before a wave begins")
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.spawns, 1,                    "the first in line")
	T.eq (a.pos,    "the gate",           "at the spawn the wave spawn names")
	T.eq (a.angles, "angles of spawnbot", "facing as it does")
	T.eq (a.health, 650,                  "with the spawner's health")
	T.eq (a.maxHealth, 650)
	T.eq (a.scale,         1.5, "and scale")
	T.eq (b.spawns,        0,   "one group an advance")
	T.eq (defender.spawns, 0,   "a defender is none of its business")
	T.eq (#relay.fired,    1,   "the wave's start output fired on the map")
	T.eq (relay.fired [1] [1], "Trigger")
	T.eq (w.sounds [1] [1],  "Announcer.Incoming", "its warning sounded")
	T.eq (w.sounds [1] [2],  0,                    "everywhere")
	T.eq (w.spawned [1].ply, a,                    "and others told who spawned")
	T.eq (ent:GetOrder (a) ~= nil, true)
	T.eq (ent.nextThink > w.now, true, "it thinks again")
end)

T.test ("a wave ends once its invaders are dead, and the schedule with its last", function ()
	local a = Player ("a", BLU)
	local w = { players = { a } }
	local ent = Load (w)
	ent:BeginWave ()
	for _ = 1, 2 do
		ent:Think ()
		T.eq (a.alive, true)
		a.alive = false
		w.hooks.PlayerDeath (a)
		w.now = w.now + 1
	end
	ent:Think ()
	T.eq (#w.done, 1, "the first wave is done")
	T.eq (w.done [1].wave, 1)
	T.eq (w.done [1].over, false)
	ent:BeginWave ()
	ent:Think ()
	a.alive = false
	w.hooks.PlayerSilentDeath (a)
	ent:Think ()
	T.eq (w.done [2].wave, 2)
	T.eq (w.done [2].over, true, "and the schedule with the second")
end)

T.test ("an invader who spawns holding no order is put down again", function ()
	local a, defender = Player ("a", BLU), Player ("d", RED)
	local w = { players = { a, defender } }
	Load (w)
	a:Spawn ()
	defender:Spawn ()
	T.eq (a.alive, false, "the invaders spawn by the popfile alone")
	T.eq (defender.alive, true)
end)

T.test ("a robot the game gives no class of its own is its TF2 class, its spawner's health over it", function ()
	local a = Player ("a", BLU)
	local w = { players = { a } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.class,     nil, "no player class set")
	T.eq (a.walkSpeed, 400, "a Scout's speed")
	T.eq (a.runSpeed,  400, "with no sprint")
	T.eq (a.health,    650, "the spawner's Health")
	T.eq (a.maxHealth, 650)
	a.alive = false
	w.hooks.PlayerDeath (a)
	w.now = w.now + 1
	ent:Think ()
	a.alive = false
	w.hooks.PlayerDeath (a)
	w.now = w.now + 1
	ent:Think ()
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.health, 200, "a Soldier with no Health has a Soldier's")
	T.eq (a.maxHealth, 200)
	T.eq (a.walkSpeed, 240)
end)

T.test ("a class the game names is the robot's, set before it spawns and left to it", function ()
	local a = Player ("a", BLU)
	local rules = { PopulationTeam = BLU, InvaderClass = function (class) return "player_tf_" .. class end }
	local w = { players = { a }, rules = rules }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.class,            "player_tf_scout", "the game's class for a Scout")
	T.eq (a.classBeforeSpawn, 0,                 "set before it spawned")
	T.eq (a.walkSpeed,        nil,               "its speed the class's")
	T.eq (a.health,           650,               "the spawner's Health over the class's")
end)

T.test ("a dead invader waits for the popfile, never respawning by itself", function ()
	local a, defender = Player ("a", BLU), Player ("d", RED)
	local w = { players = { a, defender } }
	Load (w)
	T.eq (w.hooks.PlayerDeathThink (a),        false, "the invader stays down, whatever the round's state")
	T.eq (w.hooks.PlayerDeathThink (defender), nil,   "a defender respawns as the gamemode says")
	w.gameplay = false
	T.eq (w.hooks.PlayerDeathThink (a), nil, "and anyone outside gameplay")
end)

T.test ("outside gameplay nobody is put down and nothing runs", function ()
	local a = Player ("a", BLU)
	local w = { players = { a }, gameplay = false }
	local ent = Load (w)
	a:Spawn ()
	T.eq (a.alive, true)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.spawns, 1, "no spawn of the wave's")
end)

T.test ("a wave spawn with nowhere to spawn waits for a place", function ()
	local a = Player ("a", BLU)
	local gate = Named ("spawnbot", "the gate")
	local proxy = Proxy (gate, BLU, true)
	local w = { players = { a }, named = { gate }, proxies = { proxy } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.spawns, 0, "its spawn point is disabled")
	proxy.disabled = false
	ent:Think ()
	T.eq (a.spawns, 1, "enabled, it is used")
end)

-- A popfile whose one wave spawns count Scouts at spawnbot, all at once.
local function Crowd (count)
	return ("WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount %d SpawnCount %d MaxActive %d "
		.. "TFBot { Class Scout } } } }"):format (count, count, count)
end

T.test ("a spawn point a player does not fit at is passed over", function ()
	local a = Player ("a", BLU)
	local gate, yard = Named ("spawnbot", "the gate"), Named ("spawnbot", "the yard")
	local w = { players = { a }, named = { gate, yard }, blocked = { ["the gate"] = true } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.pos,                                     "the yard",          "where there is room")
	T.eq (w.traces [1].mask ~= nil,                  true,                "traced against what stops a player")
	T.eq (w.traces [1].start,                        w.traces [1].endpos, "a hull where it stands")
	T.eq (w.traces [1].maxs.z > w.traces [1].mins.z, true,                "a body's height")
end)

T.test ("invaders spawned at once each have a place of their own, the rest waiting for room", function ()
	local a, b, c = Player ("a", BLU), Player ("b", BLU), Player ("c", BLU)
	local w =
	{
		players = { a, b, c },
		named = { Named ("spawnbot", "the gate"), Named ("spawnbot", "the yard") },
		files = { ["scripts/population/mvm_test.pop"] = Crowd (3) }
	}
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.pos,    "the yard", "the first")
	T.eq (b.pos,    "the gate", "the second where the first is not")
	T.eq (c.spawns, 0,          "the third with nowhere to go")
	w.now = w.now + 1
	ent:Think ()
	T.eq (c.spawns, 0, "nor while both are stood on")
	a.alive = false
	w.hooks.PlayerDeath (a)
	w.now = w.now + 1
	ent:Think ()
	T.eq (c.pos, "the yard", "once one is free")
end)

T.test ("a wave spawn naming no place uses the invaders' team spawns", function ()
	local popfile = "WaveSchedule { Wave { WaveSpawn { TotalCount 1 TFBot { Class Scout } } } }"
	local a = Player ("a", BLU)
	local red, blu = Named ("r", "red base"), Named ("b", "blu base")
	local w =
	{
		players = { a },
		named = { red, blu },
		proxies = { Proxy (red, RED), Proxy (blu, BLU) },
		files = { ["scripts/population/mvm_test.pop"] = popfile }
	}
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.pos, "blu base")
end)

T.test ("a wave lost is begun again from its start, its invaders killed", function ()
	local a = Player ("a", BLU)
	local w = { players = { a } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	ent:LoseWave ()
	T.eq (a.alive,          false)
	T.eq (ent:GetOrder (a), nil)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.spawns, 2, "the same wave again")
	T.eq (#w.done, 0)
end)

T.test ("a round reset after the schedule ended starts it over", function ()
	local popfile = "WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Scout } } } }"
	local a = Player ("a", BLU)
	local w = { players = { a }, files = { ["scripts/population/mvm_test.pop"] = popfile } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	a.alive = false
	w.hooks.PlayerDeath (a)
	ent:Think ()
	T.eq (w.done [1].over, true)
	ent:ResetRound ()
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.spawns, 2, "wave 1 once more")
end)

T.test ("the popfile is the one its keyvalue names", function ()
	local other = "WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Pyro Health 9 } } } }"
	local a = Player ("a", BLU)
	local w = { players = { a }, keyvalues = { popfile = "hard" }, files = { ["scripts/population/hard.pop"] = other } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.health, 9, "scripts/population/hard.pop")
end)

T.test ("a popfile's #base is read from beside it", function ()
	local base = "WaveSchedule { Templates { T_Big { Class Heavy Health 5000 } } }"
	local popfile = "#base robot_standard.pop\n"
		.. "WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Template T_Big } } } }"
	local a = Player ("a", BLU)
	local w =
	{
		players = { a },
		files =
		{
			["scripts/population/mvm_test.pop"] = popfile,
			["scripts/population/robot_standard.pop"] = base
		}
	}
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.health, 5000)
end)

T.test ("on a map with no popfile, or a bad one, it says so and removes itself", function ()
	local w = { files = {} }
	local ent = Load (w)
	T.eq (#w.printed, 1)
	T.eq (w.printed [1]:find ("mvm_test", 1, true) ~= nil, true, "naming what it looked for")
	T.eq (ent.removed, true)
	T.eq (w.hooks.PlayerSpawn, nil, "listening to nothing")

	w = { files = { ["scripts/population/mvm_test.pop"] = "WaveSchedule { Wave { WaveSpawn { TFBot { Bogus 1 } } } }" } }
	ent = Load (w)
	T.eq (w.printed [1]:find ("Bogus", 1, true) ~= nil, true, "the reader's refusal")
	T.eq (ent.removed, true)
end)

T.test ("what the reader warns of is said, and the waves run all the same", function ()
	local popfile = "WaveSchedule { Bogus 1 Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Scout } } } }"
	local a = Player ("a", BLU)
	local w = { players = { a }, files = { ["scripts/population/mvm_test.pop"] = popfile } }
	local ent = Load (w)
	T.eq (#w.messages, 1)
	T.eq (w.messages [1]:find ("Bogus", 1, true) ~= nil,        true, "the warning")
	T.eq (w.messages [1]:find ("mvm_test.pop", 1, true) ~= nil, true, "and its file")
	T.eq (#w.printed,                                           0,    "no error")
	ent:BeginWave ()
	ent:Think ()
	T.eq (a.spawns, 1)
end)

local TANKS_SOON = "WaveSchedule { Wave { WaveSpawn { TotalCount 1 Tank { Health 100 } } } }"

T.test ("the waves stand still while no round is played, as once a team has won it", function ()
	local w = { files = { ["scripts/population/mvm_test.pop"] = TANKS_SOON } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	w.round = 3
	ent:ObjectDied (w.made [1].order.id)
	w.now = w.now + 1
	ent:Think ()
	T.eq (#w.done, 0, "a tank blown up at the hatch as its team wins ends no wave")
	ent:ResetRound ()
	w.round = 2
	ent:BeginWave ()
	ent:Think ()
	T.eq (#w.made, 2, "the wave begun again, its tank with it")
end)

local TANKS = "WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount 2 SpawnCount 1 Tank { Health 100 } } } }"

T.test ("a popfile's Tank is a tank_boss on the map, its wave waiting for its death", function ()
	local w = { files = { ["scripts/population/mvm_test.pop"] = TANKS } }
	local ent = Load (w)
	ent:BeginWave ()
	ent:Think ()
	local tank = w.made [1]
	T.eq (tank.class, "tank_boss")
	T.eq (tank.populator, ent,  "its populator")
	T.eq (tank.spawned,   true, "made as its order says")
	for _ = 1, 3 do
		w.now = w.now + 1
		ent:Think ()
	end
	T.eq (#w.made, 2, "the next once its wave spawn's timer runs out")
	T.eq (#w.done, 0, "the wave waits on them")
	ent:ObjectDied (w.made [1].order.id)
	ent:ObjectDied (w.made [2].order.id)
	ent:Think ()
	T.eq (#w.done, 1, "and ends with them dead")
end)

T.test ("a Tank on a map with no path_track is said once, and its wave goes on without it", function ()
	local w = { files = { ["scripts/population/mvm_test.pop"] = TANKS }, routes = false }
	local ent = Load (w)
	ent:BeginWave ()
	for _ = 1, 4 do
		ent:Think ()
		w.now = w.now + 1
	end
	T.eq (w.made [1].removed, true, "the tank made goes")
	T.eq (#w.printed, 1)
	T.eq (#w.done, 1, "both dead at once")
end)

T.test ("a popfile's event is fired on the map's entities of its name", function ()
	local relay = Named ("relay", "somewhere")
	local w = { named = { relay } }
	local ent = Load (w)
	ent:FireOutput ({ target = "relay", action = "Trigger", delay = 2 })
	T.eq (relay.fired [1] [1], "Trigger")
	T.eq (relay.fired [1] [3], 2)
	ent:FireOutput (nil)
	T.eq (#relay.fired, 1, "a popfile naming none fires none")
end)

T.finish ()
