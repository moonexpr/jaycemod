-- vfs: named mounts over GMod's file system. A virtual path is <mount>/<rest> (A/sv_lanes.lua,
-- NB/lua/nextbot2/player.lua): a mount names a folder by its root under each path ID it has
-- (LUA, GAME, MOD), so the game's code, the tests and the dev workbench name a file one way. A
-- mount's name begins upper case, which no real path does (GMod lowercases them), so a virtual
-- path is never taken for a real one.
--
--   New(port, clock[, policy])   a mount table: port the files (FILE_PORT), clock the time its
--                                caches run on (CLOCK_PORT), policy their numbers (DEFAULT_POLICY
--                                for what it leaves out)
--   CreateGModPort(), CreateGModClock()
--                                GMod's own: file.*, include, AddCSLuaFile; SysTime
--   DefaultMounts                the table the library's own functions (vfs.Read(p) and the rest)
--                                go to: the autorun's in the game, the harness's in the tests
--
-- A mount table:
--   AddMount(name, target)       target: { PATH_ID = root } (each root "" or ending in /), or a
--                                virtual folder ("G/features/aiwar/"): an alias, flattened here
--                                into the roots of the mount it names. The same target again
--                                does nothing; another is refused
--   RemoveMount(name)            refused while an alias was made from it
--   ListMounts()                 for name, roots in: by name, roots a copy
--   ResolvePath(vpath[, pathId]) the real path and its path ID: the longest mounted prefix's,
--                                under the first path ID it has in PATH_ORDER; with a pathId,
--                                the longest prefix's that has a root under it
--   FindVirtualPath(real, pathId)
--                                the shortest virtual path naming it, or nil
--   IsVirtualPath(path)          whether it begins as a mount's name does
--   Read, Exists, IsDir, Time(vpath[, pathId]), Find(vpattern[, pathId])
--                                GMod's file functions of those names, on a virtual path
--   WalkFiles(vdir[, pathId])    for vpath in: every file below, a folder's files sorted, then
--                                its folders sorted. For tools: no loader finds its modules by it
--   Include(vpath), AddCSLuaFile(vpath)
--                                GMod's, on the LUA path
--   ClearCache()                 every cache below dropped
--   CountLookups()               { resolve, virtual, lookup }, each { hits, misses, size }
--
-- A path that cannot be resolved is refused with an error naming it and why: no mount, a . or ..
-- segment, a leading / or a \, a mount with no root for the path ID asked.
--
-- Caches, on foundation's own. The table has a version, raised by each change of its mounts.
--   resolutions, virtual paths found   a memo each, stamped with the version, up to
--                                      policy.resolveCapacity; a refusal is kept as one
--   Exists, IsDir, Find's listings     an expiring cache of what was there, kept
--                                      policy.lookupTerm seconds, and one of what was not, kept
--                                      policy.missingTerm (never longer), each up to
--                                      policy.lookupCapacity; both dropped with the version
--   Read, Time                         never: each asks the port
-- GMod tells nothing of a file changed on disk, hence the terms, and ClearCache for what knows.
local Expiring = cache.expiring
local Memo = cache.memo
local Port = core.port
local _G = _G
local error, ipairs, pairs, setmetatable, tostring, type = error, ipairs, pairs, setmetatable, tostring, type
local find, gmatch, match, sub = string.find, string.gmatch, string.match, string.sub
local concat, sort = table.concat, table.sort
module ("vfs")

FILE_PORT = Port.New ("vfs file port", { "Find", "Read", "Exists", "IsDir", "Time", "Include", "AddCSLuaFile" })
CLOCK_PORT = Port.New ("vfs clock", { "Now" })

-- The path ID a path resolves under when none is asked: the first its mount has.
PATH_ORDER = { "LUA", "GAME", "MOD" }

DEFAULT_POLICY =
{
	resolveCapacity = 1024, -- entries, of each memo
	lookupCapacity = 1024, -- entries, of each lookup cache
	lookupTerm = 5, -- s
	missingTerm = 1 -- s
}

local LUA_PATH = "LUA"
local POLICY_KEYS = { "resolveCapacity", "lookupCapacity", "lookupTerm", "missingTerm" }
local NO_VIRTUAL_PATH = "" -- a memo holds no nil: what stands for "under no mount"

