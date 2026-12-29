-- What the server sends clients: system.realms' ClientFiles over the real tree sends every file
-- under foundation/, includes/, wartactics/, battle_brawlers/ and vendor/ except server ones
-- (sv.lua, sv_*), an entity's or a weapon's files are those its own AddCSLuaFile lines send, and
-- every module a file a client runs requires is itself sent.
local T = dofile ("tests/harness.lua")
local Realms = system.realms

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

local shipped = Realms.ClientFiles (DiskPort, Realms.CLIENT_DIRS)
local bootstrap = { ["cl_init.lua"] = true, ["init.lua"] = true, ["shared.lua"] = true, ["shared_loader.lua"] = true }
for _, name in ipairs (Names (T.ROOT, "f")) do
	if not bootstrap [name] and name:match ("%.lua$") and Realms.Ships (name) then shipped [#shipped + 1] = name end
end
table.sort (shipped)
local ships = Set (shipped)

T.test ("the files clients need are sent", function ()
	for _, path in ipairs (
		{
			"includes/localization.lua",
			"includes/gameplay/teams.lua",
			"includes/extensions/world/snapshot.lua"
		}
	) do
		T.eq (ships [path], true, path)
	end
end)

T.test ("no server file is sent", function ()
	local server = {}
	for _, path in ipairs (shipped) do
		if Realms.Realm (Basename (path)) == Realms.SERVER then server [#server + 1] = path end
	end
	T.eq (table.concat (server, ", "), "", "server files sent")
end)

-- The rule: every file under foundation/, includes/ (the games namespaces and the libraries),
-- wartactics/, battle_brawlers/ and vendor/ but the server's, and the root's modules but the
-- server's and the bootstrap. The war's root stays on the server.
T.test ("the sent set is every file of the client folders and the root but the server's", function ()
	local expected = {}
	local function Add (path)
		if Realms.Realm (Basename (path)) ~= Realms.SERVER then expected [path] = true end
	end
	for _, path in ipairs (LuaFilesUnder (T.File ("foundation/"), T.ADDON_TREES.foundation)) do Add (path) end
	for _, path in ipairs (LuaFilesUnder (T.File ("wartactics/"), T.ADDON_TREES.wartactics)) do Add (path) end
	for _, dir in ipairs ({ "includes/", "battle_brawlers/", "vendor/" }) do
		for _, path in ipairs (LuaFilesUnder (T.ROOT .. dir, T.ROOT)) do Add (path) end
	end
	for _, name in ipairs (Names (T.ROOT, "f")) do
		if not bootstrap [name] and name:match ("%.lua$") then Add (name) end
	end
	T.eq (expected ["battle_brawlers/sv.lua"], nil,                                    "the war's root stays")
	T.eq (table.concat (shipped, "\n"),        table.concat (Sorted (expected), "\n"), "sent set")
end)

-- An entity's or a weapon's files clients are sent, of those under root (the paths relative to
-- it): a file calling AddCSLuaFile () itself, and each file beside it that it names
-- (AddCSLuaFile ("model.lua")). A model beside its entity is sent by such a line or stays the
-- server's.
local function SentEntityFiles (root)
	local sent = {}
	for _, path in ipairs (LuaFilesUnder (root, root)) do
		local code = Read (root .. path):gsub ("%-%-[^\n]*", "")
		if code:find ("AddCSLuaFile%s*%(%s*%)") then sent [path] = true end
		local folder = path:match ("^(.*/)") or ""
		for name in code:gmatch ("AddCSLuaFile%s*%(%s*\"([%w_/.]+)\"%s*%)") do sent [folder .. name] = true end
	end
	return sent
end

-- What a client runs of a file's text: all of it, or what comes before a top-level block that
-- sends clients away (`if CLIENT then return end`, or one ending in `return`).
local function ClientPart (text)
	local from, to = ("\n" .. text):find ("\nif CLIENT then return end")
	if not from then
		from = ("\n" .. text):find ("\nif CLIENT then\n")
		if from then
			to = select (2, ("\n" .. text):find ("\n\treturn\nend", from, true))
			local closed = ("\n" .. text):find ("\nend", from, true)
			-- the block's own end is the one after its return
			if not to or closed ~= to - 3 then return text end
		end
	end
	if not to then return text end
	return text:sub (1, to - 1)
end

-- Every module a file a client may run uses (any shipped file, and every
-- entity and weapon file clients are sent, up to where it sends them away), by a literal require
-- or by its global, is shipped, so neither a server part nor a missing file is loaded on a client.
T.test ("every module a shipped file or an entity uses is shipped", function ()
	local sources = {}
	for _, path in ipairs (shipped) do sources [#sources + 1] = { path, T.File (path), Read (T.File (path)) } end
	for path in pairs (SentEntityFiles (ENTITIES)) do
		ships ["entities/" .. path] = true
		sources [#sources + 1] = { "../entities/" .. path, ENTITIES .. path, ClientPart (Read (ENTITIES .. path)) }
	end
	for path in pairs (SentEntityFiles (ADDON_ENTITIES)) do
		sources [#sources + 1] = { "entities/" .. path, ADDON_ENTITIES .. path, ClientPart (Read (ADDON_ENTITIES .. path)) }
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
	-- are sent as every file under battle_brawlers/ not named sv* is, and only its server files require
	-- them (sv_report.lua; sv_war.lua and sv_field.lua, the scenarios), so no client reaches the
	-- require. Any other shipped file naming the folder fails here.
	local SOLDIER_FOLDER = "^entities/soldier/"
	-- The folder's own files and the bot players' classes (entities/nextbots/) are sent to no one,
	-- nor is the file npc_nextsoldier makes its intention in (its init.lua sends shared.lua and
	-- cl_init.lua alone).
	local SERVER_READERS =
	{
		"^battle_brawlers/inspect%.lua$", "^battle_brawlers/scenario/[%w_]+%.lua$", "^%.%./entities/soldier/",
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
		for _, name in ipairs (T.Uses (source [3])) do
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
