-- Minimal harness for Sandcastle's pure-logic libraries, run under plain
-- LuaJIT (no GMod). Libraries under test live in addons/foundation/ and use
-- no GMod globals, so a test loads them with T.require.
local T = { passed = 0, failed = 0 }

T.ROOT = "addons/sandcastle/gamemodes/wetsands/gamemode/"

-- Sandcastle's, which the game's models read.
TEAM_RED, TEAM_BLUE, TF_TEAM_UNASSIGNED, TF_TEAM_SPECTATOR = 2, 3, 0, 1
-- Sandcastle's round states (its shared.lua)
GR_STATE_INIT, GR_STATE_PREGAME, GR_STATE_STARTGAME, GR_STATE_PREROUND = 0, 1, 2, 3
GR_STATE_RND_RUNNING, GR_STATE_TEAM_WIN, GR_STATE_RESTART, GR_STATE_STALEMATE = 4, 5, 6, 7
GR_STATE_GAME_OVER, GR_STATE_BONUS, GR_STATE_BETWEEN_RNDS = 8, 9, 10
TEAM_GREEN, TEAM_YELLOW = 4, 5
TEAM_GREY = 6
baseclass = baseclass or { Set = function () end }
-- game_manager, loaded afresh as the game loads it: GMod's include while it loads, for its clocks
-- (a gamemode's folder is on the LUA path). The library.
function T.LoadGameManager ()
	package.loaded.game_manager, game_manager = nil, nil
	include = function (path) return dofile ("addons/sandcastle/gamemodes/" .. path) end
	dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/game_manager.lua")
	include = nil
	return package.loaded.game_manager
end
T.LoadGameManager ()
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/team_manager.lua")
-- TF2's conditions, Sandcastle's global library, as the gamemode loads it.
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/conditions.lua")
-- TF2's blast rules, util.TFExplosion, as a client reads Sandcastle's util extension: the rules
-- alone, without the server's util.TFBlastDamage; and util.AddNetworkString, which does nothing, as
-- NextBot2's debug wire and commands call it while they load. A test faking util replaces the table.
do
	local blast = setmetatable (
		{
			SERVER = false,
			util = {},
			Vector = function () end,
			GetConVar = function () return { GetBool = function () return true end } end
		}, { __index = _G })
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/extensions/util_gameplay.lua")), blast) ()
	util = { TFExplosion = blast.util.TFExplosion, AddNetworkString = function () end }
end
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/gamerules/game_default.lua")
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/gamerules/game_ctf.lua")

-- Lua 5.1's require for a module(...) file under T.ROOT, as WS.require
-- does in the game: once, calling the chunk with its dotted name. Above its
-- module(...) call the chunk sees this require, to load its siblings.
-- A module's globals are the test's, but for GAMEMODE where the test set none: T.GAMEMODE, so a
-- module reading a library by GAMEMODE:Include as it loads reads Sandcastle's.
local CHUNK_ENV = setmetatable ({},
	{
		__index = function (_, key)
			local value = _G [key]
			if value == nil and key == "GAMEMODE" then return T.GAMEMODE end
			return value
		end
	}
)

-- The repo's own addons' GMod modules (lua/includes/modules/<name>.lua,
-- which GMod's require loads by a name without dots).
T.MODULE_DIRS =
{
	"addons/nextsoldier/lua/includes/modules/",
	"addons/teamtint/lua/includes/modules/",
	"addons/model_viewer/lua/includes/modules/",
	"addons/sandcastle_dev/lua/includes/modules/",
	"addons/ulx_luadev/lua/includes/modules/",
	"addons/vfs/lua/includes/modules/"
}

-- Lua's own require finds them too, as GMod's finds lua/includes/modules/ (NextSoldier's
-- sh_init.lua requires action_registry by name).
for i = #T.MODULE_DIRS, 1, -1 do package.path = T.MODULE_DIRS [i] .. "?.lua;" .. package.path end

-- The trees an addon ships under its own lua/ that the gamemode's loader
-- reads from the LUA path's root (shared_loader.lua's ADDON_TREES): tree ->
-- the addon's lua/ folder.
T.ADDON_TREES =
{
	foundation  = "addons/foundation/lua/",
	navgenplus  = "addons/navgenplus/lua/",
	nextbot2    = "addons/nextsoldier/lua/",
	nextsoldier = "addons/nextsoldier/lua/",
	wartactics  = "addons/wartactics/lua/"
}

-- A gamemode-relative path, as shared_loader.lua's LoaderFile reads it, as
-- a repo path.
-- What NextSoldier's addon serves from the LUA root beside its trees: its base entity, whose
-- locomotion model its bot players include, its city scanner, and its bot player classes.
local NEXTSOLDIER_ROOTS = { "^entities/base_nextbot2/", "^entities/nextbot_cscanner/", "^nextbots/" }

-- What Sandcastle's GAMEMODE gives an entity's file as it loads (init.lua's GM:CreateTeamplayEntity,
-- on includes/trait_teamplay.lua).
T.TEAMPLAY = dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/trait_teamplay.lua")
T.GAMEMODE = { CreateTeamplayEntity = function (_, ENT, default) T.TEAMPLAY.Apply (ENT, default) end }

-- The gamemodes' folders, which GMod's LUA path reaches too (sandcastle/gamemode/...).
local GAMEMODES = { sandcastle = true, wetsands = true }

-- A real path under a path ID, as vfs resolves a virtual one, as a repo path: the LUA path's by
-- T.File, GAME's gamemodes/ from Sandcastle's addon, MOD's as it is (the repo's root stands for
-- garrysmod/).
local REPO_GAMEMODES = "addons/sandcastle/gamemodes/"
local function RepoPath (real, pathId)
	if pathId == "LUA" then return T.File (real) end
	if pathId == "GAME" then return (real:gsub ("^gamemodes/", REPO_GAMEMODES)) end
	if pathId == "MOD" then return real end
	error ("the harness has no files under the path ID " .. tostring (pathId), 2)
