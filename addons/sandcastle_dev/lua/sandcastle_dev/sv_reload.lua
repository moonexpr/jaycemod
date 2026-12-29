-- Hot reload that keeps the game where it is: dev.reload() captures the
-- state, loads the gamemode's changed Lua again, and restores the state.
-- Changed files are found by their times since the last reload (or since
-- the workbench loaded); opts.files names them instead, as repo paths
-- (addons/sandcastle/gamemodes/..., addons/nextsoldier/lua/...), LUA
-- paths or vfs's virtual paths (A/sv_lanes.lua, resolved on the LUA path;
-- one vfs cannot resolve there is refused with its reason), which skips the
-- scan. The scan walks the folders through vfs, whose lookup caches are
-- dropped as a reload begins, so it reads the disk, and as it ends.
--   foundation and games modules, and a library's own modules
--   (includes/<name>/model.lua, battle_brawlers/model.lua):
--     run again in place; module(...) keeps the table, so every holder sees
--     the new functions, and each class the module keeps in an upvalue
--     (Round, Timer, PointSet...) gets the new methods copied onto the old
--     class table, so live instances run the new code too
--   a Wetsands library's root or server files (includes/<name>.lua,
--     includes/<name>/sv.lua, sv_*.lua) or the war's (battle_brawlers/sv.lua,
--     sv_*.lua): its server root runs again for real, adopting the live table
--     (its `local Controller = {` is the live table, keeping its state): its
--     parts redefine their methods on it, and its hooks, timers, commands and
--     listeners register again under their ids, now closing over the live state
--   an entity file: registered again (scripted_ents.Register; live
--     entities get the new class, ENT:OnReloaded runs, Initialize does not),
--     and a shared one (AddCSLuaFile) on every client too (dev.run's). A
--     folder entity's class is its folder's, whichever of its files changed,
--     and the server runs its init.lua, once a reload; its client files are
--     not pushed (cl_init.lua includes them beside it, which a chunk run on
--     clients cannot reach), so clients keep what they were sent
--   a NextBotPlayer class's file (an addon's nextbots/, a gamemode's
--     entities/nextbots/): its class loaded again on the server by
--     nextbot2.player.LoadClass from its root, which refreshes the live bots'
--     input controllers; a class in a folder is its folder's, whichever file changed.
--     A class a later root also has is that root's, and is skipped. An input controller is
--     the server's alone: nothing goes to clients
--   a gamemode's trait (gamemode/includes/trait_<name>.lua, a plain file others
--     include): reloaded as what includes it, found by its path in the text of
--     the gamemode's entities, NextBotPlayer classes and libraries, each
--     reloaded once by its own kind; one nothing there includes is refused as
--     a root file
--   a file of the soldier's folder (the gamemode's entities/soldier/, modules named
--     entities.soldier.<file>): every module of the folder this map has loaded runs again in
--     place, once however many of its files changed, in name order. Its actions name one another
--     through action_registry, which refills each registered class in place, and its caches are
--     keyed by one another's tables, so none is left stale. A changed file this map has not
--     loaded is skipped
--   a plain library of either gamemode's (<gamemode>/gamemode/includes/<name>.lua, or a part in a
--     folder of Sandcastle's, includes/hazards/croc.lua: a file returning
--     its table, held by GAMEMODE:Include): run again into the table its readers hold
--     (GAMEMODE:ReloadLibrary), once; on the server alone, clients keep what they were sent. One
--     GAMEMODE:Include has not handed out on this map is skipped
--   a library of the gamemode's (gamemode/includes/modules/<name>.lua, a global declared with a
--     named module, as battle_brawlers): its file compiled and run again in place, once; module keeps
--     the table, and the table what the library holds. One this map has not loaded is skipped
-- Refused, with the reason: the gamemode's root files (GMod's own
-- refresh runs the whole gamemode again), cl_ and sh_ files (clients keep
-- what they were sent), files of libraries or modules this map has not loaded
-- (nothing to reload; they load fresh when needed). A refused file is run
-- again by hand with dev.run, where that is safe for it.
-- opts.cleanup = true also cleans the map up (every map entity made again,
-- Initialize run) before the state is restored, a tick later; the result is
-- then dev.last_reload. Every step is timed.
dev.reload_live = dev.reload_live or { stamps = nil }
local live = dev.reload_live

