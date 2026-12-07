-- An area's free floor judged (navgenplus.obstruction): the cells a walker's centre may stand on,
-- once a prop's inflated silhouette is taken out of them, split into components; each link of
-- the area mapped to the components its side touches; the narrowest passage between two joined
-- links; a position's component, and the nearest one to a position in a covered cell.
-- docs/navgenplus-obstacles-plan.md §3.
local T = dofile ("tests/harness.lua")
local Cells = navgenplus.cells
local Obstruction = navgenplus.obstruction

local STEP = 10

-- Links by their neighbour and how they are crossed (Source's NavTraverseType: 0 to 3 an edge's
-- direction, 4 a ladder up, 6 a jump), as the host names them.
local Link                     = Obstruction.Link
local NORTH, EAST, SOUTH, WEST = Link (1, 0), Link (2, 1), Link (3, 2), Link (4, 3)
local DOOR, ALONG, DROP        = Link (5, 3), Link (6, 2), Link (7, 6)
local NORTH_WEST, NORTH_EAST   = Link (8, 0), Link (9, 0)
local EDGE_12, LADDER_12       = Link (12, 3), Link (12, 4)

-- An area of cols by rows cells STEP wide at the origin, floor everywhere.
local function Open (cols, rows)
	return Cells.New ({ x = 0, y = 0 }, cols, rows, STEP, function () return 0 end)
end

-- A square-cornered box on the ground, as the silhouette's polygons come.
local function Box (x0, y0, x1, y1)
	return { { x = x0, y = y0 }, { x = x1, y = y0 }, { x = x1, y = y1 }, { x = x0, y = y1 } }
end

-- A link's side: a segment in the area, or a point (a drop, a jump, a ladder's foot).
local function Side (x0, y0, x1, y1)
	return { from = { x = x0, y = y0 }, to = { x = x1 or x0, y = y1 or y0 } }
end

-- A list as text, to compare in one line.
local function List (list) return table.concat (list, ",") end

local function Refused (fn)
	local ok = pcall (fn)
	return not ok
end

-- A corridor 400 long and 80 wide, its two ends linked.
local function Corridor (polygons)
	local free = Obstruction.CoverCells (Open (40, 8), polygons)
	return Obstruction.JudgeFloor (7, free, { [WEST] = Side (0, 0, 0, 80), [EAST] = Side (400, 0, 400, 80) })
end

T.test ("with no prop every link is of one component, as wide as the area", function ()
	local judged = Obstruction.JudgeFloor (
		3,
		Open (40, 40),
		{
			[NORTH] = Side (0, 0, 400, 0),
			[SOUTH] = Side (0, 400, 400, 400),
			[WEST]  = Side (0, 0, 0, 400),
			[EAST]  = Side (400, 0, 400, 400)
		}
	)
	T.eq (judged.area,                 3)
	T.eq (judged.components,           1)
	T.eq (List (judged.links [NORTH]), "1")
	T.eq (List (judged.links [SOUTH]), "1")
	T.eq (List (judged.links [WEST]),  "1")
	T.eq (List (judged.links [EAST]),  "1")
	T.eq (judged.width,                400)
end)

T.test ("a crate in a corner leaves the links on the far sides joined", function ()
	local free = Obstruction.CoverCells (Open (40, 40), { Box (-6, -6, 66, 66) })
	local sides = { [EAST] = Side (400, 0, 400, 400), [SOUTH] = Side (0, 400, 400, 400) }
	local judged = Obstruction.JudgeFloor (3, free, sides)
	T.eq (judged.components,           1)
	T.eq (List (judged.links [EAST]),  "1")
	T.eq (List (judged.links [SOUTH]), "1")
	T.eq (judged.width, 400, "the links meet in the corner cell, the area's width across")
end)

T.test ("a crate across a corridor's middle severs it: each end its own component", function ()
	local judged = Corridor ({ Box (180, -10, 220, 90) })
	T.eq (judged.components, 2)
	T.eq (List (judged.links [WEST]), "1", "components are numbered column by column")
	T.eq (List (judged.links [EAST]),   "2")
	T.eq (judged:ComponentAt (50, 40),  1)
	T.eq (judged:ComponentAt (350, 40), 2)
end)

T.test ("a gap one cell wide keeps the corridor whole, its width the cell's", function ()
	-- rows 1 to 3 (y 0 to 30) and 5 to 8 (y 40 to 80) covered between x 180 and 220
	local judged = Corridor ({ Box (180, -10, 220, 30), Box (180, 40, 220, 90) })
	T.eq (judged.components,          1)
	T.eq (List (judged.links [WEST]), "1")
	T.eq (List (judged.links [EAST]), "1")
	T.eq (judged.width,               STEP)
end)

