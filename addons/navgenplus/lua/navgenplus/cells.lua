-- Grids of floor cells: a box sampled at each cell's centre, a cell holding the floor's height
-- there or nothing. A grid is flooded from starting cells, and cut into the largest rectangles,
-- each on the plane its floor fits. holes cuts its fills from one; an obstacle's silhouette is
-- judged on one. A grid is a value: a flood is a new grid, and a cut leaves it as it was.
--
-- New(lo, cols, rows, step, sample) -> a grid of cols by rows cells step wide, lo its corner;
--   sample(x, y, c, r) -> the floor's height at the cell's centre, or nil. Refused with no
--   columns, no rows or no step.
-- grid:Get(c, r) -> the height, or nil (also off the grid); grid:CellCentre(c, r) -> x, y;
--   grid:Each() -> c, r, height for each cell held, column by column; grid:Count()
-- grid:FloodFrom(starts) -> the grid of the cells joined side to side to the starts ({ c, r }s)
-- grid:LargestRectangle() -> c0, r0, c1, r1: the largest rectangle of cells held, or nil
-- grid:FitPlane(c0, r0, c1, r1) -> at(x, y), stray: the plane the rectangle's floor fits, and the
--   farthest a cell strays from it; refused over an empty range, or a rectangle with a cell
--   empty or off the grid
-- grid:CoverRectangles(spike) -> { { lo, hi, at } }: every cell held, cut into rectangles taken the
--   largest first, each split in two along its longer side while a cell strays more than spike;
--   the pieces of a split come in its place, so one may be smaller than a rectangle after it
local abs, error, floor, ipairs, max, setmetatable = math.abs, error, math.floor, ipairs, math.max, setmetatable
local remove = table.remove
module ("navgenplus.cells")

local Grid = {}
Grid.__index = Grid

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function Make (lo, cols, rows, step, cells)
	return setmetatable ({ lo = lo, cols = cols, rows = rows, step = step, cells = cells }, Grid)
end

local function Empty (cols)
	local cells = {}
	for c = 1, cols do cells [c] = {} end
	return cells
end

function New (lo, cols, rows, step, sample)
	if cols < 1 or rows < 1 or step <= 0 then
		error ("navgenplus.cells: a grid of " .. cols .. " by " .. rows .. " cells " .. step .. " wide", 2)
	end
	local cells = Empty (cols)
	for c = 1, cols do
		for r = 1, rows do
			cells [c] [r] = sample (lo.x + (c - 0.5) * step, lo.y + (r - 0.5) * step, c, r)
		end
	end
	return Make ({ x = lo.x, y = lo.y }, cols, rows, step, cells)
end

function Grid:Get (c, r)
	local column = self.cells [c]
	return column and column [r]
end

function Grid:CellCentre (c, r)
	return self.lo.x + (c - 0.5) * self.step, self.lo.y + (r - 0.5) * self.step
end

function Grid:Each ()
	local c, r = 1, 0
	return function ()
		while c <= self.cols do
			r = r + 1
			if r > self.rows then
				c, r = c + 1, 0
			else
				local h = self.cells [c] [r]
				if h then return c, r, h end
			end
		end
	end
end

function Grid:Count ()
	local count = 0
	for _ in self:Each () do count = count + 1 end
	return count
end

