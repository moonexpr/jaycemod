-- Prints what `sand_hotswap_library <library>` would list on the server
-- (swappable methods, refused ones with their reasons), headlessly: the
-- library's server root loads once as the live controller in a fake GMod, then
-- the server's hotswap.lua reruns it as it does in game. Every engine
-- global the files read is a stub of its own name (any field of it, and
-- any call, is the stub), so a stub is never mistaken for a table the
-- fresh controller holds. Diff the output before and after splitting a
-- controller: a split must not change which methods swap.
--
--   luajit sandcastle_dev/probes/hotswap_listing.lua capture   (from the repo root)
local T = dofile ("tests/harness.lua")

local library = assert (arg [1], "usage: hotswap_listing.lua <library>")
local ROOT_FILE = T.LibraryFolder (library) .. "sv.lua"

local stubs = {}
local function Stub (name)
	if not stubs [name] then
		local stub = setmetatable ({}, {})
		getmetatable (stub).__index = function () return stub end
		getmetatable (stub).__call = function () return stub end
		stubs [name] = stub
	end
	return stubs [name]
end

-- Globals: the real ones, then a stub per missing name.
local globals = setmetatable ({},
	{
		__index = function (_, name)
			local value = _G [name]
			if value == nil then return Stub (name) end
			return value
		end
	}
)

local events = setmetatable ({}, { __index = function (_, name) return Stub ("WS.Events." .. name) end })
local CHUNK_ENV = globals
local WS = setmetatable (
	{
		IncludeParts = T.IncludeParts,
		Events = events
	}, { __index = function (_, name) return Stub ("WS." .. name) end })
-- hotswap.lua reads the module environment off WS.require's upvalues, and
-- files through the loader's WS.LoaderFile and WS.ModuleFile
function WS.require (name)
	local _ = CHUNK_ENV
	return T.require (name)
end
WS.LoaderFile = T.File
WS.ModuleFile = T.Path

local live
local GAMEMODE =
{
	Include = function (_, name)
		if name == library then return live end
		return Stub ("library " .. name)
	end,
	IsIncluded = function (_, name) return name == library end
}
local door = setmetatable ({ RegisterDirector = function (director) return director end, FindDirector = function () return live end },
	{ __index = function (_, name) return Stub ("battle_brawlers." .. name) end })
local liveEnv = setmetatable ({ WS = WS, GAMEMODE = GAMEMODE, battle_brawlers = door }, { __index = globals })
live = setfenv (assert (loadfile (T.ROOT .. ROOT_FILE)), liveEnv) ()

local commands = {}
local hotswapEnv = setmetatable (
	{
		WS = WS,
		GAMEMODE = GAMEMODE,
		battle_brawlers = door,
		_G = globals,
		CompileFile = function (path) return assert (loadfile (path)) end,
		concommand = { Add = function (name, fn) commands [name] = fn end },
		IsValid = function (v) return v ~= nil end
	}, { __index = _G })
setfenv (assert (loadfile ("addons/sandcastle_dev/lua/sandcastle_dev/hotswap.lua")), hotswapEnv) ()
commands.sand_hotswap_library (nil, nil, { library })
