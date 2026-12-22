-- The AI war's NPC soldier as a folder entity (WetSands' entities/entities/npc_nextsoldier/): what
-- the war's hooks once installed on it is its own, and npc_ctfbot and npc_civilian derive from it.
-- Over T.LoadEntity of its init.lua, as GMod registers it, with fakes for what it reads at load.
local T = dofile ("tests/harness.lua")
-- The walker's seam (nextsoldier.locomotion.path_walker), recording the model each spec's
-- pricer and twin were made of in place of the binary's handle.
nextsoldier.locomotion.path_walker.New = function (model) return { model = model }, { model = model } end

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local ENTITIES = WETSANDS .. "entities/entities/"
local FOLDER = ENTITIES .. "npc_nextsoldier/"
local NEXTBOT2 = "addons/nextsoldier/lua/entities/base_nextbot2/"
local AIWAR = WETSANDS .. "gamemode/battle_brawlers/"
-- the war's bot player class, whose folder holds the bot's half of the port
local BOT_FOLDER = WETSANDS .. "entities/nextbots/player_beachbot/"
local HL2Path = nextsoldier.locomotion.path_hl2

local function ReadFile (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

local function Lines (command)
	local list, lines = io.popen (command), {}
	for line in list:lines () do lines [#lines + 1] = line end
	list:close ()
	table.sort (lines)
	return lines
end

-- Every method the war's hooks installed on its soldier, read from gamemode/sh_war_soldier.lua
-- before the entity took them in.
local WAR_SOLDIER_METHODS =
{
	"TakeVoice", "PainFeedback", "CustomThink", "OnLeaveGround", "RappelBegin", "RappelRun", "RappelEnd", "Rappel",
	"Gear", "ArmFor", "OnWeaponChange", "OnAnimEvent", "OnLandOnGround", "NoticeNoise", "CustomInitialize",
	"SteerSelf", "ShowHeldPath", "HoldFeet", "OnIdle", "OnChaseEnemy", "OnAvoidEnemy", "OnIdleEnemy",
	"OnRangeAttack", "OnMeleeAttack", "OnTraceAttack", "OnTakeDamage", "OnSpotted", "OnLost", "OnNewEnemy",
	"OnLastEnemy", "OnNavAreaChanged", "GetGroundEntity", "RepathNow", "GetPathGenerator", "GetNativePathSpec",
	"GetLinkCost", "ShouldRun", "WarKit", "TakeStance", "ShouldPlayJump", "GetAnimation", "OnDealtDamage",
	"ClientRagdoll", "CannedDeath", "BurstDeath", "OnDeath"
}

local FOLDER_FILES =
{
	"behavior/sv_intention.lua", "body/sv_body.lua", "cl_init.lua", "init.lua", "locomotion/sv_locomotion.lua",
	"shared.lua", "sv_port.lua", "vision/sv_vision.lua"
}

local D_HT, D_NU = 1, 3

local VectorMeta = {}
local function Vector (x, y, z) return setmetatable ({ x = x or 0, y = y or 0, z = z or 0 }, VectorMeta) end
function VectorMeta.__add (a, b) return Vector (a.x + b.x, a.y + b.y, a.z + b.z) end
function VectorMeta.__sub (a, b) return Vector (a.x - b.x, a.y - b.y, a.z - b.z) end

-- What a class's files read as they load, faked; the stored classes by name, as scripted_ents
-- and baseclass give them (each class's BaseClass its base's table, as GMod sets it).
local classes = {}
local calls = {}
-- The war director this map has registered (battle_brawlers.FindDirector), or none.
local liveWar

local function Count (name) calls [name] = (calls [name] or 0) + 1 end

local STUBS =
{
	["includes.flag.soldier"] = { Apply = function () end },
	["includes.hostage.models"] = { Pick = function () return "models/civilian.mdl" end }
}

local function Environment ()
	return setmetatable (
		{
			WS =
			{
				require = function (name) return STUBS [name] or T.require (name) end,
				PlayerModels =
				{
					TERRORIST = "terrorist",
					COUNTER_TERRORISTS = "counter_terrorists",
					For = function () return { "models/player/soldier.mdl" } end
				},
				SetTeamMember = function () end,
				-- the round, as its port's Bot reads it: running, won by nobody
				State = function () return 1 end,
				STATE = { TEAM_WIN = 4 },
				TEAM_UNASSIGNED = 0,
				PlayDeath = function () end
			},
			-- the gamemode's libraries: the soldier asks the war's door, which loads nothing for it
			GAMEMODE = T.FakeGamemode (function (name)
				Count ("Include")
				error ("the soldier included the library " .. tostring (name))
			end),
			battle_brawlers =
			{
				FindDirector = function () return liveWar end,
				IsRunning = function () return liveWar ~= nil and liveWar.war ~= nil end
			},
			util = setmetatable ({ PrecacheModel = function () end }, { __index = util }),
			-- npc_civilian lists its models' addon for clients as the first is made
			resource = { AddWorkshop = function () end },
			FindMetaTable = function () return {} end,
			baseclass = { Get = function (name) return classes [name] end },
			ents = { FindByClass = function () return {} end },
			CurTime = function () return 0 end,
			GetGlobal2Int = function (_, default) return default end,
			-- its port's convar, ws_aiwar_sitting_enabled
			CreateConVar = function () return { GetBool = function () return true end } end,
			Vector = Vector,
			IsValid = function (value) return value ~= nil end,
			hook = { Run = function (event, ...) Count ("hook " .. event) end },
			scripted_ents =
			{
				GetStored = function (class)
					local t = classes [class]
					return t and { t = t }
				end
			},
			D_HT = D_HT,
			D_NU = D_NU,
			COLLISION_GROUP_PASSABLE_DOOR = 15
		}, { __index = _G })
end

-- base_nextbot2's shared.lua as GMod runs it, for its profile walk (SetupProfile).
local function LoadNextBot2 ()
	local ENT = {}
	local env = setmetatable (
		{
			ENT = ENT,
			Vector = function (x, y, z) return { x = x, y = y, z = z } end,
			FindMetaTable = function () return {} end,
			AddCSLuaFile = function () end,
			scripted_ents =
			{
				GetStored = function (class)
					local t = classes [class]
					return t and { t = t }
				end
			}
		}, { __index = _G })
	env.include = function (file) setfenv (assert (loadfile (NEXTBOT2 .. file)), env) () end
	env.include ("shared.lua")
	return ENT
end

-- A class registered: its table reads through to its base's, whose table it has as BaseClass.
local function Register (class, ENT)
	classes [class] = ENT
	ENT.BaseClass = classes [ENT.Base]
	return setmetatable (ENT, { __index = ENT.BaseClass })
end

classes.base_entity = { Base = "base_entity" }
-- a death bursts the body (Sandcastle's player_death), so the clients' ragdolls are left out here
classes.player_death = { Burst = function () return true end }
Register ("base_nextbot2", LoadNextBot2 ())
local BaseSoldier = Register ("base_nextsoldier", { Base = "base_nextbot2" })
function BaseSoldier:OnInjured () Count ("base OnInjured") end
function BaseSoldier:OnTakeDamage () end
local function LoadSoldier () return (T.LoadEntity (FOLDER .. "init.lua", Environment ())) end
local Soldier = Register ("npc_nextsoldier", LoadSoldier ())
local CTFBot = Register ("npc_ctfbot", (T.LoadEntity (ENTITIES .. "npc_ctfbot.lua", Environment ())))
local Civilian = Register ("npc_civilian", (T.LoadEntity (ENTITIES .. "npc_civilian.lua", Environment ())))

-- GMod's table.Copy: a deep copy keeping each table's metatable, a table met again its one copy.
local function Copy (t, lookup)
	local copy = setmetatable ({}, getmetatable (t))
	lookup = lookup or {}
	lookup [t] = copy
	for key, value in pairs (t) do
		if type (value) ~= "table" then
			copy [key] = value
		else
			copy [key] = lookup [value] or Copy (value, lookup)
		end
	end
	return copy
end

-- GMod's table.Merge, which registering a class again uses: a table field merged into the stored
-- one of its key, recursively, so a table met again recurses for good (a stack overflow).
local function Merge (dest, source)
	for key, value in pairs (source) do
		if type (value) == "table" and type (dest [key]) == "table" then
			Merge (dest [key], value)
		else
			dest [key] = value
		end
	end
	return dest
end

-- A body of a class, as the engine makes one: GMod's scripted_ents.Get gives each entity its
-- class's fields, nearest class first, every table among them a copy of its own.
local function Body (class)
	local fields, seen = {}, {}
	local ENT = classes [class]
	while ENT and not seen [ENT] do
		seen [ENT] = true
		for key, value in pairs (ENT) do
			if fields [key] == nil then fields [key] = type (value) == "table" and Copy (value) or value end
		end
		ENT = classes [rawget (ENT, "Base")]
	end
	local body = setmetatable ({}, { __index = fields })
	function body:GetClass () return class end
	function body:SetLagCompensated (on) Count ("SetLagCompensated") end
	function body:GetModel () return "models/combine_soldier.mdl" end
	function body:SetModel () end
	function body:EntIndex () return 1 end
	function body:SetNoTarget () end
	function body:SetCollisionGroup () end
	return body
end

T.test ("the soldier is a folder, and the war's hooks installed on it are gone", function ()
	T.eq (table.concat (Lines ('cd "' .. FOLDER .. '" && find . -name "*.lua" | sed "s|^./||"'), " "),
		table.concat (FOLDER_FILES, " "), "its files")
	T.eq (io.open (ENTITIES .. "npc_nextsoldier.lua"),         nil, "no npc_nextsoldier.lua")
	T.eq (io.open (WETSANDS .. "gamemode/sh_war_soldier.lua"), nil, "no sh_war_soldier.lua")
	local found = Lines ('grep -rl "WS\\.WarSoldier" addons/sandcastle/gamemodes')
	T.eq (table.concat (found, ", "), "", "no file defines or calls WS.WarSoldier")
end)

T.test ("every method the war's hooks installed is the class's own", function ()
	for _, method in ipairs (WAR_SOLDIER_METHODS) do
		T.eq (type (rawget (Soldier, method)), "function", method)
	end
	T.eq (rawget (Soldier, "NSPlayer"), true, "the NPC context menu offers its trace")
end)

T.test ("npc_ctfbot and npc_civilian are kinds of the war's soldier", function ()
	T.eq (CTFBot.Base,   "npc_nextsoldier")
	T.eq (Civilian.Base, "npc_nextsoldier")
	T.eq (CTFBot.NSPlayer, true, "the soldier's own, inherited")
	for _, path in ipairs ({ ENTITIES .. "npc_ctfbot.lua", ENTITIES .. "npc_civilian.lua" }) do
		for line in ReadFile (path):gmatch ("[^\n]+") do
			T.eq (line:match ("^local [%w_]+%s*=%s*ENT[.:]"),        nil, path .. " reads no method of ENT as it loads")
			T.eq (line:match ("^local [%w_]+%s*=%s*baseclass%.Get"), nil, path .. " reaches no class as it loads")
		end
	end
end)

T.test ("each one's profile is what the war's hooks gave it", function ()
	local limits = HL2Path.SOLDIER_LIMITS
	local function Profile (class)
		local body = Body (class)
		body:SetupProfile ()
		return body
	end
	for _, class in ipairs ({ "npc_nextsoldier", "npc_ctfbot", "npc_civilian" }) do
		local locomotion = Profile (class).LocomotionDefaults
		T.eq (locomotion.ClimbLedges,          true,                   class .. " climbs ledges")
		T.eq (locomotion.ClimbLedgesMaxHeight, limits.jumpHeight,      class .. " as high as its routes")
		T.eq (locomotion.DeathDropHeight,      limits.deathDropHeight, class .. " drops as deep")
	end
	local soldier, ctfbot, civilian = Profile ("npc_nextsoldier"), Profile ("npc_ctfbot"), Profile ("npc_civilian")
	T.eq (soldier.NextBotDefaults.DefaultRelationship,  D_HT,  "a soldier hates")
	T.eq (soldier.NextBotDefaults.RagdollOnDeath,       false, "a soldier's ragdoll is the clients'")
	T.eq (ctfbot.NextBotDefaults.DefaultRelationship,   D_NU,  "the carrier is neutral")
	T.eq (civilian.NextBotDefaults.DefaultRelationship, D_NU,  "the civilian is neutral")
	T.eq (civilian.NextBotDefaults.RagdollOnDeath, false)
	T.eq (civilian.LocomotionDefaults.RunSpeed, 190, "the civilian's own pace")
	T.eq (civilian.LocomotionDefaults.WalkSpeed, 120)
	T.eq (ctfbot.BodyDefaults.Model,             "models/player/combine_soldier.mdl")
end)

T.test ("each one's CustomInitialize runs the soldier's once", function ()
	for _, class in ipairs ({ "npc_nextsoldier", "npc_ctfbot", "npc_civilian" }) do
		calls = {}
		local body = Body (class)
		body:CustomInitialize ()
		T.eq (calls.SetLagCompensated, 1,       class .. " lag compensated")
		T.eq (type (body.VoiceLines),  "table", class .. "'s voice taken")
	end
end)

T.test ("a civilian's hurt reaches base_nextsoldier's once, no deeper", function ()
	calls = {}
	local civilian = Body ("npc_civilian")
	civilian.revealed = true
	civilian:OnInjured ({})
	T.eq (calls ["base OnInjured"], 1)
end)

-- The method names a file defines on a class: function Name:Method or Name.Method, at any depth.
local function Methods (path, class)
	local names, text = {}, "\n" .. ReadFile (path)
	for name in text:gmatch ("\n%s*function " .. class .. "[:.]([%w_]+)") do names [name] = true end
	return names
end

local function Union (...)
	local all = {}
	for _, set in ipairs ({ ... }) do
		for name in pairs (set) do all [name] = true end
	end
	return all
end

local SHARED = Methods (WETSANDS .. "gamemode/includes/trait_soldier.lua", "Soldier")
-- the bot's port: its class's folder, over player_nextsoldier's, whose parts it applies first
local BOT_BASE = "addons/nextsoldier/lua/nextbots/player_nextsoldier/"
local BOT = Union (Methods (BOT_FOLDER .. "sv_port.lua", "[%w_]+"), Methods (BOT_FOLDER .. "sv_walk.lua", "[%w_]+"),
	Methods (BOT_FOLDER .. "sv_legs.lua", "[%w_]+"), Methods (BOT_FOLDER .. "sv_threats.lua", "[%w_]+"),
	Methods (BOT_BASE .. "sv_port.lua", "[%w_]+"), Methods (BOT_BASE .. "sv_walk.lua", "[%w_]+"),
	Methods (BOT_BASE .. "sv_legs.lua", "[%w_]+"), Methods (BOT_BASE .. "sv_threats.lua", "[%w_]+"))
local NPC = Methods (FOLDER .. "sv_port.lua", "Port")

T.test ("the port splits: the NPC's half holds only what the bot port has its own of", function ()
	local count = 0
	for name in pairs (NPC) do
		count = count + 1
		T.eq (BOT [name],    true, name .. " in sv_port.lua is one the bot port defines")
		T.eq (SHARED [name], nil,  name .. " is not left in the shared half too")
	end
	T.eq (count, 23, "the NPC's own half")
	for _, name in ipairs (nextsoldier.behavior.METHODS) do
		T.eq (SHARED [name] or BOT [name], true, name .. ": the shared half and the bot's own cover the port")
		T.eq (SHARED [name] or NPC [name], true, name .. ": the shared half and the NPC's own cover the port")
	end
end)

-- A map as the war's parts read it (battle_brawlers/sv_map.lua), its helpers real in shape.
local function FakeMap ()
	local Map =
	{
		RED = 2,
		BLUE = 3,
		WALK_MINS = Vector (-24, -24, 0),
		WALK_MAXS = Vector (24, 24, 52),
		WALK_LIFT = Vector (0, 0, 20),
		WALK_MAX_RISE = 40,
		SPAWN_LIFT = Vector (0, 0, 4)
	}
	function Map.Point (v) return { x = v.x, y = v.y, z = v.z } end
	function Map.ToVector (p) return Vector (p.x, p.y, p.z) end
	function Map.Masks () return { solid = 1 } end
	function Map.IsDoor () return false end
	function Map.OnFloor (pos) return pos end
	function Map.PassThrough () end
	function Map.SpawnSpots () return {} end
	function Map.ClearSpotNear () return nil end
	return Map
end

-- The npc feature as the war's path spec reads it: its mesh snapshot ready, the spawn rooms, the
-- links a soldier cannot cross, and its blockers, asked to be fresh (refreshed: at what times);
-- boxAreas, what navmesh.FindInBox finds under a door. It has no ClosedFor: the war's spec merges
-- no closure.
local function FakeNpcs ()
	local npcs =
	{
		ready = true,
		rooms = { [40] = 2, [41] = 3 },
		navUncrossable = { [7] = { [8] = true } },
		refreshed = {},
		boxAreas = {}
	}
	function npcs:NavMeshReady () return self.ready end
	function npcs:SpawnRooms () return self.rooms end
	function npcs:RefreshBlockers (now) self.refreshed [#self.refreshed + 1] = now end
	return npcs
end

-- An info_annotator as the war meets it: the real annotations (nav_notes), its
-- areas always given.
local function FakeAnnotator ()
	local set = nav_notes.New ({ areasNear = function () error ("a door's areas are given") end })
	local annotator = { set = set }
	function annotator:Drop (spec) return set:Drop (spec, 0) end
	function annotator:BriefBot (who) return set:BriefBot (who) end
	return annotator
end

-- A nav area as navmesh.FindInBox gives one.
local function FakeArea (id) return { GetID = function () return id end } end

-- The war as an NPC soldier meets it: the real enlisting (sv_enlist.lua) on a controller whose other
-- parts are fakes; what its hooks add, kept by event and name; and its world: the map's annotator
-- and the time (world.now).
local function FakeWar ()
	local Map = FakeMap ()
	local hooks = {}
	local controller =
	{
		Map = Map,
		soldiers = {},
		told = {},
		war =
		{
			Enlist = function (_, ent, team) return { team = team } end,
			Discharge = function () end,
			Fallen = function () end
		},
		slotList = { Plan = function () return { Fill = function () return {} end, Vacate = function () end } end }
	}
	controller.war.self = controller
	function controller:RelateToFactions () end
	function controller:PassTeammates () end
	function controller:ScheduleTree () end
	function controller:Hurry () end
	function controller:TeamOf () return nil end
	function controller:SweepGadgets () end
	function controller:Rearm () end
	local npcs = FakeNpcs ()
	local world = { annotator = FakeAnnotator (), now = 0 }
	local env = setmetatable (
		{
			WS =
			{
				-- the war's route requests search the gameplay unit's mesh: none is asked here
				require = function (name)
					if name == "battle_brawlers.nav_routes" then return {} end
					return T.require (name)
				end,
				PlayerModels = { For = function () return {} end },
				SetTeamMember = function () end,
				SoldierKind = function (ent) return ent:GetClass () end
			},
			-- the war's soldiers price their paths over the gameplay unit's Npcs, and no other part
			gameplay_system = { Npcs = npcs },
			navmesh = { FindInBox = function () return npcs.boxAreas end },
			CreateConVar = function () return { GetBool = function () return true end } end,
			cvars = { AddChangeCallback = function () end },
			hook =
			{
				Add = function (event, id, fn)
					hooks [event] = hooks [event] or {}
					hooks [event] [id] = fn
				end
			},
			Vector = Vector,
			IsValid = function (value) return value ~= nil end,
			CurTime = function () return world.now end,
			nav_notes = setmetatable ({ Annotator = function () return world.annotator end }, { __index = nav_notes })
		}, { __index = _G })
	local function Part (name, ...) return setfenv (assert (loadfile (AIWAR .. name .. ".lua")), env) (...) end
	Part ("sv_enlist", controller, Map)
	local _, Doors = Part ("sv_obstacles", controller, Map)
	controller.doors = Doors.New ()
	controller.behaviors = nextbot2.behavior.action.Registered ()
	return controller, hooks, npcs, world
end

-- An npc_nextsoldier as the engine makes one, with what the war asks of its body.
local function SoldierBody ()
	local body = Body ("npc_nextsoldier")
	body.state = {}
	getmetatable (body).__newindex = function (t, key, value)
		if key == "InputController" then Count ("InputController written") end
		rawset (t, key, value)
	end
	function body:IsPlayer () return false end
	function body:IsNextBot () return false end
	function body:GetPos () return Vector (0, 0, 0) end
	function body:Health () return 100 end
	function body:GetNW2String (_, default) return default end
	return body
end

local function Source (fn) return debug.getinfo (fn, "S").short_src end

T.test ("enlisted, the soldier makes its own port, the shared half the trait's, copied in", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	local port = war:Enlistment (body).soldier
	T.eq (getmetatable (port).__index,    Soldier.warPort, "the entity's half")
	T.eq (getmetatable (Soldier.warPort), nil,             "reading through to nothing of the war's")
	T.eq (war.Soldier,                    nil,             "the war has no Soldier")
	T.eq (port.ent,  body)
	T.eq (port.team, 3)
	for _, name in ipairs ({ "Now", "IsSeated", "Stand", "FindHealthKits" }) do
		T.eq (Source (port [name]):match ("trait_soldier%.lua$") ~= nil, true, name .. ": the trait's, read through the body's own copy")
	end
	T.eq (nextsoldier.behavior.PORT:Check (port),                            port, "a soldier port")
	T.eq (ReadFile (AIWAR .. "sv_enlist.lua"):find ("Soldier.New", 1, true), nil,  "the war makes no NPC's port")
end)

T.test ("reloaded, the port's class is kept and refilled: a live port takes the new methods", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	local port = war:Enlistment (body).soldier
	local before, kits = port.Scope, port.FindHealthKits
	local reloaded = LoadSoldier ()
	T.eq (reloaded.warPort, Soldier.warPort, "the same class table")
	-- GMod registers a class again by merging the new table into the stored one (table.Merge)
	local ok, why = pcall (Merge, Soldier, reloaded)
	T.eq (ok,                          true,             "registered again: " .. tostring (why))
	T.eq (getmetatable (port).__index, reloaded.warPort, "the live port reads the class")
	T.eq (port.Scope ~= before,        true,             "the live port's method is the new one")
	T.eq (rawget (reloaded.warPort, "Scope"), port.Scope)
	T.eq (port.FindHealthKits ~= kits,                                       true, "the trait's shared half anew")
	T.eq (Source (port.FindHealthKits):match ("trait_soldier%.lua$") ~= nil, true, "from the trait")
	T.eq (war:Enlistment (body).soldier,                                     port, "the same port")
end)

-- base_nextbot2's own spec of its path's cost (its locomotion's GetPathCostSpec, not loaded here), as
-- the war's spec is laid over it, its annotations what bind the body where no cost prices its own:
-- run with it on the base class, then without.
local function OverBaseSpec (run)
	rawset (classes.base_nextbot2, "GetPathCostSpec", function (self, cost, bound, links)
		return
		{
			bound = bound,
			links = links,
			cost = cost,
			clearance = "the hull's",
			jumpHeight = 64,
			deathDropHeight = 200,
			extra = function () return 0 end,
			annotations = not cost and self:GetPricedAnnotations () or nil
		}
	end)
	local ok, why = pcall (run)
	rawset (classes.base_nextbot2, "GetPathCostSpec", nil)
	assert (ok, why)
end

-- A soldier enlisted in war on team, told what the world's annotator briefs it, as base_nextbot2's
-- GetPricedAnnotations tells one (nil where nothing binds it).
local function Enlisted (war, world, team)
	local body = SoldierBody ()
	function body:GetPricedAnnotations ()
		local told = world.annotator:BriefBot ({ class = self:GetClass (), ent = self, player = false, team = team })
		if next (told.closed) == nil and next (told.factors) == nil then return nil end
		return told
	end
	war:Enlist (body, team, false)
	return body
end

-- An enlisted soldier of team, its war, the npc feature and the world.
local function EnlistedSoldier (team)
	local war, _, npcs, world = FakeWar ()
	return Enlisted (war, world, team), war, npcs, world
end

T.test ("enlisted, its native path spec is its war's walker: HL2 at the soldier's limits, and no cost", function ()
	OverBaseSpec (function ()
		local body, war, npcs = EnlistedSoldier (3)
		local spec = body:GetNativePathSpec (500, 64)
		T.eq (spec ~= nil, true, "a spec")
		local model = HL2Path.WalkerModel (HL2Path.SOLDIER_LIMITS, war:Enlistment (body).soldier:Bot ())
		local walked = spec.pricer.model
		for key, value in pairs (model) do T.eq (walked [key], value, "walker." .. key) end
		for key in pairs (walked) do T.eq (model [key] ~= nil, true, "walker." .. key .. " is the model's") end
		T.eq (spec.pricerTwin.model, walked,              "the same walker's twin, for a price in Lua")
		T.eq (spec.walker,           nil,                 "no model in the spec: NextBot2 reads none")
		T.eq (spec.cost,             nil,                 "no cost")
		T.eq (spec.extra,            nil,                 "its link rule is the walker's to price")
		T.eq (spec.bound,            500,                 "the base's bound")
		T.eq (spec.links,            64,                  "the base's links")
		T.eq (spec.clearance,        "the hull's",        "the base's clearance")
		T.eq (spec.rooms,            npcs.rooms,          "the spawn rooms")
		T.eq (spec.uncrossable,      npcs.navUncrossable, "the links it cannot cross")
		T.eq (spec.annotations,      nil,                 "no annotation binds it")
	end)
end)

T.test ("enlisted while the mesh snapshot is built, it has no path: no native spec, every move refused", function ()
	OverBaseSpec (function ()
		local body, _, npcs = EnlistedSoldier (3)
		npcs.ready = false
		T.eq (body:GetNativePathSpec (500, 64), nil, "no spec")
		local cost = body:GetPathGenerator (nil, 500, 64)
		T.eq (cost ({}, nil), 0,  "the first area")
		T.eq (cost ({}, {}),  -1, "a move")
	end)
end)

T.test ("its spec's closures are the annotations binding it, the base's to hand over: the war merges none", function ()
	OverBaseSpec (function ()
		local body, _, npcs, world = EnlistedSoldier (3)
		world.now = 7
		local origin = Vector (0, 0, 0)
		world.annotator:Drop ({ kind = "no_pass", pos = origin, radius = 1, areas = { 50 }, filter = { teams = { 3 } } })
		world.annotator:Drop ({ kind = "avoid_pass", pos = origin, radius = 1, areas = { 51 }, factor = 8 })
		local spec = body:GetNativePathSpec ()
		T.eq (spec.annotations, body:GetPricedAnnotations (), "the told itself, no copy")
		T.eq (spec.annotations.closed [50],  true)
		T.eq (spec.annotations.factors [51], 8)
		T.eq (npcs.refreshed [#npcs.refreshed], 7, "the blockers asked to be fresh before it is briefed")
	end)
end)

-- A func_door a soldier was held up by, over areas 30 and 31.
local TS_AT_TOP = 0

local function ShutDoor (npcs)
	npcs.boxAreas = { FakeArea (30), FakeArea (31) }
	local door = {}
	function door:WorldSpaceAABB () return Vector (0, 0, 0), Vector (64, 8, 128) end
	function door:WorldSpaceCenter () return Vector (32, 4, 64) end
	function door:BoundingRadius () return 72 end
	function door:EntIndex () return 44 end
	function door:GetInternalVariable (name) return name == "m_toggle_state" and self.toggle or nil end
	return door
end

T.test ("a door noted shut to a team drops a note binding that team, which a spec built after is told", function ()
	OverBaseSpec (function ()
		local war, _, npcs, world = FakeWar ()
		local body, other = Enlisted (war, world, 3), Enlisted (war, world, 2)
		local door = ShutDoor (npcs)
		T.eq (body:GetNativePathSpec ().annotations, nil, "before")
		war.doors:NoteShut (door, 3)
		local notes = world.annotator.set:Notes ()
		T.eq (#notes, 1)
		T.eq (notes [1].name, "ws_shut:44", "named for the door")
		T.eq (notes [1].kind, "no_pass")
		local closed = body:GetNativePathSpec ().annotations.closed
		T.eq (closed [30], true, "the door's areas")
		T.eq (closed [31], true)
		T.eq (other:GetNativePathSpec ().annotations, nil, "not the other team's")
		local version = world.annotator.set:Version ()
		war.doors:NoteShut (door, 3)
		T.eq (world.annotator.set:Version (), version, "noted again: nothing dropped")
		war.doors:NoteShut (door, 2)
		T.eq (#world.annotator.set:Notes (),                      1,    "shut to the other team too: still one note")
		T.eq (other:GetNativePathSpec ().annotations.closed [30], true, "binding both")
		T.eq (body:GetNativePathSpec ().annotations.closed [30], true)
	end)
end)

T.test ("a door noted shut and seen open since is forgotten at the next look, and its note removed", function ()
	OverBaseSpec (function ()
		local war, _, npcs, world = FakeWar ()
		local body = Enlisted (war, world, 3)
		local door = ShutDoor (npcs)
		war.doors:NoteShut (door, 3)
		T.eq (body:GetNativePathSpec ().annotations.closed [30], true, "looked at, still shut")
		door.toggle = TS_AT_TOP
		T.eq (body:GetNativePathSpec ().annotations.closed [30], true, "not looked at again every compute")
		world.now = world.now + 1
		T.eq (body:GetNativePathSpec ().annotations, nil,   "seen open")
		T.eq (#world.annotator.set:Notes (),         0,     "its note removed")
		T.eq (war.doors:Noted (door),                nil,   "forgotten")
		T.eq (war.doors:ShutIn (FakeArea (30), 3),   false, "for the bot players' routes too")
	end)
end)

T.test ("a new round forgets the doors noted shut, and removes their notes", function ()
	OverBaseSpec (function ()
		local war, _, npcs, world = FakeWar ()
		local door = ShutDoor (npcs)
		war.doors:NoteShut (door, 3)
		T.eq (#world.annotator.set:Notes (), 1, "noted")
		war.doors:Forget ()
		T.eq (#world.annotator.set:Notes (), 0)
		T.eq (war.doors:Noted (door),        nil)
	end)
end)

T.test ("no source of the soldier or the war prices a path through a Lua cost (PathCost)", function ()
	local found = Lines ('grep -rnE "PathCost[[:space:]]*\\(" "' .. FOLDER .. '" "' .. AIWAR .. '"')
	T.eq (table.concat (found, "\n"), "")
end)

-- Orders that record what they are told.
local function Orders ()
	local orders = { told = {} }
	function orders:Event (name, ...) self.told [#self.told + 1] = name end
	function orders:Query () return nil end
	return orders
end

T.test ("enlisted, the soldier holds its entry, the roster only its name; no InputController written", function ()
	calls = {}
	local war = FakeWar ()
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	T.eq (type (body:Enlistment ()),         "table", "its entry")
	T.eq (war.soldiers [body],               true,    "the roster lists it, and holds nothing of it")
	T.eq (calls ["InputController written"], nil,     "ent.InputController never written")
	war:DischargeSoldier (body)
	T.eq (body:Enlistment (), nil, "discharged, none")
	T.eq (calls ["InputController written"], nil)
end)

T.test ("the war reads a soldier's entry from the soldier: an NPC's own, a bot's input controller's", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	T.eq (war:Enlistment (body) ~= nil,    true,               "enlisted, it has one")
	T.eq (war:Enlistment (body),           body:Enlistment (), "the NPC's own")
	T.eq (war:Enlistment (SoldierBody ()), nil,                "no soldier, none")
	local bot, entry = { IsPlayer = function () return true end }, { soldier = {}, intention = {} }
	local inputController = { Enlistment = function (_, ply) return ply == bot and entry or nil end }
	local InputController = nextbot2.player.InputController
	nextbot2.player.InputController = function (ply) return ply == bot and inputController or nil end
	war.soldiers [bot] = true
	local ok, found = pcall (war.Enlistment, war, bot)
	nextbot2.player.InputController = InputController
	T.eq (ok,    true,  "read: " .. tostring (found))
	T.eq (found, entry, "the bot's input controller's")
end)

-- What run does to a soldier's tree, in order: the real Npc's Start and Destroy noted in the list
-- run is handed, which it may add to.
local function Recorded (run)
	local Npc, order = npc.nextbot.Npc, {}
	local start, destroy = Npc.Start, Npc.Destroy
	Npc.Start = function (self)
		order [#order + 1] = "Start"
		return start (self)
	end
	Npc.Destroy = function (self)
		order [#order + 1] = "Destroy"
		return destroy (self)
	end
	local ok, why = pcall (run, order)
	Npc.Start, Npc.Destroy = start, destroy
	assert (ok, why)
	return table.concat (order, ", ")
end

-- The order of an enlistment's effects, across the war and the body: a step moved is a soldier
-- started before its entry is kept, or a tree destroyed before the war has let its member go.
T.test ("enlisted: listed, its entry kept, its tree started, then the war's own; discharged: its tree last", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	local order = Recorded (function (order)
		local function Note (what) order [#order + 1] = what end
		local enlisted, discharged = body.Enlisted, body.Discharged
		function body:Enlisted (entry)
			Note (war:IsSoldier (self) and "Enlisted" or "Enlisted off the roster")
			return enlisted (self, entry)
		end
		function body:Discharged ()
			Note (war:IsSoldier (self) and "Discharged on the roster" or "Discharged")
			return discharged (self)
		end
		function war:RelateToFactions () Note ("Related") end
		function war:ScheduleTree (ent, entry) Note (entry == ent:Enlistment () and "Scheduled" or "Scheduled another's") end
		war.war.Discharge = function () Note ("Member gone") end
		war:Enlist (body, 3, false)
		local port = body:Enlistment ().soldier
		local stand = port.Stand
		port.Stand = function (self)
			Note ("Stood")
			return stand (self)
		end
		Note ("|")
		war:DischargeSoldier (body)
	end)
	T.eq (order, "Enlisted, Start, Related, Scheduled, |, Stood, Discharged, Member gone, Destroy")
end)

T.test ("the soldier makes its own enlistment: its port, its intention started, the entry it keeps", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	local member = { team = 3 }
	local entry
	local order = Recorded (function (order)
		local enlisted = body.Enlisted
		function body:Enlisted (kept)
			order [#order + 1] = "Enlisted"
			return enlisted (self, kept)
		end
		entry = body:CreateEnlistment (war, 3, member)
	end)
	T.eq (order,                                "Enlisted, Start", "kept, then started")
	T.eq (type (entry),                         "table",           "the entry, given back")
	T.eq (body:Enlistment (),                   entry,             "which the body answers by")
	T.eq (getmetatable (entry.soldier).__index, Soldier.warPort,   "its own half of the port")
	T.eq (entry.soldier.director,               war,               "over the director")
	T.eq (entry.soldier.team,                   3,                 "on its team")
	local state = entry.intention:State ()
	T.eq (state.war, war.war, "its intention's war the director's model")
	T.eq (state.member, member, "its member the one handed in")
	T.eq (state.behaviors, war.behaviors, "its behaviours the director's registry")
	T.eq (war.soldiers [body], nil, "the roster is the director's to keep")
	T.eq (Recorded (function () body:EndEnlistment (entry) end), "Destroy", "ended: its tree destroyed")
end)

T.test ("npc_ctfbot and npc_civilian enlist as the soldier they are a kind of", function ()
	for _, class in ipairs ({ "npc_ctfbot", "npc_civilian" }) do
		local body = Body (class)
		for _, method in ipairs ({ "CreateEnlistment", "EndEnlistment", "CreateSoldierPort" }) do
			T.eq (type (body [method]), "function",       class .. " has " .. method)
			T.eq (body [method],        Soldier [method], class .. " inherits it")
		end
	end
end)

-- What a body makes and ends for itself, which the war once did for it.
local BODY_MADE =
{
	"Npc.New", "EngineBehaviorFor", "CreateSoldierPort", "group_identity", "EndGroup", "BotBehavior", "ReadyBot"
}

T.test ("the war makes no soldier's port and no soldier's tree: each body its own", function ()
	for _, path in ipairs (Lines ("find " .. AIWAR .. " -name '*.lua' | sort")) do
		local code = ReadFile (path):gsub ("%-%-[^\n]*", "")
		for _, name in ipairs (BODY_MADE) do T.eq (code:find (name, 1, true), nil, path .. ": " .. name) end
	end
	local enlist = ReadFile (AIWAR .. "sv_enlist.lua")
	T.eq (enlist:find ("entities.soldier.intention", 1, true), nil, "sv_enlist.lua requires no intention")
	T.eq (enlist:find (":Destroy ()", 1, true),                nil, "and destroys none")
end)

-- The roster's entries read through the soldier alone: no source indexes the roster and reads a
-- field of what it holds.
T.test ("the roster is set only to true or nil, bots and NPCs alike", function ()
	local enlist = ReadFile (AIWAR .. "sv_enlist.lua")
	local set = 0
	for value in enlist:gmatch ("soldiers%s*%[[^%]]+%]%s*=%s*([^\n]+)") do
		set = set + 1
		T.eq (value == "true" or value == "nil", true, "soldiers [x] = " .. value)
	end
	T.eq (set, 3, "set for a bot, for an NPC, and cleared")
end)

T.test ("no source reads a soldier's state out of the roster", function ()
	local paths = Lines ("find " .. WETSANDS .. "gamemode " .. WETSANDS .. "entities addons/sandcastle_dev -name '*.lua'")
	T.eq (#paths > 100, true, "the sources found")
	for _, path in ipairs (paths) do
		T.eq (ReadFile (path):match ("soldiers%s*%[[^%]]+%]%."), nil, path)
	end
end)

T.test ("the bridge tells the orders of its own entry", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	local orders = Orders ()
	body:Enlistment ().intention = orders
	function body:Health () return 100 end
	function body:GetMaxHealth () return 100 end
	body:OnTakeDamage ({ GetAttacker = function () return nil end, GetDamage = function () return 0 end })
	calls = {}
	body:OnNewEnemy ({})
	T.eq (table.concat (orders.told, " "), "OnInjured OnContact", "hurt, then a new enemy")
	T.eq (calls ["hook NSPlayerContact"],  1,                     "called out")
end)

T.test ("not enlisted, the bridge tells nothing and includes no library", function ()
	calls = {}
	local body = SoldierBody ()
	function body:Health () return 100 end
	function body:GetMaxHealth () return 100 end
	body:OnTakeDamage ({ GetAttacker = function () return nil end, GetDamage = function () return 0 end })
	body:OnNewEnemy ({})
	function body:HasEnemy () return false end
	T.eq (body:ShouldRun (), false, "its gait its own: no enemy, no run")
	T.eq (calls.Include,     nil,   "no library included")
end)

T.test ("the entity's own names are none of its bases'", function ()
	local bases = ""
	for _, base in ipairs ({ "base_nextbot2", "base_nextsoldier" }) do
		for _, path in ipairs (Lines ("find addons/nextsoldier/lua/entities/" .. base .. " -name '*.lua'")) do
			bases = bases .. "\n" .. ReadFile (path)
		end
	end
	local own =
	{
		"CreateSoldierPort", "CreateEnlistment", "EndEnlistment", "Enlisted", "Discharged", "Enlistment", "directedIntention",
		"warPort"
	}
	for _, name in ipairs (own) do
		T.eq (rawget (Soldier, name) ~= nil,              true, name .. " is the soldier's")
		T.eq (bases:find ("ENT[:.]" .. name .. "[^%w_]"), nil,  name .. " is no base's")
	end
end)

-- Killed as base_nextbot2's OnKilled kills it: the OnNPCKilled hooks, then its OnDeath.
local function Killed (body, hooks)
	for _, fn in pairs (hooks.OnNPCKilled or {}) do fn (body, nil, nil) end
	body:OnDeath ({ GetAttacker = function () return nil end })
end

T.test ("killed, every OnNPCKilled hook finds its entry, and then the war hears it fell", function ()
	local base = ReadFile (NEXTBOT2 .. "init.lua")
	local run, death = base:find ('hook.Run ("OnNPCKilled"', 1, true), base:find ("self:OnDeath (dmg)", 1, true)
	T.eq (run ~= nil and death ~= nil and run < death, true, "base_nextbot2's OnKilled runs the hooks before OnDeath")
	local war, hooks = FakeWar ()
	liveWar = war
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	local heard = {}
	local TOLD = { { method = "ReportFallen", as = "Fallen" }, { method = "DischargeSoldier", as = "Discharge" } }
	for _, told in ipairs (TOLD) do
		local method = war [told.method]
		war [told.method] = function (self, ent, ...)
			heard [#heard + 1] = told.as
			return method (self, ent, ...)
		end
	end
	T.eq (hooks.OnNPCKilled and hooks.OnNPCKilled.ws_aiwar, nil, "no hook of the war's discharges it")
	hooks.OnNPCKilled = hooks.OnNPCKilled or {}
	local found
	hooks.OnNPCKilled.test = function (ent) found = war:Enlistment (ent) end
	Killed (body, hooks)
	T.eq (found ~= nil,              true,               "a hook found its entry")
	T.eq (table.concat (heard, " "), "Fallen Discharge", "then the war heard it fell, and discharged it")
	T.eq (war.soldiers [body], nil)
	T.eq (body:Enlistment (),  nil)
end)

T.test ("an enlisted soldier dying on a map with no war director tells nothing and includes no library", function ()
	local war = FakeWar ()
	local body = SoldierBody ()
	war:Enlist (body, 3, false)
	local heard = {}
	for _, name in ipairs ({ "ReportFallen", "DischargeSoldier" }) do
		war [name] = function () heard [#heard + 1] = name end
	end
	liveWar, calls = nil, {}
	Killed (body, {})
	T.eq (#heard,                    0,    "nothing told")
	T.eq (calls.Include,             nil,  "no library included")
	T.eq (body:Enlistment () ~= nil, true, "its entry left as it was")
	-- a director registered whose war has ended is no war either
	liveWar, war.war = war, nil
	Killed (body, {})
	T.eq (#heard,        0,   "a director with no war: nothing told")
	T.eq (calls.Include, nil, "no library included")
end)

T.test ("the entity reaches the war through the library's two that load nothing", function ()
	for _, path in ipairs (Lines ("find " .. FOLDER .. " -name '*.lua'")) do
		local source = ReadFile (path)
		T.eq (source:find ("Include (\"battle_brawlers\")", 1, true), nil, path .. ": no include of the war")
		T.eq (source:find ("LoadDirector", 1, true),                  nil, path .. ": nor the library's loading door")
	end
end)

T.test ("an npc_ctfbot or npc_civilian dying, not enlisted, tells the war nothing", function ()
	for _, class in ipairs ({ "npc_ctfbot", "npc_civilian" }) do
		calls = {}
		local body = Body (class)
		body.state = {}
		function body:GetPos () return Vector (0, 0, 0) end
		Killed (body, {})
		T.eq (calls.Include, nil, class .. ": no war reached")
	end
end)

T.finish ()
