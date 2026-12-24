-- The roster each team offers, whatever universe the map plays: until a universe has a roster of
-- its own it offers `mixed`'s, TF2's nine roles in its menu's order, and so does a map that names
-- no universe (a TF2 map). Sandcastle's real team_manager, game_manager, universes and games, and
-- Wetsands' real shared.lua and sh_universes.lua, with only the engine faked.
local T = dofile ("tests/harness.lua")

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
local RED, BLU = team_manager.RED, team_manager.BLUE
local UNASSIGNED, SPECTATOR = 0, 1

local NINE =
{
	"player_combatant_scout",
	"player_combatant_soldier",
	"player_combatant_pyro",
	"player_combatant_demoman",
	"player_combatant_heavy",
	"player_combatant_engineer",
	"player_combatant_medic",
	"player_combatant_sniper",
	"player_combatant_spy"
}
-- What team.SetClass is given for RED and for BLU today: the class a team observes in, the
-- Soldier, whom a player plays until they pick, then the other eight in the menu's order.
local TEAM_CLASSES =
{
	"player_spectator_team",
	"player_combatant_soldier",
	"player_combatant_scout",
	"player_combatant_pyro",
	"player_combatant_demoman",
	"player_combatant_heavy",
	"player_combatant_engineer",
	"player_combatant_medic",
	"player_combatant_sniper",
	"player_combatant_spy"
}

-- Each universe's game and a spawn of one of its sides: what a map of that game has.
local MAPS =
{
	{ universe = "hl2", game = "game_hl2", spawn = "info_player_combine" },
	{ universe = "cstrike", game = "game_cstrike", spawn = "info_player_terrorist" },
	{ universe = "blackmesa", game = "game_blackmesa", spawn = "info_player_marine" },
	-- a TF2 map: its own spawns, and no universe's
	{ universe = nil, game = nil, spawn = "info_player_teamspawn" }
}

-- Anything a file reaches for at load that the roster does not need: a callable, indexable no-op.
local NOOP = setmetatable ({}, { __index = function (t) return t end, __call = function (t) return t end })

