-- tf_populator loaded in a fake GMod: the map's side of the waves, game_mvm's WORLD. It reads the
-- map's population file and carries out what the game asks: spawn points, invaders, a Tank, a
-- popfile's events. The waves themselves are game_mvm_test's and population_test's.
local T = dofile ("tests/harness.lua")

local ROOT = "addons/sandcastle/gamemodes/"
local SOURCE = ROOT .. "sandcastle/entities/entities/tf_populator.lua"
local RED, BLU = TEAM_RED, TEAM_BLUE

dofile (ROOT .. "sandcastle/gamemode/includes/modules/popfile.lua")

local POPFILE = [[
WaveSchedule
{
	Wave
	{
		WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Scout Health 650 Scale 1.5 } }
		WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Soldier } }
		WaveSpawn { TotalCount 1 Tank { Health 100 } }
		WaveSpawn { TotalCount 1 SentryGun { Level 1 } }
	}
}
]]

local function Player (name, teamIndex)
	local ply = { name = name, team = teamIndex, alive = false, spawns = 0 }
	function ply:Team () return self.team end
	function ply:Alive () return self.alive end
	function ply:Spawn ()
		self.alive = true
		self.spawns = self.spawns + 1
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

local function Proxy (spawn, teamIndex, disabled)
	local proxy = { spawn = spawn, team = teamIndex, disabled = disabled == true }
	function proxy:GetSpawn () return self.spawn end
	function proxy:IsDisabled () return self.disabled end
	function proxy:Serves (t) return not self.disabled and self.team == t end
	return proxy
end

