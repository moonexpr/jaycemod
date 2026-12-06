-- An area's free floor judged (navgenplus.obstruction): the cells a walker's centre may stand on,
-- once a prop's inflated silhouette is taken out of them, split into components; each link of
-- the area mapped to the components its side touches; the narrowest passage between two joined
-- links; a position's component, and the nearest one to a position in a covered cell.
-- docs/navgenplus-obstacles-plan.md §3.
local T = dofile ("tests/harness.lua")
local Cells = navgenplus.cells
local Obstruction = navgenplus.obstruction

local STEP = 10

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
	local free = Obstruction.Cover (Open (40, 8), polygons)
	return Obstruction.Judge (7, free, { west = Side (0, 0, 0, 80), east = Side (400, 0, 400, 80) })
end

T.test ("with no prop every link is of one component, and nothing narrows", function ()
	local judged = Obstruction.Judge (
		3,
		Open (40, 40),
		{
			north = Side (0, 0, 400, 0),
			south = Side (0, 400, 400, 400),
			west  = Side (0, 0, 0, 400),
			east  = Side (400, 0, 400, 400)
		}
	)
	T.eq (judged.area,               3)
	T.eq (judged.components,         1)
	T.eq (List (judged.links.north), "1")
	T.eq (List (judged.links.south), "1")
	T.eq (List (judged.links.west),  "1")
	T.eq (List (judged.links.east),  "1")
	T.eq (judged.width,              math.huge)
end)

T.test ("a crate in a corner leaves the links on the far sides joined", function ()
	local free = Obstruction.Cover (Open (40, 40), { Box (-6, -6, 66, 66) })
	local judged = Obstruction.Judge (3, free, { east = Side (400, 0, 400, 400), south = Side (0, 400, 400, 400) })
	T.eq (judged.components,         1)
	T.eq (List (judged.links.east),  "1")
	T.eq (List (judged.links.south), "1")
	T.eq (judged.width < math.huge, true, "the crate narrows the floor, if no passage between them")
end)

T.test ("a crate across a corridor's middle severs it: each end its own component", function ()
	local judged = Corridor ({ Box (180, -10, 220, 90) })
	T.eq (judged.components, 2)
	T.eq (List (judged.links.west), "1", "components are numbered column by column")
	T.eq (List (judged.links.east), "2")
	T.eq (judged:At (50, 40),       1)
	T.eq (judged:At (350, 40),      2)
end)

T.test ("a gap one cell wide keeps the corridor whole, its width the cell's", function ()
	-- rows 1 to 3 (y 0 to 30) and 5 to 8 (y 40 to 80) covered between x 180 and 220
	local judged = Corridor ({ Box (180, -10, 220, 30), Box (180, 40, 220, 90) })
	T.eq (judged.components,        1)
	T.eq (List (judged.links.west), "1")
	T.eq (List (judged.links.east), "1")
	T.eq (judged.width,             STEP)
end)

T.test ("the width is the narrowest passage between joined links, not the widest", function ()
	-- a gap of three rows (y 30 to 60), its cells' clearance a cell and a half at the middle
	local judged = Corridor ({ Box (180, -10, 220, 30), Box (180, 60, 220, 90) })
	T.eq (judged.components, 1)
	T.eq (judged.width,      3 * STEP)
end)

T.test ("a plugged doorway in a three-link area leaves that link in no component", function ()
	local free = Obstruction.Cover (Open (40, 40), { Box (-20, 140, 30, 260) })
	local judged = Obstruction.Judge (
		3,
		free,
		{ door = Side (0, 150, 0, 250), east = Side (400, 0, 400, 400), south = Side (0, 400, 400, 400) }
	)
	T.eq (judged.components,         1)
	T.eq (List (judged.links.door),  "")
	T.eq (List (judged.links.east),  "1")
	T.eq (List (judged.links.south), "1")
end)

T.test ("a crate 20 inside a one-link room's doorway parts the doorway from the room", function ()
	local free = Obstruction.Cover (Open (20, 20), { Box (20, -10, 60, 210) })
	local judged = Obstruction.Judge (3, free, { door = Side (0, 80, 0, 120) })
	T.eq (judged.components,        2)
	T.eq (List (judged.links.door), "1")
	T.eq (judged:At (150, 100), 2, "the room's far side")
end)

T.test ("an area merged from three, a prop parting two links from two: two components of two", function ()
	local free = Obstruction.Cover (Open (60, 20), { Box (280, -10, 320, 210) })
	local judged = Obstruction.Judge (
		3,
		free,
		{
			northWest = Side (0, 0, 100, 0),
			west      = Side (0, 0, 0, 200),
			northEast = Side (500, 0, 600, 0),
			east      = Side (600, 0, 600, 200)
		}
	)
	T.eq (judged.components,             2)
	T.eq (List (judged.links.northWest), "1")
	T.eq (List (judged.links.west),      "1")
	T.eq (List (judged.links.northEast), "2")
	T.eq (List (judged.links.east),      "2")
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
	T.eq (judged.width,      math.huge)
end)