function Grid:FloodFrom (starts)
	local reached, queue = Empty (self.cols), {}
	for _, cell in ipairs (starts) do
		local c, r = cell [1], cell [2]
		local h = self:Get (c, r)
		if h and not reached [c] [r] then
			reached [c] [r] = h
			queue [#queue + 1] = cell
		end
	end
	local head = 1
	while head <= #queue do
		local c, r = queue [head] [1], queue [head] [2]
		head = head + 1
		for _, d in ipairs (SIDES) do
			local nc, nr = c + d [1], r + d [2]
			local h = self:Get (nc, nr)
			if h and not reached [nc] [nr] then
				reached [nc] [nr] = h
				queue [#queue + 1] = { nc, nr }
			end
		end
	end
	return Make (self.lo, self.cols, self.rows, self.step, reached)
end

-- The largest rectangle of cells (histograms by column): of a tie, the first found.
local function Largest (cells, cols, rows)
	local best, bc0, br0, bc1, br1 = 0
	local up = {}
	for r = 1, rows do up [r] = 0 end
	for c = 1, cols do
		for r = 1, rows do up [r] = cells [c] [r] and up [r] + 1 or 0 end
		-- each run of rows, the widest it stands: a stack of increasing heights
		local stack = {}
		for r = 1, rows + 1 do
			local height = r <= rows and up [r] or 0
			local start = r
			while #stack > 0 and stack [#stack] [2] >= height do
				local top = remove (stack)
				local area = top [2] * (r - top [1])
				if area > best then
					best, bc0, br0, bc1, br1 = area, c - top [2] + 1, top [1], c, r - 1
				end
				start = top [1]
			end
			stack [#stack + 1] = { start, height }
		end
	end
	if best == 0 then return nil end
	return bc0, br0, bc1, br1
end

function Grid:LargestRectangle () return Largest (self.cells, self.cols, self.rows) end

-- z = m + gc (c - mc) + gr (r - mr) over a full rectangle (c and r uncorrelated).
local function Plane (grid, cells, c0, r0, c1, r1)
	local n, sc, sr, sz = 0, 0, 0, 0
	for c = c0, c1 do
		for r = r0, r1 do
			n, sc, sr, sz = n + 1, sc + c, sr + r, sz + cells [c] [r]
		end
	end
	local mc, mr, mz = sc / n, sr / n, sz / n
	local cc, cz, rr, rz = 0, 0, 0, 0
	for c = c0, c1 do
		for r = r0, r1 do
			local z = cells [c] [r] - mz
			cc, cz, rr, rz = cc + (c - mc) ^ 2, cz + (c - mc) * z, rr + (r - mr) ^ 2, rz + (r - mr) * z
		end
	end
	local gc, gr = cc > 0 and cz / cc or 0, rr > 0 and rz / rr or 0
	local stray = 0
	for c = c0, c1 do
		for r = r0, r1 do
			stray = max (stray, abs (cells [c] [r] - (mz + gc * (c - mc) + gr * (r - mr))))
		end
	end
	-- in world units, about the cells' centre
	local lo, step = grid.lo, grid.step
	local at = function (x, y)
		local c, r = (x - lo.x) / step + 0.5, (y - lo.y) / step + 0.5
		return mz + gc * (c - mc) + gr * (r - mr)
	end
	return at, stray
end

function Grid:FitPlane (c0, r0, c1, r1)
	if c0 > c1 or r0 > r1 then
		error ("navgenplus.cells: a plane over " .. c0 .. "," .. r0 .. " to " .. c1 .. "," .. r1 .. " holds no cell", 2)
	end
	for c = c0, c1 do
		for r = r0, r1 do
			if not self:Get (c, r) then
				error ("navgenplus.cells: a plane over " .. c0 .. "," .. r0 .. " to " .. c1 .. "," .. r1 ..
					" holds no floor at " .. c .. "," .. r, 2)
			end
		end
	end
	return Plane (self, self.cells, c0, r0, c1, r1)
end

-- A rectangle of cells on its plane, split in two along its longer side while it strays.
local function Cut (grid, cells, spike, c0, r0, c1, r1, out)
	local at, stray = Plane (grid, cells, c0, r0, c1, r1)
	if stray > spike and (c1 > c0 or r1 > r0) then
		if c1 - c0 >= r1 - r0 then
			local mid = floor ((c0 + c1) / 2)
			Cut (grid, cells, spike, c0,      r0, mid, r1, out)
			Cut (grid, cells, spike, mid + 1, r0, c1,  r1, out)
		else
			local mid = floor ((r0 + r1) / 2)
			Cut (grid, cells, spike, c0, r0,      c1, mid, out)
			Cut (grid, cells, spike, c0, mid + 1, c1, r1,  out)
		end
		return
	end
	local lo, step = grid.lo, grid.step
	out [#out + 1] =
	{
		lo = { x = lo.x + (c0 - 1) * step, y = lo.y + (r0 - 1) * step },
		hi = { x = lo.x + c1 * step, y = lo.y + r1 * step },
		at = at
	}
end

function Grid:CoverRectangles (spike)
	-- cut from a copy, taking each largest rectangle's cells as it goes
	local cells = Empty (self.cols)
	for c, r, h in self:Each () do cells [c] [r] = h end
	local out = {}
	while true do
		local c0, r0, c1, r1 = Largest (cells, self.cols, self.rows)
		if not c0 then break end
		Cut (self, cells, spike, c0, r0, c1, r1, out)
		for c = c0, c1 do
			for r = r0, r1 do cells [c] [r] = nil end
		end
	end
	return out
end
