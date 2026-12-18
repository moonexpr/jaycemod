-- The dev workbench's reload of a library (sandcastle_dev's sv_reload.lua): the gamemode's
-- includes/modules/<name>.lua is a global library declared with a named module, included by a line
-- of the gamemode's root, so it is no games module and no root file to refuse. Its reload compiles
-- its file and runs it again in place, once: module keeps the table, and the table keeps what the
-- library holds (battle_brawlers's director). One this map has not loaded is skipped. Run under fakes
-- of GMod's libraries: each file a reload ran is kept, in order, for the test to read.
local T = dofile ("tests/harness.lua")

local RELOAD = "addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua"
local MOUNTS = "addons/sandcastle_dev/lua/sandcastle_dev/sv_mounts.lua"
local LIBRARY = "wetsands/gamemode/includes/modules/battle_brawlers.lua"
local REPO_LIBRARY = "addons/sandcastle/gamemodes/" .. LIBRARY
local UNLOADED = "addons/sandcastle/gamemodes/wetsands/gamemode/includes/modules/fake_library.lua"

local STRING =
{
	StartWith = function (s, prefix) return string.sub (s, 1, #prefix) == prefix end,
	EndsWith = function (s, suffix) return suffix == "" or string.sub (s, -#suffix) == suffix end,
	PatternSafe = function (s) return (string.gsub (s, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")) end
}

-- The LUA tree the fakes answer: folder -> { files, folders }.
local FOLDERS =
{
	["wetsands/gamemode/"] = { { "init.lua", "shared.lua" }, { "features", "includes" } },
	["wetsands/gamemode/includes/"] = { {}, { "modules" } },
	["wetsands/gamemode/includes/modules/"] = { { "fake_library.lua", "battle_brawlers.lua" }, {} },
	["nextbots/"] = { {}, {} }
}

-- sv_reload.lua under fakes: the workbench's dev table, and the files its reloads compiled and
-- ran (ran), in order.
local function Workbench ()
	local did = { ran = {} }
	local dev =
	{
		capture = function () return {} end,
		apply = function () return { ok = true } end,
		WhenReady = function (_, ready) ready () end,
		Command = function () end,
		Fail = function (message) error (message, 2) end
	}
	local env = setmetatable (
		{
			dev = dev,
			WS =
			{
				LoaderFile = function (path) return "wetsands/gamemode/" .. path end,
				require = function () end,
				FeatureLoaded = function () return false end,
				Feature = function (name) error ("a library's reload loads no feature: " .. tostring (name)) end
			},
			nextbot2 = { player = { Roots = function () return { "nextbots/" } end } },
			gmod = { GetGamemode = function () return {} end },
			string = setmetatable (STRING, { __index = string }),
			math = setmetatable ({ Round = function (x) return x end }, { __index = math }),
			SysTime = os.clock,
			isfunction = function (value) return type (value) == "function" end,
			print = function () end,
			file =
			{
				Time = function () return 1 end,
				Find = function (pattern)
					local found = FOLDERS [string.gsub (pattern, "%*$", "")] or {}
					return found [1] or {}, found [2] or {}
				end,
				Read = function () return nil end,
				Exists = function () return false end
			},
			include = function () end,
			AddCSLuaFile = function () end,
			CompileFile = function (path)
				return function () did.ran [#did.ran + 1] = path end
			end,
			scripted_ents =
			{
				GetStored = function () return {} end,
				Register = function () end
			}
		}, { __index = _G })
	-- vfs over the same fake files, and the workbench's own mounts, which its loader runs first
	T.MountFakeFiles (env.file)
	setfenv (assert (loadfile (MOUNTS)), env) ()
	setfenv (assert (loadfile (RELOAD)), env) ()
	return dev, did
end

T.test ("a loaded library's file is compiled and run again in place, once", function ()
	T.BattleBrawlers ()
	local dev, did = Workbench ()
	local result = dev.reload ({ files = { REPO_LIBRARY, LIBRARY } })
	T.eq (table.concat (result.refused, "; "), "",             "refused")
	T.eq (table.concat (result.skipped, "; "), "",             "skipped")
	T.eq (table.concat (did.ran, ", "),        LIBRARY,        "its file run once, however often it is named")
	T.eq (#result.reloaded,                    1,              "one reload")
	T.eq (result.reloaded [1].library,         "battle_brawlers", "reported by its name")
	T.eq (result.ok,                           true,           "the reload passed")
end)

T.test ("a library this map has not loaded is skipped, with the reason", function ()
	local dev, did = Workbench ()
	local result = dev.reload ({ files = { UNLOADED } })
	T.eq (table.concat (result.refused, "; "), "", "refused")
	T.eq (#did.ran,                            0,  "nothing run")
	T.eq (#result.reloaded,                    0,  "nothing reloaded")
	T.eq (#result.skipped,                     1,  "skipped")
	T.eq (result.skipped [1], "fake_library is not loaded on this map")
end)

T.test ("a file below a library's folder is no library", function ()
	local dev, did = Workbench ()
	local result = dev.reload ({ files = { "wetsands/gamemode/includes/modules/deeper/battle_brawlers.lua" } })
	T.eq (#did.ran,         0, "nothing run")
	T.eq (#result.reloaded, 0, "nothing reloaded")
end)

T.finish ()
