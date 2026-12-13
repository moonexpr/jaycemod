-- foundation.wetsands.navsearch's contract, held by both implementations:
-- the Lua one (the oracle, published by the index) and the native one
-- (the native foundation, which a server installs over it). Every case runs
-- through each, and the two must also agree with each other. The search is
-- priced by a pricer it is given and names no walker: here foundation's own,
-- by length within limits, and functions of this file's. A game's walker as a
-- pricer is tests/nextsoldier_path_search_test.lua's.
local T = dofile ("tests/harness.lua")
local Pathfinder = graph.pathfinder
local Lua = wetsands.navsearch

local IMPLEMENTATIONS =
{
	{ "lua", wetsands.navsearch },
	{ "native", T.native ("foundation").wetsands.navsearch }
}

local CELL = 100

-- A walker's limits: its jump, its death drop, and that it climbs ladders.
local LIMITS = { jumpHeight = 72, deathDropHeight = 1000, ladders = true }
local GROUNDED = { jumpHeight = 72, deathDropHeight = 1000, ladders = false }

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

-- The same mesh with a ladder from 1 straight up to 4, shorter than the walk round.
local LADDER = CELL / 2

local function LadderMesh (NavSearch)
	local mesh = NavSearch.Mesh ()
	for _, a in ipairs (AREAS) do mesh:Area (a [1], a [2], a [3], 0, 0) end
	for _, a in ipairs (AREAS) do
		for _, link in ipairs (a [4]) do mesh:Link (a [1], link [1], link [2], 0, 0) end
	end
	mesh:Ladder (1, 4, LADDER, 4)
	mesh:Seal ()
	return mesh
end

local GOAL = { x = 3 * CELL, y = 0, z = 0 }

local function Run (search)
	while search:Step (1) == Pathfinder.RUNNING do end
	return search
end

local function Joined (list) return table.concat (list, " ") end

