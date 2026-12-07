-- The props over the nav areas judged (navgenplus.obstacles): an area as plain data (its extent,
-- its corners' heights, the ways out of and into it), its link sides found from them, its floor's
-- plane under a prop, each prop's silhouette taken over that floor and the area's raster judged;
-- and the tracker that keeps which props stand over which areas, and tells only a changed
-- judgement. docs/navgenplus-obstacles-plan.md §3, step 5.
local T = dofile ("tests/harness.lua")
local Obstacles = navgenplus.obstacles
local Obstruction = navgenplus.obstruction

local Link = Obstruction.Link
local GO_NORTH, GO_EAST, GO_SOUTH, GO_WEST = 0, 1, 2, 3
local GO_LADDER_UP, GO_JUMP = 4, 6

local BODY = { half = 16, low = 18, high = 72 }
local STEP = 8
local IDENTITY = { { 1, 0, 0, 0 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0 }, { 0, 0, 0, 1 } }

-- A box from (x0, y0, z0) to (x1, y1, z1) as GetMeshConvexes gives one: 12 triangles.
local function Cuboid (x0, y0, z0, x1, y1, z1)
	local p =
	{
		{ x0, y0, z0 }, { x1, y0, z0 }, { x1, y1, z0 }, { x0, y1, z0 },
		{ x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 }
	}
	local faces =
	{
		{ 1, 3, 2 }, { 1, 4, 3 }, { 5, 6, 7 }, { 5, 7, 8 }, { 1, 2, 6 }, { 1, 6, 5 },
		{ 2, 3, 7 }, { 2, 7, 6 }, { 3, 4, 8 }, { 3, 8, 7 }, { 4, 1, 5 }, { 4, 5, 8 }
	}
	local soup = {}
	for _, face in ipairs (faces) do
		for _, i in ipairs (face) do soup [#soup + 1] = { x = p [i] [1], y = p [i] [2], z = p [i] [3] } end
	end
	return soup
end

-- A prop: one box convex, in the world as given (the identity matrix).
local function Crate (x0, y0, z0, x1, y1, z1)
	return { convexes = { Cuboid (x0, y0, z0, x1, y1, z1) }, matrix = IDENTITY }
end

-- A flat area from (x0, y0) to (x1, y1) at height z, with the ways given.
local function Flat (id, x0, y0, x1, y1, z, ways)
	return
	{
		id   = id,
		lo   = { x = x0, y = y0 },
		hi   = { x = x1, y = y1 },
		z    = { nw = z, ne = z, se = z, sw = z },
		ways = ways or {}
	}
end

-- A corridor 400 long (x) and 80 wide (y), linked to 1 at its west end and to 2 at its east.
local function Corridor ()
	return Flat (7, 0, 0, 400, 80, 0,
		{
			{ to = 1, how = GO_WEST, lo = { x = -100, y = 0 }, hi = { x = 0, y = 80 } },
			{ to = 2, how = GO_EAST, lo = { x = 400, y = 0 }, hi = { x = 500, y = 80 } }
		}
	)
end

local function List (list) return table.concat (list, ",") end

local function Refused (fn)
	local ok = pcall (fn)
	return not ok
end

-- Sides as text: each key's segment or segments, ends rounded.
local function Segment (side)
	return string.format ("%g,%g-%g,%g", side.from.x, side.from.y, side.to.x, side.to.y)
end

T.test ("a floor way's side is the edge the two areas share, on the area's own side", function ()
	local area = Flat (7, 0, 0, 200, 100, 0,
		{
			{ to = 1, how = GO_NORTH, lo = { x = 50, y = -80 }, hi = { x = 300, y = 0 } },
			{ to = 2, how = GO_EAST, lo = { x = 200, y = 20 }, hi = { x = 260, y = 60 } },
			{ to = 3, how = GO_SOUTH, lo = { x = -50, y = 100 }, hi = { x = 120, y = 200 } },
			{ to = 4, how = GO_WEST, lo = { x = -60, y = -10 }, hi = { x = 0, y = 110 } }
		}
	)
	local sides = Obstacles.LinkSides (area)
	T.eq (Segment (sides [Link (1, GO_NORTH)]), "50,0-200,0")
	T.eq (Segment (sides [Link (2, GO_EAST)]),  "200,20-200,60")
	T.eq (Segment (sides [Link (3, GO_SOUTH)]), "0,100-120,100")
	T.eq (Segment (sides [Link (4, GO_WEST)]),  "0,0-0,100")
end)

T.test ("a floor way to an area sharing no edge (a drop) is the edge's point nearest it", function ()
	local area = Flat (7, 0, 0, 200, 100, 0,
		{ { to = 5, how = GO_EAST, lo = { x = 240, y = 150 }, hi = { x = 300, y = 260 } } })
	T.eq (Segment (Obstacles.LinkSides (area) [Link (5, GO_EAST)]), "200,100-200,100")
end)

T.test ("a ladder's or a jump's way is its point, held to the area", function ()
	local area = Flat (7, 0, 0, 200, 100, 0,
		{
			{ to = 8, how = GO_LADDER_UP, at = { x = 30, y = -4 } },
			{ to = 9, how = GO_JUMP, at = { x = 150, y = 50 } }
		}
	)
	local sides = Obstacles.LinkSides (area)
	T.eq (Segment (sides [Link (8, GO_LADDER_UP)]), "30,0-30,0")
	T.eq (Segment (sides [Link (9, GO_JUMP)]),      "150,50-150,50")
end)

T.test ("two ways under one key (a jump there and one back) give the key both sides", function ()
	local area = Flat (7, 0, 0, 400, 80, 0,
		{
			{ to = 9, how = GO_JUMP, at = { x = 20, y = 40 } },
			{ to = 9, how = GO_JUMP, at = { x = 380, y = 40 } }
		}
	)
	local side = Obstacles.LinkSides (area) [Link (9, GO_JUMP)]
	T.eq (#side,              2)
	T.eq (Segment (side [1]), "20,40-20,40")
	T.eq (Segment (side [2]), "380,40-380,40")
	local judged = Obstacles.JudgeArea (area, { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	T.eq (List (judged.links [Link (9, GO_JUMP)]), "1,2", "of both components, not whichever came last")
end)

T.test ("the same way twice (out and in, both ways linked) is one side, not two", function ()
	local area = Flat (7, 0, 0, 200, 100, 0,
		{
			{ to = 2, how = GO_EAST, lo = { x = 200, y = 0 }, hi = { x = 300, y = 100 } },
			{ to = 2, how = GO_EAST, lo = { x = 200, y = 0 }, hi = { x = 300, y = 100 } }
		}
	)
	local side = Obstacles.LinkSides (area) [Link (2, GO_EAST)]
	T.eq (side [1],       nil)
	T.eq (Segment (side), "200,0-200,100")
end)

T.test ("a way not one Source names is refused, naming the area", function ()
	local function Way (way) return function () Obstacles.LinkSides (Flat (7, 0, 0, 10, 10, 0, { way })) end end
	T.eq (Refused (Way ({ to = 2, how = 9, at = { x = 0, y = 0 } })), true)
	T.eq (Refused (Way ({ to = 2, how = GO_EAST })), true, "a floor way needs its neighbour's extent")
	T.eq (Refused (Way ({ to = 2, how = GO_JUMP })), true, "another way its point")
end)

T.test ("the floor is the area's plane under a point, held to its extent", function ()
	local ramp = Flat (3, 0, 0, 200, 100, 0)
	ramp.z = { nw = 0, ne = 64, se = 64, sw = 0 }
	T.near (Obstacles.FloorHeight (ramp, 0, 50),   0,    1e-9)
	T.near (Obstacles.FloorHeight (ramp, 100, 50), 32,   1e-9)
	T.near (Obstacles.FloorHeight (ramp, 180, 50), 57.6, 1e-9)
	T.near (Obstacles.FloorHeight (ramp, 500, 50), 64, 1e-9, "past the extent, its edge's")
end)

T.test ("with no prop every link is of one component", function ()
	local judged = Obstacles.JudgeArea (Corridor (), {}, BODY, STEP)
	T.eq (judged.area,                             7)
	T.eq (judged.components,                       1)
	T.eq (List (judged.links [Link (1, GO_WEST)]), "1")
	T.eq (List (judged.links [Link (2, GO_EAST)]), "1")
end)

T.test ("a crate across a corridor severs it; its west end and east end apart", function ()
	local judged = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	T.eq (judged.components,                       2)
	T.eq (List (judged.links [Link (1, GO_WEST)]), "1")
	T.eq (List (judged.links [Link (2, GO_EAST)]), "2")
	T.eq (judged:ComponentAt (20, 40),             1)
	T.eq (judged:ComponentAt (380, 40),            2)
end)

T.test ("a crate grown by the walker's half-width leaves a gap only where the walker fits", function ()
	-- 40 of the corridor's 80 covered: the walker's centre needs 16 clear of the crate, 24 left
	local narrow = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 40, 40) }, BODY, STEP)
	T.eq (narrow.components,  1)
	T.eq (narrow.width <= 24, true)
	T.eq (narrow.width >= 8,  true)
	local shut = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 62, 40) }, BODY, STEP)
	T.eq (shut.components, 2, "18 left is under the walker's 32")
