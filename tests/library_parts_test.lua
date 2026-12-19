-- GAMEMODE:Include refuses a library that returns nothing, and a library's file (includes/<name>.lua)
-- returns its realm root's value: every sv.lua and cl.lua ends by returning its table. Found by a
-- client joining a payload map.
--
-- A library's realm root (includes/<name>/, or the Battle Brawlers unit's battle_brawlers/) runs its
-- parts: the structural checks (a)-(h) below run over the real tree, and each is shown to bite on a
-- fixture library in a temp directory, never under the gamemode.
local T = dofile ("tests/harness.lua")
local Realms = system.realms

local function LastLine (path)
	local last
	for line in io.lines (path) do
		if line:match ("%S") then last = line end
	end
	return last
end

T.test ("every library's realm root ends by returning its table", function ()
	local list = assert (io.popen ("find " .. T.ROOT .. "includes " .. T.ROOT .. "battle_brawlers -mindepth 1 -maxdepth 2"
		.. " \\( -name sv.lua -o -name cl.lua \\)"))
	local count = 0
	for path in list:lines () do
		count = count + 1
		T.eq (LastLine (path):match ("^return [%w_{]") ~= nil, true, path)
	end
	list:close ()
	T.eq (count > 10, true, "found the libraries' roots")
end)

-- The tree on disk -------------------------------------------------------------

local REALMS = { Realms.SERVER, Realms.CLIENT, Realms.SHARED }
local MAX_LINES = 600 -- a realm file's longest; past it, split into parts
-- Realm files still over MAX_LINES; a split that lands removes its entry.
local PENDING_SPLIT =
{
	"nbdebug/cl.lua" -- the ws_nb_* views it draws retire for nb2_debug's (docs/nb2-debug-retire-ws-nb-plan.md)
}