T.test ("the width is the narrowest passage between joined links, not the widest", function ()
	-- a gap of three rows (y 30 to 60), its cells' clearance a cell and a half at the middle
	local judged = Corridor ({ Box (180, -10, 220, 30), Box (180, 60, 220, 90) })
	T.eq (judged.components, 1)
	T.eq (judged.width,      3 * STEP)
end)

T.test ("a gap's width is its cells counted across, odd or even, between props", function ()
	for _, rows in ipairs ({ 1, 2, 3, 4 }) do
		local judged = Corridor ({ Box (180, -10, 220, 20), Box (180, 20 + rows * STEP, 220, 90) })
		T.eq (judged.width, rows * STEP, rows .. " rows open")
	end
end)

T.test ("the area's edge bounds a gap as a prop does", function ()
	for _, rows in ipairs ({ 1, 2, 3, 4 }) do
		local judged = Corridor ({ Box (180, rows * STEP, 220, 90) })
		T.eq (judged.width, rows * STEP, rows .. " rows open beside the edge")
	end
end)

T.test ("a gap is measured across, along the row or the column, the shorter", function ()
	-- the corridor turned: 80 wide, 400 long, the gap two columns
	local free = Obstruction.CoverCells (Open (8, 40), { Box (-10, 180, 20, 220), Box (40, 180, 90, 220) })
	local judged = Obstruction.JudgeFloor (7, free, { [NORTH] = Side (0, 0, 80, 0), [SOUTH] = Side (0, 400, 80, 400) })
	T.eq (judged.width, 2 * STEP)
end)

T.test ("a neck between two props' corners, offset, is read across the corners", function ()
	-- the corners at (200, 40) and (210, 40): a neck of 10, across the corridor's two halves
	local level = Corridor ({ Box (-10, -10, 200, 40), Box (210, 40, 410, 90) })
	T.eq (level.components, 1)
	T.eq (level.width, 2 * STEP, "10 read 20")
	-- the corners at (200, 40) and (210, 50): a neck of 14, diagonal
	local diagonal = Corridor ({ Box (-10, -10, 200, 40), Box (210, 50, 410, 90) })
	T.eq (diagonal.components, 1)
	T.eq (diagonal.width, 2 * STEP, "14 read 20")
end)

T.test ("a neck between two boxes, drawn at random, is read within two steps of it", function ()
	-- a box up from the corridor's floor to (a, h), and one down from its top from (b, k); the
	-- neck the shortest of the corners' distance and the straight gaps beside each box
	local seed = 12345
	local function Random ()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local judged, worst = 0, 0
	for _ = 1, 300 do
		local a, h = 100 + 150 * Random (), 5 + 70 * Random ()
		local b, k = a + 1 + 60 * Random (), 5 + 70 * Random ()
		local corridor = Corridor ({ Box (-10, -10, a, h), Box (b, k, 410, 90) })
		local west, east = corridor.links [WEST], corridor.links [EAST]
		if corridor.components == 1 and #west > 0 and #east > 0 then
			local dx, dy = b - a, math.max (0, k - h)
			local neck = math.min (math.sqrt (dx * dx + dy * dy), 80 - h, k)
			worst = math.max (worst, math.abs (corridor.width - neck))
			judged = judged + 1
		end
	end
	T.eq (judged > 250,      true, "most draws leave the corridor whole")
	T.eq (worst <= 2 * STEP, true, "the worst read " .. worst .. " off")
end)

T.test ("a plugged doorway in a three-link area leaves that link in no component", function ()
	local free = Obstruction.CoverCells (Open (40, 40), { Box (-20, 140, 30, 260) })
	local judged = Obstruction.JudgeFloor (
		3,
		free,
		{ [DOOR] = Side (0, 150, 0, 250), [EAST] = Side (400, 0, 400, 400), [SOUTH] = Side (0, 400, 400, 400) }
	)
	T.eq (judged.components,           1)
	T.eq (List (judged.links [DOOR]),  "")
	T.eq (List (judged.links [EAST]),  "1")
	T.eq (List (judged.links [SOUTH]), "1")
end)

T.test ("a crate 20 inside a one-link room's doorway parts the doorway from the room", function ()
	local free = Obstruction.CoverCells (Open (20, 20), { Box (20, -10, 60, 210) })
	local judged = Obstruction.JudgeFloor (3, free, { [DOOR] = Side (0, 80, 0, 120) })
	T.eq (judged.components,          2)
	T.eq (List (judged.links [DOOR]), "1")
	T.eq (judged:ComponentAt (150, 100), 2, "the room's far side")
end)

