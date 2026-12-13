-- The dev workbench's reload of an entity (sandcastle_dev's sv_reload.lua): a file of a gamemode's
-- or an addon's entity is registered again as its class. A folder entity's class is its folder's,
-- whichever of its files changed, and the server loads it by its init.lua, as GMod does; an
-- entity on its own is its file's, run itself. Run under fakes of GMod's libraries: what the
-- reload compiled, registered and pushed to clients is kept for the test to read.
local T = dofile ("tests/harness.lua")

local RELOAD = "addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua"
local MOUNTS = "addons/sandcastle_dev/lua/sandcastle_dev/sv_mounts.lua"
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/entities/entities/"
local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/"
local NEXTSOLDIER = "addons/nextsoldier/lua/entities/"

-- GMod's string extensions the reload reads.
local STRING =
{
	StartWith = function (s, prefix) return string.sub (s, 1, #prefix) == prefix end,
	EndsWith = function (s, suffix) return suffix == "" or string.sub (s, -#suffix) == suffix end,
	PatternSafe = function (s) return (string.gsub (s, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")) end
}

-- sv_reload.lua loaded under fakes, `registered` the classes the server has: the workbench's dev
-- table, and what it did (compiled: the files run; registered: class -> its ENT; clients: the
-- files pushed to clients; included: what a file's include ("shared.lua") ran; globals: the
-- reload's globals). A broken
-- workbench's files raise an error as they run.
local function Workbench (registered, broken)
	local did = { compiled = {}, registered = {}, clients = {} }
	local env
	local dev =
	{
		require = T.require,
		capture = function () return {} end,
		apply = function () return { ok = true } end,
		WhenReady = function (_, ready) ready () end,
		Command = function () end,
		Fail = function (message) error (message, 2) end,
		run_entity_on_clients = function (path)
			did.clients [#did.clients + 1] = path
			return 0
		end
	}
	env = setmetatable (
		{
			dev = dev,
			WS =
			{
				LoaderFile = function (path) return "wetsands/gamemode/" .. path end,
				require = function () end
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
				Find = function () return {}, {} end,
				Exists = function (path) return string.match (path, "/shared%.lua$") ~= nil end
			},
			include = function (path) return path end,
			AddCSLuaFile = function () end,
			-- a file that includes shared.lua with what it is given, and fills ENT
			CompileFile = function (path)
				did.compiled [#did.compiled + 1] = path
				return function ()
					local include = getfenv (1).include
					did.included = include and include ("shared.lua")
					if broken then error ("broken", 0) end
					env.ENT.Ran = path
				end
			end,
			scripted_ents =
			{
				GetStored = function (class) return registered [class] end,
				Register = function (ENT, class) did.registered [class] = ENT end
			}
		}, { __index = _G })
	-- vfs over the same fake files, and the workbench's own mounts, which its loader runs first
	T.MountFakeFiles (env.file)
	setfenv (assert (loadfile (MOUNTS)), env) ()
	setfenv (assert (loadfile (RELOAD)), env) ()
	did.globals = env
	return dev, did
end

local REGISTERED =
{
	func_croc = {},
	base_nextbot2 = {},
	func_respawnflag = {}
}

T.test ("a folder entity's init.lua reloads as its folder's class, init.lua run", function ()
	local dev, did = Workbench (REGISTERED)
	local result = dev.reload ({ files = { WETSANDS .. "func_croc/init.lua" } })
	local init = "wetsands/entities/entities/func_croc/init.lua"
	T.eq (#result.refused,                 0,                    "refused")
	T.eq (result.reloaded [1].entity,      "func_croc",          "the class reloaded")
	T.eq (table.concat (did.compiled),     init,                 "the file run")
	T.eq (did.registered.func_croc.Folder, "entities/func_croc", "its ENT's folder")
	T.eq (did.registered.func_croc.Ran,    init,                 "registered what init.lua filled")
end)

T.test ("any other file of the folder reloads its class by init.lua: shared.lua, a part below it", function ()
	local dev, did = Workbench (REGISTERED)
	local shared = dev.reload ({ files = { WETSANDS .. "func_croc/shared.lua" } })
	T.eq (shared.reloaded [1].entity, "func_croc",                                     "shared.lua's class")
	T.eq (did.compiled [1],           "wetsands/entities/entities/func_croc/init.lua", "shared.lua: init.lua run")
	local part = dev.reload ({ files = { NEXTSOLDIER .. "base_nextbot2/locomotion/sv_model.lua" } })
	T.eq (part.reloaded [1].entity, "base_nextbot2",                   "an addon's entity, a part in a subfolder")
	T.eq (did.compiled [2],         "entities/base_nextbot2/init.lua", "the part: init.lua run")
end)

-- GMod finds a name beside the file including it only for files its own loader ran: a chunk the
-- reload compiles is given an include that looks in its folder first.
T.test ("a folder entity's init.lua includes its files beside it", function ()
	local dev, did = Workbench (REGISTERED)
	dev.reload ({ files = { WETSANDS .. "func_croc/init.lua" } })
	T.eq (did.included, "wetsands/entities/entities/func_croc/shared.lua", "include (\"shared.lua\")")
end)

T.test ("a file that errors as it runs registers nothing and leaves ENT as it was", function ()
	local dev, did = Workbench (REGISTERED, true)
	did.globals.ENT = "the caller's"
	local ok, err = pcall (dev.reload, { files = { WETSANDS .. "func_croc/init.lua" } })
	T.eq (ok,                                             false,          "the reload fails")
	T.eq (tostring (err):find ("broken", 1, true) ~= nil, true,           "naming the error")
	T.eq (did.registered.func_croc,                       nil,            "registered")
	T.eq (did.globals.ENT,                                "the caller's", "ENT")
end)

T.test ("files of one folder reload their class once", function ()
	local dev, did = Workbench (REGISTERED)
	local folder = WETSANDS .. "func_croc/"
	local result = dev.reload ({ files = { folder .. "init.lua", folder .. "cl_init.lua", folder .. "shared.lua" } })
	T.eq (#result.reloaded, 1, "reloads")
	T.eq (#did.compiled,    1, "runs of init.lua")
end)

-- Its client files are its cl_init.lua and what that includes beside it, which a chunk run on
-- clients cannot reach: clients keep what they were sent, and the reload says so.
T.test ("a folder entity's files are not pushed to clients; an entity on its own still is", function ()
	local dev, did = Workbench (REGISTERED)
	local folder = dev.reload ({ files = { WETSANDS .. "func_croc/shared.lua" } })
	T.eq (#did.clients,                       0,        "a folder entity's pushes")
	T.eq (type (folder.reloaded [1].clients), "nil",    "nothing pushed")
	T.eq (type (folder.reloaded [1].note),    "string", "the reload says why")
	local single = dev.reload ({ files = { SANDCASTLE .. "func_respawnflag.lua" } })
	T.eq (single.reloaded [1].entity, "func_respawnflag", "a gamemode's entity on its own")
	T.eq (did.compiled [2],           "sandcastle/entities/entities/func_respawnflag.lua", "its own file run")
	T.eq (did.clients [1],            "sandcastle/entities/entities/func_respawnflag.lua", "and pushed to clients")
end)

T.test ("a class the server has not registered is skipped, its file not run", function ()
	local dev, did = Workbench ({})
	local result = dev.reload ({ files = { WETSANDS .. "func_croc/init.lua" } })
	T.eq (#result.reloaded,   0,                             "reloaded")
	T.eq (result.skipped [1], "func_croc is not registered", "skipped")
	T.eq (#did.compiled,      0,                             "files run")
end)

T.finish ()