end)

T.test ("a plank under the step is stepped over; a shelf over the walker is walked under", function ()
	local plank = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 10) }, BODY, STEP)
	T.eq (plank.components, 1)
	local shelf = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 80, 220, 90, 120) }, BODY, STEP)
	T.eq (shelf.components, 1)
end)

T.test ("a prop's floor is the ramp's under it, not the area's middle", function ()
	-- a ramp rising 64 eastward; a plank 10 thick lying at its top (the floor there 59.2): from the
	-- area's middle (32) the plank would stand 27 to 37 over it, in the slab, and sever the ramp
	local ramp = Corridor ()
	ramp.z = { nw = 0, ne = 64, se = 64, sw = 0 }
	local plank = Crate (360, -10, 59.2, 380, 90, 69.2)
	local judged = Obstacles.JudgeArea (ramp, { plank }, BODY, STEP)
	T.eq (judged.components, 1)
	local crate = Crate (360, -10, 59.2, 380, 90, 99.2)
	T.eq (Obstacles.JudgeArea (ramp, { crate }, BODY, STEP).components, 2, "a crate there severs it")
end)

T.test ("on a slope, a walker downhill of a seat meets it from its own lower floor: covered", function ()
	-- the floor falls 0.02 a unit eastward; a seat's flat top at 15.1 is under the step over the
	-- floor beneath every point of it (17.9 at its low edge, x 140), but a walker standing at x 148
	-- (its floor -2.96) reaches 16 back over the seat from 15.04 up: its hull meets the seat there
	local slope = Corridor ()
	slope.z = { nw = 0, ne = -8, se = -8, sw = 0 }
	local seat = Crate (100, -10, -10, 140, 90, 15.1)
	local judged = Obstacles.JudgeArea (slope, { seat }, BODY, STEP)
	T.eq (judged.grid:Get (19, 5),        nil,  "x 148: the walker's hull meets the seat")
	T.eq (judged.grid:Get (21, 5) ~= nil, true, "x 164: past its reach")
end)

