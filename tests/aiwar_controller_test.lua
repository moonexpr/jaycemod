-- The aiwar controller's own decisions (docs/aiwar-koth-cp.md §2.10): which
-- scenario a map's rounds mode starts, the field it assembles each think,
-- how the round's winner sets the phase, and the seams through which the
-- scenario drives allocation, setup gates, lanes and guard posts. The
-- controller runs here in a fake GMod: the engine calls it makes return
-- nothing found, and the features it reads (rounds, capture, npc,
-- gamemode) are fakes that record what they are asked.
local T = dofile ("tests/harness.lua")
local FP = dofile ("tests/fake_points.lua")
local AiWar = T.require ("battle_brawlers.model")
local Doctrine = T.require ("entities.soldier.doctrine")
local Base = T.require ("battle_brawlers.scenario")
local Payload = T.require ("battle_brawlers.scenario.payload")
local Freeform = T.require ("battle_brawlers.scenario.freeform")
local Posts = wartactics.posts
local Lanes = wartactics.lanes
local HL2Path = nextsoldier.locomotion.path_hl2
local Gamemode = T.GAMEMODE:Include ("match_start")
local Rounds = gameplay.rounds
local PayloadMode = T.GAMEMODE:Include ("payload/round")
local ControlPointsMode = T.GAMEMODE:Include ("round_rules/control_points")
local KothMode = T.GAMEMODE:Include ("round_rules/koth")
local STATE = T.require ("games.gameplay.rounds.state")
local Teams = gameplay.teams
local Slots = T.require ("battle_brawlers.slots")
local Squad = wartactics.squad
-- the real scenarios; tests of the controller alone swap in fakes
local REAL =
{
	[PayloadMode.Mode.NAME] = Payload,
	[ControlPointsMode.Mode.NAME] = T.require ("battle_brawlers.scenario.control_points"),
	[KothMode.Mode.NAME] = T.require ("battle_brawlers.scenario.koth")
}

local RED, BLUE, NOBODY = Teams.RED, Teams.BLUE, Teams.UNASSIGNED
local SOURCE = T.ROOT .. "battle_brawlers/sv.lua"
local NO_POINTS = "this map's round has no control points for the AI war to fight over"
local SOLDIERS = 8
local ZONE_INSET = 0.8 -- the controller's, docs/aiwar-koth-cp.md §2.4
local TEAM_SIZE = 8
local NOW = 100

-- Vectors ---------------------------------------------------------------------------

local Vec = {}
Vec.__index = Vec

local function Vector (x, y, z)
	return setmetatable (
		{
			x = x or 0,
			y = y or 0,
			z = z or 0
		}, Vec)
end

Vec.__add = function (a, b) return Vector (a.x + b.x, a.y + b.y, a.z + b.z) end
Vec.__sub = function (a, b) return Vector (a.x - b.x, a.y - b.y, a.z - b.z) end
Vec.__mul = function (a, b)
	if type (a) == "number" then a, b = b, a end
	return Vector (a.x * b, a.y * b, a.z * b)
