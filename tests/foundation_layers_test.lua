-- foundation/, includes/, nextbot2/, navgenplus/, nextsoldier/ and wartactics/ layers
-- (docs/research/foundation-admission-rule.md): every module is in one of
-- six categories, ranked bottom-up, or is pending a move out of
-- foundation. A category may require only itself and the categories below
-- it, in any tree, and no tree requires a library, the Battle Brawlers unit or a ws/ file.
local T = dofile ("tests/harness.lua")

local FOUNDATION = T.File ("foundation/")
local FOUNDATION_PREFIX = "^foundation%."
local OUTSIDE_PREFIXES = { "^battle_brawlers%.", "^includes%." }

local RANK =
{
	structures = 1,
	formalisms = 2,
	gameplay = 3,
	nextbot2 = 4,
	navgenplus = 4,
	nextsoldier = 5,
	wartactics = 5,
	bridge = 6
}

-- The modules that stay, by category.
local CATEGORY =
{
	["graph/pathfinder"] = "structures",
	["tree/heap"] = "structures",
	["encoding/consolecfg"] = "structures",
	["encoding/cvarfile"] = "structures",
	["analysis/analytics"] = "structures",
	["analysis/memory"] = "structures",
	["list/ring"] = "structures",
	["math/stats"] = "structures",
	["world/lease"] = "structures",
	["world/grid"] = "structures",
	["graph/search"] = "structures",
	["graph/paths"] = "structures",
	["math/weighted"] = "structures",
	["math/polynomial"] = "structures",
	["math/matrix"] = "structures",
	["file/buffer"] = "structures",
	["encoding/gma"] = "structures",
	["encoding/utf16"] = "structures",
	["encoding/keyvalues"] = "structures",
	["encoding/cursor"] = "structures",
	["math/polyline"] = "structures",
	["list/queue"] = "structures",
	["tree/avl"] = "structures",
	["world/pairmap"] = "structures",
	["world/bucket"] = "structures",
	["math/scalar"] = "structures",
	["math/curve"] = "structures",
	["math/trajectory"] = "structures",
	["math/interval"] = "structures",
	["math/box"] = "structures",
	["math/choice"] = "formalisms",
	["list/schedule"] = "formalisms",
	["list/calendar"] = "formalisms",
	["list/select"] = "formalisms",
	["list/window"] = "structures",
	["math/geometry"] = "structures",
	["transaction"] = "structures",
	["configstore"] = "structures",
	["nodegraph"] = "structures",
	["world/sets"] = "structures",
	["core/port"] = "structures",
	["core/namespace"] = "structures",
	["core/class"] = "structures",
	["core/constants"] = "structures",
	["core/enum"] = "structures",
	["list/slots"] = "structures",
	["list/chain"] = "structures",
	["cache/base"] = "structures",
	["cache/lru"] = "structures",
	["cache/expiring"] = "structures",
	["cache/memo"] = "structures",

	["generator/state_machine"] = "formalisms",
	["generator/state_chart"] = "formalisms",
	["timer/countdown"] = "structures",
	["timer/cooldowns"] = "structures",
	["timer/interval"] = "structures",

	-- The route search on a mesh snapshot, priced by what its caller gives.
	["graph/meshsearch"] = "formalisms"
}

