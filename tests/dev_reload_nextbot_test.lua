-- The dev workbench's reload of a NextBotPlayer class (sandcastle_dev's sv_reload.lua): a file of a
-- class in a nextbots/ folder (an addon's lua/nextbots/, a gamemode's entities/nextbots/) loads its
-- class again through nextbot2.player.LoadClass, which refreshes the live bots' brains. A class in
-- a folder is its folder's, whichever of its files changed, and loads once a reload. Run under
-- fakes of GMod's libraries: what LoadClass was asked is kept for the test to read.
local T = dofile ("tests/harness.lua")

local RELOAD = "addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua"
local MOUNTS = "addons/sandcastle_dev/lua/sandcastle_dev/sv_mounts.lua"
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/entities/nextbots/"
local NEXTBOT2 = "addons/nextsoldier/lua/nextbots/"

local STRING =
{
	StartWith = function (s, prefix) return string.sub (s, 1, #prefix) == prefix end,
	EndsWith = function (s, suffix) return suffix == "" or string.sub (s, -#suffix) == suffix end,
	PatternSafe = function (s) return (string.gsub (s, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")) end
}

-- The roots, as Roots gives them for Wetsands on Sandcastle.
local ROOTS = { "nextbots/", "sandcastle/entities/nextbots/", "wetsands/entities/nextbots/" }

-- sv_reload.lua under fakes; tree: LUA path -> { files, folders } that file.Find answers. did.loaded
-- holds each LoadClass call as { root, name, extra }, did.loader the loader it was handed.
local function Workbench (tree)
	local did = { loaded = {} }
	local dev =
	{
		capture = function () return {} end,
		apply = function () return { ok = true } end,
		WhenReady = function (_, ready) ready () end,
		Command = function () end,
		Fail = function (message) error (message, 2) end
	}
	local player =
	{
		Roots = function () return ROOTS end,
		LoadClass = function (loader, root, name, extra)
			did.loader = loader
			did.loaded [#did.loaded + 1] = { root = root, name = name, extra = extra }
			return {}
		end
	}
	local env = setmetatable (
		{
			dev = dev,
			WS =
			{
				LoaderFile = function (path) return "wetsands/gamemode/" .. path end,
				require = function () end
			},
			nextbot2 = { player = player },
			gmod = { GetGamemode = function () return {} end },
			string = setmetatable (STRING, { __index = string }),
			math = setmetatable ({ Round = function (x) return x end }, { __index = math }),
			SysTime = os.clock,
			print = function () end,
			file =
			{
				Time = function () return 1 end,
				Find = function (pattern)
					local found = tree [string.gsub (pattern, "%*$", "")] or {}
					return found [1] or {}, found [2] or {}
				end
			},
			include = function () end,
			AddCSLuaFile = function () end
		}, { __index = _G })
	-- vfs over the same fake files, and the workbench's own mounts, which its loader runs first
	T.MountFakeFiles (env.file)
	setfenv (assert (loadfile (MOUNTS)), env) ()
	setfenv (assert (loadfile (RELOAD)), env) ()
	return dev, did
end

local TREE =
{
	["nextbots/"] = { { "base_nextbot_player.lua" }, { "nextbot_walker" } },
	["wetsands/entities/nextbots/"] = { {}, { "ws_bot_soldier" } }
}

T.test ("a class's folder file loads its class again from its root", function ()
	local dev, did = Workbench (TREE)
	local result = dev.reload ({ files = { WETSANDS .. "ws_bot_soldier/init.lua" } })
	T.eq (#result.refused,             0,                             "refused")
	T.eq (result.reloaded [1].nextbot, "ws_bot_soldier",              "the class reloaded")
	T.eq (#did.loaded,                 1,                             "LoadClass calls")
	T.eq (did.loaded [1].root,         "wetsands/entities/nextbots/", "its root")
	T.eq (did.loaded [1].name,         "ws_bot_soldier",              "its name")
	T.eq (did.loaded [1].extra,        nil,                           "nothing more: a brain is the server's")
end)

T.test ("an addon's class on its own file, and a part below a folder class, reload by name", function ()
	local dev, did = Workbench (TREE)
	dev.reload ({ files = { NEXTBOT2 .. "base_nextbot_player.lua" } })
	T.eq (did.loaded [1].root, "nextbots/",           "the addon's root")
	T.eq (did.loaded [1].name, "base_nextbot_player", "a file's class")
	dev.reload ({ files = { NEXTBOT2 .. "nextbot_walker/parts/sv_walk.lua" } })
	T.eq (did.loaded [2].name, "nextbot_walker", "a part's class is its folder's")
end)

T.test ("files of one class reload it once", function ()
	local dev, did = Workbench (TREE)
	local folder = WETSANDS .. "ws_bot_soldier/"
	local result = dev.reload ({ files = { folder .. "init.lua", folder .. "shared.lua", folder .. "cl_init.lua" } })
	T.eq (#result.reloaded, 1, "reloads")
	T.eq (#did.loaded,      1, "LoadClass calls")
end)

T.test ("the loader handed to LoadClass is GMod's: Find and Include, sending nothing", function ()
	local dev, did = Workbench (TREE)
	dev.reload ({ files = { WETSANDS .. "ws_bot_soldier/init.lua" } })
	local files, folders = did.loader.Find ("wetsands/entities/nextbots/")
	T.eq (folders [1],               "ws_bot_soldier", "Find reads file.Find")
	T.eq (#files,                    0,                "its files")
	T.eq (type (did.loader.Include), "function",       "Include")
	T.eq (did.loader.Send,           nil,              "no Send: clients simulate no brain")
end)

-- A class a later root also has is the later root's: loading the earlier one would put it over
-- the one the bots run.
T.test ("a class a later root replaces is skipped, its file not loaded", function ()
	local tree =
	{
		["nextbots/"] = { {}, { "ws_bot_soldier" } },
		["wetsands/entities/nextbots/"] = { {}, { "ws_bot_soldier" } }
	}
	local dev, did = Workbench (tree)
	local result = dev.reload ({ files = { NEXTBOT2 .. "ws_bot_soldier/init.lua" } })
	T.eq (#result.reloaded,                                                        0,    "reloaded")
	T.eq (#did.loaded,                                                             0,    "LoadClass calls")
	T.eq (result.skipped [1]:find ("wetsands/entities/nextbots/", 1, true) ~= nil, true, "names the root it is under")
end)

T.test ("a nextbots/ file is not an entity's", function ()
	local dev = Workbench (TREE)
	local result = dev.reload ({ files = { NEXTBOT2 .. "base_nextbot_player.lua" } })
	T.eq (result.reloaded [1].entity, nil, "an entity reload")
end)

T.finish ()
