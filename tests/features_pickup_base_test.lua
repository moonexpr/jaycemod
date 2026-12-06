-- pickup_base (CTFPowerup, CItem) and its types, pickup_health_base (CHealthKit) and
-- pickup_ammo_base (CAmmoPack), which item_healthkit_* and item_ammopack_* are: a pickup taken
-- is gone (hidden, and not taken again) until RESPAWN_TIME later, when it materializes in place;
-- with AutoMaterialize off it waits to be enabled. No other is made. What taking one does, and
-- how it sounds, is its type's.
local T = dofile ("tests/harness.lua")

local ENTITIES = "addons/sandcastle/gamemodes/sandcastle/entities/entities/"
local RED = 2

local now = 0
local loaded = {}
local env = setmetatable (
	{
		CLIENT = false,
		SERVER = true,
		AddCSLuaFile = function () end,
		TF_TEAM_UNASSIGNED = 0,
		OBS_MODE_NONE = 0,
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		CurTime = function () return now end,
		IsValid = function (value) return value ~= nil end,
		baseclass = { Get = function (name) return loaded [name] end }
	},
	{ __index = _G }
)
local function Load (path, name)
	loaded [name] = T.LoadEntity (ENTITIES .. path, env)
	return loaded [name]
end
local BASE = Load ("pickup_base/init.lua", "pickup_base")
local HEALTH = Load ("pickup_health_base.lua", "pickup_health_base")
local AMMO = Load ("pickup_ammo_base.lua", "pickup_ammo_base")
local RESPAWN_TIME = BASE.RESPAWN_TIME
T.defined (RESPAWN_TIME, "RESPAWN_TIME")

-- GMod's Entity methods, which an entity finds before its ENT table's: one of the same name in
-- the ENT is never called through the entity. Respawn is one (CBaseEntity::Respawn).
local heard = {}
local NATIVE =
{
	Respawn = function () end,
	SetNoDraw = function (self, hidden) self.hidden = hidden end,
	GetNoDraw = function (self) return self.hidden == true end,
	EmitSound = function (_, sound) heard [#heard + 1] = { sound = sound } end,
	EmitSoundTo = function (_, ply, sound) heard [#heard + 1] = { sound = sound, to = ply } end,
	TriggerOutput = function () end,
	NextThink = function () end,
	GetClass = function () return "pickup_base" end,
	-- its team, as Sandcastle's entity extension keeps it
	Team = function (self) return self.team end
}

-- A pickup of a type, its ENT reading through to its base's as GMod's entities do.
local function Pickup (ENT, fields)
	local pickup = { team = 0, autoMaterialize = true, respawning = false, disabled = false, Size = "small" }
	for key, value in pairs (fields or {}) do pickup [key] = value end
	return setmetatable (pickup, { __index = function (_, key) return NATIVE [key] or ENT [key] or BASE [key] end })
end

local function Kit (fields) return Pickup (HEALTH, fields) end

local function Player (health)
	local ply = { health = health, ammo = 0 }
	function ply:IsPlayer () return true end
	function ply:Alive () return true end
	function ply:GetObserverMode () return 0 end
	function ply:Team () return RED end
	function ply:GetMaxHealth () return 100 end
	function ply:Health () return self.health end
	function ply:SetHealth (health) self.health = health end
	function ply:IsOnFire () return false end
	function ply:Extinguish () end
	function ply:GiveAmmoFraction (ratio)
		self.ammo = self.ammo + ratio
		return true
	end
	return ply
end

-- A soldier of a team, alive: it takes pickups but carries no ammo to refill.
local function Soldier (health)
	local npc = { health = health }
	function npc:IsPlayer () return false end
	function npc:Team () return RED end
	function npc:GetMaxHealth () return 100 end
	function npc:Health () return self.health end
	function npc:SetHealth (health) self.health = health end
	function npc:IsOnFire () return false end
	function npc:Extinguish () end
	return npc
end

T.test ("a kit taken is gone, and heals no one else, until it materializes", function ()
	now = 0
	local kit, first, second = Kit (), Player (10), Player (10)
	kit:Touch (first)
	T.eq (first.health,     10 + math.ceil (100 * 0.2), "the taker healed")
	T.eq (kit:GetNoDraw (), true,                       "hidden")
	kit:Touch (second)
	T.eq (second.health, 10, "not taken again while gone")
end)

T.test ("a kit taken materializes in place once its respawn time is up, and not before", function ()
	now = 0
	local kit, ply = Kit (), Player (10)
	kit:Touch (ply)
	now = RESPAWN_TIME / 2
	kit:Think ()
	T.eq (kit:GetNoDraw (), true, "still gone")
	now = RESPAWN_TIME
	kit:Think ()
	T.eq (kit:GetNoDraw (), false, "back")
	T.eq (kit.respawning,   false, "takeable")
end)

T.test ("with AutoMaterialize off a kit taken waits to be enabled", function ()
	now = 0
	local kit = Kit ({ autoMaterialize = false })
	kit:Touch (Player (10))
	now = RESPAWN_TIME * 2
	kit:Think ()
	T.eq (kit:GetNoDraw (), true, "still gone")
	kit:InputEnable ()
	T.eq (kit:GetNoDraw (), false, "back when enabled")
end)

T.test ("a kit no one needs is not taken", function ()
	now = 0
	local kit, ply = Kit (), Player (100)
	kit:Touch (ply)
	T.eq (kit:GetNoDraw (), false, "still there")
end)

T.test ("a pickup is heard by the player taking it alone, a soldier's taking round it", function ()
	now, heard = 0, {}
	local ply = Player (10)
	Kit ():Touch (ply)
	Kit ():Touch (Soldier (10))
	T.eq (heard [1].sound, HEALTH.PICKUP_SOUND, "the kit's sound")
	T.eq (heard [1].to,    ply,                 "to the player")
	T.eq (heard [2].to,    nil,                 "the soldier's heard round it")
end)

T.test ("an ammo pack refills a player's weapons by its share, and a soldier's not at all", function ()
	now, heard = 0, {}
	local pack, ply = Pickup (AMMO, { Size = "medium" }), Player (100)
	pack:Touch (ply)
	T.eq (ply.ammo,        0.5,               "half of each")
	T.eq (heard [1].sound, AMMO.PICKUP_SOUND, "the pack's sound")
	local other = Pickup (AMMO)
	other:Touch (Soldier (10))
	T.eq (other:GetNoDraw (), false, "a soldier leaves it")
end)

T.test ("a pickup of no type cannot be taken: its type says what taking does", function ()
	local ok = pcall (function () Pickup ({}):Touch (Player (10)) end)
	T.eq (ok, false, "refused")
end)

T.finish ()