end
Vec.__div = function (a, b) return Vector (a.x / b, a.y / b, a.z / b) end
function Vec:DistToSqr (o) return (self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 + (self.z - o.z) ^ 2 end
function Vec:Distance (o) return math.sqrt (self:DistToSqr (o)) end

local function Same (p, x, y, z, what)
	T.near (p.x, x, 1e-6, what .. " x")
	T.near (p.y, y, 1e-6, what .. " y")
	T.near (p.z, z, 1e-6, what .. " z")
end

-- Entities: a spawn point, a control point or a capture area.
local function Ent (pos, mins, maxs)
	return
	{
		GetPos = function () return pos end,
		GetAngles = function () return nil end,
		WorldSpaceAABB = function () return mins, maxs end
	}
end

-- The features the controller reads -------------------------------------------------

local function Timer (left, paused)
	return
	{
		TimeRemaining = function () return left end,
		Paused = function () return paused end
	}
end

-- w.timers: { hud = the HUD timer, [team] = the team's KOTH clock }, any of
-- them absent, or nil for none. A clock's entity is its team; the HUD
-- timer's is HUD_TIMER.
local HUD_TIMER = "hud timer"

local function FakeRounds (mode, w)
	local function Timers () return w.timers or {} end
	return
	{
		Mode = function () return mode end,
		InSuddenDeath = function () return w.suddenDeath == true end,
		CapEnableTime = function () return w.capEnableAt end,
		TeamClock = function (_, team) return Timers () [team] and team or nil end,
		TimerOf = function (_, ent) return ent == HUD_TIMER and Timers ().hud or Timers () [ent] end,
		HudTimer = function () return Timers ().hud and HUD_TIMER or nil end
	}
end

local function Hud (fields)
	return
	{
		owner = fields.owner or NOBODY,
		locked = fields.locked or false,
		unlockTime = fields.unlockTime or 0,
		capping = fields.capping or NOBODY,
		progress = fields.progress or 0,
		blocked = fields.blocked or false,
		redCanCap = fields.redCanCap or false,
		blueCanCap = fields.blueCanCap or false,
		inRound = fields.inRound ~= false,
		hidden = fields.hidden or false
	}
end

-- points: list of { ent, rank, hud, areas }.
local function FakeCapture (points)
	return
	{
		HudPoints = function ()
			local list = {}
			for i, p in ipairs (points) do
				list [i] =
				{
					point = p.ent,
					rank = p.rank,
					hud = p.hud
				}
			end
			return list
		end,
		AreaEntities = function (_, point)
			for _, p in ipairs (points) do
				if p.ent == point then return p.areas end
			end
			error ("not a point")
		end
	}
end

-- A fake map: its loaded features, round state and spawns, and what the
-- controller asked of it.
local function World ()
	local w =
	{
		features = {},
		order = {},
		routes = {},
		requests = {},
		hooks = {},
		notified = {},
		globals = {}, -- Global2 vars the controller set
		convarCallbacks = {}, -- convar name -> the controller's change callback
		active = true,
		state = STATE.RND_RUNNING,
		setup = false,
		overtime = false,
		now = NOW,
		-- each side's spawn, as FP.BASES
		spawns =
		{
			[RED] = { Ent (Vector (FP.BASES [RED].x, FP.BASES [RED].y, 0)) },
			[BLUE] = { Ent (Vector (FP.BASES [BLUE].x, FP.BASES [BLUE].y, 0)) }
		},
		navAreas = {},
		teamSize = TEAM_SIZE,
		bools = { ns_squads_auto_enabled = true },
		ints = { ns_squads_max = 3, ns_squads_min = 3 } -- the defaults
	}
	function w:Load (name, feature)
		self.features [name] = feature
		self.order [#self.order + 1] = name
	end
	w:Load ("npc_manager",
		{
			CheckNavMesh = function () end,
			SearchesRunning = function () return 0 end,
			BlockerGeneration = function () return w.blockerGeneration or 0 end,
			-- the areas changed since a generation; nil (the default) when not known
			BlockerChangesSince = function () return w.blockerChanges end,
			DoorWalls = function () return w.doorWalls or {} end,
			AreaBlocked = function (_, id) return (w.blockedAreas or {}) [id] == true end,
			SpawnRoomTeam = function (_, area) return area.room or 0 end,
			SetDisabledAreas = function (_, set) w.disabledAreas = set end
		}
	)
	w:Load ("gamemode",
		{
			Request = function (_, mode, source, _, story)
				w.requests [#w.requests + 1] =
				{
					mode = mode,
					source = source,
					story = story
				}
			end
		}
	)
	return w
end

local function Env (w)
	-- each load's registrations, keyed as GMod keys them (T.Wiring)
	local wiring = T.Wiring ()
	w.wiring = wiring
	-- the war's route requests (battle_brawlers.nav_routes), which search the gameplay unit's mesh: the
	-- fake records each, for a test to answer
	local navRoutes = { Request = function (request) w.routes [#w.routes + 1] = request end }
	local ws =
	{
		require = function (name)
			if name == "battle_brawlers.nav_routes" then return navRoutes end
			return T.require (name)
		end,
		Logger = function () return function () end end,
		LoaderFile = function (path) return T.ROOT .. path end,
		BulletSteps = T.require ("games.gameplay.combat.bullet_steps").New (),
		TEAM_RED = RED,
		TEAM_BLUE = BLUE,
		TEAM_UNASSIGNED = NOBODY,
		STATE = STATE,
		TeamName =
		{
			[RED] = "RED",
			[BLUE] = "BLU"
		},
		TeamOf = function (ply) return ply.team end,
		-- the admin notices it sends (ws.admin_notices), in order
		Notify = function (notices)
			for _, n in ipairs (notices) do w.notified [#w.notified + 1] = n.text end
		end,
		Active = function () return w.active end,
		-- every map's gamerules (WS.Rules): respawn waves at once unless a test sets one
		Rules =
		{
			RespawnsDisabled = function () return w.respawnsDisabled == true end,
			GetRespawnWaveMaxLength = function () return w.waveLength or 0 end
		},
		State = function () return w.state end,
		InSetup = function () return w.setup end,
		InOvertime = function () return w.overtime end,
		SpawnPoints = function (team) return w.spawns [team] end,
		NavMeshUsable = function () return w.navUsable ~= false end,
		SoldiersEnabled = function () return w.soldiersEnabled ~= false end,
		ServerIdle = function () return w.idle == true end,
		SetTeamMember = function () end,
		ClipMasks = function () return { solid = 5, brushes = 6 } end,
		-- a soldier's kind (ws/sh_aiwar.lua): a test soldier has none, so its class
		SoldierKind = function (ent) return ent:GetClass () end
	}
	local env =
	{
		WS = ws,
		Vector = Vector,
		-- the responserules addon's service; its own tests cover what is said
		ResponseRules =
		{
			Speaker = function () return {} end,
			Speak = function () return nil end
		},
		-- a convar the controller makes keeps its default
		CreateConVar = function (_, default)
			return
			{
				GetString = function () return default end,
				GetInt = function () return tonumber (default) end,
				GetBool = function () return default == "1" end
			}
		end,
		-- the team size is w.teamSize, every other convar a bool in w.bools
		GetConVar = function (name)
			if name == "ns_squads_max" or name == "ns_squads_min" then
				return { GetInt = function () return w.ints [name] end }
			end
			if name ~= "mp_aiwar_team_size" then
				return { GetBool = function () return w.bools [name] == true end }
			end
			return
			{
				GetInt = function () return w.teamSize end,
				SetInt = function (_, value) w.teamSize = value end
			}
		end,
		FCVAR_ARCHIVE = 128,
		FCVAR_NOTIFY = 256,
		cvars =
		{
			AddChangeCallback = function (name, fn, id)
				wiring.cvars.AddChangeCallback (name, fn, id)
				w.convarCallbacks [name] = fn
			end
		},
		D_HT = 1,
		D_FR = 2,
		D_LI = 3,
		D_NU = 4,
		MASK_SOLID = 1,
		MASK_SOLID_BRUSHONLY = 2,
		MASK_NPCSOLID = 3,
		MASK_NPCSOLID_BRUSHONLY = 4,
		MASK_PLAYERSOLID = 5,
		MASK_PLAYERSOLID_BRUSHONLY = 6,
		NULL = false,
		IsValid = function (v) return v ~= nil and v ~= false end,
		isfunction = function (v) return type (v) == "function" end,
		-- GMod's CompileFile, of a path the fake's WS.LoaderFile gave
		CompileFile = function (path) return (loadfile (path)) end,
		CurTime = function () return w.now end,
		SetGlobal2Bool = function () end,
		SetGlobal2Int = function (key, value) w.globals [key] = value end,
		SetGlobal2String = function (key, value) w.globals [key] = value end,
		concommand = wiring.concommand,
		hook =
		{
			Run = function (event)
				w.fired = w.fired or {}
				w.fired [#w.fired + 1] = event
			end,
			Add = function (event, id, fn)
				wiring.hook.Add (event, id, fn)
				w.hooks [event] = fn
			end
		},
		ents =
		{
			FindByClass = function () return {} end,
			GetAll = function () return {} end
		},
		player = { GetAll = function () return w.players or {} end },
		game = { MaxPlayers = function () return 32 end },
		util =
		{
			TraceLine = function () return { Hit = false } end,
			-- what a hull sweep hits: w.trace(t), else nothing
			TraceHull = function (t) return w.trace and w.trace (t) or { Hit = false } end
		},
		navmesh =
		{
			Find = function () return w.navAreas end,
			-- the area under a point: w.nearestArea(pos), else none
			GetNearestNavArea = function (pos) return w.nearestArea and w.nearestArea (pos) or nil end,
			GetNavAreaCount = function () return #w.navAreas end,
			GetAllNavAreas = function () return w.navAreas end,
			GetNavAreaByID = function (id)
				for _, area in ipairs (w.navAreas or {}) do if area:GetID () == id then return area end end
			end
		},
		table = setmetatable (
			{
				Count = function (t)
					local n = 0
					for _ in pairs (t) do n = n + 1 end
					return n
				end
			}, { __index = table })
	}
	-- the gamemode's plain libraries (the models the war reads: admin_notices, match_start), Sandcastle's own
	env.GAMEMODE = T.GAMEMODE
	-- the gameplay unit's parts the war reads, each the fake the map loaded (w:Load), and one not loaded
	-- a part that has not started, as on a map without it
	env.gameplay_system = setmetatable ({},
		{
			__index = function (_, part)
				local features = w.features
				if part == "Npcs" then return features.npc_manager end
				if part == "MatchStart" then
					return { Request = function (...) return features.gamemode:Request (...) end }
				end
				if part == "Rounds" then
					local rounds = features.rounds or {}
					rounds.Started = function () return features.rounds ~= nil end
					return rounds
				end
				if part == "Capture" then
					local capture = features.capture or {}
					capture.Started = function () return features.capture ~= nil end
					return capture
				end
				if part == "Flag" then
					local flag = features.flag or {}
					flag.started = features.flag ~= nil
					return flag
				end
				if part == "Hostage" then return features.hostage or { Snapshot = function () return {}, nil end } end
				error ("a part of the gameplay unit the fake lacks: " .. tostring (part), 2)
			end
		}
	)
	-- GMod's include of a file by its LUA path, run among the same globals (the soldier trait reads WS)
	env.include = function (path) return setfenv (assert (loadfile (T.File (path))), env) () end
	return setmetatable (env,
		{
			__index = function (_, name)
				local value = _G [name]
				if value == nil then error ("a GMod global the fake lacks: " .. name, 2) end
				return value
			end
		}
	)
end

-- A slot store kept in memory, holding `saved` to begin with.
local function MemoryStore (saved)
	return
	{
		saved = saved,
		Read = function (self) return self.saved end,
		Write = function (self, list) self.saved = list end
	}
end

-- A fresh controller on the fake map, its slot list kept in memory.
local function Load (w)
	local chunk = assert (loadfile (SOURCE))
	local env = Env (w)
	-- the map's battle_brawlers library, which the root registers its controller with
	w.director = T.BattleBrawlers ()
	rawset (env, "battle_brawlers", w.director)
	local controller = setfenv (chunk, env) ()
	controller.slotList.store = MemoryStore ()
	controller.hazardWatch.store = MemoryStore ()
	controller.PlaceSpawnBases = function ()
		if w.placeSpawnBases then return w.placeSpawnBases () end
		return 0
	end
	return controller
end

-- The root loaded again over a live controller, as dev.reload does (sandcastle_dev's sv_reload.lua):
-- its `local Controller = {` is the live table, the fresh literal's keys filling only those it
-- lacks.
local function Reload (w, live)
	local source, count = io.open (SOURCE):read ("*a"):gsub ("\nlocal Controller =%s*{", "\nlocal Controller = __dev_adopt {", 1)
	T.eq (count, 1, "the root has a controller literal to adopt")
	local env = Env (w)
	rawset (env, "battle_brawlers", w.director)
	rawset (env, "__dev_adopt",     function (fresh)
		for key, value in pairs (fresh) do
			if live [key] == nil then live [key] = value end
		end
		return live
	end)
	return setfenv (assert (loadstring (source, "@" .. SOURCE)), env) ()
end

-- A scenario variant standing in for package B's, registered for a rounds
-- mode: Brief puts parts.objectives(field) on the field; Stances,
-- Front and SetupAttacks answer from parts; Reset is counted.
local function FakeVariant (mode, parts)
	local V = wartactics.scenario.Scenario:Extend (mode.NAME)
	V.GUARDS_ALL_ROUND = parts.guardsAllRound or false
	function V:Brief (field)
		field.doctrine = Doctrine.PAYLOAD
		field.objectives = parts.objectives and parts.objectives (field) or nil
	end
	function V:Stances () return parts.stances or {}, parts.defense or {} end
	function V:Front (_, team) return parts.fronts and parts.fronts [team] end
	function V:SetupAttacks () return parts.attacks or {} end
	function V:Reset ()
		wartactics.scenario.Scenario.Reset (self)
		self.resets = (self.resets or 0) + 1
	end
	package.loaded [Base.VARIANTS [mode.NAME]] = { Scenario = V }
	return V
end

-- The mode's own scenario, package B's.
local function RealVariant (mode)
	package.loaded [Base.VARIANTS [mode.NAME]] = REAL [mode.NAME]
	return REAL [mode.NAME].Scenario
end

-- parts: a fake variant's (FakeVariant); nil for the mode's own.
local function Started (w, mode, parts)
	if parts then FakeVariant (mode, parts) elseif REAL [mode.NAME] then RealVariant (mode) end
	w:Load ("rounds", FakeRounds (mode, w))
	local controller = Load (w)
	T.eq (select (2, controller:Start ()), nil, "no refusal")
	return controller
end

-- Slots: each faction's size, and mp_aiwar_slots_* ----------------------------------

local function SlotIds (controller, team)
	local ids = {}
	for i, slot in ipairs (controller.slotList:Plan ():Slots (controller:FactionName (team))) do ids [i] = slot.id end
	return ids
end

T.test ("at a team size, every faction keeps that many slots, and the list is kept", function ()
	local w = World ()
	w.teamSize = 3
	local controller = Load (w)
	controller.slotList.store = MemoryStore ()
	local sizes = controller:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE],       "3 3", "three a side")
	T.eq (#controller.slotList.store.saved.Combine, 3,     "kept")
	w.teamSize = 1
	sizes = controller:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE], "1 1", "follows the team size")
end)

T.test ("setting a side's slot count sizes that side alone, and turns the team size to the slot list's", function ()
	local w = World ()
	w.teamSize = 2
	local controller = Load (w)
	controller:SetSlotCount (RED, 5)
	T.eq (w.teamSize, Slots.CUSTOM_SIZE, "the slot list rules")
	local sizes = controller:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE], "5 2", "RED has five")
	controller:SetSlotCount (BLUE, 0)
	sizes = controller:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE],       "5 0", "RED alone")
	T.eq (#controller.slotList.store.saved.Combine, 0,     "kept empty: BLU's faction, the Combine")
end)

T.test ("removing slots by id removes their soldiers, and sets that side's size", function ()
	local w = World ()
	w.teamSize = 3
	local controller = Load (w)
	controller:Sizes ()
	local removed = false
	controller.slotList:Plan ():Fill ("Resistance", { Remove = function () removed = true end, IsPlayer = function () return false end })
	local ids = SlotIds (controller, RED)
	local lines = controller:RemoveSlots ({ ids [1], ids [2], 99 })
	T.eq (removed,    true,              "the soldier in the first went with it")
	T.eq (w.teamSize, Slots.CUSTOM_SIZE, "the slot list rules")
	local sizes = controller:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE], "1 3",                               "RED has one left")
	T.eq (lines [3],                          "mp_aiwar_slots_remove: no slot 99", "an unknown slot is told")
end)

T.test ("pins are kept with the slot list, and read back on the next map", function ()
	local w = World ()
	w.teamSize = 2
	local controller = Load (w)
	controller.slotList.store = MemoryStore ()
	controller:Sizes ()
	local first = SlotIds (controller, RED) [1]
	T.eq (controller:PinSlots ("mp_aiwar_slots_leader", { first }, Squad.LEADER) [1], "mp_aiwar_slots_leader: slot " .. first .. " leader", "told")
	local saved = controller.slotList.store.saved
	w.teamSize = Slots.CUSTOM_SIZE
	local next = Load (w)
	next.slotList.store = MemoryStore (saved)
	local sizes = next:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE],                 "2 2",        "the same slots")
	T.eq (next.slotList:Plan ():Slots ("Resistance") [1].pin, Squad.LEADER, "the same pin, on RED's faction")
end)

-- A soldier the controller holds, with entity index `index`, whose DrGBase
-- AI can be turned off: an NPC, not a bot player.
local function FakeSoldier (index)
	return
	{
		EntIndex = function () return index end,
		IsPlayer = function () return false end,
		SetAIDisabled = function (self, off) self.aiOff = off end
	}
end

-- npc_nextsoldier's class (its folder entity) as the world w's server registers it: an NPC
-- soldier makes its own half of the soldier port, under the world's fakes.
local SOLDIER_ENTITY = "addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/init.lua"
local function SoldierClass (w)
	local env = Env (w)
	local models = { For = function () return { "models/player/soldier.mdl" } end }
	rawset (env, "WS",            setmetatable ({ PlayerModels = models }, { __index = env.WS }))
	rawset (env, "util",          setmetatable ({ PrecacheModel = function () end }, { __index = env.util }))
	rawset (env, "FindMetaTable", function () return {} end)
	rawset (env, "scripted_ents", { GetStored = function () end })
	rawset (env, "GAMEMODE",      T.GAMEMODE)
	rawset (env, "AddCSLuaFile",  function () end)
	return (T.LoadEntity (SOLDIER_ENTITY, env))