end

-- A LUA path, or a virtual path (A/sv_lanes.lua: vfs's, under pathId or its mount's first), as a
-- repo path.
function T.File (path, pathId)
	if vfs and vfs.IsVirtualPath (path) then return RepoPath (vfs.ResolvePath (path, pathId)) end
	if GAMEMODES [path:match ("^([%w_]+)/gamemode/")] then return "addons/sandcastle/gamemodes/" .. path end
	if GAMEMODES [path:match ("^([%w_]+)/entities/")] then return "addons/sandcastle/gamemodes/" .. path end
	for _, root in ipairs (NEXTSOLDIER_ROOTS) do
		if path:match (root) then return T.ADDON_TREES.nextsoldier .. path end
	end
	return (T.ADDON_TREES [path:match ("^([%w_]+)/")] or T.ROOT) .. path
end

-- GAMEMODE:Include, as Sandcastle's shared.lua makes it (includes/libraries.lua): Wetsands' library
-- of a name first, then Sandcastle's, each run once with T.GAMEMODE as its GAMEMODE.
do
	local Libraries = dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/libraries.lua")
	-- include a file by its LUA path, as GMod's (a library taking another before GAMEMODE has loaded)
	local env = setmetatable (
		{
			GAMEMODE = T.GAMEMODE,
			include = function (path) return T.Include (path) end
		},
		{ __index = _G, __newindex = _G }
	)
	local function Exists (path)
		local f = io.open (T.File (path))
		if not f then return false end
		f:close ()
		return true
	end
	local function Run (path) return setfenv (assert (loadfile (T.File (path))), env) () end
	local include, _, included = Libraries.New (Run, Exists, { "wetsands", "sandcastle" })
	function T.GAMEMODE:Include (name) return include (name) end
	function T.GAMEMODE:IsIncluded (name) return included (name) end
	function T.GAMEMODE:IncludedLibraries () return included () end
end

-- The round rules' programming (Sandcastle's sv_teamplay_round_rules.lua) over the library
-- round_rules: New (settings) -> a Round. Loaded once, with T.GAMEMODE as its GAMEMODE. Its
-- convars are all unset (0, off), so a test's round is given each setting it plays by.
local teamplayRules
local UNSET_CONVAR =
{
	GetInt = function () return 0 end,
	GetFloat = function () return 0 end,
	GetBool = function () return false end
}
function T.TeamplayRoundRules ()
	if teamplayRules == nil then
		local chunk = assert (loadfile (T.File ("sandcastle/gamemode/sv_teamplay_round_rules.lua")))
		local env = { GAMEMODE = T.GAMEMODE, GetConVar = function () return UNSET_CONVAR end }
		teamplayRules = setfenv (chunk, setmetatable (env, { __index = _G })) ()
	end
	return teamplayRules
end

