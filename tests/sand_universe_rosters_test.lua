-- The universes' own rosters (sh_universes.lua), provisional: each side of Half-Life 2,
-- Counter-Strike: Source and Black Mesa picks from classes of its own, a class's body and weapons
-- all its universe's (docs/universes-plan.md §0: no class is dressed from one game and armed from
-- another), on the same scale of pace and health as mixed's nine. The class files and
-- sh_universes.lua are the real ones; the engine and team_manager's registry are faked.
--
-- A class naming Creature = true is no soldier and is held to rules of its own, each beside the
-- rule it stands in for: its body one of HL2's creatures', its kit its one natural weapon, frailer
-- than the Scout and no faster. The headcrab is the only one (docs/headcrab-class-plan.md §3); a
-- class not naming it is held to every rule as before.
local T = dofile ("tests/harness.lua")
local Headcrab = T.require ("includes.headcrab")

local TEAM_RED, TEAM_BLUE = team_manager.RED, team_manager.BLUE
local TEAM_NAMES = { [TEAM_RED] = "RED", [TEAM_BLUE] = "BLU" }
local UNIVERSES = { "hl2", "cstrike", "blackmesa" }
local NINE = { "scout", "soldier", "pyro", "demoman", "heavy", "engineer", "medic", "sniper", "spy" }

