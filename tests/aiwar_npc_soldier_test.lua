-- The AI war's NPC soldier as a folder entity (WetSands' entities/entities/npc_nextsoldier/): what
-- the war's hooks once installed on it is its own, and npc_ctfbot and npc_civilian derive from it.
-- Over T.LoadEntity of its init.lua, as GMod registers it, with fakes for what it reads at load.
local T = dofile ("tests/harness.lua")

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local ENTITIES = WETSANDS .. "entities/entities/"
local FOLDER = ENTITIES .. "npc_nextsoldier/"
local NEXTBOT2 = "addons/nextsoldier/lua/entities/base_nextbot2/"
local HL2Path = T.require ("foundation.wetsands.path.hl2")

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
	"OnLastEnemy", "OnNavAreaChanged", "GetGroundEntity", "RepathNow", "GetPathGenerator", "NativePathSpec",
	"OnComputePath", "ShouldRun", "WarKit", "TakeStance", "PlaysJump", "OnUpdateAnimation", "OnDealtDamage",
	"ClientRagdoll", "CannedDeath", "BurstDeath", "OnDeath"
}

local FOLDER_FILES =
{
	"behavior/sv_orders.lua", "body/sv_body.lua", "cl_init.lua", "init.lua", "locomotion/sv_locomotion.lua",
	"shared.lua", "vision/sv_vision.lua"
}

local D_HT, D_NU = 1, 3

-- What a class's files read as they load, faked; the stored classes by name, as scripted_ents
-- and baseclass give them (each class's BaseClass its base's table, as GMod sets it).
local classes = {}
local calls = {}

local function Count (name) calls [name] = (calls [name] or 0) + 1 end

local STUBS =
{
	["features.flag.soldier"] = { Apply = function () end },
	["features.hostage.models"] = { Pick = function () return "models/civilian.mdl" end }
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
				Feature = function (name) Count ("Feature") end
			},
			util = setmetatable ({ PrecacheModel = function () end }, { __index = util }),
			FindMetaTable = function () return {} end,
			baseclass = { Get = function (name) return classes [name] end },
			ents = { FindByClass = function () return {} end },
			CurTime = function () return 0 end,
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
Register ("base_nextbot2", LoadNextBot2 ())
local BaseSoldier = Register ("base_nextsoldier", { Base = "base_nextbot2" })
function BaseSoldier:OnInjured () Count ("base OnInjured") end
local Soldier = Register ("npc_nextsoldier", (T.LoadEntity (FOLDER .. "init.lua", Environment ())))
local CTFBot = Register ("npc_ctfbot", (T.LoadEntity (ENTITIES .. "npc_ctfbot.lua", Environment ())))
local Civilian = Register ("npc_civilian", (T.LoadEntity (ENTITIES .. "npc_civilian.lua", Environment ())))

-- A body of a class, as the engine makes one.
local function Body (class)
	local body = setmetatable ({}, { __index = classes [class] })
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

T.finish ()
