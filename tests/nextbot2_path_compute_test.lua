-- Path's shared budget (nextbot2/extensions/path.lua): what every bot's path searches may spend in
-- one tick together, NPCs' and bot players' alike, and a search made under it (Path.ComputeBudgeted)
-- by the engine's own, refused while the tick's budget is spent. Over fakes of the engine.
local T = dofile ("tests/harness.lua")

local FILE = T.ADDON_TREES.nextbot2 .. "nextbot2/extensions/path.lua"
local LOCOMOTION = T.ADDON_TREES.nextbot2 .. "entities/base_nextbot2/locomotion/sv_locomotion.lua"

-- The file run among fakes: the tick, the clock (each search takes world.takes seconds), the
-- budget's convar (ms) and the binary's search, which records what it is asked.
local function World (budgetMs)
	local world = { tick = 1, clock = 0, takes = 0.001, budgetMs = budgetMs, computed = {}, found = true }
	world.env = setmetatable (
		{
			Path = function (kind) return { kind = kind } end,
			FCVAR_ARCHIVE = 128,
			CreateConVar = function (name, default)
				world.convar = { name = name, default = default }
				return { GetFloat = function () return world.budgetMs or tonumber (default) end }
			end,
			engine = { TickCount = function () return world.tick end },
			SysTime = function () return world.clock end,
			nextbot2 = setmetatable (
				{
					engine =
					{
						ComputePath = function (path, bot, goal, spec)
							world.computed [#world.computed + 1] = { path = path, bot = bot, goal = goal, spec = spec }
							world.clock = world.clock + world.takes
							return world.found
						end
					}
				}, { __index = nextbot2 })
		}, { __index = _G })
	setfenv (assert (loadfile (FILE)), world.env) ()
	world.Path = world.env.Path
	return world
end

T.test ("a search under the budget is the engine's own, handed the path, the bot, the goal and the spec", function ()
	local world = World (2)
	local path, bot, goal, spec = {}, {}, {}, {}
	T.eq (world.Path.ComputeBudgeted (path, bot, goal, spec), true, "found")
	local asked = world.computed [1]
	T.eq (asked.path, path, "the path")
	T.eq (asked.bot,  bot,  "the bot")
	T.eq (asked.goal, goal, "the goal")
	T.eq (asked.spec, spec, "the spec")
	world.found = false
	world.tick = 2
	T.eq (world.Path.ComputeBudgeted (path, bot, goal, spec), false, "no way found is an answer")
end)

T.test ("a search is refused once the tick's budget is spent, and allowed again the next tick", function ()
	local world = World (2)
	world.takes = 0.0015
	T.eq (world.Path.ComputeBudgeted ({}, {}, {}, {}), true, "the tick's first")
	T.eq (world.Path.ComputeBudgeted ({}, {}, {}, {}), true, "the budget not yet spent")
	T.eq (world.Path.ComputeBudgeted ({}, {}, {}, {}), nil,  "spent: it waits a tick")
	T.eq (#world.computed,                             2,    "and the engine was not asked")
	world.tick = 2
	T.eq (world.Path.ComputeBudgeted ({}, {}, {}, {}), true, "the next tick's first")
end)

T.test ("the budget is the convar's, read as each search asks: 0 is no limit", function ()
	local world = World (2)
	T.eq (world.convar.name,               "nextbot2_path_budget_ms",     "its convar")
	T.eq (tonumber (world.convar.default), world.Path.PATH_BUDGET * 1000, "pursuit's budget its default")
	world.takes = 1
	world.Path.ComputeBudgeted ({}, {}, {}, {})
	T.eq (world.Path.ComputeBudgeted ({}, {}, {}, {}), nil, "spent")
	world.budgetMs = 0
	T.eq (world.Path.ComputeBudgeted ({}, {}, {}, {}), true, "no limit")
end)

T.test ("every walker shares the one budget", function ()
	local world = World (2)
	T.eq (world.Path.SharedBudget (), world.Path.SharedBudget (), "one budget")
	world.takes = 1
	world.Path.ComputeBudgeted ({}, {}, {}, {})
	local allowed = world.Path.SharedBudget ():Allows (world.tick)
	T.eq (allowed, false, "a bot player's search spends what an NPC's is refused by")
	local source = assert (io.open (LOCOMOTION)):read ("*a")
	T.eq (source:find ("Path%.SharedBudget%s*%(") ~= nil,   true, "base_nextbot2's plans ask the shared budget")
	T.eq (source:find ("Path%.NewBudget%s*%("),             nil,  "and keep none of their own")
	T.eq (source:find ("nextbot2_path_budget_ms", 1, true), nil,  "nor the convar")
end)

T.test ("where the binary's search is not bound it is refused by name, saying why", function ()
	local world = World (2)
	world.env.nextbot2.engine = { ComputePathRefused = "Path:Compute was not read" }
	local ok, why = pcall (world.Path.ComputeBudgeted, {}, {}, {}, {})
	T.eq (ok, false, "no search without it: no Lua stands in")
	T.eq (tostring (why):find ("Path:Compute was not read", 1, true) ~= nil, true, "the binary's own reason")
end)

T.finish ()
