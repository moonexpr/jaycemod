-- wartactics.sniper_spots: where a sniper overlooks the fight, as TF2's bots find it
-- (CTFBot::SetupSniperSpotAccumulation, AccumulateSniperSpots): vantage areas on the team's side
-- of the goal, theater areas the enemy reaches by the goal, random pairs far apart in a clear
-- line kept, the best by the enemy's walk to the vantage less its walk to the theater.
local T = dofile ("tests/harness.lua")
local Spots = wartactics.sniper_spots

local RED, BLU = 2, 3

-- Areas by id: { [RED] = its walk, [BLU] = the enemy's }; nil where a team never reaches it.
local function Incursion (walks)
	return function (area, team) return walks [area] and walks [area] [team] end
end

local function Ids (list)
	local out = {}
	for i, id in ipairs (list) do out [i] = id end
	table.sort (out)
	return table.concat (out, ",")
end

-- The goal (5) at 1000 along RED's walk and 1000 along BLU's.
local WALKS =
{
	[1] = { [RED] = 0, [BLU] = 2000 },
	[2] = { [RED] = 1000 - Spots.POINT_TOLERANCE - 1, [BLU] = 1600 },
	[3] = { [RED] = 1000 + Spots.POINT_TOLERANCE - 1, [BLU] = 1200 },
	[4] = { [RED] = 1500, [BLU] = 900 },
	[5] = { [RED] = 1000, [BLU] = 1000 },
	[6] = { [RED] = 400 }, -- BLU never reaches it
	[7] = { [RED] = 2000, [BLU] = 0 }
}
local AREAS = { 1, 2, 3, 4, 5, 6, 7 }

T.test ("the theater is where the enemy reaches no later than the goal, both teams reaching it", function ()
	local setup = Spots.Setup ({ areas = AREAS, goal = 5, team = RED, enemy = BLU, defending = false,
		incursion = Incursion (WALKS) })
	T.eq (Ids (setup.theater), "4,5,7", "theater")
end)

T.test ("attacking, a vantage keeps back from the goal; defending, it may stand on it or beyond", function ()
	local attacking = Spots.Setup ({ areas = AREAS, goal = 5, team = RED, enemy = BLU, defending = false,
		incursion = Incursion (WALKS) })
	T.eq (Ids (attacking.vantage), "1,2", "attacking: tolerance short of the goal")
	local defending = Spots.Setup ({ areas = AREAS, goal = 5, team = RED, enemy = BLU, defending = true,
		incursion = Incursion (WALKS) })
	T.eq (Ids (defending.vantage), "1,2,3,4,5", "defending: tolerance past the goal")
end)

T.test ("a goal neither team reaches leaves nothing to search", function ()
	local setup = Spots.Setup ({ areas = AREAS, goal = 6, team = RED, enemy = BLU, defending = true,
		incursion = Incursion (WALKS) })
	T.eq (#setup.vantage + #setup.theater, 0, "empty")
end)

-- Domination: a sniper's own mission, apart from the scenario's objective. The zone is the most
-- open ground of the front (where both teams' walks meet); its snipers overlook it from their side.
T.test ("dominating a zone: the theater is the zone, the vantage the team's side of the front", function ()
	local setup = Spots.Zone ({ areas = AREAS, zone = { 4, 5, 6 }, team = RED, enemy = BLU, incursion = Incursion (WALKS) })
	T.eq (Ids (setup.theater), "4,5",   "the zone's areas both teams reach")
	T.eq (Ids (setup.vantage), "1,2,5", "where RED gets no later than BLU")
end)

local function Candidate (id, x, mine, theirs, reach)
	return { id = id, center = { x = x, y = 0, z = 0 }, mine = mine, theirs = theirs, reach = reach }
end

T.test ("the zone: an area of the front drawn by how open it is, with the areas about it", function ()
	local radius = Spots.ZONE_RADIUS
	local candidates =
	{
		Candidate (1, 0, 0, 3000, 4000), -- RED's base: open, but no front
		Candidate (2, 3000, 1000, 1000, 2000), -- the front, the most open of it
		Candidate (3, 3000 + radius - 1, 1100, 900, 500), -- beside it
		Candidate (4, 3000 + radius + 1, 1000, 1000, 1500), -- the front, out of reach of 2
		Candidate (5, 6000, 3000, 0, 4000) -- BLU's base
	}
	-- the front's 2, 3 and 4 weigh 2000, 500 and 1500: a draw under a half lands on 2, over 0.9 on 4
	local zone = Spots.Dominate (candidates, 0)
	T.eq (zone.center.x,                                          3000,              "centred on the area drawn")
	T.eq (zone.radius,                                            radius,            "its radius")
	T.eq (table.concat (zone.areas, ","),                         "2,3",             "the areas within it")
	T.eq (Spots.Dominate (candidates, 0.95).center.x,             3000 + radius + 1, "another draw, another area")
	T.eq (Spots.Dominate ({ candidates [1], candidates [5] }, 0), nil,               "no front, no zone")
	T.eq (Spots.Front (candidates [3]),                           true,              "beside the middle: on the front")
	T.eq (Spots.Front (candidates [1]),                           false,             "a base: not")
end)

-- A scripted search: draws come from a queue, each area's point is its own position, and the
-- line is clear unless blocked lists the pair.
local function Search (fields)
	local queue = fields.draws
	local seen = {}
	local set = Spots.New (
		{
			vantage = fields.vantage,
			theater = fields.theater,
			enemy = BLU,
			incursion = Incursion (fields.walks),
			point = function (area) return fields.positions [area] end,
			clear = function (from, to)
				seen [#seen + 1] = { from = from, to = to }
				return not (fields.blocked and fields.blocked [from.x .. ":" .. to.x])
			end
		}
	)
	local function Random (low, high)
		local value = table.remove (queue, 1)
		assert (value and value >= low and value <= high, "a draw out of the script")
		return value
	end
	return set, Random, seen
end

local FAR = Spots.MIN_RANGE + 1

T.test ("a pair far enough apart in a clear line at eye height is a spot, with its advantage", function ()
	local set, Random, seen = Search (
		{
			vantage = { 10 },
			theater = { 20 },
			walks = { [10] = { [BLU] = 3000 }, [20] = { [BLU] = 500 } },
			positions = { [10] = { x = 0, y = 0, z = 0 }, [20] = { x = FAR, y = 0, z = 0 } },
			draws = { 1, 1 }
		}
	)
	set:Sample (1, Random)
	T.eq (set:Size (), 1, "kept")
	local spot = set:Pick (function () return 1 end)
	T.eq (spot.vantageArea, 10,   "vantage area")
	T.eq (spot.theaterArea, 20,   "theater area")
	T.eq (spot.advantage,   2500, "the enemy's walk to it less to the theater")
	T.near (spot.range, FAR, 0.001, "range")
	T.eq (seen [1].from.z, Spots.EYE, "traced from eye height")
	T.eq (seen [1].to.z,   Spots.EYE, "to eye height")
end)

T.test ("a pair too near, or with its line blocked, is no spot", function ()
	local set, Random = Search (
		{
			vantage = { 10 },
			theater = { 20, 30 },
			walks = { [10] = { [BLU] = 3000 }, [20] = { [BLU] = 0 }, [30] = { [BLU] = 0 } },
			positions =
			{
				[10] = { x = 0, y = 0, z = 0 },
				[20] = { x = Spots.MIN_RANGE - 1, y = 0, z = 0 },
				[30] = { x = FAR, y = 0, z = 0 }
			},
			blocked = { ["0:" .. FAR] = true },
			draws = { 1, 1, 1, 2 }
		}
	)
	set:Sample (2, Random)
	T.eq (set:Size (),                         0,   "neither kept")
	T.eq (set:Pick (function () return 1 end), nil, "nothing to pick")
end)

T.test ("a vantage within EPSILON of one kept is not kept again", function ()
	local set, Random = Search (
		{
			vantage = { 10, 11 },
			theater = { 20 },
			walks = { [10] = { [BLU] = 3000 }, [11] = { [BLU] = 4000 }, [20] = { [BLU] = 0 } },
			positions =
			{
				[10] = { x = 0, y = 0, z = 0 },
				[11] = { x = 0, y = Spots.EPSILON - 1, z = 0 },
				[20] = { x = FAR + Spots.EPSILON, y = 0, z = 0 }
			},
			draws = { 1, 1, 2, 1 }
		}
	)
	set:Sample (2, Random)
	T.eq (set:Size (), 1, "one spot")
end)

T.test ("full, a better spot takes the worst one's place and a worse one is let go", function ()
	local vantage, walks, positions, draws = {}, { [999] = { [BLU] = 0 } }, { [999] = { x = 0, y = 0, z = 0 } }, {}
	local count = Spots.MAX_COUNT + 2
	for i = 1, count do
		vantage [i] = i
		positions [i] = { x = FAR, y = i * (Spots.EPSILON + 1), z = 0 }
		draws [#draws + 1], draws [#draws + 2] = i, 1
	end
	-- the first MAX_COUNT at 100 apiece but the first at 50; then a better (500) and a worse (10)
	for i = 1, Spots.MAX_COUNT do walks [i] = { [BLU] = i == 1 and 50 or 100 } end
	walks [Spots.MAX_COUNT + 1] = { [BLU] = 500 }
	walks [Spots.MAX_COUNT + 2] = { [BLU] = 10 }
	local set, Random = Search ({ vantage = vantage, theater = { 999 }, walks = walks, positions = positions,
		draws = draws })
	set:Sample (count, Random)
	T.eq (set:Size (), Spots.MAX_COUNT, "held to MAX_COUNT")
	local kept = {}
	for spot in set:Spots () do kept [spot.vantageArea] = true end
	T.eq (kept [1],                   nil,  "the worst replaced")
	T.eq (kept [Spots.MAX_COUNT + 1], true, "the better kept")
	T.eq (kept [Spots.MAX_COUNT + 2], nil,  "the worse let go")
end)

T.test ("with no vantage or no theater, a search draws nothing", function ()
	local set, Random = Search ({ vantage = {}, theater = { 1 }, walks = {}, positions = {}, draws = {} })
	set:Sample (Spots.SEARCH_COUNT, Random)
	T.eq (set:Size (), 0, "nothing")
end)

T.test ("the tuning is defined", function ()
	T.defined (Spots.MIN_RANGE,       "MIN_RANGE")
	T.defined (Spots.MAX_COUNT,       "MAX_COUNT")
	T.defined (Spots.SEARCH_COUNT,    "SEARCH_COUNT")
	T.defined (Spots.POINT_TOLERANCE, "POINT_TOLERANCE")
	T.defined (Spots.EPSILON,         "EPSILON")
	T.defined (Spots.EYE,             "EYE")
	T.defined (Spots.GOAL_MOVE,       "GOAL_MOVE")
	T.defined (Spots.ZONE_RADIUS,     "ZONE_RADIUS")
	T.defined (Spots.FRONT_SHARE,     "FRONT_SHARE")
end)

T.finish ()
