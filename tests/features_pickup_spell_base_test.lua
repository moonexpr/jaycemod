-- pickup_spell_base (CSpellPickup's taking) and tf_spell_pickup on it: any caster of its team
-- (TeamNum 0: any) collects it through the spells controller, which rolls a spell of its tier;
-- a player alone hears it, a rare one's _rare. A map's pickup comes back as pickup_base's do; a
-- thrown one is taken once and removed after its touch.
local T = dofile ("tests/harness.lua")

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/"
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/entities/entities/"
local RED, BLU = 2, 3
local COMMON, RARE = 0, 1

local offered, heard, removing = {}, {}, {}
local spells =
{
	-- a caster holding a book takes a spell
	Pickup = function (_, caster, tier)
		offered [#offered + 1] = { caster = caster, tier = tier }
		return caster.book == true
	end
}
local loaded = {}
local env_
local env = setmetatable (
	{
		CLIENT = false,
		SERVER = true,
		AddCSLuaFile = function () end,
		TF_TEAM_UNASSIGNED = 0,
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		CurTime = function () return 0 end,
		IsValid = function (value) return value ~= nil end,
		SafeRemoveEntityDelayed = function (ent) removing [#removing + 1] = ent end,
		-- as GMod's: it also sets the base of the entity loading (DEFINE_BASECLASS)
		baseclass =
		{
			Get = function (name)
				if rawget (env_, "ENT") then env_.ENT.Base = name end
				return loaded [name]
			end
		},
		WS =
		{
			Feature = function (name)
				if name == "combat" then return { TeamOf = function (_, ent) return ent.team end } end
				if name == "spells" then return spells end
				return { SpellPickupPlaced = function () end }
			end,
			require = function () return { TIER_COMMON = COMMON, TIER_RARE = RARE } end,
			PlaySoundTo = function (ply, _, sound) heard [#heard + 1] = { to = ply, sound = sound } end
		}
	},
	{ __index = _G }
)
env_ = env

local function Load (path, name)
	loaded [name] = T.LoadEntity (path, env)
	return loaded [name]
end
local BASE = Load (SANDCASTLE .. "pickup_base/init.lua", "pickup_base")
local SPELL = Load (WETSANDS .. "pickup_spell_base.lua", "pickup_spell_base")
local MAP_SPELL = Load (WETSANDS .. "tf_spell_pickup.lua", "tf_spell_pickup")

T.test ("each spell pickup derives from the one beneath it", function ()
	T.eq (SPELL.Base,     "pickup_base",       "the spell type on pickup_base")
	T.eq (MAP_SPELL.Base, "pickup_spell_base", "the map's spellbook on the spell type")
end)

local NATIVE =
{
	SetNoDraw = function (self, hidden) self.hidden = hidden end,
	GetNoDraw = function (self) return self.hidden == true end,
	TriggerOutput = function () end,
	GetClass = function () return "tf_spell_pickup" end,
	Team = function (self) return self.team end
}

local function Book (fields)
	-- as Initialize leaves it
	local book =
	{
		team = 0, autoMaterialize = true, respawning = false, disabled = false, tier = COMMON,
		spells = spells, set = env.WS.require ()
	}
	for key, value in pairs (fields or {}) do book [key] = value end
	return setmetatable (book,
		{
			__index = function (_, key) return NATIVE [key] or MAP_SPELL [key] or SPELL [key] or BASE [key] end
		}
	)
end

local function Caster (team, isPlayer)
	return { team = team, book = true, IsPlayer = function () return isPlayer end }
end

T.test ("a caster of its team collects it through the spells controller, of its tier", function ()
	offered, heard = {}, {}
	local book, ply = Book ({ team = RED, tier = RARE }), Caster (RED, true)
	book:Touch (Caster (BLU, true))
	T.eq (#offered, 0, "not the other team's")
	book:Touch (ply)
	T.eq (offered [1].tier,                      RARE, "its tier")
	T.eq (book:GetNoDraw (),                     true, "gone")
	T.eq (heard [1].to,                          ply,  "heard by the player")
	T.eq (heard [1].sound ~= SPELL.PICKUP_SOUND, true, "a rare one's own sound")
end)

T.test ("a caster with no book leaves it", function ()
	offered = {}
	local book, caster = Book (), Caster (RED, true)
	caster.book = false
	book:Touch (caster)
	T.eq (book:GetNoDraw (), false, "still there")
end)

T.test ("a soldier's taking is heard by no one", function ()
	heard = {}
	Book ():Touch (Caster (RED, false))
	T.eq (#heard, 0, "silent")
end)

T.test ("a thrown one is taken once and removed after its touch; a map's stays to come back", function ()
	removing = {}
	local thrown, placed = Book ({ dropped = true }), Book ()
	thrown:Touch (Caster (RED, true))
	placed:Touch (Caster (RED, true))
	T.eq (#removing,    1,      "one removed")
	T.eq (removing [1], thrown, "the thrown one")
end)

T.test ("a map's spellbook reads its tier and every pickup's keyvalues", function ()
	local book = Book ()
	book:KeyValue ("tier",    "1")
	book:KeyValue ("TeamNum", "2")
	T.eq (book.kv.tier,    RARE, "its own")
	T.eq (book.kv.teamnum, RED,  "a pickup's")
end)

T.finish ()