local function Source (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function Exists (path)
	local file = io.open (path)
	if file then file:close () end
	return file ~= nil
end

-- A player recording what is done to them, in order.
local function Player ()
	local done = {}
	local function Record (name) return function (_, what) done [#done + 1] = what and name .. " " .. what or name end end
	return
	{
		StripWeapons = Record ("strip"),
		RemoveAllAmmo = Record ("ammo"),
		Give = Record ("give"),
		SwitchToDefaultWeapon = Record ("switch")
	}, done
end

-- The class files as the gamemode loads them, player_combatant's own rules real, and the rosters
-- sh_universes.lua sets: registered (name -> class, reading through to its base as
-- player_manager's do), bases (name -> its base's name), rosters (universe -> team -> names).
local function Load ()
	local registered, bases, rosters = {}, {}, {}
	local GM = { SimpleWeaponLoadout = { GiveKit = function (ply, kit) for _, name in ipairs (kit) do ply:Give (name) end end } }
	local env = setmetatable (
		{
			WS =
			{
				TEAM_UNASSIGNED = 0,
				TEAM_SPECTATOR = 1,
				TEAM_RED = TEAM_RED,
				TEAM_BLUE = TEAM_BLUE,
				require = T.require
			},
			DEFINE_BASECLASS = function () end,
			GM = GM,
			player_manager =
			{
				RegisterClass = function (name, class, base)
					registered [name], bases [name] = class, base
					if registered [base] then setmetatable (class, { __index = registered [base] }) end
				end,
				TranslateToPlayerModelName = function () return "registered" end
			},
			team_manager =
			{
				RED = TEAM_RED,
				BLUE = TEAM_BLUE,
				RegisterUniverse = function () end,
				SetRoster = function (universe, t, classes)
					rosters [universe] = rosters [universe] or {}
					rosters [universe] [t] = classes
				end
			}
		}, { __index = _G }
	)
	local function Run (path) setfenv (assert (loadfile (T.ROOT .. path)), env) () end
	Run ("sh_blackmesa_models.lua")
	Run ("player_class/player_combatant.lua")
	for _, role in ipairs (NINE) do Run ("player_class/player_combatant_" .. role .. ".lua") end
	Run ("sh_universes.lua")
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			for _, name in ipairs (rosters [universe] and rosters [universe] [t] or {}) do
				if not registered [name] and Exists (T.ROOT .. "player_class/" .. name .. ".lua") then
					Run ("player_class/" .. name .. ".lua")
				end
			end
		end
	end
	return registered, bases, rosters, GM, env.WS
end

local registered, bases, rosters, GM, WS = Load ()

-- Each class of each universe's roster: fn (class, name, universe, team, what).
local function EachClass (fn)
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			for _, name in ipairs (rosters [universe] and rosters [universe] [t] or {}) do
				fn (registered [name] or {}, name, universe, t, universe .. " " .. TEAM_NAMES [t] .. " " .. name)
			end
		end
	end
end

T.test ("each universe has a roster for RED and for BLU, three to six classes a side, named for the universe", function ()
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			local roster = rosters [universe] and rosters [universe] [t]
			local what = universe .. " " .. TEAM_NAMES [t]
			T.eq (type (roster),                                 "table", what .. " has a roster")
			T.eq (#(roster or {}) >= 3 and #(roster or {}) <= 6, true,    what .. ": " .. #(roster or {}) .. " classes")
		end
	end
	EachClass (function (_, name, universe, _, what)
		T.eq (name:match ("^player_" .. universe .. "_[%l_]+$") ~= nil, true, what .. " says its universe")
	end)
end)

T.test ("each class is a combat class of its own file, with a name for the class menu", function ()
	EachClass (function (class, name, _, _, what)
		T.eq (registered [name] ~= nil,         true, what .. " is registered by player_class/" .. name .. ".lua")
		T.eq (bases [name],                     "player_combatant", what .. " is a combatant")
		T.eq (type (class.DisplayName),         "string", what .. " has a name")
		T.eq (type (class.FactionOn),           "function", what .. " is named as a combatant is")
		T.eq (name:find ("combatant", 1, true), nil, what .. " is not one of mixed's roles")
	end)
end)

-- The bodies each universe may wear: only its own game's, and only ones this tree already names
-- (the nine's files, sh_blackmesa_models.lua, and the Combine's prison guard, which
-- sh_player_models.lua's Combine category and tests/ws_voices_test.lua name).
local HL2_BODIES = world.sets.Of (
	{ "alyx", "barney", "police", "police_fem", "combine_soldier", "combine_soldier_prisonguard", "combine_super_soldier" }
)
local CSTRIKE_BODIES = world.sets.Of ({ "phoenix", "leet", "arctic", "guerilla", "urban", "swat", "gasmask" })

local function Known ()
	local known = { ["models/player/combine_soldier_prisonguard.mdl"] = true }
	for _, role in ipairs (NINE) do
		for _, worn in pairs (registered ["player_combatant_" .. role].TeamModels) do
			for _, model in ipairs (worn) do known [model] = true end
		end
	end
	local blackMesa = {}
	for _, group in pairs (WS.BlackMesaModels) do
		for _, model in ipairs (group) do known [model], blackMesa [model] = true, true end
	end
	return known, blackMesa
end

local function IsOfUniverse (universe, model, blackMesa)
	if universe == "blackmesa" then return blackMesa [model] == true end
	local name = model:match ("^models/player/([%w_]+)%.mdl$")
	if universe == "cstrike" then return CSTRIKE_BODIES [name] == true end
	return HL2_BODIES [name] == true or model:match ("^models/player/group03m?/") ~= nil
end

-- The creatures of HL2 a class may be: the headcrab, its model the one its table of engine names
-- gives (includes/headcrab.lua's UNVERIFIED), which no other file names.
local HL2_CREATURES = world.sets.Of ({ Headcrab.UNVERIFIED.MODEL })
local CREATURES = { "player_hl2_headcrab" }
local CREATURE_KIT = { "weapon_sand_headcrab" }

T.test ("the headcrab is the only creature, on HL2's BLU, its last class", function ()
	local creatures = {}
	EachClass (function (class, name, universe, t)
		if class.Creature ~= nil then
			T.eq (class.Creature, true,      name .. " says it outright")
			T.eq (universe,       "hl2",     name .. " is HL2's")
			T.eq (t,              TEAM_BLUE, name .. " is the Combine's side's")
			creatures [#creatures + 1] = name
		end
	end)
	T.eq (table.concat (creatures, " "), table.concat (CREATURES, " "), "the creatures")
	local combine = rosters.hl2 [TEAM_BLUE]
	T.eq (combine [#combine], CREATURES [1], "last, so never the side's default class")
end)

T.test ("the body a headcrab takes is a class on no roster, mixed's included: no one picks it", function ()
	local sides = 0
	for universe, byTeam in pairs (rosters) do
		for t, roster in pairs (byTeam) do
			sides = sides + 1
			for _, name in ipairs (roster) do
				T.eq (name ~= Headcrab.HOST_CLASS, true, universe .. " " .. tostring (t) .. " does not offer it")
			end
		end
	end
	T.eq (sides >= 8, true, "every universe's two sides were looked at, mixed's too: " .. sides)
end)

T.test ("each class wears, on its side, bodies of its own universe that the tree already names", function ()
	local known, blackMesa = Known ()
	EachClass (function (class, _, universe, t, what)
		local models = class.TeamModels and class.TeamModels [t] or {}
		T.eq (#models > 0, true, what .. " has a body on its team")
		if class.Creature then
			for _, model in ipairs (models) do
				T.eq (HL2_CREATURES [model], true, what .. ": " .. model .. " is a creature of HL2's")
			end
			return
		end
		for _, model in ipairs (models) do
			T.eq (known [model], true, what .. ": " .. model .. " is named elsewhere in the tree")
			T.eq (IsOfUniverse (universe, model, blackMesa), true, what .. ": " .. model .. " is its universe's")
		end
	end)
end)

T.test ("no body is worn by two classes of one side, so a player's class shows", function ()
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			local wornBy = {}
			for _, name in ipairs (rosters [universe] and rosters [universe] [t] or {}) do
				for _, model in ipairs ((registered [name] or {}).TeamModels [t]) do
					T.eq (wornBy [model:lower ()], nil, model .. " is " .. name .. "'s alone")
					wornBy [model:lower ()] = name
				end
			end
		end
	end
end)

-- The weapons each universe may carry. HL2's are typed in here, read from no file: no one list in
-- the tree is HL2's guns and nothing else (simple_weapon_loadout.lua's stock set has the gravity
-- gun, sh_loadout.lua's the bugbait, and neither GMod's medkit, HL2's health kit in the hand). The
-- others are read: the cstrike_weapons addon's SWEPs by their files, and the Workshop's Black Mesa
-- pack as simple_weapon_loadout.lua lists it (the gluon gun left out there as untuned).
local HL2_WEAPONS = world.sets.Of (
	{
		"weapon_crowbar", "weapon_pistol", "weapon_smg1", "weapon_frag", "weapon_crossbow", "weapon_shotgun", "weapon_357",
		"weapon_rpg", "weapon_ar2", "weapon_stunstick", "weapon_slam", "weapon_medkit"
	}
)

local function BlackMesaWeapons ()
	local list = assert (Source (T.ROOT .. "player_class/simple_weapon_loadout.lua"):match ("local BMESA_WEAPONS%s*=%s*(%b{})"))
	local weapons = {}
	for line in list:gmatch ("[^\n]+") do
		local name = line:match ('^%s*"(weapon_bmesa_[%w_]+)"')
		if name then weapons [name] = true end
	end
	return weapons
end

local function IsWeaponOf (universe, weapon, blackMesa)
	if universe == "hl2" then return HL2_WEAPONS [weapon] == true end
	if universe == "blackmesa" then return blackMesa [weapon] == true end
	return Exists ("addons/cstrike_weapons/lua/weapons/" .. weapon .. ".lua")
end

T.test ("each class carries three to six weapons, each once, all its own universe's", function ()
	local blackMesa = BlackMesaWeapons ()
	T.eq (blackMesa.weapon_bmesa_mp5,   true, "the Black Mesa pack's list is read")
	T.eq (blackMesa.weapon_bmesa_gluon, nil,  "less the gluon gun it leaves out")
	EachClass (function (class, _, universe, _, what)
		local kit = class.Kit or {}
		if class.Creature then
			T.eq (table.concat (kit, " "), table.concat (CREATURE_KIT, " "), what .. ": a creature's one natural weapon")
			return
		end
		T.eq (#kit >= 3 and #kit <= 6, true, what .. ": " .. #kit .. " weapons")
		local seen = {}
		for _, weapon in ipairs (kit) do
			T.eq (seen [weapon], nil, what .. ": " .. weapon .. " once")
			seen [weapon] = true
			T.eq (IsWeaponOf (universe, weapon, blackMesa), true, what .. ": " .. weapon .. " is its universe's")
		end
	end)
end)

-- CS:S's buy menu sells these to one side alone.
local TERRORIST_ONLY = { "weapon_glock", "weapon_elite", "weapon_mac10", "weapon_galil", "weapon_ak47", "weapon_sg552", "weapon_g3sg1" }
local COUNTER_TERRORIST_ONLY =
{
	"weapon_usp", "weapon_fiveseven", "weapon_tmp", "weapon_famas", "weapon_m4a1", "weapon_aug", "weapon_sg550"
}

T.test ("CS:S's sides keep their own guns: no Terrorist carries a Counter-Terrorist's, nor the reverse", function ()
	local barred = { [TEAM_RED] = world.sets.Of (COUNTER_TERRORIST_ONLY), [TEAM_BLUE] = world.sets.Of (TERRORIST_ONLY) }
	local own = { [TEAM_RED] = world.sets.Of (TERRORIST_ONLY), [TEAM_BLUE] = world.sets.Of (COUNTER_TERRORIST_ONLY) }
	for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
		for _, name in ipairs (rosters.cstrike and rosters.cstrike [t] or {}) do
			local carriesOwn = false
			for _, weapon in ipairs ((registered [name] or {}).Kit or {}) do
				T.eq (barred [t] [weapon], nil, name .. ": " .. weapon .. " is the other side's")
				carriesOwn = carriesOwn or own [t] [weapon] == true
			end
			T.eq (carriesOwn, true, name .. " carries a gun only its side buys")
		end
	end
end)

T.test ("each class arms from empty hands with its own kit", function ()
	EachClass (function (class, _, _, _, what)
		local player, done = Player ()
		class.Loadout (setmetatable ({ Player = player }, { __index = class }))
		T.eq (done [1], "strip", what .. ": the hands emptied first")
		local given = {}
		for _, did in ipairs (done) do given [#given + 1] = did:match ("^give (.+)$") end
		T.eq (table.concat (given, " "), table.concat (class.Kit or {}, " "), what .. ": its kit, whole, in order")
		T.eq (done [#done],              "switch",                            what .. ": then a weapon in hand")
	end)
end)

T.test ("each class moves and lasts on the nine's scale: none faster than the Scout or tougher than the Heavy", function ()
	local Pace = GM.CombatantPace
	local scout, heavy = registered.player_combatant_scout, registered.player_combatant_heavy
	EachClass (function (class, _, _, _, what)
		T.eq (type (class.WalkSpeed),             "number",             what .. " has a pace")
		T.eq (class.RunSpeed / class.WalkSpeed,   Pace.RUN / Pace.WALK, what .. " runs as Sandbox does, for its walk")
		T.eq (class.WalkSpeed <= scout.WalkSpeed, true,                 what .. " is no faster than the Scout")
		T.eq (class.StartHealth,                  class.MaxHealth,      what .. " spawns whole")
		if class.Creature then
			T.eq (class.MaxHealth > 0,               true, what .. " has health")
			T.eq (class.MaxHealth < scout.MaxHealth, true, what .. ", a creature, is frailer than the Scout")
			return
		end
		T.eq (class.WalkSpeed >= heavy.WalkSpeed, true, what .. " is no slower than the Heavy")
		T.eq (class.MaxHealth <= heavy.MaxHealth, true, what .. " has no more health than the Heavy")
		T.eq (class.MaxHealth >= scout.MaxHealth, true, what .. " has no less than the Scout")
	end)
end)

-- What is still written in TF2's roles (the bots' preset rosters, the war's medics and snipers)
-- reads a class's Role: the one of the nine it stands in for there, or none.
T.test ("a class's Role, where it names one, is one of TF2's nine, and no two of a side name the same", function ()
	local nine = world.sets.Of (NINE)
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			local filledBy = {}
			for _, name in ipairs (rosters [universe] and rosters [universe] [t] or {}) do
				local role = (registered [name] or {}).Role
				if role ~= nil then
					T.eq (nine [role],     true, name .. "'s Role " .. tostring (role) .. " is one of the nine")
					T.eq (filledBy [role], nil,  name .. " alone fills " .. tostring (role) .. " on its side")
					filledBy [role] = name
				end
			end
			T.eq (next (filledBy) ~= nil, true, universe .. " " .. TEAM_NAMES [t] .. ": a bot's preset roster finds a class")
		end
	end
end)

T.test ("shared.lua includes each class's file and sends it to clients, a line each", function ()
	local shared = Source (T.ROOT .. "shared.lua")
	EachClass (function (_, name, _, _, what)
		local path = "player_class/" .. name .. ".lua"
		T.eq (shared:find ('Include%s*%("' .. path .. '"%)') ~= nil,      true, what .. " is included")
		T.eq (shared:find ('AddCSLuaFile%s*%("' .. path .. '"%)') ~= nil, true, what .. " is sent to clients")
	end)
end)

T.test ("every player_<universe>_ class file is on a roster, and none is on two sides' unless it dresses both", function ()
	local sides = {}
	EachClass (function (class, name, _, t)
		sides [name] = sides [name] or {}
		sides [name] [t] = true
		T.eq (class.TeamModels ~= nil and class.TeamModels [t] ~= nil, true, name .. " dresses team " .. t)
	end)
	local shared = Source (T.ROOT .. "shared.lua")
	for _, universe in ipairs (UNIVERSES) do
		for name in shared:gmatch ('Include%s*%("player_class/(player_' .. universe .. '_[%w_]+)%.lua"%)') do
			T.eq (sides [name] ~= nil, true, name .. " is on a roster")
		end
	end
end)

-- Bots (sv_classes.lua's WS.BotClass, TF2's preset rosters): the real file, over the classes above.
-- A team is its players' picks; the picker is not on it yet.
local function BotPicker ()
	local teams, picks = {}, {}
	local NOOP = setmetatable ({}, { __index = function (t) return t end, __call = function (t) return t end })
	local env = setmetatable (
		{
			GM = GM,
			WS =
			{
				Spectator =
				{
					PlayClassesOf = function (t) return teams [t].offered end,
					ChosenClass = function (ply) return picks [ply] or "" end
				}
			},
			baseclass = { Get = function (name) return registered [name] or {} end },
			team = { GetPlayers = function (t) return teams [t].players end },
			gameplay_system = { Capture = { Started = function () return false end } },
			timer = NOOP,
			concommand = NOOP,
			hook = NOOP
		}, { __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "sv_classes.lua")), env) ()
	-- The class the next bot of a team offering `offered` takes, its teammates playing `playing`.
	return function (t, offered, playing)
		local players = {}
		for i, name in ipairs (playing) do
			players [i] = {}
			picks [players [i]] = name
		end
		teams [t] = { offered = offered, players = players }
		return env.WS.BotClass ({ Team = function () return t end })
	end
end

T.test ("a bot on mixed's nine takes TF2's preset roster's next role, as before", function ()
	local Pick = BotPicker ()
	local nine = {}
	for i, role in ipairs (NINE) do nine [i] = "player_combatant_" .. role end
	T.eq (Pick (TEAM_RED, nine, {}), "player_combatant_medic", "an empty team: the roster's first")
	T.eq (Pick (TEAM_RED, nine, { "player_combatant_medic" }), "player_combatant_engineer", "then its second")
end)

T.test ("a bot on a universe's side takes the class of its roster that fills the preset roster's next role", function ()
	local Pick = BotPicker ()
	local rebels = rosters.hl2 [TEAM_RED]
	T.eq (Pick (TEAM_RED, rebels, {}), "player_hl2_rebel_medic", "the rebels' medic first, as TF2's bots take a Medic")
	T.eq (Pick (TEAM_RED, rebels, { "player_hl2_rebel_medic" }), "player_hl2_rebel",
		"then, no rebel an engineer, the one that is their soldier")
	local combine = rosters.hl2 [TEAM_BLUE]
	T.eq (Pick (TEAM_BLUE, combine, {}), "player_hl2_combine_soldier", "the Combine has no medic: its soldier")
end)

T.test ("a bot's class is always one its side's roster offers, however many of its side there are", function ()
	local Pick = BotPicker ()
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			local offered = world.sets.Of (rosters [universe] [t])
			local playing = {}
			for count = 0, 15 do
				local class = Pick (t, rosters [universe] [t], playing)
				T.eq (offered [class], true, universe .. " " .. TEAM_NAMES [t] .. " with " .. count .. ": " .. tostring (class))
				playing [#playing + 1] = class
			end
		end
	end
end)

-- A class may say bots are never handed it (BotPlayable = false: the headcrab, which a bot's input
-- controller cannot play). Only that word keeps a class from a bot: a creature is not kept by being one.
local function IsBotPlayable (name)
	return (registered [name] or {}).BotPlayable ~= false
end

T.test ("only the headcrab is kept from bots, and every side still has classes they may play", function ()
	local kept = {}
	EachClass (function (_, name)
		if not IsBotPlayable (name) then kept [#kept + 1] = name end
	end)
	T.eq (table.concat (kept, " "), table.concat (CREATURES, " "), "kept from bots")
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			local playable = 0
			for _, name in ipairs (rosters [universe] [t]) do playable = playable + (IsBotPlayable (name) and 1 or 0) end
			T.eq (playable >= 3, true, universe .. " " .. TEAM_NAMES [t] .. ": " .. playable .. " classes a bot may play")
		end
	end
end)

T.test ("a bot is never handed a class kept from bots, however many of its side there are", function ()
	local Pick = BotPicker ()
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
			local playing = {}
			for count = 0, 31 do
				local class = Pick (t, rosters [universe] [t], playing)
				local what = universe .. " " .. TEAM_NAMES [t] .. " with " .. count
				T.eq (IsBotPlayable (class), true, what .. ": " .. tostring (class))
				playing [#playing + 1] = class
			end
		end
	end
end)

T.test ("a bot is handed no class kept from bots though its teammates play nothing else", function ()
	local Pick = BotPicker ()
	local combine = rosters.hl2 [TEAM_BLUE]
	local crabs = {}
	for i = 1, 8 do crabs [i] = CREATURES [1] end
	T.eq (Pick (TEAM_BLUE, combine, crabs),        "player_hl2_combine_soldier", "eight humans as crabs: its soldier")
	T.eq (Pick (TEAM_BLUE, { CREATURES [1] }, {}), nil, "a side offering nothing a bot may play hands it none")
end)

T.test ("the war reads a player's role of the nine through gameplay.class_roster, not the class's name", function ()
	local Roster = gameplay.class_roster
	T.eq (Roster.RoleOf ("player_cstrike_ct_marksman", registered.player_cstrike_ct_marksman), "sniper", "a universe's sniper")
	T.eq (Roster.RoleOf ("player_hl2_rebel_medic", registered.player_hl2_rebel_medic), "medic", "a universe's medic")
	T.eq (Roster.RoleOf ("player_combatant_sniper", registered.player_combatant_sniper), "sniper", "mixed's sniper")
	for _, path in ipairs ({ "battle_brawlers/sv_field.lua", "battle_brawlers/sv_enlist.lua", "sv_classes.lua" }) do
		local source = Source (T.ROOT .. path)
		T.eq (source:find ("player_combatant_", 1, true), nil, path .. " names no mixed class")
		T.eq (source:find ("RoleOf%s*%(") ~= nil or source:find ("ByRole%s*%(") ~= nil, true, path .. " asks the class's role")
	end
end)

-- The game as bots and the class menu meet it: the real player_spectator.lua and sv_classes.lua
-- over the classes above, each side offering offers [team]. A random draw, were one made, walks
-- the choices in turn, so an answer left to chance shows as one that changes.
local function Game (offers)
	local classes = setmetatable ({}, { __index = registered })
	local members, bots, rooms, timers, joins = { [TEAM_RED] = {}, [TEAM_BLUE] = {} }, {}, {}, {}, {}
	local clock, draws = 0, 0
	local NOOP = setmetatable ({}, { __index = function (t) return t end, __call = function (t) return t end })
	local fakeMath =
	{
		Rand = function (low) return low end,
		random = function (count)
			draws = draws + 1
			return (draws - 1) % count + 1
		end
	}
	local env = setmetatable (
		{
			SERVER = true,
			GM = GM,
			WS =
			{
				TEAM_UNASSIGNED = 0,
				TEAM_SPECTATOR = 1,
				TeamPlay = function () return true end,
				SpawnsOpen = function () return true end
			},
			OBS_MODE_FIXED = 3,
			OBS_MODE_IN_EYE = 4,
			OBS_MODE_CHASE = 5,
			OBS_MODE_ROAMING = 6,
			DEFINE_BASECLASS = function () end,
			CurTime = function () return clock end,
			math = setmetatable (fakeMath, { __index = math }),
			baseclass = { Get = function (name) return classes [name] or {} end },
			player_manager =
			{
				RegisterClass = function (name, class, base)
					classes [name] = setmetatable (class, { __index = classes [base] })
				end,
				SetPlayerClass = function (ply, class) ply.playerClass = class end,
				GetPlayerClass = function (ply) return ply.playerClass end
			},
			team =
			{
				GetClass = function (t)
					if not offers [t] then return nil end
					local all = { "player_spectator_team" }
					for _, name in ipairs (offers [t]) do all [#all + 1] = name end
					return all
				end,
				GetPlayers = function (t) return members [t] end
			},
			player = { GetBots = function () return bots end },
			ents = { FindByClass = function () return rooms end },
			gameplay_system = { Capture = { Started = function () return false end } },
			timer = { Create = function (name, _, _, fn) timers [name] = fn end, Simple = function () end },
			concommand = NOOP,
			hook = NOOP
		}, { __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "player_class/player_spectator.lua")), env) ()
	setfenv (assert (loadfile (T.ROOT .. "sv_classes.lua")), env) ()
	env.WS.JoinClass = function (ply, request) joins [#joins + 1] = request end
	for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do
		rooms [#rooms + 1] =
		{
			active = true,
			Team = function () return t end,
			PointIsWithin = function () return true end
		}
	end

	local game = { Spectator = env.WS.Spectator, BotClass = env.WS.BotClass, joins = joins }

	-- A player joining team t, having picked nothing.
	function game.Join (t, isBot)
		local ply = { team = t, picks = {} }
		function ply:Team () return self.team end
		function ply:IsBot () return isBot == true end
		function ply:Alive () return true end
		function ply:WorldSpaceCenter () return "in its respawn room" end
		function ply:SetNW2String (key, value) self.picks [key] = value end
		function ply:GetNW2String (key, default)
			if self.picks [key] == nil then return default end
			return self.picks [key]
		end
		table.insert (members [t], ply)
		if isBot then bots [#bots + 1] = ply end
		return ply
	end

	-- A bot joining team t and spawning, as the class its team needs.
	function game.Enlist (t)
		local bot = game.Join (t, true)
		game.Spectator.SelectSpawnClass (bot, true, false)
		return bot
	end

	function game.Switch (ply, t)
		for i, member in ipairs (members [ply.team]) do
			if member == ply then table.remove (members [ply.team], i) end
		end
		ply.team = t
		table.insert (members [t], ply)
	end

	-- The server's clock moved on, and the bots' class timer run at the new time.
	function game.Advance (seconds)
		clock = clock + seconds
		timers.ws_bot_reevaluate_class ()
	end

	function game.Members (t) return members [t] end

	-- How many of team t play each class it offers, in the order offered.
	function game.Counts (t)
		local counts = {}
		for i, name in ipairs (offers [t]) do
			counts [i] = 0
			for _, member in ipairs (members [t]) do
				if member.playerClass == name then counts [i] = counts [i] + 1 end
			end
		end
		return counts
	end

	return game
end

local MIXED = {}
for i, role in ipairs (NINE) do MIXED [i] = "player_combatant_" .. role end

-- Each side bots can be on: fn (offers, team, what).
local function EachSide (fn)
	for _, universe in ipairs (UNIVERSES) do
		for _, t in ipairs ({ TEAM_RED, TEAM_BLUE }) do fn (rosters [universe], t, universe .. " " .. TEAM_NAMES [t]) end
	end
	fn ({ [TEAM_RED] = MIXED, [TEAM_BLUE] = MIXED }, TEAM_RED, "mixed")
end

T.test ("mixed's first twelve bots are TF2's preset roster, place for place", function ()
	local game = Game ({ [TEAM_RED] = MIXED, [TEAM_BLUE] = MIXED })
	for place, role in ipairs (gameplay.class_roster.OFFENSE) do
		T.eq (game.Enlist (TEAM_RED).playerClass, "player_combatant_" .. role, "bot " .. place)
	end
end)

T.test ("a bot asked again, its team as it was, is given the class it plays: at any size of its side", function ()
	EachSide (function (offers, t, what)
		local game = Game (offers)
		for size = 1, 16 do
			game.Enlist (t)
			for seat, bot in ipairs (game.Members (t)) do
				local asked = what .. " of " .. size .. ", bot " .. seat .. " (" .. bot.playerClass .. ")"
				T.eq (game.BotClass (bot), bot.playerClass, asked .. " asked again")
				T.eq (game.BotClass (bot), bot.playerClass, asked .. " and again")
			end
		end
	end)
end)

T.test ("ten bots of a universe's side spread over its roster, no class two more than another", function ()
	EachSide (function (offers, t, what)
		if offers [t] == MIXED then return end
		local game = Game (offers)
		for _ = 1, 10 do game.Enlist (t) end
		-- of the classes bots may play: one kept from them (BotPlayable = false) is played by none
		local counts = {}
		for i, count in ipairs (game.Counts (t)) do
			if IsBotPlayable (offers [t] [i]) then
				counts [#counts + 1] = count
			else
				T.eq (count, 0, what .. ": no bot plays " .. offers [t] [i])
			end
		end
		local spread = math.max (unpack (counts)) - math.min (unpack (counts))
		T.eq (spread <= 1, true, what .. ": " .. table.concat (counts, " "))
	end)
end)

-- sv_classes.lua's own timer, ws_bot_reevaluate_class: every bot alive in its respawn room asks
-- again a second or two on, and joins another class only when the answer is no longer its own.
T.test ("bots waiting in their respawn room keep their class while their team stays as it is", function ()
	EachSide (function (offers, t, what)
		for _, size in ipairs ({ 5, 10, 14 }) do
			local game = Game (offers)
			for _ = 1, size do game.Enlist (t) end
			for _ = 1, 20 do game.Advance (2) end
			T.eq (#game.joins, 0, what .. " of " .. size .. ": joined " .. table.concat (game.joins, " "))
		end
	end)
end)

T.test ("the timer still moves a bot whose team no longer needs its class", function ()
	local game = Game (rosters.cstrike)
	local first, second = game.Enlist (TEAM_RED), game.Enlist (TEAM_RED)
	T.eq (first.playerClass ~= second.playerClass, true, "two bots, two classes")
	game.Spectator.SetChosenClass (second, first.playerClass)
	second.playerClass = first.playerClass
	for _ = 1, 4 do game.Advance (2) end
	T.eq (game.joins [1] ~= nil and game.joins [1] ~= first.playerClass, true, "one of two alike is asked to change")
end)

-- A pick is a pick only while the player's team offers it (WS.Spectator.ChosenClass): mixed's
-- sides offer the same nine, a universe's sides nothing in common.
T.test ("a pick the new side does not offer is no pick once the player switches sides", function ()
	local game = Game (rosters.hl2)
	local Spectator = game.Spectator
	local human = game.Join (TEAM_RED, false)
	Spectator.SetChosenClass (human, "player_hl2_rebel")
	T.eq (Spectator.ChosenClass (human), "player_hl2_rebel", "picked on RED, which offers it")
	game.Switch (human, TEAM_BLUE)
	T.eq (Spectator.ChosenClass (human), "", "on BLU, which does not, the player has picked nothing")
	Spectator.SelectSpawnClass (human, true, false)
	T.eq (human.playerClass, rosters.hl2 [TEAM_BLUE] [1], "and plays BLU's first class")
	T.eq (game.Enlist (TEAM_BLUE).playerClass, "player_hl2_combine_soldier",
		"a bot of BLU does not count the rebel's role as filled: it is the side's first soldier")
	game.Switch (human, TEAM_RED)
	T.eq (Spectator.ChosenClass (human), "player_hl2_rebel", "back on RED the pick stands again")
end)

T.test ("on mixed's nine a pick survives a switch of sides, both offering it", function ()
	local game = Game ({ [TEAM_RED] = MIXED, [TEAM_BLUE] = MIXED })
	local Spectator = game.Spectator
	local human = game.Join (TEAM_RED, false)
	Spectator.SetChosenClass (human, "player_combatant_medic")
	game.Switch (human, TEAM_BLUE)
	T.eq (Spectator.ChosenClass (human), "player_combatant_medic", "still the player's pick")
	Spectator.SelectSpawnClass (human, true, false)
	T.eq (human.playerClass, "player_combatant_medic", "and what they spawn as")
	T.eq (game.Enlist (TEAM_BLUE).playerClass, "player_combatant_engineer",
		"which a bot of BLU counts: its medic is filled")
end)

T.finish ()
