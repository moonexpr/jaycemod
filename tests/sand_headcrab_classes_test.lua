-- The headcrab's two player classes (docs/headcrab-class-plan.md): player_hl2_headcrab, the crab,
-- and player_headcrab_host, the body it takes. The class files, player_combatant.lua and
-- sv_headcrab.lua are the real ones, over a fake engine: what is held is what the files do with the
-- engine's answers. Whether a headcrab's model animates as a player's, fits its hull, or carries a
-- prop on a head is the engine's to say, and no test here says it.
local T = dofile ("tests/harness.lua")
local Headcrab = T.require ("includes.headcrab")

local STATE, NAMES = Headcrab.STATE, Headcrab.UNVERIFIED
local TEAM_RED, TEAM_BLUE = team_manager.RED, team_manager.BLUE
local ACT_MP_STAND_IDLE = 1000

local function Source (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function V (x, y, z) return { x = x, y = y, z = z } end

-- The class files as the gamemode loads them: registered (name -> class, reading through to its
-- base), bases (name -> its base's name), env (the globals they ran in).
local function Load (extra)
	local registered, bases = {}, {}
	local function GiveKit (ply, kit)
		for _, name in ipairs (kit) do ply:Give (name) end
	end
	local GM = { SimpleWeaponLoadout = { GiveKit = GiveKit } }
	local env = setmetatable (
		{
			WS = { TEAM_UNASSIGNED = 0, TEAM_SPECTATOR = 1, TEAM_RED = TEAM_RED, TEAM_BLUE = TEAM_BLUE, require = T.require },
			DEFINE_BASECLASS = function () end,
			-- the macro's local in the game: here the base's own Spawn, counted
			BaseClass = { Spawn = function (self) self.Player.baseSpawns = (self.Player.baseSpawns or 0) + 1 end },
			GM = GM,
			ACT_MP_STAND_IDLE = ACT_MP_STAND_IDLE,
			CurTime = function () return 100 end,
			Vector = V,
			Angle = function (p, y, r) return { p = p, y = y, r = r } end,
			player_manager =
			{
				RegisterClass = function (name, class, base)
					registered [name], bases [name] = class, base
					if registered [base] then setmetatable (class, { __index = registered [base] }) end
				end,
				TranslateToPlayerModelName = function () return "registered" end
			}
		}, { __index = _G }
	)
	for key, value in pairs (extra or {}) do env [key] = value end
	local function Run (path) setfenv (assert (loadfile (T.ROOT .. path)), env) () end
	Run ("player_class/player_combatant.lua")
	Run ("player_class/player_hl2_headcrab.lua")
	Run ("player_class/player_headcrab_host.lua")
	return registered, bases, env, GM
end

-- A player of class, as its methods meet one: self.Player.
local function As (class, ply)
	return setmetatable ({ Player = ply }, { __index = class })
end

-- A crab's player: its networked state, and the sequences its model has.
local function Crab (state, sequences)
	local ply = { nw = { [Headcrab.STATE_KEY] = state }, sequences = sequences }
	function ply:GetNW2Int (key, default) return self.nw [key] or default end
	function ply:LookupSequence (name) return self.sequences [name] or -1 end
	return ply
end

local function Velocity (speed)
	return { Length2DSqr = function () return speed * speed end }
end

local ALL_SEQUENCES = {}
for i, key in ipairs ({ "BURROW_OUT", "BURROW_IN", "BURROW_IDLE", "IDLE", "RUN", "LEAP" }) do
	ALL_SEQUENCES [NAMES.SEQUENCES [key]] = i
end

local registered, bases = Load ()
local CRAB = registered [Headcrab.CLASS]

T.test ("the crab's class is a combatant registered under the name the rules give it", function ()
	T.eq (CRAB ~= nil,            true,               "registered")
	T.eq (bases [Headcrab.CLASS], "player_combatant", "a combatant")
	T.eq (CRAB.DisplayName,       "Headcrab",         "its name in the class menu")
	T.eq (type (CRAB.FactionOn),  "function",         "named as a combatant is")
end)

T.test ("it is a creature no bot is handed, of no role, that takes no objectives and makes no steps", function ()
	T.eq (CRAB.Creature,        true,  "a creature")
	T.eq (CRAB.BotPlayable,     false, "kept from bots")
	T.eq (CRAB.Role,            nil,   "it stands in for none of TF2's nine")
	T.eq (CRAB.TakesObjectives, false, "it captures and carries nothing")
	T.eq (CRAB.Footsteps,       false, "it is silent")
end)

T.test ("its body, model, kit and preview are the rules' and the one table's, named nowhere else", function ()
	T.eq (CRAB.Body,                       Headcrab.BODY,        "the crab's body, the very table")
	T.eq (#CRAB.TeamModels [TEAM_BLUE],    1,                    "one body on BLU")
	T.eq (CRAB.TeamModels [TEAM_BLUE] [1], NAMES.MODEL,          "the table's model")
	T.eq (CRAB.TeamModels [TEAM_RED],      nil,                  "none on RED: it is the Combine's side's")
	T.eq (#CRAB.Kit,                       1,                    "one weapon")
	T.eq (CRAB.Kit [1],                    Headcrab.WEAPON,      "its own")
	T.eq (CRAB.PreviewSequence,            NAMES.SEQUENCES.IDLE, "the class menu shows it idling")
	local source = Source (T.ROOT .. "player_class/player_hl2_headcrab.lua")
	T.eq (source:find ("%.mdl"),                 nil, "the file types no model path")
	T.eq (source:find ("%.wav"),                 nil, "nor a sound file")
	T.eq (source:find ("NPC_HeadCrab", 1, true), nil, "nor a sound script")
	T.eq (source:find ("ValveBiped", 1, true),   nil, "nor a bone")
	for _, sequence in pairs (NAMES.SEQUENCES) do
		T.eq (source:find ('"' .. sequence .. '"', 1, true), nil, "nor the sequence " .. sequence)
	end
end)

T.test ("it is frail and no faster than its pace, and spawns whole", function ()
	local walk, run = CRAB.WalkSpeed, CRAB.RunSpeed
	T.eq (CRAB.MaxHealth > 0, true,           "it has health")
	T.eq (CRAB.StartHealth,   CRAB.MaxHealth, "all of it at spawn")
	T.eq (run / walk,         2,              "it runs as Sandbox does, for its walk")
end)

T.test ("its voice is its own: the table's sounds, as the voices are shaped", function ()
	local voice = CRAB.SandVoice
	T.eq (type (voice.name), "string",          "named")
	T.eq (voice.grunt [1],   NAMES.SOUNDS.PAIN, "a light hit")
	T.eq (voice.pain [1],    NAMES.SOUNDS.PAIN, "a heavy one")
	T.eq (voice.death [1],   NAMES.SOUNDS.DIE,  "its death")
	T.eq (voice.confirm,     nil,               "no radio confirms it")
	T.eq (voice.affiliation, nil,               "and it is neither side's scream")
end)

T.test ("its death is the engine's: no human death is played and its ragdoll is left", function ()
	local played = 0
	local death = { Died = function () played = played + 1 return true end }
	local classes = Load ({ baseclass = { Get = function () return death end } })
	local class = classes [Headcrab.CLASS]
	T.eq (class.DoDeath (As (class, {}), {}, {}), nil, "it answers nothing, so the engine ragdolls it")
	T.eq (played,                                 0,   "and the death gesture is not asked")
	local combatant = classes.player_combatant
	T.eq (combatant.DoDeath (As (combatant, {}), {}, {}), true, "where a combatant's own still is")
	T.eq (played,                                         1,    "once")
end)

T.test ("it loads out from empty hands with its one weapon", function ()
	local done = {}
	local function Record (name) return function (_, what) done [#done + 1] = what and name .. " " .. what or name end end
	local ply = { StripWeapons = Record ("strip"), RemoveAllAmmo = Record ("ammo"), Give = Record ("give"),
		SwitchToDefaultWeapon = Record ("switch") }
	CRAB.Loadout (As (CRAB, ply))
	T.eq (table.concat (done, ", "), "strip, ammo, give " .. Headcrab.WEAPON .. ", switch", "what it is given, in order")
end)

T.test ("it animates by a sequence of its own, by its state and its speed", function ()
	local function Played (state, speed)
		local activity, sequence = CRAB.CalcMainActivity (As (CRAB, Crab (state, ALL_SEQUENCES)), Velocity (speed))
		return activity, sequence
	end
	local function Is (state, speed, key, what)
		local activity, sequence = Played (state, speed)
		T.eq (activity, ACT_MP_STAND_IDLE,                     what .. ": an activity every model answers for")
		T.eq (sequence, ALL_SEQUENCES [NAMES.SEQUENCES [key]], what .. ": the sequence " .. key)
	end
	Is (STATE.BURROWING, 0,   "BURROW_OUT", "burrowing out")
	Is (STATE.LOOSE,     0,   "IDLE",       "loose and still")
	Is (STATE.LOOSE,     200, "RUN",        "loose and moving")
	Is (STATE.LEAPING,   400, "LEAP",       "mid-leap")
	Is (STATE.LOOSE,     1,   "IDLE",       "drifting slower than a step is still")
end)

T.test ("a sequence its model lacks plays the idle; with no idle either the gamemode's own stands", function ()
	local onlyIdle = { [NAMES.SEQUENCES.IDLE] = 4 }
	for _, state in ipairs ({ STATE.BURROWING, STATE.LOOSE, STATE.LEAPING }) do
		local activity, sequence = CRAB.CalcMainActivity (As (CRAB, Crab (state, onlyIdle)), Velocity (300))
		T.eq (activity, ACT_MP_STAND_IDLE, "state " .. state .. ": still its own")
		T.eq (sequence, 4,                 "state " .. state .. ": the idle in the missing one's place")
	end
	local activity, sequence = CRAB.CalcMainActivity (As (CRAB, Crab (STATE.LOOSE, {})), Velocity (0))
	T.eq (activity, nil, "a model with none of them: nothing answered")
	T.eq (sequence, nil, "so the gamemode animates it as any player")
end)

-- Sandcastle's seam (S/shared.lua): GM:CalcMainActivity asks the player's class first, as
-- TranslateActivity does. The real function, lifted from the file with its neighbours stubbed.
local function SharedGamemode (classMethods)
	local NOOP = setmetatable ({}, { __index = function (t) return t end, __call = function (t) return t end })
	local GM = {}
	local env = setmetatable (
		{
			GM = GM,
			BaseClass =
			{
				CalcMainActivity = function (_, ply, velocity)
					return "base activity", "base sequence of " .. tostring (velocity)
				end,
				TranslateActivity = function () return "base" end
			},
			player_manager =
			{
				GetPlayerClass = function (ply) return ply.class end,
				RunClass = function (ply, name, ...) return classMethods [name] (ply, ...) end
			},
			baseclass = { Get = function () return classMethods end }
		}, { __index = function (_, key) return _G [key] ~= nil and _G [key] or NOOP end }
	)
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/gamemode/shared.lua")), env) ()
	return GM
end

T.test ("Sandcastle asks a player's class what its body plays, and plays the base's where it does not say", function ()
	local asked
	local GM = SharedGamemode (
		{
			CalcMainActivity = function (ply, velocity)
				asked = velocity
				if ply.says then return "class activity", 12 end
			end
		}
	)
	local activity, sequence = GM:CalcMainActivity ({ class = "any", says = true }, "its velocity")
	T.eq (asked,    "its velocity",   "the class is handed the velocity")
	T.eq (activity, "class activity", "the class's activity")
	T.eq (sequence, 12,               "and its sequence with it")
	activity, sequence = GM:CalcMainActivity ({ class = "any" }, "its velocity")
	T.eq (activity, "base activity",                 "a class that says nothing: the base's")
	T.eq (sequence, "base sequence of its velocity", "handed the same velocity")
end)

T.test ("a class with no CalcMainActivity, and a player of no class, are animated by the base", function ()
	local GM = SharedGamemode ({})
	T.eq ((GM:CalcMainActivity ({ class = "any" }, "v")), "base activity", "a class without the method")
	T.eq ((GM:CalcMainActivity ({}, "v")),                "base activity", "no class")
end)

T.test ("a capture area counts only those who take objectives, by Sandcastle's own utility", function ()
	local areas = Source ("addons/sandcastle/gamemodes/sandcastle/gamemode/gameplay/capture_areas.lua")
	local _, takers = areas:gsub ("util%.ObjectivePlayersInside%s*%(", "")
	T.eq (takers,                                  3,   "its counts, its occupants and its blockers")
	T.eq (areas:find ("util%.PlayersInside%s*%("), nil, "and never everyone inside")
end)

T.test ("shared.lua includes the crab's class and sends it to clients, a line each", function ()
	local shared = Source (T.ROOT .. "shared.lua")
	local path = "player_class/" .. Headcrab.CLASS .. ".lua"
	T.eq (shared:find ('Include%s*%("' .. path .. '"%)') ~= nil,      true, "included")
	T.eq (shared:find ('AddCSLuaFile%s*%("' .. path .. '"%)') ~= nil, true, "sent to clients")
end)

-- Burrowing out (phase 3)
-- ------------------------
-- The class's Spawn and sv_headcrab.lua, both real, in a world of fakes: a nav mesh's hiding
-- spots, players, respawn rooms, traces, the round's state.

local RND_RUNNING, STALEMATE = 4, 7

-- A func_respawnroom of team t: active unless told, holding every point unless told.
local function Room (t, active, holds)
	return
	{
		active = active ~= false,
		Team = function () return t end,
		PointIsWithin = function () return holds ~= false end
	}
end
local FL_NOTARGET, FL_DUCKING = 65536, 2
local FAR = Headcrab.MIN_ENEMY_DISTANCE + 500

-- A player standing at pos on team t.
local function Body (t, pos, class)
	local ply = { team = t, pos = pos, class = class, alive = true, observing = 0 }
	ply.nw, ply.flags, ply.sounds, ply.done = {}, {}, {}, {}
	function ply:Team () return self.team end
	function ply:IsPlayer () return true end
	function ply:Alive () return self.alive end
	function ply:GetObserverMode () return self.observing end
	function ply:GetPos () return self.pos end
	function ply:EyePos () return V (self.pos.x, self.pos.y, self.pos.z + 64) end
	function ply:SetPos (to)
		self.pos = to
		self.done [#self.done + 1] = "moved"
	end
	function ply:SetEyeAngles (angles) self.angles = angles end
	function ply:Health () return self.alive and 100 or 0 end
	function ply:Crouching () return self.crouching == true end
	function ply:Freeze (frozen) self.frozen = frozen end
	function ply:GodEnable () self.god = true end
	function ply:GodDisable () self.god = false end
	function ply:HasGodMode () return self.god == true end
	function ply:AddFlags (flag) self.flags [flag] = true end
	function ply:RemoveFlags (flag) self.flags [flag] = nil end
	function ply:IsFlagSet (flag) return self.flags [flag] == true end
	function ply:GetHull () return V (-24, -24, 0), V (24, 24, 82) end
	function ply:SetSaveValue (key, value) self.saved = self.saved or {} self.saved [key] = value end
	function ply:IsOnGround () return self.onGround ~= false end
	function ply:EmitSound (name) self.sounds [#self.sounds + 1] = name end
	function ply:SetNW2Int (key, value) self.nw [key] = value end
	function ply:GetNW2Int (key, default)
		if self.nw [key] == nil then return default end
		return self.nw [key]
	end
	return ply
end

-- world: spots (points on one nav area), players, rooms, state, setup, inactive, walls (a set of
-- spots a hull does not fit at), blind (whether nothing sees anything), draw (math.random's answer).
local function World (world)
	local clock = { now = 100 }
	local gathered, effects, hooks, props, timers = { count = 0 }, {}, {}, {}, {}
	local asked = { rooms = 0, hulls = 0 }
	world.players = world.players or {}
	local area =
	{
		GetHidingSpots = function (_, kind)
			T.eq (kind, 1, "the spots asked for are those in cover (CNavArea's HIDING_IN_COVER)")
			return world.spots or {}
		end
	}
	local registered, _, env = Load (
		{
			SERVER = true,
			FL_NOTARGET = FL_NOTARGET,
			FL_DUCKING = FL_DUCKING,
			timer = { Simple = function (delay, fn) timers [#timers + 1] = { at = clock.now + delay, fn = fn } end },
			team = { GetAllTeams = function () return { [0] = {}, [1] = {}, [TEAM_RED] = {}, [TEAM_BLUE] = {} } end },
			MASK_SOLID_BRUSHONLY = "brushes",
			MASK_PLAYERSOLID = "player solid",
			OBS_MODE_NONE = 0,
			CurTime = function () return clock.now end,
			IsValid = function (ent) return ent ~= nil and not ent.removed end,
			hook = { Add = function (event, id, fn) hooks [event] = fn end },
			math = setmetatable (
				{ random = function (low, high) return world.draw and world.draw (low, high) or low end },
				{ __index = math }
			),
			navmesh =
			{
				GetAllNavAreas = function ()
					gathered.count = gathered.count + 1
					return world.noMesh and {} or { area }
				end
			},
			player = { GetAll = function () return world.players or {} end },
			ents =
			{
				FindByClass = function (class)
					asked.rooms = asked.rooms + 1
					return class == "func_respawnroom" and world.rooms or {}
				end
			},
			team_manager = { Allied = function (a, b) return a == b end },
			util =
			{
				IsAliveInGame = function (ply) return ply:Alive () and ply:GetObserverMode () == 0 end,
				TraceLine = function (trace)
					world.sightlines = (world.sightlines or 0) + 1
					T.eq (trace.mask, "brushes", "a sightline is stopped by the world alone")
					return { Hit = world.blind ~= false }
				end,
				TraceHull = function (trace)
					asked.hulls = asked.hulls + 1
					world.hull = trace
					for spot in pairs (world.walls or {}) do
						if trace.start.x == spot.x and trace.start.y == spot.y then return { Hit = true } end
					end
					return { Hit = false }
				end,
				Effect = function (name, data) effects [#effects + 1] = { name = name, origin = data.origin } end
			},
			EffectData = function ()
				local data = {}
				function data:SetOrigin (origin) self.origin = origin end
				return data
			end
		}
	)
	env.WS.STATE = { RND_RUNNING = RND_RUNNING, STALEMATE = STALEMATE, PREGAME = 1, PREROUND = 3, TEAM_WIN = 5 }
	env.WS.Active = function () return world.inactive ~= true end
	env.WS.InSetup = function () return world.setup == true end
	env.WS.State = function () return world.state or RND_RUNNING end
	env.WS.TeamMembers = function (t)
		local found = {}
		for _, member in ipairs (world.members or {}) do
			if member:Health () > 0 and member:Team () == t then found [#found + 1] = member end
		end
		return found
	end
	env.WS.ApplyMovement = function (ply) ply.done [#ply.done + 1] = "movement as " .. ply.class end
	env.player_manager.GetPlayerClass = function (ply) return ply.class end
	env.player_manager.SetPlayerClass = function (ply, name) ply.class = name end
	env.player_manager.RunClass = function (ply, method, ...)
		local class = registered [ply.class]
		return class [method] (As (class, ply), ...)
	end
	env.SOLID_NONE = 0
	env.ents.Create = function (class)
		local prop = { class = class, done = {} }
		function prop:SetModel (model) self.model = model end
		function prop:SetPos (pos) self.pos = pos end
		function prop:SetAngles (angles) self.angles = angles end
		function prop:SetLocalPos (pos) self.localPos = pos end
		function prop:SetLocalAngles (angles) self.localAngles = angles end
		function prop:Spawn () self.spawned = true end
		function prop:SetSolid (solid) self.solid = solid end
		function prop:SetParent (parent, attachment) self.parent, self.attachment = parent, attachment end
		function prop:FollowBone (parent, bone) self.parent, self.bone = parent, bone end
		function prop:SetPreventTransmit (ply, prevent) self.hiddenFrom = prevent and ply or nil end
		function prop:Remove () self.removed = true end
		table.insert (props, prop)
		return prop
	end
	setfenv (assert (loadfile (T.ROOT .. "sv_headcrab.lua")), env) ()
	local class = registered [Headcrab.CLASS]
	return
	{
		clock = clock,
		gathered = gathered,
		effects = effects,
		hooks = hooks,
		Glue = env.WS.Headcrab,
		env = env,
		registered = registered,
		props = props,
		players = world.players,
		asked = asked,
		given = world,
		-- the clock moved on by seconds, each timer due by then run once, in order
		Pass = function (seconds)
			clock.now = clock.now + seconds
			local due = {}
			for i = #timers, 1, -1 do
				if timers [i].at <= clock.now + 1e-9 then table.insert (due, 1, table.remove (timers, i)) end
			end
			for _, entry in ipairs (due) do entry.fn () end
			return #due
		end,
		class = class,
		-- a crab of BLU spawning at its team's spawn
		Spawn = function (at)
			local crab = Body (TEAM_BLUE, at or V (-9000, 0, 0), Headcrab.CLASS)
			-- among the players, as it is in the game
			world.players = world.players or {}
			table.insert (world.players, crab)
			class.Spawn (As (class, crab))
			return crab
		end
	}
end

local SPOT, TEAM_SPAWN = V (2000, 0, 16), V (-9000, 0, 0)

local function StateOf (ply) return ply.nw [Headcrab.STATE_KEY] end

T.test ("a crab spawns at a hiding spot, facing a way drawn for it, after its base's own spawn", function ()
	local world = World ({ spots = { SPOT }, draw = function (low, high) return high end })
	local crab = world.Spawn ()
	T.eq (crab.baseSpawns, 1,      "the base's Spawn ran")
	T.eq (crab.pos.x,      SPOT.x, "moved to the spot")
	T.eq (crab.pos.y,      SPOT.y, "moved to the spot")
	T.eq (crab.pos.z,      SPOT.z, "at its height")
	T.eq (crab.angles.y,   359,    "a yaw drawn from the whole turn")
	T.eq (crab.angles.p,   0,      "level")
end)

T.test ("it comes up burrowing: taking no damage, no target, with its sound and its dirt", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	T.eq (StateOf (crab),             STATE.BURROWING,         "burrowing, for clients too")
	T.eq (crab.god,                   true,                    "taking no damage")
	T.eq (crab.flags [FL_NOTARGET],   true,                    "no target for an NPC")
	T.eq (crab.sounds [1],            NAMES.SOUNDS.BURROW_OUT, "its sound, the table's")
	T.eq (world.effects [1].name,     NAMES.BURROW_EFFECT,     "its dirt, the table's")
	T.eq (world.effects [1].origin.x, SPOT.x,                  "where it comes up")
end)

T.test ("a burrowing crab is held by its class's own Move, never by the freeze the round uses", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	T.eq (crab.frozen,                                           nil,  "Freeze is never called: it is the round's")
	T.eq (CRAB.Move (As (CRAB, Crab (STATE.BURROWING, {})), {}), true, "its Move answers true: no movement is run")
	T.eq (CRAB.Move (As (CRAB, Crab (STATE.LOOSE, {})), {}),     nil,  "loose: the engine's movement")
	T.eq (CRAB.Move (As (CRAB, Crab (STATE.LEAPING, {})), {}),   nil,  "leaping: the engine's movement")
	T.eq (CRAB.Move (As (CRAB, Crab (nil, {})), {}),             nil,  "no state: the engine's movement")
end)

T.test ("the burrow ends by its own timer, with no weapon thinking: no sooner than its time", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	T.eq (world.Pass (NAMES.BURROW_SECONDS - 0.05), 0,               "nothing due before its time")
	T.eq (StateOf (crab),                           STATE.BURROWING, "still in the ground")
	T.eq (crab.god,                                 true,            "still unhurt")
	T.eq (world.Pass (0.05),                        1,               "its one timer, at its time")
	T.eq (StateOf (crab),                           STATE.LOOSE,     "loose")
	T.eq (crab.god,                                 false,           "it can be hurt")
	T.eq (crab.flags [FL_NOTARGET],                 nil,             "and seen")
	T.eq (crab.sandBurrow,                          nil,             "nothing of the burrow is left on it")
	T.eq (world.Pass (60),                          0,               "and no timer runs on")
	T.eq (StateOf (crab),                           STATE.LOOSE,     "it stays loose until it leaps")
end)

T.test ("the leap's clock does not end a burrow: one owner", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	world.Glue.AdvanceLeap (crab, world.clock.now + NAMES.BURROW_SECONDS + 5)
	T.eq (StateOf (crab), STATE.BURROWING, "still burrowing: the timer's to end")
	T.eq (crab.god,       true,            "and still unhurt")
end)

T.test ("the burrow undoes only what it set: a player unhurt or untargeted already stays so", function ()
	local world = World ({ spots = { SPOT } })
	local crab = Body (TEAM_BLUE, TEAM_SPAWN, Headcrab.CLASS)
	crab.god = true
	crab.flags [FL_NOTARGET] = true
	world.Glue.StartBurrow (crab, world.clock.now)
	world.Pass (NAMES.BURROW_SECONDS)
	T.eq (StateOf (crab),           STATE.LOOSE, "out of the ground")
	T.eq (crab.god,                 true,        "the god mode something else gave it is not taken")
	T.eq (crab.flags [FL_NOTARGET], true,        "nor its no-target")
end)

T.test ("a round's freeze over a burrowing crab is left as it is when the burrow ends", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	crab:Freeze (true)
	world.Pass (NAMES.BURROW_SECONDS)
	T.eq (StateOf (crab), STATE.LOOSE, "out of the ground")
	T.eq (crab.frozen,    true,        "and frozen still: the round's to lift")
	local died = world.Spawn ()
	died:Freeze (true)
	world.hooks.PostPlayerDeath (died)
	T.eq (died.frozen, true, "a death in the burrow leaves the freeze too")
end)

-- What ends a life, or a crab's part in it, while it is still in the ground.
local LEAVINGS =
{
	{ "its death", function (world, crab) world.hooks.PostPlayerDeath (crab) end },
	{ "its next spawn (a joinclass in its respawn room, a team switch)", function (world, crab)
		crab.class = "player_hl2_combine_soldier"
		world.hooks.PlayerSpawn (crab)
	end },
	{ "a team switch that neither kills nor spawns it", function (world, crab)
		crab.team, crab.class = TEAM_RED, "player_hl2_rebel"
		world.Pass (NAMES.BURROW_SECONDS)
	end },
	{ "taking a class that is no crab's, unspawned", function (world, crab)
		crab.class = "player_hl2_combine_soldier"
		world.Pass (NAMES.BURROW_SECONDS)
	end }
}

T.test ("a burrow cut short leaves no flag set: death, respawn, another class, another team", function ()
	for _, case in ipairs (LEAVINGS) do
		local world = World ({ spots = { SPOT } })
		local crab = world.Spawn ()
		case [2] (world, crab)
		T.eq (crab.god,                          false, case [1] .. ": no longer unhurt")
		T.eq (crab.flags [FL_NOTARGET],          nil,   case [1] .. ": a target again")
		T.eq (crab.sandBurrow,                   nil,   case [1] .. ": nothing of the burrow left on it")
		T.eq (StateOf (crab) ~= STATE.BURROWING, true,  case [1] .. ": not burrowing")
		world.Pass (NAMES.BURROW_SECONDS + 1)
		T.eq (crab.god, false, case [1] .. ": and the old timer, when it comes, changes nothing")
	end
end)

T.test ("a burrow's timer does nothing to the life after it: a crab respawned is in its new burrow", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	world.Pass (NAMES.BURROW_SECONDS - 0.5)
	world.hooks.PlayerSpawn (crab)
	world.class.Spawn (As (world.class, crab))
	world.Pass (0.5)
	T.eq (StateOf (crab), STATE.BURROWING, "the first burrow's timer leaves the second in the ground")
	T.eq (crab.god,       true,            "and unhurt")
	world.Pass (NAMES.BURROW_SECONDS - 0.5)
	T.eq (StateOf (crab), STATE.LOOSE, "which ends at its own time")
	T.eq (crab.god,       false,       "hurt as any")
end)

T.test ("a player gone before the burrow's time is left alone by its timer", function ()
	local world = World ({ spots = { SPOT } })
	local crab = world.Spawn ()
	crab.removed = true
	crab.GodDisable = function () error ("a player gone is not touched") end
	world.Pass (NAMES.BURROW_SECONDS)
	T.eq (StateOf (crab), STATE.BURROWING, "untouched")
end)

-- Each way there is no spot: the crab stays where its team spawned it and burrows out there.
local NO_SPOT =
{
	{ "a map with no nav mesh", { noMesh = true, spots = { SPOT } } },
	{ "a mesh with no hiding spots", { spots = {} } },
	{ "rounds not running", { spots = { SPOT }, inactive = true } },
	{ "setup", { spots = { SPOT }, setup = true } },
	{ "waiting for players", { spots = { SPOT }, state = 1 } },
	{ "before the round", { spots = { SPOT }, state = 3 } },
	{ "humiliation", { spots = { SPOT }, state = 5 } },
	{ "a hull that does not fit", { spots = { SPOT }, walls = { [SPOT] = true } } },
	{ "an enemy's respawn room", { spots = { SPOT },
		rooms = { Room (TEAM_RED) } } },
	{ "an enemy near the spot", { spots = { SPOT }, players = { Body (TEAM_RED, V (SPOT.x + 100, 0, 16)) } } },
	{ "an enemy who sees the spot", { spots = { SPOT }, players = { Body (TEAM_RED, V (SPOT.x + FAR, 0, 16)) },
		blind = false } }
}

T.test ("with no spot to take it stays at its team's spawn, and burrows out there all the same", function ()
	for _, case in ipairs (NO_SPOT) do
		local world = World (case [2])
		local crab = world.Spawn (TEAM_SPAWN)
		T.eq (crab.pos,       TEAM_SPAWN,      case [1] .. ": where its team spawned it")
		T.eq (#crab.done,     0,               case [1] .. ": never moved")
		T.eq (StateOf (crab), STATE.BURROWING, case [1] .. ": burrowing out all the same")
	end
end)

T.test ("the field is open in a round under way and in sudden death", function ()
	for _, state in ipairs ({ RND_RUNNING, STALEMATE }) do
		local crab = World ({ spots = { SPOT }, state = state }).Spawn (TEAM_SPAWN)
		T.eq (crab.pos.x, SPOT.x, "state " .. state .. ": at the spot")
	end
end)

T.test ("what does not bar a spot: its own side's respawn room, a shut room, an ally, the dead, a watcher", function ()
	local dead, watcher = Body (TEAM_RED, V (SPOT.x + 50, 0, 16)), Body (TEAM_RED, V (SPOT.x + 50, 0, 16))
	dead.alive, watcher.observing = false, 5
	local cases =
	{
		{ "its own side's room", { rooms = { Room (TEAM_BLUE) } } },
		{ "a room not active", { rooms = { Room (TEAM_RED, false) } } },
		{ "a room elsewhere", { rooms = { Room (TEAM_RED, true, false) } } },
		{ "an ally beside it", { players = { Body (TEAM_BLUE, V (SPOT.x + 50, 0, 16)) }, blind = false } },
		{ "a dead enemy", { players = { dead }, blind = false } },
		{ "a watching one", { players = { watcher }, blind = false } },
		{ "an enemy far off who cannot see it", { players = { Body (TEAM_RED, V (SPOT.x + FAR, 0, 16)) } } }
	}
	for _, case in ipairs (cases) do
		case [2].spots = { SPOT }
		local crab = World (case [2]).Spawn (TEAM_SPAWN)
		T.eq (crab.pos.x, SPOT.x, case [1] .. ": the spot is taken")
	end
end)

T.test ("a crab is not kept from a spot by itself or by a crab of its side already there", function ()
	local world = World ({ spots = { SPOT }, blind = false })
	local first = world.Spawn (V (SPOT.x + 10, 0, 16))
	T.eq (first.pos.x, SPOT.x, "standing beside the spot as it spawns, it takes it")
	local second = world.Spawn (TEAM_SPAWN)
	T.eq (second.pos.x, SPOT.x, "and so does the next of its side")
end)

T.test ("the map's hiding spots are gathered once, and again after the map is cleaned up", function ()
	local world = World ({ spots = { SPOT } })
	world.Spawn ()
	world.Spawn ()
	T.eq (world.gathered.count, 1, "once for two spawns")
	world.hooks.PostCleanupMap ()
	world.Spawn ()
	T.eq (world.gathered.count, 2, "again after a cleanup")
end)

T.test ("a crab's state does not outlive its life: cleared at its death and before its next spawn", function ()
	for _, event in ipairs ({ "PostPlayerDeath", "PlayerSpawn" }) do
		local world = World ({ spots = { SPOT } })
		local crab = world.Spawn ()
		world.Pass (NAMES.BURROW_SECONDS)
		world.Glue.StartLeap (crab, world.clock.now)
		world.hooks [event] (crab)
		T.eq (StateOf (crab), STATE.NONE, event .. ": no state")
	end
end)

T.test ("the hooks leave a player who is no crab as they found them", function ()
	local world = World ({ spots = { SPOT } })
	local soldier = Body (TEAM_BLUE, TEAM_SPAWN, "player_hl2_combine_soldier")
	soldier.frozen, soldier.god = true, true
	soldier.flags [FL_NOTARGET] = true
	world.hooks.PostPlayerDeath (soldier)
	world.hooks.PlayerSpawn (soldier)
	world.Glue.AdvanceLeap (soldier, 500)
	T.eq (soldier.frozen,                  true, "a frozen soldier stays frozen (the round's own freeze)")
	T.eq (soldier.god,                     true, "and unhurt")
	T.eq (soldier.flags [FL_NOTARGET],     true, "and no target")
	T.eq (soldier.nw [Headcrab.STATE_KEY], nil,  "and is given no state")
end)

-- Where it comes up, and at what cost
-- -----------------------------------

T.test ("the war's soldiers are enemies as players are: a spot beside one, or in its sight, is not taken", function ()
	local function Soldier (t, pos, alive)
		local soldier = Body (t, pos, nil)
		soldier.alive = alive ~= false
		soldier.IsPlayer = function () return false end
		return soldier
	end
	local near, far = V (SPOT.x + 100, 0, 16), V (SPOT.x + FAR, 0, 16)
	local cases =
	{
		{ "an enemy soldier near the spot", { members = { Soldier (TEAM_RED, near) } }, false },
		{ "an enemy soldier who sees it", { members = { Soldier (TEAM_RED, far) }, blind = false }, false },
		{ "a soldier of its own side beside it", { members = { Soldier (TEAM_BLUE, near) }, blind = false }, true },
		{ "a dead enemy soldier", { members = { Soldier (TEAM_RED, near, false) }, blind = false }, true },
		{ "no war running: no soldiers", { members = {} }, true }
	}
	for _, case in ipairs (cases) do
		case [2].spots = { SPOT }
		local crab = World (case [2]).Spawn (TEAM_SPAWN)
		T.eq (crab.pos.x == SPOT.x, case [3], case [1])
	end
end)

T.test ("a spawn on a 6,000-spot mesh among 12 enemies costs a bounded few traces, the rooms read once", function ()
	local spots, enemies = {}, {}
	for i = 1, 6000 do spots [i] = V ((i % 100) * 64, math.floor (i / 100) * 64, 16) end
	for i = 1, 12 do enemies [i] = Body (TEAM_RED, V (-1500 - i * 40, -1500, 16)) end
	local tries = Headcrab.SPAWN_TRIES
	for _, blind in ipairs ({ true, false }) do
		local given = { spots = spots, players = { unpack (enemies) }, blind = blind }
		given.rooms = { Room (TEAM_RED, true, false) }
		local seed = 11
		given.draw = function (low, high)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return low + seed % (high - low + 1)
		end
		local world = World (given)
		world.Spawn (TEAM_SPAWN)
		local what = blind and "nothing seen" or "every spot seen"
		T.eq ((given.sightlines or 0) <= tries * 12, true, what .. ": sightlines traced: " .. (given.sightlines or 0))
		T.eq (world.asked.hulls <= tries,            true, what .. ": hulls traced: " .. world.asked.hulls)
		T.eq (world.asked.rooms,                     1,    what .. ": the respawn rooms found once")
	end
end)

T.test ("200 crabs against a still enemy come up in many places", function ()
	local spots = {}
	for i = 1, 500 do spots [i] = V (i * 10, 0, 16) end
	local seed = 5
	local given = { spots = spots, players = { Body (TEAM_RED, V (-900, 0, 16)) } }
	given.draw = function (low, high)
		seed = (seed * 1103515245 + 12345) % 2147483648
		return low + seed % (high - low + 1)
	end
	local world = World (given)
	local used, count = {}, 0
	for _ = 1, 200 do
		local crab = world.Spawn (TEAM_SPAWN)
		if not used [crab.pos.x] then
			used [crab.pos.x] = true
			count = count + 1
		end
		table.remove (given.players)
	end
	T.eq (count >= 60, true, "distinct spots: " .. count)
end)

-- Possession (phase 5)
-- --------------------
-- sv_headcrab.lua's DescribeVictim and Possess and the host's class, all real. A player here has
-- what the engine would be asked: a body, weapons, ammo, a pace.

local VICTIM_MODEL = "models/player/group03/male_07.mdl"

-- What each model has to carry a crab by: HL2's citizens have both.
local RIGS =
{
	[VICTIM_MODEL] = { attachments = { [NAMES.HEAD_ATTACHMENT] = 3 }, bones = { [NAMES.HEAD_BONE] = 6 } },
	[NAMES.MODEL] = { attachments = {}, bones = {} }
}

local function Gun (class, clip1, clip2)
	local weapon = { class = class, clip1 = clip1, clip2 = clip2 }
	function weapon:GetClass () return self.class end
	function weapon:Clip1 () return self.clip1 end
	function weapon:Clip2 () return self.clip2 end
	function weapon:SetClip1 (clip) self.clip1 = clip end
	function weapon:SetClip2 (clip) self.clip2 = clip end
	return weapon
end

-- Gives ply a body the engine would answer for: model, skin, bodygroups, weapons, ammo, pace.
local function Embody (ply, body)
	ply.model, ply.skin, ply.bodygroups = body.model, body.skin or 0, body.bodygroups or {}
	ply.weapons, ply.ammo = body.weapons or {}, body.ammo or {}
	ply.walk, ply.run, ply.maxHealth, ply.health, ply.armor = body.walk, body.run, body.maxHealth, body.health, 0
	ply.yaw, ply.velocity = body.yaw or 0, body.velocity or V (0, 0, 0)
	-- the attachments and bones of the model it wears, unless the test gives it others
	ply.attachments, ply.bones = body.attachments, body.bones
	function ply:GetModel () return self.model end
	function ply:SetModel (model)
		self.model = model
		self.done [#self.done + 1] = "model"
	end
	function ply:GetSkin () return self.skin end
	function ply:SetSkin (skin) self.skin = skin end
	function ply:GetBodyGroups ()
		local groups = {}
		for id in pairs (self.bodygroups) do groups [#groups + 1] = { id = id } end
		return groups
	end
	function ply:GetBodygroup (id) return self.bodygroups [id] end
	function ply:SetBodygroup (id, value) self.bodygroups [id] = value end
	function ply:GetWeapons () return self.weapons end
	function ply:GetAmmo () return self.ammo end
	function ply:StripWeapons () self.weapons = {} end
	function ply:RemoveAllAmmo () self.ammo = {} end
	function ply:Give (class, noAmmo)
		T.eq (noAmmo, true, class .. " is given with no ammo of its own: the record's is set after")
		local weapon = Gun (class, 99, 99)
		self.weapons [#self.weapons + 1] = weapon
		return weapon
	end
	function ply:SetAmmo (count, id) self.ammo [id] = count end
	function ply:SwitchToDefaultWeapon () self.switched = (self.switched or 0) + 1 end
	function ply:GetWalkSpeed () return self.walk end
	function ply:GetRunSpeed () return self.run end
	function ply:SetWalkSpeed (speed) self.walk = speed end
	function ply:SetRunSpeed (speed) self.run = speed end
	function ply:GetMaxHealth () return self.maxHealth end
	function ply:SetMaxHealth (health) self.maxHealth = health end
	function ply:SetHealth (health) self.health = health end
	function ply:SetArmor (armor) self.armor = armor end
	function ply:EyeAngles () return { p = 0, y = self.yaw, r = 0 } end
	function ply:GetVelocity () return self.velocity end
	function ply:SetLocalVelocity (velocity) self.velocity = velocity end
	function ply:SetupHands () self.hands = (self.hands or 0) + 1 end
	function ply:LookupAttachment (name) return (self.attachments or RIGS [self.model].attachments) [name] or 0 end
	function ply:LookupBone (name) return (self.bones or RIGS [self.model].bones) [name] end
	function ply:DeleteOnRemove (ent) self.deletes = ent end
	return ply
end

local function Rebel (pos)
	return Embody (Body (TEAM_RED, pos, "player_hl2_rebel"),
		{
			model = VICTIM_MODEL, skin = 2, bodygroups = { [1] = 3, [2] = 0 },
			weapons = { Gun ("weapon_smg1", 31, 2), Gun ("weapon_crowbar", -1, -1) },
			ammo = { [4] = 90, [9] = 1 },
			walk = 190, run = 320, maxHealth = 125, health = 60, yaw = 135
		}
	)
end

-- A crab loose in the world, and the record of a rebel it has just killed.
local function Taken (victim, given)
	given = given or {}
	given.spots = {}
	local world = World (given)
	local crab = Embody (world.Spawn (V (10, 20, 30)),
		{ model = NAMES.MODEL, walk = 190, run = 380, maxHealth = 40, health = 40 }
	)
	crab.velocity = V (450, 0, 220)
	crab.weapons = { Gun (Headcrab.WEAPON, -1, -1) }
	world.Pass (NAMES.BURROW_SECONDS)
	crab.done = {}
	victim = victim or Rebel (V (700, -40, 12))
	local record = Headcrab.CreatePossession (world.Glue.DescribeVictim (victim))
	return world, crab, record, victim
end

local function WeaponsOf (ply)
	local list = {}
	for i, weapon in ipairs (ply.weapons) do list [i] = weapon.class .. " " .. weapon.clip1 .. "/" .. weapon.clip2 end
	return table.concat (list, ", ")
end

T.test ("a victim is described by all a body is: class, model, weapons with their clips, ammo, pace, place", function ()
	local _, _, record = Taken ()
	T.eq (record.class,             "player_hl2_rebel", "its class")
	T.eq (record.model,             VICTIM_MODEL,       "its model")
	T.eq (record.skin,              2,                  "its skin")
	T.eq (record.bodygroups [1],    3,                  "its bodygroups")
	T.eq (record.bodygroups [2],    0,                  "each of them")
	T.eq (#record.weapons,          2,                  "its weapons")
	T.eq (record.weapons [1].class, "weapon_smg1",      "in order")
	T.eq (record.weapons [1].clip1, 31,                 "with what was in the clip")
	T.eq (record.weapons [1].clip2, 2,                  "and the second")
	T.eq (record.ammo [4],          90,                 "its ammo, by type")
	T.eq (record.walk,              190,                "its walk")
	T.eq (record.run,               320,                "its run")
	T.eq (record.maxHealth,         125,                "its full health, not what it had left")
	T.eq (record.pos.x,             700,                "where it stood")
	T.eq (record.pos.z,             12,                 "at its height")
	T.eq (record.yaw,               135,                "the way it faced")
end)

T.test ("a crab that possesses a body is the host's class, in the victim's body, where it stood", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	T.eq (crab.class,          Headcrab.HOST_CLASS, "the host's class")
	T.eq (crab.model,          VICTIM_MODEL,        "the victim's model")
	T.eq (crab.skin,           2,                   "its skin")
	T.eq (crab.bodygroups [1], 3,                   "its bodygroups")
	T.eq (crab.pos.x,          700,                 "where the victim stood")
	T.eq (crab.pos.y,          -40,                 "exactly")
	T.eq (crab.pos.z,          12,                  "at its height")
	T.eq (crab.angles.y,       135,                 "facing as it faced")
	T.eq (crab.velocity.x,     0,                   "the leap's speed gone")
	T.eq (crab.velocity.z,     0,                   "all of it")
	T.eq (crab.team,           TEAM_BLUE,           "on the crab's own team still")
	T.eq (crab.sandPossession, record,              "the record on the player, where a reload keeps it")
end)

T.test ("the host carries the victim's weapons, clips and ammo, at its pace and its full health", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	T.eq (WeaponsOf (crab), "weapon_smg1 31/2, weapon_crowbar -1/-1", "the victim's weapons and clips, not its own")
	T.eq (crab.ammo [4],    90,                                       "its ammo")
	T.eq (crab.ammo [9],    1,                                        "of each type")
	T.eq (crab.walk,        190,                                      "its walk")
	T.eq (crab.run,         320,                                      "its run")
	T.eq (crab.maxHealth,   125,                                      "its full health")
	T.eq (crab.health,      125,                                      "whole, whatever the victim had left")
	T.eq (crab.armor,       0,                                        "and no armour")
	T.eq (crab.hands,       1,                                        "its hands made for the weapons' view models")
	T.eq (crab.switched,    1,                                        "a weapon in them")
end)

T.test ("the host's body is fitted after its class is: its hull is its new class's", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	local fitted
	for place, what in ipairs (crab.done) do
		if what == "movement as " .. Headcrab.HOST_CLASS then fitted = place end
	end
	T.eq (fitted ~= nil,                               true, "its movement is applied as the host's class")
	T.eq (world.registered [Headcrab.HOST_CLASS].Body, nil,  "which names no body: the standard one's")
end)

-- A rebel crouched at pos, and the low place it crouches in: no standing hull fits there.
local function CrouchedRebel (crouching)
	local victim = Rebel (V (700, -40, 12))
	victim.crouching = crouching
	return victim
end

T.test ("a victim is described as ducking or not", function ()
	local _, _, ducked = Taken (CrouchedRebel (true))
	local _, _, stood = Taken (CrouchedRebel (false))
	T.eq (ducked.ducking, true,  "crouched")
	T.eq (stood.ducking,  false, "standing")
end)

T.test ("a host taken crouched where the standing hull does not fit starts ducked", function ()
	local victim = CrouchedRebel (true)
	local world, crab, record = Taken (victim, { walls = { [victim.pos] = true } })
	world.Glue.Possess (crab, record)
	local trace = world.given.hull
	T.eq (crab.flags [FL_DUCKING], true,           "ducked")
	T.eq (crab.saved.m_bDucked,    true,           "and the engine's movement told so")
	T.eq (trace.start.x,           700,            "the hull tried where the victim stood")
	T.eq (trace.endpos.z,          12,             "in place")
	T.eq (trace.maxs.z,            82,             "the host's standing hull, as its movement set it")
	T.eq (trace.mins.x,            -24,            "its width")
	T.eq (trace.mask,              "player solid", "against what stops a player")
	T.eq (trace.filter,            crab,           "itself aside")
	local asked
	for place, what in ipairs (crab.done) do
		if what == "movement as " .. Headcrab.HOST_CLASS then asked = place end
	end
	T.eq (asked ~= nil, true, "after its hull is the host's")
end)

T.test ("a host taken crouched where the standing hull fits stands", function ()
	local world, crab, record = Taken (CrouchedRebel (true))
	world.Glue.Possess (crab, record)
	T.eq (crab.flags [FL_DUCKING], nil, "not ducked")
	T.eq (crab.saved,              nil, "nothing told the engine")
end)

T.test ("a host taken standing stands, and no hull is tried: the victim stood there", function ()
	local victim = CrouchedRebel (false)
	local world, crab, record = Taken (victim, { walls = { [victim.pos] = true } })
	local hulls = world.asked.hulls
	world.Glue.Possess (crab, record)
	T.eq (crab.flags [FL_DUCKING], nil,   "not ducked")
	T.eq (world.asked.hulls,       hulls, "no trace")
end)

T.test ("a host is no crab: no state, free to move, hurt and targeted, and its pick is still the crab", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	T.eq (StateOf (crab),           STATE.NONE, "no crab's state")
	T.eq (crab.god,                 false,      "not unhurt")
	T.eq (crab.flags [FL_NOTARGET], nil,        "a target")
	T.eq (world.Glue.IsCrab (crab), false,      "no crab")
	T.eq (crab.SetNW2String,        nil,        "its chosen class is never written: it spawns a crab again")
end)

T.test ("the host's model and loadout run again leave it as it was (a bot's kit, a map's refit)", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	crab.model, crab.weapons, crab.ammo = "models/other.mdl", {}, {}
	world.env.player_manager.RunClass (crab, "SetModel")
	world.env.player_manager.RunClass (crab, "Loadout")
	T.eq (crab.model,       VICTIM_MODEL,                             "the victim's model again, not the player's own")
	T.eq (WeaponsOf (crab), "weapon_smg1 31/2, weapon_crowbar -1/-1", "the victim's weapons again")
	T.eq (crab.ammo [4],    90,                                       "and ammo")
	T.eq (#world.props,     1,                                        "and still one crab on its head")
end)

T.test ("a headcrab sits on the host's head: the crab's model at the head attachment, unseen by the host", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	local prop = world.props [1]
	T.eq (#world.props,    1,              "one prop")
	T.eq (prop.class,      "prop_dynamic", "a dynamic prop")
	T.eq (prop.model,      NAMES.MODEL,    "the crab's model, the table's")
	T.eq (prop.spawned,    true,           "spawned")
	T.eq (prop.solid,      0,              "in no one's way")
	T.eq (prop.parent,     crab,           "parented to the host")
	T.eq (prop.attachment, 3,              "at its model's head attachment")
	T.eq (prop.bone,       nil,            "not by the bone")
	T.eq (prop.hiddenFrom, crab,           "never sent to the host itself: it would fill its view")
	T.eq (crab.deletes,    prop,           "and gone with the player")
end)

T.test ("a model with no head attachment carries the crab on its head bone", function ()
	local world, crab, record = Taken ()
	crab.attachments, crab.bones = {}, { [NAMES.HEAD_BONE] = 6 }
	world.Glue.Possess (crab, record)
	local prop = world.props [1]
	T.eq (prop.parent,     crab, "on the host")
	T.eq (prop.bone,       6,    "following its head bone")
	T.eq (prop.attachment, nil,  "no attachment")
end)

T.test ("a model with neither a head attachment nor a head bone is possessed all the same, with no prop", function ()
	local world, crab, record = Taken ()
	crab.attachments, crab.bones = {}, {}
	world.Glue.Possess (crab, record)
	T.eq (crab.class,            Headcrab.HOST_CLASS, "possessed")
	T.eq (#world.props,          0,                   "no prop is made that could not be placed")
	T.eq (crab.sandHeadcrabProp, nil,                 "and none is kept")
end)

T.test ("a host's death, and its next spawn, end the possession: no record, no prop", function ()
	for _, event in ipairs ({ "PostPlayerDeath", "PlayerSpawn" }) do
		local world, crab, record = Taken ()
		world.Glue.Possess (crab, record)
		world.hooks [event] (crab)
		T.eq (crab.sandPossession,     nil,  event .. ": the record is gone")
		T.eq (world.props [1].removed, true, event .. ": the prop is removed")
		T.eq (crab.sandHeadcrabProp,   nil,  event .. ": and forgotten")
	end
end)

T.test ("a map cleaned up takes the props with it: each living host's is made again", function ()
	local world, crab, record = Taken ()
	world.Glue.Possess (crab, record)
	local dead = Embody (Body (TEAM_BLUE, V (0, 0, 0), Headcrab.HOST_CLASS), { model = VICTIM_MODEL })
	dead.alive, dead.sandPossession = false, record
	table.insert (world.players, dead)
	world.props [1].removed = true
	world.hooks.PostCleanupMap ()
	T.eq (#world.props,           2,               "one more prop")
	T.eq (world.props [2].parent, crab,            "on the living host")
	T.eq (crab.sandHeadcrabProp,  world.props [2], "kept as its own")
end)

T.test ("the host's class is a combatant no one picks: on no menu's terms a creature, kept from bots", function ()
	local world = World ({})
	local host = world.registered [Headcrab.HOST_CLASS]
	T.eq (host ~= nil, true, "registered")
	T.eq (host.BotPlayable, false, "kept from bots")
	T.eq (host.Creature, nil, "no creature: a human body")
	T.eq (host.TakesObjectives, nil, "it captures and carries as any player of its team")
	T.eq (host.Footsteps, nil, "and is heard")
	T.eq (host.Spawn, world.registered.player_combatant.Spawn, "it has no spawn of its own: no one spawns as it")
	T.eq (type (host.DisplayName), "string", "named")
	local shared = Source (T.ROOT .. "shared.lua")
	local path = "player_class/" .. Headcrab.HOST_CLASS .. ".lua"
	T.eq (shared:find ('Include%s*%("' .. path .. '"%)') ~= nil,      true, "included")
	T.eq (shared:find ('AddCSLuaFile%s*%("' .. path .. '"%)') ~= nil, true, "sent to clients")
	local universes = Source (T.ROOT .. "sh_universes.lua")
	T.eq (universes:find (Headcrab.HOST_CLASS, 1, true), nil, "and on no roster")
end)

-- sv_classes.lua's timer, the real one: a live bot in its own respawn room takes the class its
-- team needs. One found in a class kept from bots (a body it took) is left in it.
T.test ("the bots' class timer leaves a bot in a class kept from bots as it is", function ()
	local NOOP = setmetatable ({}, { __index = function (t) return t end, __call = function (t) return t end })
	local tick, joined = nil, {}
	local classes = { soldier = { Role = "soldier" }, medic = { Role = "medic" }, host = { BotPlayable = false } }
	local function Bot (class)
		local bot = { class = class }
		function bot:Alive () return true end
		function bot:Team () return TEAM_BLUE end
		function bot:WorldSpaceCenter () return V (0, 0, 0) end
		return bot
	end
	local held, plain = Bot ("host"), Bot ("soldier")
	local now = 10
	local env = setmetatable (
		{
			GM = {},
			WS =
			{
				TeamPlay = function () return true end,
				Spectator = { PlayClassesOf = function () return { "medic" } end, ChosenClass = function () return "" end }
			},
			CurTime = function () return now end,
			baseclass = { Get = function (name) return classes [name] or {} end },
			player_manager = { GetPlayerClass = function (ply) return ply.class end },
			player = { GetBots = function () return { held, plain } end },
			team = { GetPlayers = function () return {} end },
			ents = { FindByClass = function () return { Room (TEAM_BLUE) } end },
			gameplay_system = { Capture = { Started = function () return false end } },
			timer = { Create = function (name, _, _, fn) if name == "ws_bot_reevaluate_class" then tick = fn end end },
			math = setmetatable ({ Rand = function (low) return low end }, { __index = math }),
			concommand = NOOP,
			hook = NOOP
		}, { __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "sv_classes.lua")), env) ()
	env.WS.JoinClass = function (bot, class) joined [#joined + 1] = bot.class .. " -> " .. class end
	tick ()
	now = now + 60
	tick ()
	T.eq (table.concat (joined, ", "), "soldier -> medic", "the soldier changes; the host is left")
end)

T.finish ()
