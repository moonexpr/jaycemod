-- The dev workbench's reload on vfs (sandcastle_dev's sv_reload.lua): a file named by a virtual
-- path (A/sv_lanes.lua) reloads as its LUA path does, one vfs cannot resolve on the LUA path is
-- refused with vfs's reason, a real path is taken as before, and the scan for changed files walks
-- the folders through vfs, its caches dropped as a reload begins and ends. Run under fakes of
-- GMod's libraries, vfs's default table over the fake file library (T.MountFakeFiles).
local T = dofile ("tests/harness.lua")

local MOUNTS = "addons/sandcastle_dev/lua/sandcastle_dev/sv_mounts.lua"
local RELOAD = "addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua"
local LANES = "wetsands/gamemode/battle_brawlers/sv_lanes.lua"

local STRING =
{
	StartWith = function (s, prefix) return string.sub (s, 1, #prefix) == prefix end,
	EndsWith = function (s, suffix) return suffix == "" or string.sub (s, -#suffix) == suffix end,
	PatternSafe = function (s) return (string.gsub (s, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")) end
}

local ROOTS = { "nextbots/", "sandcastle/entities/nextbots/", "wetsands/entities/nextbots/" }

local function Tree ()
	return
	{
		["nextbots/"] = { { "base_nextbot_player.lua" }, {} },
		["wetsands/entities/nextbots/"] = { {}, { "player_beachbot" } },
		["wetsands/entities/nextbots/player_beachbot/"] = { { "init.lua" }, {} }
	}
end

-- sv_mounts.lua and sv_reload.lua under fakes; tree: LUA folder -> { files, folders } that
-- file.Find answers, times: LUA path -> what file.Time answers (1 for the rest). did.loaded holds
-- each LoadClass call as { root, name }, did.found how often file.Find was asked.
local function Workbench (tree, times)
	local did = { loaded = {}, found = 0 }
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
		LoadClass = function (_, root, name) did.loaded [#did.loaded + 1] = { root = root, name = name } end
	}
	local file =
	{
		Time = function (path) return times and times [path] or 1 end,
		Find = function (pattern)
			did.found = did.found + 1
			local found = tree [string.gsub (pattern, "%*$", "")] or {}
			return found [1] or {}, found [2] or {}
		end,
		Read = function () return nil end,
		Exists = function () return false end,
		IsDir = function () return false end
	}
	T.MountFakeFiles (file)
	local env = setmetatable (
		{
			dev = dev,
			WS =
			{
				LoaderFile = function (path) return "wetsands/gamemode/" .. path end,
				require = function () end
			},
			battle_brawlers = { FindDirector = function () return nil end },
			nextbot2 = { player = player },
			gmod = { GetGamemode = function () return {} end },
			string = setmetatable (STRING, { __index = string }),
			math = setmetatable ({ Round = function (x) return x end }, { __index = math }),
			SysTime = os.clock,
			print = function () end,
			file = file,
			include = function () end,
			AddCSLuaFile = function () end
		}, { __index = _G })
	setfenv (assert (loadfile (MOUNTS)), env) ()
	setfenv (assert (loadfile (RELOAD)), env) ()
	return dev, did
end

-- What a reload did, as text two reloads can be compared by.
local function Summary (result)
	local reloaded = {}
	for i, done in ipairs (result.reloaded) do
		reloaded [i] = tostring (done.nextbot or done.entity or done.controller or done.module)
	end
	return table.concat (
		{
			"reloaded: " .. table.concat (reloaded, ", "),
			"skipped: " .. table.concat (result.skipped, ", "),
			"refused: " .. table.concat (result.refused, ", "),
			"ok: " .. tostring (result.ok)
		}, "; ")
end

T.test ("the workbench mounts itself: W its addon, W/lua the LUA root", function ()
	Workbench (Tree ())
	T.eq (vfs.ResolvePath ("W/lua/sandcastle_dev/sv_reload.lua"),        "sandcastle_dev/sv_reload.lua", "W/lua")
	T.eq (vfs.ResolvePath ("W/lua/sandcastle_dev/sv_reload.lua", "MOD"), RELOAD,                         "W, its addon")
end)

T.test ("a war's file by its virtual path reloads as its LUA path does", function ()
	local dev = Workbench (Tree ())
	local byVirtualPath = dev.reload ({ files = { "A/sv_lanes.lua" } })
	local byLuaPath = dev.reload ({ files = { LANES } })
	T.eq (Summary (byVirtualPath),   Summary (byLuaPath),                                       "the same reload")
	T.eq (byVirtualPath.skipped [1], "the battle_brawlers library is not included on this map", "taken as the war's file")
end)

T.test ("a virtual path is stamped under its LUA path", function ()
	local dev = Workbench (Tree (), { [LANES] = 9 })
	dev.reload ({ files = { "A/sv_lanes.lua" } })
	T.eq (dev.reload_live.stamps [LANES],            9,   "the LUA path's time")
	T.eq (dev.reload_live.stamps ["A/sv_lanes.lua"], nil, "nothing under the virtual path")
end)

T.test ("a bot class's file by its virtual path loads its class from its root", function ()
	local dev, did = Workbench (Tree ())
	local result = dev.reload ({ files = { "E/nextbots/player_beachbot/init.lua" } })
	T.eq (#result.refused,     0,                             "refused")
	T.eq (#did.loaded,         1,                             "LoadClass calls")
	T.eq (did.loaded [1].root, "wetsands/entities/nextbots/", "its root")
	T.eq (did.loaded [1].name, "player_beachbot",             "its name")
end)

T.test ("a virtual path with no LUA root is refused with vfs's reason", function ()
	local dev, did = Workbench (Tree ())
	local result = dev.reload ({ files = { "NB/native/src/x.rs", "E/nextbots/player_beachbot/init.lua" } })
	T.eq (#result.refused,                                                1,     "refused")
	T.eq (result.refused [1]:find ("NB/native/src/x.rs", 1, true) ~= nil, true,  "names the path: " .. result.refused [1])
	T.eq (result.refused [1]:find ("NB has no LUA root", 1, true) ~= nil, true,  "and why: " .. result.refused [1])
	T.eq (result.ok,                                                      false, "the reload is not ok")
	T.eq (#did.loaded,                                                    1,     "the rest still reloads")
end)

T.test ("a virtual path under no mount is refused", function ()
	local dev = Workbench (Tree ())
	local result = dev.reload ({ files = { "Nope/sv.lua" } })
	T.eq (#result.reloaded,                                        0,    "reloaded")
	T.eq (result.refused [1]:find ("Nope/sv.lua", 1, true) ~= nil, true, "names the path: " .. result.refused [1])
	T.eq (result.refused [1]:find ("no mount", 1, true) ~= nil,    true, "and why: " .. result.refused [1])
end)

T.test ("a repo path and a LUA path are taken as before", function ()
	local dev, did = Workbench (Tree ())
	dev.reload ({ files = { "addons/sandcastle/gamemodes/wetsands/entities/nextbots/player_beachbot/init.lua" } })
	dev.reload ({ files = { "nextbots/base_nextbot_player.lua" } })
	T.eq (did.loaded [1].name, "player_beachbot",     "a repo path")
	T.eq (did.loaded [2].name, "base_nextbot_player", "a LUA path")
end)

T.test ("the scan finds a changed file by walking the folders", function ()
	local times = {}
	local dev, did = Workbench (Tree (), times)
	T.eq (#dev.reload ().reloaded, 0, "nothing changed yet")
	times ["wetsands/entities/nextbots/player_beachbot/init.lua"] = 2
	local result = dev.reload ()
	T.eq (#did.loaded,         1,                 "LoadClass calls")
	T.eq (did.loaded [1].name, "player_beachbot", "the changed class")
	T.eq (#result.refused,     0,                 "refused")
end)

T.test ("the scan reads the disk afresh: a file added since the last is found", function ()
	local tree = Tree ()
	local dev, did = Workbench (tree)
	dev.reload ()
	tree ["nextbots/"] = { { "base_nextbot_player.lua" }, { "new_walker" } }
	tree ["nextbots/new_walker/"] = { { "init.lua" }, {} }
	dev.reload ()
	T.eq (#did.loaded,         1,            "LoadClass calls")
	T.eq (did.loaded [1].name, "new_walker", "the class added")
end)

T.test ("a reload leaves vfs's lookup caches empty, for what runs after it", function ()
	local dev, did = Workbench (Tree ())
	dev.reload ()
	T.eq (did.found > 0,                   true, "the scan listed folders")
	T.eq (vfs.CountLookups ().lookup.size, 0,    "nothing kept")
end)

T.finish ()