T.test ("two props, each leaving a gap, close the corridor together", function ()
	local judged = Obstacles.JudgeArea (Corridor (),
		{ Crate (180, -10, 0, 220, 40, 40), Crate (100, 40, 0, 140, 90, 40) }, BODY, STEP)
	T.eq (judged.components, 1, "apart along it, each gap passable")
	local closed = Obstacles.JudgeArea (Corridor (),
		{ Crate (180, -10, 0, 220, 30, 40), Crate (180, 50, 0, 220, 90, 40) }, BODY, STEP)
	T.eq (closed.components, 2, "side by side, 20 between them")
end)

T.test ("an extent no whole number of steps keeps floor at its far edges: its links there are of it", function ()
	-- 402 by 82 at a step of 8: the last column's and row's cells reach past the extent
	local area = Flat (7, 0, 0, 402, 82, 0,
		{
			{ to = 2, how = GO_EAST, lo = { x = 402, y = 0 }, hi = { x = 500, y = 82 } },
			{ to = 3, how = GO_SOUTH, lo = { x = 0, y = 82 }, hi = { x = 402, y = 200 } },
			{ to = 8, how = GO_LADDER_UP, at = { x = 400, y = 90 } }
		}
	)
	local judged = Obstacles.JudgeArea (area, {}, BODY, STEP)
	T.eq (judged.components,                        1)
	T.eq (List (judged.links [Link (2, GO_EAST)]),  "1")
	T.eq (List (judged.links [Link (3, GO_SOUTH)]), "1")
	T.eq (List (judged.links [Link (8, GO_LADDER_UP)]), "1", "a ladder's foot past the edge, held to it")
end)