end

-- An npc_nextsoldier in the world w, with its per-bot state (base_nextbot2's).
local function NpcSoldier (index, w)
	local soldier = FakeSoldier (index)
	soldier.state = {}
	return setmetatable (soldier, { __index = SoldierClass (w) })
end

-- Bug: aiwar/sv.lua lost IsDoor in a refactor; every soldier held at one
-- spot raised "attempt to call global 'IsDoor'" each tick.
T.test ("a soldier held up by a door in its way finds the door", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	local door = Ent (Vector (50, 0, 0))
	door.GetClass = function () return "func_door" end
	local soldier = NpcSoldier (1, w)
	soldier.GetClass = function () return "npc_nextsoldier" end
	soldier.GetPos = function () return Vector (0, 0, 0) end
	soldier.IsNextBot = function () return false end
	soldier.SetFactionRelationship = function () end
	controller:Enlist (soldier, BLUE, false)
	w.trace = function () return { Hit = true, HitWorld = false, Entity = door } end
	T.eq (controller:Enlistment (soldier).soldier:DoorAhead ({ x = 100, y = 0, z = 0 }), door, "the door")
end)

-- A door that holds a soldier stands right before it: the sweep for one reaches 96 u toward its
-- target, not all the way (swept to a far target every tick, a few held soldiers took a whole tick).
T.test ("a held soldier sweeps for a door only within reach of it", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	local soldier = NpcSoldier (1, w)
	soldier.GetClass = function () return "npc_nextsoldier" end
	soldier.GetPos = function () return Vector (0, 0, 0) end
	soldier.IsNextBot = function () return false end
	soldier.SetFactionRelationship = function () end
	controller:Enlist (soldier, BLUE, false)
	local swept
	w.trace = function (t)
		swept = swept or t
		return { Hit = false }
	end
	T.eq (controller:Enlistment (soldier).soldier:DoorAhead ({ x = 3000, y = 0, z = 0 }), nil, "none")
	T.near (swept.endpos.x, 96, 1e-6, "swept 96 u toward it")
end)

-- The war director's port (Wetsands' battle_brawlers library): what a soldier asks and tells the
-- controller, which is the director.
T.test ("the controller answers the war director's port whole", function ()
	local controller = Load (World ())
	local ok, err = pcall (function () return T.BattleBrawlers ().PORT:Check (controller) end)
	T.eq (ok, true, tostring (err))
end)

T.test ("loaded, the war's root registers its controller as the war director; reloaded, the same one", function ()
	local w = World ()
	local controller = Load (w)
	T.eq (w.director.FindDirector (), controller, "registered as it loads")
	T.eq (w.director.IsRunning (),    false,      "no war yet")
	local ok, again = pcall (Reload, w, controller)
	T.eq (ok,                         true,       "reloaded: " .. tostring (again))
	T.eq (again,                      controller, "the reload adopts the live controller")
	T.eq (w.director.FindDirector (), controller, "and registers the same table")
end)

T.test ("a war started is running by the library, and ended is not", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	T.eq (w.director.IsRunning (), true, "started")
	controller.war = nil
	T.eq (w.director.IsRunning (), false, "its war gone")
end)

T.test ("the director says who is a soldier, which cart is a team's, a cart's seats, and whether it is paused", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	local soldier = NpcSoldier (1, w)
	soldier.GetClass = function () return "npc_nextsoldier" end
	soldier.GetPos = function () return Vector (0, 0, 0) end
	soldier.IsNextBot = function () return false end
	soldier.SetFactionRelationship = function () end
	soldier.Health = function () return 0 end
	T.eq (controller:IsSoldier (soldier), false, "before it is enlisted")
	controller:Enlist (soldier, BLUE, false)
	T.eq (controller:IsSoldier (soldier),           true,  "a soldier enlisted is one")
	T.eq (controller:IsSoldier (NpcSoldier (2, w)), false, "a stranger is not")
	controller:DischargeSoldier (soldier)
	T.eq (controller:IsSoldier (soldier), false, "discharged, no longer")

	T.eq (controller:FindCart (BLUE), nil, "no field read yet, no cart")
	local cart, other = {}, {}
	controller.cartEntities = { [BLUE] = cart }
	T.eq (controller:FindCart (BLUE), cart, "the field's cart for the team")
	T.eq (controller:FindCart (RED),  nil,  "none for the other")

	local seats = controller:FindSeats (cart)
	T.eq (type (seats),                          "table", "a cart's seats")
	T.eq (controller:FindSeats (cart),           seats,   "one table, asked twice")
	T.eq (controller:FindSeats (other) ~= seats, true,    "another cart's are another")
	T.eq (controller.seats [cart],               seats,   "kept in the root's seats")

	T.eq (controller:IsPaused (), false, "not paused")
	controller:SetPaused (true)
	T.eq (controller:IsPaused (), true, "paused")
	controller:SetPaused (false)
	T.eq (controller:IsPaused (), false, "freed")
end)