-- tf_populator as the server loads it. w: players, named (the map's entities), proxies, files
-- (popfile text by name), map, rules, keyvalues, blocked (places a hull hits), routes (false: no
-- tank has one); and what it records: printed, messages, spawned (PopulationSpawned), traces,
-- made (entities created), sounds.
local function Load (w)
	w.players = w.players or {}
	w.named = w.named or { Named ("spawnbot", "the gate") }
	w.files = w.files or { ["scripts/population/mvm_test.pop"] = POPFILE }
	w.proxies = w.proxies or {}
	w.blocked = w.blocked or {}
	w.printed, w.messages, w.spawned, w.traces, w.made, w.sounds = {}, {}, {}, {}, {}, {}
	local world = { EmitSound = function (_, name, level) w.sounds [#w.sounds + 1] = { name, level } end }
	local env = setmetatable (
		{
			ENT = {},
			SERVER = true,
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
					function made:SetPopulation (order, teamIndex)
						self.order, self.team = order, teamIndex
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
				Run = function (event, a, b)
					if event == "PopulationSpawned" then w.spawned [#w.spawned + 1] = { ply = a, order = b } end
				end
			},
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
			IsValid = function (v) return v ~= nil end
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	local ent = setmetatable ({}, { __index = env.ENT })
	function ent:Remove () self.removed = true end
	for key, value in pairs (w.keyvalues or {}) do ent:KeyValue (key, value) end
	ent:Initialize ()
	return ent
end

-- The order of the population's wave 1, wave spawn n, for slot.
local function Order (ent, n, slot, place)
	local spawn = ent:GetPopulation ().waves [1].spawns [n]
	return { id = n, slot = slot, place = place, spawn = spawn, spawner = spawn.spawner }
end

T.test ("the populator outlives a round's map reset", function ()
	local w = {}
	Load (w)
	T.eq (w.preserved, "tf_populator")
end)

T.test ("the invaders are the players on the team the games' rules name", function ()
	local a, d = Player ("a", BLU), Player ("d", RED)
	local ent = Load ({ players = { a, d } })
	local invaders = ent:GetInvaders ()
	T.eq (#invaders,    1)
	T.eq (invaders [1], a)
end)

T.test ("an invader spawns at its place, as its spawner says, and others are told", function ()
	local a = Player ("a", BLU)
	local gate = Named ("spawnbot", "the gate")
	local w = { players = { a }, named = { gate } }
	local ent = Load (w)
	ent:SpawnInvader (Order (ent, 1, a, gate))
	T.eq (a.spawns, 1)
	T.eq (a.pos,    "the gate",           "at its place")
	T.eq (a.angles, "angles of spawnbot", "facing as it does")
	T.eq (a.health, 650,                  "with the spawner's health")
	T.eq (a.maxHealth, 650)
	T.eq (a.scale,           1.5, "and scale")
	T.eq (w.spawned [1].ply, a,   "and others told who spawned")
end)

T.test ("a robot the game gives no class of its own is its TF2 class, its spawner's health over it", function ()
	local a = Player ("a", BLU)
	local ent = Load ({ players = { a } })
	ent:SpawnInvader (Order (ent, 1, a, Named ("spawnbot", "the gate")))
	T.eq (a.class,     nil, "no player class set")
	T.eq (a.walkSpeed, 400, "a Scout's speed")
	T.eq (a.runSpeed,  400, "with no sprint")
	T.eq (a.health,    650, "the spawner's Health")
	ent:SpawnInvader (Order (ent, 2, a, Named ("spawnbot", "the gate")))
	T.eq (a.health, 200, "a Soldier with no Health has a Soldier's")
	T.eq (a.maxHealth, 200)
	T.eq (a.walkSpeed, 240)
end)

T.test ("a class the game names is the robot's, set before it spawns and left to it", function ()
	local a = Player ("a", BLU)
	local rules = { PopulationTeam = BLU, InvaderClass = function (class) return "player_tf_" .. class end }
	local ent = Load ({ players = { a }, rules = rules })
	ent:SpawnInvader (Order (ent, 1, a, Named ("spawnbot", "the gate")))
	T.eq (a.class,            "player_tf_scout", "the game's class for a Scout")
	T.eq (a.classBeforeSpawn, 0,                 "set before it spawned")
	T.eq (a.walkSpeed,        nil,               "its speed the class's")
	T.eq (a.health,           650,               "the spawner's Health over the class's")
end)

T.test ("a place is claimed only where a player fits, and not twice in a think", function ()
	local a = Player ("a", BLU)
	local gate, yard, dock = Named ("spawnbot", "the gate"), Named ("spawnbot", "the yard"), Named ("spawnbot", "the dock")
	local w = { players = { a }, named = { gate, yard, dock }, blocked = { ["the dock"] = true } }
	local ent = Load (w)
	local spawn = ent:GetPopulation ().waves [1].spawns [1]
	local taken = {}
	T.eq (ent:ClaimSpawnPlace (spawn, taken),        yard,                "where there is room")
	T.eq (ent:ClaimSpawnPlace (spawn, taken),        gate,                "the next another")
	T.eq (ent:ClaimSpawnPlace (spawn, taken),        nil,                 "and then none")
	T.eq (w.traces [1].mask ~= nil,                  true,                "traced against what stops a player")
	T.eq (w.traces [1].start,                        w.traces [1].endpos, "a hull where it stands")
	T.eq (w.traces [1].maxs.z > w.traces [1].mins.z, true,                "a body's height")
	a.alive, a.pos = true, "the yard"
	T.eq (ent:ClaimSpawnPlace (spawn, {}), gate, "a player stood on a place keeps the next off it")
end)

T.test ("a disabled spawn point is no place", function ()
	local gate = Named ("spawnbot", "the gate")
	local proxy = Proxy (gate, BLU, true)
	local ent = Load ({ named = { gate }, proxies = { proxy } })
	local spawn = ent:GetPopulation ().waves [1].spawns [1]
	T.eq (ent:ClaimSpawnPlace (spawn, {}), nil, "disabled")
	proxy.disabled = false
	T.eq (ent:ClaimSpawnPlace (spawn, {}), gate, "enabled, it is used")
end)

T.test ("a wave spawn naming no place uses the invaders' team spawns", function ()
	local red, blu = Named ("r", "red base"), Named ("b", "blu base")
	local ent = Load ({ named = { red, blu }, proxies = { Proxy (red, RED), Proxy (blu, BLU) } })
	local spawn = ent:GetPopulation ().waves [1].spawns [3]
	T.eq (ent:ClaimSpawnPlace (spawn, {}), blu)
end)

T.test ("a popfile's Tank is a tank_boss on the invaders' team", function ()
	local w = {}
	local ent = Load (w)
	local order = Order (ent, 3)
	local tank = ent:SpawnObject (order)
	T.eq (tank, w.made [1], "what it made")
	T.eq (tank.class, "tank_boss")
	T.eq (tank.order, order, "made as its order says")
	T.eq (tank.team,    BLU)
	T.eq (tank.spawned, true)
end)

T.test ("what is not made is said once a kind: a SentryGun, a Tank on a map with no path_track", function ()
	local w = { routes = false }
	local ent = Load (w)
	T.eq (ent:SpawnObject (Order (ent, 3)), nil)
	T.eq (w.made [1].removed, true, "the tank made goes")
	T.eq (ent:SpawnObject (Order (ent, 3)), nil)
	T.eq (ent:SpawnObject (Order (ent, 4)), nil)
	T.eq (#w.printed, 2, "a Tank, a SentryGun")
end)

T.test ("a popfile's event is fired on the map's entities of its name, a sound for everyone", function ()
	local relay = Named ("relay", "somewhere")
	local w = { named = { relay } }
	local ent = Load (w)
	ent:FireOutput ({ target = "relay", action = "Trigger", delay = 2 })
	T.eq (relay.fired [1] [1], "Trigger")
	T.eq (relay.fired [1] [3], 2)
	ent:BroadcastSound ("Announcer.Incoming")
	T.eq (w.sounds [1] [1], "Announcer.Incoming")
	T.eq (w.sounds [1] [2], 0, "heard everywhere")
end)

T.test ("an invader alive as its wave ended is killed", function ()
	local a = Player ("a", BLU)
	local ent = Load ({ players = { a } })
	a.alive = true
	ent:KillInvader (a)
	T.eq (a.alive, false)
end)

T.test ("the popfile is the one its keyvalue names", function ()
	local other = "WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Pyro Health 9 } } } }"
	local w = { keyvalues = { popfile = "hard" }, files = { ["scripts/population/hard.pop"] = other } }
	local ent = Load (w)
	T.eq (ent:GetPopulation ().waves [1].spawns [1].spawner.health, 9, "scripts/population/hard.pop")
end)

T.test ("a popfile's #base is read from beside it", function ()
	local base = "WaveSchedule { Templates { T_Big { Class Heavy Health 5000 } } }"
	local popfile = "#base robot_standard.pop\n"
		.. "WaveSchedule { Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Template T_Big } } } }"
	local w =
	{
		files =
		{
			["scripts/population/mvm_test.pop"] = popfile,
			["scripts/population/robot_standard.pop"] = base
		}
	}
	local ent = Load (w)
	T.eq (ent:GetPopulation ().waves [1].spawns [1].spawner.health, 5000)
end)

T.test ("on a map with no popfile, or a bad one, it says so and removes itself", function ()
	local w = { files = {} }
	local ent = Load (w)
	T.eq (#w.printed, 1)
	T.eq (w.printed [1]:find ("mvm_test", 1, true) ~= nil, true, "naming what it looked for")
	T.eq (ent.removed, true)
	w = { files = { ["scripts/population/mvm_test.pop"] = "WaveSchedule { Wave { WaveSpawn { TFBot { Bogus 1 } } } }" } }
	ent = Load (w)
	T.eq (w.printed [1]:find ("Bogus", 1, true) ~= nil, true, "the reader's refusal")
	T.eq (ent.removed, true)
end)

T.test ("what the reader warns of is said, and the population kept all the same", function ()
	local popfile = "WaveSchedule { Bogus 1 Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Scout } } } }"
	local w = { files = { ["scripts/population/mvm_test.pop"] = popfile } }
	local ent = Load (w)
	T.eq (#w.messages, 1)
	T.eq (w.messages [1]:find ("Bogus", 1, true) ~= nil,        true, "the warning")
	T.eq (w.messages [1]:find ("mvm_test.pop", 1, true) ~= nil, true, "and its file")
	T.eq (#w.printed,                                           0,    "no error")
	T.eq (#ent:GetPopulation ().waves, 1)
end)

T.finish ()