-- games/'s modules, by the same categories (docs/foundation-game-split-plan.md).
local GAMES =
{
	["world/snapshot"] = "structures",
	["world/nav_attributes"] = "structures",

	["list/drawlist"] = "formalisms",
	["world/io"] = "formalisms",
	["world/trace"] = "formalisms",
	["gameplay/tactics"] = "formalisms",
	["gameplay/rounds"] = "formalisms",
	["gameplay/rounds/state"] = "formalisms",
	-- teams is a label here, not a classification. There is no file-level
	-- cycle (rounds -> teams -> rounds/state); the categories are ranked
	-- whole, and rounds reads team vocabulary and one TF2 team rule,
	-- Teams.ScrambleDue, so teams sits a rank below gameplay types until the
	-- CS:S split separates team identity from TF2's team rules
	-- (docs/research/foundation-admission-rule.md, Amendment 2).
	["gameplay/teams"] = "formalisms",
	["npc/nextbot"] = "formalisms",
	["npc/actor"] = "formalisms",
	["npc/combatant"] = "formalisms",
	["system/events"] = "formalisms",
	["system/realms"] = "formalisms",
	["system/idle"] = "formalisms",
	["system/spawn_manager"] = "formalisms",
	["system/play_mode"] = "formalisms",
	["system/match"] = "formalisms",
	["system/permissions"] = "formalisms",
	["system/local_player"] = "formalisms",
	["system/local_player"] = "formalisms",
	["system/names"] = "formalisms",
	["system/personalities"] = "formalisms",

	["gameplay/players"] = "gameplay",
	["gameplay/kill_icons"] = "gameplay",
	["gameplay/kill_credit"] = "gameplay",
	["gameplay/player_analytics"] = "gameplay",
	["gameplay/respawn_modifiers"] = "gameplay",
	["gameplay/spawn"] = "gameplay",
	["gameplay/economy"] = "gameplay",
	["gameplay/arrivals"] = "gameplay",
	["gameplay/reports"] = "gameplay",
	["gameplay/vote"] = "gameplay",
	["gameplay/handicap"] = "gameplay",
	["gameplay/capabilities"] = "gameplay",
	["gameplay/movement"] = "gameplay",
	["gameplay/standing"] = "gameplay",
	["gameplay/buildings"] = "gameplay",
	["gameplay/wheel"] = "gameplay",
	["gameplay/fortune"] = "gameplay",
	["gameplay/class_roster"] = "gameplay",
	["gameplay/loadout"] = "gameplay",
	["gameplay/combat/weapon_mimic"] = "gameplay",
	["gameplay/combat/weapon_slot_filter"] = "gameplay",
	["gameplay/combat/fixed_spread"] = "gameplay",
	["gameplay/combat/combat_text"] = "gameplay",
	["gameplay/combat/hit_sound"] = "gameplay",
	["gameplay/combat/weapon_balance"] = "gameplay",
	["gameplay/combat/bullet_steps"] = "gameplay",
	["gameplay/combat/crit_effects"] = "gameplay",
	["gameplay/combat/impact"] = "gameplay",
	["gameplay/projectile"] = "gameplay",
	["gameplay/projectile/rocket"] = "gameplay",
	["gameplay/projectile/grenade"] = "gameplay",
	["gameplay/projectile/pipe"] = "gameplay",
	["gameplay/projectile/jar"] = "gameplay",
	["gameplay/capture"] = "gameplay",
	["gameplay/capture/area"] = "gameplay",
	["gameplay/capture/master"] = "gameplay",
	["gameplay/capture/point_timer"] = "gameplay",
	["gameplay/rounds/timer"] = "gameplay",
	["gameplay/rounds/limits"] = "gameplay",
	["npc/targeting"] = "gameplay"
}