T.test ("a sliver narrower than a step still has its floor: a cell at least", function ()
	local sliver = Flat (7, 0, 0, 400, 3, 0,
		{
			{ to = 1, how = GO_WEST, lo = { x = -100, y = 0 }, hi = { x = 0, y = 3 } },
			{ to = 2, how = GO_EAST, lo = { x = 400, y = 0 }, hi = { x = 500, y = 3 } }
		}
	)
	local judged = Obstacles.JudgeArea (sliver, {}, BODY, STEP)
	T.eq (judged.components,                       1)
	T.eq (List (judged.links [Link (1, GO_WEST)]), "1")
end)

T.test ("two judgements are the same when they cover the same cells and route alike", function ()
	local a = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	local again = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	local open = Obstacles.JudgeArea (Corridor (), {}, BODY, STEP)
	T.eq (Obstacles.SameJudgement (a, again), true)
	T.eq (Obstacles.SameJudgement (a, open),  false)
	T.eq (Obstacles.SameJudgement (nil, nil), true)
	T.eq (Obstacles.SameJudgement (a, nil),   false)
	local narrow = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 40, 40) }, BODY, STEP)
	T.eq (Obstacles.SameJudgement (narrow, open), false, "a width changed is a change")
end)

T.test ("a raster changed is a change, though it routes alike: the host places by it", function ()
	-- a unit further east, the silhouette's east edge passes over a column of cell centres (236):
	-- the corridor is severed alike, its links and width as they were, but a cell more is covered
	local a = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	local b = Obstacles.JudgeArea (Corridor (), { Crate (181, -10, 0, 221, 90, 40) }, BODY, STEP)
	T.eq (a.components,                   b.components)
	T.eq (a.width,                        b.width)
	T.eq (Obstacles.SameJudgement (a, b), false)
	T.eq (Obstacles.SameRouting (a, b), true, "routing alike: a host need tell no bot anew")
	T.eq (Obstacles.SameRouting (a, Obstacles.JudgeArea (Corridor (), {}, BODY, STEP)), false)
end)

T.test ("wholly covered: no free floor at all, not merely every link covered", function ()
	local covered = Obstacles.JudgeArea (Corridor (), { Crate (-20, -20, 0, 420, 100, 40) }, BODY, STEP)
	T.eq (Obstacles.WhollyCovered (covered), true)
	local plugs = { Crate (-20, -10, 0, 20, 90, 40), Crate (380, -10, 0, 420, 90, 40) }
	local ends = Obstacles.JudgeArea (Corridor (), plugs, BODY, STEP)
	T.eq (List (ends.links [Link (1, GO_WEST)]), "")
	T.eq (List (ends.links [Link (2, GO_EAST)]), "")
	T.eq (Obstacles.WhollyCovered (ends), false, "its middle is floor a route may end on")
	local severed = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	T.eq (Obstacles.WhollyCovered (severed), false)
end)

