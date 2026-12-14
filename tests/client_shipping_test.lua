-- What the server sends clients: Features.ClientFiles over the real tree sends every file under
-- foundation/, includes/, features/ and vendor/ except server ones (sv.lua, sv_*), and every
-- module a shipped file requires is itself shipped.
local T = dofile ("tests/harness.lua")
local Features = system.features

local ENTITIES = T.ROOT .. "../entities/"
local ADDON_ENTITIES = T.ADDON_TREES.nextsoldier .. "entities/" -- NextSoldier's base entities
local LUA = "%.lua$"

-- The lines a shell command prints.
local function Lines (command)
	local pipe = assert (io.popen (command))
	local lines = {}
	for line in pipe:lines () do lines [#lines + 1] = line end
	pipe:close ()
	return lines
end

-- The names directly inside folder (a path ending in "/") of one find -type.
local function Names (folder, type)
	local names = {}
	for _, path in ipairs (Lines ("find " .. folder .. " -mindepth 1 -maxdepth 1 -type " .. type)) do
		names [#names + 1] = path:sub (#folder + 1)
	end
	return names
end

-- Every .lua file under folder, any depth, as paths relative to strip.
local function LuaFilesUnder (folder, strip)
	local paths = {}
	for _, path in ipairs (Lines ("find " .. folder .. " -name '*.lua'")) do
		paths [#paths + 1] = path:sub (#strip + 1)
	end
	return paths
end

-- The real tree, as file.Find would see it through the loader's paths
-- (WS.LoaderFile: NextSoldier's folder is its addon's).
local DiskPort = {}
function DiskPort:Find (dir)
	return Names (T.File (dir), "f"), Names (T.File (dir), "d")
end

local function Set (list)
	local set = {}
	for _, item in ipairs (list) do set [item] = true end
	return set
end

local function Sorted (set)
	local list = {}
	for item in pairs (set) do list [#list + 1] = item end
	table.sort (list)
	return list
end

local function Basename (path)
	return path:match ("([^/]+)$")
end

local function Read (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local shipped = Features.ClientFiles (DiskPort, Features.CLIENT_DIRS)
local bootstrap = { ["cl_init.lua"] = true, ["init.lua"] = true, ["shared.lua"] = true, ["shared_loader.lua"] = true }
for _, name in ipairs (Names (T.ROOT, "f")) do
	if not bootstrap [name] and name:match ("%.lua$") and Features.Ships (name) then shipped [#shipped + 1] = name end
end
table.sort (shipped)
local ships = Set (shipped)

T.test ("the files clients need are sent", function ()
	for _, path in ipairs (
		{
			"features/tag/model.lua",
			"includes/sound_paths.lua",
			"features/capture/cl.lua",
			"includes/gameplay/teams.lua",
			"includes/extensions/list/drawlist.lua"
		}
	) do
		T.eq (ships [path], true, path)
	end
end)

T.test ("no server file is sent", function ()
	local server = {}
	for _, path in ipairs (shipped) do
		if Features.Realm (Basename (path)) == Features.SERVER then server [#server + 1] = path end
	end
	T.eq (table.concat (server, ", "), "", "server files sent")
end)

-- init.lua's former rule: all of foundation/, includes/, each feature's
-- sh.lua and cl.lua, and root sh_* and cl_* files. The new rule adds the
-- modules (the files under features/ and at the root with no realm),
-- the features' client and shared parts, and the vendored libraries.
T.test ("the sent set is the old rule's set plus the feature and ws modules", function ()
	local expected = Set (LuaFilesUnder (T.File ("foundation/"), T.ADDON_TREES.foundation))
	for _, path in ipairs (LuaFilesUnder (T.ROOT .. "includes/", T.ROOT)) do expected [path] = true end
	for _, path in ipairs (LuaFilesUnder (T.File ("wartactics/"), T.ADDON_TREES.wartactics)) do expected [path] = true end
	for _, name in ipairs (Names (T.ROOT .. Features.ROOT, "d")) do
		for _, part in ipairs (Features.CLIENT_PARTS) do
			local path = Features.PartPath (name, part)
			local file = io.open (T.ROOT .. path)
			if file then
				file:close ()
				expected [path] = true
			end
		end
	end
	for _, name in ipairs (Names (T.ROOT, "f")) do
		if not bootstrap [name] and name:match ("%.lua$") and Features.Ships (name) then expected [name] = true end
	end
	for _, dir in ipairs ({ Features.ROOT }) do
		for _, path in ipairs (LuaFilesUnder (T.ROOT .. dir, T.ROOT)) do
			if Features.Realm (Basename (path)) == nil then expected [path] = true end
		end
	end
	-- a feature's client and shared parts beside its roots (rounds' cl_limits)
	for _, path in ipairs (LuaFilesUnder (T.ROOT .. Features.ROOT, T.ROOT)) do
		local realm = Features.Realm (Basename (path))
		if realm == Features.CLIENT or realm == Features.SHARED then expected [path] = true end
	end
	-- vendored libraries, every file (docs/vendor.md)
	for _, path in ipairs (LuaFilesUnder (T.ROOT .. "vendor/", T.ROOT)) do expected [path] = true end
	T.eq (table.concat (shipped, "\n"), table.concat (Sorted (expected), "\n"), "sent set")
end)

-- Every module a file a client may run uses (any shipped file, and every
-- entity and weapon file), by a literal require or by its global, is
-- shipped, so neither a server part nor a missing file is loaded on a client.
T.test ("every module a shipped file or an entity uses is shipped", function ()
	local sources = {}
	for _, path in ipairs (shipped) do sources [#sources + 1] = { path, T.File (path) } end
	for _, path in ipairs (LuaFilesUnder (ENTITIES, ENTITIES)) do
		sources [#sources + 1] = { "../entities/" .. path, ENTITIES .. path }
	end
	for _, path in ipairs (LuaFilesUnder (ADDON_ENTITIES, ADDON_ENTITIES)) do
		sources [#sources + 1] = { "entities/" .. path, ADDON_ENTITIES .. path }
	end
	-- NextBot2 and NextSoldier send their own, a Load line a file (nextbot2/sh_init.lua,
	-- nextsoldier/sh_init.lua)
	for module in pairs (T.Published.global) do
		if module:match ("^nextbot2%.") or module:match ("^nextsoldier%.") then
			ships [module:gsub ("%.", "/") .. ".lua"] = true
		end
	end
	-- a binary module a server requires by name (foundation/sh_init.lua's), no Lua file
	local BINARIES = { foundation = true }
	-- The soldier's folder (entities/soldier/) is the server's alone. The war's models that read it
	-- are sent as every file under features/ not named sv* is, and only its server files require
	-- them (sv_report.lua; sv_war.lua and sv_field.lua, the scenarios), so no client reaches the
	-- require. Any other shipped file naming the folder fails here.
	local SOLDIER_FOLDER = "^entities/soldier/"
	-- The folder's own files and the bot players' classes (entities/nextbots/) are sent to no one,
	-- nor is the file npc_nextsoldier makes its intention in (its init.lua sends shared.lua and
	-- cl_init.lua alone).
	local SERVER_READERS =
	{
		"^features/aiwar/inspect%.lua$", "^features/aiwar/scenario/[%w_]+%.lua$", "^%.%./entities/soldier/",
		"^%.%./entities/nextbots/", "^%.%./entities/entities/npc_nextsoldier/behavior/sv_intention%.lua$"
	}
	local function IsServerReader (path)
		for _, pattern in ipairs (SERVER_READERS) do
			if path:match (pattern) then return true end
		end
		return false
	end
	local unshipped = {}
	for _, source in ipairs (sources) do
		for _, name in ipairs (T.Uses (Read (source [2]))) do
			if BINARIES [name] then goto continue end
			local target
			if name:match ("^games%.") or name:match ("^includes%.") then
				target = T.Path (name):sub (#T.ROOT + 1)
			else
				target = name:gsub ("%.", "/") .. ".lua"
			end
			if target:match (SOLDIER_FOLDER) and IsServerReader (source [1]) then goto continue end
			if not ships [target] then unshipped [#unshipped + 1] = source [1] .. " -> " .. target end
			::continue::
		end
	end
	T.eq (table.concat (unshipped, ", "), "", "requires of unshipped files")
end)

T.finish ()
