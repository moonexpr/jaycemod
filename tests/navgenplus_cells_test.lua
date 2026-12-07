-- Grids of floor cells (navgenplus.cells): a box sampled at each cell's centre, a cell holding
-- the floor's height there or nothing; flooded from starting cells; cut into the largest
-- rectangles, each on the plane its floor fits, split while a cell strays from it. holes' fills
-- are cut by it, and an obstacle's silhouette is judged on it.
local T = dofile ("tests/harness.lua")
local Cells = navgenplus.cells

-- A grid at the origin, each cell's height from rows of text: "." is empty, a digit its height,
-- rows top (r = 1) down and columns left (c = 1) right.
local function Grid (lines, step)
	step = step or 10
	return Cells.New ({ x = 0, y = 0 }, #lines [1], #lines, step, function (_, _, c, r)
		local ch = lines [r]:sub (c, c)
		return ch ~= "." and tonumber (ch) or nil
	end)
end

-- The grid back as rows of text.
local function Lines (grid)
	local lines = {}
	for r = 1, grid.rows do
		local row = {}
		for c = 1, grid.cols do
			local h = grid:Get (c, r)
			row [c] = h and tostring (h) or "."
		end
		lines [r] = table.concat (row)
	end
	return table.concat (lines, "/")
end

local function Refused (fn)
	local ok = pcall (fn)
	return not ok
end