-- The tracker.

T.test ("a prop settling over areas marks each to be judged", function ()
	local tracker = Obstacles.New ()
	T.eq (List (tracker:SettleProp (40, Crate (0, 0, 0, 10, 10, 10), { 7, 3 })), "3,7")
	T.eq (#tracker:PropsOver (7),                                                1)
	T.eq (#tracker:PropsOver (3),                                                1)
	T.eq (#tracker:PropsOver (9),                                                0)
	T.eq (tracker:TrackedProp (40) ~= nil,                                       true)
end)

T.test ("a prop settling again elsewhere marks the areas it left and those it came to", function ()
	local tracker = Obstacles.New ()
	tracker:SettleProp (40, Crate (0, 0, 0, 10, 10, 10), { 7, 3 })
	T.eq (List (tracker:SettleProp (40, Crate (50, 0, 0, 60, 10, 10), { 3, 5 })), "3,5,7")
	T.eq (#tracker:PropsOver (7),                                                 0)
	T.eq (#tracker:PropsOver (5),                                                 1)
end)

T.test ("a prop lifted marks its areas; a prop not held is nothing", function ()
	local tracker = Obstacles.New ()
	tracker:SettleProp (40, Crate (0, 0, 0, 10, 10, 10), { 7 })
	tracker:SettleProp (41, Crate (0, 0, 0, 10, 10, 10), { 7 })
	T.eq (List (tracker:LiftProp (40)), "7")
	T.eq (#tracker:PropsOver (7), 1, "the other still over it")
	T.eq (tracker:TrackedProp (40),     nil)
	T.eq (List (tracker:LiftProp (40)), "")
end)

T.test ("over an area, its props in the order of their keys", function ()
	local tracker = Obstacles.New ()
	local a, b = Crate (0, 0, 0, 10, 10, 10), Crate (5, 0, 0, 10, 10, 10)
	tracker:SettleProp (50, b, { 7 })
	tracker:SettleProp (12, a, { 7 })
	local over = tracker:PropsOver (7)
	T.eq (over [1], a)
	T.eq (over [2], b)
end)

T.test ("a judgement recorded is told once: the same again is no change, none clears it", function ()
	local tracker = Obstacles.New ()
	local severed = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	local again = Obstacles.JudgeArea (Corridor (), { Crate (180, -10, 0, 220, 90, 40) }, BODY, STEP)
	T.eq (tracker:RecordJudgement (7, severed), true)
	T.eq (tracker:RecordJudgement (7, again),   false)
	T.eq (tracker:JudgementOf (7), severed, "the first kept while nothing changed")
	T.eq (List (tracker:JudgedAreas ()), "7")
	local moved = Obstacles.JudgeArea (Corridor (), { Crate (182, -10, 0, 222, 90, 40) }, BODY, STEP)
	T.eq (tracker:RecordJudgement (7, moved), true,  "routing alike, but over other cells")
	T.eq (tracker:JudgementOf (7),            moved, "kept, so the host and NavGen+ place by the cells it covers")
	T.eq (tracker:RecordJudgement (7, nil), true)
	T.eq (tracker:RecordJudgement (7, nil), false)
	T.eq (List (tracker:JudgedAreas ()),    "")
end)

T.test ("the tracker forgets everything at once (a map cleaned up, a mesh replaced)", function ()
	local tracker = Obstacles.New ()
	tracker:SettleProp (40, Crate (0, 0, 0, 10, 10, 10), { 7 })
	tracker:RecordJudgement (7, Obstacles.JudgeArea (Corridor (), {}, BODY, STEP))
	T.eq (List (tracker:Clear ()), "7", "the areas judged, to be told cleared")
	T.eq (#tracker:PropsOver (7),        0)
	T.eq (List (tracker:JudgedAreas ()), "")
end)

T.finish ()
