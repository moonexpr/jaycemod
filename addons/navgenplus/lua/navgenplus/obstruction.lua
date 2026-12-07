-- An area's free floor judged against the props on it (docs/navgenplus-obstacles-plan.md §3), in
-- centre-space: a cell is free where the walker's centre may stand, its silhouettes already
-- inflated by the walker's half-width, so any run of free cells joined side to side is a passage
-- it fits through. The free cells are split into components; each link of the area maps to the
-- components its side's free cells touch, none where its side is covered; the narrowest passage
-- between two links of one component is the area's width. A route enters and leaves an area by
-- links of one component: the searches read that from the parts, plain data.
--
-- CoverCells(grid, polygons) -> the grid (navgenplus.cells) less the cells whose centre lies inside a
--   polygon (convex, { x, y } points, either winding; a vertex repeated is passed by, and one of
--   fewer than three distinct points covers nothing); a centre on a polygon's edge stays free:
--   there the walker only touches the prop
-- Link(neighbour, how) -> a link's key, a whole number: its neighbour's id and how it is crossed
--   (Source's NavTraverseType, 0 to TRAVERSE_TYPES - 1), so two links between the same two areas,
--   an edge and a ladder, are two; refused for anything else. wetsands.navsearch's own, the key its
--   searches read told.parts by: a link out of an area by Link(to, how), the way in from another by
--   the way back
-- JudgeFloor(area, free, links) -> a judgement: area (its id), components (their count, numbered
--   column by column from 1), links (Link -> its components, ascending; { } where its side is
--   covered), width (the narrowest a route between two joined links must pass: a cell's width the
--   shorter of its free runs along its row and its column, in cells times the step, the area's
--   edge ending a run as a prop does, and no more than twice its distance to the nearest covered
--   cell: a straight gap exact, a neck between two corners within two steps; math.huge with no
--   two links joined), and
--   judgement:ComponentAt(x, y) -> the component of the cell under a position, or nil where it is covered;
--   judgement:NearestComponent(x, y) -> that of the free cell nearest it (by cells; of a tie, the first
--   column by column), or nil with none. A position off the grid is taken to its nearest cell.
--   free: the area's raster, a cell held where the centre may stand; links: Link -> { from, to },
--   the link's side, a segment of { x, y } (a point for a drop, a jump or a ladder's foot: from
--   is to), or a list of them where two ways share one key (a jump each way: Link reverses a
--   jump to itself, so its landing and its take-off), taken to the cells they cross. A key not a Link, or a link without from or to, is
--   refused, naming it.
-- ToldParts(judgements) -> told.parts: area id -> { links = { Link -> { component, ... } } }, copied,
--   no function or metatable in it; two judgements of one area are refused
local error, ipairs, pairs, setmetatable, tostring, type = error, ipairs, pairs, setmetatable, tostring, type
local huge, max, min, sqrt = math.huge, math.max, math.min, math.sqrt
local ceil, floor = math.ceil, math.floor
local sort = table.sort
local Cells = navgenplus.cells
local NavSearch = wetsands.navsearch
module ("navgenplus.obstruction")

local Judgement = {}
Judgement.__index = Judgement

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Source's NavTraverseType: GO_NORTH to GO_WEST (0 to 3), ladders up and down, a jump, elevators.
TRAVERSE_TYPES = NavSearch.TRAVERSE_TYPES
Link = NavSearch.Link
local SPAN = Link (1, 0)

-- Whether a value is a whole number from low up.
local function Whole (value, low) return type (value) == "number" and value >= low and value % 1 == 0 end

-- A link's key as words, for a refusal.
local function Named (link)
	if not Whole (link, 0) then return tostring (link) .. " (not a Link)" end
	return "to neighbour " .. floor (link / SPAN) .. ", crossed " .. link % SPAN
end

-- Whether p lies strictly inside a convex polygon: on the same side of every edge (an edge of no
-- length, a vertex repeated, has no side and is passed by).
local function Inside (polygon, x, y)
	local n = #polygon
	if n < 3 then return false end
	local sign = 0
	for i = 1, n do
		local a, b = polygon [i], polygon [i % n + 1]
		if a.x ~= b.x or a.y ~= b.y then
			local cross = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
			if cross == 0 then return false end
			local s = cross > 0 and 1 or -1
			if sign == 0 then
				sign = s
			elseif s ~= sign then
				return false
			end
		end
	end
	return sign ~= 0
