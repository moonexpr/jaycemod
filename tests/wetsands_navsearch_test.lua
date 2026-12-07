-- foundation.wetsands.navsearch's contract, held by both implementations:
-- the Lua one (the oracle, published by the index) and the native one
-- (the native foundation, which a server installs over it). Every case runs
-- through each, and the two must also agree with each other.
local T = dofile ("tests/harness.lua")
local Pathfinder = graph.pathfinder
local HL2 = T.require ("foundation.wetsands.path.hl2")
local TFBot = T.require ("foundation.wetsands.path.tfbot")
local Lanes = wartactics.lanes

local IMPLEMENTATIONS =
{
	{ "lua", wetsands.navsearch },
	{ "native", T.native ("foundation").wetsands.navsearch }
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

local function Place (id)
	for _, a in ipairs (AREAS) do
		if a [1] == id then return a [2], a [3] end
	end
end

-- How a floor link between two of AREAS is crossed (Source's NavTraverseType): along the
-- greater of its axes, east toward +x, south toward +y.
local function Toward (NavSearch, from, to)
	local fx, fy = Place (from)
	local tx, ty = Place (to)
	local dx, dy = tx - fx, ty - fy
	if math.abs (dx) >= math.abs (dy) then return dx > 0 and NavSearch.GO_EAST or NavSearch.GO_WEST end
	return dy > 0 and NavSearch.GO_SOUTH or NavSearch.GO_NORTH
end

local function Mesh (NavSearch, attributes)
	local mesh = NavSearch.Mesh ()
	for _, a in ipairs (AREAS) do mesh:Area (a [1], a [2], a [3], 0, (attributes or {}) [a [1]] or 0) end
	for _, a in ipairs (AREAS) do
		for _, link in ipairs (a [4]) do
			mesh:Link (a [1], link [1], link [2], 0, Toward (NavSearch, a [1], link [1]))
		end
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
		for _, link in ipairs (a [4]) do
			mesh:Link (a [1], link [1], link [2], 0, Toward (NavSearch, a [1], link [1]))
		end
	end
	mesh:Ladder (1, 4, LADDER, NavSearch.GO_LADDER_UP)
	mesh:Seal ()
	return mesh
end

-- A player's body, which climbs ladders or does not.
local function Climber (ladders)
	return { stepHeight = 18, jumpHeight = 72, deathDropHeight = 300, ladders = ladders }
end

local function Bot ()
	return { entIndex = 12, now = 30, team = RED, route = TFBot.FASTEST_ROUTE, miniBoss = false, roundWon = false, winningTeam = 0, penalized = {} }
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
	return NavSearch.New (fields.mesh or Mesh (NavSearch), fields.strategy or HL2, fields.limits or HL2.SOLDIER_LIMITS,
		fields.bot or Bot (), fields.start or 1, fields.goal or 4, fields.goalPos or GOAL, fields.maxExpanded or Pathfinder.MAX_EXPANDED,
		fields.told, fields.rules, fields.ends)
end

-- A judged mesh: 2 is the area props stand on, between 1 to its west, 3 to its east and 4 to its
-- south; 7 joins 4 to 3, the way round. Each link both ways, by how it is crossed.
--  1 - 2 - 3
--      |   |
--      4 - 7
local PARTED =
{
	{ 1, 0, 0 }, { 2, CELL, 0 }, { 3, 2 * CELL, 0 }, { 4, CELL, CELL }, { 7, 2 * CELL, CELL }
}

local function Ways (N)
	return
	{
		{ 1, 2, N.GO_EAST, N.GO_WEST }, { 2, 3, N.GO_EAST, N.GO_WEST }, { 2, 4, N.GO_SOUTH, N.GO_NORTH },
		{ 4, 7, N.GO_EAST, N.GO_WEST }, { 7, 3, N.GO_NORTH, N.GO_SOUTH }
	}
end

-- PARTED, less any way named in `without` ("4-7" and the like).
local function PartedMesh (N, without)
	local mesh = N.Mesh ()
	for _, a in ipairs (PARTED) do mesh:Area (a [1], a [2], a [3], 0, 0) end
	for _, way in ipairs (Ways (N)) do
		if not (without and without [way [1] .. "-" .. way [2]]) then
			mesh:Link (way [1], way [2], CELL, 0, way [3])
			mesh:Link (way [2], way [1], CELL, 0, way [4])
		end
	end
	mesh:Seal ()
	return mesh
end

-- Area 2's parts: its west, east and south links' components.
local function Judged (N, west, east, south)
	local links = { [N.Link (1, N.GO_WEST)] = west, [N.Link (3, N.GO_EAST)] = east, [N.Link (4, N.GO_SOUTH)] = south }
	return { [2] = { links = links } }
end

-- A parted search, run: from start to goal over PARTED (or `mesh`), told `parts`, with `ends`.
local function PartedRun (N, start, goal, parts, ends, mesh)
	local x, y
	for _, a in ipairs (PARTED) do
		if a [1] == goal then x, y = a [2], a [3] end
	end
	return Run (Search (N, { mesh = mesh or PartedMesh (N), start = start, goal = goal,
		goalPos = { x = x, y = y, z = 0 }, told = parts and { parts = parts }, ends = ends }))
end

local function Said (s) return s.status .. " " .. Joined (s:Route ()) end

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

-- A calculator over Mesh(N) and told, for the strategy (TFBot by default).
local function Calculator (N, fields)
	fields = fields or {}
	local known = N.Told (fields.mesh or Mesh (N), fields.told)
	return N.Calculator (known, fields.strategy or TFBot, fields.limits or HL2.SOLDIER_LIMITS, fields.bot or Bot ())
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
	{ "an enemy spawn room is closed until the round is won", function (N)
		local closed = Run (Search (N, { told = { rooms = { [2] = BLUE } } }))
		local bot = Bot ()
		bot.roundWon, bot.winningTeam = true, RED
		local won = Run (Search (N, { bot = bot, told = { rooms = { [2] = BLUE } } }))
		return { Joined (closed:Route ()), Joined (won:Route ()) }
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
	{ "a room rule is asked once an area, after what the search was told", function (N)
		local asked = {}
		local s = Run (Search (N, { told = { rooms = { [5] = RED } }, rules =
			{
				room = function (id) asked [id] = (asked [id] or 0) + 1 return id == 2 and BLUE or 0 end
			}
		}))
		local once = true
		for _, n in pairs (asked) do once = once and n == 1 end
		return { s.status, Joined (s:Route ()), once, asked [5] == nil }
	end },
	{ "a crouch area is closed to a walker that cannot crouch", function (N)
		local mesh = Mesh (N, { [2] = HL2.NAV_MESH_CROUCH })
		local s = Run (Search (N, { mesh = mesh, limits = HL2.LIMITS }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "the lanes' penalty pushes a plan off an earlier lane", function (N)
		local bot = Bot ()
		bot.penalized = { [2] = true }
		local s = Run (Search (N, { strategy = Lanes.Strategy, bot = bot, goal = 3, goalPos = { x = 2 * CELL, y = 0, z = 0 } }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "a search past its limit gives up with the closest route", function (N)
		local s = Run (Search (N, { maxExpanded = 1 }))
		return { s.status, s.expanded, Joined (s:Route ()) }
	end },
	{ "a search made with no told, rules or ends, its arguments left off", function (N)
		local s = Run (N.New (Mesh (N), HL2, HL2.SOLDIER_LIMITS, Bot (), 1, 4, GOAL, Pathfinder.MAX_EXPANDED))
		return { Said (s) }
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
	{ "a calculator closes what its Told holds: areas, links one way, enemy rooms", function (N)
		local told = { closed = { [5] = true }, uncrossable = { [3] = { [4] = true } }, rooms = { [2] = BLUE } }
		local cost = Calculator (N, { told = told })
		local won = Bot ()
		won.roundWon, won.winningTeam = true, RED
		local winners = Calculator (N, { told = told, bot = won })
		return { cost (EngineArea (5), EngineArea (1)), cost (EngineArea (4), EngineArea (3)), cost (EngineArea (3), EngineArea (4)),
			cost (EngineArea (2), EngineArea (1)), winners (EngineArea (2), EngineArea (1)) }
	end },
	{ "a calculator's Told is a copy: changing the tables after changes nothing", function (N)
		local told = { closed = {} }
		local cost = Calculator (N, { told = told })
		told.closed [2] = true
		return { cost (EngineArea (2), EngineArea (1)) }
	end },
	{ "a search told a Told runs as one told its tables", function (N)
		local mesh, routes = Mesh (N), {}
		for _, told in ipairs ({ { closed = { [2] = true } }, { uncrossable = { [3] = { [4] = true } } }, { rooms = { [2] = BLUE } } }) do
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
	{ "a calculator prices a climb, a jump and a fall by the mesh's rise", function (N)
		local limits = HL2.SOLDIER_LIMITS
		local mesh = N.Mesh ()
		for id = 1, 4 do mesh:Area (id, id * CELL, 0, 0, 0) end
		mesh:Link (1, 2, CELL, limits.stepHeight + 1,       N.GO_EAST) -- a jump
		mesh:Link (2, 3, CELL, limits.jumpHeight,           N.GO_EAST) -- too high
		mesh:Link (1, 4, CELL, -limits.deathDropHeight - 1, N.GO_EAST) -- too deep
		mesh:Seal ()
		local cost = Calculator (N, { mesh = mesh })
		return { cost (EngineArea (2), EngineArea (1)), cost (EngineArea (3), EngineArea (2)), cost (EngineArea (4), EngineArea (1)) }
	end },
	{ "a ladder move is priced by its length, whatever the engine's height change", function (N)
		local cost = Calculator (N, { strategy = HL2 })
		return { cost (EngineArea (4), EngineArea (1, 10, { [4] = 40 }), EngineLadder (250), nil, -1),
			cost (EngineArea (4), EngineArea (1, 10, { [4] = 4000 }), EngineLadder (250), nil, -1) }
	end },
	{ "a walker that climbs no ladders is refused a ladder move", function (N)
		local cost = Calculator (N, { strategy = HL2, limits = HL2.LIMITS })
		return { cost (EngineArea (4), EngineArea (1, 10), EngineLadder (250), nil, -1) }
	end },
	{ "a move the mesh lacks is impassable (the engine's mesh runs ahead of it while links are laid); a Told refuses what it names amiss", function (N)
		local cost = Calculator (N)
		local mesh = Mesh (N)
		local unsealed = N.Mesh ()
		return { cost (EngineArea (4), EngineArea (1)), cost (EngineArea (9), EngineArea (1)), cost (EngineArea (9), EngineArea (1), EngineLadder (50)),
			(pcall (N.Told, mesh, { closed = { [9] = true } })),
			(pcall (N.Told, mesh, { uncrossable = { [1] = { [4] = true } } })), (pcall (N.Told, unsealed)),
			(pcall (N.Calculator, {}, TFBot, HL2.SOLDIER_LIMITS, Bot ())) }
	end },

	{ "distances walk from the nearest start, up to the limit", function (N)
		local mesh = Mesh (N)
		return { Walks (N.Distances (mesh, { 1 }, math.huge, HL2.SOLDIER_LIMITS)), Walks (N.Distances (mesh, { 1, 4 }, math.huge, HL2.SOLDIER_LIMITS)),
			Walks (N.Distances (mesh, { 1 }, 2 * CELL, HL2.SOLDIER_LIMITS)), Walks (N.Distances (mesh, { 4 }, 0, HL2.SOLDIER_LIMITS)) }
	end },
	{ "distances keep to links the limits can walk", function (N)
		local limits = HL2.SOLDIER_LIMITS
		local mesh = N.Mesh ()
		for id = 1, 4 do mesh:Area (id, id * CELL, 0, 0, 0) end
		mesh:Link (1, 2, CELL, limits.jumpHeight - 1,       N.GO_EAST) -- a climb it makes
		mesh:Link (2, 3, CELL, limits.jumpHeight,           N.GO_EAST) -- one too high
		mesh:Link (2, 4, CELL, -limits.deathDropHeight,     N.GO_EAST) -- the deepest drop it takes
		mesh:Link (4, 3, CELL, -limits.deathDropHeight - 1, N.GO_WEST) -- one too deep
		mesh:Seal ()
		return { Walks (N.Distances (mesh, { 1 }, math.huge, limits)) }
	end },
	{ "distances keep off the links told uncrossable, one way only", function (N)
		local mesh = Mesh (N)
		local told = { uncrossable = { [2] = { [3] = true } } }
		return { Walks (N.Distances (mesh, { 1 }, math.huge, HL2.SOLDIER_LIMITS, told)), Walks (N.Distances (mesh, { 4 }, math.huge, HL2.SOLDIER_LIMITS, told)) }
	end },
	{ "distances over a map's worth of areas", function (N)
		local mesh, x, size = N.Mesh (), 41, 40
		local function Next (n) x = (x * 1103515245 + 12345) % 2147483648 return x % n end
		for id = 1, size * size do mesh:Area (id, (id - 1) % size * CELL, math.floor ((id - 1) / size) * CELL, 0, 0) end
		local told = { uncrossable = {} }
		for id = 1, size * size do
			local ways = { { 1, N.GO_EAST }, { -1, N.GO_WEST }, { size, N.GO_SOUTH }, { -size, N.GO_NORTH } }
			for _, way in ipairs (ways) do
				local d = way [1]
				local to = id + d
				if to >= 1 and to <= size * size and not (math.abs (d) == 1 and math.floor ((to - 1) / size) ~= math.floor ((id - 1) / size)) then
					mesh:Link (id, to, CELL + Next (37) / 7, Next (90) - 45, way [2])
					if Next (23) == 0 then told.uncrossable [id] = told.uncrossable [id] or {} told.uncrossable [id] [to] = true end
				end
			end
		end
		mesh:Seal ()
		return { Walks (N.Distances (mesh, { 1, size * size }, 30 * CELL, HL2.SOLDIER_LIMITS, told)) }
	end },
	{ "distances refuse a start the mesh lacks", function (N)
		return { (pcall (N.Distances, Mesh (N), { 9 }, math.huge, HL2.SOLDIER_LIMITS)) }
	end },
	{ "a ladder is a way only for a walker that climbs, as long as it is tall", function (N)
		local climber = Run (Search (N, { mesh = LadderMesh (N), strategy = TFBot, limits = Climber (true) }))
		local walker = Run (Search (N, { mesh = LadderMesh (N), strategy = TFBot, limits = Climber (false) }))
		return { climber.status, Joined (climber:Route ()), climber:CostSoFar (4), walker.status, Joined (walker:Route ()) }
	end },
	{ "a ladder goes one way, as it was laid: up it is no way down", function (N)
		local down = Run (Search (N, { mesh = LadderMesh (N), strategy = TFBot, limits = Climber (true), start = 4, goal = 1,
			goalPos = { x = 0, y = 0, z = 0 } }))
		return { down.status, Joined (down:Route ()) }
	end },
	{ "a ladder told uncrossable is not climbed", function (N)
		local s = Run (Search (N, { mesh = LadderMesh (N), strategy = TFBot, limits = Climber (true),
			told = { uncrossable = { [1] = { [4] = true } } } }))
		return { s.status, Joined (s:Route ()) }
	end },
	{ "distances climb a ladder only for a walker that climbs", function (N)
		return { Walks (N.Distances (LadderMesh (N), { 1 }, math.huge, Climber (true))),
			Walks (N.Distances (LadderMesh (N), { 1 }, math.huge, Climber (false))) }
	end },
	{ "Link names a link by its neighbour and how it is crossed, as navgenplus.obstruction does", function (N)
		return { N.Link (12, 3), N.Link (0, N.GO_ELEVATOR_DOWN), N.TRAVERSE_TYPES, N.ANY, (pcall (N.Link, 1, 9)),
			(pcall (N.Link, -1, 0)), (pcall (N.Link, 1.5, 0)), (pcall (N.Link, 1, 0.5)), (pcall (N.Link, "1", 0)) }
	end },
	{ "a mesh's links are crossed as Source says: a floor's ways, a ladder's, each pair and way once", function (N)
		local function Try (lay)
			local mesh = N.Mesh ()
			mesh:Area (1, 0,    0, 0, 0)
			mesh:Area (2, CELL, 0, 0, 0)
			return (pcall (lay, mesh))
		end
		return
		{
			Try (function (m) m:Link (1, 2, CELL, 0, N.GO_LADDER_UP) end),
			Try (function (m) m:Link (1, 2, CELL, 0, 9) end),
			Try (function (m) m:Link (1, 2, CELL, 0) end),
			Try (function (m) m:Ladder (1, 2, CELL, N.GO_EAST) end),
			Try (function (m) m:Link (1, 2, CELL, 0, N.GO_EAST) m:Link (1, 2, CELL, 0, N.GO_EAST) end),
			Try (function (m) m:Ladder (1, 2, CELL, N.GO_LADDER_UP) m:Ladder (1, 2, CELL, N.GO_LADDER_UP) end),
			Try (function (m) m:Link (1, 2, CELL, 0, N.GO_EAST) m:Ladder (1, 2, CELL, N.GO_LADDER_UP) m:Seal () end),
			Try (function (m) m:Link (1, 2, CELL, 0, N.GO_JUMP) m:Link (1, 2, CELL, 0, N.GO_EAST) m:Seal () end)
		}
	end },
	{ "parts: a route across a severed corridor is refused", function (N)
		local severed = Judged (N, { 1 }, { 2 }, { 2 })
		return { Said (PartedRun (N, 1, 3, severed)), Said (PartedRun (N, 1, 3)) }
	end },
	{ "parts: a start in a severed corridor's west half leaves west; one on no component, by any link", function (N)
		local severed = Judged (N, { 1 }, { 2 }, { 2 })
		return { Said (PartedRun (N, 2, 1, severed, { from = 1 })), Said (PartedRun (N, 2, 3, severed, { from = 1 })),
			Said (PartedRun (N, 2, 3, severed, { from = N.ANY })), Said (PartedRun (N, 2, 1, severed, { from = 2 })) }
	end },
	{ "parts: a goal in a judged area is reached in its own component, by its side", function (N)
		local severed = Judged (N, { 1 }, { 2 }, { 2 })
		return { Said (PartedRun (N, 3, 2, severed, { to = 2 })), Said (PartedRun (N, 1, 2, severed, { to = 2 })),
			Said (PartedRun (N, 1, 2, severed, { to = 1 })), Said (PartedRun (N, 1, 2, severed, { to = 3 })) }
	end },
	{ "parts: a goal behind a plugged doorway is refused, one on its open side found", function (N)
		local plugged = Judged (N, { 1 }, { 1 }, {})
		local mesh = function () return PartedMesh (N, { ["4-7"] = true, ["7-3"] = true }) end
		return { Said (PartedRun (N, 1, 4, plugged, nil, mesh ())), Said (PartedRun (N, 1, 3, plugged, nil, mesh ())),
			Said (PartedRun (N, 1, 4, nil, nil, mesh ())) }
	end },
	{ "parts: across a parted area, the passage its entry is on is taken", function (N)
		local parted = Judged (N, { 1 }, { 2 }, { 1 })
		return { Said (PartedRun (N, 1, 3, parted)), Said (PartedRun (N, 3, 1, parted)), Said (PartedRun (N, 1, 3)) }
	end },
	{ "parts: a route passes a parted area twice, by each passage; its ends in it, one state", function (N)
		local parted = Judged (N, { 1 }, { 2 }, { 1 })
		local twice = PartedRun (N, 2, 2, parted, { from = 1, to = 2 })
		return { Said (twice), Said (PartedRun (N, 2, 2, parted, { from = N.ANY, to = 2 })),
			Said (PartedRun (N, 2, 2, parted, { from = 2, to = 2 })), twice:CostSoFar (2) }
	end },
	{ "parts: a parted search answers by areas: parents, the closest, the cost so far", function (N)
		local s = PartedRun (N, 1, 3, Judged (N, { 1 }, { 2 }, { 1 }))
		local parents = {}
		for _, a in ipairs (PARTED) do parents [#parents + 1] = a [1] .. "<" .. tostring (s.parent [a [1]]) end
		return { Joined (parents), s.closest, s.start, s.goal, s:CostSoFar (2), s:CostSoFar (7), Joined (s:Route (4)) }
	end },
	{ "parts: a goal in a pocket, a component no link touches, is refused", function (N)
		local severed = Judged (N, { 1 }, { 2 }, { 2 })
		return { Said (PartedRun (N, 1, 2, severed, { to = 5 })), Said (PartedRun (N, 2, 1, severed, { from = 5 })) }
	end },
	{ "parts: two links between the same two areas, one severed, routed by the other", function (N)
		local function Mesh2 ()
			local mesh = N.Mesh ()
			mesh:Area (1, 0,        0, 0, 0)
			mesh:Area (2, CELL,     0, 0, 0)
			mesh:Area (3, 2 * CELL, 0, 0, 0)
			mesh:Link (1, 2, CELL, 0, N.GO_EAST)
			mesh:Ladder (1, 2, 3 * CELL, N.GO_LADDER_UP)
			mesh:Link (2, 1, CELL, 0, N.GO_WEST)
			mesh:Ladder (2, 1, 3 * CELL, N.GO_LADDER_DOWN)
			mesh:Link (2, 3, CELL, 0, N.GO_EAST)
			mesh:Link (3, 2, CELL, 0, N.GO_WEST)
			mesh:Seal ()
			return mesh
		end
		local links = { [N.Link (1, N.GO_WEST)] = {}, [N.Link (1, N.GO_LADDER_DOWN)] = { 1 }, [N.Link (3, N.GO_EAST)] = { 1 } }
		local parts = { [2] = { links = links } }
		local function Go (limits, told)
			local s = Run (Search (N, { mesh = Mesh2 (), strategy = TFBot, limits = limits, start = 1, goal = 3,
				goalPos = { x = 2 * CELL, y = 0, z = 0 }, told = told }))
			return Said (s) .. " " .. tostring (s:CostSoFar (3))
		end
		return { Go (Climber (true), { parts = parts }), Go (Climber (false), { parts = parts }), Go (Climber (true)) }
	end },
	{ "two links between the same areas, the first priced NaN: the real price wins", function (N)
		local mesh = N.Mesh ()
		mesh:Area (1, 0,        0, 0, 0)
		mesh:Area (2, CELL,     0, 0, 0)
		mesh:Area (3, 2 * CELL, 0, 0, 0)
		mesh:Ladder (1, 2, 0 / 0, N.GO_LADDER_UP)
		mesh:Link (1, 2, CELL, 0, N.GO_EAST)
		mesh:Link (2, 3, CELL, 0, N.GO_EAST)
		mesh:Seal ()
		local s = Run (Search (N, { mesh = mesh, strategy = TFBot, limits = Climber (true), start = 1, goal = 3,
			goalPos = { x = 2 * CELL, y = 0, z = 0 } }))
		return { Said (s) .. " " .. tostring (s:CostSoFar (3)) }
	end },
	{ "parts: ends are refused where they do not fit", function (N)
		local severed = Judged (N, { 1 }, { 2 }, { 2 })
		local function Try (start, goal, ends, parts)
			return (pcall (PartedRun, N, start, goal, parts or severed, ends))
		end
		return { Try (2, 1, nil), Try (1, 2, nil), Try (1, 2, { to = N.ANY }), Try (1, 3, { from = 1 }),
			Try (1, 3, { to = 1 }), Try (2, 1, { from = 1.5 }), Try (1, 2, { to = -1 }), Try (2, 1, { from = 1 }) }
	end },
	{ "parts: a Told refuses parts the mesh does not bear out", function (N)
		local mesh = PartedMesh (N)
		local function Try (parts) return (pcall (N.Told, mesh, { parts = parts })) end
		local W, E, S = N.Link (1, N.GO_WEST), N.Link (3, N.GO_EAST), N.Link (4, N.GO_SOUTH)
		return
		{
			Try (Judged (N, { 1 }, { 2 }, { 2 })),
			Try ({ [9] = { links = {} } }),
			Try ({ [2] = { links = { [W] = { 1 }, [E] = { 1 }, [S] = { 1 }, [N.Link (9, N.GO_WEST)] = { 1 } } } }),
			Try ({ [2] = { links = { [W] = { 1 }, [E] = { 1 }, [S] = { 1 }, [N.Link (3, N.GO_NORTH)] = { 1 } } } }),
			Try ({ [2] = { links = { [W] = { 1 }, [E] = { 1 } } } }),
			Try ({ [2] = { links = { [W] = { 1 }, [E] = { 1 }, [S] = { 1 }, west = { 1 } } } }),
			Try ({ [2] = { links = { [W] = { 1 }, [E] = { 1 }, [S] = { 1 }, [1 * 16 + 12] = { 1 } } } }),
			Try (Judged (N, { 0 }, { 1 }, { 1 })),
			Try (Judged (N, { 1.5 }, { 1 }, { 1 })),
			Try ({ [2] = {} }),
			(pcall (Search, N, { mesh = mesh, told = { parts = { [9] = { links = {} } } } }))
		}
	end },
	{ "parts: a link into a judged area one way is named by its way back", function (N)
		local mesh = N.Mesh ()
		mesh:Area (2, 0, 0,     0, 0)
		mesh:Area (5, 0, -CELL, 0, 0)
		mesh:Link (5, 2, CELL, -100, N.GO_SOUTH)
		mesh:Seal ()
		local function Try (key)
			return (pcall (N.Told, mesh, { parts = { [2] = { links = key and { [key] = { 1 } } or {} } } }))
		end
		return { Try (N.Link (5, N.GO_NORTH)), Try (nil), Try (N.Link (5, N.GO_SOUTH)) }
	end },
	{ "parts: distances ignore them", function (N)
		local mesh = PartedMesh (N)
		local severed = { parts = Judged (N, { 1 }, { 2 }, { 2 }) }
		local told = Walks (N.Distances (mesh, { 1 }, math.huge, HL2.SOLDIER_LIMITS, severed))
		return { told == Walks (N.Distances (mesh, { 1 }, math.huge, HL2.SOLDIER_LIMITS)) }
	end },
	{ "parts: a search told them in a Told runs as one told them in a table", function (N)
		local mesh, out = PartedMesh (N), {}
		for _, parts in ipairs ({ Judged (N, { 1 }, { 2 }, { 1 }), Judged (N, { 1 }, { 2 }, { 2 }) }) do
			local held = Run (Search (N, { mesh = mesh, start = 1, goal = 3, goalPos = { x = 2 * CELL, y = 0, z = 0 },
				told = N.Told (mesh, { parts = parts }) }))
			local tables = Run (Search (N, { mesh = mesh, start = 1, goal = 3, goalPos = { x = 2 * CELL, y = 0, z = 0 },
				told = { parts = parts } }))
			local same = Said (held) == Said (tables) and held.expanded == tables.expanded
			out [#out + 1] = Said (held) .. " " .. tostring (same)
		end
		return out
	end },
	{ "parts: a Told holding them prices no engine compute", function (N)
		local mesh = PartedMesh (N)
		local judged = N.Told (mesh, { parts = Judged (N, { 1 }, { 2 }, { 2 }) })
		return { (pcall (N.Calculator, judged, TFBot, HL2.SOLDIER_LIMITS, Bot ())),
			(pcall (N.Calculator, N.Told (mesh, { parts = {} }), TFBot, HL2.SOLDIER_LIMITS, Bot ())) }
	end },
	{ "a ladder is laid between areas of the mesh, before it is sealed", function (N)
		local mesh = N.Mesh ()
		mesh:Area (1, 0, 0, 0, 0)
		local noFrom = pcall (mesh.Ladder, mesh, 7, 1, LADDER, N.GO_LADDER_UP)
		mesh:Ladder (1, 9, LADDER, N.GO_LADDER_UP)
		local noTo = pcall (mesh.Seal, mesh)
		local sealed = Mesh (N)
		return { noFrom, noTo, (pcall (sealed.Ladder, sealed, 1, 4, LADDER, N.GO_LADDER_UP)) }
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
	T.eq (seen ["an enemy spawn room is closed until the round is won"].lua, "1 5 3 4 | 1 2 3 4", "rooms")
	T.eq (seen ["rules are asked once an area and a link, and refuse"].lua, "failed | 1 2 | true | true", "rules")
	T.eq (seen ["a crouch area is closed to a walker that cannot crouch"].lua, "found | 1 5 3 4", "crouch")
	T.eq (seen ["a room rule is asked once an area, after what the search was told"].lua, "found | 1 5 3 4 | true | true", "room rule")
	T.eq (seen ["the lanes' penalty pushes a plan off an earlier lane"].lua, "found | 1 5 3", "lanes")
	T.eq (seen ["a start that is the goal is found at once"].lua, "found | 2 | found", "no move")
	T.eq (seen ["a search made with no told, rules or ends, its arguments left off"].lua, "found 1 2 3 4", "eight arguments")
	T.eq (seen ["an area the mesh lacks is refused"].lua, "false | false", "refused")
	T.eq (seen ["a mesh says whether it is sealed, and once sealed how many areas it has"].lua, "false | false | true | 1 | 5", "sealed, areas")
	T.eq (seen ["a calculator gives the first area nothing and prices the engine's moves"].lua, "0 | 150 | 200 | 150", "calculator")
	T.eq (seen ["a calculator refuses a destination or opening the caller's hull cannot fit"].lua,
		"-1 | 100 | 100 | -1", "hull clearance")
	T.eq (seen ["a calculator closes what its Told holds: areas, links one way, enemy rooms"].lua, "-1 | -1 | 100 | -1 | 100", "calculator told")
	T.eq (seen ["a calculator's Told is a copy: changing the tables after changes nothing"].lua,   "100", "told copied")
	T.eq (seen ["a search told a Told runs as one told its tables"].lua,
		"found 1 5 3 4 | true | failed 1 2 3 | true | found 1 5 3 4 | true", "search told a Told")
	T.eq (seen ["a search's Told is a copy: changing the tables after changes nothing"].lua, "1 2 3 4", "search's Told copied")
	T.eq (seen ["rules are asked only of what a search's Told leaves open"].lua, "1 5 3 4 | true | true", "rules after a Told")
	T.eq (seen ["a search refuses a Told of another mesh"].lua, "false", "another mesh's Told")
	T.eq (seen ["a calculator prices a climb, a jump and a fall by the mesh's rise"].lua, "200 | -1 | -1", "rise")
	T.eq (seen ["a ladder move is priced by its length, whatever the engine's height change"].lua, "260 | 260", "ladder")
	T.eq (seen ["a walker that climbs no ladders is refused a ladder move"].lua, "-1", "no ladders")
	local impassable = tostring (wetsands.path.IMPASSABLE)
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
	T.eq (seen ["Link names a link by its neighbour and how it is crossed, as navgenplus.obstruction does"].lua,
		"195 | 8 | 9 | 0 | false | false | false | false | false", "Link")
	T.eq (seen ["a mesh's links are crossed as Source says: a floor's ways, a ladder's, each pair and way once"].lua,
		"false | false | false | false | false | false | true | true", "traverse types")
	T.eq (seen ["parts: a route across a severed corridor is refused"].lua, "failed 1 2 | found 1 2 3", "severed")
	T.eq (seen ["parts: a start in a severed corridor's west half leaves west; one on no component, by any link"].lua,
		"found 2 1 | failed 2 | found 2 3 | failed 2", "a start's component")
	T.eq (seen ["parts: a goal in a judged area is reached in its own component, by its side"].lua,
		"found 3 2 | failed 1 2 | found 1 2 | failed 1 2", "a goal's component")
	T.eq (seen ["parts: a goal behind a plugged doorway is refused, one on its open side found"].lua,
		"failed 1 2 | found 1 2 3 | found 1 2 4", "plugged")
	T.eq (seen ["parts: across a parted area, the passage its entry is on is taken"].lua,
		"found 1 2 4 7 3 | found 3 7 4 2 1 | found 1 2 3", "parted")
	T.eq (seen ["parts: a route passes a parted area twice, by each passage; its ends in it, one state"].lua,
		"found 2 4 7 3 2 | found 2 | found 2 | 400", "twice")
	T.eq (seen ["parts: a parted search answers by areas: parents, the closest, the cost so far"].lua,
		"1<nil 2<1 3<7 4<2 7<4 | 3 | 1 | 3 | 100 | 300 | 1 2 4", "by areas")
	T.eq (seen ["parts: a goal in a pocket, a component no link touches, is refused"].lua,
		"failed 1 2 | failed 2", "pocket")
	T.eq (seen ["parts: two links between the same two areas, one severed, routed by the other"].lua,
		"found 1 2 3 400 | failed 1 nil | found 1 2 3 200", "two links")
	T.eq (seen ["two links between the same areas, the first priced NaN: the real price wins"].lua,
		"found 1 2 3 200", "NaN")
	T.eq (seen ["parts: ends are refused where they do not fit"].lua,
		"false | false | false | false | false | false | false | true", "ends")
	T.eq (seen ["parts: a Told refuses parts the mesh does not bear out"].lua,
		"true | false | false | false | false | false | false | false | false | false | false", "parts refused")
	T.eq (seen ["parts: a link into a judged area one way is named by its way back"].lua,
		"true | false | false", "one way in")
	T.eq (seen ["parts: distances ignore them"].lua, "true", "distances")
	T.eq (seen ["parts: a search told them in a Told runs as one told them in a table"].lua,
		"found 1 2 4 7 3 true | failed 1 2 true", "held parts")
	T.eq (seen ["parts: a Told holding them prices no engine compute"].lua, "false | true", "no calculator")
end)

-- The cost model is one: a calculator answers the engine with what
-- strategy.Cost answers for the step the npc controller's FillStep builds
-- from the same move, for every strategy, link and told state.
T.test ("a calculator's price is the strategy's Cost of the engine's step", function ()
	local Ground = T.require ("foundation.wetsands.path.ground")
	local Scatter = T.require ("foundation.wetsands.path.scatter")
	local strategies = { { "ground", Ground }, { "hl2", HL2 }, { "tfbot", TFBot }, { "scatter", Scatter } }
	local tolds = { {}, { closed = { [3] = true }, rooms = { [2] = BLUE, [5] = RED }, uncrossable = { [1] = { [5] = true } } } }
	local limits = HL2.SOLDIER_LIMITS
	for _, implementation in ipairs (IMPLEMENTATIONS) do
		local N = implementation [2]
		local mesh = N.Mesh ()
		for _, a in ipairs (AREAS) do mesh:Area (a [1], a [2], a [3], 0, a [1] == 4 and HL2.NAV_MESH_CROUCH or 0) end
		for _, a in ipairs (AREAS) do
			for i, link in ipairs (a [4]) do
				mesh:Link (a [1], link [1], link [2], (i * 23) % 60 - 30, Toward (N, a [1], link [1]))
			end
		end
		mesh:Seal ()
		for _, entry in ipairs (strategies) do
			for _, told in ipairs (tolds) do
				local bot = Bot ()
				local cost = N.Calculator (N.Told (mesh, told), entry [2], limits, bot)
				for _, a in ipairs (AREAS) do
					for i, link in ipairs (a [4]) do
						local from, to, rise = a [1], link [1], (i * 23) % 60 - 30
						local refused = told.uncrossable and told.uncrossable [from] and told.uncrossable [from] [to]
						local step = { hasFrom = true, traversable = not (told.closed and told.closed [to]), length = -1,
							centerDistance = link [2], heightChange = rise, fromCostSoFar = 40, areaId = to,
							spawnRoomTeam = told.rooms and told.rooms [to] or 0, attributes = to == 4 and HL2.NAV_MESH_CROUCH or 0 }
						local want = refused and wetsands.path.IMPASSABLE or entry [2].Cost (step, limits, bot)
						local got = cost (EngineArea (to), EngineArea (from, 40), nil, nil, -1)
						T.eq (got, want, implementation [1] .. " " .. entry [1] .. " " .. from .. "->" .. to)
					end
				end
			end
		end
	end
end)

T.finish ()