-- A Round's effects as a controller carries them out: each round_respawn command spelt out
-- as its steps (round_rules' RoundRespawnSteps), the others as they are.
function T.RoundSteps (effects)
	local Steps = T.GAMEMODE:Include ("round_rules").RoundRespawnSteps
	local flat = {}
	for _, e in ipairs (effects) do
		if e.kind == "round_respawn" then
			for _, step in ipairs (Steps (e)) do flat [#flat + 1] = step end
		else
			flat [#flat + 1] = e
		end
	end
	return flat
end

-- The gameplay unit's rounds (Sandcastle's gameplay/rounds.lua) run in env, as Wetsands runs
-- them: its rounds_* files included from beside it, its host Wetsands' round_host (run in env, so
-- it reads env's WS), GAMEMODE:Include answering the round rules from the harness's libraries and
-- every other library from inner, and gameplay_system env's own or one whose Hook registers
-- nothing and whose parts are inert. Returns the part, which begins at the first read of what it holds.
T.ROUNDS_PART = "sandcastle/gamemode/gameplay/rounds.lua"
function T.LoadRoundsController (env, inner)
	local host
	local folder = T.File (T.ROUNDS_PART):match ("^(.*/)")
	rawset (env, "include", function (path)
		local file = GAMEMODES [path:match ("^[^/]+")] and T.File (path) or folder .. path
		return setfenv (assert (loadfile (file)), env) ()
	end)
	if rawget (env, "gameplay_system") == nil then
		-- every other part inert: any field of it is the stub, any call of it returns it
		local inert = setmetatable ({},
			{
				__index = function (stub) return stub end,
				__call = function (stub) return stub end
			}
		)
		local unit = setmetatable ({ Hook = function () end }, { __index = function () return inert end })
		rawset (env, "gameplay_system", unit)
	end
	rawset (env, "GAMEMODE",
		{
			Include = function (self, name)
				if name == "round_host" then return host end
				if name == "round_rules" or name:match ("^round_rules/") then return T.GAMEMODE:Include (name) end
				return inner:Include (name)
			end,
			IsIncluded = function (_, name) return inner:IsIncluded (name) end
		}
	)
	host = setfenv (assert (loadfile (T.File ("wetsands/gamemode/includes/round_host.lua"))), env) ()
	return setfenv (assert (loadfile (T.File (T.ROUNDS_PART))), env) ()
end

-- A fake GAMEMODE for a test that hands its code the libraries it reads: Include (name) answers
-- include (name), IsIncluded (name) whether that answer is not nil.
function T.FakeGamemode (include)
	return
	{
		Include = function (_, name) return include (name) end,
		IsIncluded = function (_, name) return include (name) ~= nil end
	}
end

local ENTITY_MODULE = "^entities%."
local function Path (name)
	if not name:find (".", 1, true) then
		for _, dir in ipairs (T.MODULE_DIRS) do
			local path = dir .. name .. ".lua"
			local f = io.open (path, "r")
			if f then
				f:close ()
				return path
			end
		end
	end
	local path = name
	-- a module of Wetsands' entities/ (the soldier's folder), as shared_loader.lua's ModuleFile
	if name:find (ENTITY_MODULE) then return T.File ("wetsands/" .. name:gsub ("%.", "/") .. ".lua") end
	local namespace = name:match ("^games%.([%w_]+)%.")
	if namespace then
		path = name:gsub ("^games%.", "includes.")
		if namespace == "list" or namespace == "world" then
			path = path:gsub ("^includes%.", "includes.extensions.")
		end
	end
	return T.File (path:gsub ("%.", "/") .. ".lua")
end
T.Path = Path

-- GMod's include of a file by its LUA path (a gamemode's, or an addon's tree: NextSoldier's base
-- entity's locomotion model), for a fake realm to hand the code it loads.
-- What it includes is included the same way, unless a test has set include of its own.
local INCLUDE_ENV = setmetatable ({},
	{
		__index = function (_, key)
			if key == "include" and _G.include == nil then return T.Include end
			return _G [key]
		end,
		__newindex = _G
	}
)
function T.Include (file) return setfenv (assert (loadfile (T.File (file))), INCLUDE_ENV) () end

function T.require (name)
	if package.loaded [name] == nil then
		local chunk = setfenv (assert (loadfile (Path (name))), CHUNK_ENV)
		-- as WS.require: a module of entities/ or of the Battle Brawlers unit is handed its table, so
		-- module (...) makes no global
		if name:find (ENTITY_MODULE) or name:find ("^battle_brawlers%.") then package.loaded [name] = {} end
		chunk (name)
	end
	return package.loaded [name]
end
CHUNK_ENV.require = T.require

-- A native module built from native/<crate>, or the folder CRATES names
-- (check_lua.sh builds them), as the table its luaopen_<crate> returns: what
-- the game's module sets in foundation.native.
-- Unbuilt, the test errors naming the build.
-- NextBot2's engine is a workspace beside NextSoldier's binary, which has no luaopen (no Lua
-- twin of its own): the open tests load it as GMod does (gmod13_open).
local CRATES = { foundation = "addons/foundation/native", nextbot2 = "addons/nextsoldier/native" }
local natives = {}
function T.native (crate)
	if natives [crate] then return natives [crate] end
	local folder = CRATES [crate] or "native/" .. crate
	local base = folder .. "/target/release/lib" .. crate
	for _, extension in ipairs ({ ".dylib", ".so" }) do
		local file = io.open (base .. extension)
		if file then
			file:close ()
			natives [crate] = assert (package.loadlib (base .. extension, "luaopen_" .. crate)) ()
			return natives [crate]
		end
	end
	error (folder .. " is not built: cargo build --release --workspace in " .. folder, 2)
end

-- NextSoldier's binary opened as GMod opens it (gmod13_open), after NextBot2's, whose path
-- pricers it registers with: what it publishes at nextsoldier.engine (CreatePathWalker; its
-- kinds refused, with no engine bound outside a server). The globals are left as they were.
local nextSoldierEngine
function T.NextSoldierEngine ()
	if nextSoldierEngine then return nextSoldierEngine end
	T.native ("nextbot2")
	local base = CRATES.nextbot2 .. "/target/release/libnextsoldier"
	for _, extension in ipairs ({ ".dylib", ".so" }) do
		local file = io.open (base .. extension)
		if file then
			file:close ()
			local saved = nextsoldier
			nextsoldier = nil
			local ok, err = pcall (assert (package.loadlib (base .. extension, "gmod13_open")))
			local opened = nextsoldier
			nextsoldier = saved
			assert (ok, err)
			nextSoldierEngine = opened.engine
			return nextSoldierEngine
		end
	end
	error (CRATES.nextbot2 .. " is not built: cargo build --release --workspace in it", 2)
end

local function ReadFile (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- The index and init files the game runs, in its order: foundation's own loader's
-- (T.FOUNDATION_INIT, which its autorun runs before any gamemode), then shared_loader.lua's.
-- NextBot2's, NextSoldier's and NavGen+'s load themselves: T.NEXTBOT2_INIT,
-- T.NEXTSOLDIER_INIT and T.NAVGENPLUS_INIT, whose Load lines name their files.
T.FOUNDATION_INIT = "foundation/sh_init.lua"
function T.Indexes ()
	local paths = {}
	for _, loader in ipairs ({ T.File (T.FOUNDATION_INIT), T.ROOT .. "shared_loader.lua" }) do
		for path in ReadFile (loader):gmatch ('Index%s*%(%s*"([%w_/.]+)"%s*%)') do
			paths [#paths + 1] = path
		end
	end
	return paths
end
T.NEXTBOT2_INIT = "nextbot2/sh_init.lua"
T.NEXTSOLDIER_INIT = "nextsoldier/sh_init.lua"
T.NAVGENPLUS_INIT = "navgenplus/sh_init.lua"

local function Exists (path)
	local file = io.open (path)
	if file then file:close () end
	return file ~= nil
end

-- A file (a repo path) run as the server runs it, under env, whose include is GMod's: a path
-- beside the file including it first, then from the LUA root; what the file returns.
local function RunOnServer (file, env)
	env.SERVER, env.CLIENT = true, false
	-- the gamemode an entity's file reads as it loads: Sandcastle's CreateTeamplayEntity
	if env.GAMEMODE == nil then env.GAMEMODE = T.GAMEMODE end
	env.AddCSLuaFile = env.AddCSLuaFile or function () end
	local running = {}
	local function Run (path)
		running [#running + 1] = path
		local returned = setfenv (assert (loadfile (path)), env) ()
		running [#running] = nil
		return returned
	end
	env.include = function (path)
		local beside = string.match (running [#running], "^(.*/)") .. path
		return Run (Exists (beside) and beside or T.File (path))
	end
	return Run (file)
end

-- An addon's init run as the server runs it, every file it includes read under env (where a
-- test fakes GMod's libraries: navmesh, ents, timer, convars). env is the files' environment.
function T.LoadServerInit (init, env) RunOnServer (T.File (init), env) end

-- An entity's server file (a repo path: a folder entity's init.lua, or an entity on its own) run
-- as GMod registers it, under env: env.ENT a fresh table, its files' includes beside them first.
-- Its ENT and class.
function T.LoadEntity (path, env)
	local class = string.match (path, "([%w_]+)/init%.lua$") or string.match (path, "([%w_]+)%.lua$")
	env.ENT = { Folder = "entities/" .. class }
	RunOnServer (path, env)
	return env.ENT, class
end

-- Every published module: T.Published.global[module name] -> its global
-- ("math.geometry", or "transaction" at foundation's root), and
-- T.Published.module[global] -> the module name, read from the indexes;
-- T.Published.deferred[global] -> true for one loaded on its first read (Defer).
T.Published = { global = {}, module = {}, deferred = {} }
for _, path in ipairs (T.Indexes ()) do
	local text = ReadFile (T.File (path))
	local namespaces = { _G = "" }
	for var, name in text:gmatch ('local%s+([%w_]+)%s*=%s*Namespace%s*%(%s*"([%w_]+)"%s*%)') do namespaces [var] = name .. "." end
	local function Publish (var, key, module)
		local global = assert (namespaces [var], path .. ": no namespace " .. var) .. key
		T.Published.global [module], T.Published.module [global] = global, module
	end
	for var, key, module in text:gmatch ('Export%s*%(%s*([%w_]+)%s*,%s*"([%w_]+)"%s*,%s*require%s*%(%s*"([%w_.]+)"%s*%)%s*%)') do Publish (var, key, module) end
	for var, key, module in text:gmatch ('Twin%s*%(%s*([%w_]+)%s*,%s*"([%w_]+)"%s*,%s*require%s*%(%s*"([%w_.]+)"%s*%)%s*%)') do Publish (var, key, module) end
	for var, key, module in text:gmatch ('Defer%s*%(%s*([%w_]+)%s*,%s*"([%w_]+)"%s*,%s*"([%w_.]+)"%s*%)') do
		Publish (var, key, module)
		T.Published.deferred [T.Published.global [module]] = true
	end
end
for _, init in ipairs ({ T.NEXTBOT2_INIT, T.NEXTSOLDIER_INIT, T.NAVGENPLUS_INIT }) do
	-- each file loaded in any realm (Load, LoadServer, LoadClient, LoadGMod), so a module only the
	-- server loads keeps its readers in sight of the layers test
	for path in ReadFile (T.File (init)):gmatch ('Load%a*%s*%(%s*"([%w_/.]+)%.lua"%s*%)') do
		local module = path:gsub ("/", ".")
		T.Published.global [module], T.Published.module [module] = module, module
	end
end

-- The modules a source text uses, each once: every require of one, and
-- every read of a published module's global (math.geometry, transaction),
-- comments left out.
function T.Uses (text)
	local code = text:gsub ("%-%-%[%[.-%]%]", ""):gsub ("%-%-[^\n]*", "")
	local uses, seen = {}, {}
	local function Add (name)
		if not seen [name] then
			seen [name] = true
			uses [#uses + 1] = name
		end
	end
	for name in code:gmatch ("require%s*%(%s*[\"']([%w_.]+)[\"']") do Add (name) end
	for global, module in pairs (T.Published.module) do
		if code:find ("%f[%w_.]" .. global:gsub ("%.", "%%.") .. "%f[^%w_]") then Add (module) end
	end
	table.sort (uses)
	return uses
end

-- WS_NATIVE=1: the server's foundation. Each native twin the built binary
-- modules hold at a published module's global (their luaopen tables are
-- laid out as the globals: tree.heap) is put there before the indexes run,
-- as the server's require does, and the index's Twin keeps it: every test
-- of the module then runs against the native one (run_lua_tests.sh's
-- second pass).
T.NATIVE = os.getenv ("WS_NATIVE") == "1"
-- The server Lua the gmod plugin gives every root (claude-config2's plugins/gmod), found
-- through the dt drawer it installs, or GMOD_PLUGIN: tests of this repo's addons against it
T.GMOD_SERVER_LUA = (os.getenv ("GMOD_PLUGIN") or (os.getenv ("HOME") .. "/.local/bin/devtools/../../plugins/gmod"))
	.. "/bin/server_root/"
if T.NATIVE then
	for _, crate in ipairs ({ "foundation", "nextbot2" }) do
		local loaded = T.native (crate)
		for global in pairs (T.Published.module) do
			local value = loaded
			for part in global:gmatch ("[^.]+") do value = type (value) == "table" and value [part] or nil end
			if value ~= nil then
				local ns, key = global:match ("^([%w_]+)%.([%w_]+)$")
				if ns then
					_G [ns] = _G [ns] or {}
					_G [ns] [key] = value
				else
					_G [global] = value
				end
			end
		end
		-- parts loaded by name (WS.require), not globals: preloaded
		for name, part in pairs (loaded.preload or {}) do package.loaded [name] = part end
	end
end

-- The type witness (tests/witness.lua): WS_WITNESS names the file of the calls reference_tool.py
-- --witness writes, which check_lua.sh hands every test. Each call into an export of a contracted
-- section of NextSoldier's reference is held to its tags; T.test fails the test it was made in,
-- T.finish fails the run for one made outside any test and prints each function witnessed as
-- `WITNESS <name>`, which check_lua.sh counts. Set but empty, or unset: no witness. A run has one
-- witness however often the harness is loaded (a fake's file loads it again), so no witness wraps
-- another's wrapper, which would stand between a function and the caller it reads.
T.WITNESS = os.getenv ("WS_WITNESS")
if T.WITNESS and T.WITNESS ~= "" then
	T.witness = package.loaded ["tests/witness"] or dofile ("tests/witness.lua").New (dofile (T.WITNESS))
	package.loaded ["tests/witness"] = T.witness
end
-- reports made outside any test (as the harness or a test file loads), failed by T.finish
local strayReports = {}

-- GMod's libraries as NextSoldier calls them while it loads (sh_init.lua runs its server files
-- here, as the server does), present only while it loads, so no other test finds them: what
-- it hooks, receives, adds as a console command and extends is kept for a test to read.
--   FindMetaTable   one table a class name, the same each time (T.MetaTables: CNavArea's and
--                   CNavLadder's extensions)
--   navmesh         the library its extension adds to (T.Navmesh)
--   hook            T.Hooks [event] [id]; net.Receive: T.Receivers [name]; concommand.Add:
--                   T.Commands [name]
--   ents            a world with no entities yet
--   Vector          a point { x, y, z }, for the constants it makes as it loads
--   CreateConVar    a convar at its default (Path's budget)
--   include         a file by its LUA path, as sh_init.lua's own include reads one
T.MetaTables, T.Navmesh, T.Hooks, T.Receivers, T.Commands = {}, {}, {}, {}, {}
local LOADING_GMOD =
{
	FindMetaTable = function (name)
		T.MetaTables [name] = T.MetaTables [name] or {}
		return T.MetaTables [name]
	end,
	navmesh = T.Navmesh,
	hook =
	{
		Add = function (event, id, fn)
			T.Hooks [event] = T.Hooks [event] or {}
			T.Hooks [event] [id] = fn
		end,
		Remove = function (event, id) if T.Hooks [event] then T.Hooks [event] [id] = nil end end,
		Run = function () end
	},
	net = { Receive = function (name, fn) T.Receivers [name] = fn end },
	concommand = { Add = function (name, fn) T.Commands [name] = fn end },
	ents =
	{
		Iterator = function () return function () end end,
		GetAll = function () return {} end
	},
	Vector = function (x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end,
	CreateConVar = function (_, default) return { GetFloat = function () return tonumber (default) end } end,
	FCVAR_ARCHIVE = 128,
	-- what its files include from the LUA root (a bot player's locomotion model)
	include = T.Include
}

-- Runs load with LOADING_GMOD's libraries set where the globals have none, then takes them away;
-- what load returns. A test running a NextSoldier file again (as its load does) runs it here.
function T.WhileLoading (load)
	local set = {}
	for name, value in pairs (LOADING_GMOD) do
		if _G [name] == nil then _G [name], set [#set + 1] = value, name end
	end
	local results = { pcall (load) }
	for _, name in ipairs (set) do _G [name] = nil end
	if not results [1] then error (results [2], 0) end
	return unpack (results, 2)
end
local WhileLoading = T.WhileLoading

-- The globals, published as shared_loader.lua publishes them in the game:
-- foundation's at once, games' on first read, so a module may read another
-- by its global (math.geometry) under LuaJIT too.
do
	local Namespaces = T.NATIVE and core.namespace or T.require ("foundation.core.namespace")
	local env = Namespaces.Environment (_G, T.require)
	local function RunIndex (path)
		local chunk = assert (loadfile (T.File (path)))
		setfenv (chunk, env) ()
	end
	for _, path in ipairs (T.Indexes ()) do
		-- where shared_loader.lua includes NextBot2, NextSoldier and NavGen+: after games,
		-- before the tactics engine
		if path == "wartactics/sh_init.lua" then
			for _, file in ipairs ({ T.NEXTBOT2_INIT, T.NEXTSOLDIER_INIT, T.NAVGENPLUS_INIT }) do
				local init = assert (loadfile (T.File (file)))
				setfenv (init, setmetatable (
					{
						include = function (file) return dofile (T.File (file)) end,
						-- GMod's: a module by its bare name, from an addon's includes/modules (action_registry)
						require = T.require
					}, { __index = _G, __newindex = _G }))
				WhileLoading (init)
			end
			if T.witness then T.witness:Watch (_G) end
		end
		RunIndex (path)
	end
end

-- A repo folder's files and folders by name, each sorted, as file.Find lists one; nothing for a
-- folder that is not there.
local function ListFolder (dir)
	local files, folders = {}, {}
	local list = io.popen ("ls -1p '" .. dir .. "' 2>/dev/null")
	for name in list:lines () do
		if name:sub (-1) == "/" then folders [#folders + 1] = name:sub (1, -2) else files [#files + 1] = name end
	end
	list:close ()
	table.sort (files)
	table.sort (folders)
	return files, folders
end

-- The repo as vfs's file port (vfs.FILE_PORT), each real path read where the game would find it
-- (RepoPath): Find lists a pattern's folder, its last segment's * matching any run; Include runs a
-- file; AddCSLuaFile sends nothing.
function T.CreateFilePort ()
	local port = {}
	local function Matching (names, matcher)
		local matched = {}
		for _, name in ipairs (names) do
			if name:match (matcher) then matched [#matched + 1] = name end
		end
		return matched
	end
	function port:Find (pattern, pathId)
		local dir, name = pattern:match ("^(.-)([^/]*)$")
		local matcher = "^" .. name:gsub ("[%-%.%+%[%]%(%)%$%^%%%?]", "%%%0"):gsub ("%*", ".*") .. "$"
		local files, folders = ListFolder (RepoPath (dir, pathId))
		return Matching (files, matcher), Matching (folders, matcher)
	end
	function port:Read (path, pathId)
		local file = io.open (RepoPath (path, pathId), "rb")
		if not file then return nil end
		local text = file:read ("*a")
		file:close ()
		return text
	end
	function port:Exists (path, pathId) return Exists (RepoPath (path, pathId)) end
	function port:IsDir (path, pathId) return Exists ((RepoPath (path, pathId):gsub ("/$", "")) .. "/.") end
	function port:Time (path, pathId)
		local repo = RepoPath (path, pathId)
		local stat = io.popen ("stat -f %m '" .. repo .. "' 2>/dev/null || stat -c %Y '" .. repo .. "' 2>/dev/null")
		local time = tonumber (stat:read ("*l"))
		stat:close ()
		return time or 0
	end
	function port:Include (path, pathId) return dofile (RepoPath (path, pathId)) end
	function port:AddCSLuaFile () end
	return port
end

-- vfs as the game has it: its default mount table over the repo, and Wetsands' standard mounts
-- (sh_mounts.lua), so a test resolves a virtual path as the game does.
local MOUNTS_CLOCK = { Now = function () return os.clock () end }
T.require ("vfs")
vfs.DefaultMounts = vfs.New (T.CreateFilePort (), MOUNTS_CLOCK)
dofile (T.ROOT .. "sh_mounts.lua")

-- vfs's default table put over a test's fake of GMod's file library (file: Find, Read, Exists,
-- IsDir and Time as the test fakes them, each asked only when used), under Wetsands' mounts: what
-- code reading vfs finds on a server whose disk is the fake. The table.
function T.MountFakeFiles (file)
	local port = {}
	function port:Find (...) return file.Find (...) end
	function port:Read (...) return file.Read (...) end
	function port:Exists (...) return file.Exists (...) end
	function port:IsDir (...) return file.IsDir (...) end
	function port:Time (...) return file.Time (...) end
	function port:Include (path) return T.Include (path) end
	function port:AddCSLuaFile () end
	vfs.DefaultMounts = vfs.New (port, MOUNTS_CLOCK)
	dofile (T.ROOT .. "sh_mounts.lua")
	return vfs.DefaultMounts
end

-- The bot player classes' folders read as the game reads them (nextbot2.player.LOADER) from the
-- repo: Find lists a LUA folder (T.File) as file.Find does, its files then its folders, sorted;
-- Include runs a file under env (a file's includes beside it first, as GMod's).
function T.NextBotLoader (env)
	local loader = {}
	function loader.Find (dir) return ListFolder (T.File (dir)) end
	function loader.Include (path) return RunOnServer (T.File (path), env or setmetatable ({}, { __index = _G })) end
	return loader
end

-- The war's bot player's half of the soldier port (WetSands' entities/nextbots/player_beachbot/), its
-- parts (file names, in the order its init.lua includes them) run under env as that init.lua runs
-- them: BOT the class's table, the features' models read through it when first needed. The port
-- class (BOT.warPort), for a test of the port apart from its class.
function T.BotSoldierPort (env, parts)
	local models
	local class =
	{
		WarModels = function ()
			models = models or
				{
					Marksmanship = T.require ("battle_brawlers.marksmanship"),
					Sniper = T.require ("battle_brawlers.sniper"),
					BotSteering = T.require ("includes.bot_steering")
				}
			return models
		end
	}
	local before = rawget (env, "BOT")
	rawset (env, "BOT", class)
	for _, part in ipairs (parts) do
		setfenv (assert (loadfile (T.File ("wetsands/entities/nextbots/player_beachbot/" .. part))), env) ()
	end
	rawset (env, "BOT", before)
	return class.warPort
end

-- NextBot2's bot player classes, its addon's nextbots/, loaded as the game loads them once the
-- gamemode is up (nextbot2/sh_init.lua's Initialize); a gamemode's own a test loads itself
-- (nextbot2.player.LoadClass over T.NextBotLoader), with the fakes its file reads.
nextbot2.player.LoadFolders (T.NextBotLoader (), nil)

-- A preloaded native part is the whole module, as Twin holds a global's
-- native twin to: every key of the Lua twin's, or the harness refuses it.
if T.NATIVE then
	local MODULE_KEYS = { _M = true, _NAME = true, _PACKAGE = true }
	for _, crate in ipairs ({ "foundation", "nextbot2" }) do
		for name, part in pairs (T.native (crate).preload or {}) do
			local chunk = assert (loadfile (Path (name)))
			setfenv (chunk, CHUNK_ENV) ("ws_native_check." .. name)
			local missing = {}
			for key in pairs (package.loaded ["ws_native_check." .. name]) do
				if not MODULE_KEYS [key] and part [key] == nil then missing [#missing + 1] = tostring (key) end
			end
			table.sort (missing)
			assert (#missing == 0, name .. ": the native part lacks " .. table.concat (missing, ", "))
		end
	end
end

-- A library's folder, gamemode-relative: the Battle Brawlers unit's (battle_brawlers/) for
-- "battle_brawlers", else includes/<name>/.
function T.LibraryFolder (name)
	if name == "battle_brawlers" then return "battle_brawlers/" end
	return "includes/" .. name .. "/"
end

-- A gamemode tree on disk: `root` is the gamemode folder, ending in "/" (T.ROOT, or a temp
-- directory in the harness's own tests).
--   RealmSource(name, realm): the text of library name's <realm>.lua, then of every <realm>_*.lua
--     beside it in name order, joined by newlines, so a test reading a root's text reads its parts
--     too.
function T.LibraryTree (root)
	local tree = {}
	local function Read (path)
		local f = io.open (root .. path, "rb")
		if not f then return nil end
		local text = f:read ("*a")
		f:close ()
		return text
	end

	function tree.RealmSource (name, realm)
		local folder = T.LibraryFolder (name)
		local rootPath = folder .. realm .. ".lua"
		local texts = { Read (rootPath) or error ("no " .. root .. rootPath, 2) }
		local list = assert (io.popen ("ls -1 '" .. root .. folder .. "'"))
		local parts = {}
		for fileName in list:lines () do
			if fileName:match ("^" .. realm .. "_.*%.lua$") then parts [#parts + 1] = fileName end
		end
		list:close ()
		table.sort (parts)
		for _, fileName in ipairs (parts) do texts [#texts + 1] = Read (folder .. fileName) end
		return table.concat (texts, "\n")
	end

	return tree
end

do
	local gamemode = T.LibraryTree (T.ROOT)
	T.RealmSource = gamemode.RealmSource
end

-- A recorder of a load's wiring, whose ids must be unique across a
-- feature's files: fake hook, concommand, cvars, timer and Events tables that record
-- each registration by the key GMod replaces it under, as "<kind> <key>".
--   wiring:Registered() -> every key recorded, in order, repeats included
--   wiring:Duplicates() -> the keys recorded more than once, in first order
-- A convar callback without an id is added, not replaced, so it has no key.
function T.Wiring ()
	local recorded = {}
	local function Record (...)
		recorded [#recorded + 1] = table.concat ({ ... }, " ")
	end
	local wiring =
	{
		hook = { Add = function (event, id) Record ("hook", event, tostring (id)) end },
		concommand = { Add = function (name) Record ("concommand", name) end },
		cvars =
		{
			AddChangeCallback = function (name, _, id)
				if id ~= nil then Record ("cvars", name, id) end
			end
		},
		timer = { Create = function (name) Record ("timer", name) end },
		Events = { Listen = function (event, id) Record ("listen", event, id) end }
	}
	function wiring:Registered ()
		local list = {}
		for i, key in ipairs (recorded) do list [i] = key end
		return list
	end
	function wiring:Duplicates ()
		local counts, list = {}, {}
		for _, key in ipairs (recorded) do
			counts [key] = (counts [key] or 0) + 1
			if counts [key] == 2 then list [#list + 1] = key end
		end
		return list
	end
	return wiring
end

-- Wetsands' battle_brawlers library (includes/modules/battle_brawlers.lua), loaded afresh as a map's
-- load runs it: a new table with no director registered, the global battle_brawlers too. A test that
-- loads the war's controller more than once gives each load one, as each map has its own.
T.BATTLE_BRAWLERS = T.ROOT .. "includes/modules/battle_brawlers.lua"

function T.BattleBrawlers ()
	package.loaded.battle_brawlers = nil
	rawset (_G, "battle_brawlers", nil)
	dofile (T.BATTLE_BRAWLERS)
	return battle_brawlers
end

function T.test (name, fn)
	if T.witness then
		for _, report in ipairs (T.witness:Take ()) do strayReports [#strayReports + 1] = report end
	end
	local ok, err = pcall (fn)
	local reports = T.witness and T.witness:Take () or {}
	if ok and #reports > 0 then ok, err = false, table.concat (reports, "; ") end
	if ok then
		T.passed = T.passed + 1
	else
		T.failed = T.failed + 1
		print ("FAIL " .. (T.NATIVE and "[native] " or "") .. name .. ": " .. tostring (err))
	end
end

function T.eq (actual, expected, what)
	if actual ~= expected then
		error (string.format ("%s: expected %s, got %s", what or "value", tostring (expected), tostring (actual)), 2)
	end
end

-- A tuning value (a timing, a radius, damage, money) the operator tweaks: a
-- test checks it is still defined, never its number; behaviour is tested
-- through the constant.
function T.defined (value, what)
	if type (value) ~= "number" then
		error (string.format ("%s: expected a number, got %s", what or "value", tostring (value)), 2)
	end
end

function T.near (actual, expected, epsilon, what)
	if math.abs (actual - expected) > (epsilon or 1e-6) then
		error (string.format ("%s: expected %s, got %s", what or "value", tostring (expected), tostring (actual)), 2)
	end
end

function T.finish ()
	if T.witness then
		for _, report in ipairs (T.witness:Take ()) do strayReports [#strayReports + 1] = report end
		for _, report in ipairs (strayReports) do
			T.failed = T.failed + 1
			print ("FAIL " .. (T.NATIVE and "[native] " or "") .. "outside any test: " .. report)
		end
		for _, name in ipairs (T.witness:Witnessed ()) do print ("WITNESS " .. name) end
	end
	print (string.format ("%d passed, %d failed", T.passed, T.failed))
	os.exit (T.failed == 0 and 0 or 1)
end

-- Sandcastle's keyvalues, included after foundation has loaded, as a server with both does: the
-- global is foundation's reader.
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/keyvalues.lua")

-- what was published after NextSoldier loaded, witnessed too
if T.witness then T.witness:Watch (_G) end

return T