end

function CoverCells (grid, polygons)
	return Cells.New (grid.lo, grid.cols, grid.rows, grid.step, function (x, y, c, r)
		local h = grid:Get (c, r)
		if h == nil then return nil end
		for _, polygon in ipairs (polygons) do
			if Inside (polygon, x, y) then return nil end
		end
		return h
	end)
end

-- The cell under a position, taken onto the grid.
local function CellAt (grid, x, y)
	local c = floor ((x - grid.lo.x) / grid.step) + 1
	local r = floor ((y - grid.lo.y) / grid.step) + 1
	return max (1, min (grid.cols, c)), max (1, min (grid.rows, r))
end

-- The cells a link's side crosses, each once: sampled at the middles of half-cell pieces, so a
-- side ending on a cell's edge does not take the cell beyond it. A side may be a list of sides
-- (a key two ways share, as a jump each way does): their cells together.
local function SideCells (grid, name, side)
	local pieces = side [1] and side or { side }
	local seen, out = {}, {}
	for _, piece in ipairs (pieces) do
		local from, to = piece.from, piece.to
		if not (from and to) then
			error ("navgenplus.obstruction: the link " .. Named (name) .. " has no side (from and to)", 3)
		end
		local dx, dy = to.x - from.x, to.y - from.y
		local count = max (1, ceil (sqrt (dx * dx + dy * dy) / (grid.step / 2)))
		for i = 1, count do
			local t = (i - 0.5) / count
			local c, r = CellAt (grid, from.x + dx * t, from.y + dy * t)
			local key = (c - 1) * grid.rows + r
			if not seen [key] then
				seen [key] = true
				out [#out + 1] = key
			end
		end
	end
	return out
end

-- Each free cell's component, by key (c - 1) * rows + r, and their count.
local function Components (free)
	local label, count = {}, 0
	for c, r in free:Each () do
		local key = (c - 1) * free.rows + r
		if not label [key] then
			count = count + 1
			for fc, fr in free:FloodFrom ({ { c, r } }):Each () do label [(fc - 1) * free.rows + fr] = count end
		end
	end
	return label, count
end

-- Each free cell's width across: the shorter of its free runs along its row and its column, the
-- area's edge ending a run as a covered cell does, counted in cells, so a straight gap of any
-- number of them, odd or even, is that many wide; and no more than twice its centre's distance to
-- the nearest covered cell's, so a neck between two corners, which no row or column crosses, is
-- read within two steps of it (measured on random necks between two boxes: from 0.9 of a step
-- under to 1.8 over; tests/navgenplus_obstruction_test.lua holds it, not a proof). The area's
-- edge is left out of the distance: every link's side lies on it, and the runs already end there.
local function Across (free)
	local width, rows, step = {}, free.rows, free.step
	local function Runs (count, length, at)
		for line = 1, count do
			local first = nil
			for i = 1, length + 1 do
				local c, r = at (line, i)
				local held = i <= length and free:Get (c, r) ~= nil
				if held and not first then first = i end
				if not held and first then
					for k = first, i - 1 do
						local kc, kr = at (line, k)
						local key = (kc - 1) * rows + kr
						width [key] = min (width [key] or huge, (i - first) * step)
					end
					first = nil
				end
			end
		end
	end
	Runs (rows,      free.cols, function (r, c) return c, r end)
	Runs (free.cols, rows,      function (c, r) return c, r end)
	local covered = {}
	for c = 1, free.cols do
		for r = 1, rows do
			if free:Get (c, r) == nil then covered [#covered + 1] = { c, r } end
		end
	end
	for c, r in free:Each () do
		local nearest = huge
		for _, cell in ipairs (covered) do
			local dc, dr = cell [1] - c, cell [2] - r
			nearest = min (nearest, dc * dc + dr * dr)
		end
		local key = (c - 1) * rows + r
		width [key] = min (width [key], 2 * sqrt (nearest) * step)
	end
	return width
end

-- The narrowest passage between two joined links: the free cells joined widest first (a union of
-- sets of links), each pair of links joined at the width of the cell that first joins them, a
-- cell both their sides hold included; the last pair joined is the narrowest.
local function Width (free, across, sides)
	local order = {}
	for c, r in free:Each () do order [#order + 1] = (c - 1) * free.rows + r end
	local place = {}
	for i, key in ipairs (order) do place [key] = i end
	sort (order, function (a, b)
		if across [a] ~= across [b] then return across [a] > across [b] end
		return place [a] < place [b]
	end)
	local linksAt = {}
	for name, keys in pairs (sides) do
		for _, key in ipairs (keys) do
			linksAt [key] = linksAt [key] or {}
			linksAt [key] [#linksAt [key] + 1] = name
		end
	end
	local width, joined = huge, {}
	local function Join (a, b, at)
		if a == b then return end
		joined [a] = joined [a] or {}
		if joined [a] [b] then return end
		joined [b] = joined [b] or {}
		joined [a] [b], joined [b] [a] = true, true
		width = min (width, at)
	end
	local parent, links, rows = {}, {}, free.rows
	local function Root (key)
		while parent [key] ~= key do
			parent [key] = parent [parent [key]]
			key = parent [key]
		end
		return key
	end
	for _, key in ipairs (order) do
		local own = linksAt [key] or {}
		parent [key], links [key] = key, {}
		for i, name in ipairs (own) do
			links [key] [name] = true
			for j = i + 1, #own do Join (name, own [j], across [key]) end
		end
		local c, r = floor ((key - 1) / rows) + 1, (key - 1) % rows + 1
		for _, d in ipairs (SIDES) do
			local nc, nr = c + d [1], r + d [2]
			if nc >= 1 and nc <= free.cols and nr >= 1 and nr <= rows then
				local other = (nc - 1) * rows + nr
				if parent [other] then
					local ra, rb = Root (key), Root (other)
					if ra ~= rb then
						for x in pairs (links [ra]) do
							for y in pairs (links [rb]) do Join (x, y, across [key]) end
						end
						for name in pairs (links [rb]) do links [ra] [name] = true end
						parent [rb], links [rb] = ra, nil
					end
				end
			end
		end
	end
	return width
end

function JudgeFloor (area, free, links)
	local label, count = Components (free)
	local judged, sides = {}, {}
	for name, side in pairs (links) do
		if not Whole (name, 0) or name % SPAN >= TRAVERSE_TYPES then
			error ("navgenplus.obstruction: the link " .. Named (name) .. " is not one Link made", 2)
		end
		local keys, touched, list = SideCells (free, name, side), {}, {}
		sides [name] = {}
		for _, key in ipairs (keys) do
			local component = label [key]
			if component then
				sides [name] [#sides [name] + 1] = key
				if not touched [component] then
					touched [component] = true
					list [#list + 1] = component
				end
			end
		end
		sort (list)
		judged [name] = list
	end
	return setmetatable (
		{
			area       = area,
			components = count,
			links      = judged,
			width      = Width (free, Across (free), sides),
			grid       = free,
			label      = label
		},
		Judgement
	)
end

function Judgement:ComponentAt (x, y)
	local c, r = CellAt (self.grid, x, y)
	return self.label [(c - 1) * self.grid.rows + r]
end

function Judgement:NearestComponent (x, y)
	local grid = self.grid
	local pc, pr = CellAt (grid, x, y)
	local best, least
	for c, r in grid:Each () do
		local d = (c - pc) * (c - pc) + (r - pr) * (r - pr)
		if least == nil or d < least then best, least = (c - 1) * grid.rows + r, d end
	end
	return best and self.label [best]
end

function ToldParts (judgements)
	local parts = {}
	for _, judgement in ipairs (judgements) do
		local area = judgement.area
		if parts [area] then error ("navgenplus.obstruction: two judgements of area " .. tostring (area), 2) end
		local links = {}
		for name, list in pairs (judgement.links) do
			local copy = {}
			for i, component in ipairs (list) do copy [i] = component end
			links [name] = copy
		end
		parts [area] = { links = links }
	end
	return parts
end