-- nextsoldier/'s modules: NextSoldier, the soldier itself, in its collections
-- (world, body, locomotion, senses, behavior), a subsystem of its own beside
-- the gamemode that runs without the war's tactics engine.
local NEXTSOLDIER =
{
	["host"]                        = "nextsoldier",
	["body/gestures"]               = "nextsoldier",
	["body/responserules"]          = "nextsoldier",
	["body/weapons"]                = "nextsoldier",
	["locomotion/path_walker"]      = "nextsoldier",
	["locomotion/path_ground"]      = "nextsoldier",
	["locomotion/path_scatter"]     = "nextsoldier",
	["locomotion/path_tfbot"]       = "nextsoldier",
	["locomotion/path_hl2"]         = "nextsoldier",
	["behavior"]                    = "nextsoldier",
	["behavior/ctfbot"]             = "nextsoldier",
	["behavior/group_identity"]     = "nextsoldier",
	["behavior/gib_behaviors"]      = "nextsoldier",
	["behavior/pace"]               = "nextsoldier",
	["behavior/danger"]             = "nextsoldier",
	["squad/orders"]                = "nextsoldier",
	["squad/comms/radio"]           = "nextsoldier",
	["squad/interactions/director"] = "nextsoldier",
	["squad/interactions/command"]  = "nextsoldier",
	["squad/behaviors/legs"]        = "nextsoldier",
	["squad/behaviors/assault"]     = "nextsoldier",
	["squad/behaviors/ambush"]      = "nextsoldier",
	["squad/behaviors/occupy"]      = "nextsoldier",
	["squad/behaviors/fortify"]     = "nextsoldier",
	["squad/behaviors/snipe"]       = "nextsoldier",
	["squad/behaviors/member"]      = "nextsoldier",
	["squad/overlay"]               = "nextsoldier",
	["squad/sv_overlay"]            = "nextsoldier",
	["squad/cl_overlay"]            = "nextsoldier"
}

-- The bot player classes in the addon's nextbots/ (nextbot2.player.LoadFolders): NextBot2's own,
-- reading nothing above it, and player_nextsoldier, NextSoldier's soldier as a bot player, on NextBot2
-- and NextSoldier.
local NEXTBOTS =
{
	["base_nextbot_player"]           = "nextbot2",
	["player_walker/init"]            = "nextbot2",
	["player_nextsoldier/init"]       = "nextsoldier",
	["player_nextsoldier/sv_port"]    = "nextsoldier",
	["player_nextsoldier/sv_walk"]    = "nextsoldier",
	["player_nextsoldier/sv_legs"]    = "nextsoldier",
	["player_nextsoldier/sv_threats"] = "nextsoldier"
}

