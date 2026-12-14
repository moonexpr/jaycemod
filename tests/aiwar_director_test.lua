-- The war director: the AI war's orchestrator, one object a map, reached through the global
-- library war_director (Wetsands' includes/modules/war_director.lua). It issues directives; each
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

-- Where .npc is another thing's word: the Npc the npc feature binds to an entity of its own
-- (features/npc's self.npcs:Bind, kept as the entity's self.npc), which the halloween bosses and
-- their tests read. A soldier's entry has no such field.
local NPC_FEATURE_FILES =
{
	WETSANDS .. "gamemode/features/npc/",
	WETSANDS .. "gamemode/features/haunting/",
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

local LIBRARY = WETSANDS .. "gamemode/includes/modules/war_director.lua"
local PUBLIC = { "FIELDS", "FindDirector", "IsRunning", "LoadDirector", "METHODS", "PORT", "RegisterDirector" }
local METHODS =
{
	"AddGadget", "AnnounceLine", "AnnounceStance", "CallMedicLine", "CountGadgets", "DischargeSoldier",
	"EjectFromCart", "EnlistBot", "Enlistment", "FindCart", "FindSeats", "FindSetupZone", "IsKitReachable",
	"IsPaused", "IsSoldier", "MeasureReadyDistance", "PlayGesture", "ReportFallen", "TeamOf"
}
local FIELDS = { "carts", "doors", "plans", "war" }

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

-- The feature loader, refusing: what loads nothing must not ask it.
local function WithoutLoader (fn)
	local before = rawget (_G, "WS")
	WS = { Feature = function (name) error ("the feature loader was asked for " .. tostring (name)) end }
	local ok, err = pcall (fn)
	WS = before
	if not ok then error (err, 0) end
end

T.test ("war_director is the library's table, with the port and four functions as its public names", function ()
	local library = T.WarDirector ()
	T.eq (library, package.loaded.war_director, "the module war_director")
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
	local library = T.WarDirector ()
	WithoutLoader (function ()
		T.eq (library.FindDirector (), nil,   "no director")
		T.eq (library.IsRunning (),    false, "no war")
	end)
end)

T.test ("a director is held to the port whole, taken twice, and a second one is refused", function ()
	local library = T.WarDirector ()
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
	local library = T.WarDirector ()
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
	local library = T.WarDirector ()
	local director = FakeDirector ()
	library.RegisterDirector (director)
	local stale = library.FindDirector
	dofile (LIBRARY)
	T.eq (war_director,                  library,  "the same table")
	T.eq (library.FindDirector ~= stale, true,     "its functions made again")
	T.eq (library.FindDirector (),       director, "the director kept")
	library.RegisterDirector (director)
	T.eq (ErrorOf (library.RegisterDirector, FakeDirector ()) ~= nil, true, "and a second still refused")
end)

T.test ("the server includes the library by a line of its own, and no file sends it to clients by name", function ()
	local init = Read (WETSANDS .. "gamemode/init.lua")
	local _, lines = init:gsub ('\nInclude %("includes/modules/war_director%.lua"%)', "")
	T.eq (lines, 1, "one Include line in init.lua")
	local senders = Readers (LuaFiles ({ WETSANDS, "addons/sandcastle/gamemodes/sandcastle/" }),
		{ "(AddCSLuaFile%s*%([^)]*war_director[^)]*%))" })
	T.eq (table.concat (senders, "\n"), "", "AddCSLuaFile of it")
	for _, root in ipairs ({ "shared.lua", "cl_init.lua" }) do
		T.eq (Read (WETSANDS .. "gamemode/" .. root):find ("war_director", 1, true), nil, root .. " names it")
	end
	local suites = dofile (".workbench/bin/check/suites.lua").New (dofile ("tests/suites.lua"), { "aiwar_director" })
	T.eq (table.concat (suites:Changed ({ LIBRARY }), " "), "war", "the suites' group for it")
end)

T.finish ()
