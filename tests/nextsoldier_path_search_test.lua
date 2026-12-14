-- A path strategy's walker as wetsands.navsearch's pricer (nextsoldier.locomotion.path_walker's
-- NewPricer): the rules that are the soldier's and not the search's, held through both
-- implementations of the search. The Lua search is priced by the walker's twin, a function; the
-- native one by the walker NextSoldier's binary registered with foundation's pricers, link by
-- link, native to native. A spawn room reaches the walker as the area's mark; the lanes' areas
-- are its model's.
local T = dofile ("tests/harness.lua")
local Pathfinder = graph.pathfinder
local PathWalker = nextsoldier.locomotion.path_walker
local Ground = nextsoldier.locomotion.path_ground
local Scatter = nextsoldier.locomotion.path_scatter
local TFBot = nextsoldier.locomotion.path_tfbot
local HL2 = nextsoldier.locomotion.path_hl2
local Lanes = wartactics.lanes
-- foundation's binary first: its pricers are in the registry when NextSoldier's opens
local Native = T.native ("foundation").wetsands.navsearch
local Engine = T.NextSoldierEngine ()

-- A model's pricer with the binary out of reach: the twin, a function.
local function TwinPricer (model)
	local saved = nextsoldier.engine
	nextsoldier.engine = nil
	local pricer = PathWalker.NewPricer (model)
	nextsoldier.engine = saved
	return pricer
end

-- A model's pricer as a server makes it: the binary's handle.
local function BinaryPricer (model)
	local saved = nextsoldier.engine
	nextsoldier.engine = Engine
	local pricer = PathWalker.NewPricer (model)
	nextsoldier.engine = saved
	return pricer
end

-- In the native pass the published search is the native one too, which takes the binary's
-- handle alone: both rows then run the binary's walker.
local IMPLEMENTATIONS =
{
	{ "lua", wetsands.navsearch, T.NATIVE and BinaryPricer or TwinPricer },
	{ "native", Native, BinaryPricer }
}

local RED, BLUE = 2, 3
local CELL = 100

--  1 - 2 - 3 - 4
--   \     /
--      5
local AREAS =
{
	{ 1, 0, 0, { { 2, CELL }, { 5, 2 * CELL } } },
	{ 2, CELL, 0, { { 1, CELL }, { 3, CELL } } },
	{ 3, 2 * CELL, 0, { { 2, CELL }, { 4, CELL }, { 5, 2 * CELL } } },
	{ 4, 3 * CELL, 0, { { 3, CELL } } },
	{ 5, CELL, CELL, { { 1, 2 * CELL }, { 3, 2 * CELL } } }
}

local function Mesh (NavSearch, attributes)
	local mesh = NavSearch.Mesh ()
	for _, a in ipairs (AREAS) do mesh:Area (a [1], a [2], a [3], 0, (attributes or {}) [a [1]] or 0) end
	for _, a in ipairs (AREAS) do
		for _, link in ipairs (a [4]) do mesh:Link (a [1], link [1], link [2], 0, 0) end
	end
	mesh:Seal ()
	return mesh
end

local function Bot ()
	return { entIndex = 12, now = 30, team = RED, route = TFBot.FASTEST_ROUTE, miniBoss = false, roundWon = false, winningTeam = 0 }
end

local GOAL = { x = 3 * CELL, y = 0, z = 0 }

local function Run (search)
	while search:Step (1) == Pathfinder.RUNNING do end
	return search
end

local function Joined (list) return table.concat (list, " ") end

-- A search priced by a strategy's walker (HL2's soldier by default).
local function Search (implementation, fields)
	fields = fields or {}
	local NavSearch, PricerOf = implementation [2], implementation [3]
	local model = (fields.strategy or HL2).WalkerModel (fields.limits or HL2.SOLDIER_LIMITS, fields.bot or Bot ())
	return NavSearch.New (fields.mesh or Mesh (NavSearch), PricerOf (model), fields.start or 1, fields.goal or 4,
		fields.goalPos or GOAL, Pathfinder.MAX_EXPANDED, fields.told, fields.rules)
end

-- The engine's CNavArea, as a calculator reads it.
local function EngineArea (id, costSoFar)
	return { GetID = function () return id end, GetCostSoFar = function () return costSoFar or 0 end }
end

local function EngineLadder (length)
	return { GetLength = function () return length end }
end

