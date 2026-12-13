-- vfs (addons/vfs): named mounts over GMod's file system. A mount table resolves virtual paths
-- (A/sv_lanes.lua) to real ones by path ID, reads the disk through a file port, and caches what it
-- looks up: resolutions by the table's version, existence and listings for a term on a clock port.
-- Run over a fake port holding a disk in memory, which counts what it is asked.
local T = dofile ("tests/harness.lua")
local Vfs = T.require ("vfs")

local function Raises (fn, ...)
	local ok, err = pcall (fn, ...)
	T.eq (ok, false, "raises")
	return tostring (err)
end

local function Mentions (text, part, what)
	T.eq (text:find (part, 1, true) ~= nil, true, (what or part) .. " in: " .. text)
end

local function Joined (list) return table.concat (list, " ") end

-- A disk: path ID -> { real path -> text }. Its folders are what its files' paths pass through.
local DISK =
{
	LUA =
	{
		["wetsands/gamemode/sh_core.lua"] = "core",
		["wetsands/gamemode/features/aiwar/sv_lanes.lua"] = "lanes",
		["wetsands/gamemode/features/aiwar/sv.lua"] = "war",
		["wetsands/gamemode/features/aiwar/nextsoldier/behaviors.lua"] = "behaviors",
		["wetsands/gamemode/features/aiwar/nextsoldier/actions/b.lua"] = "b",
		["wetsands/gamemode/features/aiwar/ambush/a.lua"] = "a",
		["nextbot2/player.lua"] = "player"
	},
	GAME = { ["gamemodes/wetsands/gamemode/sh_core.lua"] = "core" },
	MOD = { ["addons/nextsoldier/native/src/lib.rs"] = "rust", ["addons/nextsoldier/lua/nextbot2/player.lua"] = "player" }
}

