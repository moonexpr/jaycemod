-- The dev workbench's reload of the soldier's folder (sandcastle_dev's sv_reload.lua): Wetsands'
-- entities/soldier/ holds modules (entities.soldier.<file>) outside gamemode/, whose actions name
-- one another through action_registry. Any of its files changed reloads every one of them this
-- map has loaded, once, in name order. Run under fakes of GMod's libraries: what each reload ran
-- is kept, in order, for the test to read.
local T = dofile ("tests/harness.lua")

local RELOAD = "addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua"
local MOUNTS = "addons/sandcastle_dev/lua/sandcastle_dev/sv_mounts.lua"
local FOLDER = "wetsands/entities/soldier/"
local REPO_FOLDER = "addons/sandcastle/gamemodes/" .. FOLDER

local STRING =
{
	StartWith = function (s, prefix) return string.sub (s, 1, #prefix) == prefix end,
	EndsWith = function (s, suffix) return suffix == "" or string.sub (s, -#suffix) == suffix end,
	PatternSafe = function (s) return (string.gsub (s, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")) end
}

-- The LUA tree the fakes answer: folder -> { files, folders }.
local FOLDERS =
{
	["wetsands/gamemode/"] = { { "init.lua", "soldier.lua" }, {} },
	["wetsands/entities/entities/"] = { { "func_croc.lua" }, {} },
	["wetsands/entities/soldier/"] = { { "carnage.lua", "doctrine.lua", "travel.lua" }, {} },
	["wetsands/entities/weapons/"] = { { "weapon_fake.lua" }, {} }
}

-- sv_reload.lua under fakes, on a map that has loaded the modules named (each an empty table in
-- package.loaded until Unload): the workbench's dev table, and what it did (ran: "module <name>"
-- for each module's chunk run again, in order). With compilesFiles, a file's chunk is the repo's
-- own, run for real.
local function Workbench (loaded, compilesFiles)
	local did = { ran = {} }
	local CHUNK_ENV = setmetatable ({ require = T.require }, { __index = _G })
	for _, name in ipairs (loaded) do package.loaded [name] = {} end
	function did.Unload ()
		for _, name in ipairs (loaded) do package.loaded [name] = nil end
	end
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
				ModuleFile = function (name) return "wetsands/" .. string.gsub (name, "%.", "/") .. ".lua" end,
				require = function () return CHUNK_ENV end
			},
			nextbot2 = { player = { Roots = function () return {} end } },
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
				Read = function () return "" end,
				Exists = function () return false end
			},
			CompileFile = function (path)
				local part = string.match (path, "^wetsands/entities/soldier/([%w_]+)%.lua$")
				if compilesFiles then return assert (loadfile (T.File (path))) end
				return function (name)
					T.eq (name, "entities.soldier." .. tostring (part), path .. " is run as its module")
					did.ran [#did.ran + 1] = "module " .. name
				end
			end
		}, { __index = _G })
	T.MountFakeFiles (env.file)
	setfenv (assert (loadfile (MOUNTS)), env) ()
	setfenv (assert (loadfile (RELOAD)), env) ()
	return dev, did
end

local LOADED = { "entities.soldier.travel", "entities.soldier.doctrine" }

T.test ("a file of the soldier's folder is a soldier reload, by its LUA, repo or virtual path", function ()
	for _, path in ipairs ({ FOLDER .. "travel.lua", REPO_FOLDER .. "travel.lua", "SO/travel.lua" }) do
		local dev, did = Workbench (LOADED)
		local result = dev.reload ({ files = { path } })
		did.Unload ()
		T.eq (table.concat (result.refused, "; "), "", path .. ": refused")
		T.eq (#result.reloaded,                    1,  path .. ": one reload")
		T.eq (table.concat (result.reloaded [1].soldier, ", "), "entities.soldier.doctrine, entities.soldier.travel",
			path .. ": the soldier's modules this map has loaded")
	end
end)

T.test ("a weapon's file and a root file named soldier are no soldier reload", function ()
	for _, path in ipairs ({ "wetsands/entities/weapons/weapon_fake.lua", "wetsands/gamemode/soldier.lua" }) do
		local dev, did = Workbench (LOADED)
		local result = dev.reload ({ files = { path } })
		did.Unload ()
		T.eq (#result.refused,                                        1,    path .. ": refused")
		T.eq (result.refused [1]:find ("root files", 1, true) ~= nil, true, result.refused [1])
		T.eq (#did.ran,                                               0,    path .. ": nothing reloaded")
	end
end)

T.test ("the folder's changed files make one reload: every loaded module once, in name order", function ()
	local dev, did = Workbench (LOADED)
	local result = dev.reload ({ files = { FOLDER .. "travel.lua", FOLDER .. "carnage.lua", FOLDER .. "doctrine.lua" } })
	did.Unload ()
	T.eq (table.concat (did.ran, ", "), "module entities.soldier.doctrine, module entities.soldier.travel", "ran")
	T.eq (#result.reloaded, 1, "one reload")
	T.eq (table.concat (result.refused, "; "), "", "refused")
	T.eq (table.concat (result.skipped, "; "), "entities.soldier.carnage is not loaded on this map", "skipped")
end)

T.test ("a map that has loaded none of the folder reloads none of it", function ()
	local dev, did = Workbench ({})
	local result = dev.reload ({ files = { FOLDER .. "travel.lua" } })
	T.eq (#did.ran,                            0,                                                   "nothing ran")
	T.eq (#result.reloaded,                    0,                                                   "nothing reloaded")
	T.eq (table.concat (result.refused, "; "), "",                                                  "refused")
	T.eq (table.concat (result.skipped, "; "), "entities.soldier.travel is not loaded on this map", "skipped")
end)

T.test ("the scan's stamps include the folder's files", function ()
	local dev, did = Workbench ({})
	did.Unload ()
	T.eq (dev.reload_live.stamps [FOLDER .. "travel.lua"],   1, "a file of the folder")
	T.eq (dev.reload_live.stamps [FOLDER .. "doctrine.lua"], 1, "another")
end)

-- Over the real registry and the folder's own files: a registered class is refilled in place, so
-- what holds the class or an instance of it runs the new code.
T.test ("a reload of the folder gives a live Travel the new hooks, on the class table it had", function ()
	T.require ("entities.soldier.travel")
	local class = action_registry.Get ("Travel")
	local instance = setmetatable ({}, class)
	local update = instance.Update
	T.eq (type (update), "function", "a Travel updates")
	local dev = Workbench ({}, true)
	local result = dev.reload ({ files = { "SO/travel.lua" } })
	T.eq (table.concat (result.refused, "; "), "", "refused")
	T.eq (table.concat (result.reloaded [1].soldier, " "):find ("entities.soldier.travel", 1, true) ~= nil, true,
		"travel.lua among the modules run again")
	T.eq (action_registry.Get ("Travel"), class,      "the class is the table it was")
	T.eq (type (instance.Update),         "function", "the instance still updates")
	T.eq (instance.Update ~= update,      true,       "by a new function")
end)

T.finish ()