-- A calculator over told, priced by a strategy's walker (TFBot's soldier by default).
local function Calculator (implementation, fields)
	fields = fields or {}
	local NavSearch, PricerOf = implementation [2], implementation [3]
	local model = (fields.strategy or TFBot).WalkerModel (fields.limits or HL2.SOLDIER_LIMITS, fields.bot or Bot ())
	return NavSearch.Calculator (NavSearch.Told (fields.mesh or Mesh (NavSearch), fields.told), PricerOf (model))
end

-- Each case: name, a function of an implementation returning what it saw.
local CASES =
{
	{ "an enemy spawn room is closed until the round is won", function (I)
		local closed = Run (Search (I, { told = { marks = { [2] = BLUE } } }))
		local bot = Bot ()
		bot.roundWon, bot.winningTeam = true, RED
		local won = Run (Search (I, { bot = bot, told = { marks = { [2] = BLUE } } }))
		return { Joined (closed:Route ()), Joined (won:Route ()) }
	end },
	{ "a room rule is asked once an area, after what the search was told", function (I)
		local asked = {}
		local s = Run (Search (I, { told = { marks = { [5] = RED } }, rules =
			{
				mark = function (id) asked [id] = (asked [id] or 0) + 1 return id == 2 and BLUE or 0 end
			}
		}))
		local once = true
		for _, n in pairs (asked) do once = once and n == 1 end
		return { s.status, Joined (s:Route ()), once, asked [5] == nil }
	end },
	{ "a crouch area is closed to a walker that cannot crouch", function (I)
		local mesh = Mesh (I [2], { [2] = HL2.NAV_MESH_CROUCH })
		local s = Run (Search (I, { mesh = mesh, limits = HL2.LIMITS }))
		local soldier = Run (Search (I, { mesh = Mesh (I [2], { [2] = HL2.NAV_MESH_CROUCH }) }))
		return { s.status, Joined (s:Route ()), Joined (soldier:Route ()) }
	end },
	{ "the lanes' penalty pushes a plan off an earlier lane", function (I)
		local bot = Bot ()
		bot.penalized = { [2] = true }
		local s = Run (Search (I, { strategy = Lanes.PenalizedStrategy (HL2), bot = bot, goal = 3, goalPos = { x = 2 * CELL, y = 0, z = 0 } }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "a search told a Told of the rooms runs as one told its table", function (I)
		local mesh, told = Mesh (I [2]), { marks = { [2] = BLUE } }
		local held = Run (Search (I, { mesh = mesh, told = I [2].Told (mesh, told) }))
		local tables = Run (Search (I, { mesh = mesh, told = told }))
		return { held.status, Joined (held:Route ()), Joined (held:Route ()) == Joined (tables:Route ()), held.expanded == tables.expanded }
	end },
	{ "a calculator closes the enemy's rooms its Told holds, until the round is won", function (I)
		local told = { marks = { [2] = BLUE } }
		local cost = Calculator (I, { told = told })
		local won = Bot ()
		won.roundWon, won.winningTeam = true, RED
		local winners = Calculator (I, { told = told, bot = won })
		return { cost (EngineArea (2), EngineArea (1)), winners (EngineArea (2), EngineArea (1)), cost (EngineArea (5), EngineArea (1)) }
	end },
	{ "a calculator prices a climb, a jump and a fall by the mesh's rise", function (I)
		local limits = HL2.SOLDIER_LIMITS
		local mesh = I [2].Mesh ()
		for id = 1, 4 do mesh:Area (id, id * CELL, 0, 0, 0) end
		mesh:Link (1, 2, CELL, limits.stepHeight + 1,       0) -- a jump
		mesh:Link (2, 3, CELL, limits.jumpHeight,           0) -- too high
		mesh:Link (1, 4, CELL, -limits.deathDropHeight - 1, 0) -- too deep
		mesh:Seal ()
		local cost = Calculator (I, { mesh = mesh })
		return { cost (EngineArea (2), EngineArea (1)), cost (EngineArea (3), EngineArea (2)), cost (EngineArea (4), EngineArea (1)) }
	end },
	{ "a ladder move is climbed by a soldier, and refused an engine NPC", function (I)
		local soldier = Calculator (I, { strategy = HL2 })
		local npc = Calculator (I, { strategy = HL2, limits = HL2.LIMITS })
		return { soldier (EngineArea (4), EngineArea (1, 10), EngineLadder (250), nil, -1),
			npc (EngineArea (4), EngineArea (1, 10), EngineLadder (250), nil, -1) }
	end }
}

local seen = {}
for _, case in ipairs (CASES) do
	for _, implementation in ipairs (IMPLEMENTATIONS) do
		local name = implementation [1]
		T.test (name .. ": " .. case [1], function ()
			local ok, result = pcall (case [2], implementation)
			T.eq (ok, true, "ran: " .. tostring (result))
			seen [case [1]] = seen [case [1]] or {}
			local parts = {}
			for i, v in ipairs (ok and result or {}) do parts [i] = tostring (v) end
			seen [case [1]] [name] = ok and table.concat (parts, " | ") or nil
		end)
	end
end

T.test ("the two implementations agree on every case", function ()
	for _, case in ipairs (CASES) do
		local both = seen [case [1]] or {}
		T.eq (both.native, both.lua, case [1])
	end
end)

T.test ("the Lua implementation's answers are the expected ones", function ()
	T.eq (seen ["an enemy spawn room is closed until the round is won"].lua, "1 5 3 4 | 1 2 3 4", "rooms")
	T.eq (seen ["a room rule is asked once an area, after what the search was told"].lua, "found | 1 5 3 4 | true | true", "room rule")
	T.eq (seen ["a crouch area is closed to a walker that cannot crouch"].lua, "found | 1 5 3 4 | 1 2 3 4", "crouch")
	T.eq (seen ["the lanes' penalty pushes a plan off an earlier lane"].lua, "found | 1 5 3", "lanes")
	T.eq (seen ["a search told a Told of the rooms runs as one told its table"].lua, "found | 1 5 3 4 | true | true", "a Told's rooms")
	T.eq (seen ["a calculator closes the enemy's rooms its Told holds, until the round is won"].lua, "-1 | 100 | 200", "calculator rooms")
	T.eq (seen ["a calculator prices a climb, a jump and a fall by the mesh's rise"].lua, "200 | -1 | -1", "rise")
	T.eq (seen ["a ladder move is climbed by a soldier, and refused an engine NPC"].lua, "260 | -1", "ladders")
end)

-- The cost model is one: a calculator priced by a strategy's walker answers the engine with
-- what the strategy's StepCost answers for the step of the same move, for every strategy, link
-- and told state.
T.test ("a calculator's price is the strategy's StepCost of the engine's step", function ()
	local strategies = { { "ground", Ground }, { "hl2", HL2 }, { "tfbot", TFBot }, { "scatter", Scatter } }
	local tolds = { {}, { closed = { [3] = true }, marks = { [2] = BLUE, [5] = RED }, uncrossable = { [1] = { [5] = true } } } }
	local limits = HL2.SOLDIER_LIMITS
	for _, implementation in ipairs (IMPLEMENTATIONS) do
		local N, PricerOf = implementation [2], implementation [3]
		local mesh = N.Mesh ()
		for _, a in ipairs (AREAS) do mesh:Area (a [1], a [2], a [3], 0, a [1] == 4 and HL2.NAV_MESH_CROUCH or 0) end
		for _, a in ipairs (AREAS) do
			for i, link in ipairs (a [4]) do mesh:Link (a [1], link [1], link [2], (i * 23) % 60 - 30, 0) end
		end
		mesh:Seal ()
		for _, entry in ipairs (strategies) do
			for _, told in ipairs (tolds) do
				local bot = Bot ()
				local cost = N.Calculator (N.Told (mesh, told), PricerOf (entry [2].WalkerModel (limits, bot)))
				for _, a in ipairs (AREAS) do
					for i, link in ipairs (a [4]) do
						local from, to, rise = a [1], link [1], (i * 23) % 60 - 30
						local refused = told.uncrossable and told.uncrossable [from] and told.uncrossable [from] [to]
						local step = { hasFrom = true, traversable = not (told.closed and told.closed [to]), length = -1,
							centerDistance = link [2], heightChange = rise, fromCostSoFar = 40, areaId = to,
							spawnRoomTeam = told.marks and told.marks [to] or 0, attributes = to == 4 and HL2.NAV_MESH_CROUCH or 0 }
						local want = refused and PathWalker.IMPASSABLE or entry [2].StepCost (step, limits, bot)
						local got = cost (EngineArea (to), EngineArea (from, 40), nil, nil, -1)
						T.eq (got, want, implementation [1] .. " " .. entry [1] .. " " .. from .. "->" .. to)
					end
				end
			end
		end
	end
end)

T.finish ()