local function FakePort (disk)
	local port = { asked = {}, included = {}, sent = {} }
	local function Count (method) port.asked [method] = (port.asked [method] or 0) + 1 end
	local function IsFolder (path, pathId)
		local folder = path:gsub ("/$", "") .. "/"
		for real in pairs (disk [pathId] or {}) do
			if real:sub (1, #folder) == folder then return true end
		end
		return false
	end
	function port:Find (pattern, pathId)
		Count ("Find")
		local dir, name = pattern:match ("^(.-)([^/]*)$")
		local matcher = "^" .. name:gsub ("%.", "%%."):gsub ("%*", ".*") .. "$"
		local files, folders, seen = {}, {}, {}
		for real in pairs (disk [pathId] or {}) do
			local rest = real:sub (1, #dir) == dir and real:sub (#dir + 1)
			local first = rest and rest:match ("^[^/]+")
			if first and first:match (matcher) and not seen [first] then
				seen [first] = true
				local list = rest == first and files or folders
				list [#list + 1] = first
			end
		end
		return files, folders
	end
	function port:Read (path, pathId)
		Count ("Read")
		return (disk [pathId] or {}) [path]
	end
	function port:Exists (path, pathId)
		Count ("Exists")
		return (disk [pathId] or {}) [path] ~= nil or IsFolder (path, pathId)
	end
	function port:IsDir (path, pathId)
		Count ("IsDir")
		return IsFolder (path, pathId)
	end
	function port:Time (path, pathId)
		Count ("Time")
		return (disk [pathId] or {}) [path] and 7 or 0
	end
	function port:Include (path)
		port.included [#port.included + 1] = path
		return "ran " .. path
	end
	function port:AddCSLuaFile (path) port.sent [#port.sent + 1] = path end
	function port:Asked (method) return port.asked [method] or 0 end
	return port
end

local function FakeClock ()
	local clock = { now = 0 }
	function clock:Now () return self.now end
	return clock
end

local POLICY = { resolveCapacity = 8, lookupCapacity = 8, lookupTerm = 10, missingTerm = 2 }

local G = { LUA = "wetsands/gamemode/", GAME = "gamemodes/wetsands/gamemode/" }

-- A table with the game's own shapes of mount: a gamemode's roots, an alias, a repo root under MOD
-- and the LUA root beside it.
local function Mounted (policy, disk)
	local port, clock = FakePort (disk or DISK), FakeClock ()
	local fs = Vfs.New (port, clock, policy or POLICY)
	fs:AddMount ("G",      G)
	fs:AddMount ("A",      "G/features/aiwar/")
	fs:AddMount ("NB",     { MOD = "addons/nextsoldier/" })
	fs:AddMount ("NB/lua", { LUA = "" })
	return fs, port, clock
end

T.test ("a virtual path resolves to its mount's root for each path ID", function ()
	local fs = Mounted ()
	local real, pathId = fs:ResolvePath ("G/sh_core.lua", "LUA")
	T.eq (real,   "wetsands/gamemode/sh_core.lua", "LUA path")
	T.eq (pathId, "LUA",                           "its path ID")
	real, pathId = fs:ResolvePath ("G/sh_core.lua", "GAME")
	T.eq (real,                                           "gamemodes/wetsands/gamemode/sh_core.lua", "GAME path")
	T.eq (pathId,                                         "GAME",                                    "its path ID")
	T.eq (fs:ResolvePath ("NB/native/src/lib.rs", "MOD"), "addons/nextsoldier/native/src/lib.rs",    "MOD path")
	T.eq (fs:ResolvePath ("G"),                           "wetsands/gamemode/",                      "the mount itself")
	T.eq (fs:ResolvePath ("G/"),                          "wetsands/gamemode/",                      "its folder")
end)

T.test ("the longest mounted prefix wins", function ()
	local fs = Mounted ()
	local real, pathId = fs:ResolvePath ("NB/lua/nextbot2/player.lua")
	T.eq (real,                             "nextbot2/player.lua",           "NB/lua over NB")
	T.eq (pathId,                           "LUA",                           "its path ID")
	T.eq (fs:ResolvePath ("NB/luau/x.lua"), "addons/nextsoldier/luau/x.lua", "a prefix ends at a segment")
end)

T.test ("with a path ID, the longest mounted prefix that has a root under it", function ()
	local fs = Mounted ()
	local real, pathId = fs:ResolvePath ("NB/lua/nextbot2/player.lua", "MOD")
	T.eq (real,   "addons/nextsoldier/lua/nextbot2/player.lua", "NB's, NB/lua having no MOD root")
	T.eq (pathId, "MOD",                                        "its path ID")
	Mentions (Raises (fs.ResolvePath, fs, "NB/lua/nextbot2/player.lua", "GAME"), "NB/lua has no GAME root")
	for vpath in fs:WalkFiles ("NB/", "MOD") do T.eq (fs:Exists (vpath, "MOD"), true, vpath .. " walked, then read") end
end)

T.test ("without a path ID, the first the mount has in PATH_ORDER", function ()
	local fs = Mounted ()
	T.eq (Joined (Vfs.PATH_ORDER), "LUA GAME MOD", "the order")
	local _, pathId = fs:ResolvePath ("G/sh_core.lua")
	T.eq (pathId, "LUA", "a mount with LUA and GAME")
	_, pathId = fs:ResolvePath ("NB/addon.json")
	T.eq (pathId, "MOD", "a mount with MOD alone")
	fs:AddMount ("D", { GAME = "data/", MOD = "data/" })
	_, pathId = fs:ResolvePath ("D/x.txt")
	T.eq (pathId, "GAME", "GAME before MOD")
end)

T.test ("an alias is flattened into the roots of the mount it names", function ()
	local fs = Mounted ()
	T.eq (fs:ResolvePath ("A/sv_lanes.lua", "LUA"),  "wetsands/gamemode/features/aiwar/sv_lanes.lua",           "LUA")
	T.eq (fs:ResolvePath ("A/sv_lanes.lua", "GAME"), "gamemodes/wetsands/gamemode/features/aiwar/sv_lanes.lua", "GAME")
	fs:AddMount ("AN", "A/nextsoldier/")
	local behaviors = "wetsands/gamemode/features/aiwar/nextsoldier/behaviors.lua"
	T.eq (fs:ResolvePath ("AN/behaviors.lua"), behaviors, "an alias of an alias")
end)

T.test ("an alias of an unknown mount is refused", function ()
	local fs = Mounted ()
	Mentions (Raises (fs.AddMount, fs, "X", "Nope/features/"), "Nope")
end)

T.test ("a mount an alias depends on is not removed, nor an unknown one", function ()
	local fs = Mounted ()
	Mentions (Raises (fs.RemoveMount, fs, "G"), "A", "the alias named")
	Mentions (Raises (fs.RemoveMount, fs, "Nope"), "Nope")
	fs:RemoveMount ("A")
	fs:RemoveMount ("G")
	Mentions (Raises (fs.ResolvePath, fs, "G/sh_core.lua"), "G")
end)

T.test ("mounting a name again with the same target does nothing, with another is refused", function ()
	local fs = Mounted ()
	fs:AddMount ("G", { LUA = "wetsands/gamemode/", GAME = "gamemodes/wetsands/gamemode/" })
	fs:AddMount ("A", "G/features/aiwar/")
	T.eq (fs:ResolvePath ("A/sv.lua"), "wetsands/gamemode/features/aiwar/sv.lua", "still mounted")
	Mentions (Raises (fs.AddMount, fs, "G", { LUA = "sandcastle/gamemode/" }), "G")
	Mentions (Raises (fs.AddMount, fs, "A", "G/features/arena/"),              "A")
end)

T.test ("a path that is no virtual path is refused, naming it and why", function ()
	local fs = Mounted ()
	Mentions (Raises (fs.ResolvePath, fs, "Nope/x.lua"),                  "Nope/x.lua")
	Mentions (Raises (fs.ResolvePath, fs, "Nope/x.lua"),                  "no mount")
	Mentions (Raises (fs.ResolvePath, fs, "G/../x.lua"),                  "..")
	Mentions (Raises (fs.ResolvePath, fs, "G/./x.lua"),                   "G/./x.lua")
	Mentions (Raises (fs.ResolvePath, fs, "/G/x.lua"),                    "/G/x.lua")
	Mentions (Raises (fs.ResolvePath, fs, "G\\x.lua"),                    "\\")
	Mentions (Raises (fs.ResolvePath, fs, "NB/native/src/lib.rs", "LUA"), "NB has no LUA root")
	Mentions (Raises (fs.ResolvePath, fs, 5),                             "5")
end)

T.test ("a bad mount name or root is refused", function ()
	local fs = Mounted ()
	Mentions (Raises (fs.AddMount, fs, "lower", { LUA = "x/" }), "lower")
	Mentions (Raises (fs.AddMount, fs, "X/", { LUA = "x/" }),    "X/")
	Mentions (Raises (fs.AddMount, fs, "X", { LUA = "x" }),      "x")
	Mentions (Raises (fs.AddMount, fs, "X", { LUA = "/x/" }),    "/x/")
	Mentions (Raises (fs.AddMount, fs, "X", { lua = "x/" }),     "lua")
	Mentions (Raises (fs.AddMount, fs, "X", {}),                 "X")
	Mentions (Raises (fs.AddMount, fs, "X", 5),                  "X")
end)

T.test ("a path is virtual when it begins as a mount name does", function ()
	local fs = Mounted ()
	T.eq (fs:IsVirtualPath ("A/sv_lanes.lua"),                true,  "upper case")
	T.eq (fs:IsVirtualPath ("Nope/x.lua"),                    true,  "mounted or not")
	T.eq (fs:IsVirtualPath ("wetsands/gamemode/sh_core.lua"), false, "a LUA path")
	T.eq (fs:IsVirtualPath ("addons/nextsoldier/lua/x.lua"),  false, "a repo path")
	T.eq (fs:IsVirtualPath (""),                              false, "nothing")
end)

T.test ("the mounts are listed in name order, each with its roots", function ()
	local fs = Mounted ()
	local names, roots = {}, {}
	for name, mountRoots in fs:ListMounts () do
		names [#names + 1] = name
		roots [name] = mountRoots
	end
	T.eq (Joined (names), "A G NB NB/lua",                     "names")
	T.eq (roots.A.LUA,    "wetsands/gamemode/features/aiwar/", "an alias's roots, flattened")
	T.eq (roots.NB.MOD,   "addons/nextsoldier/",               "a mount's")
	roots.G.LUA = "changed/"
	T.eq (fs:ResolvePath ("G/x.lua"), "wetsands/gamemode/x.lua", "the roots listed are copies")
end)

T.test ("reads go to the port with the real path and path ID", function ()
	local fs = Mounted ()
	T.eq (fs:Read ("A/sv_lanes.lua"),                "lanes", "read, the default path ID")
	T.eq (fs:Read ("G/sh_core.lua", "GAME"),         "core",  "read by path ID")
	T.eq (fs:Read ("G/nope.lua"),                    nil,     "a missing file")
	T.eq (fs:Exists ("A/sv_lanes.lua"),              true,    "exists")
	T.eq (fs:Exists ("A/nope.lua"),                  false,   "does not")
	T.eq (fs:IsDir ("A/nextsoldier"),                true,    "a folder")
	T.eq (fs:IsDir ("A/sv_lanes.lua"),               false,   "a file is none")
	T.eq (fs:Time ("A/sv_lanes.lua"),                7,       "its time")
	T.eq (fs:Exists ("NB/native/src/lib.rs", "MOD"), true,    "under MOD")
end)

T.test ("Find lists a pattern's files and folders by name", function ()
	local fs = Mounted ()
	local files, folders = fs:Find ("A/*")
	table.sort (files)
	table.sort (folders)
	T.eq (Joined (files),   "sv.lua sv_lanes.lua", "files")
	T.eq (Joined (folders), "ambush nextsoldier",  "folders")
	files = fs:Find ("A/sv_*.lua")
	T.eq (Joined (files), "sv_lanes.lua", "a pattern")
	files, folders = fs:Find ("A/nope/*")
	T.eq (#files + #folders, 0, "nothing under a missing folder")
end)

T.test ("WalkFiles yields virtual paths: a folder's files sorted, then its folders sorted", function ()
	local fs = Mounted ()
	local walked = {}
	for vpath in fs:WalkFiles ("A/") do walked [#walked + 1] = vpath end
	T.eq (Joined (walked),
		"A/sv.lua A/sv_lanes.lua A/ambush/a.lua A/nextsoldier/behaviors.lua A/nextsoldier/actions/b.lua", "the walk")
	walked = {}
	for vpath in fs:WalkFiles ("NB/", "MOD") do walked [#walked + 1] = vpath end
	T.eq (Joined (walked), "NB/lua/nextbot2/player.lua NB/native/src/lib.rs", "by path ID, without the folder's slash")
	walked = {}
	for vpath in fs:WalkFiles ("A/nope/") do walked [#walked + 1] = vpath end
	T.eq (#walked, 0, "a missing folder")
end)

T.test ("Include and AddCSLuaFile reach the port with the LUA path", function ()
	local fs, port = Mounted ()
	T.eq (fs:Include ("A/sv_lanes.lua"), "ran wetsands/gamemode/features/aiwar/sv_lanes.lua", "what include returns")
	fs:AddCSLuaFile ("G/sh_core.lua")
	T.eq (port.included [1], "wetsands/gamemode/features/aiwar/sv_lanes.lua", "included")
	T.eq (port.sent [1],     "wetsands/gamemode/sh_core.lua",                 "sent")
	Mentions (Raises (fs.Include, fs, "NB/native/src/lib.rs"), "NB has no LUA root")
end)

T.test ("FindVirtualPath gives the shortest virtual path naming a real one", function ()
	local fs = Mounted ()
	local lanes = "wetsands/gamemode/features/aiwar/sv_lanes.lua"
	T.eq (fs:FindVirtualPath (lanes, "LUA"),                            "A/sv_lanes.lua", "the alias, the shortest")
	T.eq (fs:FindVirtualPath ("wetsands/gamemode/sh_core.lua", "LUA"),  "G/sh_core.lua",  "its mount")
	T.eq (fs:FindVirtualPath ("addons/teamtint/lua/x.lua", "MOD"),      nil,              "under no mount")
	T.eq (fs:FindVirtualPath ("wetsands/gamemode/sh_core.lua", "DATA"), nil,              "a path ID no mount has")
	local cases =
	{
		{ "A/sv.lua", "LUA" },
		{ "G/sh_core.lua", "GAME" },
		{ "NB/native/src/lib.rs", "MOD" },
		{ "A/nextsoldier/", "LUA" }
	}
	for _, case in ipairs (cases) do
		local real, pathId = fs:ResolvePath (case [1], case [2])
		T.eq (fs:FindVirtualPath (real, pathId), case [1], "round trip of " .. case [1])
	end
end)

T.test ("a port or clock missing a method is refused by New", function ()
	local port = FakePort (DISK)
	port.Time = nil
	Mentions (Raises (Vfs.New, port, FakeClock ()),  "Time")
	Mentions (Raises (Vfs.New, FakePort (DISK), {}), "Now")
end)

T.test ("the default policy is defined, and keeps a missing file no longer than a present one", function ()
	local policy = Vfs.DEFAULT_POLICY
	T.defined (policy.resolveCapacity, "resolveCapacity")
	T.defined (policy.lookupCapacity,  "lookupCapacity")
	T.defined (policy.lookupTerm,      "lookupTerm")
	T.defined (policy.missingTerm,     "missingTerm")
	T.eq (policy.missingTerm <= policy.lookupTerm, true, "negative no longer than positive")
	local fs = Vfs.New (FakePort (DISK), FakeClock ())
	fs:AddMount ("G", G)
	T.eq (fs:Exists ("G/sh_core.lua"), true, "a table on the default policy")
end)

T.test ("a policy keeping a missing file longer than a present one is refused", function ()
	local policy = { lookupTerm = 2, missingTerm = 3 }
	Mentions (Raises (Vfs.New, FakePort (DISK), FakeClock (), policy), "missingTerm")
end)

T.test ("a repeated lookup asks the port once", function ()
	local fs, port = Mounted ()
	for _ = 1, 3 do
		T.eq (fs:Exists ("A/sv_lanes.lua"), true,  "exists")
		T.eq (fs:Exists ("A/nope.lua"),     false, "missing")
		T.eq (fs:IsDir ("A/nextsoldier"),   true,  "a folder")
		T.eq (fs:IsDir ("A/sv_lanes.lua"),  false, "no folder")
		local files, folders = fs:Find ("A/*")
		T.eq (#files,   2, "files")
		T.eq (#folders, 2, "folders")
		files = fs:Find ("A/nope/*")
		T.eq (#files, 0, "an empty listing")
	end
	T.eq (port:Asked ("Exists"), 2, "Exists, once a path")
	T.eq (port:Asked ("IsDir"),  2, "IsDir, once a path")
	T.eq (port:Asked ("Find"),   2, "Find, once a pattern")
end)

T.test ("a cached listing is handed out as fresh lists", function ()
	local fs = Mounted ()
	local files = fs:Find ("A/*")
	files [1], files [2] = nil, nil
	T.eq (#fs:Find ("A/*"), 2, "the cache's own is untouched")
end)

T.test ("one path under two path IDs is two lookups", function ()
	local fs, port = Mounted ()
	T.eq (fs:Exists ("G/sh_core.lua", "LUA"),            true,  "LUA")
	T.eq (fs:Exists ("G/sh_core.lua", "GAME"),           true,  "GAME")
	T.eq (fs:Exists ("G/features/aiwar/sv.lua", "GAME"), false, "GAME lacks it")
	T.eq (fs:Exists ("G/features/aiwar/sv.lua", "LUA"),  true,  "LUA has it")
	T.eq (port:Asked ("Exists"),                         4,     "asked for each")
end)

T.test ("Read and Time are never cached", function ()
	local fs, port = Mounted ()
	for _ = 1, 3 do
		fs:Read ("A/sv_lanes.lua")
		fs:Time ("A/sv_lanes.lua")
	end
	T.eq (port:Asked ("Read"), 3, "Read")
	T.eq (port:Asked ("Time"), 3, "Time")
end)

T.test ("a mount added or removed makes a lookup ask again", function ()
	local fs, port = Mounted ()
	fs:Exists ("A/sv_lanes.lua")
	fs:Find ("A/*")
	fs:AddMount ("X", { LUA = "x/" })
	fs:Exists ("A/sv_lanes.lua")
	fs:Find ("A/*")
	T.eq (port:Asked ("Exists"), 2, "Exists after AddMount")
	T.eq (port:Asked ("Find"),   2, "Find after AddMount")
	fs:RemoveMount ("X")
	fs:Exists ("A/sv_lanes.lua")
	T.eq (port:Asked ("Exists"), 3, "Exists after RemoveMount")
	fs:AddMount ("G", G)
	fs:Exists ("A/sv_lanes.lua")
	T.eq (port:Asked ("Exists"), 3, "an identical remount changes nothing")
end)

T.test ("a lookup is asked again once its term has elapsed, a missing file sooner", function ()
	local fs, port, clock = Mounted ()
	fs:Exists ("A/sv_lanes.lua")
	fs:Exists ("A/nope.lua")
	clock.now = POLICY.missingTerm
	fs:Exists ("A/sv_lanes.lua")
	fs:Exists ("A/nope.lua")
	T.eq (port:Asked ("Exists"), 2, "both within their terms")
	clock.now = POLICY.missingTerm + 1
	fs:Exists ("A/sv_lanes.lua")
	fs:Exists ("A/nope.lua")
	T.eq (port:Asked ("Exists"), 3, "the missing one asked again")
	clock.now = POLICY.lookupTerm + 1
	fs:Exists ("A/sv_lanes.lua")
	T.eq (port:Asked ("Exists"), 4, "the present one asked again")
end)

T.test ("a file that appears is found once the missing term has elapsed", function ()
	local disk = { LUA = { ["wetsands/gamemode/a.lua"] = "a" } }
	local fs, _, clock = Mounted (POLICY, disk)
	T.eq (fs:Exists ("G/b.lua"), false, "missing")
	T.eq (#fs:Find ("G/b*"),     0,     "an empty listing")
	disk.LUA ["wetsands/gamemode/b.lua"] = "b"
	T.eq (fs:Exists ("G/b.lua"), false, "still the cached answer")
	clock.now = POLICY.missingTerm + 1
	T.eq (fs:Exists ("G/b.lua"), true, "found")
	T.eq (#fs:Find ("G/b*"),     1,    "listed")
end)

T.test ("ClearCache makes every lookup ask again", function ()
	local fs, port = Mounted ()
	fs:Exists ("A/sv_lanes.lua")
	fs:IsDir ("A/nextsoldier")
	fs:Find ("A/*")
	fs:ClearCache ()
	fs:Exists ("A/sv_lanes.lua")
	fs:IsDir ("A/nextsoldier")
	fs:Find ("A/*")
	T.eq (port:Asked ("Exists"),          2, "Exists")
	T.eq (port:Asked ("IsDir"),           2, "IsDir")
	T.eq (port:Asked ("Find"),            2, "Find")
	T.eq (fs:CountLookups ().lookup.size, 3, "and holds them again")
end)

T.test ("past its capacity the oldest lookup is evicted and asked again", function ()
	local capacity = 2
	local fs, port = Mounted ({ lookupCapacity = capacity, lookupTerm = 10, missingTerm = 2 })
	fs:Exists ("A/sv_lanes.lua")
	fs:Exists ("A/sv.lua")
	fs:Exists ("G/sh_core.lua")
	T.eq (fs:CountLookups ().lookup.size, capacity, "held to its capacity")
	fs:Exists ("G/sh_core.lua")
	T.eq (port:Asked ("Exists"), 3, "the newest is kept")
	fs:Exists ("A/sv_lanes.lua")
	T.eq (port:Asked ("Exists"), 4, "the oldest was evicted")
end)

T.test ("resolutions are cached by the table's version, refusals too", function ()
	local fs = Mounted ()
	fs:ClearCache ()
	fs:ResolvePath ("A/sv_lanes.lua")
	fs:ResolvePath ("A/sv_lanes.lua")
	fs:ResolvePath ("A/sv_lanes.lua", "GAME")
	Raises (fs.ResolvePath, fs, "Nope/x.lua")
	Mentions (Raises (fs.ResolvePath, fs, "Nope/x.lua"), "no mount")
	local counted = fs:CountLookups ().resolve
	T.eq (counted.misses, 3, "worked out once a path and path ID")
	T.eq (counted.hits,   2, "answered from the cache")
	T.eq (counted.size,   3, "held")
	fs:AddMount ("Nope", { LUA = "nope/" })
	T.eq (fs:ResolvePath ("Nope/x.lua"), "nope/x.lua", "a mount change resolves it afresh")
	fs:ResolvePath ("A/sv_lanes.lua")
	T.eq (fs:CountLookups ().resolve.misses, 5, "each a miss under the new version")
end)

T.test ("the resolution cache is held to its capacity", function ()
	local capacity = 2
	local fs = Mounted ({ resolveCapacity = capacity })
	for _, name in ipairs ({ "a", "b", "c", "d" }) do fs:ResolvePath ("G/" .. name .. ".lua") end
	T.eq (fs:CountLookups ().resolve.size, capacity, "size")
end)

T.test ("virtual paths found are cached by the table's version", function ()
	local fs = Mounted ()
	local real = "wetsands/gamemode/features/aiwar/sv_lanes.lua"
	T.eq (fs:FindVirtualPath (real, "LUA"),      "A/sv_lanes.lua", "found")
	T.eq (fs:FindVirtualPath (real, "LUA"),      "A/sv_lanes.lua", "again")
	T.eq (fs:FindVirtualPath ("nope/x", "GAME"), nil,              "none")
	T.eq (fs:FindVirtualPath ("nope/x", "GAME"), nil,              "none, again")
	local counted = fs:CountLookups ().virtual
	T.eq (counted.misses, 2, "worked out once each")
	T.eq (counted.hits,   2, "answered from the cache")
	fs:RemoveMount ("A")
	T.eq (fs:FindVirtualPath (real, "LUA"), "G/features/aiwar/sv_lanes.lua", "a mount change finds it afresh")
end)

T.test ("the library's own functions are the default table's", function ()
	local fs, port = Mounted ()
	local before = Vfs.DefaultMounts
	Vfs.DefaultMounts = fs
	local ok, err = pcall (function ()
		T.eq (Vfs.ResolvePath ("A/sv.lua"),                  "wetsands/gamemode/features/aiwar/sv.lua", "ResolvePath")
		T.eq (Vfs.Read ("A/sv.lua"),                         "war", "Read")
		T.eq (Vfs.Exists ("A/sv.lua"),                       true, "Exists")
		T.eq (Vfs.IsDir ("A/ambush"),                        true, "IsDir")
		T.eq (Vfs.Time ("A/sv.lua"),                         7, "Time")
		T.eq (#Vfs.Find ("A/*"),                             2, "Find")
		T.eq (Vfs.IsVirtualPath ("A/sv.lua"),                true, "IsVirtualPath")
		T.eq (Vfs.FindVirtualPath ("nextbot2/x.lua", "LUA"), "NB/lua/nextbot2/x.lua", "FindVirtualPath")
		T.eq (Vfs.Include ("A/sv.lua"),                      "ran wetsands/gamemode/features/aiwar/sv.lua", "Include")
		Vfs.AddCSLuaFile ("A/sv.lua")
		T.eq (#port.sent, 1, "AddCSLuaFile")
		Vfs.AddMount ("X", { LUA = "x/" })
		local names = {}
		for name in Vfs.ListMounts () do names [#names + 1] = name end
		T.eq (Joined (names), "A G NB NB/lua X", "AddMount, ListMounts")
		Vfs.RemoveMount ("X")
		local walked = {}
		for vpath in Vfs.WalkFiles ("A/ambush/") do walked [#walked + 1] = vpath end
		T.eq (Joined (walked), "A/ambush/a.lua", "WalkFiles")
		Vfs.ClearCache ()
		T.eq (Vfs.CountLookups ().lookup.size, 0, "ClearCache, CountLookups")
	end)
	Vfs.DefaultMounts = before
	if not ok then error (err, 0) end
end)

T.finish ()