T.test ("an area merged from three, a prop parting two links from two: two components of two", function ()
	local free = Obstruction.CoverCells (Open (60, 20), { Box (280, -10, 320, 210) })
	local judged = Obstruction.JudgeFloor (
		3,
		free,
		{
			[NORTH_WEST] = Side (0, 0, 100, 0),
			[WEST]       = Side (0, 0, 0, 200),
			[NORTH_EAST] = Side (500, 0, 600, 0),
			[EAST]       = Side (600, 0, 600, 200)
		}
	)
	T.eq (judged.components,                2)
	T.eq (List (judged.links [NORTH_WEST]), "1")
	T.eq (List (judged.links [WEST]),       "1")
	T.eq (List (judged.links [NORTH_EAST]), "2")
	T.eq (List (judged.links [EAST]),       "2")
end)

T.test ("two props each leaving a gap close it together", function ()
	local a, b = Box (180, -10, 220, 50), Box (200, 40, 240, 90)
	T.eq (Corridor ({ a }).components, 1, "the first alone leaves its top open")
	T.eq (Corridor ({ b }).components, 1, "the second alone leaves its bottom open")
	T.eq (Corridor ({ a, b }).components, 2)
end)

T.test ("a polygon wholly outside the area covers nothing", function ()
	local judged = Corridor ({ Box (1000, 1000, 1100, 1100) })
	T.eq (judged.components, 1)
	T.eq (judged.width, 80, "the corridor's own")
end)

T.test ("a cell whose centre lies on a polygon's edge is free: the walker only touches it", function ()
	-- the box's top edge at y 35 runs through row 4's centres
	local judged = Corridor ({ Box (180, -10, 220, 35), Box (180, 45, 220, 90) })
	T.eq (judged.components, 1)
end)

T.test ("a position in a covered cell has no component; the nearest is the nearest free cell's", function ()
	local judged = Corridor ({ Box (180, -10, 220, 90) })
	T.eq (judged:ComponentAt (184, 40), nil)
	T.eq (judged:NearestComponent (184, 40), 1, "a cell from the west side, four from the east")
	T.eq (judged:NearestComponent (216, 40), 2)
	T.eq (judged:NearestComponent (50, 40), 1, "a free cell is its own nearest")
end)

T.test ("of two free cells as near, the nearest is the first column by column", function ()
	-- a crate over columns 19 to 21: column 20 is two from 18 and two from 22
	local judged = Corridor ({ Box (180, -10, 210, 90) })
	T.eq (judged:ComponentAt (195, 40),      nil)
	T.eq (judged:NearestComponent (195, 40), 1)
end)

T.test ("a position off the area is taken to its nearest edge cell", function ()
	local judged = Corridor ({ Box (180, -10, 220, 90) })
	T.eq (judged:ComponentAt (-5, 40),  1)
	T.eq (judged:ComponentAt (405, 40), 2)
end)

T.test ("a wholly covered area has no component, and no position a nearest one", function ()
	local judged = Corridor ({ Box (-10, -10, 410, 90) })
	T.eq (judged.components,                0)
	T.eq (List (judged.links [WEST]),       "")
	T.eq (List (judged.links [EAST]),       "")
	T.eq (judged:ComponentAt (50, 40),      nil)
	T.eq (judged:NearestComponent (50, 40), nil)
	T.eq (judged.width, math.huge, "no passage between links to narrow")
end)

