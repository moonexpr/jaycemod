-- The roster each team offers, by the universe the map plays: a universe's side offers its own
-- roster (provisional ones for Half-Life 2, Counter-Strike: Source and Black Mesa), and a map that
-- names no universe (a TF2 map) offers `mixed`'s, TF2's nine roles in its menu's order, exactly as
-- before universes carried rosters. Sandcastle's real team_manager, game_manager, shared.lua,
-- universes and games, and Wetsands' real shared.lua, sh_universes.lua and game, on a server and on
-- a client, with only the engine faked.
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
-- What team.SetClass is given for RED and for BLU of mixed: the class a team observes in, the
-- Soldier, whom a player plays until they pick, then the other eight in the menu's order.
local MIXED_CLASSES =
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

-- Each universe's own rosters, in the order SetRoster is given them: the first is the class a
-- player of that side plays until they pick.
local ROSTERS =
{
	hl2 =
	{
		[RED] = { "player_hl2_rebel", "player_hl2_rebel_medic", "player_hl2_alyx", "player_hl2_barney" },
		[BLU] =
		{
			"player_hl2_combine_soldier", "player_hl2_combine_elite", "player_hl2_combine_guard", "player_hl2_metrocop",
			-- the headcrab, a creature (docs/headcrab-class-plan.md): last, so never the side's default
			"player_hl2_headcrab"
		}
	},
	cstrike =
	{
		[RED] = { "player_cstrike_t_rifleman", "player_cstrike_t_rusher", "player_cstrike_t_marksman" },
		[BLU] = { "player_cstrike_ct_rifleman", "player_cstrike_ct_pointman", "player_cstrike_ct_marksman" }
	},
	blackmesa =
	{
		[RED] = { "player_blackmesa_worker", "player_blackmesa_engineer", "player_blackmesa_scientist" },
		[BLU] = { "player_blackmesa_marine", "player_blackmesa_grenadier", "player_blackmesa_sharpshooter" }
	}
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

-- Both gamemodes' games, each registered by its real file.
local GAMES =
{
	"game_default", "game_elimination", "game_teamplay", "game_control_points", "game_ctf", "game_payload", "game_mvm",
	"game_universe", "game_hl2", "game_cstrike", "game_blackmesa"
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

-- The roster a universe's side offers, and what team.SetClass is given for it: mixed's where the
-- map names no universe.
local function RosterOf (universe, t)
	return universe and ROSTERS [universe] [t] or NINE
end

local function ClassesOf (universe, t)
	if not universe then return MIXED_CLASSES end
	local classes = { "player_spectator_team" }
	for _, name in ipairs (ROSTERS [universe] [t]) do classes [#classes + 1] = name end
	return classes
end

-- A realm ("server" or "client") as a map of `spawn` loads it: Sandcastle's libraries empty, its
-- shared.lua with its universes and every game of its own, then Wetsands' shared.lua, which
-- includes sh_universes.lua and its game by its own lines, deriving from Sandcastle's gamemode as
-- gamemode.Register makes it. Returns the game:
--   GM         Wetsands' gamemode
--   set        what team.SetClass was last given, by team; sets, how many times it was called
--   globals    the server's networked globals, as this realm has them
--   Load ()    the map's InitPostEntity (the server's: a client has none)
--   before     each team's spawn classes before any Wetsands file ran
local function Game (realm, spawn)
	local server = realm == "server"
	local game = { set = {}, sets = 0, globals = {}, spawnPoints = {} }
	local hooks = {}
	SetGlobal2Bool = function (name, value) game.globals [name] = value end
	GetGlobal2Bool = function (name, default)
		if game.globals [name] == nil then return default end
		return game.globals [name]
	end
	GetGlobal2String = function (_, default) return default end
	GetGlobal2Int = function (_, default) return default end
	-- game_manager.UpdatePanels asks it of a panel whose game is no longer played
	IsValid = function (value) return value ~= nil and value ~= false end
	baseclass = { Set = function () end }
	T.LoadGameManager ()
	-- a map's load starts from nothing: the module run again in place would keep its universes
	package.loaded.team_manager, team_manager = nil, nil
	dofile (SANDCASTLE .. "includes/modules/team_manager.lua")

	local team =
	{
		SetUp = function () end,
		SetClass = function (t, classes)
			game.set [t] = classes
			game.sets = game.sets + 1
		end,
		GetClass = function (t) return game.set [t] end,
		SetSpawnPoint = function (t, classes) game.spawnPoints [t] = classes end
	}
	local function Missing (_, key)
		if _G [key] ~= nil then return _G [key] end
		return NOOP
	end

	-- Sandcastle's shared.lua, whole: its own includes are no-ops but the universes, the games
	-- and the controllers a game asks the map for
	local base = { CreateTeams = function () end, Think = function () end }
	local Sandcastle = {}
	local sandcastle
	sandcastle = setmetatable (
		{
			SERVER = server,
			CLIENT = not server,
			GM = Sandcastle,
			BaseClass = base,
			DEFINE_BASECLASS = function () end,
			team = team,
			hook = { Add = function (event, name, fn) hooks [event .. ":" .. name] = fn end, Run = function () end },
			ents = { FindByClass = function (class) return class == spawn and { {} } or {} end },
			include = function (path)
				if path:find ("^gamerules/") or path:find ("^universes/") or path == "controllers.lua" then
					if path == "gamerules/game_universe.lua" then
						game.before = { [RED] = team_manager.SpawnClasses (RED), [BLU] = team_manager.SpawnClasses (BLU) }
					end
					return setfenv (assert (loadfile (SANDCASTLE .. path)), sandcastle) ()
				end
				return NOOP
			end
		}, { __index = Missing }
	)
	setfenv (assert (loadfile (SANDCASTLE .. "shared.lua")), sandcastle) ()

	local GM = setmetatable ({}, { __index = Sandcastle })
	local included = {}
	local wetsands
	wetsands = setmetatable (
		{
			SERVER = server,
			CLIENT = not server,
			GM = GM,
			BaseClass = Sandcastle,
			DEFINE_BASECLASS = function () end,
			WS = setmetatable (
				{
					TEAM_UNASSIGNED = gameplay.teams.UNASSIGNED,
					TEAM_SPECTATOR  = gameplay.teams.SPECTATOR,
					TEAM_RED        = gameplay.teams.RED,
					TEAM_BLUE       = gameplay.teams.BLUE,
					Logger          = function () return function () end end
				}, { __index = function () return NOOP end }
			),
			team = team,
			include = function (path)
				included [path] = (included [path] or 0) + 1
				if path == "sh_universes.lua" or path == "gamerules/game_teamplay.lua" then
					setfenv (assert (loadfile (T.ROOT .. path)), wetsands) ()
				end
			end
		}, { __index = Missing }
	)
	setfenv (assert (loadfile (T.ROOT .. "shared.lua")), wetsands) ()
	T.eq (included ["sh_universes.lua"],            1, "shared.lua includes sh_universes.lua once")
	T.eq (included ["gamerules/game_teamplay.lua"], 1, "and Wetsands' game once")

	sandcastle.GAMEMODE, wetsands.GAMEMODE = GM, GM
	game.GM = GM
	function game.Load ()
		assert (server, "a client runs no InitPostEntity of the universes'")
		hooks ["InitPostEntity:sc_universe_games"] ()
	end
	game.hasLoadHook = hooks ["InitPostEntity:sc_universe_games"] ~= nil
	return game
end

T.test ("Wetsands' RED and BLU are team_manager's own numbers, so a roster's team is the team it is offered to", function ()
	T.eq (gameplay.teams.RED,  team_manager.RED,  "games.gameplay.teams' RED")
	T.eq (gameplay.teams.BLUE, team_manager.BLUE, "and BLU")
	local core = Source (T.ROOT .. "sh_core.lua")
	T.eq (core:find ("WS%.TeamRules%s*=%s*gameplay%.teams") ~= nil,       true, "WS.TeamRules is that module")
	T.eq (core:find ("local Teams%s*=%s*WS%.TeamRules") ~= nil,           true, "which sh_core.lua reads as Teams")
	T.eq (core:find ("WS%.TEAM_RED%s*=%s*Teams%.RED%s*\n") ~= nil,        true, "WS.TEAM_RED is its RED")
	T.eq (core:find ("WS%.TEAM_BLUE%s*=%s*Teams%.BLUE%s*\n") ~= nil,      true, "WS.TEAM_BLUE its BLUE")
	T.eq (core:find ("WS%.TEAM_SPECTATOR%s*=%s*Teams%.SPECTATOR") ~= nil, true, "and the spectators'")
	T.eq (gameplay.teams.SPECTATOR,                                       SPECTATOR, "which this test names as numbers")
	T.eq (gameplay.teams.UNASSIGNED,                                      UNASSIGNED, "as it does the unassigned")
end)

T.test ("every game of both gamemodes is registered by its real file, in both realms", function ()
	for _, realm in ipairs ({ "server", "client" }) do
		local game = Game (realm, "info_player_teamspawn")
		for _, name in ipairs (GAMES) do
			T.eq (game_manager.GetClass (name) ~= nil, true, realm .. ": " .. name)
		end
		T.eq (game.hasLoadHook, realm == "server", realm .. ": the universes' games are found on the server alone")
	end
end)

T.test ("a universe's map offers each side its own roster, and a map of none offers the nine", function ()
	for _, map in ipairs (MAPS) do
		local label = map.universe or "no universe"
		local game = Game ("server", map.spawn)
		game.GM:CreateTeams ()
		game.Load ()
		local current = team_manager.CurrentUniverse ()
		T.eq (current and current.name, map.universe, label .. ": the universe the map's games name")
		if map.game then T.eq (game_manager.Enabled (map.game), true, label .. ": its game is played") end
		Same (game.GM:GetTeamRoster (RED), RosterOf (map.universe, RED), label .. ": RED's roster")
		Same (game.GM:GetTeamRoster (BLU), RosterOf (map.universe, BLU), label .. ": BLU's roster")
		T.eq (game.GM:GetTeamRoster (SPECTATOR), nil, label .. ": spectators have none")
	end
end)

-- The server, through the real chain: Wetsands' CreateTeams, which runs Sandcastle's and then its
-- own SetTeamClasses, before the map's entities; then game_universe's InitPostEntity.
T.test ("a server's teams offer mixed as they are made, and the map's universe's rosters once it has loaded", function ()
	for _, map in ipairs (MAPS) do
		local label = map.universe or "no universe"
		local game = Game ("server", map.spawn)
		game.GM:CreateTeams ()
		-- CreateTeams runs before the map's entities: no game has named a universe yet
		local what = label .. ", as teams are made"
		Same (game.set [RED],        MIXED_CLASSES,                what .. ": RED")
		Same (game.set [BLU],        MIXED_CLASSES,                what .. ": BLU")
		Same (game.set [UNASSIGNED], { "player_spectator_fixed" }, what .. ": the unassigned")
		Same (game.set [SPECTATOR],  { "player_spectator" },       what .. ": spectators")
		T.eq (game.spawnPoints [RED] [1], "info_player_teamspawn", what .. ": TF2's spawns first")

		game.Load ()
		what = label .. ", as the map loads"
		Same (game.set [RED],        ClassesOf (map.universe, RED), what .. ": RED")
		Same (game.set [BLU],        ClassesOf (map.universe, BLU), what .. ": BLU")
		Same (game.set [UNASSIGNED], { "player_spectator_fixed" },  what .. ": the unassigned")
		Same (game.set [SPECTATOR],  { "player_spectator" },        what .. ": spectators")
	end
end)

-- A client makes its teams before the server's word on the map's games has reached it (the
-- globals game_manager.Enable sets), and runs no InitPostEntity of the universes': Sandcastle's
-- Think, each frame, sets the team classes again when the universe it sees has changed.
T.test ("a client's teams offer mixed as they are made, and the universe's rosters once the server's word arrives", function ()
	for _, map in ipairs (MAPS) do
		local label = map.universe or "no universe"
		local game = Game ("client", map.spawn)
		game.GM:CreateTeams ()
		Same (game.set [RED], MIXED_CLASSES, label .. ", as teams are made: RED")
		Same (game.set [BLU], MIXED_CLASSES, label .. ", as teams are made: BLU")

		local made = game.sets
		game.GM:Think ()
		T.eq (game.sets, made, label .. ": a frame with nothing heard sets nothing")

		if map.game then game.globals ["game_manager.enabled." .. map.game] = true end
		game.GM:Think ()
		local what = label .. ", the frame after the server's word"
		Same (game.set [RED],              ClassesOf (map.universe, RED), what .. ": RED")
		Same (game.set [BLU],              ClassesOf (map.universe, BLU), what .. ": BLU")
		Same (game.set [UNASSIGNED],       { "player_spectator_fixed" },  what .. ": the unassigned")
		Same (game.GM:GetTeamRoster (RED), RosterOf (map.universe, RED),  what .. ": RED's roster")
		T.eq (game.sets > made, map.game ~= nil, label .. ": set again only where a universe was heard of")

		local heard = game.sets
		game.GM:Think ()
		game.GM:Think ()
		T.eq (game.sets, heard, label .. ": and not again while it stays the same")

		-- a map change the client keeps its Lua state through would not happen; a game switched off does
		if map.game then
			game.globals ["game_manager.enabled." .. map.game] = false
			game.GM:Think ()
			Same (game.set [RED], MIXED_CLASSES, label .. ", its game no longer played: RED back to mixed")
		end
	end
end)

-- The server needs no such watch: game_universe sets the classes as it enables the games.
T.test ("Sandcastle's Think follows the universe on a client alone", function ()
	local think = assert (Source (SANDCASTLE .. "shared.lua"):match ("function GM:Think %(%)(.-)\nend\n"), "Sandcastle's Think")
	local server, client = think:match ("if SERVER then(.-)\n\telse(.-)\n\tend")
	T.eq (server ~= nil,                                             true, "Think has a server's and a client's part")
	T.eq ((server or ""):find ("FollowUniverse", 1, true),           nil,  "the server's does not follow")
	T.eq ((client or ""):find ("self:FollowUniverse%s*%(%)") ~= nil, true, "the client's does")
end)

-- The first class of what team.SetClass is given is the one a player plays until they pick
-- (WS.Spectator.PlayClassOf): mixed's is the Soldier, whatever its menu's order; a roster without
-- the Soldier puts its own first class there, in the order SetRoster was given.
T.test ("a roster's first class is its side's default, the Soldier only where the roster has him", function ()
	local game = Game ("server", "info_player_combine")
	team_manager.SetRoster ("hl2", BLU, { "player_combatant_medic", "player_combatant_soldier" })
	team_manager.SetRoster ("hl2", RED, { "player_hl2_alyx", "player_hl2_rebel" })
	game.GM:CreateTeams ()
	game.Load ()
	Same (game.GM:GetTeamRoster (BLU), { "player_combatant_medic", "player_combatant_soldier" }, "BLU's own")
	Same (game.set [BLU], { "player_spectator_team", "player_combatant_soldier", "player_combatant_medic" },
		"with the Soldier, he is first")
	Same (game.set [RED], { "player_spectator_team", "player_hl2_alyx", "player_hl2_rebel" },
		"without him, the roster's order, and no Soldier added")

	game = Game ("server", "info_player_terrorist")
	team_manager.SetRoster ("hl2", BLU, { "player_combatant_medic" })
	game.GM:CreateTeams ()
	game.Load ()
	Same (game.GM:GetTeamRoster (BLU), ROSTERS.cstrike [BLU], "another universe's map is not given it")
end)

T.test ("no universe's class is offered on a map of another universe, or of none", function ()
	for _, map in ipairs (MAPS) do
		local game = Game ("server", map.spawn)
		game.GM:CreateTeams ()
		game.Load ()
		for _, t in ipairs ({ RED, BLU }) do
			for _, name in ipairs (game.set [t]) do
				local universe = name:match ("^player_([%l%d]+)_")
				local own = universe == "spectator" or universe == (map.universe or "combatant")
				T.eq (own, true, (map.universe or "no universe") .. ": " .. name .. " on team " .. t)
			end
		end
	end
end)

T.test ("mixed is a universe of no spawns and no NPCs, so it adds no spawn class and claims nothing", function ()
	local game = Game ("server", "info_player_teamspawn")
	local mixed = team_manager.GetUniverse ("mixed")
	T.eq (mixed ~= nil, true, "registered")
	for _, t in ipairs ({ RED, BLU }) do
		T.eq (#mixed.sides [t].spawns,      0,                   "side " .. t .. " has no spawns")
		T.eq (mixed.sides [t].owns,         nil,                 "side " .. t .. " owns nothing")
		T.eq (mixed.sides [t].player_class, "player_sandcastle", "side " .. t .. " plays what the other universes name")
		Same (team_manager.GetRoster ("mixed", t), NINE,            "side " .. t .. "'s roster")
		Same (team_manager.SpawnClasses (t),       game.before [t], "team " .. t .. "'s spawn classes are as they were")
	end
	T.eq (next (mixed.owner), nil, "no entity class is its")
	game.GM:CreateTeams ()
	game.Load ()
	T.eq (team_manager.CurrentUniverse (), nil, "no game names it, so it is never the map's")
	for _, name in ipairs (game_manager.Active ()) do
		T.eq (game_manager.RunClass (name, "GetRules").universe, nil, name .. " names no universe")
	end
end)

-- The precache list and joinclass's completion are made before a map's games may have named its
-- universe (InitPostEntity's hooks run in no order), so they take every roster's classes.
T.test ("every roster's classes together are each universe's, by universe name, then the nine, on every map", function ()
	local all = {}
	for _, universe in ipairs ({ "blackmesa", "cstrike", "hl2" }) do
		for _, t in ipairs ({ RED, BLU }) do
			for _, name in ipairs (ROSTERS [universe] [t]) do all [#all + 1] = name end
		end
	end
	for _, name in ipairs (NINE) do all [#all + 1] = name end
	for _, map in ipairs (MAPS) do
		Game ("server", map.spawn)
		Same (team_manager.RosterClasses (), all, (map.universe or "no universe") .. ": every roster's classes")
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