-- A Distances result, area id -> walk, as "id=walk" in id order.
local function Walks (walks)
	local ids, out = {}, {}
	for id in pairs (walks) do ids [#ids + 1] = id end
	table.sort (ids)
	for i, id in ipairs (ids) do out [i] = id .. "=" .. string.format ("%.6f", walks [id]) end
	return table.concat (out, " ")
end

local function Search (NavSearch, fields)
	fields = fields or {}
	return NavSearch.New (fields.mesh or Mesh (NavSearch), fields.pricer or NavSearch.LengthPricer (fields.limits or LIMITS),
		fields.start or 1, fields.goal or 4, fields.goalPos or GOAL, fields.maxExpanded or Pathfinder.MAX_EXPANDED,
		fields.told, fields.rules)
end

-- The engine's CNavArea and CNavLadder, as a calculator reads them.
local function EngineArea (id, costSoFar, heights)
	return
	{
		GetID = function () return id end,
		GetCostSoFar = function () return costSoFar or 0 end,
		ComputeAdjacentConnectionHeightChange = function (_, to) return (heights or {}) [to:GetID ()] or 0 end
	}
end

local function EngineLadder (length)
	return { GetLength = function () return length end }
end

-- A calculator over Mesh(N) and told, priced by length within the limits.
local function Calculator (N, fields)
	fields = fields or {}
	local known = N.Told (fields.mesh or Mesh (N), fields.told)
	return N.Calculator (known, N.LengthPricer (fields.limits or LIMITS))
end

-- A step as a search hands it to a pricer.
local function Step (fields)
	local step = { traversable = true, mark = 0, attributes = 0, distance = 100, rise = 0, soFar = 50, areaId = 7, ladder = false }
	for key, value in pairs (fields or {}) do step [key] = value end
	return step
end

-- Each case: name, a function of an implementation returning what it saw.
local CASES =
{
	{ "walks the mesh to the goal by the cheapest way", function (N)
		local s = Run (Search (N))
		return { s.status, Joined (s:Route ()), s.expanded, s.closest }
	end },
	{ "a closed area sends the route the long way round", function (N)
		local s = Run (Search (N, { told = { closed = { [2] = true } } }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "an uncrossable link is closed one way only", function (N)
		local there = Run (Search (N, { told = { uncrossable = { [3] = { [4] = true } } } }))
		local back = Run (Search (N, { start = 4, goal = 1, goalPos = { x = 0, y = 0, z = 0 }, told = { uncrossable = { [3] = { [4] = true } } } }))
		return { there.status, Joined (there:Route ()), back.status }
	end },
	{ "told estimates steer the search", function (N)
		local s = Run (Search (N, { told = { estimates = { [2] = 1e6 } } }))
		return { s.status, Joined (s:Route ()), s.expanded }
	end },
	{ "rules are asked once an area and a link, and refuse", function (N)
		local asked, crossed = {}, 0
		local s = Run (Search (N, { rules =
			{
				traversable = function (id) asked [#asked + 1] = id return id ~= 3 end,
				crossable = function () crossed = crossed + 1 return true end
			}
		}))
		local seen = {}
		for _, id in ipairs (asked) do seen [id] = (seen [id] or 0) + 1 end
		local once = true
		for _, n in pairs (seen) do once = once and n == 1 end
		return { s.status, Joined (s:Route ()), once, crossed > 0 }
	end },
	{ "a search past its limit gives up with the closest route", function (N)
		local s = Run (Search (N, { maxExpanded = 1 }))
		return { s.status, s.expanded, Joined (s:Route ()) }
	end },
	{ "a start that is the goal is found at once", function (N)
		local s = Search (N, { start = 2, goal = 2 })
		return { s.status, Joined (s:Route ()), s:Step (1) }
	end },
	{ "a failed search knows how it reached every area", function (N)
		local s = Run (Search (N, { told = { closed = { [4] = true } } }))
		local parents = {}
		for id = 1, 5 do parents [#parents + 1] = tostring (s.parent [id]) end
		return { s.status, Joined (parents), s.start, s.goal, s.maxExpanded }
	end },
	{ "a route to an area on the way", function (N)
		local s = Run (Search (N))
		return { Joined (s:Route (3)) }
	end },
	{ "a goal position is read by indexing, as GMod's Vector is", function (N)
		local vector = setmetatable ({}, { __index = function (_, key) return ({ x = 3 * CELL, y = 0, z = 0 }) [key] end })
		local s = Run (Search (N, { goalPos = vector }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "an area the mesh lacks is refused", function (N)
		local ok = pcall (Search, N, { goal = 9 })
		local mesh = Mesh (N)
		local sealed = pcall (mesh.Area, mesh, 9, 0, 0, 0, 0)
		return { ok, sealed }
	end },
	{ "a mesh says whether it is sealed, and once sealed how many areas it has", function (N)
		local mesh = N.Mesh ()
		mesh:Area (1, 0, 0, 0, 0)
		local before, counted = mesh:Sealed (), pcall (mesh.Areas, mesh)
		mesh:Seal ()
		return { before, counted, mesh:Sealed (), mesh:Areas (), Mesh (N):Areas () }
	end },
	{ "a calculator gives the first area nothing and prices the engine's moves", function (N)
		local cost = Calculator (N)
		return { cost (EngineArea (1), nil, nil, nil, -1), cost (EngineArea (2), EngineArea (1, 50), nil, nil, -1),
			cost (EngineArea (5), EngineArea (1, 0), nil, nil, -1), cost (EngineArea (2), EngineArea (1, 0), nil, nil, 150) }
	end },
	{ "a calculator refuses a destination or opening the caller's hull cannot fit", function (N)
		local cost = Calculator (N)
		return { cost (EngineArea (2), EngineArea (1), nil, nil, -1, false),
			cost (EngineArea (2), EngineArea (1), nil, nil, -1, true),
			cost (EngineArea (2), EngineArea (1)),
			cost (EngineArea (2), EngineArea (1), EngineLadder (10), nil, -1, false) }
	end },
	{ "a calculator closes what its Told holds: areas, links one way", function (N)
		local told = { closed = { [5] = true }, uncrossable = { [3] = { [4] = true } } }
		local cost = Calculator (N, { told = told })
		return { cost (EngineArea (5), EngineArea (1)), cost (EngineArea (4), EngineArea (3)), cost (EngineArea (3), EngineArea (4)) }
	end },
	{ "a calculator's Told is a copy: changing the tables after changes nothing", function (N)
		local told = { closed = {} }
		local cost = Calculator (N, { told = told })
		told.closed [2] = true
		return { cost (EngineArea (2), EngineArea (1)) }
	end },
	{ "a search told a Told runs as one told its tables", function (N)
		local mesh, routes = Mesh (N), {}
		for _, told in ipairs ({ { closed = { [2] = true } }, { uncrossable = { [3] = { [4] = true } } }, { marks = { [2] = 3 } } }) do
			local held = Run (Search (N, { mesh = mesh, told = N.Told (mesh, told) }))
			local tables = Run (Search (N, { mesh = mesh, told = told }))
			routes [#routes + 1] = held.status .. " " .. Joined (held:Route ())
			routes [#routes + 1] = tostring (held.status == tables.status and Joined (held:Route ()) == Joined (tables:Route ())
				and held.expanded == tables.expanded)
		end
		return routes
	end },
	{ "a search's Told is a copy: changing the tables after changes nothing", function (N)
		local mesh, told = Mesh (N), { closed = {} }
		local known = N.Told (mesh, told)
		told.closed [2] = true
		return { Joined (Run (Search (N, { mesh = mesh, told = known })):Route ()) }
	end },
	{ "rules are asked only of what a search's Told leaves open", function (N)
		local mesh, asked = Mesh (N), {}
		local s = Run (Search (N, { mesh = mesh, told = N.Told (mesh, { closed = { [2] = true } }), rules =
			{
				traversable = function (id) asked [id] = true return true end
			}
		}))
		return { Joined (s:Route ()), tostring (asked [2] == nil), tostring (asked [5] == true) }
	end },
	{ "a search refuses a Told of another mesh", function (N)
		local mesh = Mesh (N)
		return { (pcall (Search, N, { mesh = mesh, told = N.Told (Mesh (N)) })) }
	end },
	{ "a calculator hands its pricer the mesh's rise: a climb, one too high, a fall too deep", function (N)
		local limits = LIMITS
		local mesh = N.Mesh ()
		for id = 1, 4 do mesh:Area (id, id * CELL, 0, 0, 0) end
		mesh:Link (1, 2, CELL, limits.jumpHeight - 1,       0) -- a climb
		mesh:Link (2, 3, CELL, limits.jumpHeight,           0) -- too high
		mesh:Link (1, 4, CELL, -limits.deathDropHeight - 1, 0) -- too deep
		mesh:Seal ()
		local cost = Calculator (N, { mesh = mesh })
		return { cost (EngineArea (2), EngineArea (1)), cost (EngineArea (3), EngineArea (2)), cost (EngineArea (4), EngineArea (1)) }
	end },
	{ "a ladder move is priced by its length, whatever the engine's height change", function (N)
		local cost = Calculator (N)
		return { cost (EngineArea (4), EngineArea (1, 10, { [4] = 40 }), EngineLadder (250), nil, -1),
			cost (EngineArea (4), EngineArea (1, 10, { [4] = 4000 }), EngineLadder (250), nil, -1) }
	end },
	{ "a walker that climbs no ladders is refused a ladder move", function (N)
		local cost = Calculator (N, { limits = GROUNDED })
		return { cost (EngineArea (4), EngineArea (1, 10), EngineLadder (250), nil, -1) }
	end },
	{ "a move the mesh lacks is impassable (the engine's mesh runs ahead of it while links are laid); a Told refuses what it names amiss", function (N)
		local cost = Calculator (N)
		local mesh = Mesh (N)
		local unsealed = N.Mesh ()
		return { cost (EngineArea (4), EngineArea (1)), cost (EngineArea (9), EngineArea (1)), cost (EngineArea (9), EngineArea (1), EngineLadder (50)),
			(pcall (N.Told, mesh, { closed = { [9] = true } })),
			(pcall (N.Told, mesh, { uncrossable = { [1] = { [4] = true } } })), (pcall (N.Told, unsealed)),
			(pcall (N.Calculator, {}, N.LengthPricer (LIMITS))) }
	end },

	{ "distances walk from the nearest start, up to the limit", function (N)
		local mesh = Mesh (N)
		return { Walks (N.Distances (mesh, { 1 }, math.huge, LIMITS)), Walks (N.Distances (mesh, { 1, 4 }, math.huge, LIMITS)),
			Walks (N.Distances (mesh, { 1 }, 2 * CELL, LIMITS)), Walks (N.Distances (mesh, { 4 }, 0, LIMITS)) }
	end },
	{ "distances keep to links the limits can walk", function (N)
		local limits = LIMITS
		local mesh = N.Mesh ()
		for id = 1, 4 do mesh:Area (id, id * CELL, 0, 0, 0) end
		mesh:Link (1, 2, CELL, limits.jumpHeight - 1,       0) -- a climb it makes
		mesh:Link (2, 3, CELL, limits.jumpHeight,           0) -- one too high
		mesh:Link (2, 4, CELL, -limits.deathDropHeight,     0) -- the deepest drop it takes
		mesh:Link (4, 3, CELL, -limits.deathDropHeight - 1, 0) -- one too deep
		mesh:Seal ()
		return { Walks (N.Distances (mesh, { 1 }, math.huge, limits)) }
	end },
	{ "distances keep off the links told uncrossable, one way only", function (N)
		local mesh = Mesh (N)
		local told = { uncrossable = { [2] = { [3] = true } } }
		return { Walks (N.Distances (mesh, { 1 }, math.huge, LIMITS, told)), Walks (N.Distances (mesh, { 4 }, math.huge, LIMITS, told)) }
	end },
	{ "distances over a map's worth of areas", function (N)
		local mesh, x, size = N.Mesh (), 41, 40
		local function Next (n) x = (x * 1103515245 + 12345) % 2147483648 return x % n end
		for id = 1, size * size do mesh:Area (id, (id - 1) % size * CELL, math.floor ((id - 1) / size) * CELL, 0, 0) end
		local told = { uncrossable = {} }
		for id = 1, size * size do
			for _, d in ipairs ({ 1, -1, size, -size }) do
				local to = id + d
				if to >= 1 and to <= size * size and not (math.abs (d) == 1 and math.floor ((to - 1) / size) ~= math.floor ((id - 1) / size)) then
					mesh:Link (id, to, CELL + Next (37) / 7, Next (90) - 45, 0)
					if Next (23) == 0 then told.uncrossable [id] = told.uncrossable [id] or {} told.uncrossable [id] [to] = true end
				end
			end
		end
		mesh:Seal ()
		return { Walks (N.Distances (mesh, { 1, size * size }, 30 * CELL, LIMITS, told)) }
	end },
	{ "distances refuse a start the mesh lacks", function (N)
		return { (pcall (N.Distances, Mesh (N), { 9 }, math.huge, LIMITS)) }
	end },
	{ "a ladder is a way only for a walker that climbs, as long as it is tall", function (N)
		local climber = Run (Search (N, { mesh = LadderMesh (N), limits = LIMITS }))
		local walker = Run (Search (N, { mesh = LadderMesh (N), limits = GROUNDED }))
		return { climber.status, Joined (climber:Route ()), climber:CostSoFar (4), walker.status, Joined (walker:Route ()) }
	end },
	{ "a ladder goes one way, as it was laid: up it is no way down", function (N)
		local down = Run (Search (N, { mesh = LadderMesh (N), limits = LIMITS, start = 4, goal = 1,
			goalPos = { x = 0, y = 0, z = 0 } }))
		return { down.status, Joined (down:Route ()) }
	end },
	{ "a ladder told uncrossable is not climbed", function (N)
		local s = Run (Search (N, { mesh = LadderMesh (N), limits = LIMITS,
			told = { uncrossable = { [1] = { [4] = true } } } }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "distances climb a ladder only for a walker that climbs", function (N)
		return { Walks (N.Distances (LadderMesh (N), { 1 }, math.huge, LIMITS)),
			Walks (N.Distances (LadderMesh (N), { 1 }, math.huge, GROUNDED)) }
	end },
	{ "a ladder is laid between areas of the mesh, before it is sealed", function (N)
		local mesh = N.Mesh ()
		mesh:Area (1, 0, 0, 0, 0)
		local noFrom = pcall (mesh.Ladder, mesh, 7, 1, LADDER)
		mesh:Ladder (1, 9, LADDER, 4)
		local noTo = pcall (mesh.Seal, mesh)
		local sealed = Mesh (N)
		return { noFrom, noTo, (pcall (sealed.Ladder, sealed, 1, 4, LADDER)) }
	end },
	{ "the pricer by length, called as a pricer: a step's distance on what was spent, within its limits", function (N)
		local walker, grounded = N.LengthPricer (LIMITS), N.LengthPricer (GROUNDED)
		return { walker (Step ()), walker (Step ({ traversable = false })), walker (Step ({ rise = LIMITS.jumpHeight })),
			walker (Step ({ rise = -LIMITS.deathDropHeight })), walker (Step ({ rise = -LIMITS.deathDropHeight - 1 })),
			walker (Step ({ ladder = true })), grounded (Step ({ ladder = true })), walker (Step ({ mark = 9, attributes = 3 })),
			(pcall (N.LengthPricer, { jumpHeight = 72 })) }
	end },
	{ "a search is refused anything but a pricer", function (N)
		local mesh = Mesh (N)
		return { (pcall (N.New, mesh, nil, 1, 4, GOAL, 100)), (pcall (N.New, mesh, LIMITS, 1, 4, GOAL, 100)),
			(pcall (N.Calculator, N.Told (mesh), nil)) }
	end }
}

local seen = {}
for _, case in ipairs (CASES) do
	for _, implementation in ipairs (IMPLEMENTATIONS) do
		local name, NavSearch = implementation [1], implementation [2]
		T.test (name .. ": " .. case [1], function ()
			local ok, result = pcall (case [2], NavSearch)
			T.eq (ok, true, "ran: " .. tostring (result))
			seen [case [1]] = seen [case [1]] or {}
			seen [case [1]] [name] = ok and table.concat ((function ()
				local parts = {}
				for i, v in ipairs (result) do parts [i] = tostring (v) end
				return parts
			end) (), " | ") or nil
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
	T.eq (seen ["walks the mesh to the goal by the cheapest way"].lua,   "found | 1 2 3 4 | 3 | 4", "straight")
	T.eq (seen ["a closed area sends the route the long way round"].lua, "found | 1 5 3 4",         "round")
	T.eq (seen ["a ladder is a way only for a walker that climbs, as long as it is tall"].lua,
		"found | 1 4 | " .. LADDER .. " | found | 1 2 3 4", "the ladder for the climber, the walk for the other")
	T.eq (seen ["a ladder goes one way, as it was laid: up it is no way down"].lua, "found | 4 3 2 1", "the walk back")
	T.eq (seen ["a ladder told uncrossable is not climbed"].lua, "found | 1 2 3 4", "the walk")
	T.eq (seen ["a ladder is laid between areas of the mesh, before it is sealed"].lua, "false | false | false", "refused")
	T.eq (seen ["an uncrossable link is closed one way only"].lua, "failed | 1 2 3 | found", "one way")
	T.eq (seen ["rules are asked once an area and a link, and refuse"].lua, "failed | 1 2 | true | true", "rules")
	T.eq (seen ["a start that is the goal is found at once"].lua, "found | 2 | found", "no move")
	T.eq (seen ["an area the mesh lacks is refused"].lua, "false | false", "refused")
	T.eq (seen ["a mesh says whether it is sealed, and once sealed how many areas it has"].lua, "false | false | true | 1 | 5", "sealed, areas")
	T.eq (seen ["a calculator gives the first area nothing and prices the engine's moves"].lua, "0 | 150 | 200 | 150", "calculator")
	T.eq (seen ["a calculator refuses a destination or opening the caller's hull cannot fit"].lua,
		"-1 | 100 | 100 | -1", "hull clearance")
	T.eq (seen ["a calculator closes what its Told holds: areas, links one way"].lua,            "-1 | -1 | 100", "calculator told")
	T.eq (seen ["a calculator's Told is a copy: changing the tables after changes nothing"].lua, "100", "told copied")
	T.eq (seen ["a search told a Told runs as one told its tables"].lua,
		"found 1 5 3 4 | true | failed 1 2 3 | true | found 1 2 3 4 | true", "search told a Told (a mark the pricer does not read)")
	T.eq (seen ["a search's Told is a copy: changing the tables after changes nothing"].lua, "1 2 3 4", "search's Told copied")
	T.eq (seen ["rules are asked only of what a search's Told leaves open"].lua, "1 5 3 4 | true | true", "rules after a Told")
	T.eq (seen ["a search refuses a Told of another mesh"].lua, "false", "another mesh's Told")
	T.eq (seen ["a calculator hands its pricer the mesh's rise: a climb, one too high, a fall too deep"].lua, "100 | -1 | -1", "rise")
	T.eq (seen ["a ladder move is priced by its length, whatever the engine's height change"].lua, "260 | 260", "ladder")
	T.eq (seen ["a walker that climbs no ladders is refused a ladder move"].lua, "-1", "no ladders")
	local impassable = tostring (wetsands.navsearch.IMPASSABLE)
	T.eq (seen ["a move the mesh lacks is impassable (the engine's mesh runs ahead of it while links are laid); a Told refuses what it names amiss"].lua,
		impassable .. " | " .. impassable .. " | " .. impassable .. " | false | false | false | false", "impassable moves, refused Tolds")
	T.eq (seen ["distances walk from the nearest start, up to the limit"].lua,
		"1=0.000000 2=100.000000 3=200.000000 4=300.000000 5=200.000000"
			.. " | 1=0.000000 2=100.000000 3=100.000000 4=0.000000 5=200.000000"
			.. " | 1=0.000000 2=100.000000 3=200.000000 5=200.000000"
			.. " | 4=0.000000", "distances")
	T.eq (seen ["distances keep to links the limits can walk"].lua, "1=0.000000 2=100.000000 4=200.000000", "walkable")
	T.eq (seen ["distances keep off the links told uncrossable, one way only"].lua,
		"1=0.000000 2=100.000000 3=400.000000 4=500.000000 5=200.000000 | 1=300.000000 2=200.000000 3=100.000000 4=0.000000 5=300.000000", "uncrossable")
	T.eq (seen ["distances refuse a start the mesh lacks"].lua, "false", "refused start")
	T.eq (seen ["the pricer by length, called as a pricer: a step's distance on what was spent, within its limits"].lua,
		"150 | -1 | -1 | 150 | -1 | 150 | -1 | 150 | false", "the pricer by length")
	T.eq (seen ["a search is refused anything but a pricer"].lua, "false | false | false", "no pricer")
end)

-- The seam: a pricer is asked once a link, with the step's facts, and its answer is the link's
-- cost. A function prices the Lua search; the native one takes a handle and calls no Lua.
-- The Lua twin's side of the seam is held here, with pricers that are functions; the native
-- one's by its crate's tests (search.rs, pricer.rs) and, with a binary's walker,
-- tests/nextsoldier_path_search_test.lua. In the native pass the published search is the native
-- one, which is handed no function.
if not T.NATIVE then
	-- A pricer by length that keeps each step it was asked (a copy: the table is the search's own).
	local function Recording (asked)
		return function (step)
			local copy = {}
			for key, value in pairs (step) do copy [key] = value end
			asked [#asked + 1] = copy
			if not step.traversable then return Lua.IMPASSABLE end
			return step.soFar + step.distance
		end
	end

	local function Asked (asked, areaId)
		for _, step in ipairs (asked) do
			if step.areaId == areaId then return step end
		end
	end

	T.test ("a pricer is handed each step's facts: the area's mark and attributes, the link's distance and rise", function ()
		local mesh = Lua.Mesh ()
		mesh:Area (1, 0,        0, 0, 0)
		mesh:Area (2, CELL,     0, 0, 5)
		mesh:Area (3, 2 * CELL, 0, 0, 0)
		mesh:Link (1, 2, 120,  16, 1)
		mesh:Link (2, 3, CELL, -8, 1)
		mesh:Ladder (1, 3, 400, 4)
		mesh:Seal ()
		local asked = {}
		local told = { marks = { [2] = 7 }, closed = { [9] = nil } }
		local search = Run (Lua.New (mesh, Recording (asked), 1, 3, { x = 2 * CELL, y = 0, z = 0 }, 100, told))
		T.eq (search.status, Pathfinder.FOUND)
		local into2 = Asked (asked, 2)
		T.eq (into2.mark,        7,     "what the search was told of the area")
		T.eq (into2.attributes,  5,     "the mesh's attributes of it")
		T.eq (into2.distance,    120,   "the link's distance")
		T.eq (into2.rise,        16,    "the link's rise")
		T.eq (into2.soFar,       0,     "what was spent reaching the area moved from")
		T.eq (into2.traversable, true,  "open to the search")
		T.eq (into2.ladder,      false, "a floor link")
		local steps = {}
		for _, step in ipairs (asked) do
			if step.areaId == 3 then steps [#steps + 1] = (step.ladder and "ladder " or "floor ") .. step.distance .. " " .. step.rise .. " " .. step.soFar end
		end
		table.sort (steps)
		T.eq (Joined (steps),        "floor 100 -8 120 ladder 400 0 0", "each way into an area is priced, a ladder with no rise")
		T.eq (Asked (asked, 3).mark, Lua.NO_MARK,                       "an area told no mark")
		T.eq (search:CostSoFar (3),  220,                               "the cheaper way's cost is the pricer's answer")
	end)

	T.test ("a mark the search was not told is asked of the rules, once an area", function ()
		local asked, marks = {}, {}
		local rules = { mark = function (id) marks [id] = (marks [id] or 0) + 1 return id == 2 and 4 or nil end }
		local search = Run (Lua.New (Mesh (Lua), Recording (asked), 1, 4, GOAL, 100, { marks = { [5] = 6 } }, rules))
		T.eq (search.status, Pathfinder.FOUND)
		T.eq (Asked (asked, 2).mark, 4,           "the rule's answer")
		T.eq (Asked (asked, 5).mark, 6,           "what it was told")
		T.eq (Asked (asked, 3).mark, Lua.NO_MARK, "a rule with no answer: none")
		T.eq (marks [5],             nil,         "a told area is not asked")
		for id, count in pairs (marks) do T.eq (count, 1, "area " .. id .. " asked once") end
	end)

	T.test ("a pricer's refusal closes the link, and a closed area reaches it as not traversable", function ()
		local asked = {}
		local guarded = function (step)
			asked [#asked + 1] = step.areaId .. (step.traversable and "" or " closed")
			if step.mark ~= Lua.NO_MARK then return Lua.IMPASSABLE end
			return step.traversable and step.soFar + step.distance or Lua.IMPASSABLE
		end
		local search = Run (Lua.New (Mesh (Lua), guarded, 1, 4, GOAL, 100, { marks = { [2] = 1 }, closed = { [5] = true } }))
		T.eq (search.status, Pathfinder.FAILED, "both ways refused")
		table.sort (asked)
		T.eq (Joined (asked), "2 5 closed", "asked of each")
	end)

	T.test ("a calculator hands its pricer the engine's move as a step", function ()
		local mesh = Lua.Mesh ()
		mesh:Area (1, 0,    0, 0, 0)
		mesh:Area (2, CELL, 0, 0, 5)
		mesh:Link (1, 2, 120, 16, 1)
		mesh:Seal ()
		local asked = {}
		local cost = Lua.Calculator (Lua.Told (mesh, { marks = { [2] = 7 } }), Recording (asked))
		T.eq (cost (EngineArea (2), EngineArea (1, 40), nil, nil, -1), 160, "the link's distance on what was spent")
		T.eq (cost (EngineArea (2), EngineArea (1, 40), nil, nil, 30), 70, "the engine's length, when it gives one")
		T.eq (cost (EngineArea (2), EngineArea (1, 40), EngineLadder (250), nil, -1), 290, "a ladder's length")
		T.eq (asked [1].mark, 7, "the Told's mark")
		T.eq (asked [1].attributes, 5, "the mesh's attributes")
		T.eq (asked [1].rise, 16, "the link's rise")
		T.eq (asked [1].ladder, false)
		T.eq (asked [3].ladder, true, "a ladder move")
		T.eq (asked [3].rise,   0,    "no rise up a ladder")
	end)
end

local Native = T.native ("foundation").wetsands.navsearch

T.test ("the native search takes a handle for a pricer, and calls no Lua for a price", function ()
	local mesh = Mesh (Native)
	local ok, why = pcall (Native.New, mesh, function (step) return step.soFar + step.distance end, 1, 4, GOAL, 100)
	T.eq (ok,                                             false, "a Lua function is refused")
	T.eq (tostring (why):find ("handle", 1, true) ~= nil, true,  tostring (why))
	ok = pcall (Native.Calculator, Native.Told (mesh), function () return 0 end)
	T.eq (ok,                                  false,      "by a calculator too")
	T.eq (type (Native.LengthPricer (LIMITS)), "userdata", "its own pricer is a handle")
end)

T.test ("a native pricer's handle prices the Lua search as it prices the native one", function ()
	local handle = Native.LengthPricer (LIMITS)
	local lua = Run (Lua.New (Mesh (Lua), handle, 1, 4, GOAL, 100, { closed = { [2] = true } }))
	local native = Run (Native.New (Mesh (Native), handle, 1, 4, GOAL, 100, { closed = { [2] = true } }))
	T.eq (Joined (lua:Route ()), "1 5 3 4")
	T.eq (Joined (lua:Route ()), Joined (native:Route ()), "the same route")
	T.eq (lua:CostSoFar (4),     native:CostSoFar (4),     "at the same cost")
end)

T.finish ()