-- A bot player as the war enlists one: a player on a team, its input controller a fake that makes
-- and ends its enlistment as the war's bot class does (entities/nextbots/player_beachbot/), noting
-- in order what it is asked and what the war's roster and model say at that moment.
local function BotPlayer (index, team, controller, order)
	local port = {}
	function port:Stand () order [#order + 1] = "Stood" end
	function port:Unpose () end
	function port:RemoveScript () end
	local inputController = {}
	function inputController:CreateEnlistment (me, director, onTeam, member)
		local listed = director:IsSoldier (me) and "listed" or "unlisted"
		local known = director == controller and onTeam == team and member == controller.war:Member (me)
		order [#order + 1] = "CreateEnlistment " .. listed .. (known and "" or " with another's")
		self.member = member
		self.entry = { soldier = port, intention = {} }
		port.team = onTeam
		return self.entry
	end
	function inputController:Enlistment () return self.entry end
	function inputController:Discharged () order [#order + 1] = "Discharged" end
	function inputController:EndEnlistment (me, entry)
		local member = controller.war:Member (me) and "a member still" or "its member gone"
		order [#order + 1] = "EndEnlistment " .. (entry == self.entry and member or "of another's")
		self.entry = nil
	end
	return
	{
		team = team,
		inputController = inputController,
		EntIndex = function () return index end,
		IsPlayer = function () return true end,
		Alive = function () return true end,
		Health = function () return 100 end,
		Nick = function () return "Bot " .. index end,
		GetPos = function () return Vector (0, 0, 0) end
	}
end

-- run, with a bot player's input controller the one it carries and its player class the one named,
-- whose table is class (player_manager's: what a universe's class names its Role on; none for
-- mixed's, which say theirs in their names).
local function AmongBots (playerClass, run, class)
	local InputController = nextbot2.player.InputController
	local realBaseclass = baseclass
	nextbot2.player.InputController = function (ply) return ply.inputController end
	rawset (_G, "player_manager", { GetPlayerClass = function () return playerClass end })
	rawset (_G, "baseclass",      { Get = function (name) return name == playerClass and class or {} end })
	local ok, why = pcall (run)
	nextbot2.player.InputController = InputController
	rawset (_G, "player_manager", nil)
	rawset (_G, "baseclass",      realBaseclass)
	assert (ok, why)
end

-- The war's side of an enlistment and the body's, in order: the war lists the bot and hands its
-- class the member (a sniper's mission already on it), the class makes the rest, and only then is
-- its look a job of the calendar and its tree scheduled; discharged, its class ends what it made
-- last, once the war has let its member go.
T.test ("a bot's class makes its enlistment once the war lists it, and ends it once the war let it go", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	local order = {}
	local bot = BotPlayer (1, BLUE, controller, order)
	AmongBots ("player_combatant_soldier", function ()
		local jobs = controller.calendar:Report ()
		local looks, trees = jobs.looks.jobs, jobs.trees.jobs
		local scheduleTree = controller.ScheduleTree
		function controller:ScheduleTree (ent, entry)
			order [#order + 1] = entry == bot.inputController.entry and "Scheduled" or "Scheduled another's"
			return scheduleTree (self, ent, entry)
		end
		controller:Enlist (bot, BLUE, false)
		T.eq (table.concat (order, ", "), "CreateEnlistment listed, Scheduled", "listed, made by its class, then scheduled")
		T.eq (controller:Enlistment (bot), bot.inputController.entry, "the war reads the entry its class made")
		T.eq (bot.inputController.member.snipe, nil, "no sniper: no mission")
		T.eq (controller.calendar:Report ().looks.jobs, looks + 1, "its look a job of the calendar")
		T.eq (controller.calendar:Report ().trees.jobs, trees + 1, "its tree's too")
		for i = #order, 1, -1 do order [i] = nil end
		controller:DischargeSoldier (bot)
		T.eq (table.concat (order, ", "), "Stood, Discharged, EndEnlistment its member gone", "its class ends it last")
		T.eq (controller:IsSoldier (bot), false,                                              "off the roster")
	end)
end)

T.test ("a sniper-class bot is handed its mission on its member, before its class makes its enlistment", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	local order = {}
	local bot = BotPlayer (1, BLUE, controller, order)
	AmongBots ("player_combatant_sniper", function ()
		controller:Enlist (bot, BLUE, false)
		local member = bot.inputController.member
		T.eq (member.role,         AiWar.SNIPER,                      "it snipes")
		T.eq (type (member.snipe), "table",                           "its mission, as its class made its enlistment")
		T.eq (member.snipe,        controller.war:Member (bot).snipe, "the member's own")
	end)
end)

-- A universe's own class is no player_combatant_<role>: it snipes by the Role it names.
T.test ("a bot playing a universe's class snipes when its Role is the sniper's, and not otherwise", function ()
	for _, case in ipairs (
		{
			{ class = "player_cstrike_ct_marksman", role = "sniper", snipes = true },
			{ class = "player_cstrike_ct_rifleman", role = "soldier", snipes = false },
			{ class = "player_blackmesa_scientist", role = nil, snipes = false }
		}
	) do
		local w = World ()
		local controller = Started (w, PayloadMode.Mode)
		local bot = BotPlayer (1, BLUE, controller, {})
		AmongBots (case.class, function ()
			T.eq (controller:Sniper (bot), case.snipes, case.class .. " snipes")
			controller:Enlist (bot, BLUE, false)
			local member = bot.inputController.member
			T.eq (member.role == AiWar.SNIPER, case.snipes, case.class .. "'s job in the war")
			T.eq (member.snipe ~= nil,         case.snipes, case.class .. "'s mission")
		end, { Role = case.role })
	end
end)

-- Each soldier's tree is its own job of the calendar's "trees" system, not run inside the field's
-- think: told the time since it last ran (held to a second), while the war acts; it leaves once the
-- soldier is discharged.
T.test ("a soldier's tree is a job of its own on the calendar, while the war acts", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	local soldier = NpcSoldier (1, w)
	soldier.GetClass = function () return "npc_nextsoldier" end
	soldier.GetPos = function () return Vector (0, 0, 0) end
	soldier.IsNextBot = function () return false end
	soldier.SetFactionRelationship = function () end
	local before = controller.calendar:Report ().trees.jobs
	controller:Enlist (soldier, BLUE, false)
	T.eq (controller.calendar:Report ().trees.jobs, before + 1, "its job, in the trees system")
	local entry = controller:Enlistment (soldier)
	local told = {}
	entry.intention = { Update = function (_, interval) told [#told + 1] = interval end }
	controller.Acting = function () return true end
	entry.treeAt = 10
	T.eq (controller:TreeJob (soldier, entry, 10.25), nil,  "due again a period on")
	T.eq (told [1],                                   0.25, "told the time since it ran")
	controller:TreeJob (soldier, entry, 30)
	T.eq (told [2], 1, "a long wait held to a second")
	controller.Acting = function () return false end
	controller:TreeJob (soldier, entry, 30.25)
	T.eq (#told, 2, "not while the war does not act")
	controller.soldiers [soldier] = nil
	T.eq (controller:TreeJob (soldier, entry, 31), false, "discharged: the job leaves")
end)

-- A controller over a war of n BLU soldiers (entity indexes 1 to n).
local function Squadded (n)
	local w = World ()
	local controller = Load (w)
	controller.war = AiWar.War.New ()
	controller.war:Assign ({ [BLUE] = true })
	local ents = {}
	for i = 1, n do
		ents [i] = FakeSoldier (i)
		controller.war:Enlist (ents [i], BLUE, false)
		controller.soldiers [ents [i]] = true
	end
	return controller, ents, w
end

T.test ("pausing turns every soldier's AI off, and resuming on", function ()
	local controller, ents = Squadded (2)
	controller:SetPaused (true)
	T.eq (ents [1].aiOff and ents [2].aiOff, true, "off")
	T.eq (controller.paused,                 true, "paused")
	controller:SetPaused (false)
	T.eq (ents [1].aiOff or ents [2].aiOff, false, "on again")
end)

T.test ("an idle server pauses the war; a player joining resumes it, unless paused by hand", function ()
	local controller, ents, w = Squadded (2)
	w.idle = true
	w.hooks.ServerIdle ()
	T.eq (controller.paused,                 true, "idle: paused")
	T.eq (ents [1].aiOff and ents [2].aiOff, true, "every soldier's AI off")
	w.idle = false
	w.hooks.ServerActive ()
	T.eq (controller.paused,                false, "active: resumed")
	T.eq (ents [1].aiOff or ents [2].aiOff, false, "on again")
	w.bools.ns_soldiers_paused = true
	w.idle = true
	w.hooks.ServerIdle ()
	w.idle = false
	w.hooks.ServerActive ()
	T.eq (controller.paused, true, "ns_soldiers_paused keeps it paused")
end)

T.test ("a squad formed from soldiers by entity index is led by the first; others join it, and leave it", function ()
	local controller, ents = Squadded (6)
	controller:FormSquadOf ({ 3, 1, 2 })
	local leader = controller.war:Member (ents [3])
	T.eq (controller.war:Member (ents [1]).fireTeam, leader.fireTeam, "1 with 3")
	T.eq (Squad.Leader (leader.fireTeam),            leader,          "3 leads")
	controller:JoinSquadOf (3, { 4, 5 })
	T.eq (#controller.war:FireTeamMembers (leader.fireTeam), 5, "five in it")
	controller.war:SetAutoSquads (false)
	controller:LeaveSquadOf ({ 5 })
	T.eq (controller.war:Member (ents [5]).fireTeam,    nil, "5 solo")
	T.eq (controller:FormSquadOf ({ 9 }) [1],           "ns_squads_form: #9 is no soldier of the war", "an unknown soldier is told")
	T.eq (controller:JoinSquadOf (6, { 1 }) [1] ~= nil, true, "joining a soldier's squad when it is in one")
end)

T.test ("jobs given by hand must be the scenario's, and are handed back to the war", function ()
	local controller, ents = Squadded (2)
	controller.war:SetField ({ doctrine = { ROLES = { [AiWar.RAID] = {}, [AiWar.DEFEND] = {} } } })
	T.eq (table.concat (controller:Jobs (), " "), "defend raid", "the doctrine's jobs, sorted")
	controller:AssignJob (AiWar.RAID, { 1 })
	T.eq (controller.war:Member (ents [1]).role,     AiWar.RAID,                                            "raids")
	T.eq (controller:AssignJob ("dance", { 1 }) [1], "ns_jobs_assign: dance is no job here (defend, raid)", "refused")
	controller:ReleaseJob ({ 1 })
	T.eq (controller.war:Member (ents [1]).roleByHand, nil, "the war's again")
end)

T.test ("a stored slot list that is none is replaced by a new one", function ()
	local w = World ()
	w.teamSize = Slots.CUSTOM_SIZE
	local controller = Load (w)
	controller.slotList.store = MemoryStore ({ Combine = { "captain" } })
	local sizes = controller:Sizes ()
	T.eq (sizes [RED] .. " " .. sizes [BLUE], "0 0", "no slots")
end)

-- Riding the cart: ws_aiwar_sitting_enabled ------------------------------------

-- A soldier port that is seated or not; Stand gets it off, as the real one.
local function SeatedPort (seated)
	return { seat = seated and {} or nil, Stand = function (self) self.seat = nil end }
end

T.test ("turning sitting off stands every seated soldier, and turning it on stands none", function ()
	local w = World ()
	local controller = Load (w)
	local riding, walking = SeatedPort (true), SeatedPort (false)
	-- each soldier holds its own entry; the roster lists it
	local function Holding (port)
		local entry = { soldier = port }
		return { IsPlayer = function () return false end, Enlistment = function () return entry end }
	end
	controller.soldiers = { [Holding (riding)] = true, [Holding (walking)] = true }
	local changed = w.convarCallbacks.ws_aiwar_sitting_enabled
	T.eq (type (changed), "function", "the controller follows the convar")
	changed ("ws_aiwar_sitting_enabled", "0", "1")
	T.eq (riding.seat ~= nil, true, "still riding after sitting was turned on")
	changed ("ws_aiwar_sitting_enabled", "1", "0")
	T.eq (riding.seat,  nil, "off the cart")
	T.eq (walking.seat, nil, "the walker stays on foot")
end)

-- Starting: the scenario from the rounds mode ---------------------------------------

-- One nav area at the origin: waypoints for freeform's explorers.
local function OneNavArea (w)
	w.navAreas = { { GetCenter = function () return Vector (0, 0, 0) end } }
end

T.test ("a map without rounds loaded is fought freeform, in its bigger squads", function ()
	local w = World ()
	OneNavArea (w)
	local controller = Load (w)
	T.eq (select (2, controller:Start ()),    nil,                          "no refusal")
	T.eq (getmetatable (controller.scenario), Freeform.Scenario,            "the freeform variant")
	T.eq (controller.war.fireTeamSize,        Freeform.Scenario.SQUAD_SIZE, "its squads")
	T.eq (#w.requests,                        1,                            "Gameplay mode asked for")
end)

T.test ("reloading scenarios recompiles the registry and preserves active scenario state", function ()
	local controller = Load (World ())
	controller.war = AiWar.War.New ()
	controller:CompileRegistries ()
	local old = Freeform.Scenario:New ()
	old.board = { explored = true }
	controller.scenario = old
	controller.scenarioEntry = { name = "freeform" }
	controller.Field = function () return { waypoints = {} } end

	local oldClass = getmetatable (old)
	local module = Base.FREEFORM
	local cached = package.loaded [module]
	local ok, result = controller:ReloadScenarios ()
	package.loaded [module] = cached

	T.eq (ok,                                                           true,       "reloaded")
	T.eq (result:find ("reloaded 10 scenario modules", 1, true) ~= nil, true,       result)
	T.eq (controller.scenario,                                          old,        "same scenario instance")
	T.eq (controller.scenario.board.explored,                           true,       "scenario state kept")
	T.eq (getmetatable (controller.scenario) ~= oldClass,               true,       "new scenario class")
	T.eq (controller.scenarioEntry.name,                                "freeform", "active scenario recorded")
end)

T.test ("a rounds mode without a standard objective is fought freeform; without a nav mesh it is refused", function ()
	local w = World ()
	OneNavArea (w)
	w:Load ("rounds", FakeRounds (Rounds.Mode, w))
	local controller = Load (w)
	T.eq (select (2, controller:Start ()),    nil,               "no refusal")
	T.eq (getmetatable (controller.scenario), Freeform.Scenario, "the freeform variant")
	local bare = World ()
	bare:Load ("rounds", FakeRounds (Rounds.Mode, bare))
	local ok, why = Load (bare):Start ()
	T.eq (ok,                                           false, "refused")
	T.eq (why:find ("mp_nav_generate", 1, true) ~= nil, true,  "why: " .. tostring (why))
end)

T.test ("with NextSoldier switched off (ns_soldiers_enabled 0) the war is refused, and says why", function ()
	local w = World ()
	w.soldiersEnabled = false
	w:Load ("rounds", FakeRounds (PayloadMode.Mode, w))
	local ok, why = Load (w):Start ()
	T.eq (ok,                                               false, "refused")
	T.eq (why:find ("ns_soldiers_enabled", 1, true) ~= nil, true,  "why: " .. tostring (why))
end)

T.test ("a map with no usable navigation mesh is refused, and the admin is told how to make one", function ()
	local w = World ()
	w:Load ("rounds", FakeRounds (PayloadMode.Mode, w))
	w.navUsable = false
	local ok, why = Load (w):Start ()
	T.eq (ok,                                           false, "refused")
	T.eq (why:find ("mp_nav_generate", 1, true) ~= nil, true,  "why: " .. tostring (why))
end)

T.test ("a payload map starts the payload scenario, asks for Gameplay mode, and loads no other scenario", function ()
	local w = World ()
	-- as on a fresh map: no point scenario loaded
	for _, mode in ipairs ({ ControlPointsMode.Mode, KothMode.Mode }) do package.loaded [Base.VARIANTS [mode.NAME]] = nil end
	local controller = Started (w, PayloadMode.Mode)
	T.eq (getmetatable (controller.scenario),                           Payload.Scenario, "the payload variant")
	T.eq (#w.requests,                                                  1, "one request")
	T.eq (w.requests [1].mode,                                          Gamemode.GAMEPLAY, "Gameplay mode")
	T.eq (w.requests [1].source,                                        Gamemode.SOURCE_AI_WAR, "as the AI war")
	T.eq (type (w.requests [1].story.announcement),                     "string", "an announcement")
	T.eq (package.loaded [Base.VARIANTS [KothMode.Mode.NAME]],          nil, "no koth scenario")
	T.eq (package.loaded [Base.VARIANTS [ControlPointsMode.Mode.NAME]], nil, "no control point scenario")
	T.eq (select (2, controller:Start ()),                              "the war is already on", "once")
end)

-- A flag feature with BLU's bomb at home and, unless noHatch, the hatch
-- it is delivered to: an MvM map's (includes/flag/sv.lua).
local function BombAndHatch (w, noHatch)
	local bombEnt = Ent (Vector (100, 0, 0))
	bombEnt.home = Vector (100, 0, 0)
	local bomb =
	{
		Team = function () return BLUE end,
		Carrier = function () return nil end,
		CarrierTeam = function () return NOBODY end,
		Enabled = function () return true end,
		State = function () return "home" end
	}
	local hatch = Ent (Vector (-100, 0, 0))
	hatch.WorldSpaceCenter = function () return Vector (-100, 0, 0) end
	-- as the flag feature's controller answers: its flags and zones are the game's
	local flags = { [bombEnt] = bomb }
	local zones = noHatch and {} or { [hatch] = { enabled = true, team = BLUE, MayCapture = function (_, team) return team == BLUE end } }
	w:Load ("flag",
		{
			Flags = function () return flags end,
			Zones = function () return zones end,
			tally = { Captures = function () return 0 end },
			CapLimit = function () return 0 end
		}
	)
end

T.test ("an MvM map with its bomb and hatch starts the war; without the hatch it says why not", function ()
	local MvmMode = T.GAMEMODE:Include ("mvm/model").Mode
	local w = World ()
	BombAndHatch (w)
	w:Load ("rounds", FakeRounds (MvmMode, w))
	local controller = Load (w)
	local ok, why = controller:Start ()
	T.eq (ok,                       true,         "started: " .. tostring (why))
	T.eq (controller.scenario.NAME, MvmMode.NAME, "the MvM scenario")
	local bare = World ()
	BombAndHatch (bare, true)
	bare:Load ("rounds", FakeRounds (MvmMode, bare))
	local refused, reason = Load (bare):Start ()
	T.eq (refused,       false,    "refused")
	T.eq (type (reason), "string", "with a reason")
end)

T.test ("an MvM war sizes its sides by the scenario's split, and keeps the slots that need", function ()
	local Mvm = T.require ("battle_brawlers.scenario.mvm")
	local MvmMode = T.GAMEMODE:Include ("mvm/model").Mode
	local w = World ()
	w.teamSize = 8
	BombAndHatch (w)
	w:Load ("rounds", FakeRounds (MvmMode, w))
	local controller = Load (w)
	local before = controller:Sizes ()
	T.eq (before [RED] .. " " .. before [BLUE], "8 8", "before the war: even")
	controller:Start ()
	local sizes = controller:Sizes ()
	local want = Mvm.Scenario:TeamSizes (8)
	T.eq (sizes [RED] .. " " .. sizes [BLUE], want [RED] .. " " .. want [BLUE], "the MvM split")
	T.eq (#controller.slotList:Plan ():Slots (controller:FactionName (BLUE)), want [BLUE], "BLU's faction has its slots")
end)

-- A capture feature with one point, neutral and capturable by both, its
-- area FP.RADIUS / ZONE_INSET either side of the origin.
local HALF = FP.RADIUS / ZONE_INSET

local function OnePoint (w, fields)
	fields = fields or
		{
			redCanCap = true,
			blueCanCap = true
		}
	local point =
	{
		ent = Ent (Vector (0, 0, 0)),
		rank = 0,
		hud = Hud (fields),
		areas = { Ent (nil, Vector (-HALF, -HALF, 0), Vector (HALF, HALF, 128)) }
	}
	w:Load ("capture", FakeCapture ({ point }))
	return point
end

T.test ("control point and KOTH maps start their own scenario", function ()
	for _, mode in ipairs ({ ControlPointsMode.Mode, KothMode.Mode }) do
		local w = World ()
		OnePoint (w)
		local controller = Started (w, mode)
		T.eq (getmetatable (controller.scenario), REAL [mode.NAME].Scenario, mode.NAME)
	end
end)

T.test ("the war has a built layout made before it reads the map, and taken back if refused", function ()
	local started = World ()
	Started (started, PayloadMode.Mode)
	T.eq (started.fired [1], "AIWarStarting", "told first")
	T.eq (#started.fired,    1,               "not refused")
	RealVariant (ControlPointsMode.Mode)
	local refused = World ()
	refused:Load ("rounds", FakeRounds (ControlPointsMode.Mode, refused))
	T.eq ((Load (refused):Start ()), false,          "refused")
	T.eq (refused.fired [2],         "AIWarRefused", "told so")
end)

T.test ("the point scenarios refuse a map whose round has no points", function ()
	for _, mode in ipairs ({ ControlPointsMode.Mode, KothMode.Mode }) do
		RealVariant (mode)
		local w = World ()
		w:Load ("rounds", FakeRounds (mode, w))
		local ok, why = Load (w):Start ()
		T.eq (ok,  false,     mode.NAME .. ": no capture feature")
		T.eq (why, NO_POINTS, mode.NAME)
		w:Load ("capture", FakeCapture ({}))
		T.eq (select (2, Load (w):Start ()), NO_POINTS, mode.NAME .. ": no points")
	end
end)

T.test ("any scenario uses runtime-generated bases when the map lacks a team's spawns", function ()
	for _, mode in ipairs ({ PayloadMode.Mode, ControlPointsMode.Mode }) do
		RealVariant (mode)
		local w = World ()
		OnePoint (w)
		w.spawns [BLUE] = {}
		w:Load ("rounds", FakeRounds (mode, w))
		local controller = Load (w)
		w.placeSpawnBases = function ()
			w.spawns [BLUE] = { Ent (Vector (FP.BASES [BLUE].x, FP.BASES [BLUE].y, 0)) }
			w.spawnBasesPlaced = true
		end
		T.eq (controller:Start (),   true, mode.NAME .. ": starts")
		T.eq (w.spawnBasesPlaced,    true, mode.NAME .. ": runtime placement ran before the base check")
		T.eq (controller.war ~= nil, true, mode.NAME .. ": war started")
	end
end)

T.test ("the countdown waits for every quota bot to spawn and enlist", function ()
	local w = World ()
	w.players = { { team = RED } }
	local controller = Load (w)
	controller.war =
	{
		Faction = function (_, team) return AiWar.HomeFaction (team) end
	}
	local bots = {}
	for _ = 1, SOLDIERS * 2 do
		local bot =
		{
			alive = true,
			Alive = function (self) return self.alive end
		}
		bots [bot] = true
		controller.soldiers [bot] = true
	end
	controller.bots = bots
	T.eq (controller:BotsSpawned (), true, "full quota, spawned and enlisted")
	local first = next (bots)
	first.alive = false
	T.eq (controller:BotsSpawned (), false, "dead bot is not spawned")
	first.alive = true
	controller.soldiers [first] = nil
	T.eq (controller:BotsSpawned (), false, "unenlisted bot is not ready")
	controller.soldiers [first] = true
	bots [first] = nil
	T.eq (controller:BotsSpawned (), false, "short quota is not ready")
end)

T.test ("starting and ending the war tells everyone visitors arrived and left", function ()
	local w = World ()
	local controller = Started (w, PayloadMode.Mode)
	T.eq (w.notified [#w.notified], "Visitors from another universe have arrived!")
	controller:End ()
	T.eq (w.notified [#w.notified], "The visitors have returned to their own universe.")
end)

T.test ("an ended war can start again, with a new scenario", function ()
	local controller = Started (World (), PayloadMode.Mode)
	local first = controller.scenario
	T.eq (controller:End (),            true, "ended")
	T.eq (controller.scenario,          nil,  "no scenario")
	T.eq (controller:Start (),          true, "started again")
	T.eq (controller.scenario ~= first, true, "a new instance")
end)

-- A late addon's scenario (registered after the war started, as on a map
-- whose war autostarts at load) is in the compile the players' readiness
-- makes (RoundPlayersReady), and the next think plays it.
T.test ("a scenario registered after the war started is played once the scenarios compile again", function ()
	local Late = wartactics.scenario.Scenario:Extend ("late_addon")
	function Late:Brief (field) field.doctrine = Doctrine.PAYLOAD end
	function Late:Stances () return {}, {} end
	function Late:Front () return nil end
	function Late:SetupAttacks () return {} end
	local registered = true
	local controller = Started (World (), PayloadMode.Mode)
	wartactics.scenarios.Shared:Register (
		{
			name = "late_addon",
			priority = wartactics.scenarios.MODE_PRIORITY + 1,
			mode = PayloadMode.Mode.NAME,
			active = function () return registered end,
			scenario = Late
		}
	)
	T.eq (controller:Survey (NOW).scenario.name, PayloadMode.Mode.NAME, "not before the compile")
	controller:CompileRegistries ()
	T.eq (controller:Survey (NOW).scenario.name, "late_addon", "the late one, after it")
	T.eq (getmetatable (controller.scenario),    Late,         "played")
	registered = false
end)

-- The field -------------------------------------------------------------------------

T.test ("every think's field carries the scenario's doctrine and the round's phase", function ()
	local controller = Started (World (), PayloadMode.Mode)
	local field = controller:Survey (NOW)
	T.eq (field.doctrine,     Doctrine.PAYLOAD,     "the payload doctrine")
	T.eq (field.phase,        AiWar.PHASES.running, "running")
	T.eq (next (field.carts), nil,                  "no carts")
	T.eq (field.winner,       nil,                  "no winner")
	T.eq (field.overtime,     false,                "not overtime")
	T.eq (field.points,       nil,                  "capture not loaded: no points")
end)

T.test ("the field's points are what the capture HUD shows, with where each point is", function ()
	local w = World ()
	local mid = Ent (Vector (0, 0, 10))
	local last = Ent (Vector (900, 0, 20))
	w:Load ("capture", FakeCapture (
		{
			{
				ent = mid,
				rank = 0,
				hud = Hud (
					{
						owner = RED,
						capping = BLUE,
						progress = 0.25,
						blocked = true,
						blueCanCap = true
					}
				),
				-- two areas: their union is 400 by 200, from z 0
				areas =
				{
					Ent (nil, Vector (-200, -100, 0), Vector (0, 100, 128)),
					Ent (nil, Vector (0, -50, 0), Vector (200, 50, 64))
				}
			},
			{
				ent = last,
				rank = 1,
				hud = Hud (
					{
						locked = true,
						unlockTime = 130,
						inRound = false,
						hidden = true
					}
				),
				areas = {}
			}
		}
	))
	local controller = Started (w, ControlPointsMode.Mode, {})
	local points = controller:Survey (NOW).points
	T.eq (#points, 2, "two points")
	local a, b = points [1], points [2]
	T.eq (a.id,   mid, "the point entity")
	T.eq (a.rank, 0,   "rank")
	Same (a.pos,         0, 0, 10, "pos")
	Same (a.zone.center, 0, 0, 0,  "zone center")
	T.near (a.zone.radius, ZONE_INSET * 100, 1e-6, "zone radius: the smaller half extent, inset")
	T.eq (a.owner,             RED,    "owner")
	T.eq (a.locked,            false,  "unlocked")
	T.eq (a.unlockAt,          nil,    "no unlock time")
	T.eq (a.capping,           BLUE,   "capping")
	T.eq (a.progress,          0.25,   "progress")
	T.eq (a.blocked,           true,   "blocked")
	T.eq (a.mayCapture [RED],  false,  "RED may not")
	T.eq (a.mayCapture [BLUE], true,   "BLU may")
	T.eq (a.inRound,           true,   "in round")
	T.eq (a.hidden,            false,  "shown")
	T.eq (b.rank,              1,      "rank")
	T.eq (b.zone,              nil,    "no areas: no zone")
	T.eq (b.owner,             NOBODY, "neutral")
	T.eq (b.locked,            true,   "locked")
	T.eq (b.unlockAt,          130,    "unlocks at")
	T.eq (b.capping,           NOBODY, "nobody caps")
	T.eq (b.inRound,           false,  "out of round")
	T.eq (b.hidden,            true,   "hidden")
end)

T.test ("clocks and time left come from the rounds' timers", function ()
	local w = World ()
	w.timers =
	{
		hud = Timer (240, false),
		[RED] = Timer (170, true),
		[BLUE] = Timer (25, false)
	}
	w.overtime = true
	local field = Started (w, KothMode.Mode, {}):Survey (NOW)
	T.eq (field.timeLeft,              240,   "the HUD timer's time left")
	T.eq (field.clocks [RED].left,     170,   "RED's clock")
	T.eq (field.clocks [RED].running,  false, "paused")
	T.eq (field.clocks [BLUE].left,    25,    "BLU's clock")
	T.eq (field.clocks [BLUE].running, true,  "running")
	T.eq (field.overtime,              true,  "overtime")
end)

T.test ("without timers there is no time left and no clocks", function ()
	local field = Started (World (), ControlPointsMode.Mode, {}):Survey (NOW)
	T.eq (field.timeLeft, nil, "no time left")
	T.eq (field.clocks,   nil, "no clocks")
end)

T.test ("each team's base is the centroid of its spawns, kept until the next round", function ()
	local w = World ()
	w.spawns [RED] =
	{
		Ent (Vector (0, 0, 0)),
		Ent (Vector (100, 200, 30))
	}
	w.spawns [BLUE] = { Ent (Vector (-500, 0, 0)) }
	local controller = Started (w, ControlPointsMode.Mode, {})
	local field = controller:Survey (NOW)
	Same (field.bases [RED],  50,   100, 15, "RED's base")
	Same (field.bases [BLUE], -500, 0,   0,  "BLU's base")
	T.eq (#field.spawns [RED], 2, "RED's spawns")
	Same (field.spawns [RED] [2], 100, 200, 30, "a spawn")
	w.spawns [BLUE] = { Ent (Vector (-900, 0, 0)) }
	Same (controller:Survey (NOW).bases [BLUE], -500, 0, 0, "cached")
	w.hooks.RoundActivate ()
	Same (controller:Survey (NOW).bases [BLUE], -900, 0, 0, "the next round's")
end)

-- The phase and the winner ----------------------------------------------------------

T.test ("a round won by a team is its humiliation, until the next round resets the scenario", function ()
	local w = World ()
	local controller = Started (w, ControlPointsMode.Mode, {})
	w.state = STATE.TEAM_WIN
	w.hooks.RoundWin (BLUE)
	local field = controller:Survey (NOW)
	T.eq (field.phase,       AiWar.PHASES.humiliation, "humiliation")
	T.eq (field.winner,      BLUE,                     "BLU won")
	T.eq (controller.losers, RED,                      "RED humiliated")
	w.state = STATE.PREROUND
	w.hooks.RoundActivate ()
	field = controller:Survey (NOW)
	T.eq (field.winner,               nil,                 "no winner")
	T.eq (field.phase,                AiWar.PHASES.frozen, "frozen")
	T.eq (controller.scenario.resets, 1,                   "the scenario reset")
end)

T.test ("a defenders' win has the factions trade sides with the next round; an attackers' keeps them", function ()
	local w = World ()
	local controller = Started (w, ControlPointsMode.Mode, {})
	w.state = STATE.TEAM_WIN
	w.hooks.RoundWin (RED, Rounds.WINREASON.ALL_POINTS_CAPTURED)
	w.hooks.RoundActivate ()
	T.eq (controller.war:Faction (RED).name, "Resistance", "an attackers' win changes nothing: each faction on its home")
	T.eq (w.globals [AiWar.SIDES_KEY],       BLUE,         "clients told the Combine fight for BLU")
	w.hooks.RoundWin (RED, Rounds.WINREASON.DEFEND_UNTIL_TIME_LIMIT)
	T.eq (controller.war:Faction (RED).name, "Resistance", "the sides hold through the humiliation")
	w.hooks.RoundActivate ()
	T.eq (controller.war:Faction (RED).name,  "Combine",    "the Combine on RED")
	T.eq (controller.war:Faction (BLUE).name, "Resistance", "the Resistance attack as BLU")
	T.eq (w.globals [AiWar.SIDES_KEY],        RED,          "clients told the Combine now fight for RED")
end)

-- Bug: kits were keyed by team, so once the sides traded the Combine on RED
-- drew the Resistance's crossbows, crowbars and heroes, and its medics the
-- vortigaunt's kit.
T.test ("a soldier's kit is its faction's, whichever team the faction fights for", function ()
	local w = World ()
	local controller = Started (w, ControlPointsMode.Mode, {})
	local function Kit (team, role)
		local ent = FakeSoldier (1)
		ent.WarKit = function (self, kit) self.kit = kit end
		controller:Equip (ent, { soldier = { team = team } }, { role = role })
		return ent.kit
	end
	T.eq (Kit (BLUE, AiWar.RAID).name, "grenadier", "the Combine's raider, on BLU")
	T.eq (Kit (RED, AiWar.RAID).name,  "crossbow",  "the Resistance's, on RED")
	controller.war:SwapFactions ()
	T.eq (Kit (RED, AiWar.RAID).name,     "grenadier",        "the Combine's raider, on RED")
	T.eq (Kit (RED, AiWar.MEDIC).name,    "metrocop medic",   "the Combine's medic, on RED")
	T.eq (Kit (BLUE, AiWar.MEDIC).name,   "vortigaunt medic", "the Resistance's medic, on BLU")
	T.eq (Kit (RED, AiWar.SUPPORT).name,  "metrocop",         "the Combine have no heroes")
	T.eq (Kit (BLUE, AiWar.SUPPORT).hero, true,               "the Resistance's heroes, on BLU")
end)

T.test ("arena's round is the arena phase; a sudden death after it is sudden death's", function ()
	local w = World ()
	local controller = Started (w, T.GAMEMODE:Include ("round_rules/arena").Mode, {})
	w.active, w.state = true, STATE.STALEMATE
	T.eq (controller:Survey (NOW).phase, AiWar.PHASES.arena, "the arena round")
	w.suddenDeath = true
	T.eq (controller:Survey (NOW).phase, AiWar.PHASES.suddenDeath, "its sudden death")
end)

T.test ("a stalemate has no winner, so the round is over and nobody hunts", function ()
	local w = World ()
	local controller = Started (w, ControlPointsMode.Mode, {})
	w.state = STATE.TEAM_WIN
	w.hooks.RoundWin (NOBODY)
	local field = controller:Survey (NOW)
	T.eq (field.winner,      nil,               "no winner")
	T.eq (field.phase,       AiWar.PHASES.over, "over")
	T.eq (controller.losers, nil,               "nobody humiliated")
end)

-- The scenario seams ----------------------------------------------------------------

T.test ("the scenario allocates every think: its stances and defense shares reach the war", function ()
	local stance =
	{
		{
			role = AiWar.HOLD,
			weight = 1
		}
	}
	local controller = Started (World (), ControlPointsMode.Mode,
		{
			stances =
			{
				[RED] =
				{
					stance = stance,
					key = "held"
				}
			},
			defense = { [RED] = 1 }
		}
	)
	local field = controller:Survey (NOW)
	T.eq (controller.war.stances [RED],  stance, "RED's stance")
	T.eq (controller.war.stances [BLUE], nil,    "BLU left as it is")
	T.eq (controller.war.defense [RED],  1,      "RED's defense share")
	T.eq (field.defense,                 nil,    "the war writes field.defense in SetField")
end)

T.test ("in setup, gates are looked for toward the scenario's setup attacks, once a round", function ()
	local w = World ()
	w.setup = true
	w.spawns [BLUE] =
	{
		Ent (Vector (0, 0, 0)),
		Ent (Vector (300, 0, 0))
	}
	local controller = Started (w, ControlPointsMode.Mode,
		{
			attacks =
			{
				[BLUE] =
				{
					x = 1000,
					y = 0,
					z = 0
				}
			}
		}
	)
	controller:Survey (NOW)
	local gates = {}
	for _, r in ipairs (w.routes) do
		if r.ignoreBlockers then gates [#gates + 1] = r end
	end
	T.eq (#gates,         2,    "a route from each far spawn")
	T.eq (gates [1].to.x, 1000, "toward the attack")
	T.eq (gates [1].team, BLUE, "BLU's")
	controller:Survey (NOW)
	T.eq (#w.routes, 2, "not again this round")
end)

T.test ("lanes lead to the scenario's front", function ()
	local w = World ()
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (2000, 0, 0)) }
	Started (w, ControlPointsMode.Mode,
		{
			fronts =
			{
				[RED] =
				{
					x = 1000,
					y = 0,
					z = 0
				}
			}
		}
	):Survey (NOW)
	T.eq (#w.routes, 1, "one lane search")
	local lane = w.routes [1]
	local step = { traversable = true, mark = 0, attributes = HL2Path.NAV_MESH_CROUCH, distance = 100, rise = 0, soFar = 0, areaId = 1, ladder = false }
	T.eq (lane.pricer (step), 100, "a lane, priced by the walker the war hands the search: its soldiers', who crouch")
	step.mark = BLUE
	T.eq (lane.pricer (step), nextsoldier.locomotion.path_walker.IMPASSABLE, "the enemy's spawn room closed to it")
	T.eq (lane.avoid ~= nil,  true,                                          "round what a lane keeps clear of")
	T.eq (lane.team,          RED,                                           "RED's")
	T.eq (lane.to.x,          1000,                                          "to RED's front")
end)

-- The direct lane's search runs while the round goes on: a spawn point the
-- map removes meanwhile (a round restart's cleanup) leaves the tours planned
-- after it going to where the enemy's spawns stood when planning began.
T.test ("an enemy spawn removed while the direct lane is searched leaves the tours to where it stood", function ()
	local w = World ()
	local blueSpawn = Ent (Vector (2400, 0, 0))
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { blueSpawn }
	local controller = Started (w, ControlPointsMode.Mode, { fronts = { [RED] = { x = 1000, y = 0, z = 0 }, [BLUE] = { x = 1500, y = 0, z = 0 } } })
	controller:Survey (NOW)
	local direct
	for _, route in ipairs (w.routes) do
		if route.team == RED then direct = route end
	end
	T.eq (direct ~= nil, true, "RED's direct lane asked for")
	blueSpawn.GetPos = function () error ("Tried to use a NULL entity!") end
	direct.onDone (nil)
	local specs = controller.lanePlans [RED].specs
	local tours = {}
	for _, spec in ipairs (specs) do
		if spec.kind == Lanes.TOUR then tours [#tours + 1] = spec end
	end
	T.eq (#tours, 2, "both tours planned")
	for i, tour in ipairs (tours) do T.eq (tour.stops [#tour.stops].x, 2400, "tour " .. i .. " ends where BLUE's spawn stood") end
end)

-- A setup gate opening changes the doors' blockers: lanes planned around it
-- are planned again once it has stayed open, even when what changed is not
-- known (every area they watch is looked at).
T.test ("lanes are planned again when the doors' blockers change", function ()
	local Lanes = wartactics.lanes
	local w = World ()
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (2000, 0, 0)) }
	w.doorWalls, w.blockedAreas = { [40] = true }, { [40] = true }
	local controller = Started (w, ControlPointsMode.Mode, { fronts = { [RED] = { x = 1000, y = 0, z = 0 } } })
	controller:Survey (NOW)
	-- every lane's search finds no route (the shut gate), so the plan ends
	local answered = 0
	while w.routes [answered + 1] do
		answered = answered + 1
		w.routes [answered].onDone (nil)
	end
	controller:Survey (NOW)
	T.eq (#w.routes, answered, "nothing changed: no new plan")
	w.blockerGeneration, w.blockedAreas = 1, {}
	controller:Survey (NOW)
	controller:Survey (NOW + Lanes.CHANGE_SETTLE)
	T.eq (#w.routes, answered + 1, "the gate opened and stayed open: planned again")
end)

-- A nav area at x on the line y = 0, in the spawn room of room's team (0:
-- none); ways: the areas with a way into it; rise: how far a move into it
-- climbs.
local function NavArea (id, x, room)
	local area = { id = id, room = room, ways = {}, rise = 0 }
	function area.GetID () return id end
	function area.GetCenter () return Vector (x, 0, 0) end
	function area.GetAdjacentAreas () return area.ways end
	function area.IsConnected () return true end
	function area.GetIncomingConnections () return {} end
	function area.ComputeAdjacentConnectionHeightChange (_, other) return other.rise end
	return area
end

-- Leads a field of open areas, more than a pocket holds, into area.
local function OpenField (w, area)
	local last = area
	for i = 1, Lanes.POCKET_LIMIT do
		local open = NavArea (1000 + i, 0, 0)
		last.ways [#last.ways + 1] = open
		w.navAreas [#w.navAreas + 1] = open
		last = open
	end
end

-- A lane stop inside the enemy's spawn room (a defender's front on payload:
-- the enemy cart, which starts there) moves to the room's threshold, the
-- nearest area outside it: the team's route cannot enter the room.
T.test ("a lane stop in the enemy's spawn room moves to its threshold", function ()
	local w = World ()
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (2400, 0, 0)) }
	local inside, doorway = NavArea (1, 2000, BLUE), NavArea (2, 1700, 0)
	w.navAreas = { inside, doorway }
	OpenField (w, doorway)
	w.nearestArea = function (pos) return pos.x >= 1900 and inside or doorway end
	local controller = Started (w, ControlPointsMode.Mode, { fronts = { [RED] = { x = 2000, y = 0, z = 0 } } })
	controller:Survey (NOW)
	T.eq (w.routes [1] ~= nil, true, "a lane leg asked for")
	T.eq (w.routes [1].to.x,   1700, "the direct lane ends at the doorway")
end)

-- An area outside the room that only the room leads into (a pocket the room
-- encloses) is no threshold: the team's route could not reach it.
T.test ("a lane stop's threshold is not a pocket the enemy's room encloses", function ()
	local w = World ()
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (2400, 0, 0)) }
	local inside, pocket, doorway = NavArea (1, 2000, BLUE), NavArea (3, 1900, 0), NavArea (2, 1700, 0)
	pocket.ways = { inside }
	inside.ways = { pocket }
	w.navAreas = { inside, pocket, doorway }
	OpenField (w, doorway)
	w.nearestArea = function (pos) return pos.x >= 1950 and inside or doorway end
	local controller = Started (w, ControlPointsMode.Mode, { fronts = { [RED] = { x = 2000, y = 0, z = 0 } } })
	controller:Survey (NOW)
	T.eq (w.routes [1].to.x, 1700, "the open doorway, not the nearer pocket")
end)

-- An area outside the room that the field reaches only by a climb too high
-- for a soldier (a ledge) is no threshold either.
T.test ("a lane stop's threshold is not a ledge the soldiers cannot climb", function ()
	local HL2Path = nextsoldier.locomotion.path_hl2
	local w = World ()
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (2400, 0, 0)) }
	local inside, ledge, doorway = NavArea (1, 2000, BLUE), NavArea (3, 1900, 0), NavArea (2, 1700, 0)
	ledge.rise = HL2Path.SOLDIER_LIMITS.jumpHeight
	w.navAreas = { inside, ledge, doorway }
	OpenField (w, ledge)
	OpenField (w, doorway)
	w.nearestArea = function (pos) return pos.x >= 1950 and inside or doorway end
	local controller = Started (w, ControlPointsMode.Mode, { fronts = { [RED] = { x = 2000, y = 0, z = 0 } } })
	controller:Survey (NOW)
	T.eq (w.routes [1].to.x, 1700, "the doorway on the ground, not the nearer ledge")
end)

-- A blocker that changes away from every lane leaves the lanes as they are;
-- a door wall they went round plans them again once it has opened and
-- stayed open (a setup gate), not while it only flickers open.
T.test ("lanes are planned again only when a blocker changes where it touches them", function ()
	local Lanes = wartactics.lanes
	local w = World ()
	w.spawns [RED] = { Ent (Vector (0, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (2000, 0, 0)) }
	w.doorWalls, w.blockedAreas = { [40] = true }, { [40] = true }
	local controller = Started (w, ControlPointsMode.Mode, { fronts = { [RED] = { x = 1000, y = 0, z = 0 } } })
	controller:Survey (NOW)
	local answered = 0
	while w.routes [answered + 1] do
		answered = answered + 1
		w.routes [answered].onDone (nil)
	end
	w.blockerGeneration, w.blockerChanges = 1, { [99] = true }
	controller:Survey (NOW)
	T.eq (#w.routes, answered, "a door far from every lane: no new plan")
	w.blockerGeneration, w.blockerChanges, w.blockedAreas = 2, { [40] = true }, {}
	controller:Survey (NOW)
	T.eq (#w.routes, answered, "the gate has just opened: not yet")
	controller:Survey (NOW + Lanes.CHANGE_SETTLE)
	T.eq (#w.routes, answered + 1, "the gate stayed open: planned again")
end)

-- Package B's guard scoring and range (docs/aiwar-koth-cp.md §3): the test
-- records the candidates the controller scores.
T.test ("each team's guard point gets posts round it, scored as guard posts", function ()
	local w = World ()
	w.spawns [RED] = { Ent (Vector (-1000, 0, 0)) }
	w.spawns [BLUE] = { Ent (Vector (1000, 0, 0)) }
	w.navAreas =
	{
		{
			GetHidingSpots = function (_, flag) return flag == 1 and { Vector (-300, 0, 0) } or {} end,
			GetCenter = function () return Vector (0, 0, 0) end
		}
	}
	local guard =
	{
		id = "A",
		rank = 0,
		zone =
		{
			center =
			{
				x = 0,
				y = 0,
				z = 0
			},
			radius = 100
		}
	}
	local scored = {}
	local scoreGuard, range = Posts.ScoreGuard, Posts.MAX_GUARD_RANGE
	Posts.ScoreGuard = function (c)
		scored [#scored + 1] = c
		return 1
	end
	Posts.MAX_GUARD_RANGE = range or 1250
	local ok, err = pcall (function ()
		local field = Started (w, ControlPointsMode.Mode,
			{
				guardsAllRound = true,
				objectives = function ()
					return
					{
						[RED] = { guard = guard },
						[BLUE] = {}
					}
				end
			}
		):Survey (NOW)
		T.eq (#field.posts [RED], 1, "RED's post")
		Same (field.posts [RED] [1], -300, 0, 0, "the hiding spot")
		T.eq (field.posts [BLUE], nil, "BLU guards nothing")
		T.eq (#scored,            1,   "one candidate")
		local c = scored [1]
		T.eq (c.sees,      true, "sees the point")
		T.eq (c.toPoint,   300,  "to the point")
		T.eq (c.elevation, 0,    "level")
		T.eq (c.cover,     true, "in cover")
		T.eq (c.past,      -300, "short of the point from RED's base")
		T.eq (c.anywhere,  true, "the scenario's GUARDS_ALL_ROUND")
	end)
	Posts.ScoreGuard, Posts.MAX_GUARD_RANGE = scoreGuard, range
	assert (ok, err)
end)

T.test ("the report names each team's scenario, stance and objectives", function ()
	local point = function (rank) return { rank = rank } end
	local controller = Started (World (), ControlPointsMode.Mode,
		{
			stances =
			{
				[RED] =
				{
					stance =
					{
						{
							role = AiWar.CAPTURE,
							weight = 1
						}
					},
					key = "lost:4"
				}
			},
			objectives = function ()
				return
				{
					[RED] =
					{
						target = point (2),
						staging = point (3)
					},
					[BLUE] = { guard = point (2) }
				}
			end
		}
	)
	controller.war:SetField (controller:Survey (NOW))
	local text = table.concat (controller:Report (), "\n")
	local name = ControlPointsMode.Mode.NAME
	T.eq (text:find ("RED " .. name .. ": stance lost:4, target 2, guard -, staging 3", 1, true) ~= nil, true, text)
	T.eq (text:find ("BLU " .. name .. ": stance -, target -, guard 2, staging -", 1, true) ~= nil,      true, text)
end)

-- The seam: the controller's think with package B's scenarios --------------------
-- A tests/fake_points.lua battle whose think is the controller's: the
-- controller builds the field and commands, and hands the war the field
-- the battle's fake soldiers act on.

local function ControllerBattle (w, mode)
	w.teamSize = 0 -- the battle's soldiers only
	local controller = Started (w, mode)
	local battle = FP.Battle (REAL [mode.NAME].Scenario)
	battle.war, battle.scenario = controller.war, controller.scenario
	function battle:Command ()
		w.now = self.now
		controller:Think (self.now)
	end
	battle:Enlist (RED,  SOLDIERS)
	battle:Enlist (BLUE, SOLDIERS)
	return battle, controller
end

local function OnHill (battle, team)
	local hill = battle.war:Field ().points [1]
	local capturers = battle:Of (team, AiWar.CAPTURE)
	T.eq (#capturers > 0, true, team .. " has capturers")
	for _, s in ipairs (capturers) do
		T.eq (FP.InZone (s.me.pos, hill), true, s.member.handle .. " on the hill")
	end
end

-- Whether the soldier's stack runs the action (a trip buries the action
-- that took it, in Describe).
local function Runs (npc, name)
	local _, frames = npc:Stack ()
	for _, frame in ipairs (frames) do
		if frame.name == name then return true end
	end
	return false
end

local function Hunting (battle, team)
	for _, s in ipairs (battle.soldiers) do
		if s.member.team == team then
			T.eq (Runs (s.intention, "BBotSeekAndDestroy"), true, s.member.handle .. ": " .. s.intention:Describe ())
		end
	end
end

local TRIP_TICKS = 45 -- base to hill, FP.SPEED, and a few shuffles

T.test ("KOTH through the controller: Sandbox waits for the clocks, the round brings commands, a won round is a hunt", function ()
	local w = World ()
	w.active = false -- Sandbox mode: no KOTH round, so no clocks
	OnePoint (w)
	local battle, controller = ControllerBattle (w, KothMode.Mode)
	local Koth = REAL [KothMode.Mode.NAME]
	battle:Command ()
	T.eq (controller.waitingFor,              wartactics.scenario.CLOCKS, "waiting for the clocks")
	T.eq (battle.war:Field (),                nil,                        "no field for the soldiers")
	T.eq (next (battle.war.stances),          nil,                        "no commands")
	T.eq (next (controller.scenario.current), nil,                        "nothing allocated")
	-- the countdown ends: the KOTH round spawns its clocks and runs
	w.active, w.state = true, STATE.RND_RUNNING
	w.timers =
	{
		[RED] = Timer (Koth.KOTH_TURTLE_TIME * 6, true),
		[BLUE] = Timer (Koth.KOTH_TURTLE_TIME * 6, true)
	}
	battle:Start ()
	T.eq (controller.waitingFor,                  nil,                                         "a whole field")
	T.eq (battle.war:Field ().doctrine,           REAL [ControlPointsMode.Mode.NAME].DOCTRINE, "the point doctrine")
	T.eq (controller.scenario.current [RED].key,  Koth.OPEN,                                   "RED: an open hill")
	T.eq (controller.scenario.current [BLUE].key, Koth.OPEN,                                   "BLU: an open hill")
	battle:Tick (nil, TRIP_TICKS)
	OnHill (battle, RED)
	OnHill (battle, BLUE)
	-- BLU wins: its soldiers hunt RED's
	w.state = STATE.TEAM_WIN
	w.hooks.RoundWin (BLUE)
	battle:Tick (nil, 2)
	T.eq (battle.war:Field ().phase, AiWar.PHASES.humiliation, "humiliation")
	Hunting (battle, BLUE)
	-- the next round: the hunt is over, and the clocks are made again
	w.timers = nil
	w.state = STATE.PREROUND
	w.hooks.RoundActivate ()
	battle:Tick (nil, 2)
	T.eq (controller.waitingFor, wartactics.scenario.CLOCKS, "between the clocks")
	w.timers =
	{
		[RED] = Timer (Koth.KOTH_TURTLE_TIME * 6, true),
		[BLUE] = Timer (Koth.KOTH_TURTLE_TIME * 6, true)
	}
	battle:Tick (nil, 2)
	T.eq (battle.war:Field ().phase,  AiWar.PHASES.frozen, "frozen")
	T.eq (battle.war:Field ().winner, nil,                 "no winner")
	for _, s in ipairs (battle.soldiers) do
		T.eq (Runs (s.intention, "BBotSeekAndDestroy"), false, s.member.handle .. " stopped hunting")
	end
end)

T.test ("control points through the controller: commands from the first think, both sides take mid, a won round is a hunt", function ()
	local w = World ()
	w.active = false -- Sandbox mode: CP awaits nothing
	OnePoint (w)
	local battle, controller = ControllerBattle (w, ControlPointsMode.Mode)
	battle:Start ()
	T.eq (controller.waitingFor,                             nil, "a whole field")
	T.eq (battle.war:Field ().objectives [RED].target.rank,  0,   "RED's target: mid")
	T.eq (battle.war:Field ().objectives [BLUE].target.rank, 0,   "BLU's target: mid")
	battle:Tick (nil, TRIP_TICKS)
	OnHill (battle, RED)
	OnHill (battle, BLUE)
	w.active, w.state = true, STATE.TEAM_WIN
	w.hooks.RoundWin (RED)
	battle:Tick (nil, 2)
	Hunting (battle, RED)
end)

-- GMod replaces a hook, command, callback, timer or listener registered
-- again under the same key, so one registration would silently drop
-- another.
T.test ("registers each wiring key once", function ()
	local w = World ()
	Load (w)
	T.eq (#w.wiring:Registered () > 20,                true, "the registrations were recorded")
	T.eq (table.concat (w.wiring:Duplicates (), ", "), "",   "keys registered twice")
end)

T.test ("the controller never reads the map's name for its scenario", function ()
	local text = T.RealmSource ("battle_brawlers", "sv")
	T.eq (text:find ("this map has no payload cart", 1, true),  nil, "no cart refusal")
	T.eq (text:find ("function Controller:CartTeams", 1, true), nil, "CartTeams moved to the payload variant")
	for _, name in ipairs ({ "game.GetMap", '"koth_', '"cp_', '"pl_' }) do
		T.eq (text:find (name, 1, true), nil, name)
	end
end)

-- The controller's parts with state of their own ----------------------------------------

T.test ("the map's nav hazards are a part object, read from its store, which a reload keeps and gives its class again", function ()
	local w = World ()
	local controller = Load (w)
	local hazards = controller.hazardWatch
	local model = hazards:Model ()
	T.eq (#model:Entries (),     0,   "read from its store: nothing saved")
	T.eq (controller.NoteHazard, nil, "noting one is the part's, not the controller's")
	setmetatable (hazards, nil) -- as a live object is left on the old class
	T.eq (Reload (w, controller),          controller, "the live controller")
	T.eq (controller.hazardWatch,          hazards,    "the same object")
	T.eq (controller.hazardWatch:Model (), model,      "its state kept, its methods back")
end)

T.test ("the slot list is a part object, its viewers synced by one job of the calendar, which a reload does not add again", function ()
	local w = World ()
	local controller = Load (w)
	local slots = controller.slotList
	slots.store = MemoryStore ({ Combine = { Squad.LEADER } })
	local plan = slots:Plan ()
	T.eq (#plan:Slots ("Combine"),                  1,   "read from its store")
	T.eq (controller.SlotPlan,                      nil, "the plan is the part's, not the controller's")
	T.eq (controller.calendar:Report ().slots.jobs, 1,   "the sync, a job of the slots system")
	setmetatable (slots, nil)
	Reload (w, controller)
	T.eq (controller.slotList,                      slots, "the same object")
	T.eq (controller.slotList:Plan (),              plan,  "its state kept, its methods back")
	T.eq (controller.calendar:Report ().slots.jobs, 1,     "still the one job")
end)

T.test ("the marks are a part object the controller's marking reaches, their report a job of the calendar", function ()
	local Marks = T.require ("battle_brawlers.marks")
	local w = World ()
	local controller = Load (w)
	local board = controller.markBoard
	controller:Mark (Marks.DANGER, RED, { x = 0, y = 0, z = 0 })
	T.eq (#board:Marks ():All (), 1, "the controller's Mark reaches the board")
	T.eq (controller:DangerNear (RED, { x = 10, y = 0, z = 0 }).x, 0, "and its DangerNear reads it")
	T.eq (controller.MarksOf, nil, "the marks are the part's, not the controller's")
	T.eq (controller.calendar:Report ().marks.jobs, 1, "the enemy marks' report, a job of the marks system")
	setmetatable (board, nil)
	Reload (w, controller)
	T.eq (controller.markBoard,                     board, "the same object")
	T.eq (#controller.markBoard:Marks ():All (),    1,     "its marks kept, its methods back")
	T.eq (controller.calendar:Report ().marks.jobs, 1,     "still the one job")
end)

T.test ("the debug overlay and its rooms are jobs of the debug system, which a reload does not add again", function ()
	local w = World ()
	local controller = Load (w)
	T.eq (controller.calendar:Report ().debug.jobs, 2,   "the overlay and the rooms")
	T.eq (controller.nextDebug,                     nil, "no timer of their own")
	Reload (w, controller)
	T.eq (controller.calendar:Report ().debug.jobs, 2, "still the two")
end)

T.test ("the carts and the doors are part objects, which a reload keeps and gives their classes again", function ()
	local w = World ()
	local controller = Load (w)
	local carts, doors = controller.carts, controller.doors
	local area = { GetCenter = function () return Vector (0, 0, 0) end, GetID = function () return 7 end }
	T.eq (carts:Under (area),       false, "no cart: nothing under one")
	T.eq (doors:ShutIn (area, RED), false, "no door noted shut")
	T.eq (controller.UnderCart,     nil,   "the carts are the part's, not the controller's")
	T.eq (controller.ShutDoorIn,    nil,   "the doors are the part's, not the controller's")
	setmetatable (carts, nil)
	setmetatable (doors, nil)
	Reload (w, controller)
	T.eq (controller.carts,                    carts, "the same carts")
	T.eq (controller.doors,                    doors, "the same doors")
	T.eq (controller.doors:ShutIn (area, RED), false, "their methods back")
end)

T.test ("the field's think, its relations and its watch are jobs of the field system, with no next time of their own", function ()
	local w = World ()
	local controller = Load (w)
	T.eq (controller.calendar:Report ().field.jobs, 3,   "the think, the relations, the watch")
	T.eq (controller.nextThink,                     nil, "no next think")
	T.eq (controller.nextRelations,                 nil, "no next relations")
	local relations = controller.jobs ["field.relations"]
	local due = controller.calendar:Job (relations).at
	w.now = due - 0.5
	controller:Hurry ("field.relations")
	T.eq (controller.calendar:Job (relations).at, w.now, "hurried: due now, not at its time")
	Reload (w, controller)
	T.eq (controller.calendar:Report ().field.jobs, 3, "still the three")
end)

T.finish ()
