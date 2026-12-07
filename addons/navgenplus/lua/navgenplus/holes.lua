-- Holes the generator left in the floor, filled. GMod's generator samples every 25 units, and a
-- strip a walker fits through by less than that (dev_nb2_lake's case_corners: 48 beside a pillar,
-- a 32-wide walker) is meshed or not by where its grid fell: two areas a step apart then meet only
-- over the pillar's top, or the long way round. Such a pair is found by its stretch: on one
-- level, at most GAP apart, and the mesh's route between them (no climb over the walker's) longer
-- than STRETCH times the straight line, or none. The gap and a margin round it are sampled every
-- STEP with the walker's own traces; the free floor no area covers, flooded from beside the one
-- area, must reach beside the other. It is cut (navgenplus.cells) into rectangles, the largest first, each held off
-- the areas it would overlap, each on the plane its floor fits (split where the floor strays more
-- than SPIKE from it), and linked to what it touches. A fill that leaves the pair as far apart is
-- not kept. docs/research/navmesh-hole-repair.md, section 6.
--
-- PlanFills(areas, standable, climb) -> { { lo, hi, z = { nw, ne, se, sw }, links (ids it touches),
--   joins (indices of other fills it touches) } }, pairs in the order of areas. An area is
--   { id, lo, hi, z = { nw, ne, se, sw }, links (ids) }; standable(x, y, z) -> the floor's height
--   where the walker stands with its centre at x, y, near z, or nil; climb: the highest rise a
--   walker takes from one area to the next.
local abs, floor, ipairs, max, min, sqrt = math.abs, math.floor, ipairs, math.max, math.min, math.sqrt
local remove = table.remove
local Search = graph.search
local Cells = navgenplus.cells
module ("navgenplus.holes")

STEP = 8 -- the samples' spacing: under the band a 32-wide walker has in a 48 strip, 16
GAP = 100 -- how far apart two areas may be for the gap between them to be looked at
PAD = 32 -- the margin sampled round a gap: a band beside an obstacle runs past the pair's faces
STRETCH = 3 -- a route this many times the straight line, or longer, is a hole's
STEP_HEIGHT = 18 -- an area this far above or below another, or nearer, is on its level
SPIKE = 4 -- a fill's floor straying this far from its plane splits it
MAX_CELLS = 4096 -- the samples one gap may take
BUCKET = 256 -- the spatial hash's cell

local function Height (area)
	local z = area.z
	return (z.nw + z.ne + z.se + z.sw) / 4
end

local function Centre (area) return (area.lo.x + area.hi.x) / 2, (area.lo.y + area.hi.y) / 2 end

local function Distance (a, b)
	local ax, ay = Centre (a)
	local bx, by = Centre (b)
	return sqrt ((ax - bx) ^ 2 + (ay - by) ^ 2)
end

local function Apart (alo, ahi, blo, bhi) return max (0, blo - ahi, alo - bhi) end

local function Gap (a, b)
	local dx, dy = Apart (a.lo.x, a.hi.x, b.lo.x, b.hi.x), Apart (a.lo.y, a.hi.y, b.lo.y, b.hi.y)
	return sqrt (dx * dx + dy * dy)
end

local function Overlap (alo, ahi, blo, bhi) return min (ahi, bhi) - max (alo, blo) end

