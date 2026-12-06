-- An area's free floor judged against the props on it (docs/navgenplus-obstacles-plan.md §3), in
-- centre-space: a cell is free where the walker's centre may stand, its silhouettes already
-- inflated by the walker's half-width, so any run of free cells joined side to side is a passage
-- it fits through. The free cells are split into components; each link of the area maps to the
-- components its side's free cells touch, none where its side is covered; the narrowest passage
-- between two links of one component is the area's width. A route enters and leaves an area by
-- links of one component: the searches read that from the parts, plain data.
--
-- Cover(grid, polygons) -> the grid (navgenplus.cells) less the cells whose centre lies inside a
--   polygon (convex, { x, y } points, either winding; one of fewer than three covers nothing);
--   a centre on a polygon's edge stays free: there the walker only touches the prop
-- Judge(area, free, links) -> a judgement: area (its id), components (their count, numbered
--   column by column from 1), links (name -> its components, ascending; { } where its side is
--   covered), width (twice the clearance of the narrowest cell a route between two joined links
--   must cross; math.huge with no two links joined, or nothing covered), and
--   judgement:At(x, y) -> the component of the cell under a position, or nil where it is covered;
--   judgement:Nearest(x, y) -> that of the free cell nearest it (by cells; of a tie, the first
--   column by column), or nil with none. A position off the grid is taken to its nearest cell.
--   free: the area's raster, a cell held where the centre may stand; links: name -> { from, to },
--   the link's side, a segment of { x, y } (a point for a drop, a jump or a ladder's foot: from
--   is to), taken to the cells it crosses. A link is named by the caller (its neighbour and how
--   it is crossed), so two links between the same two areas are two. A link without from or to
--   is refused, naming it.
-- Parts(judgements) -> told.parts: area id -> { links = { name -> { component, ... } } }, copied,
--   no function or metatable in it; two judgements of one area are refused
local error, huge, ipairs, max, min, pairs, setmetatable, sqrt, tostring =
error, math.huge, ipairs, math.max, math.min, pairs, setmetatable, math.sqrt, tostring
local ceil, floor = math.ceil, math.floor
local sort = table.sort
local Cells = navgenplus.cells
module ("navgenplus.obstruction")

local Judgement = {}
Judgement.__index = Judgement

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Whether p lies strictly inside a convex polygon: on the same side of every edge.
local function Inside (polygon, x, y)
	local n = #polygon
	if n < 3 then return false end
	local sign = 0
	for i = 1, n do
		local a, b = polygon [i], polygon [i % n + 1]
		local cross = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
		if cross == 0 then return false end
		local s = cross > 0 and 1 or -1
		if sign == 0 then
			sign = s
		elseif s ~= sign then
			return false
		end
	end
	return true
end

function Cover (grid, polygons)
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
-- side ending on a cell's edge does not take the cell beyond it.
local function SideCells (grid, name, side)
	local from, to = side.from, side.to
	if not (from and to) then
		error ("navgenplus.obstruction: link " .. tostring (name) .. " has no side (from and to)", 3)
	end
	local dx, dy = to.x - from.x, to.y - from.y
	local pieces = max (1, ceil (sqrt (dx * dx + dy * dy) / (grid.step / 2)))
	local seen, out = {}, {}
	for i = 1, pieces do
		local t = (i - 0.5) / pieces
		local c, r = CellAt (grid, from.x + dx * t, from.y + dy * t)
		local key = (c - 1) * grid.rows + r
		if not seen [key] then
			seen [key] = true
			out [#out + 1] = key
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
			for fc, fr in free:Flood ({ { c, r } }):Each () do label [(fc - 1) * free.rows + fr] = count end
		end
	end
	return label, count
end

-- Each free cell's clearance: the distance from its centre to the nearest covered cell's edge.
local function Clearances (free)
	local covered, step = {}, free.step
	for c = 1, free.cols do
		for r = 1, free.rows do
			if free:Get (c, r) == nil then covered [#covered + 1] = { c, r } end
		end
	end
	local clear = {}
	for c, r in free:Each () do
		local nearest = huge
		for _, cell in ipairs (covered) do
			local dc, dr = cell [1] - c, cell [2] - r
			nearest = min (nearest, dc * dc + dr * dr)
		end
		clear [(c - 1) * free.rows + r] = nearest == huge and huge or sqrt (nearest) * step - step / 2
	end
	return clear
end

-- The narrowest passage between two joined links: the free cells joined widest first (a union of
-- sets of links), each pair of links joined at the clearance of the cell that first joins them,
-- a cell both their sides hold included; the last pair joined is the narrowest.
local function Width (free, clear, sides)
	local order = {}
	for c, r in free:Each () do order [#order + 1] = (c - 1) * free.rows + r end
	local place = {}
	for i, key in ipairs (order) do place [key] = i end
	sort (order, function (a, b)
		if clear [a] ~= clear [b] then return clear [a] > clear [b] end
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
		width = min (width, 2 * at)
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
			for j = i + 1, #own do Join (name, own [j], clear [key]) end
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
							for y in pairs (links [rb]) do Join (x, y, clear [key]) end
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

function Judge (area, free, links)
	local label, count = Components (free)
	local judged, sides = {}, {}
	for name, side in pairs (links) do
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
			width      = Width (free, Clearances (free), sides),
			grid       = free,
			label      = label
		},
		Judgement
	)
end

function Judgement:At (x, y)
	local c, r = CellAt (self.grid, x, y)
	return self.label [(c - 1) * self.grid.rows + r]
end

function Judgement:Nearest (x, y)
	local grid = self.grid
	local pc, pr = CellAt (grid, x, y)
	local best, least
	for c, r in grid:Each () do
		local d = (c - pc) * (c - pc) + (r - pr) * (r - pr)
		if least == nil or d < least then best, least = (c - 1) * grid.rows + r, d end
	end
	return best and self.label [best]
end

function Parts (judgements)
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