T.test ("a link whose side touches two components is of both", function ()
	local free = Obstruction.CoverCells (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.JudgeFloor (7, free, { [ALONG] = Side (0, 80, 400, 80) })
	T.eq (List (judged.links [ALONG]), "1,2")
end)

T.test ("two links between the same two areas, an edge and a ladder, are judged apart", function ()
	local free = Obstruction.CoverCells (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.JudgeFloor (7, free, { [EDGE_12] = Side (0, 0, 0, 80), [LADDER_12] = Side (350, 40) })
	T.eq (List (judged.links [EDGE_12]),   "1")
	T.eq (List (judged.links [LADDER_12]), "2")
end)

T.test ("a link with two sides (a jump each way: Link reverses a jump to itself) is of both", function ()
	-- a jump from 12 lands at the west end, one back to 12 leaves from the east: one key, two sides
	local JUMP_12 = Link (12, 6)
	local free = Obstruction.CoverCells (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.JudgeFloor (7, free, { [JUMP_12] = { Side (20, 40), Side (380, 40) } })
	T.eq (List (judged.links [JUMP_12]), "1,2")
	T.eq (Refused (function () Obstruction.JudgeFloor (7, free, { [JUMP_12] = { Side (20, 40), {} } }) end), true,
		"a side of the list without from or to is refused")
end)

T.test ("a link's side past the area is taken to the edge cells nearest it", function ()
	local free = Obstruction.CoverCells (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.JudgeFloor (7, free, { [DROP] = Side (450, 40) })
	T.eq (List (judged.links [DROP]), "2")
end)

T.test ("a link with no side is refused, naming it", function ()
	local sideless = { [Obstruction.Link (5, 4)] = { from = { x = 0, y = 0 } } }
	local ok, err = pcall (Obstruction.JudgeFloor, 7, Open (4, 4), sideless)
	T.eq (ok,                                                                false)
	T.eq (tostring (err):find ("to neighbour 5, crossed 4", 1, true) ~= nil, true)
end)

T.test ("covering keeps the floor's heights and leaves the grid it was given as it was", function ()
	local open = Cells.New ({ x = 0, y = 0 }, 4, 1, STEP, function (_, _, c) return c end)
	local free = Obstruction.CoverCells (open, { Box (10, -10, 30, 20) })
	T.eq (free:Get (1, 1), 1)
	T.eq (free:Get (2, 1), nil)
	T.eq (free:Get (3, 1), nil)
	T.eq (free:Get (4, 1), 4)
	T.eq (open:Count (),   4)
end)

T.test ("a polygon covers alike either way round", function ()
	local anticlockwise = Box (180, -10, 220, 90)
	local clockwise = { anticlockwise [4], anticlockwise [3], anticlockwise [2], anticlockwise [1] }
	T.eq (Corridor ({ anticlockwise }).components, 2)
	T.eq (Corridor ({ clockwise }).components,     2)
end)

T.test ("a polygon with a vertex repeated covers what it would without", function ()
	local repeated =
	{
		{ x = 180, y = -10 }, { x = 220, y = -10 }, { x = 220, y = -10 }, { x = 220, y = 90 }, { x = 180, y = 90 },
		{ x = 180, y = -10 }
	}
	T.eq (Corridor ({ repeated }).components, 2)
end)

T.test ("a polygon of one point repeated covers nothing", function ()
	local point = { x = 200, y = 40 }
	T.eq (Corridor ({ { point, point, point } }).components, 1)
end)

T.test ("a link is a whole number from its neighbour and how it is crossed, each one its own", function ()
	T.eq (type (Link (12, 3)),          "number")
	T.eq (Link (12, 3) ~= Link (12, 4), true)
	T.eq (Link (12, 3) ~= Link (13, 3), true)
	T.eq (Refused (function () Link (12, 9) end), true, "no traverse type 9")
	T.eq (Refused (function () Link (12, -1) end),  true)
	T.eq (Refused (function () Link (1.5, 0) end),  true)
	T.eq (Refused (function () Link ("12", 0) end), true)
end)

T.test ("a link is keyed as the searches read it: Link is wetsands.navsearch's", function ()
	T.eq (Obstruction.Link,           wetsands.navsearch.Link)
	T.eq (Obstruction.TRAVERSE_TYPES, wetsands.navsearch.TRAVERSE_TYPES)
end)

T.test ("a link not made by Link is refused", function ()
	T.eq (Refused (function () Obstruction.JudgeFloor (7, Open (4, 4), { west = Side (0, 0, 0, 40) }) end), true)
end)

T.test ("a polygon of fewer than three points covers nothing", function ()
	local free = Obstruction.CoverCells (Open (4, 4), { { { x = 0, y = 0 }, { x = 40, y = 40 } } })
	T.eq (free:Count (), 16)
end)

T.test ("parts are plain data: links by area, copied, no function or metatable in them", function ()
	local severed = Corridor ({ Box (180, -10, 220, 90) })
	local free = Obstruction.CoverCells (Open (20, 20), {})
	local open = Obstruction.JudgeFloor (9, free, { [DOOR] = Side (0, 80, 0, 120) })
	local parts = Obstruction.ToldParts ({ severed, open })
	T.eq (List (parts [7].links [WEST]), "1")
	T.eq (List (parts [7].links [EAST]), "2")
	T.eq (List (parts [9].links [DOOR]), "1")
	local function Plain (value)
		if type (value) == "function" then return false end
		if type (value) ~= "table" then return true end
		if getmetatable (value) ~= nil then return false end
		for key, inner in pairs (value) do
			if not Plain (key) or not Plain (inner) then return false end
		end
		return true
	end
	T.eq (Plain (parts), true)
	parts [7].links [WEST] [1] = 99
	T.eq (List (severed.links [WEST]), "1", "the judgement is not the parts' to change")
end)

T.test ("parts refuse two judgements of one area", function ()
	local judged = Corridor ({})
	T.eq (Refused (function () Obstruction.ToldParts ({ judged, judged }) end), true)
end)

T.finish ()
