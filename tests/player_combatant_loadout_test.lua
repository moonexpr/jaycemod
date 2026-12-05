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

T.finish ()