local function Lines (command)
	local list = assert (io.popen (command))
	local lines = {}
	for line in list:lines () do lines [#lines + 1] = line end
	list:close ()
	table.sort (lines)
	return lines
end

local function ReadFile (path)
	local f = io.open (path, "rb")
	if not f then return nil end
	local text = f:read ("*a")
	f:close ()
	return text
end

-- A gamemode tree: `gamemode` is the gamemode folder (ends in "/"); `scan` the folders whose every
-- .lua file checks (c) and (d) read. Its libraries are the folders of includes/ holding a realm root,
-- and battle_brawlers/ when it holds one.
local function Tree (gamemode, scan)
	local tree = { gamemode = gamemode }
	function tree:Folder (name)
		return self.gamemode .. T.LibraryFolder (name)
	end
	function tree:Libraries ()
		local seen, names = {}, {}
		local roots = Lines ("find " .. self.gamemode .. "includes " .. self.gamemode .. "battle_brawlers -mindepth 1"
			.. " -maxdepth 2 \\( -name sv.lua -o -name cl.lua -o -name sh.lua \\) 2>/dev/null")
		for _, path in ipairs (roots) do
			local name = path:sub (#self.gamemode + 1):match ("^includes/([%w_]+)/[^/]+$")
				or (path:sub (#self.gamemode + 1):match ("^battle_brawlers/[^/]+$") and "battle_brawlers")
			if name and not seen [name] then
				seen [name] = true
				names [#names + 1] = name
			end
		end
		table.sort (names)
		return names
	end
	-- The base names of the .lua files directly in the library's folder.
	function tree:Files (name)
		local names = {}
		for _, path in ipairs (Lines ("find " .. self:Folder (name) .. " -mindepth 1 -maxdepth 1 -type f -name '*.lua'")) do
			names [#names + 1] = path:match ("([^/]+)$")
		end
		return names
	end
	-- The .lua files in the library's subfolders, relative to its folder.
	function tree:Nested (name)
		local folder = self:Folder (name)
		local paths = {}
		for _, path in ipairs (Lines ("find " .. folder .. " -mindepth 2 -type f -name '*.lua'")) do
			paths [#paths + 1] = path:sub (#folder + 1)
		end
		return paths
	end
	function tree:Read (name, fileName)
		return ReadFile (self:Folder (name) .. fileName)
	end
	-- The library a path is a file of, directly in its folder, and the file's name; nil otherwise.
	function tree:LibraryOf (path)
		local rest = path:sub (#self.gamemode + 1)
		if path:sub (1, #self.gamemode) ~= self.gamemode then return nil end
		local name, fileName = rest:match ("^includes/([%w_]+)/([^/]+)$")
		if name then return name, fileName end
		fileName = rest:match ("^battle_brawlers/([^/]+)$")
		if fileName then return "battle_brawlers", fileName end
	end
	function tree:Scanned ()
		local paths = {}
		for _, dir in ipairs (scan) do
			for _, path in ipairs (Lines ("find " .. dir .. " -type f -name '*.lua'")) do paths [#paths + 1] = path end
		end
		return paths
	end
	return tree
end

local GAMEMODE = Tree (T.ROOT, { T.ROOT, "addons/sandcastle/gamemodes/sandcastle/entities/" })

-- Lua source without its comments, so commented-out code is not counted.
local function Code (text)
	return (text:gsub ("%-%-%[(=*)%[.-%]%1%]", ""):gsub ("%-%-[^\n]*", ""))
end

-- One realm of a feature: its root's text (nil when it has none) and its
-- parts, { stem, text } in name order.
local function RealmOf (tree, name, realm)
	local parts = {}
	for _, fileName in ipairs (tree:Files (name)) do
		local stem = fileName:match ("^(" .. realm .. "_.*)%.lua$")
		if stem then parts [#parts + 1] = { stem = stem, text = tree:Read (name, fileName) } end
	end
	return { root = tree:Read (name, realm .. ".lua"), parts = parts }
end

-- Every file of a feature realm, root first: { label, text }.
local function RealmFiles (tree, name, realm)
	local r = RealmOf (tree, name, realm)
	local files = {}
	if r.root then files [1] = { label = name .. "/" .. realm .. ".lua", text = r.root } end
	for _, p in ipairs (r.parts) do files [#files + 1] = { label = name .. "/" .. p.stem .. ".lua", text = p.text } end
	return files
end

local function EachRealm (tree, fn)
	for _, name in ipairs (tree:Libraries ()) do
		for _, realm in ipairs (REALMS) do fn (name, realm) end
	end
end

-- The keys counted more than once, as "<feature> <realm>: <key> <what> <n> times", sorted.
local function Repeats (counts, prefix, what)
	local problems = {}
	for key, n in pairs (counts) do
		if n > 1 then problems [#problems + 1] = string.format ("%s: %s %s %d times", prefix, key, what, n) end
	end
	table.sort (problems)
	return problems
end

local function Append (list, more)
	for _, item in ipairs (more) do list [#list + 1] = item end
end

-- The checks: each returns its problems, a list of strings ---------------------

-- (a) Every <realm>_*.lua is named by exactly one Part("<stem>" in that
-- realm's root, and the root names no part that is not there.
local function OrphanParts (tree)
	local problems = {}
	EachRealm (tree, function (name, realm)
		local r = RealmOf (tree, name, realm)
		local named, present = {}, {}
		for stem in Code (r.root or ""):gmatch ('Part%s*%(%s*"([^"]+)"') do named [stem] = (named [stem] or 0) + 1 end
		for _, p in ipairs (r.parts) do
			present [p.stem] = true
			local n = named [p.stem] or 0
			if n ~= 1 then problems [#problems + 1] = string.format ("%s/%s.lua is named %d times by its root", name, p.stem, n) end
		end
		for stem in pairs (named) do
			if not present [stem] then problems [#problems + 1] = string.format ("%s/%s.lua: its root names a part that is not there", name, stem) end
		end
	end)
	table.sort (problems)
	return problems
end

-- (b) No realm-prefixed file sits in a library's subfolder.
local function NestedParts (tree)
	local problems = {}
	for _, name in ipairs (tree:Libraries ()) do
		for _, path in ipairs (tree:Nested (name)) do
			if Realms.Realm (path:match ("([^/]+)$")) then
				problems [#problems + 1] = name .. "/" .. path .. " is a realm file in a subfolder"
			end
		end
	end
	return problems
end

-- (c) Only a realm root calls WS.IncludeParts, as
-- WS.IncludeParts(getfenv(1), "<its own folder>").
local function PartsCallers (tree)
	local problems = {}
	for _, path in ipairs (tree:Scanned ()) do
		local code = Code (ReadFile (path))
		local _, calls = code:gsub ("IncludeParts%s*%(", "")
		local _, definitions = code:gsub ("function%s+WS%.IncludeParts%s*%(", "")
		calls = calls - definitions
		if calls > 0 then
			local library, fileName = tree:LibraryOf (path)
			local isRoot = library and fileName:match ("^%a%a%.lua$") and Realms.Realm (fileName)
			if not isRoot then
				problems [#problems + 1] = path .. " calls WS.IncludeParts but is not a library's realm root"
			else
				local own, folder = 0, T.LibraryFolder (library)
				for passed in code:gmatch ('WS%.IncludeParts%s*%(%s*getfenv%s*%(%s*1%s*%)%s*,%s*"([^"]*)"%s*%)') do
					if passed == folder then own = own + 1 end
				end
				if own ~= calls then
					problems [#problems + 1] = path .. ' must call WS.IncludeParts(getfenv(1), "' .. folder .. '")'
				end
			end
		end
	end
	return problems
end

-- (d) Nothing requires a part (or a root): no WS.require or require of
-- includes.<library>.<realm file> or battle_brawlers.<realm file>.
local function RequiredParts (tree)
	local problems = {}
	local patterns = { "require%s*%(?%s*[\"'](includes%.[%w_]+%.[%w_%.]+)[\"']", "require%s*%(?%s*[\"'](battle_brawlers%.[%w_%.]+)[\"']" }
	for _, path in ipairs (tree:Scanned ()) do
		local code = Code (ReadFile (path))
		for _, pattern in ipairs (patterns) do
			for target in code:gmatch (pattern) do
				if Realms.Realm (target:match ("([%w_]+)$") .. ".lua") then
					problems [#problems + 1] = path .. " requires " .. target
				end
			end
		end
	end
	return problems
end

-- (e) Each method (function <T>[:.]<Name>) is defined once per feature
-- realm, across the root and its parts.
local function DuplicateMethods (tree)
	local problems = {}
	EachRealm (tree, function (name, realm)
		local counts = {}
		for _, file in ipairs (RealmFiles (tree, name, realm)) do
			for method in Code (file.text):gmatch ("%f[%w_]function%s+([%w_]+[%.:][%w_%.:]+)%s*%(") do
				method = method:gsub (":", ".")
				counts [method] = (counts [method] or 0) + 1
			end
		end
		Append (problems, Repeats (counts, name .. " " .. realm, "defined"))
	end)
	return problems
end

-- The literal wiring keys a file registers, in order.
local function WiringKeys (text)
	local code = Code (text)
	local constants = {}
	for constant, value in code:gmatch ('local%s+([%a_][%w_]*)%s*=%s*"([^"]*)"') do constants [constant] = value end
	local keys = {}
	local function Add (...) keys [#keys + 1] = table.concat ({ ... }, " ") end
	for event, id in code:gmatch ('hook%.Add%s*%(%s*"([^"]+)"%s*,%s*"([^"]+)"') do Add ("hook", event, id) end
	for command in code:gmatch ('concommand%.Add%s*%(%s*"([^"]+)"') do Add ("concommand", command) end
	for args in code:gmatch ("cvars%.AddChangeCallback(%b())") do
		local cvar, id = args:match ('^%(%s*"([^"]+)"'), args:match (',%s*"([^"]+)"%s*%)$')
		if cvar and id then Add ("cvars", cvar, id) end
	end
	for timerName in code:gmatch ('timer%.Create%s*%(%s*"([^"]+)"') do Add ("timer", timerName) end
	for constant in code:gmatch ("timer%.Create%s*%(%s*([%a_][%w_]*)%s*,") do
		if constants [constant] then Add ("timer", constants [constant]) end
	end
	for _, listen in ipairs ({ "Events%.Listen", "%f[%w_]E%.Listen" }) do
		for event, id in code:gmatch (listen .. '%(%s*"([^"]+)"%s*,%s*"([^"]+)"') do Add ("listen", event, id) end
	end
	return keys
end

-- (f) Literal wiring keys are unique per feature realm, across the root and
-- all its parts.
local function DuplicateWiring (tree)
	local problems = {}
	EachRealm (tree, function (name, realm)
		local counts = {}
		for _, file in ipairs (RealmFiles (tree, name, realm)) do
			for _, key in ipairs (WiringKeys (file.text)) do counts [key] = (counts [key] or 0) + 1 end
		end
		Append (problems, Repeats (counts, name .. " " .. realm, "registered"))
	end)
	return problems
end

local function LineCount (text)
	local _, n = text:gsub ("\n", "")
	return n
end

-- (g) No realm file is over MAX_LINES unless pending a split, and every
-- pending entry is still there and still over.
local function OversizeFiles (tree, pending)
	local problems, isPending = {}, {}
	for _, path in ipairs (pending) do
		isPending [path] = true
		local text = tree:Read (path:match ("^([^/]+)/(.+)$"))
		if not text then
			problems [#problems + 1] = path .. " is pending a split but is not there"
		elseif LineCount (text) <= MAX_LINES then
			problems [#problems + 1] = path .. " is no longer over " .. MAX_LINES .. " lines: remove it from PENDING_SPLIT"
		end
	end
	EachRealm (tree, function (name, realm)
		for _, file in ipairs (RealmFiles (tree, name, realm)) do
			if not isPending [file.label] and LineCount (file.text) > MAX_LINES then
				problems [#problems + 1] = string.format ("%s has %d lines, over %d", file.label, LineCount (file.text), MAX_LINES)
			end
		end
	end)
	return problems
end

-- (h) In a split feature realm, every self.<lowercase> field a
-- Controller method assigns, in the root or any part, is declared by the
-- root's `local Controller = {` literal.

-- The keys a root's Controller literal declares: those at its top level, and
-- those listed on a `-- name = nil` comment line; nil when it has none.
local function DeclaredFields (root)
	local literal = root:match ("local%s+Controller%s*=%s*(%b{})")
	if not literal then return nil end
	local declared, depth = {}, 0
	for line in literal:sub (2, -2):gmatch ("[^\n]+") do
		if depth == 0 then
			local key = Code (line):match ("^%s*([%a_][%w_]*)%s*=%f[^=]") or line:match ("^%s*%-%-%s*([%a_][%w_]*)%s*=%s*nil%f[^%w_]")
			if key then declared [key] = true end
		end
		local _, opens = Code (line):gsub ("{", "")
		local _, closes = Code (line):gsub ("}", "")
		depth = depth + opens - closes
	end
	return declared
end

-- Each Controller method in a file's code, as { name, body }: its first line,
-- then every line up to the `end` at column 0 that closes it; a method on
-- one line is that line.
local function ControllerMethods (code)
	local methods, lines = {}, {}
	for line in (code .. "\n"):gmatch ("([^\n]*)\n") do lines [#lines + 1] = line end
	for i, line in ipairs (lines) do
		local name = line:match ("^function%s+(Controller[:.][%w_]+)%s*%(")
		if name then
			local body = { line }
			for j = i + 1, #lines do
				local following = lines [j]
				if following:match ("^%S") then
					if following:match ("^end%f[^%w_]") then body [#body + 1] = following else body = { line } end
					break
				end
				body [#body + 1] = following
			end
			methods [#methods + 1] = { name = name, body = table.concat (body, "\n") }
		end
	end
	return methods
end

-- The self.<lowercase> fields code assigns, `self.a, self.b = ...` included.
local function AssignedFields (code)
	local fields = {}
	for targets in code:gmatch ("([%w_%.,%s]*)=%f[^=]") do
		local rest = targets
		while true do
			local before, field = rest:match ("^(.-)self%.(%l[%w_]*)%s*$")
			if not field then break end
			fields [#fields + 1] = field
			rest = before:match ("^(.-),%s*$")
			if not rest then break end
		end
	end
	return fields
end

local function UndeclaredFields (tree)
	local problems, seen = {}, {}
	EachRealm (tree, function (name, realm)
		local r = RealmOf (tree, name, realm)
		if not r.root or #r.parts == 0 then return end
		local declared = DeclaredFields (r.root)
		for _, file in ipairs (RealmFiles (tree, name, realm)) do
			for _, method in ipairs (ControllerMethods (Code (file.text))) do
				if not declared then
					local problem = string.format ("%s/%s.lua has parts with Controller methods but declares no local Controller = { table", name, realm)
					if not seen [problem] then problems [#problems + 1] = problem end
					seen [problem] = true
				else
					for _, field in ipairs (AssignedFields (method.body)) do
						local problem = string.format ("%s: %s assigns self.%s, which the root's Controller table does not declare", file.label, method.name, field)
						if not declared [field] and not seen [problem] then problems [#problems + 1] = problem end
						seen [problem] = true
					end
				end
			end
		end
	end)
	table.sort (problems)
	return problems
end

-- Fixtures: libraries in a temp directory, never under the gamemode --------------

local FIXTURE_PREFIX = "fixture_"
local TEMP = assert (io.popen ('mktemp -d "${TMPDIR:-/tmp}/sandcastle_fixture.XXXXXX"')):read ("*l")
assert (TEMP and TEMP:match ("/sandcastle_fixture%.[%w]+$"), "made a temp directory")
local FIXTURE_ROOT = TEMP .. "/gamemode/"
local fixtureCount = 0

-- A fresh fixture tree holding `files`: { ["includes/fixture_x/sv.lua"] = text }.
local function FixtureTree (files)
	fixtureCount = fixtureCount + 1
	local root = FIXTURE_ROOT .. fixtureCount .. "/"
	assert (os.execute ("mkdir -p '" .. root .. "includes/'") == 0)
	for path, text in pairs (files) do
		assert (os.execute ("mkdir -p '" .. (root .. path):match ("^(.*)/") .. "'") == 0)
		local f = assert (io.open (root .. path, "wb"))
		f:write (text)
		f:close ()
	end
	return Tree (root, { root })
end

local function Same (actual, expected, what)
	T.eq (table.concat (actual, "\n"), table.concat (expected, "\n"), what)
end

-- The harness helpers --------------------------------------------------------

T.test ("T.RealmSource is the root's text, then every part of its realm in name order", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = "root",
			["includes/fixture_a/sv_b.lua"] = "part b",
			["includes/fixture_a/sv_a.lua"] = "part a",
			["includes/fixture_a/cl.lua"] = "view",
			["includes/fixture_a/cl_hud.lua"] = "view part",
			["includes/fixture_a/model.lua"] = "model",
			["includes/fixture_a/scenario/sv_z.lua"] = "nested"
		}
	)
	local source = T.LibraryTree (tree.gamemode).RealmSource
	T.eq (source ("fixture_a", Realms.SERVER), "root\npart a\npart b", "server")
	T.eq (source ("fixture_a", Realms.CLIENT), "view\nview part",      "client")
end)

T.test ("T.RealmSource of a feature with no parts is its root", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = "root only",
			["includes/fixture_a/model.lua"] = "model"
		}
	)
	T.eq (T.LibraryTree (tree.gamemode).RealmSource ("fixture_a", Realms.SERVER), "root only")
end)

T.test ("T.RealmSource refuses a realm with no root, naming it", function ()
	local tree = FixtureTree ({ ["includes/fixture_a/sv.lua"] = "root" })
	local ok, err = pcall (T.LibraryTree (tree.gamemode).RealmSource, "fixture_a", Realms.CLIENT)
	T.eq (ok,                                                                false, "refused")
	T.eq (tostring (err):find ("includes/fixture_a/cl.lua", 1, true) ~= nil, true,  "names it: " .. tostring (err))
end)

T.test ("T.RealmSource and T.IncludeParts read the gamemode", function ()
	local root = ReadFile (T.ROOT .. "includes/capture/sv.lua")
	T.eq (T.RealmSource ("capture", Realms.SERVER):sub (1, #root), root, "capture's root first")
	local Part = T.IncludeParts ({}, "includes/capture/")
	T.eq (type (Part), "function", "a part runner")
end)

T.test ("T.IncludeParts runs a part from disk in the env given, with the arguments", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv_map.lua"] = "local Controller, n = ...\nController.marker = MARKER\nreturn n + 1, 'map'\n",
			["includes/fixture_a/sv_broken.lua"] = "this is not lua"
		}
	)
	local Part = T.LibraryTree (tree.gamemode).IncludeParts ({ MARKER = "the root's env" }, "includes/fixture_a/")
	local controller = {}
	local n, map = Part ("sv_map", controller, 1)
	T.eq (n,                 2,                "returned")
	T.eq (map,               "map",            "second value")
	T.eq (controller.marker, "the root's env", "read from the env")
	for _, part in ipairs ({ "sv_broken", "sv_missing" }) do
		local ok, err = pcall (Part, part)
		T.eq (ok,             false,                                                   part)
		T.eq (tostring (err), "includes/fixture_a/" .. part .. ".lua did not compile", part)
	end
end)

T.test ("T.Wiring: the same key registered twice is one duplicate", function ()
	local w = T.Wiring ()
	w.hook.Add ("Think", "ws_x", function () end)
	w.hook.Add ("Think", "ws_x", function () end)
	Same (w:Duplicates (), { "hook Think ws_x" })
	Same (w:Registered (), { "hook Think ws_x", "hook Think ws_x" }, "every registration, in order")
end)

T.test ("T.Wiring: one event under two ids is no duplicate", function ()
	local w = T.Wiring ()
	w.hook.Add ("Think", "ws_x", function () end)
	w.hook.Add ("Think", "ws_y", function () end)
	w.Events.Listen ("round_win", "ws_x", function () end)
	w.Events.Listen ("round_win", "ws_y", function () end)
	w.cvars.AddChangeCallback ("mp_x", function () end, "ws_x")
	w.cvars.AddChangeCallback ("mp_x", function () end, "ws_y")
	Same (w:Duplicates (), {})
end)

T.test ("T.Wiring: commands, callbacks, timers and listeners each count their key", function ()
	local w = T.Wiring ()
	for _ = 1, 2 do
		w.concommand.Add ("ws_x_report", function () end)
		w.cvars.AddChangeCallback ("mp_x", function () end, "ws_x")
		w.timer.Create ("ws_x_tick", 1, 0, function () end)
		w.Events.Listen ("round_win", "ws_x", function () end)
	end
	Same (w:Duplicates (), { "concommand ws_x_report", "cvars mp_x ws_x", "timer ws_x_tick", "listen round_win ws_x" })
end)

T.test ("T.Wiring: a convar callback without an id adds, so it has no key", function ()
	local w = T.Wiring ()
	w.cvars.AddChangeCallback ("mp_x", function () end)
	w.cvars.AddChangeCallback ("mp_x", function () end)
	Same (w:Duplicates (), {})
end)

-- Each check bites on a fixture ----------------------------------------------

T.test ("(a) a part no root names, one named twice, and a named part not there all fail", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = 'local Part = WS.IncludeParts(getfenv(1), "includes/fixture_a/")\nPart("sv_twice")\nPart("sv_twice")\nPart("sv_gone")\nPart("sv_ok")\nreturn {}\n',
			["includes/fixture_a/sv_twice.lua"] = "",
			["includes/fixture_a/sv_ok.lua"] = "",
			["includes/fixture_a/sv_orphan.lua"] = "",
			["includes/fixture_a/cl_orphan.lua"] = ""
		}
	)
	Same (OrphanParts (tree),
		{
			"fixture_a/cl_orphan.lua is named 0 times by its root",
			"fixture_a/sv_gone.lua: its root names a part that is not there",
			"fixture_a/sv_orphan.lua is named 0 times by its root",
			"fixture_a/sv_twice.lua is named 2 times by its root"
		}
	)
end)

T.test ("(b) a realm file in a feature's subfolder fails", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = "return {}",
			["includes/fixture_a/scenario/sv_koth.lua"] = "",
			["includes/fixture_a/scenario/koth.lua"] = ""
		}
	)
	Same (NestedParts (tree), { "fixture_a/scenario/sv_koth.lua is a realm file in a subfolder" })
end)

T.test ("(c) a part, a non-root, or a root passing another name calling WS.IncludeParts fails", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = 'local Part = WS.IncludeParts(getfenv(1), "includes/fixture_b/")\nreturn {}',
			["includes/fixture_a/sv_x.lua"] = 'local Part = WS.IncludeParts(getfenv(1), "includes/fixture_a/")',
			["includes/fixture_b/sv.lua"] = 'local Part = WS.IncludeParts(getfenv(2), "includes/fixture_b/")\nreturn {}',
			["includes/fixture_c/sv.lua"] = 'local Part = WS.IncludeParts(getfenv(1), "includes/fixture_c/")\nreturn {}',
			["sh_core.lua"] = "function WS.IncludeParts(env, folder) end",
			["sv_x.lua"] = 'WS.IncludeParts(getfenv(1), "includes/fixture_a/")'
		}
	)
	local root = tree.gamemode
	Same (PartsCallers (tree),
		{
			root .. 'includes/fixture_a/sv.lua must call WS.IncludeParts(getfenv(1), "includes/fixture_a/")',
			root .. "includes/fixture_a/sv_x.lua calls WS.IncludeParts but is not a library's realm root",
			root .. 'includes/fixture_b/sv.lua must call WS.IncludeParts(getfenv(1), "includes/fixture_b/")',
			root .. "sv_x.lua calls WS.IncludeParts but is not a library's realm root"
		}
	)
end)

T.test ("(d) requiring a part, with WS.require or require, in an underscored feature, fails", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = table.concat (
				{
					'local A = WS.require("includes.fixture_boss_timer.sv_x")',
					"local B = require('includes.fixture_a.cl_hud')",
					'local C = WS.require("includes.fixture_a.sh")',
					'local D = WS.require("includes.fixture_a.on_holiday")',
					'local E = WS.require("includes.fixture_a.scenario.koth")',
					'-- WS.require("includes.fixture_a.sv_commented")',
					"return {}"
				}, "\n")
		}
	)
	local path = tree.gamemode .. "includes/fixture_a/sv.lua"
	Same (RequiredParts (tree),
		{
			path .. " requires includes.fixture_boss_timer.sv_x",
			path .. " requires includes.fixture_a.cl_hud",
			path .. " requires includes.fixture_a.sh"
		}
	)
end)

T.test ("(e) a method defined twice across a root and its parts fails, each realm apart", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = "function Controller:Think() end\nfunction Soldier:RouteStale() end\n-- function Controller:Old() end\nreturn {}",
			["includes/fixture_a/sv_soldier.lua"] = "function Soldier:RouteStale() return false end\nfunction Controller.Think() end",
			["includes/fixture_a/cl.lua"] = "function Controller:Think() end\nreturn {}",
			["includes/fixture_a/sv_old.lua"] = "function Controller:Old() end"
		}
	)
	Same (DuplicateMethods (tree),
		{
			"fixture_a sv: Controller.Think defined 2 times",
			"fixture_a sv: Soldier.RouteStale defined 2 times"
		}
	)
end)

T.test ("(f) two parts adding the same hook key fail", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = 'hook.Add("Think", "ws_y", function() end)\nreturn {}',
			["includes/fixture_a/sv_a.lua"] = 'hook.Add("Think", "ws_x", function() end)',
			["includes/fixture_a/sv_b.lua"] = 'hook.Add("Think", "ws_x", function() end)\nhook.Add("Tick", "ws_x", function() end)'
		}
	)
	Same (DuplicateWiring (tree), { "fixture_a sv: hook Think ws_x registered 2 times" })
end)

T.test ("(f) a root and a part adding the same command fail", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = 'concommand.Add("ws_x_report", function() end)\nreturn {}',
			["includes/fixture_a/sv_commands.lua"] = 'concommand.Add("ws_x_report", function() end)'
		}
	)
	Same (DuplicateWiring (tree), { "fixture_a sv: concommand ws_x_report registered 2 times" })
end)

T.test ("(f) callbacks, timers (named by a file constant) and listeners are keyed", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = table.concat (
				{
					'cvars.AddChangeCallback("mp_x", function(_, _, v) print(v, "ws_x") end, "ws_x")',
					'cvars.AddChangeCallback("mp_y", function() end, "ws_x")',
					'local TICK = "ws_x_tick"',
					"timer.Create(TICK, 1, 0, function() end)",
					'WS.Events.Listen("round_win", "ws_x", function() end)',
					"return {}"
				}, "\n"),
			["includes/fixture_a/sv_a.lua"] = table.concat (
				{
					'cvars.AddChangeCallback("mp_x", function() end, "ws_x")',
					'timer.Create("ws_x_tick", 1, 0, function() end)',
					"local E = WS.Events",
					'E.Listen("round_win", "ws_x", function() end)',
					'E.Listen("round_win", "ws_y", function() end)'
				}, "\n"),
			["includes/fixture_a/sh.lua"] = 'WS.Events.Listen("round_win", "ws_x", function() end)'
		}
	)
	Same (DuplicateWiring (tree),
		{
			"fixture_a sv: cvars mp_x ws_x registered 2 times",
			"fixture_a sv: listen round_win ws_x registered 2 times",
			"fixture_a sv: timer ws_x_tick registered 2 times"
		}
	)
end)

T.test ("(g) a realm file over the limit fails, and so does a stale pending entry", function ()
	local long = string.rep ("x = 1\n", MAX_LINES + 1)
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = long,
			["includes/fixture_a/sv_big.lua"] = long,
			["includes/fixture_a/model.lua"] = long,
			["includes/fixture_b/sv.lua"] = "return {}\n",
			["includes/fixture_c/cl.lua"] = long
		}
	)
	local over = string.format ("has %d lines, over %d", MAX_LINES + 1, MAX_LINES)
	Same (OversizeFiles (tree, { "fixture_a/sv.lua", "fixture_b/sv.lua", "fixture_gone/sv.lua" }),
		{
			"fixture_b/sv.lua is no longer over " .. MAX_LINES .. " lines: remove it from PENDING_SPLIT",
			"fixture_gone/sv.lua is pending a split but is not there",
			"fixture_a/sv_big.lua " .. over,
			"fixture_c/cl.lua " .. over
		}
	)
end)

T.test ("(h) a field a split controller's method assigns that its root does not declare fails", function ()
	local tree = FixtureTree (
		{
			["includes/fixture_a/sv.lua"] = table.concat (
				{
					"local Controller = {",
					"\twar = nil, -- running",
					'\ttracks = setmetatable({}, { mode = "k" }),',
					"\t-- slots = nil, -- read when first needed",
					"}",
					'local Part = WS.IncludeParts(getfenv(1), "includes/fixture_a/")',
					'Part("sv_a", Controller)',
					"function Controller:Stop()",
					"\tself.war = nil",
					"\tself.stopped = true",
					"end",
					"return Controller"
				}, "\n"),
			["includes/fixture_a/sv_a.lua"] = table.concat (
				{
					"local Controller = ...",
					"function Controller:Start()",
					"\tself.war = {}",
					"\tself.slots = {}",
					"\tself.tracks[1] = true",
					"\tif self.paused == true then return end",
					'\tself.mode, self.extra = "k", 1',
					"\tself.Soldier = {}",
					"end",
					"function Controller.Reset(self) self.cleared = true end",
					"function Soldier:Move() self.moved = true end",
					"-- function Controller:Old() self.old = true end"
				}, "\n"),
			-- unsplit: its root alone is not checked
			["includes/fixture_b/sv.lua"] = "local Controller = {}\nfunction Controller:Start() self.war = 1 end\nreturn Controller",
			-- split, with no Controller table in its root
			["includes/fixture_c/sv.lua"] = 'local Part = WS.IncludeParts(getfenv(1), "includes/fixture_c/")\nPart("sv_x")\nreturn {}',
			["includes/fixture_c/sv_x.lua"] = "function Controller:Start() end"
		}
	)
	local undeclared = "which the root's Controller table does not declare"
	Same (UndeclaredFields (tree),
		{
			"fixture_a/sv.lua: Controller:Stop assigns self.stopped, " .. undeclared,
			"fixture_a/sv_a.lua: Controller.Reset assigns self.cleared, " .. undeclared,
			"fixture_a/sv_a.lua: Controller:Start assigns self.extra, " .. undeclared,
			"fixture_a/sv_a.lua: Controller:Start assigns self.mode, " .. undeclared,
			"fixture_c/sv.lua has parts with Controller methods but declares no local Controller = { table"
		}
	)
end)

-- The checks over the gamemode -----------------------------------------------

T.test ("(a) every part is named by exactly one Part call in its realm's root", function ()
	Same (OrphanParts (GAMEMODE), {})
end)

T.test ("(b) parts sit at the top of their feature's folder", function ()
	Same (NestedParts (GAMEMODE), {})
end)

T.test ("(c) only realm roots call WS.IncludeParts, each with its own name", function ()
	Same (PartsCallers (GAMEMODE), {})
end)

T.test ("(d) nothing requires a part", function ()
	Same (RequiredParts (GAMEMODE), {})
end)

T.test ("(e) each method is defined once per feature realm", function ()
	Same (DuplicateMethods (GAMEMODE), {})
end)

T.test ("(f) literal wiring keys are unique per feature realm", function ()
	Same (DuplicateWiring (GAMEMODE), {})
end)

T.test ("(g) no realm file is over the limit but those pending a split, which still are", function ()
	Same (OversizeFiles (GAMEMODE, PENDING_SPLIT), {})
end)

T.test ("(h) every field a split controller's method assigns is declared in its root", function ()
	Same (UndeclaredFields (GAMEMODE), {})
end)

-- Fixtures leave nothing behind --------------------------------------------------

T.test ("no fixture is under the gamemode, and the temp directory is gone", function ()
	T.eq (fixtureCount > 0,            true, "fixtures were made")
	T.eq (TEMP:sub (1, 1),             "/",  "the temp directory is absolute, outside the repo")
	T.eq (TEMP:find (T.ROOT, 1, true), nil,  "the temp directory is not in the gamemode")
	Same (Lines ("find " .. T.ROOT .. " -name '" .. FIXTURE_PREFIX .. "*'"), {}, "fixture paths under T.ROOT")
	T.eq (os.execute ("rm -rf '" .. TEMP .. "'"), 0,   "removed")
	T.eq (ReadFile (TEMP),                        nil, "the temp directory is gone")
end)

T.finish ()
