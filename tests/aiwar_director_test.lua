-- The war director: the AI war's orchestrator, one object a map, reached through the global
-- library battle_brawlers (Wetsands' includes/modules/battle_brawlers.lua). It issues directives; each
-- soldier runs its directed intention (its entry's intention), and asks and tells the director
-- through the port the library defines.
local T = dofile ("tests/harness.lua")

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local WORKBENCH = "addons/sandcastle_dev/"
local SELF = "tests/aiwar_director_test.lua"

-- The lines a shell command prints.
local function Lines (command)
	local pipe = assert (io.popen (command))
	local lines = {}
	for line in pipe:lines () do lines [#lines + 1] = line end
	pipe:close ()
	return lines
end

local function Read (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- Every Lua file under the roots, but this one.
local function LuaFiles (roots)
	local files = {}
	for _, root in ipairs (roots) do
		for _, path in ipairs (Lines ("find " .. root .. " -name '*.lua' -type f | sort")) do
			if path ~= SELF then files [#files + 1] = path end
		end
	end
	return files
end

-- Whether a path is one of those left out: a folder (ending in /) or a file.
local function IsLeftOut (path, leftOut)
	for _, prefix in ipairs (leftOut) do
		if path:sub (1, #prefix) == prefix then return true end
	end
	return false
end

-- The files that read a pattern, as "path: what it found".
local function Readers (files, patterns, leftOut)
	local found = {}
	for _, path in ipairs (files) do
		if not IsLeftOut (path, leftOut or {}) then
			local text = Read (path)
			for _, pattern in ipairs (patterns) do
				local hit = text:match (pattern)
				if hit then found [#found + 1] = path .. ": " .. hit end
			end
		end
	end
	return found
end

-- Where .npc is another thing's word: the Npc the npc_manager library binds to an entity of its own
-- (includes/npc_manager's self.npcs:Bind, kept as the entity's self.npc), which the halloween bosses and
-- their tests read. A soldier's entry has no such field.
local NPC_FEATURE_FILES =
{
	WETSANDS .. "gamemode/includes/npc_manager/",
	WETSANDS .. "gamemode/includes/haunting/",
	WETSANDS .. "entities/entities/base_nextsoldier_npc.lua",
	WETSANDS .. "entities/entities/merasmus.lua",
	"tests/eyeball_boss_test.lua",
	"tests/halloween_boss_test.lua",
	"tests/headless_hatman_test.lua",
	"tests/merasmus_test.lua"
}
-- Where .controller is another thing's field: a fixture's own name for the rounds controller.
local OTHER_CONTROLLER_FILES = { "tests/rounds_controller_load_test.lua" }

T.test ("the retired words are gone: an entry's npc, warOrders, a port's controller", function ()
	local files = LuaFiles ({ WETSANDS, WORKBENCH, "tests" })
	local entryNpc = Readers (files, { "(entry%.npc)%f[%W]", "(enlisted%.npc)%f[%W]", "(%)%.npc)%f[%W]" })
	T.eq (table.concat (entryNpc, "\n"), "", "an entry's intention is entry.intention")
	local told = Readers (files, { "(%.npc:Event)", "(%.npc:Query)", "(%.npc:Stack)" }, NPC_FEATURE_FILES)
	T.eq (table.concat (told, "\n"), "", "a directed intention is told and asked as .intention")
	T.eq (table.concat (Readers (files, { "(warOrders)" }), "\n"), "", "the NPC's bridge is ENT.directedIntention")
	local fields = { "(self%.controller)%f[%W]", "(soldier%.controller)%f[%W]", "(port%.controller)%f[%W]" }
	local ports = Readers (files, fields, OTHER_CONTROLLER_FILES)
	T.eq (table.concat (ports, "\n"), "", "a port holds the director as its director field")
end)

T.test ("a soldier's tree is made under the kind WarDirectives", function ()
	T.eq (T.require ("entities.soldier.intention").KIND, "WarDirectives")
end)

-------------------------------------------------------------------------------
-- The library

local LIBRARY = WETSANDS .. "gamemode/includes/modules/battle_brawlers.lua"
local PUBLIC = { "FIELDS", "FindDirector", "IsRunning", "LoadDirector", "METHODS", "PORT", "RegisterDirector", "Tick" }
local METHODS =
{
	"AddGadget", "AnnounceLine", "AnnounceStance", "CallMedicLine", "CountGadgets", "DischargeSoldier",
	"EjectFromCart", "EnlistBot", "Enlistment", "FindCart", "FindSeats", "FindSetupZone", "IsKitReachable",
	"IsPaused", "IsSoldier", "MeasureReadyDistance", "PlayGesture", "ReportFallen", "TeamOf"
}
local FIELDS = { "behaviors", "carts", "doors", "plans", "war" }

-- A table with every method of the port, each doing nothing.
local function FakeDirector ()
	local director = {}
	for _, name in ipairs (METHODS) do director [name] = function () end end
	return director
end

local function ErrorOf (fn, ...)
	local ok, err = pcall (fn, ...)
	return not ok and tostring (err) or nil
end

-- The war's root, refusing to run: what loads nothing must not compile it.
local function WithoutLoader (fn)
	local before, compile = rawget (_G, "WS"), rawget (_G, "CompileFile")
	WS = { LoaderFile = function (path) error ("the root was looked for: " .. tostring (path)) end }
	CompileFile = function (path) error ("the root was compiled: " .. tostring (path)) end
	local ok, err = pcall (fn)
	WS, CompileFile = before, compile
	if not ok then error (err, 0) end
end

T.test ("battle_brawlers is the library's table, with the port and five functions as its public names", function ()
	local library = T.BattleBrawlers ()
	T.eq (library, package.loaded.battle_brawlers, "the module battle_brawlers")
	local names = {}
	for key in pairs (library) do
		if type (key) == "string" and key:find ("^%u") then names [#names + 1] = key end
	end
	table.sort (names)
	T.eq (table.concat (names, " "), table.concat (PUBLIC, " "), "its public names")
	T.eq (table.concat (library.METHODS, " "), table.concat (METHODS, " "), "what a soldier asks and tells, sorted")
	T.eq (table.concat (library.FIELDS, " "), table.concat (FIELDS, " "), "the director's objects a soldier reads, sorted")
	T.eq (core.port.Is (library.PORT), true, "PORT is a port")
	T.eq (library.PORT:Name (), "WarDirector", "its name")
	T.eq (table.concat (library.PORT:Methods (), " "), table.concat (METHODS, " "), "of those methods")
end)

T.test ("before anything registers there is no director and no war, and asking loads nothing", function ()
	local library = T.BattleBrawlers ()
	WithoutLoader (function ()
		T.eq (library.FindDirector (), nil,   "no director")
		T.eq (library.IsRunning (),    false, "no war")
	end)
end)

T.test ("a director is held to the port whole, taken twice, and a second one is refused", function ()
	local library = T.BattleBrawlers ()
	local lacking = FakeDirector ()
	lacking.IsKitReachable, lacking.ReportFallen = nil, nil
	local refusal = ErrorOf (library.RegisterDirector, lacking)
	T.eq (refusal ~= nil,                                  true, "one lacking a method is refused")
	T.eq (refusal:find ("IsKitReachable", 1, true) ~= nil, true, refusal)
	T.eq (refusal:find ("ReportFallen", 1, true) ~= nil,   true, refusal)
	T.eq (library.FindDirector (),                         nil,  "and not kept")

	local director = FakeDirector ()
	library.RegisterDirector (director)
	T.eq (library.FindDirector (), director, "the director")
	library.RegisterDirector (director)
	T.eq (library.FindDirector (), director, "the same table again is nothing")
	local second = ErrorOf (library.RegisterDirector, FakeDirector ())
	T.eq (second ~= nil,                              true,     "another table is refused")
	T.eq (second:find ("registered", 1, true) ~= nil, true,     second)
	T.eq (library.FindDirector (),                    director, "the first is still the director")
end)

T.test ("a war is running while the registered director has one", function ()
	local library = T.BattleBrawlers ()
	local director = FakeDirector ()
	library.RegisterDirector (director)
	WithoutLoader (function ()
		T.eq (library.IsRunning (), false, "registered, no war")
		director.war = {}
		T.eq (library.IsRunning (), true, "its war")
		director.war = nil
		T.eq (library.IsRunning (), false, "the war ended")
	end)
end)

T.test ("the library's file run again keeps the director it was given", function ()
	local library = T.BattleBrawlers ()
	local director = FakeDirector ()
	library.RegisterDirector (director)
	local stale = library.FindDirector
	dofile (LIBRARY)
	T.eq (battle_brawlers,               library,  "the same table")
	T.eq (library.FindDirector ~= stale, true,     "its functions made again")
	T.eq (library.FindDirector (),       director, "the director kept")
	library.RegisterDirector (director)
	T.eq (ErrorOf (library.RegisterDirector, FakeDirector ()) ~= nil, true, "and a second still refused")
end)

T.test ("the server includes the library by a line of its own, and no file sends it to clients by name", function ()
	local init = Read (WETSANDS .. "gamemode/init.lua")
	local _, lines = init:gsub ('\nInclude %("includes/modules/battle_brawlers%.lua"%)', "")
	T.eq (lines, 1, "one Include line in init.lua")
	local senders = Readers (LuaFiles ({ WETSANDS, "addons/sandcastle/gamemodes/sandcastle/" }),
		{ "(AddCSLuaFile%s*%([^)]*battle_brawlers[^)]*%))" })
	T.eq (table.concat (senders, "\n"), "", "AddCSLuaFile of it")
	for _, root in ipairs ({ "shared.lua", "cl_init.lua" }) do
		T.eq (Read (WETSANDS .. "gamemode/" .. root):find ("battle_brawlers", 1, true), nil, root .. " names it")
	end
	local suites = dofile (".workbench/bin/check/suites.lua").New (dofile ("tests/suites.lua"), { "aiwar_director" })
	T.eq (table.concat (suites:Changed ({ LIBRARY }), " "), "war", "the suites' group for it")
end)

-------------------------------------------------------------------------------
-- The soldier's side: the trait, both bodies and the behaviours' folder

local TRAIT = "wetsands/gamemode/includes/trait_soldier.lua"
local AIWAR = WETSANDS .. "gamemode/battle_brawlers/"
-- A body's facts about the map, the trait's: a point as a table and back, doors, the pair that no
-- longer collides, a point dropped onto the floor, and the walk sweep's box.
local MAP_HELPERS =
{
	"Point", "ToVector", "IsDoor", "DoorOpenable", "PassThrough", "OnFloor", "WALK_MINS", "WALK_MAXS", "WALK_LIFT",
	"WALK_MAX_RISE"
}
local function SoldierFiles ()
	local entities = WETSANDS .. "entities/"
	local roots =
	{
		entities .. "entities/npc_nextsoldier", entities .. "nextbots/player_beachbot", entities .. "soldier"
	}
	local files = LuaFiles (roots)
	files [#files + 1] = WETSANDS .. "gamemode/includes/trait_soldier.lua"
	return files
end

-- A file's code, its comments left out.
local function Code (path)
	return (Read (path):gsub ("%-%-[^\n]*", ""))
end

T.test ("the map's helpers are the trait's, and the war's reading of the map hands on the same ones", function ()
	local traits = {}
	local env = setmetatable (
		{
			WS = { require = T.require, TEAM_RED = 2, TEAM_BLUE = 3 },
			Vector = function (x, y, z) return { x = x, y = y, z = z } end
		}, { __index = _G })
	env.include = function (path)
		local returned = setfenv (assert (loadfile (T.File (path))), env) ()
		if path == TRAIT then traits [#traits + 1] = returned end
		return returned
	end
	local Map = setfenv (assert (loadfile (AIWAR .. "sv_map.lua")), env) ({})
	T.eq (#traits, 1, "sv_map.lua includes the trait")
	for _, name in ipairs (MAP_HELPERS) do
		T.eq (traits [1] [name] ~= nil,                 true, "the trait exports " .. name)
		T.eq (rawequal (Map [name], traits [1] [name]), true, "Map." .. name .. " is the trait's")
	end
	local point = traits [1].Point ({ x = 1, y = 2, z = 3 })
	T.eq (point.x + point.y + point.z,   6, "a point as a table")
	T.eq (traits [1].ToVector (point).z, 3, "and back")
end)

T.test ("the soldier's side reads none of the war's reading of the map", function ()
	local readers = {}
	for _, path in ipairs (SoldierFiles ()) do
		local hit = Code (path):match ("[%w_%)]%s*%.%s*Map%f[%W]")
		if hit then readers [#readers + 1] = path end
	end
	T.eq (table.concat (readers, "\n"), "", "a Map read off the director")
	-- nor handed it: the bot's port was the war's parts once, each given its Map as an argument
	for _, path in ipairs (SoldierFiles ()) do
		T.eq (Code (path):match ("%f[%w_]Map%s*%.%s*[%w_]+"), nil, path .. " reads a Map")
	end
end)

T.test ("the port is closed: the soldier's side reads the director by the port's names alone", function ()
	local library = T.BattleBrawlers ()
	local known = {}
	for _, name in ipairs (library.METHODS) do known [name] = true end
	for _, name in ipairs (library.FIELDS) do known [name] = true end
	local files = SoldierFiles ()
	local count = 0
	for _, path in ipairs (files) do
		for name in Code (path):gmatch ("%f[%w_]director%s*[.:]%s*([%w_]+)") do
			count = count + 1
			T.eq (known [name], true, path .. " reads director." .. name)
		end
	end
	T.eq (count > 20, true, "the reads were found")
end)

T.test ("the director is loaded by running the unit's root once, by the library alone", function ()
	local library = T.BattleBrawlers ()
	local director, compiled = FakeDirector (), {}
	local before, compile = rawget (_G, "WS"), rawget (_G, "CompileFile")
	WS = { LoaderFile = function (path) return "wetsands/gamemode/" .. path end }
	CompileFile = function (path)
		compiled [#compiled + 1] = path
		return function () library.RegisterDirector (director) end
	end
	local ok, loaded = pcall (library.LoadDirector)
	local again = ok and library.LoadDirector ()
	WS, CompileFile = before, compile
	T.eq (ok,                           true,                                       tostring (loaded))
	T.eq (loaded,                       director,                                   "what the root registered")
	T.eq (again,                        director,                                   "asked again, the same")
	T.eq (table.concat (compiled, " "), "wetsands/gamemode/battle_brawlers/sv.lua", "the root compiled once")
end)

T.test ("a root that fails is not run again on this map", function ()
	local library = T.BattleBrawlers ()
	local runs = 0
	local before, compile = rawget (_G, "WS"), rawget (_G, "CompileFile")
	WS = { LoaderFile = function (path) return path end }
	CompileFile = function ()
		return function ()
			runs = runs + 1
			error ("broken part", 0)
		end
	end
	local first = ErrorOf (library.LoadDirector)
	local second = ErrorOf (library.LoadDirector)
	WS, CompileFile = before, compile
	T.eq (first,                                                         "broken part", "the root's error")
	T.eq (second ~= nil and second:find ("broken part", 1, true) ~= nil, true,          "told again, from memory")
	T.eq (runs,                                                          1,             "run once")
end)

T.test ("no file but the library and the war's own names the war's root", function ()
	local files = LuaFiles ({ WETSANDS, WORKBENCH, ".workbench/bin" })
	local own = { AIWAR, LIBRARY, "addons/sandcastle_dev/lua/sandcastle_dev/hotswap.lua", WORKBENCH .. "lua/sandcastle_dev/sv_reload.lua" }
	local patterns = { '("battle_brawlers/sv%.lua")', '(Include%s*%(%s*"battle_brawlers"%s*%))' }
	T.eq (table.concat (Readers (files, patterns, own), "\n"), "", "reached past the library")
end)

T.test ("the soldier's side asks the library only what loads nothing", function ()
	local files = SoldierFiles ()
	T.eq (table.concat (Readers (files, { "(LoadDirector)", '("battle_brawlers/sv%.lua")' }), "\n"), "")
end)

T.test ("every method of the port is one the soldier's side calls", function ()
	local library = T.BattleBrawlers ()
	local called = {}
	local files = SoldierFiles ()
	for _, path in ipairs (files) do
		local code = Code (path)
		for name in code:gmatch ("%f[%w_]director%s*:%s*([%w_]+)") do called [name] = true end
		for name in code:gmatch ("FindDirector%s*%(%)%s*:%s*([%w_]+)") do
			called [name] = true
			T.eq (library.PORT:Methods () ~= nil and called [name], true, path .. " calls " .. name)
		end
	end
	local known = {}
	for _, name in ipairs (library.METHODS) do known [name] = true end
	for name in pairs (called) do T.eq (known [name], true, "the director's " .. name .. " is in the port") end
	for _, name in ipairs (library.METHODS) do T.eq (called [name], true, name .. " is called") end
end)

T.finish ()