local function Upvalue (fn, wanted)
	for i = 1, math.huge do
		local name, value = debug.getupvalue (fn, i)
		if name == nil then return nil end
		if name == wanted then return value end
	end
end

-- The gamemode's paths, from its loader, once the gamemode is up (the
-- workbench loads before it). foundation, NextSoldier and the tactics engine
-- are their own addons: their modules are under the LUA path's foundation/,
-- nextsoldier/ and wartactics/ (WS.LoaderFile reads them there),
-- NextBot2's and NextSoldier's base entities under entities/, beside every other addon's.
local ROOT, CHUNK_ENV, ENTITIES, SOLDIER
local FOUNDATION, NEXTSOLDIER, WARTACTICS = "foundation/", "nextsoldier/", "wartactics/"
local ADDON_ENTITIES, ADDON_ENTITY_CLASSES = "entities/", "^base_next"
-- Where an entity's files are in the LUA path: a gamemode's, then an addon's.
local ENTITY_DIRS = { "^[%w_]+/entities/entities/", "^" .. ADDON_ENTITIES }
local FOLDER_CLIENTS = "a folder entity's client files are not pushed: clients keep what they were sent"
-- Where a NextBotPlayer class's files are in the LUA path: a gamemode's, then an addon's.
local NEXTBOT_DIRS = { "^[%w_]+/entities/nextbots/", "^nextbots/" }

local function Paths ()
	if ROOT then return end
	ROOT = WS.LoaderFile ("") -- "sandcastle/gamemode/"
	CHUNK_ENV = Upvalue (WS.require, "CHUNK_ENV")
	ENTITIES = string.gsub (ROOT, "gamemode/$", "entities/entities/")
	SOLDIER = string.gsub (ROOT, "gamemode/$", "entities/soldier/")
end

local SOURCE_PREFIX = "gamemodes/" -- how CompileFile names a gamemode file
local REPO_GAMEMODES = "addons/sandcastle/gamemodes/" -- a repo path's prefix before the LUA path
local REPO_ADDON_LUA = "^addons/[%w_]+/lua/" -- an addon's, before its LUA path (NextSoldier's)
-- a pattern: the brace on the declaration's line or, as the formatter lays a table, the next
local ADOPT_FROM = "\nlocal Controller =%s*{"
local ADOPT_TO = "\nlocal Controller = __dev_adopt {"
local CLEANUP_SETTLE = 0.1 -- s: the map's entities made again before the state goes back

local LUA_ROOT = "W/lua/" -- the LUA path's root as vfs names it (sv_mounts.lua)