-- nextbot2/'s modules: NextBot2, the NextBot base NextSoldier stands on
-- (base_nextbot2's library), which reads nothing of NextSoldier, so a plain
-- NextBot2 runs without it (addons/nextsoldier/docs/nextbot2-split-plan.md).
local NEXTBOT2 =
{
	["host"]                      = "nextbot2",
	["contract"]                  = "nextbot2",
	["world"]                     = "nextbot2",
	["world/doors"]               = "nextbot2",
	["world/portal"]              = "nextbot2",
	["world/navmesh_port"]        = "nextbot2",
	["world/travel"]              = "nextbot2",
	["player"]                    = "nextbot2",
	["player/commands"]           = "nextbot2",
	["player/vinputcmd"]          = "nextbot2",
	["player/components"]         = "nextbot2",
	["npc"]                       = "nextbot2",
	["body/acts"]                 = "nextbot2",
	["body/attention"]            = "nextbot2",
	["body/gaze"]                 = "nextbot2",
	["body/area_exposure"]        = "nextbot2",
	["body/noise"]                = "nextbot2",
	["body/player_body"]          = "nextbot2",
	["body/melee_interval"]       = "nextbot2",
	["body/sentences"]            = "nextbot2",
	["body/watching"]             = "nextbot2",
	["vision"]                    = "nextbot2",
	["behavior"]                  = "nextbot2",
	["behavior/action"]           = "nextbot2",
	["behavior/battery"]          = "nextbot2",
	["behavior/intention"]        = "nextbot2",
	["components"]                = "nextbot2",
	["components/standins"]       = "nextbot2",
	["debug/cl"]                  = "nextbot2",
	["debug/cl_menu"]             = "nextbot2",
	["debug/model"]               = "nextbot2",
	["debug/route_record"]        = "nextbot2",
	["debug/subjects"]            = "nextbot2",
	["debug/sv"]                  = "nextbot2",
	["debug/sv_trace"]            = "nextbot2",
	["debug/trace"]               = "nextbot2",
	["debug/sh_wire"]             = "nextbot2",
	["debug/sv_wire"]             = "nextbot2",
	["debug/cl_wire"]             = "nextbot2",
	["debug/sh_commands"]         = "nextbot2",
	["debug/sv_commands"]         = "nextbot2",
	["debug/cl_commands"]         = "nextbot2",
	["extensions/nav_area"]       = "nextbot2",
	["extensions/nav_ladder"]     = "nextbot2",
	["extensions/navmesh"]        = "nextbot2",
	["extensions/path"]           = "nextbot2",
	["extensions/pursuit"]        = "nextbot2",
	["locomotion/clearance"]      = "nextbot2",
	["locomotion/straight_walk"]  = "nextbot2",
	["locomotion/flight"]         = "nextbot2",
	["locomotion/retreat_search"] = "nextbot2",
	["locomotion/move"]           = "nextbot2"
}

-- navgenplus/'s modules: NavGen+, the nav mesh's generation improved, its own addon on
-- foundation alone, beside NextBot2: neither reads the other (addons/navgenplus).
local NAVGENPLUS =
{
	["host"]          = "navgenplus",
	["convars"]       = "navgenplus",
	["gaps"]          = "navgenplus",
	["stairs"]        = "navgenplus",
	["clearance"]     = "navgenplus",
	["cells"]         = "navgenplus",
	["obstruction"]   = "navgenplus",
	["corners"]       = "navgenplus",
	["notches"]       = "navgenplus",
	["holes"]         = "navgenplus",
	["merge"]         = "navgenplus",
	["mesh/walker"]   = "navgenplus",
	["mesh/links"]    = "navgenplus",
	["mesh/ladders"]  = "navgenplus",
	["mesh/ramps"]    = "navgenplus",
	["mesh/smooth"]   = "navgenplus",
	["mesh/generate"] = "navgenplus",
	["mesh"]          = "navgenplus",
	["sh_commands"]   = "navgenplus",
	["commands"]      = "navgenplus",
	["cl_commands"]   = "navgenplus"
}

-- wartactics/'s modules: the AI war's tactics engine, the strategy its
-- soldiers are organised by (fire teams, squads, lanes, posts, the
-- scenarios), on NextSoldier and never under it.
local WARTACTICS =
{
	["fireteam"] = "wartactics",
	["scenarios"] = "wartactics",
	["monitors"] = "wartactics",
	["scenario"] = "wartactics",
	["bridge"] = "bridge",
	["squad"] = "wartactics",
	["mission"] = "wartactics",
	["rooms"] = "wartactics",
	["intel"] = "wartactics",
	["incursion"] = "wartactics",
	["classes"] = "wartactics",
	["ambush"] = "wartactics",
	["overwatch"] = "wartactics",
	["room_hints"] = "wartactics",
	["lanes"] = "wartactics",
	["explore"] = "wartactics",
	["hunt"] = "wartactics",
	["posts"] = "wartactics",
	["sniper_spots"] = "wartactics",
	["zone"] = "wartactics",
	["tuning"] = "wartactics",
	["bot_quota"] = "wartactics",
	["hazards"] = "wartactics"
}

-- The modules still to move, and where each goes: none. A module bound out
-- of foundation is listed here, with its destination, until it moves.
local PENDING = {}

-- Edges that break the order today.
-- None today; a future inversion needs an entry here, and a reason.
local KNOWN_INVERSIONS = {}

-- A namespace's index (sh_index.lua and its realm's) publishes modules and
-- is not one (tests/foundation_index_test.lua).
local INDEX = "_index%.lua$"

-- A games tree's init (sh_init.lua) publishes modules and is not one.
local INIT = "_init%.lua$"
-- The gamemode's global libraries (includes/modules/<name>.lua, each a named module included by
-- a line of the gamemode's root: battle_brawlers) are no games modules and are ranked in no tree. A
-- library is held to foundation instead: it uses nothing but structures and formalisms.
local LIBRARIES = T.ROOT .. "includes/modules/"
local API_EXTENSIONS = { list = true, world = true }

