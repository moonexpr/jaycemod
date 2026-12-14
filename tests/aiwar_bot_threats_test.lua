-- entities/soldier/bot_threats.lua: how much of a threat a bot soldier's contact is to it and its
-- teammates (nextsoldier.behavior.danger over what the server knows of the bodies): the enemy's pack
-- among those it knows of, whether the enemy is roused (running, or looking at any of the squad),
-- and the worst tier over the soldier and each teammate, which the controller's Look gates its fire by.
local T = dofile ("tests/harness.lua")
local Danger = nextsoldier.behavior.danger
local TIER = Danger.TIER

local Vec
local VectorMeta =
{
	__add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end,
	__sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end,
	__index =
	{
		Distance = function (a, b) return math.sqrt ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end,
		Length2D = function (a) return math.sqrt (a.x ^ 2 + a.y ^ 2) end,
		LengthSqr = function (a) return a.x ^ 2 + a.y ^ 2 + a.z ^ 2 end,
		Dot = function (a, b) return a.x * b.x + a.y * b.y + a.z * b.z end,
		GetNormalized = function (a)
			local length = math.sqrt (a.x ^ 2 + a.y ^ 2 + a.z ^ 2)
			return Vec (a.x / length, a.y / length, a.z / length)
		end
	}
}
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, VectorMeta) end

-- The bodies within reach of a point, as the world answers (ents.FindInSphere).
local nearby = {}

local environment = setmetatable (
	{
		Vector = Vec,
		util = { TraceHull = function () return { Hit = false } end, TraceLine = function () return { Hit = false } end },
		MASK_PLAYERSOLID = 1,
		FCVAR_ARCHIVE = 128,
		CreateConVar = function () return { GetBool = function () return false end } end,
		IsValid = function (ent) return ent ~= nil and ent.gone ~= true end,
		isentity = function (value) return type (value) == "table" end,
		CurTime = function () return 1 end,
		GetConVarNumber = function () return 800 end,
		WS = { require = T.require, Feature = function () return { BlockerGeneration = function () return 0 end } end },
		ents = { FindByClass = function () return {} end, FindInSphere = function () return nearby end },
		navmesh = { GetNearestNavArea = function () return nil end, Find = function () return {} end },
		nextbot2 = setmetatable (
			{
				senses = { sight = {} },
				body = { player_body = {}, noise = nextbot2.body.noise },
				locomotion = { path_delegate = nextbot2.locomotion.path_delegate, retreat_search = {} },
				world = nextbot2.world,
				player = nextbot2.player
			}, { __index = nextbot2 }),
		gameplay = { movement = gameplay.movement, teams = {} }
	}, { __index = _G })

local Map =
{
	ToVector = function (point) return Vec (point.x, point.y, point.z) end,
	Point = function (point) return { x = point.x, y = point.y, z = point.z } end,
	DoorOpenable = function () return false end,
	WALK_MAXS = { z = 72 },
	WALK_LIFT = { x = 0, y = 0, z = 0 },
	WALK_MAX_RISE = 18
}
local SOURCES = T.ROOT .. "features/aiwar/"
-- GMod's include of a file by its LUA path, among the same globals (the soldier trait)
-- The trait's facts about the map are this fixture's (Map), for the port's parts that read them.
environment.include = function (path)
	local returned = setfenv (assert (loadfile (T.File (path))), environment) ()
	if path == "wetsands/gamemode/includes/trait_soldier.lua" then
		for name, fake in pairs (Map) do returned [name] = fake end
	end
	return returned
end
local BotSoldier = setfenv (assert (loadfile (SOURCES .. "sv_bot_soldier.lua")), environment) (Map)
setfenv (assert (loadfile (SOURCES .. "sv_bot_walk.lua")), environment) (Map, BotSoldier)
-- handed its table first, as the game's require hands it one, so module (...) makes no global
package.loaded ["entities.soldier.bot_legs"] = {}
setfenv (assert (loadfile (T.Path ("entities.soldier.bot_legs"))), environment) ("entities.soldier.bot_legs")
package.loaded ["entities.soldier.bot_legs"].Extend (Map, BotSoldier)
-- handed its table first, as the game's require hands it one, so module (...) makes no global
package.loaded ["entities.soldier.bot_threats"] = {}
setfenv (assert (loadfile (T.Path ("entities.soldier.bot_threats"))), environment) ("entities.soldier.bot_threats")
package.loaded ["entities.soldier.bot_threats"].Extend (Map, BotSoldier)