T.test ("each cell is sampled at its centre, and holds what the sample gives", function ()
	local at = {}
	local grid = Cells.New ({ x = 100, y = 200 }, 3, 2, 10, function (x, y, c, r)
		at [#at + 1] = string.format ("%d,%d:%d,%d", c, r, x, y)
		if c == 2 and r == 1 then return nil end
		return c + r
	end)
	T.eq (table.concat (at, " "), "1,1:105,205 1,2:105,215 2,1:115,205 2,2:115,215 3,1:125,205 3,2:125,215")
	T.eq (grid:Get (1, 1),        2)
	T.eq (grid:Get (2, 1), nil, "the sample gave nothing")
	T.eq (grid:Get (3, 2), 5)
	T.eq (grid.cols,       3)
	T.eq (grid.rows,       2)
	T.eq (grid.step,       10)
end)

T.test ("a cell outside the grid holds nothing", function ()
	local grid = Grid ({ "00", "00" })
	T.eq (grid:Get (0, 1), nil)
	T.eq (grid:Get (3, 1), nil)
	T.eq (grid:Get (1, 3), nil)
end)

T.test ("a cell's centre is in the world", function ()
	local grid = Cells.New ({ x = -40, y = 8 }, 2, 2, 8, function () return 0 end)
	local x, y = grid:CellCentre (2, 1)
	T.eq (x, -28)
	T.eq (y, 12)
end)

T.test ("a grid with no columns or no rows is refused", function ()
	local sample = function () return 0 end
	T.eq (Refused (function () Cells.New ({ x = 0, y = 0 }, 0, 3, 10, sample) end), true, "no columns")
	T.eq (Refused (function () Cells.New ({ x = 0, y = 0 }, 3, 0, 10, sample) end), true, "no rows")
	T.eq (Refused (function () Cells.New ({ x = 0, y = 0 }, 3, 3, 0, sample) end),  true, "no step")
end)

T.test ("a grid of one cell", function ()
	local grid = Grid ({ "4" })
	T.eq (grid:Count (), 1)
	local rects = grid:CoverRectangles (4)
	T.eq (#rects,              1)
	T.eq (rects [1].lo.x,      0)
	T.eq (rects [1].hi.x,      10)
	T.eq (rects [1].hi.y,      10)
	T.eq (rects [1].at (5, 5), 4)
end)

T.test ("the cells, column by column, and how many", function ()
	local grid = Grid ({ "1.", "23" })
	local seen = {}
	for c, r, h in grid:Each () do seen [#seen + 1] = c .. r .. "=" .. h end
	T.eq (table.concat (seen, " "), "11=1 12=2 22=3")
	T.eq (grid:Count (),            3)
end)

T.test ("a flood reaches the cells joined side to side, never corner to corner", function ()
	local grid = Grid ({ "00.0", "0..0", "..00", ".0.." })
	local flooded = grid:FloodFrom ({ { 1, 1 } })
	T.eq (Lines (flooded), "00../0.../..../....")
	T.eq (Lines (grid), "00.0/0..0/..00/.0..", "the grid flooded is unchanged")
end)

T.test ("a flood from several starts reaches what any of them does", function ()
	local grid = Grid ({ "0.0", "0.0" })
	T.eq (Lines (grid:FloodFrom ({ { 1, 1 }, { 3, 2 } })), "0.0/0.0")
end)

T.test ("a flood that starts on an empty cell, or off the grid, reaches nothing", function ()
	local grid = Grid ({ "0.0", "000" })
	T.eq (Lines (grid:FloodFrom ({ { 2, 1 } })), ".../...")
	T.eq (Lines (grid:FloodFrom ({ { 9, 9 } })), ".../...")
	T.eq (grid:FloodFrom ({}):Count (),          0)
end)

T.test ("the largest rectangle of cells", function ()
	local grid = Grid ({ "0....", "0000.", "0000.", "00..." })
	local c0, r0, c1, r1 = grid:LargestRectangle ()
	T.eq (table.concat ({ c0, r0, c1, r1 }, ","), "1,2,4,3")
end)

T.test ("an empty grid has no largest rectangle and no rectangles", function ()
	local grid = Grid ({ "..", ".." })
	T.eq (grid:LargestRectangle (),  nil)
	T.eq (#grid:CoverRectangles (4), 0)
end)

T.test ("a flat floor is cut into rectangles covering each cell once, taken the largest first", function ()
	local grid = Grid ({ "000000", "00..00", "000000" })
	local rects = grid:CoverRectangles (4)
	local covered, last = {}, math.huge
	for _, rect in ipairs (rects) do
		local size = (rect.hi.x - rect.lo.x) * (rect.hi.y - rect.lo.y)
		T.eq (size <= last, true, "the largest first")
		last = size
		for x = rect.lo.x + 5, rect.hi.x, 10 do
			for y = rect.lo.y + 5, rect.hi.y, 10 do
				local key = x .. "," .. y
				T.eq (covered [key], nil, "covered twice: " .. key)
				covered [key] = true
			end
		end
	end
	local count = 0
	for _ in pairs (covered) do count = count + 1 end
	T.eq (count,             grid:Count (),          "every cell")
	T.eq (covered ["25,15"], nil,                    "never an empty one")
	T.eq (Lines (grid),      "000000/00..00/000000", "the grid cut is unchanged")
end)

T.test ("a plane over a rectangle holding an empty cell, or off the grid, is refused", function ()
	local grid = Grid ({ "0.", "00" })
	local ok, err = pcall (grid.FitPlane, grid, 1, 1, 2, 2)
	T.eq (ok, false)
	T.eq (tostring (err):find ("navgenplus.cells", 1, true) ~= nil, true,  "a named refusal: " .. tostring (err))
	T.eq (pcall (grid.FitPlane, grid, 1, 2, 3, 2),                  false, "off the grid")
	T.eq (pcall (grid.FitPlane, grid, 1, 2, 2, 2),                  true,  "a full one")
end)

T.test ("a plane over an empty range is refused, not a plane of nothing", function ()
	local grid = Grid ({ "00", "00" })
	T.eq (pcall (grid.FitPlane, grid, 2, 1, 1, 2), false, "no columns")
	T.eq (pcall (grid.FitPlane, grid, 1, 2, 2, 1), false, "no rows")
end)

T.test ("a rectangle split past the spike gives its pieces in its place, before a smaller one taken later", function ()
	-- the 2 by 8 strip is taken first (16 cells) and split in two halves of 8; the 3 by 3
	-- block (9) is taken after it, so the halves come first though smaller
	local grid = Grid ({ "00009999.000", "00009999.000", ".........000" })
	local sizes = {}
	for i, rect in ipairs (grid:CoverRectangles (2)) do
		sizes [i] = (rect.hi.x - rect.lo.x) * (rect.hi.y - rect.lo.y) / 100
	end
	T.eq (table.concat (sizes, ","), "8,8,9")
end)

T.test ("a sloped floor is one rectangle on its plane", function ()
	-- the floor rises 1 a cell eastward: z = (x - 5) / 10 at the centres
	local grid = Grid ({ "0123", "0123" })
	local rects = grid:CoverRectangles (4)
	T.eq (#rects, 1)
	T.near (rects [1].at (5, 5),   0, 1e-9)
	T.near (rects [1].at (35, 15), 3, 1e-9)
	T.near (rects [1].at (0, 0), -0.5, 1e-9, "the plane runs on past the centres")
	local _, stray = grid:FitPlane (1, 1, 4, 2)
	T.near (stray, 0, 1e-9)
end)

T.test ("a floor straying from its plane past the spike is split along its longer side", function ()
	-- two levels 9 apart, side by side: the plane fitting both (a ramp) strays 3.34 at the step,
	-- held within a spike of 4, not within 2
	local grid = Grid ({ "000999", "000999" })
	T.eq (#grid:CoverRectangles (4), 1)
	local rects = grid:CoverRectangles (2)
	T.eq (#rects, 2)
	table.sort (rects, function (a, b) return a.lo.x < b.lo.x end)
	T.eq (rects [1].hi.x, 30)
	T.eq (rects [2].lo.x, 30)
	T.near (rects [1].at (15, 10), 0, 1e-9)
	T.near (rects [2].at (45, 10), 9, 1e-9)
end)

T.test ("a stray within the spike is kept in one rectangle", function ()
	local grid = Grid ({ "0002", "0000" })
	T.eq (#grid:CoverRectangles (4), 1)
	T.eq (#grid:CoverRectangles (0.1) > 1, true, "the same floor under a tighter spike")
end)

T.finish ()