-- Every Lua file under dir (a LUA path ending in /), recursively, as LUA paths.
local function Files (dir, out)
	out = out or {}
	for vpath in vfs.WalkFiles (LUA_ROOT .. dir, "LUA") do
		if string.EndsWith (vpath, ".lua") then out [#out + 1] = string.sub (vpath, #LUA_ROOT + 1) end
	end
	return out
end

-- A file a reload was asked for as its LUA path: a virtual path resolved by vfs, a repo path cut
-- to it, a LUA path as it is; or nil and why vfs refuses it.
local function LuaPath (path)
	if not vfs.IsVirtualPath (path) then
		return (string.gsub (string.gsub (path, "^" .. string.PatternSafe (REPO_GAMEMODES), ""), REPO_ADDON_LUA, ""))
	end
	local resolved, real = pcall (vfs.ResolvePath, path, "LUA")
	if resolved then return real end
	return nil, real
end

local function Stamps ()
	Paths ()
	local stamps = {}
	for _, path in ipairs (Files (ROOT)) do stamps [path] = file.Time (path, "LUA") end
	for _, path in ipairs (Files (ENTITIES)) do stamps [path] = file.Time (path, "LUA") end
	for _, path in ipairs (Files (SOLDIER)) do stamps [path] = file.Time (path, "LUA") end
	for _, path in ipairs (Files (FOUNDATION)) do stamps [path] = file.Time (path, "LUA") end
	for _, path in ipairs (Files (NEXTSOLDIER)) do stamps [path] = file.Time (path, "LUA") end
	for _, path in ipairs (Files (WARTACTICS)) do stamps [path] = file.Time (path, "LUA") end
	for _, root in ipairs (nextbot2.player.Roots (gmod.GetGamemode ())) do
		for _, path in ipairs (Files (root)) do stamps [path] = file.Time (path, "LUA") end
	end
	local entityFiles, entityFolders = file.Find (ADDON_ENTITIES .. "*", "LUA")
	for _, name in ipairs (entityFiles) do
		if string.match (name, ADDON_ENTITY_CLASSES) and string.EndsWith (name, ".lua") then
			stamps [ADDON_ENTITIES .. name] = file.Time (ADDON_ENTITIES .. name, "LUA")
		end
	end
	for _, name in ipairs (entityFolders) do
		if string.match (name, ADDON_ENTITY_CLASSES) then
			for _, path in ipairs (Files (ADDON_ENTITIES .. name .. "/")) do
				stamps [path] = file.Time (path, "LUA")
			end
		end
	end
	return stamps
end

local function Changed ()
	local now, list = Stamps (), {}
	for path, time in pairs (now) do
		if live.stamps [path] == nil or live.stamps [path] < time then list [#list + 1] = path end
	end
	table.sort (list)
	return list, now
end

-- An entity's file as the entity to reload: on its own (<class>.lua), run itself; in its class's
-- folder (init.lua, shared.lua, cl_init.lua or a part below them), its folder's init.lua run.
local function Entity (path)
	for _, dir in ipairs (ENTITY_DIRS) do
		local prefix = string.match (path, dir)
		if prefix then
			local class, rest = string.match (string.sub (path, #prefix + 1), "^([%w_]+)(.*)$")
			if rest == ".lua" then return { kind = "entity", class = class, file = path } end
			if class and string.sub (rest, 1, 1) == "/" then
				return { kind = "entity", class = class, file = prefix .. class .. "/init.lua", folder = true }
			end
		end
	end
	return nil
end

-- A NextBotPlayer class's file as the class to reload: its own file's, or its folder's.
local function NextBot (path)
	for _, dir in ipairs (NEXTBOT_DIRS) do
		local root = string.match (path, dir)
		if root then
			local class = string.match (string.sub (path, #root + 1), "^([%w_]+)[%./]")
			if class then return { kind = "nextbot", class = class, root = root } end
		end
	end
	return nil
end

local ROOT_FILE = "the gamemode's root files (init.lua and realm modules) run again only with the whole gamemode; changelevel, or dev.run"
-- A gamemode's trait, either gamemode's: a plain file in its includes/ that others include.
local TRAIT = "^[%w_]+/gamemode/includes/(trait_[%w_]+)%.lua$"
-- A file of the soldier's folder, a gamemode's entities/soldier/, and the name its modules begin
-- with. entities/ is as long as gamemode/, so cut by the gamemode's root it would read as a root
-- file of the gamemode's.
local SOLDIER_FILE = "^[%w_]+/entities/soldier/([%w_]+)%.lua$"
local SOLDIER_MODULES = "entities.soldier."
-- A plain library of either gamemode's, which GAMEMODE:Include hands out by its name.
local INCLUDED_FILE = "^[%w_]+/gamemode/includes/([%w_]+)%.lua$"
-- A part of one, in a folder of Sandcastle's includes/ (hazards/croc): Wetsands' folders there are
-- its games namespaces, and modules/ and extensions/ are neither.
local INCLUDED_PART = "^sandcastle/gamemode/includes/([%w_]+/[%w_]+)%.lua$"
local NOT_PARTS = { modules = true, extensions = true }
-- A library of the gamemode's, under its root: a global named as its file is.
local LIBRARY_DIR = "includes/modules/"
local LIBRARY_FILE = "^" .. LIBRARY_DIR .. "([%w_]+)%.lua$"
-- The order a reload runs its work in: modules first, so a library run again builds on the new
-- models; the soldier's folder with them; a bot class after the entities and modules its actions
-- read
local ORDER =
{
	module = 1,
	library = 1,
	included = 1,
	soldier = 1,
	entity = 2,
	nextbot = 3,
	controller = 4
}

local function Before (a, b)
	if ORDER [a.kind] ~= ORDER [b.kind] then return ORDER [a.kind] < ORDER [b.kind] end
	return a.path < b.path
end

-- What a reload of c runs once, however many of its files changed: a library's server root, a
-- folder entity's init.lua, a bot class, the soldier's folder, a library; nil for what runs once a
-- file.
local function Once (c)
	return c.kind == "controller" and "controller " .. c.name or c.kind == "entity" and "entity " .. c.class
		or c.kind == "nextbot" and "nextbot " .. c.root .. c.class or c.kind == "soldier" and "soldier"
		or c.kind == "library" and "library " .. c.name or c.kind == "included" and "included " .. c.name or nil
end

local Classify

-- The files that include path (a LUA path): the gamemode's entities', its NextBotPlayer classes'
-- and its libraries' whose text names it, each what reloading it means, once each, in the
-- reload's order.
local function Includers (path)
	local quoted, files = "\"" .. path .. "\"", Files (ENTITIES)
	for _, root in ipairs (nextbot2.player.Roots (gmod.GetGamemode ())) do Files (root, files) end
	Files (ROOT .. "includes/",        files)
	Files (ROOT .. "battle_brawlers/", files)
	local includers, seen = {}, {}
	for _, source in ipairs (files) do
		local text = file.Read (source, "LUA")
		if text and string.find (text, quoted, 1, true) then
			local c = Classify (source)
			c.path = source
			local once = Once (c) or source
			if not seen [once] then
				seen [once] = true
				includers [#includers + 1] = c
			end
		end
	end
	table.sort (includers, Before)
	return includers
end

-- What each reload is of, by kind and name: "entity npc_nextsoldier", "controller battle_brawlers".
local function Names (list)
	local names = {}
	for i, c in ipairs (list) do names [i] = c.kind .. " " .. (c.class or c.name or c.path) end
	return names
end

-- A file of a Wetsands library with a folder (includes/<name>.lua and includes/<name>/) or of the
-- war's unit (battle_brawlers/), by its path under the gamemode's root: its root and server files
-- run its server root again, its client and shared files are refused, its others are modules. nil
-- for any other file (includes/modules/, a games namespace, which has an index).
local function LibraryFile (rel)
	local root = string.match (rel, "^includes/([%w_]+)%.lua$")
	if root then
		if not file.Exists (ROOT .. "includes/" .. root .. "/sv.lua", "LUA") then return nil end
		return { kind = "controller", name = root }
	end
	local folder, rest = string.match (rel, "^(battle_brawlers)/(.+)%.lua$")
	if not folder then
		folder, rest = string.match (rel, "^includes/([%w_]+)/(.+)%.lua$")
		if not folder or folder == "modules" or folder == "extensions" then return nil end
		if file.Exists (ROOT .. "includes/" .. folder .. "/sh_init.lua", "LUA") then return nil end
	end
	if rest == "sv" or string.match (rest, "^sv_[^/]+$") then return { kind = "controller", name = folder } end
	if rest == "sh" or rest == "cl" or string.match (rest, "^[sc][hl]_[^/]+$") then
		return { kind = "refused", why = "a client or shared file: clients keep what they were sent; dev.run" }
	end
	local prefix = folder == "battle_brawlers" and "battle_brawlers." or "includes." .. folder .. "."
	return { kind = "module", name = prefix .. string.gsub (rest, "/", ".") }
end

-- What a changed file is, and what reloading it means.
function Classify (path)
	local nextbot = NextBot (path)
	if nextbot then return nextbot end
	local entity = Entity (path)
	if entity then return entity end
	local trait = string.match (path, TRAIT)
	if trait then
		local includers = Includers (path)
		if #includers == 0 then return { kind = "refused", why = ROOT_FILE } end
		return { kind = "trait", trait = trait, includers = includers }
	end
	if string.sub (path, 1, #ROOT) == ROOT then
		local own = LibraryFile (string.sub (path, #ROOT + 1))
		if own then return own end
	end
	local included = string.match (path, INCLUDED_FILE)
	if included then return { kind = "included", name = included } end
	local part = string.match (path, INCLUDED_PART)
	if part and not NOT_PARTS [string.match (part, "^[%w_]+")] then return { kind = "included", name = part } end
	local soldierFile = string.match (path, SOLDIER_FILE)
	if soldierFile then return { kind = "soldier", name = SOLDIER_MODULES .. soldierFile } end
	local tree = string.match (path, "^[%w_]+/")
	if tree == FOUNDATION or tree == NEXTSOLDIER or tree == WARTACTICS then
		if string.match (path, "_init%.lua$") or string.match (path, "_index%.lua$") then
			return { kind = "refused", why = "a namespace's index runs with the loader; changelevel, or dev.run" }
		end
		return { kind = "module", name = string.gsub (string.gsub (path, "%.lua$", ""), "/", ".") }
	end
	local rel = string.sub (path, #ROOT + 1)
	if string.match (rel, "_index%.lua$") or string.match (rel, "_init%.lua$") then
		return { kind = "refused", why = "a namespace's index runs with the loader; changelevel, or dev.run" }
	end
	local library = string.match (rel, LIBRARY_FILE)
	if library then return { kind = "library", name = library } end
	local namespace, module = string.match (rel, "^includes/extensions/([%w_]+)/(.+)%.lua$")
	if not namespace then namespace, module = string.match (rel, "^includes/([%w_]+)/(.+)%.lua$") end
	if namespace then
		return { kind = "module", name = "games." .. namespace .. "." .. string.gsub (module, "/", ".") }
	end
	return { kind = "refused", why = ROOT_FILE }
end

-- Class tables a module keeps in upvalues, by upvalue name: every table
-- whose __index is itself, reached from the module's functions and from
-- those classes' own methods.
local function Classes (functions)
	local classes, seen, queue = {}, {}, {}
	for _, fn in pairs (functions) do queue [#queue + 1] = fn end
	while #queue > 0 do
		local fn = table.remove (queue)
		if not seen [fn] and debug.getinfo (fn, "S").what ~= "C" then
			seen [fn] = true
			for i = 1, math.huge do
				local name, value = debug.getupvalue (fn, i)
				if name == nil then break end
				if type (value) == "table" and rawget (value, "__index") == value and not classes [name] then
					classes [name] = value
					for _, method in pairs (value) do
						if type (method) == "function" then queue [#queue + 1] = method end
					end
				elseif type (value) == "function" then
					queue [#queue + 1] = value
				end
			end
		end
	end
	return classes
end

local function FunctionsOf (module)
	local list = {}
	for key, value in pairs (module) do
		if type (value) == "function" then list [key] = value end
	end
	return list
end

local function ReloadModule (name)
	local module = package.loaded [name]
	if module == nil then return { skipped = name .. " is not loaded on this map" } end
	local old = Classes (FunctionsOf (module))
	local chunk = CompileFile (WS.ModuleFile (name))
	if not isfunction (chunk) then dev.Fail (name .. " did not compile; see the console") end
	setfenv (chunk, CHUNK_ENV) (name)
	local patched = {}
	for className, fresh in pairs (Classes (FunctionsOf (package.loaded [name]))) do
		local stale = old [className]
		if stale and stale ~= fresh then
			for key, value in pairs (fresh) do
				if type (value) == "function" then stale [key] = value end
			end
			patched [#patched + 1] = className
		end
	end
	table.sort (patched)
	return { module = name, classes = patched }
end

-- Every module of the soldier's folder this map has loaded, in name order.
local function ReloadSoldier ()
	local names = {}
	for name in pairs (package.loaded) do
		if string.sub (name, 1, #SOLDIER_MODULES) == SOLDIER_MODULES then names [#names + 1] = name end
	end
	table.sort (names)
	local classes = {}
	for _, name in ipairs (names) do
		for _, class in ipairs (ReloadModule (name).classes) do classes [#classes + 1] = class end
	end
	return { soldier = names, classes = classes }
end

-- A library's file run again as the gamemode's root included it: among the globals.
local function ReloadLibrary (library)
	local name = library.name
	if package.loaded [name] == nil then return { skipped = name .. " is not loaded on this map" } end
	local path = ROOT .. LIBRARY_DIR .. name .. ".lua"
	local chunk = CompileFile (path)
	if not isfunction (chunk) then dev.Fail (path .. " did not compile; see the console") end
	chunk ()
	return { library = name }
end

-- A plain library run again into the table GAMEMODE:Include handed out.
local function ReloadIncluded (included)
	local name = included.name
	if gmod.GetGamemode ():ReloadLibrary (name) == nil then
		return { skipped = name .. " has not been included on this map" }
	end
	return { included = name }
end

-- A library's live table and its server root, or nil where this map has not included it: the war's
-- director, registered by its unit's root, or what GAMEMODE:Include handed out.
local function LiveController (name)
	if name == "battle_brawlers" then return battle_brawlers.FindDirector (), "battle_brawlers/sv.lua" end
	-- No other library keeps a server root: what ran the game from includes/<name>/sv.lua is a
	-- part of the gameplay unit (gameplay_system.<Part>), which this reload does not adopt yet
	-- (docs/wetsands-features-retirement-plan.md).
	return nil
end

local function ReloadController (name)
	local controller, root = LiveController (name)
	if controller == nil then
		return { skipped = name .. " has no server root to reload: only battle_brawlers keeps one, while it runs" }
	end
	local path = WS.LoaderFile (root)
	local source, count = string.gsub (file.Read (path, "LUA"), ADOPT_FROM, ADOPT_TO, 1)
	if count ~= 1 then dev.Fail (path .. " has no `local Controller = {` for the reload to adopt") end
	local env = setmetatable (
		{
			__dev_adopt = function (fresh)
				for key, value in pairs (fresh) do
					if controller [key] == nil then controller [key] = value end
				end
				return controller
			end
		},
		{
			__index = _G,
			__newindex = _G
		}
	)
	local chunk = CompileString (source, SOURCE_PREFIX .. path, false)
	if not isfunction (chunk) then dev.Fail (path .. " did not compile: " .. tostring (chunk)) end
	local returned = setfenv (chunk, env) ()
	if returned ~= controller then dev.Fail (path .. " returned a controller other than the live one") end
	return { controller = name }
end

-- fn (include or AddCSLuaFile) finding a name in folder (a LUA path) first, as GMod's own does for
-- a file its loader ran: a chunk compiled here has no folder GMod knows.
local function Beside (folder, fn)
	return function (name, ...)
		if name and file.Exists (folder .. name, "LUA") then return fn (folder .. name, ...) end
		return fn (name, ...)
	end
end

local function ReloadEntity (entity)
	local class, path = entity.class, entity.file
	if not scripted_ents.GetStored (class) then return { skipped = class .. " is not registered" } end
	local chunk = CompileFile (path)
	if not isfunction (chunk) then dev.Fail (path .. " did not compile; see the console") end
	if entity.folder then
		local folder = string.match (path, "^(.*/)")
		local files =
		{
			include = Beside (folder, include),
			AddCSLuaFile = Beside (folder, AddCSLuaFile)
		}
		setfenv (chunk, setmetatable (files, { __index = _G, __newindex = _G }))
	end
	local previous = ENT
	ENT = { Folder = "entities/" .. class }
	local ran, err = pcall (chunk)
	local filled = ENT
	ENT = previous
	if not ran then dev.Fail (path .. ": " .. tostring (err)) end
	scripted_ents.Register (filled, class)
	if entity.folder then return { entity = class, note = FOLDER_CLIENTS } end
	return { entity = class, clients = dev.run_entity_on_clients (path) }
end

-- GMod's files as nextbot2.player's loader (its LOADER port): the server's alone.
local NEXTBOT_LOADER =
{
	Find = function (dir) return file.Find (dir .. "*", "LUA") end,
	Include = function (path) return include (path) end
}

local function Has (root, class)
	local files, folders = NEXTBOT_LOADER.Find (root)
	for _, name in ipairs (files) do
		if name == class .. ".lua" then return true end
	end
	for _, name in ipairs (folders) do
		if name == class then return true end
	end
	return false
end

-- A class loads from its root unless a later root has it too: the bots run that one.
local function ReloadNextBot (nextbot)
	local class, root = nextbot.class, nextbot.root
	local roots, after = nextbot2.player.Roots (gmod.GetGamemode ()), false
	for _, other in ipairs (roots) do
		if after and Has (other, class) then return { skipped = class .. " in " .. root .. " is replaced by " .. other } end
		if other == root then after = true end
	end
	nextbot2.player.LoadClass (NEXTBOT_LOADER, root, class)
	return { nextbot = class }
end

local RELOAD =
{
	module = function (c) return ReloadModule (c.name) end,
	controller = function (c) return ReloadController (c.name) end,
	soldier = ReloadSoldier,
	library = ReloadLibrary,
	included = ReloadIncluded,
	entity = ReloadEntity,
	nextbot = ReloadNextBot
}
local function Ms (since) return math.Round ((SysTime () - since) * 1000, 1) end

function dev.reload (opts)
	Paths ()
	opts = opts or {}
	local started = SysTime ()
	local result =
	{
		reloaded = {},
		skipped = {},
		refused = {},
		traits = {},
		timings = {}
	}
	local step = SysTime ()
	local state = dev.capture ()
	result.timings.capture_ms = Ms (step)

	step = SysTime ()
	-- the disk changed since vfs last looked: GMod gives no notice of it
	vfs.ClearCache ()
	local changed, stamps
	if opts.files then
		-- named: no scan (reading every file's time costs ~0.5 ms a file under CrossOver)
		changed, stamps = {}, live.stamps
		for _, path in ipairs (opts.files) do
			local luaPath, why = LuaPath (path)
			if luaPath then
				changed [#changed + 1] = luaPath
				stamps [luaPath] = file.Time (luaPath, "LUA")
			else
				result.refused [#result.refused + 1] = why
			end
		end
	else
		changed, stamps = Changed ()
	end
	result.timings.scan_ms = Ms (step)

	step = SysTime ()
	-- a library's files run its root once, a folder entity's its init.lua once, a trait's includers
	-- each once with the rest
	local work, queued = {}, {}
	local function Queue (c)
		local once = Once (c)
		if c.kind == "refused" then
			result.refused [#result.refused + 1] = c.path .. ": " .. c.why
		elseif once then
			if not queued [once] then
				queued [once] = true
				work [#work + 1] = c
			end
		else
			work [#work + 1] = c
		end
	end
	for _, path in ipairs (changed) do
		local c = Classify (path)
		c.path = path
		if c.kind == "trait" then
			result.traits [#result.traits + 1] = { trait = c.trait, includers = Names (c.includers) }
			for _, includer in ipairs (c.includers) do Queue (includer) end
		elseif c.kind == "soldier" and package.loaded [c.name] == nil then
			-- nothing loaded has changed for it; a loaded file of the folder changed with it reloads them
			result.skipped [#result.skipped + 1] = c.name .. " is not loaded on this map"
		else
			Queue (c)
		end
	end
	table.sort (work, Before)
	for _, c in ipairs (work) do
		local done = RELOAD [c.kind] (c)
		if done.skipped then result.skipped [#result.skipped + 1] = done.skipped else result.reloaded [#result.reloaded + 1] = done end
	end
	live.stamps = stamps
	result.timings.reload_ms = Ms (step)

	local function Restore ()
		local applyStep = SysTime ()
		result.apply = dev.apply (state)
		result.timings.apply_ms = Ms (applyStep)
		-- what the reloaded code looks up next is asked of the disk, not of what the reload listed
		vfs.ClearCache ()
		result.timings.total_ms = Ms (started)
		result.ok = #result.refused == 0 and result.apply.ok
		dev.last_reload = result
		print (string.format ("dev_reload: %d reloaded, %d refused, restored in %s ms", #result.reloaded, #result.refused, result.timings.total_ms))
		return result
	end

	if opts.cleanup then
		step = SysTime ()
		dev.Rounds ():CleanUpMap ()
		result.timings.cleanup_ms = Ms (step)
		result.pending = true
		dev.last_reload = result
		timer.Simple (CLEANUP_SETTLE, function ()
			result.pending = nil
			Restore ()
		end)
		return result
	end
	return Restore ()
end

-- The files a reload would take now, and what it would do with each.
function dev.reload_plan ()
	Paths ()
	vfs.ClearCache ()
	local changed = Changed ()
	local plan = {}
	for _, path in ipairs (changed) do
		local c = Classify (path)
		local detail = c.why or c.includers and table.concat (Names (c.includers), ", ")
		plan [#plan + 1] = path .. ": " .. c.kind .. (detail and (" (" .. detail .. ")") or "")
	end
	return plan
end

-- Changes count from the map's load: the gamemode ran the files as they were then.
dev.WhenReady ("reload", function ()
	if not live.stamps then live.stamps = Stamps () end
end)

dev.Command ("dev_reload", function (args)
	local opts = { cleanup = args [1] == "cleanup" }
	local first = opts.cleanup and 2 or 1
	if args [first] then opts.files = { unpack (args, first) } end
	return dev.reload (opts)
end, "dev_reload [cleanup] [files...]: capture, load the changed Lua again, restore")
dev.Command ("dev_reload_plan", function () return dev.reload_plan () end, "the changed files a dev_reload would take")
