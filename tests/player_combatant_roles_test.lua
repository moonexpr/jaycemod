-- The nine combat classes are TF2's roles, each dressed from Half-Life 2, Counter-Strike: Source
-- and Black Mesa: RED the rebels' side (HL2's resistance, CS:S's Terrorists, Black Mesa's staff),
-- BLU the order's (the Combine, CS:S's Counter-Terrorists, the HECU).
local T = dofile ("tests/harness.lua")

local ROLES = { "scout", "soldier", "pyro", "demoman", "heavy", "engineer", "medic", "sniper", "spy" }
local TEAM_RED, TEAM_BLUE = 2, 3
local PLAYER_MODELS = { For = function () return {} end }

-- A player recording what is done to them, in order.
local function Player ()
	local done = {}
	local function Record (name) return function (_, what) done [#done + 1] = what and name .. " " .. what or name end end
	return
	{
		StripWeapons = Record ("strip"),
		RemoveAllAmmo = Record ("ammo"),
		Give = Record ("give"),
		SetAmmo = function () end,
		GiveAmmo = function () end,
		SwitchToDefaultWeapon = Record ("switch")
	}, done
end

-- The gamemode as the class files see it: the weapon helper faked (GiveKit gives each weapon
-- named) and player_combatant's own rules loaded, so a role reads them as it will in game.
local function Environment ()
	local registered = {}
	local GM =
	{
		SimpleWeaponLoadout =
		{
			GiveKit = function (ply, kit) for _, name in ipairs (kit) do ply:Give (name) end end
		}
	}
	local env = setmetatable (
		{
			-- PlayerModels: sh_player_models.lua's, loaded before, which NextSoldier's profiles read
			WS =
			{
				TEAM_UNASSIGNED = 0,
				TEAM_SPECTATOR  = 1,
				TEAM_RED        = TEAM_RED,
				TEAM_BLUE       = TEAM_BLUE,
				PlayerModels    = PLAYER_MODELS
			},
			DEFINE_BASECLASS = function () end,
			GM = GM,
			player_manager =
			{
				RegisterClass = function (name, definition) registered [name] = definition end,
				TranslateToPlayerModelName = function () return "registered" end
			}
		}, { __index = _G }
	)
	local function Load (path) setfenv (assert (loadfile (T.ROOT .. path)), env) () end
	Load ("sh_blackmesa_models.lua")
	Load ("player_class/player_combatant.lua")
	return Load, registered, GM, env.WS
end

local Load, registered, GM, WS = Environment ()

T.test ("the Black Mesa models leave sh_player_models.lua's WS.PlayerModels as it was", function ()
	T.eq (WS.PlayerModels, PLAYER_MODELS, "WS.PlayerModels kept")
end)
for _, role in ipairs (ROLES) do Load ("player_class/player_combatant_" .. role .. ".lua") end
local function Role (role) return registered ["player_combatant_" .. role] end

T.test ("each role registers its class, named for the role", function ()
	for _, role in ipairs (ROLES) do
		T.eq (Role (role) ~= nil,             true,     role .. " is registered")
		T.eq (type (Role (role).DisplayName), "string", role .. " has a name for the class menu")
	end
end)

T.test ("each role dresses RED and BLU, and never in the same model", function ()
	for _, role in ipairs (ROLES) do
		local models = Role (role).TeamModels
		T.eq (#models [TEAM_RED] > 0 and #models [TEAM_BLUE] > 0, true, role .. " has models on both teams")
		local red = {}
		for _, model in ipairs (models [TEAM_RED]) do red [model:lower ()] = true end
		for _, model in ipairs (models [TEAM_BLUE]) do
			T.eq (red [model:lower ()], nil, role .. ": " .. model .. " is on one team only")
		end
	end
end)

T.test ("no model is worn by two roles on one team, so a player's role shows", function ()
	for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
		local wornBy = {}
		for _, role in ipairs (ROLES) do
			for _, model in ipairs (Role (role).TeamModels [t]) do
				local key = model:lower ()
				T.eq (wornBy [key], nil, model .. " is " .. role .. "'s alone on team " .. t)
				wornBy [key] = role
			end
		end
	end
end)

T.test ("each role arms from empty hands with its own kit", function ()
	for _, role in ipairs (ROLES) do
		local player, done = Player ()
		-- as player_manager runs a class: the player's instance, reading through to the class
		Role (role).Loadout (setmetatable ({ Player = player }, { __index = Role (role) }))
		T.eq (done [1], "strip", role .. ": the hands emptied first")
		local given = {}
		for _, what in ipairs (done) do
			local weapon = what:match ("^give (.+)$")
			if weapon then given [#given + 1] = weapon end
		end
		T.eq (#given,       #Role (role).Kit, role .. ": its kit, whole")
		T.eq (done [#done], "switch",         role .. ": then a weapon in hand")
	end
end)

-- The semi-automatics of the games' weapons a kit draws from: a shot a pull of the trigger.
local SEMI_AUTOMATIC = world.sets.Of (
	{
		"weapon_pistol", "weapon_357", "weapon_glock", "weapon_usp", "weapon_p228", "weapon_deagle", "weapon_elite",
		"weapon_fiveseven", "weapon_xm1014", "weapon_g3sg1", "weapon_sg550", "weapon_bmesa_glock", "weapon_bmesa_357"
	}
)

T.test ("each role carries five to seven weapons to choose from, a semi-automatic among them", function ()
	for _, role in ipairs (ROLES) do
		local kit = Role (role).Kit
		T.eq (#kit >= 5 and #kit <= 7, true, role .. ": " .. #kit .. " weapons")
		local semi, seen = false, {}
		for _, weapon in ipairs (kit) do
			semi = semi or SEMI_AUTOMATIC [weapon] == true
			T.eq (seen [weapon], nil, role .. ": " .. weapon .. " once")
			seen [weapon] = true
		end
		T.eq (semi, true, role .. ": a semi-automatic")
	end
end)

T.test ("the medium roles move as Sandbox does, the others in proportion to TF2's speeds", function ()
	local Pace = GM.CombatantPace
	local walk, run = Pace.Of (Pace.MEDIUM)
	T.eq (walk, Pace.WALK, "a medium role walks at Sandbox's speed")
	T.eq (run,  Pace.RUN,  "and runs at it")
	local scout, heavy = Role ("scout"), Role ("heavy")
	for _, role in ipairs (ROLES) do
		local class = Role (role)
		T.eq (class.RunSpeed / class.WalkSpeed,   Pace.RUN / Pace.WALK, role .. " runs as Sandbox does, for its walk")
		T.eq (class.WalkSpeed <= scout.WalkSpeed, true,                 role .. " is no faster than the scout")
		T.eq (class.WalkSpeed >= heavy.WalkSpeed, true,                 role .. " is no slower than the heavy")
		T.eq (class.MaxHealth <= heavy.MaxHealth, true,                 role .. " has no more health than the heavy")
		T.eq (class.StartHealth,                  class.MaxHealth,      role .. " spawns whole")
	end
end)

local function Source (path)
	local file = assert (io.open (T.ROOT .. path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- The nine are the roster of the universe `mixed` (sh_universes.lua), which every universe offers
-- until it has one of its own (tests/sand_universes_test.lua); shared.lua loads their files.
T.test ("the mixed roster offers the nine roles, in TF2's menu order, and nothing else", function ()
	local shared = Source ("shared.lua")
	local list = assert (Source ("sh_universes.lua"):match ("local MIXED_ROSTER%s*=%s*(%b{})"), "MIXED_ROSTER is a table")
	local offered = {}
	for name in list:gmatch ('"([%w_]+)"') do offered [#offered + 1] = name end
	T.eq (#offered, #ROLES, "nine classes")
	for i, role in ipairs (ROLES) do T.eq (offered [i], "player_combatant_" .. role, "class " .. i) end
	for _, role in ipairs (ROLES) do
		local path = "player_class/player_combatant_" .. role .. ".lua"
		T.eq (shared:find ('Include%s*%("' .. path .. '"%)') ~= nil,      true, path .. " is included")
		T.eq (shared:find ('AddCSLuaFile%s*%("' .. path .. '"%)') ~= nil, true, path .. " is sent to clients")
	end
end)

-- The universes (Sandcastle's universes/), loaded with a team_manager that keeps what they register.
local function Universes ()
	local universes = {}
	local env = setmetatable (
		{
			team_manager =
			{
				RED = TEAM_RED,
				BLUE = TEAM_BLUE,
				RegisterUniverse = function (name, universe) universes [name] = universe end
			}
		}, { __index = _G }
	)
	for _, name in ipairs ({ "hl2", "cstrike", "blackmesa" }) do
		setfenv (assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/gamemode/universes/" .. name .. ".lua")), env) ()
	end
	return universes
end

T.test ("every universe's side plays Sandcastle's player, which Wetsands puts its Soldier before", function ()
	for name, universe in pairs (Universes ()) do
		for t, side in pairs (universe.sides) do
			T.eq (side.player_class, "player_sandcastle", name .. " side " .. t)
		end
	end
end)

T.test ("Black Mesa's HECU fight for BLU, its staff for RED, as the roles dress them", function ()
	local sides = Universes ().blackmesa.sides
	T.eq (sides [TEAM_BLUE].spawns [1], "info_player_marine",    "the marines spawn on BLU")
	T.eq (sides [TEAM_RED].spawns [1],  "info_player_scientist", "the staff spawn on RED")
	local owned = {}
	for _, class in ipairs (sides [TEAM_BLUE].owns) do owned [class] = true end
	T.eq (owned.npc_human_grunt, true, "BLU owns the grunts")
end)

-- A model first set on a player in play is read from disk in that tick (a Workshop player model:
-- seconds), so the server loads every one a class can dress a player in as the map loads.
T.test ("the roles' models are listed each once with the hands each wears, for the map's load", function ()
	local classes = {}
	for i, role in ipairs (ROLES) do classes [i] = Role (role) end
	local function HandsOf (model)
		if model == "models/player/police.mdl" then return nil end
		return "models/weapons/c_arms_refugee.mdl"
	end
	local models = GM.CombatantModels (classes, HandsOf)
	local times = {}
	for _, model in ipairs (models) do times [model] = (times [model] or 0) + 1 end
	for _, role in ipairs (ROLES) do
		for _, worn in pairs (Role (role).TeamModels) do
			for _, model in ipairs (worn) do T.eq (times [model], 1, role .. "'s " .. model) end
		end
	end
	T.eq (times ["models/weapons/c_arms_refugee.mdl"], 1, "hands many models share are listed once")
	T.eq (#GM.CombatantModels ({ {} }, HandsOf),       0, "a class naming no models adds none")
end)

-- Loading a model stalls the tick it is read in, so the server loads them one a turn once the
-- world is up, with time between for players joining and the game to be served.
T.test ("the models are loaded one a turn, in order, a spacing after the one before", function ()
	local loaded, waits, pending = {}, {}, nil
	local function Precache (model) loaded [#loaded + 1] = model end
	local function After (seconds, fn)
		waits [#waits + 1] = seconds
		pending = fn
	end
	local function Turn ()
		local fn = pending
		pending = nil
		fn ()
	end
	GM.PrecacheSpaced ({ "a.mdl", "b.mdl", "c.mdl" }, 0.5, Precache, After)
	T.eq (#loaded, 0, "none is loaded in the tick that asks")
	Turn ()
	T.eq (table.concat (loaded, " "), "a.mdl", "the first, a spacing on")
	Turn ()
	T.eq (table.concat (loaded, " "), "a.mdl b.mdl", "then the second alone")
	Turn ()
	T.eq (table.concat (loaded, " "), "a.mdl b.mdl c.mdl", "then the last")
	T.eq (pending,                    nil,                 "and no turn is asked for after it")
	T.eq (#waits,                     3,                   "a wait a model")
	for _, seconds in ipairs (waits) do T.eq (seconds, 0.5, "each the spacing") end

	local asked = false
	GM.PrecacheSpaced ({}, 0.5, Precache, function () asked = true end)
	T.eq (asked, false, "no models, no turn")
end)

T.finish ()