-- A body standing at pos, looking along forward (a unit vector), moving at velocity.
local function Body (pos, forward, velocity)
	local ent = { pos = pos, forward = forward or Vec (1, 0, 0), velocity = velocity or Vec (0, 0, 0), clear = true }
	function ent:GetPos () return self.pos end
	function ent:GetVelocity () return self.velocity end
	function ent:EyeAngles () return { Forward = function () return ent.forward end } end
	function ent:IsLineOfSightClear () return self.clear end
	return ent
end

-- A bot soldier at the origin, looking along +x, its vision seeing and knowing what the test says.
local function NewSoldier ()
	local ent = Body (Vec (0, 0, 0))
	local vision = { seen = {}, known = {} }
	function vision:Visible (other) return self.seen [other] == true end
	function vision:Recognized (other) return self.known [other] == true end
	local soldier = setmetatable ({ ent = ent, vision = vision, Now = function () return 1 end }, BotSoldier)
	return soldier
end

-- An enemy at pos facing the origin, seen by the soldier.
local function Enemy (soldier, pos, forward)
	local enemy = Body (pos, forward or Vec (-1, 0, 0):GetNormalized ())
	soldier.vision.seen [enemy] = true
	return enemy
end

T.test ("its pack is the other enemies it knows of within the pack range", function ()
	local soldier = NewSoldier ()
	local contact = Enemy (soldier, Vec (1000, 0, 0))
	local known, stranger = Body (Vec (1100, 0, 0)), Body (Vec (1050, 0, 0))
	soldier.vision.known [known] = true
	nearby = { contact, known, stranger, soldier.ent }
	T.eq (soldier:PackNear (contact), 1, "one known, not the contact, not itself, not one it never recognized")
end)

T.test ("an enemy is roused when running, or looking at it or at a teammate", function ()
	local soldier = NewSoldier ()
	local away = Vec (1, 0, 0)
	local contact = Enemy (soldier, Vec (1000, 0, 0), away)
	T.eq (soldier:ContactAlert (contact), false, "back turned, standing")
	contact.velocity = Vec (300, 0, 0)
	T.eq (soldier:ContactAlert (contact), true, "running")
	contact.velocity = Vec (0, 0, 0)
	contact.forward = Vec (-1, 0, 0)
	T.eq (soldier:ContactAlert (contact), true, "looking at it")
	contact.forward = Vec (0, 1, 0)
	local teammate = Body (Vec (1000, 500, 0))
	soldier.legsTeammates = { { at = { x = 1000, y = 500, z = 0 }, visible = true, ent = teammate } }
	T.eq (soldier:ContactAlert (contact), true, "looking at a teammate")
end)

T.test ("a far enemy with its back turned, alone, is no threat; facing it and near, it is immediate", function ()
	local soldier = NewSoldier ()
	nearby = {}
	local contact = Enemy (soldier, Vec (1000, 0, 0), Vec (1, 0, 0))
	T.eq (soldier:ThreatTier (contact), TIER.NONE, "left alone")
	contact.forward = Vec (-1, 0, 0)
	T.eq (soldier:ThreatTier (contact), TIER.DANGEROUS, "roused: it will come")
	contact.pos = Vec (Danger.VERY_CLOSE - 1, 0, 0)
	T.eq (soldier:ThreatTier (contact), TIER.IMMEDIATE, "in its face")
	soldier.vision.seen [contact] = nil
	T.eq (soldier:ThreatTier (contact), TIER.NONE, "behind cover")
end)

T.test ("a threat to a teammate counts as the soldier's own", function ()
	local soldier = NewSoldier ()
	nearby = {}
	local contact = Enemy (soldier, Vec (1000, 0, 0), Vec (1, 0, 0))
	local teammate = Body (Vec (1000 + Danger.VERY_CLOSE - 1, 0, 0))
	soldier.legsTeammates = { { at = { x = teammate.pos.x, y = 0, z = 0 }, visible = true, ent = teammate } }
	T.eq (soldier:ThreatTier (contact), TIER.IMMEDIATE, "in the teammate's face, which it looks at")
	teammate.clear = false
	T.eq (soldier:ThreatTier (contact), TIER.DANGEROUS, "the teammate behind cover; roused by it, the enemy is a danger to the soldier still")
end)

T.finish ()