-- The trees: where each lives, the dotted prefix of its module names, and
-- its categories.
local TREES =
{
	{ dir = FOUNDATION, prefix = FOUNDATION_PREFIX, category = CATEGORY, pending = PENDING },
	{ dir = T.ROOT .. "includes/", prefix = "^games%.", category = GAMES, pending = {} },
	{ dir = T.File ("nextbot2/"), prefix = "^nextbot2%.", category = NEXTBOT2, pending = {} },
	{ dir = T.File ("nextbots/"), prefix = "^nextbots%.", category = NEXTBOTS, pending = {} },
	{ dir = T.File ("navgenplus/"), prefix = "^navgenplus%.", category = NAVGENPLUS, pending = {} },
	{ dir = T.File ("nextsoldier/"), prefix = "^nextsoldier%.", category = NEXTSOLDIER, pending = {} },
	{ dir = T.File ("wartactics/"), prefix = "^wartactics%.", category = WARTACTICS, pending = {} }
}

local function Modules (tree)
	local list = assert (io.popen ("find " .. tree.dir .. " -name '*.lua'"))
	local modules = {}
	for path in list:lines () do
		if not path:match (INDEX) and not path:match (INIT) then
			local module = path:sub (#tree.dir + 1, -#".lua" - 1)
			if tree.prefix == "^games%." then
				-- a namespace's module: a folder its index (sh_init.lua) publishes, not a library's
				local namespace = path:sub (#tree.dir + 1):match ("^(.-)/[^/]+%.lua$")
				local indexed = namespace and io.open (tree.dir .. namespace:match ("^[^/]+") .. "/sh_init.lua")
					or namespace and namespace:match ("^extensions/") and io.open (tree.dir .. namespace:match ("^extensions/[^/]+") .. "/sh_init.lua")
				if indexed then indexed:close () end
				module = module:gsub ("^extensions/", "")
				if indexed and module:find ("/", 1, true) and path:sub (1, #LIBRARIES) ~= LIBRARIES then modules [module] = true end
			else
				modules [module] = true
			end
		end
	end
	list:close ()
	return modules
end

local function Exists (tree, module)
	local namespace = module:match ("^([%w_]+)/")
	local directory = tree.prefix == "^games%." and API_EXTENSIONS [namespace] and "extensions/" or ""
	local file = io.open (tree.dir .. directory .. module .. ".lua")
	if file then file:close () end
	return file ~= nil
end

-- The modules a module uses: by require, or by reading its global.
local function Requires (tree, module)
	local namespace = module:match ("^([%w_]+)/")
	local directory = tree.prefix == "^games%." and API_EXTENSIONS [namespace] and "extensions/" or ""
	local file = assert (io.open (tree.dir .. directory .. module .. ".lua"))
	local text = file:read ("*a")
	file:close ()
	return T.Uses (text)
end

-- A required name's tree and its module there, or nil for no tree's.
local function Place (name)
	for _, tree in ipairs (TREES) do
		if name:match (tree.prefix) then
			return tree, (name:gsub (tree.prefix, ""):gsub ("%.", "/"))
		end
	end
end

T.test ("every module is categorised or pending a move, and every entry exists", function ()
	for _, tree in ipairs (TREES) do
		for module in pairs (Modules (tree)) do
			local places = (tree.category [module] and 1 or 0) + (tree.pending [module] and 1 or 0)
			T.eq (places, 1, tree.dir .. module .. " is in exactly one of its categories and PENDING")
		end
		for module, category in pairs (tree.category) do
			T.eq (Exists (tree, module),  true, tree.dir .. module .. " exists")
			T.eq (RANK [category] ~= nil, true, module .. "'s category " .. category .. " is ranked")
		end
		for module in pairs (tree.pending) do
			T.eq (Exists (tree, module), true, "PENDING entry " .. module .. " exists")
		end
	end
end)

T.test ("a gamemode library uses foundation's structures and formalisms alone", function ()
	local list = assert (io.popen ("find " .. LIBRARIES .. " -name '*.lua' | sort"))
	local count = 0
	for path in list:lines () do
		count = count + 1
		local file = assert (io.open (path))
		local text = file:read ("*a")
		file:close ()
		for _, name in ipairs (T.Uses (text)) do
			local tree, module = Place (name)
			local category = tree and tree.dir == FOUNDATION and tree.category [module]
			T.eq (category == "structures" or category == "formalisms", true, path .. " uses " .. name)
		end
	end
	list:close ()
	T.eq (count > 0, true, "the libraries were found")
end)

T.test ("foundation, games, nextsoldier and wartactics require nothing from the libraries or ws", function ()
	for _, tree in ipairs (TREES) do
		for module in pairs (Modules (tree)) do
			for _, name in ipairs (Requires (tree, module)) do
				for _, prefix in ipairs (OUTSIDE_PREFIXES) do
					T.eq (name:match (prefix), nil, tree.dir .. module .. " requires " .. name)
				end
			end
		end
	end
end)

-- NextSoldier and the tactics engine are siblings, on what is below them and
-- reading nothing of each other; only the bridge knows both.
T.test ("nextsoldier and wartactics read nothing of each other, nor nextbot2 and navgenplus", function ()
	local APART =
	{
		nextsoldier = { "^wartactics%.", "^navgenplus%." },
		wartactics = { "^nextsoldier%.", "^nextbot2%." },
		nextbot2 = { "^navgenplus%." },
		navgenplus = { "^nextbot2%.", "^nextsoldier%.", "^wartactics%." }
	}
	for _, tree in ipairs (TREES) do
		for module, category in pairs (tree.category) do
			for _, other in ipairs (APART [category] or {}) do
				for _, name in ipairs (Requires (tree, module)) do
					T.eq (name:match (other), nil, module .. " (" .. category .. ") reads " .. name)
				end
			end
		end
	end
end)

T.test ("a categorised module requires only categorised modules at its rank or below", function ()
	for _, tree in ipairs (TREES) do
		for module, category in pairs (tree.category) do
			local allowed = KNOWN_INVERSIONS [module] or {}
			for _, name in ipairs (Requires (tree, module)) do
				local required, path = Place (name)
				if required then
					local rank = RANK [required.category [path]]
					local ordered = rank ~= nil and rank <= RANK [category]
					T.eq (ordered or allowed [path] == true, true,
						module .. " (" .. category .. ") requires " .. name
							.. " (" .. tostring (required.category [path] or required.pending [path]) .. ")")
				end
			end
		end
	end
end)

-- Path pricing that names the game is not foundation's (the operator's rule: what is not pure
-- arithmetic or general modelling moves out): the strategies and their walker are NextSoldier's
-- (nextsoldier.locomotion), and the search here is priced through a seam that names none of them.
T.test ("foundation names no path strategy, walker rule or spawn room", function ()
	local EVERYWHERE = { "path[%._]tfbot", "ctfbotpathcost", "czombiepathcost", "spawn_?room", "spawn room", "no_room",
		"lane_?penalty", "path[%._]hl2", "hl2path", "path_walker", "attribute_?rule" }
	-- the search's own tree names no engine's body or mesh flags either
	local SEARCH = { "hl2", "nav_mesh_", "nextsoldier" }
	local pipe = assert (io.popen ("find addons/foundation/lua addons/foundation/native/src -name '*.lua' -o -name '*.rs'"))
	local count = 0
	for path in pipe:lines () do
		count = count + 1
		local file = assert (io.open (path))
		local source = file:read ("*a"):lower ()
		file:close ()
		for _, name in ipairs (EVERYWHERE) do T.eq (source:find (name), nil, path .. " names " .. name) end
		if path:find ("meshsearch", 1, true) then
			for _, name in ipairs (SEARCH) do T.eq (source:find (name), nil, path .. " names " .. name) end
		end
	end
	pipe:close ()
	T.eq (count > 50, true, "foundation's sources were read")
end)

T.finish ()