local MountTable = {}
MountTable.__index = MountTable

local function CopyList (list)
	local copy = {}
	for i, value in ipairs (list) do copy [i] = value end
	return copy
end

local function SortedCopy (list)
	local copy = CopyList (list)
	sort (copy)
	return copy
end

-- Why a path is no virtual path, or nil.
local function RefusePath (vpath)
	if type (vpath) ~= "string" then return "not a virtual path: " .. tostring (vpath) end
	if find (vpath, "\\", 1, true) then return vpath .. ": a virtual path has no \\" end
	if sub (vpath, 1, 1) == "/" then return vpath .. ": a virtual path begins with a mount's name, not /" end
	for segment in gmatch (vpath, "[^/]+") do
		if segment == "." or segment == ".." then return vpath .. ": a virtual path has no " .. segment .. " segment" end
	end
end

-- The mount of the longest prefix of vpath, and what follows it; with a path ID, the longest
-- that has a root under it (NB/lua/x under MOD is NB's), or failing one the longest, to name.
local function FindMount (self, vpath, pathId)
	local name = sub (vpath, -1) == "/" and sub (vpath, 1, -2) or vpath
	local longest, longestRest
	while name do
		local mount = self.mounts [name]
		if mount and (pathId == nil or mount.roots [pathId]) then return mount, sub (vpath, #name + 2) end
		if mount and not longest then longest, longestRest = mount, sub (vpath, #name + 2) end
		name = match (name, "^(.*)/[^/]*$")
	end
	return longest, longestRest
end

local function DefaultPathId (mount)
	for _, pathId in ipairs (PATH_ORDER) do
		if mount.roots [pathId] then return pathId end
	end
	return mount.pathIds [1]
end

-- A resolution, { real path, path ID }, or the refusal as text: what the memo keeps.
local function ComputeResolution (self, vpath, pathId)
	local refusal = RefusePath (vpath)
	if refusal then return refusal end
	local mount, rest = FindMount (self, vpath, pathId)
	if not mount then return vpath .. ": no mount is a prefix of it" end
	pathId = pathId or DefaultPathId (mount)
	local root = mount.roots [pathId]
	if not root then return vpath .. ": " .. mount.name .. " has no " .. tostring (pathId) .. " root" end
	return { root .. rest, pathId }
end

local function ComputeVirtualPath (self, realPath, pathId)
	local best
	for name, mount in pairs (self.mounts) do
		local root = mount.roots [pathId]
		if root and sub (realPath, 1, #root) == root then
			local vpath = name .. "/" .. sub (realPath, #root + 1)
			if not best or #vpath < #best or (#vpath == #best and vpath < best) then best = vpath end
		end
	end
	return best or NO_VIRTUAL_PATH
end

-- A memo's value for the lookup asked, counted as a hit or a miss.
local function FetchMemo (self, memo, counted, compute, key)
	counted.fetches = counted.fetches + 1
	return memo:Fetch (key, self.version, compute)
end

-- The real path and path ID of vpath, or its refusal raised on the caller of the method asking.
local METHOD_CALLER = 3
local function ResolveOrRefuse (self, vpath, pathId)
	if type (vpath) ~= "string" then error (RefusePath (vpath), METHOD_CALLER) end
	self.askedPath, self.askedId = vpath, pathId
	local key = (pathId or "") .. "|" .. vpath
	local resolved = FetchMemo (self, self.resolutions, self.resolveCount, self.computeResolution, key)
	if type (resolved) == "string" then error (resolved, METHOD_CALLER) end
	return resolved [1], resolved [2]
end

-- What the lookup caches know of key: true (there), false (not there), or nil, counted.
local function RecallLookup (self, key)
	local found = self.found:Get (key)
	if found ~= nil then
		self.lookupCount.hits = self.lookupCount.hits + 1
		return true, found
	end
	if self.missing:Get (key) ~= nil then
		self.lookupCount.hits = self.lookupCount.hits + 1
		return false
	end
	self.lookupCount.misses = self.lookupCount.misses + 1
end

local function RememberLookup (self, key, isThere, value)
	if isThere then self.found:Put (key, value) else self.missing:Put (key, true) end
end

local function AskYesNo (self, method, real, pathId)
	local key = method .. "|" .. pathId .. "|" .. real
	local known = RecallLookup (self, key)
	if known ~= nil then return known end
	local answer = self.port [method] (self.port, real, pathId) and true or false
	RememberLookup (self, key, answer, true)
	return answer
end

local EMPTY_LISTING = { {}, {} }

-- A pattern's listing, { files, folders }: the cache's own, not to be changed.
local function ListPattern (self, real, pathId)
	local key = "Find|" .. pathId .. "|" .. real
	local known, listing = RecallLookup (self, key)
	if known then return listing end
	if known == false then return EMPTY_LISTING end
	local files, folders = self.port:Find (real, pathId)
	listing = { files or {}, folders or {} }
	RememberLookup (self, key, #listing [1] + #listing [2] > 0, listing)
	return listing
end

local function DropLookups (self)
	self.found:Clear ()
	self.missing:Clear ()
end

local function ChangeMounts (self)
	self.version = self.version + 1
	DropLookups (self)
end

local function RefuseName (name)
	if type (name) ~= "string" then return "a mount's name is text, not " .. tostring (name) end
	if not find (name, "^%u") then return name .. ": a mount's name begins upper case" end
	if find (name, "[^%w_/]") or find (name, "//", 1, true) or sub (name, -1) == "/" then
		return name .. ": a mount's name is segments of letters, digits and _ joined by /"
	end
end

-- A target as its roots, the text two equal targets share, and the mount an alias was made from;
-- or nil and why it is refused.
local function ReadRoots (name, target)
	local roots, parts = {}, {}
	for pathId, root in pairs (target) do
		if type (pathId) ~= "string" or not find (pathId, "^%u[%u_]*$") then
			return nil, name .. ": a path ID is upper case (LUA, GAME, MOD), not " .. tostring (pathId)
		end
		local isFolder = type (root) == "string" and (root == "" or sub (root, -1) == "/")
		if not isFolder or find (root, "\\", 1, true) or sub (root, 1, 1) == "/" then
			return nil, name .. ": a root is \"\" or a folder ending in /, not " .. tostring (root)
		end
		roots [pathId] = root
		parts [#parts + 1] = pathId .. "=" .. root
	end
	if #parts == 0 then return nil, name .. ": a mount needs a root" end
	sort (parts)
	return roots, concat (parts, ";")
end

local function ReadAlias (self, name, target)
	local refusal = RefusePath (target)
	if refusal then return nil, name .. ": " .. refusal end
	if sub (target, -1) ~= "/" then
		return nil, name .. ": an alias names a virtual folder, ending in /, not " .. target
	end
	local mount, rest = FindMount (self, target)
	if not mount then return nil, name .. ": no mount is a prefix of " .. target end
	local roots = {}
	for pathId, root in pairs (mount.roots) do roots [pathId] = root .. rest end
	return roots, "alias of " .. target, mount.name
end

local function ReadTarget (self, name, target)
	if type (target) == "table" then return ReadRoots (name, target) end
	if type (target) == "string" then return ReadAlias (self, name, target) end
	return nil, name .. ": a mount's target is a table of roots or a virtual folder, not " .. tostring (target)
end

function MountTable:AddMount (name, target)
	local refusal = RefuseName (name)
	if refusal then error (refusal, 2) end
	local roots, signature, aliasOf = ReadTarget (self, name, target)
	if not roots then error (signature, 2) end
	local mounted = self.mounts [name]
	if mounted then
		if mounted.signature == signature then return end
		error (name .. " is mounted already, on another target (" .. mounted.signature .. ")", 2)
	end
	local pathIds = {}
	for pathId in pairs (roots) do pathIds [#pathIds + 1] = pathId end
	sort (pathIds)
	self.mounts [name] =
	{
		name = name,
		roots = roots,
		pathIds = pathIds,
		signature = signature,
		aliasOf = aliasOf
	}
	ChangeMounts (self)
end

function MountTable:RemoveMount (name)
	if not self.mounts [name] then error ("no mount " .. tostring (name) .. " to remove", 2) end
	local aliases = {}
	for other, mount in pairs (self.mounts) do
		if mount.aliasOf == name then aliases [#aliases + 1] = other end
	end
	if #aliases > 0 then
		sort (aliases)
		error (name .. " is not removed while an alias was made from it: " .. concat (aliases, ", "), 2)
	end
	self.mounts [name] = nil
	ChangeMounts (self)
end

function MountTable:ListMounts ()
	local names = {}
	for name in pairs (self.mounts) do names [#names + 1] = name end
	sort (names)
	local at = 0
	return function ()
		at = at + 1
		local name = names [at]
		if not name then return nil end
		local roots = {}
		for pathId, root in pairs (self.mounts [name].roots) do roots [pathId] = root end
		return name, roots
	end
end

function MountTable:ResolvePath (vpath, pathId)
	local real, id = ResolveOrRefuse (self, vpath, pathId)

	return real, id
end

function MountTable:FindVirtualPath (realPath, pathId)
	self.askedPath, self.askedId = realPath, pathId
	local key = tostring (pathId) .. "|" .. realPath
	local vpath = FetchMemo (self, self.virtualPaths, self.virtualCount, self.computeVirtualPath, key)
	if vpath ~= NO_VIRTUAL_PATH then return vpath end
end

function MountTable:IsVirtualPath (path)
	return type (path) == "string" and find (path, "^%u") ~= nil
end

function MountTable:Read (vpath, pathId)
	local real, id = ResolveOrRefuse (self, vpath, pathId)
	return self.port:Read (real, id)
end

function MountTable:Time (vpath, pathId)
	local real, id = ResolveOrRefuse (self, vpath, pathId)
	return self.port:Time (real, id)
end

function MountTable:Exists (vpath, pathId)
	local real, id = ResolveOrRefuse (self, vpath, pathId)
	return AskYesNo (self, "Exists", real, id)
end

function MountTable:IsDir (vpath, pathId)
	local real, id = ResolveOrRefuse (self, vpath, pathId)
	return AskYesNo (self, "IsDir", real, id)
end

function MountTable:Find (vpattern, pathId)
	local real, id = ResolveOrRefuse (self, vpattern, pathId)
	local listing = ListPattern (self, real, id)
	return CopyList (listing [1]), CopyList (listing [2])
end

function MountTable:WalkFiles (vdir, pathId)
	local root, id = ResolveOrRefuse (self, vdir, pathId)
	if sub (vdir, -1) ~= "/" then vdir, root = vdir .. "/", root .. "/" end
	-- folders still to list, each as its path below vdir, the next on top
	local folders, files, at = { "" }, {}, 0
	return function ()
		while at >= #files do
			local folder = folders [#folders]
			if not folder then return nil end
			folders [#folders] = nil
			local listing = ListPattern (self, root .. folder .. "*", id)
			files, at = SortedCopy (listing [1]), 0
			for i, name in ipairs (files) do files [i] = vdir .. folder .. name end
			local below = SortedCopy (listing [2])
			for i = #below, 1, -1 do folders [#folders + 1] = folder .. below [i] .. "/" end
		end
		at = at + 1
		return files [at]
	end
end

function MountTable:Include (vpath)
	local real = ResolveOrRefuse (self, vpath, LUA_PATH)
	return self.port:Include (real, LUA_PATH)
end

function MountTable:AddCSLuaFile (vpath)
	local real = ResolveOrRefuse (self, vpath, LUA_PATH)
	return self.port:AddCSLuaFile (real, LUA_PATH)
end

function MountTable:ClearCache ()
	DropLookups (self)
	self.resolutions:Clear ()
	self.virtualPaths:Clear ()
end

function MountTable:CountLookups ()
	local resolve, virtual, lookup = self.resolveCount, self.virtualCount, self.lookupCount
	return
	{
		resolve = { hits = resolve.fetches - resolve.misses, misses = resolve.misses, size = self.resolutions:Size () },
		virtual = { hits = virtual.fetches - virtual.misses, misses = virtual.misses, size = self.virtualPaths:Size () },
		lookup = { hits = lookup.hits, misses = lookup.misses, size = self.found:Size () + self.missing:Size () }
	}
end

-- A policy whole: what the caller gave, DEFAULT_POLICY's for the rest.
local function ReadPolicy (given)
	local policy = {}
	for _, key in ipairs (POLICY_KEYS) do
		local value = given [key]
		if value == nil then value = DEFAULT_POLICY [key] end
		if type (value) ~= "number" or value <= 0 then
			return nil, "a vfs policy's " .. key .. " is a number above 0, not " .. tostring (value)
		end
		policy [key] = value
	end
	if policy.missingTerm > policy.lookupTerm then
		return nil, "a vfs policy's missingTerm is no longer than its lookupTerm: a missing file is kept no longer"
	end
	return policy
end

function New (port, clock, given)
	FILE_PORT:Check (port)
	CLOCK_PORT:Check (clock)
	local policy, refusal = ReadPolicy (given or DEFAULT_POLICY)
	if not policy then error (refusal, 2) end
	local self = setmetatable (
		{
			port = port,
			mounts = {}, -- name -> { name, roots, pathIds, signature, aliasOf }
			version = 0,
			resolutions = Memo.New ({ capacity = policy.resolveCapacity }),
			virtualPaths = Memo.New ({ capacity = policy.resolveCapacity }),
			found = Expiring.New ({ clock = clock, term = policy.lookupTerm, capacity = policy.lookupCapacity }),
			missing = Expiring.New ({ clock = clock, term = policy.missingTerm, capacity = policy.lookupCapacity }),
			resolveCount = { fetches = 0, misses = 0 },
			virtualCount = { fetches = 0, misses = 0 },
			lookupCount = { hits = 0, misses = 0 }
		}, MountTable)
	-- what the memos compute by, made once: each reads the lookup being asked from the table
	self.computeResolution = function ()
		self.resolveCount.misses = self.resolveCount.misses + 1
		return ComputeResolution (self, self.askedPath, self.askedId)
	end
	self.computeVirtualPath = function ()
		self.virtualCount.misses = self.virtualCount.misses + 1
		return ComputeVirtualPath (self, self.askedPath, self.askedId)
	end
	return self
end

function CreateGModPort ()
	local file, include, AddCSLuaFile = _G.file, _G.include, _G.AddCSLuaFile
	local port = {}
	function port:Find (pattern, pathId) return file.Find (pattern, pathId) end
	function port:Read (path, pathId) return file.Read (path, pathId) end
	function port:Exists (path, pathId) return file.Exists (path, pathId) end
	function port:IsDir (path, pathId) return file.IsDir (path, pathId) end
	function port:Time (path, pathId) return file.Time (path, pathId) end
	function port:Include (path) return include (path) end
	function port:AddCSLuaFile (path) return AddCSLuaFile (path) end
	return port
end

function CreateGModClock ()
	local SysTime = _G.SysTime
	local clock = {}
	function clock:Now () return SysTime () end
	return clock
end

-- The library's own functions: the default table's methods, each a tail call, so a refusal is
-- still raised on its caller.
local function GetDefault ()
	return DefaultMounts or error ("vfs has no default mount table yet: its autorun sets vfs.DefaultMounts", 3)
end

function AddMount (...) return GetDefault ():AddMount (...) end
function RemoveMount (...) return GetDefault ():RemoveMount (...) end
function ListMounts (...) return GetDefault ():ListMounts (...) end
function ResolvePath (...) return GetDefault ():ResolvePath (...) end
function FindVirtualPath (...) return GetDefault ():FindVirtualPath (...) end
function IsVirtualPath (path) return MountTable:IsVirtualPath (path) end
function Read (...) return GetDefault ():Read (...) end
function Time (...) return GetDefault ():Time (...) end
function Exists (...) return GetDefault ():Exists (...) end
function IsDir (...) return GetDefault ():IsDir (...) end
function Find (...) return GetDefault ():Find (...) end
function WalkFiles (...) return GetDefault ():WalkFiles (...) end
function Include (...) return GetDefault ():Include (...) end
function AddCSLuaFile (...) return GetDefault ():AddCSLuaFile (...) end
function ClearCache (...) return GetDefault ():ClearCache (...) end
function CountLookups (...) return GetDefault ():CountLookups (...) end