local function Source (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function Same (list, expected, what)
	T.eq (type (list),                    "table",                      what .. ": a list")
	T.eq (table.concat (list or {}, " "), table.concat (expected, " "), what)
end

-- A server as a map of `spawn` loads it: Sandcastle's libraries empty, its universes and their
-- games, then Wetsands' shared.lua, which includes sh_universes.lua by its own line. Returns the
-- gamemode, what team.SetClass was given by team, and Load, which runs the map's InitPostEntity.
local function Server (spawn)
	local globals, hooks, set = {}, {}, {}
	SetGlobal2Bool = function (name, value) globals [name] = value end
	GetGlobal2Bool = function (name, default)
		if globals [name] == nil then return default end
		return globals [name]
	end
	GetGlobal2String = function (_, default) return default end
	baseclass = { Set = function () end }
	T.LoadGameManager ()
	dofile (SANDCASTLE .. "includes/modules/team_manager.lua")

	local GM = {}
	local sandcastle = setmetatable (
		{
			SERVER = true,
			CLIENT = false,
			hook = { Add = function (event, name, fn) hooks [event .. ":" .. name] = fn end },
			ents = { FindByClass = function (class) return class == spawn and { {} } or {} end }
		}, { __index = _G }
	)
	local function Sandcastle (path) setfenv (assert (loadfile (SANDCASTLE .. path)), sandcastle) () end
	Sandcastle ("gamerules/game_default.lua")
	Sandcastle ("universes/hl2.lua")
	Sandcastle ("universes/cstrike.lua")
	Sandcastle ("universes/blackmesa.lua")
	local before = { [RED] = team_manager.SpawnClasses (RED), [BLU] = team_manager.SpawnClasses (BLU) }
	Sandcastle ("gamerules/game_universe.lua")
	Sandcastle ("gamerules/game_hl2.lua")
	Sandcastle ("gamerules/game_cstrike.lua")
	Sandcastle ("gamerules/game_blackmesa.lua")

	local included = {}
	local wetsands
	wetsands = setmetatable (
		{
			SERVER = true,
			CLIENT = false,
			GM = GM,
			WS = setmetatable (
				{
					TEAM_UNASSIGNED = UNASSIGNED,
					TEAM_SPECTATOR  = SPECTATOR,
					TEAM_RED        = RED,
					TEAM_BLUE       = BLU,
					Logger          = function () return function () end end
				}, { __index = function () return NOOP end }
			),
			team = { SetClass = function (t, classes) set [t] = classes end },
			include = function (path)
				included [path] = (included [path] or 0) + 1
				if path == "sh_universes.lua" then setfenv (assert (loadfile (T.ROOT .. path)), wetsands) () end
			end
		},
		{
			__index = function (_, key)
				if _G [key] ~= nil then return _G [key] end
				return NOOP
			end
		}
	)
	setfenv (assert (loadfile (T.ROOT .. "shared.lua")), wetsands) ()
	T.eq (included ["sh_universes.lua"], 1, "shared.lua includes sh_universes.lua once")

	sandcastle.GAMEMODE = GM
	local function Load ()
		for key in pairs (set) do set [key] = nil end
		hooks ["InitPostEntity:sc_universe_games"] ()
	end
	return GM, set, Load, before
end

T.test ("on every universe's map, and a map of none, RED and BLU each offer the nine", function ()
	for _, map in ipairs (MAPS) do
		local label = map.universe or "no universe"
		local GM, _, Load = Server (map.spawn)
		Load ()
		local current = team_manager.CurrentUniverse ()
		T.eq (current and current.name, map.universe, label .. ": the universe the map's games name")
		if map.game then T.eq (game_manager.Enabled (map.game), true, label .. ": its game is played") end
		Same (GM:GetTeamRoster (RED), NINE, label .. ": RED's roster")
		Same (GM:GetTeamRoster (BLU), NINE, label .. ": BLU's roster")
		T.eq (GM:GetTeamRoster (SPECTATOR), nil, label .. ": spectators have none")
	end
end)

-- As teams are made (CreateTeams) and again as the map loads (game_universe's InitPostEntity).
T.test ("team.SetClass is given what it was before universes carried rosters", function ()
	for _, map in ipairs (MAPS) do
		local label = map.universe or "no universe"
		local GM, set, Load = Server (map.spawn)
		for _, when in ipairs ({ "as teams are made", "as the map loads" }) do
			-- CreateTeams runs before the map's entities: no game has named a universe yet
			if when == "as teams are made" then GM:SetTeamClasses () else Load () end
			local what = label .. ", " .. when
			Same (set [RED],        TEAM_CLASSES,                 what .. ": RED")
			Same (set [BLU],        TEAM_CLASSES,                 what .. ": BLU")
			Same (set [UNASSIGNED], { "player_spectator_fixed" }, what .. ": the unassigned")
			Same (set [SPECTATOR],  { "player_spectator" },       what .. ": spectators")
		end
	end
end)

T.test ("a universe's own roster, once one is set, is what its side offers, and no other map's", function ()
	local GM, set, Load = Server ("info_player_combine")
	team_manager.SetRoster ("hl2", BLU, { "player_combatant_medic", "player_combatant_soldier" })
	Load ()
	Same (GM:GetTeamRoster (BLU), { "player_combatant_medic", "player_combatant_soldier" }, "BLU's own")
	Same (GM:GetTeamRoster (RED), NINE, "RED still the nine")
	Same (set [BLU], { "player_spectator_team", "player_combatant_soldier", "player_combatant_medic" }, "BLU's classes")
	Same (set [RED], TEAM_CLASSES, "RED's classes")

	GM = Server ("info_player_terrorist")
	team_manager.SetRoster ("hl2", BLU, { "player_combatant_medic" })
	Same (GM:GetTeamRoster (BLU), NINE, "another universe's map is not given it")
end)

T.test ("mixed is a universe of no spawns and no NPCs, so it adds no spawn class and claims nothing", function ()
	local _, _, Load, before = Server ("info_player_teamspawn")
	local mixed = team_manager.GetUniverse ("mixed")
	T.eq (mixed ~= nil, true, "registered")
	for _, t in ipairs ({ RED, BLU }) do
		T.eq (#mixed.sides [t].spawns,      0,                   "side " .. t .. " has no spawns")
		T.eq (mixed.sides [t].owns,         nil,                 "side " .. t .. " owns nothing")
		T.eq (mixed.sides [t].player_class, "player_sandcastle", "side " .. t .. " plays what the other universes name")
		Same (team_manager.GetRoster ("mixed", t), NINE,       "side " .. t .. "'s roster")
		Same (team_manager.SpawnClasses (t),       before [t], "team " .. t .. "'s spawn classes are as they were")
	end
	T.eq (next (mixed.owner), nil, "no entity class is its")
	Load ()
	T.eq (team_manager.CurrentUniverse (), nil, "no game names it, so it is never the map's")
	for _, game in ipairs (game_manager.Active ()) do
		T.eq (game_manager.RunClass (game, "GetRules").universe, nil, game .. " names no universe")
	end
end)

-- The precache list and joinclass's completion are made before a map's games may have named its
-- universe (InitPostEntity's hooks run in no order), so they take every roster's classes.
T.test ("every roster's classes together are the nine, in order, on every map", function ()
	for _, map in ipairs (MAPS) do
		Server (map.spawn)
		Same (team_manager.RosterClasses (), NINE, (map.universe or "no universe") .. ": every roster's classes")
	end
end)

T.test ("the nine are named in sh_universes.lua alone, and their readers ask the rosters", function ()
	local universes = Source (T.ROOT .. "sh_universes.lua")
	local list = assert (universes:match ("local MIXED_ROSTER%s*=%s*(%b{})"), "MIXED_ROSTER is a table")
	local named = {}
	for name in list:gmatch ('"([%w_]+)"') do named [#named + 1] = name end
	Same (named, NINE, "sh_universes.lua's list")

	local shared, classes = Source (T.ROOT .. "shared.lua"), Source (T.ROOT .. "sv_classes.lua")
	T.eq (shared:find ("COMBAT_CLASSES", 1, true),   nil,  "shared.lua keeps no list of its own")
	T.eq (classes:find ("COMBAT_CLASSES", 1, true),  nil,  "sv_classes.lua reads none")
	T.eq (shared:find ("GetTeamRoster%s*%(") ~= nil, true, "SetTeamClasses reads the team's roster")
	local _, readers = classes:gsub ("team_manager%.RosterClasses%s*%(", "")
	T.eq (readers, 2, "joinclass's completion and the precache list read every roster's classes")
	T.eq (Source (T.ROOT .. "init.lua"):find ('AddCSLuaFile%s*%("sh_universes.lua"%)') ~= nil, true, "clients are sent it")
end)

T.finish ()
