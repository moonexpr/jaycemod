-- A combat class arms a player from empty hands: its loadout takes away every weapon they hold
-- before it gives its own. A live player who picks another class in their respawn room respawns
-- at once (WS.JoinClass), holding what they held, so a loadout that only added would leave the
-- last class's weapons under the new one's.
local T = dofile ("tests/harness.lua")

local CLASSES =
{
	"player_class/player_combatant.lua",
	"player_class/player_combatant_scout.lua",
	"player_class/player_combatant_soldier.lua",
	"player_class/player_combatant_pyro.lua",
	"player_class/player_combatant_demoman.lua",
	"player_class/player_combatant_heavy.lua",
	"player_class/player_combatant_engineer.lua",
	"player_class/player_combatant_medic.lua",
	"player_class/player_combatant_sniper.lua",
	"player_class/player_combatant_spy.lua"
}

-- A player recording what is done to them, in order.
local function Player ()
	local done = {}
	local function Record (name) return function (_, what) done [#done + 1] = what and name .. " " .. what or name end end
	return
	{
		StripWeapons = Record ("strip"),
		RemoveAllAmmo = Record ("ammo"),
		Give = Record ("give"),
		GiveAmmo = function () end,
		SwitchToDefaultWeapon = Record ("switch")
	}, done
end

-- The class a file registers, loaded with the weapon helper faked: each Give* gives one weapon.
local function Load (path)
	local registered
	local weapons = setmetatable ({}, { __index = function (_, name) return function (ply) ply:Give (name) end end })
	local env = setmetatable (
		{
			WS = { TEAM_UNASSIGNED = 0, TEAM_SPECTATOR = 1, TEAM_RED = 2, TEAM_BLUE = 3 },
			DEFINE_BASECLASS = function () end,
			GM = { SimpleWeaponLoadout = weapons },
			player_manager =
			{
				RegisterClass = function (_, definition) registered = definition end,
				TranslateToPlayerModelName = function () return "registered" end,
				AddValidModel = function () end,
				AddValidHands = function () end
			}
		}, { __index = _G }
	)
	-- what a role reads as it loads: the Workshop's models and player_combatant's pace
	for _, first in ipairs ({ "sh_blackmesa_models.lua", "player_class/player_combatant.lua", path }) do
		setfenv (assert (loadfile (T.ROOT .. first)), env) ()
	end
	return registered
end

T.test ("each combat class takes every weapon away before it gives its own", function ()
	for _, path in ipairs (CLASSES) do
		local player, done = Player ()
		Load (path).Loadout ({ Player = player })
		T.eq (done [1], "strip", path .. ": the hands emptied first")
		local gives = 0
		for _, what in ipairs (done) do
			if what:find ("^give") then gives = gives + 1 end
		end
		T.eq (gives > 0, true, path .. ": then armed")
	end
end)

-- GMod's maximum for an ammo type with none set (gmod_maxammo 0 and no type maximum): a kit given
-- "full" of it would carry without end.
local NO_MAXIMUM = 9999
local SMG1, SATCHEL = 4, 21

T.test ("a kit fills each weapon's ammo to its type's maximum, but a type with none", function ()
	local GM = {}
	local env = setmetatable (
		{
			GM = GM,
			IsValid = function (value) return value ~= nil end,
			game = { GetAmmoMax = function (ammo) return ammo == SATCHEL and NO_MAXIMUM or 30 end }
		}, { __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "player_class/simple_weapon_loadout.lua")), env) ()
	local set = {}
	local ply =
	{
		Give = function (_, class)
			return { GetPrimaryAmmoType = function () return class == "weapon_bmesa_satchel" and SATCHEL or SMG1 end }
		end,
		SetAmmo = function (_, amount, ammo) set [ammo] = amount end
	}
	GM.SimpleWeaponLoadout.GiveKit (ply, { "weapon_smg1", "weapon_bmesa_satchel" })
	T.eq (set [SMG1],    30,  "a type with a maximum is filled to it")
	T.eq (set [SATCHEL], nil, "a type without one keeps what the weapon came with")
end)

T.finish ()
