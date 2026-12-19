-- The dev workbench's reload of a trait (sandcastle_dev's sv_reload.lua): a gamemode's
-- includes/trait_<name>.lua is no module and no root file, but a file other files include. Its
-- reload finds them (the gamemode's entities, its NextBotPlayer classes and its libraries, whose
-- text includes its path) and reloads each through its own kind, once, in the reload's order. A
-- trait nothing there includes is still refused as a root file. Run under fakes of GMod's
-- libraries: what each reload ran is kept, in order, for the test to read.
local T = dofile ("tests/harness.lua")

local RELOAD = "addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua"
local MOUNTS = "addons/sandcastle_dev/lua/sandcastle_dev/sv_mounts.lua"
local TRAIT = "wetsands/gamemode/includes/trait_soldier.lua"
local REPO_TRAIT = "addons/sandcastle/gamemodes/" .. TRAIT
local TEAMPLAY = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/trait_teamplay.lua"

local STRING =
{
	StartWith = function (s, prefix) return string.sub (s, 1, #prefix) == prefix end,
	EndsWith = function (s, suffix) return suffix == "" or string.sub (s, -#suffix) == suffix end,
	PatternSafe = function (s) return (string.gsub (s, "[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%0")) end
}

local INCLUDE = 'include ("' .. TRAIT .. '")'

-- The LUA tree the fakes answer: folder -> { files, folders }, and file -> its text.
local FOLDERS =
{
	["wetsands/gamemode/"] = { { "init.lua", "shared.lua" }, { "battle_brawlers", "includes" } },
	["wetsands/gamemode/includes/"] = { { "trait_soldier.lua" }, { "flag" } },
	["wetsands/gamemode/battle_brawlers/"] = { { "sv.lua", "sv_map.lua" }, {} },
	["wetsands/gamemode/includes/flag/"] = { { "sv.lua" }, {} },
	["wetsands/entities/entities/"] = { { "func_croc.lua" }, { "npc_nextsoldier" } },
	["wetsands/entities/entities/npc_nextsoldier/"] = { { "init.lua", "shared.lua", "sv_port.lua" }, {} },
	["nextbots/"] = { { "base_nextbot_player.lua" }, {} },
	["sandcastle/entities/nextbots/"] = { {}, {} },
	["wetsands/entities/nextbots/"] = { {}, { "player_beachbot" } },
	["wetsands/entities/nextbots/player_beachbot/"] = { { "init.lua", "sv_port.lua" }, {} }
}

local TEXTS =
{
	["wetsands/gamemode/init.lua"] = 'include ("sandcastle/gamemode/includes/trait_teamplay.lua")',
	["wetsands/gamemode/battle_brawlers/sv.lua"] = "-- " .. INCLUDE .. "\nlocal Controller = {}\nreturn Controller",
	["wetsands/gamemode/battle_brawlers/sv_map.lua"] = "local Trait = " .. INCLUDE,
	["wetsands/gamemode/includes/flag/sv.lua"] = "local Controller = {}",
	["wetsands/entities/entities/func_croc.lua"] = "ENT.Base = \"base_brush\"",
	["wetsands/entities/entities/npc_nextsoldier/init.lua"] = INCLUDE .. ".CreateEntity (ENT)",
	["wetsands/entities/entities/npc_nextsoldier/shared.lua"] = "ENT.Base = \"base_nextsoldier\"",
	["wetsands/entities/entities/npc_nextsoldier/sv_port.lua"] = INCLUDE .. ".CreatePort (Port)",
	["nextbots/base_nextbot_player.lua"] = "BOT.Base = nil",
	["wetsands/entities/nextbots/player_beachbot/init.lua"] = "local Trait = " .. INCLUDE,
	["wetsands/entities/nextbots/player_beachbot/sv_port.lua"] = INCLUDE .. ".CreatePort (BotSoldier)"
}

-- sv_reload.lua under fakes: the workbench's dev table, and what it did (ran: each reload's run,
-- "entity <class>", "nextbot <class>" or "controller <library>", in order).
local function Workbench ()
	local did = { ran = {} }
	local controller = {}
	local env
	local dev =
	{
		capture = function () return {} end,
		apply = function () return { ok = true } end,
		WhenReady = function (_, ready) ready () end,
		Command = function () end,
		Fail = function (message) error (message, 2) end
	}
	env = setmetatable (
		{
			dev = dev,
			WS =
			{
				LoaderFile = function (path) return "wetsands/gamemode/" .. path end,
				require = function () end
			},
			battle_brawlers = { FindDirector = function () return controller end },
			nextbot2 =
			{
				player =
				{
					Roots = function () return { "nextbots/", "sandcastle/entities/nextbots/", "wetsands/entities/nextbots/" } end,
					LoadClass = function (_, _, name) did.ran [#did.ran + 1] = "nextbot " .. name end
				}
			},
			gmod =
			{
				GetGamemode = function ()
					return
					{
						IsIncluded = function () return true end,
						Include = function () return controller end
					}
				end
			},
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
				Read = function (path) return TEXTS [path] end,
				Exists = function () return false end
			},
			include = function () end,
			AddCSLuaFile = function () end,
			CompileFile = function (path)
				return function () did.ran [#did.ran + 1] = "entity " .. string.match (path, "([%w_]+)/init%.lua$") end
			end,
			CompileString = function (source, name)
				local chunk = assert (loadstring (source, name))
				return function (...)
					local library = string.match (name, "gamemode/(battle_brawlers)/") or string.match (name, "includes/([%w_]+)/")
					did.ran [#did.ran + 1] = "controller " .. library
					-- run among what the reload set this one's globals to (its adopting environment)
					return setfenv (chunk, getfenv (1)) (...)
				end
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

T.test ("a trait reloads as what includes it: the entity, the bot class and the war", function ()
	local dev, did = Workbench ()
	local result = dev.reload ({ files = { REPO_TRAIT } })
	T.eq (table.concat (result.refused, "; "), "",              "refused")
	T.eq (#result.traits,                      1,               "one trait")
	T.eq (result.traits [1].trait,             "trait_soldier", "its name")
	T.eq (table.concat (result.traits [1].includers, ", "),
		"entity npc_nextsoldier, nextbot player_beachbot, controller battle_brawlers",
		"its includers, in the reload's order")
	T.eq (table.concat (did.ran, ", "), "entity npc_nextsoldier, nextbot player_beachbot, controller battle_brawlers",
		"each reloaded once, entities, then bot classes, then libraries")
	T.eq (#result.reloaded, 3, "three reloads")
end)

T.test ("a trait and a file of one of its includers reload that includer once", function ()
	local dev, did = Workbench ()
	dev.reload ({ files = { REPO_TRAIT, "addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/sv_port.lua" } })
	T.eq (table.concat (did.ran, ", "), "entity npc_nextsoldier, nextbot player_beachbot, controller battle_brawlers")
end)

T.test ("a trait only the gamemode's root includes is refused as a root file, as before", function ()
	local dev, did = Workbench ()
	local result = dev.reload ({ files = { TEAMPLAY } })
	T.eq (#result.refused,                                        1,    "refused")
	T.eq (result.refused [1]:find ("root files", 1, true) ~= nil, true, result.refused [1])
	T.eq (#did.ran,                                               0,    "nothing reloaded")
	T.eq (#result.traits,                                         0,    "no trait reloaded")
end)

T.finish ()
