-- foundation's namespace indexes, game's inits, and the loaders running them
-- (foundation's own, foundation/sh_init.lua, then the gamemode's shared_loader.lua):
-- every index and init is named in a loader by hand, runs under
-- LuaJIT, publishes every module of its folder (foundation's at once,
-- game's on first read), and neither loops nor scans
-- (docs/foundation-game-split-plan.md). The test scans; the loader never does.
local T = dofile ("tests/harness.lua")
local Namespace = core.namespace

-- Each tree's index files, and how a module of it is published.
local TREES =
{
	{ root = "foundation", file = "_index.lua", lazy = false },
	{ root = "includes", file = "_init.lua", lazy = true },
	{ root = "wartactics", file = "_init.lua", lazy = true }
}

-- foundation's root folder publishes its modules as plain globals.
local ROOT_FOLDER = "foundation/"

-- The table a folder's index publishes into.
local function NamespaceOf (globals, folder)
	if folder == ROOT_FOLDER then return globals end
	return globals [folder:match ("([%w_]+)/$")]
end

local function ModuleName (folder, key)
	local namespace = folder:match ("^includes/extensions/([%w_]+)/$")
	if not namespace then namespace = folder:match ("^includes/([%w_]+)/$") end
	if namespace then return "games." .. namespace .. "." .. key end
	return folder:gsub ("/", ".") .. key
end

local function Read (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function Lines (command)
	local list = assert (io.popen (command))
	local lines = {}
	for line in list:lines () do lines [#lines + 1] = line end
	list:close ()
	return lines
end

-- A tree's index files on disk, as paths under the gamemode, sorted.
local function IndexFiles (tree)
	local paths = {}
	local base = T.File (tree.root .. "/")
	local command = "find " .. base .. " -name '*" .. tree.file .. "' | sort"
	for _, path in ipairs (Lines (command)) do paths [#paths + 1] = tree.root .. "/" .. path:sub (#base + 1) end
	return paths
end

local function AllIndexFiles ()
	local paths = {}
	for _, tree in ipairs (TREES) do
		for _, path in ipairs (IndexFiles (tree)) do paths [#paths + 1] = path end
	end
	return paths
end

local function LoaderIndexes ()
	return T.Indexes ()
end

-- Globals as GMod's would start: Lua's math, and a list, file and timer
-- library holding a default each.
local function Globals ()
	-- Lua's own math: its functions and numbers, not the namespaces the
	-- harness already published in the real one.
	local math = {}
	for key, value in pairs (_G.math) do
		if type (value) ~= "table" then math [key] = value end
	end
	local globals =
	{
		math = math,
		list = { Get = function () end },
		file = { Read = function () end },
		timer = { Simple = function () end }
	}
	globals._G = globals
	return globals
end

local function RunIndexes (globals)
	local env = Namespace.Environment (globals, T.require)
	for _, path in ipairs (LoaderIndexes ()) do
		local chunk = assert (loadfile (T.File (path)))
		setfenv (chunk, env) ()
	end
end

-- folder (under the gamemode, ending in "/") -> the module keys in it
local function ModulesIn (folder)
	local keys = {}
	for _, file in ipairs (Lines ("ls " .. T.File (folder) .. " | grep '%.lua$'")) do
		local key = file:sub (1, -#".lua" - 1)
		if not key:match ("_index$") and not key:match ("_init$") then keys [#keys + 1] = key end
	end
	return keys
end

local function WithoutComments (text)
	return (text:gsub ("%-%-%[%[.-%]%]", ""):gsub ("%-%-[^\n]*", ""))
end

T.test ("the loader names every index on disk, and only those", function ()
	local onDisk = {}
	for _, path in ipairs (AllIndexFiles ()) do onDisk [path] = true end
	local named = {}
	for _, path in ipairs (LoaderIndexes ()) do
		T.eq (onDisk [path], true, path .. " is on disk")
		T.eq (named [path],  nil,  path .. " is named once")
		named [path] = true
	end
	for path in pairs (onDisk) do T.eq (named [path], true, path .. " is named in a loader") end
end)

T.test ("foundation's indexes publish each module of their folder at once", function ()
	local globals = Globals ()
	RunIndexes (globals)
	for _, path in ipairs (IndexFiles (TREES [1])) do
		local folder = path:match ("^(.-)[%a]+_index%.lua$")
		local ns = NamespaceOf (globals, folder)
		for _, key in ipairs (ModulesIn (folder)) do
			local name = ModuleName (folder, key)
			T.eq (rawget (ns, key), T.require (name), folder .. key .. " is published")
		end
	end
	T.eq (rawget (globals, "transaction"), package.loaded ["foundation.transaction"], "a root module is a plain global")
end)

T.test ("the lazy trees' inits publish each module of their folder, loaded on first read", function ()
	local globals = Globals ()
	RunIndexes (globals)
	T.eq (#IndexFiles (TREES [3]), 1, "wartactics/ has its init")
	for _, tree in ipairs (TREES) do
		if tree.lazy then
			for _, path in ipairs (IndexFiles (tree)) do
				local folder = path:match ("^(.-)[%a]+_init%.lua$")
				local ns = globals [folder:match ("([%w_]+)/$")]
				for _, key in ipairs (ModulesIn (folder)) do
					T.eq (rawget (ns, key), nil, folder .. key .. " is not loaded before it is read")
					local name = ModuleName (folder, key)
					T.eq (ns [key], T.require (name), folder .. key .. " is published")
				end
			end
		end
	end
end)

-- nextsoldier/'s and wartactics/' module names are their globals'
-- (nextbot2.locomotion.leap, wartactics.lanes), so module(...) builds each module's
-- table at its key in the namespace as it loads, before the deferred load
-- keeps it there: the same table.
T.test ("a nextsoldier or wartactics module required by name is the one at its global", function ()
	for _, root in ipairs ({ "nextsoldier", "wartactics" }) do
		for _, key in ipairs (ModulesIn (root .. "/")) do
			local name = root .. "." .. key
			T.eq (T.require (name),        _G [root] [key],       name)
			T.eq (rawget (_G [root], key), package.loaded [name], name .. " is kept")
		end
	end
end)

T.test ("the defaults the indexes extend are kept", function ()
	local globals = Globals ()
	RunIndexes (globals)
	T.eq (globals.math.random,         math.random, "Lua's math.random")
	T.eq (type (globals.list.Get),     "function",  "GMod's list.Get")
	T.eq (type (globals.file.Read),    "function",  "GMod's file.Read")
	T.eq (type (globals.timer.Simple), "function",  "GMod's timer.Simple")
end)

T.test ("running the indexes again, as a reload does, is not refused", function ()
	local globals = Globals ()
	RunIndexes (globals)
	RunIndexes (globals)
	T.eq (globals.list.queue,     package.loaded ["foundation.list.queue"], "list.queue: the Lua twin, as no binary module put one first")
	T.eq (globals.world.snapshot, _G.world.snapshot,                        "world.snapshot")
end)

T.test ("a published foundation module uses only foundation", function ()
	for _, path in ipairs (IndexFiles (TREES [1])) do
		local folder = path:match ("^(.-)[%a]+_index%.lua$")
		for _, key in ipairs (ModulesIn (folder)) do
			for _, name in ipairs (T.Uses (Read (T.File (folder .. key .. ".lua")))) do
				T.eq (name:match ("^foundation%.") ~= nil, true, folder .. key .. " uses " .. name)
			end
		end
	end
end)

-- A published module is read by its global (math.geometry); require is for
-- what has none: a module's own parts, features' and ws/'s modules. Only the
-- loader, the indexes and the test harness (the tests' loader) require a
-- published module by name: the game's code, the tests and the tools read
-- its global, by require, WS.require or T.require alike.
T.test ("no file requires a published module by name", function ()
	local found = {}
	for _, path in ipairs (Lines ("find addons tests .workbench/bin -name '*.lua'")) do
		if not path:match ("_index%.lua$") and not path:match ("_init%.lua$") and not path:match ("shared_loader%.lua$")
			and path ~= "tests/harness.lua" then
			local code = WithoutComments (Read (path))
			for name in code:gmatch ("require%s*%(%s*[\"']([%w_.]+)[\"']") do
				local global = T.Published.global [name]
				if global then found [#found + 1] = path .. ": " .. name .. " (read " .. global .. ")" end
			end
		end
	end
	T.eq (table.concat (found, "\n"), "", "requires of published modules")
end)

-- foundation loads at once, each module reading the globals it uses as it
-- loads: in the loader's order, a module uses only modules published before
-- it (or itself).
T.test ("each foundation module is published after every module it uses", function ()
	local published = {}
	for _, path in ipairs (LoaderIndexes ()) do
		if path:match ("^foundation/") then
			for module in Read (T.File (path)):gmatch ('require%s*%(%s*"([%w_.]+)"%s*%)') do
				for _, used in ipairs (T.Uses (Read (T.File (module:gsub ("%.", "/") .. ".lua")))) do
					if used ~= module and used:match ("^foundation%.") then
						T.eq (published [used], true, module .. " uses " .. used .. " before it is published")
					end
				end
				published [module] = true
			end
		end
	end
end)

T.test ("neither the loader nor an index loops or scans", function ()
	local paths = AllIndexFiles ()
	paths [#paths + 1] = "shared_loader.lua"
	paths [#paths + 1] = T.FOUNDATION_INIT
	for _, path in ipairs (paths) do
		local code = WithoutComments (Read (T.File (path)))
		for _, word in ipairs ({ "for", "while", "repeat", "pairs", "ipairs", "next" }) do
			T.eq (code:find ("%f[%w_]" .. word .. "%f[^%w_]") == nil, true, path .. " has no " .. word)
		end
		T.eq (code:find ("file.Find", 1, true) == nil, true, path .. " has no file.Find")
	end
end)

-- The route search over a mesh was foundation.wetsands.navsearch, foundation's one
-- namespace named for a game; it is graph.meshsearch, and no code names the old one.
local RETIRED_NAMES =
{
	"wetsands%.navsearch",
	"wetsands%.path",
	"foundation[./]wetsands",
	"wetsands::",
	"wetsands_navsearch",
	"src/wetsands",
	"Namespace %(\"wetsands\"%)",
	"FoundationNavPricers"
}

local SOURCE_FILES = "find addons tests .workbench native -type f \\( -name '*.lua' -o -name '*.rs' -o -name '*.py' "
	.. "-o -name '*.toml' -o -name '*.sh' \\) -not -path '*/target/*' -not -path '*/vendor/*' "
	.. "-not -path '*/artifacts/*' -not -path '*/results/*'"

T.test ("no code names the retired wetsands namespace of foundation", function ()
	local found = {}
	for _, path in ipairs (Lines (SOURCE_FILES)) do
		local code = path ~= "tests/foundation_index_test.lua" and Read (path) or ""
		for _, name in ipairs (RETIRED_NAMES) do
			if code:find (name) then found [#found + 1] = path .. ": " .. name end
		end
	end
	T.eq (table.concat (found, "\n"), "", "names of the retired namespace")
end)

-- foundation is arithmetic and general modelling: the values Source's headers name are
-- read by the addon that walks Source's mesh (NextSoldier's native crate), not here.
local SDK_NAMES = { "source::", "source%-sdk", "OUT_DIR", "NAV_MESH_", "TF_NAV_" }

T.test ("foundation's native crate reads no Source SDK constant", function ()
	local found = {}
	local files = "find addons/foundation/native -type f \\( -name '*.rs' -o -name '*.toml' \\) -not -path '*/target/*'"
	for _, path in ipairs (Lines (files)) do
		local code = Read (path)
		for _, name in ipairs (SDK_NAMES) do
			if code:find (name) then found [#found + 1] = path .. ": " .. name end
		end
	end
	T.eq (table.concat (found, "\n"), "", "Source SDK names in foundation's crate")
	T.eq (#Lines ("find addons/foundation/native -maxdepth 2 -name 'source-sdk-2013'"), 0, "no vendored SDK")
end)

T.finish ()
