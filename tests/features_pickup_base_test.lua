-- pickup_base (CTFPowerup, CItem), item_healthkit_* and item_ammopack_*: a kit taken is gone
-- (hidden, and not taken again) until RESPAWN_TIME later, when it materializes in place; with
-- AutoMaterialize off it waits to be enabled. No other kit is made.
local T = dofile ("tests/harness.lua")

local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/pickup_base/init.lua"
local RED = 2

local now = 0
local env = setmetatable (
	{
		CLIENT = false,
		SERVER = true,
		AddCSLuaFile = function () end,
		TF_TEAM_UNASSIGNED = 0,
		OBS_MODE_NONE = 0,
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		CurTime = function () return now end,
		IsValid = function (value) return value ~= nil end
	},
	{ __index = _G }
)
local ENT = T.LoadEntity (FILE, env)
local RESPAWN_TIME = ENT.RESPAWN_TIME
T.defined (RESPAWN_TIME, "RESPAWN_TIME")

-- GMod's Entity methods, which an entity finds before its ENT table's: one of the same name in
-- the ENT is never called through the entity. Respawn is one (CBaseEntity::Respawn).
local NATIVE =
{
	Respawn = function () end,
	SetNoDraw = function (self, hidden) self.hidden = hidden end,
	GetNoDraw = function (self) return self.hidden == true end,
	EmitSound = function () end,
	EmitSoundTo = function () end,
	TriggerOutput = function () end,
	NextThink = function () end
}

local function Kit (fields)
	local kit = { team = 0, autoMaterialize = true, respawning = false, disabled = false }
	for key, value in pairs (fields or {}) do kit [key] = value end
	return setmetatable (kit, { __index = function (_, key) return NATIVE [key] or ENT [key] end })
end

local function Player (health)
	local ply = { health = health }
	function ply:IsPlayer () return true end
	function ply:Alive () return true end
	function ply:GetObserverMode () return 0 end
	function ply:Team () return RED end
	function ply:GetMaxHealth () return 100 end
	function ply:Health () return self.health end
	function ply:SetHealth (health) self.health = health end
	function ply:IsOnFire () return false end
	function ply:Extinguish () end
	return ply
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

T.finish ()
