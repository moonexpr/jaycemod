-- Whether a hull fits somewhere along an opening (navgenplus.clearance's FitsLines), as NavGen+
-- asks of the links it lays and walks (navgenplus.mesh.walker's BodyFits): swept level at the higher
-- floor, else stride by stride over what it steps up.
local T = dofile ("tests/harness.lua")
local Clearance = navgenplus.clearance

local function V (x, y, z) return { x = x, y = y, z = z } end

-- A trace in a room with a solid floor up to `top` and a ceiling at `ceiling`.
local function Room (top, ceiling)
	return function (data)
		local z = data.start.z
		if z + data.mins.z < top or z + data.maxs.z > ceiling then
			return { Hit = true, StartSolid = true }
		end
		local rest = top - data.mins.z
		if data.endpos.z < z and rest > data.endpos.z then
			return { Hit = true, StartSolid = false, HitPos = V (data.endpos.x, data.endpos.y, rest) }
		end
		return { Hit = false, StartSolid = false }
	end
end

T.test ("nav clearance sweeps an opening with the supplied agent hull", function ()
	local lines = { { start = V (0, 0, 0), finish = V (100, 0, 0) } }
	local heights = {}
	local function Trace (data)
		-- a sole dropped to the floor finds it clear
		if data.endpos.z < data.start.z then return { Hit = false, StartSolid = false } end
		heights [#heights + 1] = data.start.z
		T.eq (data.mins.z, navgenplus.gaps.STEP_HEIGHT)
		T.eq (data.maxs.z, 72)
		return { Hit = data.mins.x < -15, StartSolid = false }
	end
	T.eq (Clearance.FitsLines (lines, V (-13, -13, 0), V (13, 13, 72), 7, Trace, V), true,
		"the narrower agent fits")
	T.eq (heights [1], 1, "on the floor first")
	T.eq (Clearance.FitsLines (lines, V (-24, -24, 0), V (24, 24, 72), 7, Trace, V), false,
		"the wider agent does not fit")
end)

T.test ("an opening on a stair is swept a step up too, with room for the head", function ()
	local STEP = navgenplus.gaps.STEP_HEIGHT
	local lines = { { start = V (0, 0, 0), finish = V (100, 0, 0) } }
	local mins, maxs = V (-24, -24, 0), V (24, 24, 82)
	T.eq (Clearance.FitsLines (lines, mins, maxs, 7, Room (STEP + 8, 1000), V), true, "over the next steps")
	T.eq (Clearance.FitsLines (lines, mins, maxs, 7, Room (STEP + 8, maxs.z + STEP / 2), V), false, "no room for the head")
end)

T.test ("only the world and the brushes that never move stop a body", function ()
	local stops
	local lines = { { start = V (0, 0, 0), finish = V (100, 0, 0) } }
	Clearance.FitsLines (lines, V (-10, -8, 0), V (10, 8, 64), 7, function (data)
		T.eq (data.mask, 7)
		stops = data.filter
		return { Hit = false, StartSolid = false }
	end, V)
	local world = { IsWorld = function () return true end }
	local function Brush (class) return { IsWorld = function () return false end, GetClass = function () return class end } end
	T.eq (stops (world),                true)
	T.eq (stops (Brush ("func_brush")), true)
	T.eq (stops (Brush ("func_wall")),  true)
	T.eq (stops (Brush ("func_door")),  false)
end)

-- A world of solid columns, each cell's solids from the top: a top and its
-- bottom, the lowest a top alone. Traces a hull straight down or level, as a
-- body's clearance does.
local function ColumnWorld (section)
	local function Spans (col, row)
		local cells = section.columns [row + 1]
		return cells and cells [col + 1] or {}
	end
	-- The cells whose centres stand under the span, each measured where it was
	-- sampled, or the nearest when it is narrower than a cell.
	local function Cells (low, high, origin)
		local first = math.ceil ((low - origin) / section.cell - 0.5)
		local last = math.floor ((high - origin) / section.cell - 0.5)
		if first > last then
			first = math.floor (((low + high) / 2 - origin) / section.cell)
			last = first
		end
		return first, last
	end
	local function EachSpan (x, y, mins, maxs, visit)
		local firstRow, lastRow = Cells (y + mins.y, y + maxs.y, section.y)
		local firstCol, lastCol = Cells (x + mins.x, x + maxs.x, section.x)
		for row = firstRow, lastRow do
			for col = firstCol, lastCol do
				local spans = Spans (col, row)
				for i = 1, #spans, 2 do
					if visit (spans [i], spans [i + 1] or -math.huge) then return true end
				end
			end
		end
		return false
	end
	local function Blocked (x, y, z, mins, maxs)
		return EachSpan (x, y, mins, maxs, function (top, bottom)
			return z + mins.z < top and z + maxs.z > bottom
		end)
	end
	return function (data)
		local from, to, mins, maxs = data.start, data.endpos, data.mins, data.maxs
		if Blocked (from.x, from.y, from.z, mins, maxs) then
			return { Hit = true, StartSolid = true, HitPos = from }
		end
		if to.z < from.z then
			local rest = to.z
			EachSpan (from.x, from.y, mins, maxs, function (top)
				if top - mins.z <= from.z and top - mins.z > rest then rest = top - mins.z end
			end)
			return { Hit = rest > to.z, StartSolid = false, HitPos = V (to.x, to.y, rest) }
		end
		local dx, dy = to.x - from.x, to.y - from.y
		local steps = math.ceil (math.sqrt (dx * dx + dy * dy) / 8)
		for i = 1, steps do
			local x, y = from.x + dx * i / steps, from.y + dy * i / steps
			if Blocked (x, y, from.z, mins, maxs) then
				return { Hit = true, StartSolid = false, HitPos = V (x, y, from.z) }
			end
		end
		return { Hit = false, StartSolid = false, HitPos = to }
	end
end

-- Whether a soldier's hull walks on from a floor at height 0 past x = 112, where a crate `crate`
-- high stands.
local function CrossesCrate (crate)
	local CELL, CRATE_FROM = 4, 112
	local columns = {}
	for row = 0, 60 do
		local cells = {}
		for col = 0, 60 do cells [col + 1] = { col * CELL >= CRATE_FROM and crate or 0 } end
		columns [row + 1] = cells
	end
	local lines = { { start = V (75, 0, 0), finish = V (150, 0, 0) } }
	local world = ColumnWorld ({ cell = CELL, x = 0, y = -120, columns = columns })
	return Clearance.FitsLines (lines, V (-24, -24, 0), V (24, 24, 82), 7, world, V)
end

T.test ("a body steps up what rises no more than a step ahead of it, and stops at more", function ()
	local STEP = navgenplus.gaps.STEP_HEIGHT
	T.eq (CrossesCrate (STEP),         true)
	T.eq (CrossesCrate (2 * STEP + 8), false)
end)

T.finish ()