T.test ("a cell whose centre lies on a polygon's edge is free: the walker only touches it", function ()
	-- the box's top edge at y 35 runs through row 4's centres
	local judged = Corridor ({ Box (180, -10, 220, 35), Box (180, 45, 220, 90) })
	T.eq (judged.components, 1)
end)

T.test ("a position in a covered cell has no component; the nearest is the nearest free cell's", function ()
	local judged = Corridor ({ Box (180, -10, 220, 90) })
	T.eq (judged:At (184, 40), nil)
	T.eq (judged:Nearest (184, 40), 1, "a cell from the west side, four from the east")
	T.eq (judged:Nearest (216, 40), 2)
	T.eq (judged:Nearest (50, 40), 1, "a free cell is its own nearest")
end)

T.test ("a position off the area is taken to its nearest edge cell", function ()
	local judged = Corridor ({ Box (180, -10, 220, 90) })
	T.eq (judged:At (-5, 40),  1)
	T.eq (judged:At (405, 40), 2)
end)

T.test ("a wholly covered area has no component, and no position a nearest one", function ()
	local judged = Corridor ({ Box (-10, -10, 410, 90) })
	T.eq (judged.components,        0)
	T.eq (List (judged.links.west), "")
	T.eq (List (judged.links.east), "")
	T.eq (judged:At (50, 40),       nil)
	T.eq (judged:Nearest (50, 40),  nil)
	T.eq (judged.width, math.huge, "no passage between links to narrow")
end)

T.test ("a link whose side touches two components is of both", function ()
	local free = Obstruction.Cover (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.Judge (7, free, { along = Side (0, 80, 400, 80) })
	T.eq (List (judged.links.along), "1,2")
end)

T.test ("two links between the same two areas, an edge and a ladder, are judged apart", function ()
	local free = Obstruction.Cover (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.Judge (7, free, { ["12:edge"] = Side (0, 0, 0, 80), ["12:ladder"] = Side (350, 40) })
	T.eq (List (judged.links ["12:edge"]),   "1")
	T.eq (List (judged.links ["12:ladder"]), "2")
end)

T.test ("a link's side past the area is taken to the edge cells nearest it", function ()
	local free = Obstruction.Cover (Open (40, 8), { Box (180, -10, 220, 90) })
	local judged = Obstruction.Judge (7, free, { drop = Side (450, 40) })
	T.eq (List (judged.links.drop), "2")
end)

T.test ("a link with no side is refused, naming it", function ()
	local ok, err = pcall (Obstruction.Judge, 7, Open (4, 4), { stairs = { from = { x = 0, y = 0 } } })
	T.eq (ok,                                             false)
	T.eq (tostring (err):find ("stairs", 1, true) ~= nil, true)
end)

T.test ("covering keeps the floor's heights and leaves the grid it was given as it was", function ()
	local open = Cells.New ({ x = 0, y = 0 }, 4, 1, STEP, function (_, _, c) return c end)
	local free = Obstruction.Cover (open, { Box (10, -10, 30, 20) })
	T.eq (free:Get (1, 1), 1)
	T.eq (free:Get (2, 1), nil)
	T.eq (free:Get (3, 1), nil)
	T.eq (free:Get (4, 1), 4)
	T.eq (open:Count (),   4)
end)

T.test ("a polygon of fewer than three points covers nothing", function ()
	local free = Obstruction.Cover (Open (4, 4), { { { x = 0, y = 0 }, { x = 40, y = 40 } } })
	T.eq (free:Count (), 16)
end)

T.test ("parts are plain data: links by area, copied, no function or metatable in them", function ()
	local severed = Corridor ({ Box (180, -10, 220, 90) })
	local free = Obstruction.Cover (Open (20, 20), {})
	local open = Obstruction.Judge (9, free, { door = Side (0, 80, 0, 120) })
	local parts = Obstruction.Parts ({ severed, open })
	T.eq (List (parts [7].links.west), "1")
	T.eq (List (parts [7].links.east), "2")
	T.eq (List (parts [9].links.door), "1")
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
	parts [7].links.west [1] = 99
	T.eq (List (severed.links.west), "1", "the judgement is not the parts' to change")
end)

T.test ("parts refuse two judgements of one area", function ()
	local judged = Corridor ({})
	T.eq (Refused (function () Obstruction.Parts ({ judged, judged }) end), true)
end)

T.finish ()