-- The nodes of the walk: the areas, then the fills as they are kept.
local function Nodes (areas)
	local nodes, byId = {}, {}
	for i, area in ipairs (areas) do
		nodes [i] = { area = area, height = Height (area), links = {} }
		byId [area.id] = i
	end
	for i, area in ipairs (areas) do
		for _, id in ipairs (area.links or {}) do
			if byId [id] then nodes [i].links [#nodes [i].links + 1] = byId [id] end
		end
	end
	return nodes
end

-- Each node's links it may walk (a rise no more than climb), priced by the straight line.
local function Walk (nodes, climb)
	return function (i)
		local node, edges = nodes [i], {}
		for _, j in ipairs (node.links) do
			local next = nodes [j]
			if next.height - node.height <= climb then
				edges [#edges + 1] = { node = j, cost = Distance (node.area, next.area) }
			end
		end
		return edges
	end
end

-- A spatial hash of nodes by the cells their rectangles span.
local function Hash ()
	local cells = {}
	local hash = {}
	function hash.Put (i, area)
		for bx = floor (area.lo.x / BUCKET), floor (area.hi.x / BUCKET) do
			for by = floor (area.lo.y / BUCKET), floor (area.hi.y / BUCKET) do
				local key = bx .. ":" .. by
				cells [key] = cells [key] or {}
				cells [key] [#cells [key] + 1] = i
			end
		end
	end
	-- the nodes whose cells a box, grown by reach, spans, each once
	function hash.Near (lo, hi, reach)
		local seen, found = {}, {}
		for bx = floor ((lo.x - reach) / BUCKET), floor ((hi.x + reach) / BUCKET) do
			for by = floor ((lo.y - reach) / BUCKET), floor ((hi.y + reach) / BUCKET) do
				for _, i in ipairs (cells [bx .. ":" .. by] or {}) do
					if not seen [i] then
						seen [i] = true
						found [#found + 1] = i
					end
				end
			end
		end
		return found
	end
	return hash
end

-- The pairs on one level, apart by at least a sample and at most GAP, which the mesh does not
-- join within STRETCH times the straight line between them.
local function Pairs (nodes, hash, walk, count)
	local pairs = {}
	for i = 1, count do
		local a = nodes [i]
		local near, reach = {}, 0
		for _, j in ipairs (hash.Near (a.area.lo, a.area.hi, GAP)) do
			local b = nodes [j]
			if j > i and j <= count and abs (a.height - b.height) <= STEP_HEIGHT then
				local gap = Gap (a.area, b.area)
				if gap >= STEP and gap <= GAP then
					local straight = Distance (a.area, b.area)
					near [#near + 1] = { j = j, straight = straight }
					reach = max (reach, STRETCH * straight)
				end
			end
		end
		if #near > 0 then
			local distances = Search.Distances ({ i }, walk, reach)
			for _, b in ipairs (near) do
				local d = distances [b.j]
				if not d or d > STRETCH * b.straight then pairs [#pairs + 1] = { i, b.j, b.straight } end
			end
		end
	end
	return pairs
end

-- Whether a node on the level covers x, y.
local function Covered (nodes, hash, x, y, z)
	for _, i in ipairs (hash.Near ({ x = x, y = y }, { x = x, y = y }, 0)) do
		local node = nodes [i]
		local area = node.area
		local inside = x >= area.lo.x and x <= area.hi.x and y >= area.lo.y and y <= area.hi.y
		if inside and abs (node.height - z) <= STEP_HEIGHT then
			return true
		end
	end
	return false
end

local function Beside (area, x, y)
	return x >= area.lo.x - STEP and x <= area.hi.x + STEP and y >= area.lo.y - STEP and y <= area.hi.y + STEP
end

-- The box sampled for a pair: across each axis the gap between them, or their overlap, padded.
local function Box (a, b)
	local lo, hi = {}, {}
	for _, axis in ipairs ({ "x", "y" }) do
		local l, h = max (a.lo [axis], b.lo [axis]), min (a.hi [axis], b.hi [axis])
		if l > h then l, h = h, l end
		lo [axis], hi [axis] = l - PAD, h + PAD
	end
	return lo, hi
end

-- The free cells between a and b (navgenplus.cells): floor heights where the walker stands and
-- no area on the level covers, the component flooded from beside a (whether it joins b is the
-- walk's to say, once filled); nil when the box is too big.
local function Free (nodes, hash, a, b, standable)
	local lo, hi = Box (a.area, b.area)
	local cols, rows = floor ((hi.x - lo.x) / STEP), floor ((hi.y - lo.y) / STEP)
	if cols < 1 or rows < 1 or cols * rows > MAX_CELLS then return nil end
	local z = (a.height + b.height) / 2
	local ground = Cells.New (lo, cols, rows, STEP, function (x, y)
		if not Covered (nodes, hash, x, y, z) then return standable (x, y, z) end
	end)
	local starts = {}
	for c, r in ground:Each () do
		if Beside (a.area, ground:CellCentre (c, r)) then starts [#starts + 1] = { c, r } end
	end
	return ground:FloodFrom (starts)
end

-- A fill held off each node on its level it overlaps, along the axis it overlaps less; nil
-- when nothing is left.
local function Trim (fill, nodes, hash, z)
	for _, i in ipairs (hash.Near (fill.lo, fill.hi, 0)) do
		local node = nodes [i]
		local area = node.area
		if abs (node.height - z) <= STEP_HEIGHT then
			local dx = Overlap (fill.lo.x, fill.hi.x, area.lo.x, area.hi.x)
			local dy = Overlap (fill.lo.y, fill.hi.y, area.lo.y, area.hi.y)
			if dx > 0 and dy > 0 then
				local axis = dx <= dy and "x" or "y"
				if (fill.lo [axis] + fill.hi [axis]) / 2 < (area.lo [axis] + area.hi [axis]) / 2 then
					fill.hi [axis] = area.lo [axis]
				else
					fill.lo [axis] = area.hi [axis]
				end
				if fill.hi.x - fill.lo.x <= 0 or fill.hi.y - fill.lo.y <= 0 then return nil end
			end
		end
	end
	return fill
end

local function Touch (a, b)
	local dx = Overlap (a.lo.x, a.hi.x, b.lo.x, b.hi.x)
	local dy = Overlap (a.lo.y, a.hi.y, b.lo.y, b.hi.y)
	return (dx > 0 and dy > -STEP and dy <= 0) or (dy > 0 and dx > -STEP and dx <= 0)
end

-- The fills of a pair's free floor, as nodes added to the walk, linked both ways to what they
-- touch on the level; how many nodes there were before, so a fill not kept can be taken back.
local function Fill (nodes, hash, free, z)
	local first = #nodes + 1
	for _, rect in ipairs (free:CoverRectangles (SPIKE)) do
		local fill = Trim ({ lo = rect.lo, hi = rect.hi }, nodes, hash, z)
		if fill then
			fill.z =
			{
				nw = rect.at (fill.lo.x, fill.lo.y),
				ne = rect.at (fill.hi.x, fill.lo.y),
				se = rect.at (fill.hi.x, fill.hi.y),
				sw = rect.at (fill.lo.x, fill.hi.y)
			}
			local i = #nodes + 1
			nodes [i] = { area = fill, height = Height (fill), links = {}, fill = true }
			for _, j in ipairs (hash.Near (fill.lo, fill.hi, STEP)) do
				local other = nodes [j]
				if abs (other.height - nodes [i].height) <= STEP_HEIGHT and Touch (fill, other.area) then
					nodes [i].links [#nodes [i].links + 1] = j
					other.links [#other.links + 1] = i
				end
			end
			hash.Put (i, fill)
		end
	end
	return first
end

-- Take back the fills from first on: their links on the nodes before them, and the nodes.
local function Unfill (nodes, hash, first)
	for i = first, #nodes do
		for _, j in ipairs (nodes [i].links) do
			if j < first then
				local links = nodes [j].links
				for k = #links, 1, -1 do
					if links [k] >= first then remove (links, k) end
				end
			end
		end
	end
	for i = #nodes, first, -1 do nodes [i] = nil end
	return hash
end

function PlanFills (areas, standable, climb)
	local nodes = Nodes (areas)
	local count = #nodes
	local hash = Hash ()
	for i = 1, count do hash.Put (i, nodes [i].area) end
	local walk = Walk (nodes, climb)
	for _, pair in ipairs (Pairs (nodes, hash, walk, count)) do
		local a, b, straight = nodes [pair [1]], nodes [pair [2]], pair [3]
		local free = Free (nodes, hash, a, b, standable)
		if free then
			local first = Fill (nodes, hash, free, (a.height + b.height) / 2)
			local d = Search.Distances ({ pair [1] }, walk, STRETCH * straight) [pair [2]]
			if not d then
				Unfill (nodes, hash, first)
				-- the hash still names the nodes taken back: build it again
				hash = Hash ()
				for i = 1, #nodes do hash.Put (i, nodes [i].area) end
			end
		end
	end
	local plan = {}
	for i = count + 1, #nodes do
		local node = nodes [i]
		local links, joins = {}, {}
		for _, j in ipairs (node.links) do
			if j <= count then links [#links + 1] = areas [j].id else joins [#joins + 1] = j - count end
		end
		plan [#plan + 1] = { lo = node.area.lo, hi = node.area.hi, z = node.area.z, links = links, joins = joins }
	end
	return plan
end
