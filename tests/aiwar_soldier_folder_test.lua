-- The soldier's folder (Wetsands' entities/soldier/): the war's behaviours as the soldier's own,
-- beside both of its bodies (entities/entities/npc_nextsoldier/, entities/nextbots/ws_bot_soldier/).
-- Its files are modules named entities.soldier.<file>, which the gamemode's require and the
-- harness's find under entities/ and load without making a global of that name.
local T = dofile ("tests/harness.lua")

local FOLDER = "addons/sandcastle/gamemodes/wetsands/entities/soldier/"

-- shared_loader.lua run over fakes of what the game gives it, as Wetsands: its WS, and the LUA
-- paths it compiled. compile (path) gives a path's chunk, or nil for an empty one.
local function Loader (compile)
	local compiled = {}
	local env
	env = setmetatable (
		{
			GM = { FolderName = "wetsands" },
			SERVER = false,
			CLIENT = false,
			WS = { Logger = function () return function () end end },
			include = function () end,
			CompileFile = function (path)
				compiled [#compiled + 1] = path
				return compile and compile (path) or function () end
			end
		}, { __index = _G })
	env._G = env
	setfenv (assert (loadfile (T.ROOT .. "shared_loader.lua")), env) ()
	return env.WS, compiled
end

T.test ("a module named entities.<...> is a file of the gamemode's entities/, in the harness and the game", function ()
	T.eq (T.Path ("entities.soldier.doctrine"), FOLDER .. "doctrine.lua", "the harness's path")
	local WS = Loader ()
	T.eq (WS.ModuleFile ("entities.soldier.doctrine"), "wetsands/entities/soldier/doctrine.lua", "the game's")
	T.eq (WS.ModuleFile ("features.aiwar.model"), "wetsands/gamemode/features/aiwar/model.lua", "a feature's model")
	T.eq (WS.ModuleFile ("games.gameplay.teams"), "wetsands/gamemode/includes/gameplay/teams.lua", "a games module")
end)

-- Lua's module builds a new module's dotted name in the globals, as features and includes are
-- built; it takes the table package.loaded already has for the name without doing so.
T.test ("the game's require loads a module of entities/ without making a global of its name", function ()
	local NAME = "entities.fake_folder.fake_part"
	local WS = Loader (function (path)
		if path ~= "wetsands/entities/fake_folder/fake_part.lua" then return nil end
		return assert (loadstring ("module (...)\nVALUE = 7"))
	end)
	local before = {}
	for key in pairs (_G) do before [key] = true end
	local module = WS.require (NAME)
	package.loaded [NAME] = nil
	T.eq (module.VALUE,            7,    "the module, loaded")
	T.eq (module._NAME,            NAME, "named as module names one")
	T.eq (rawget (_G, "entities"), nil,  "no global entities")
	for key in pairs (_G) do T.eq (before [key], true, "the global " .. tostring (key) .. " was there before") end
end)

T.finish ()
