-- The props over the nav areas, judged (docs/navgenplus-obstacles-plan.md §3, step 5): pure Lua
-- on plain tables, which navgenplus.mesh.obstacles feeds from GMod's navmesh and props. An area
-- is { id, lo, hi (its extent's corners, { x, y }), z = { nw, ne, se, sw } (its corners'
-- heights; north is lo.y, west lo.x, as Source's), ways }: each way { to (an area's id), how
-- (Source's NavTraverseType), lo, hi (a floor way's: its neighbour's extent) or at (another's:
-- its point, a ladder's foot or top, a jump's) }, the ways out of it and into it alike, each
-- named as the searches read it: out by Link (to, how), in by the way back.
--
-- LinkSides(area) -> Link -> its side, as navgenplus.obstruction's Judge takes them: a floor way's
--   the edge the two areas share on the area's side of it (where they share none, a drop, the
--   point of that edge nearest the neighbour), another way's its point held to the area. Two ways
--   under one key with different sides (a jump there and a jump back: Link reverses a jump to
--   itself) give it both; the same side twice is one. Refused: a how Source does not name, a
--   floor way without its neighbour's extent, another without its point
-- FloorHeight(area, x, y) -> the height of the area's plane under (x, y), held to its extent
-- JudgeArea(area, props, body, step) -> navgenplus.obstruction's judgement of the area: its floor
--   sampled every step from lo (as many cells each way as the extent holds, rounded, a cell at
--   least: every centre within it), each prop's silhouette (navgenplus.convex_silhouette) taken over
--   the area's floor under each of its points (a prop at a ramp's top stands on the ramp there,
--   not at its middle, and a slope tilts its slab, widened by half times the floor's steepest
--   rise both ways: the walker's hull stands flat on its own centre's floor, so on a planar area a
--   cell whose hull meets a prop is never left free; past the extent the floor is held flat and a
--   warped area's is no plane, so a prop's height along an edge may bend into the slab between two
--   points under it, a sliver as wide as the slope times the overhang, left free) and covered.
--   props: { convexes, matrix }s; body: { half, low, high }, the walker's half-width and the slab
--   its body fills over the floor
-- SameRouting(a, b) -> whether two judgements (or none) route alike: their components, each link's and
--   the width (a host need tell no route anew); SameJudgement(a, b) -> whether they are alike: routing
--   alike and freeing the same cells (the host places a position by them);
--   WhollyCovered(judgement) -> whether the area has no free floor at all (no component): an
--   area whose links are all covered but whose floor is not stays a place a route may end
-- New() -> a tracker of which props stand over which areas, and of what was told of each:
--   tracker:SettleProp(key, prop, ids) -> the ids to judge again (those it left and those it came
--     to), ascending; tracker:LiftProp(key) -> its ids (none for a key not held); tracker:TrackedProp(key);
--     tracker:PropKeys() -> the keys held, ascending
--   tracker:PropsOver(id) -> the props over an area, by their keys ascending
--   tracker:RecordJudgement(id, judgement) -> whether it changed what was told (SameJudgement); nil clears it
--   tracker:JudgementOf(id), tracker:JudgedAreas() -> the ids with one, ascending
--   tracker:Clear() -> every id judged, ascending, all forgotten
local error, ipairs, next, pairs, tostring, type = error, ipairs, next, pairs, tostring, type
local setmetatable = setmetatable
local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local sort = table.sort
local Cells = navgenplus.cells
local Obstruction = navgenplus.obstruction
local ConvexSilhouette = navgenplus.convex_silhouette
module ("navgenplus.obstacles")

local GO_NORTH, GO_EAST, GO_SOUTH, GO_WEST = 0, 1, 2, 3

local function Clamp (value, low, high) return max (low, min (high, value)) end

local function RefuseWay (area, why)
	error ("navgenplus.obstacles: area " .. tostring (area.id) .. "'s way " .. why, 3)
end

-- The edge of the area on side how, shared with an extent from nlo to nhi: from and to.
local function SharedEdge (area, how, nlo, nhi)
	local lo, hi = area.lo, area.hi
	if how == GO_NORTH or how == GO_SOUTH then
		local y = how == GO_NORTH and lo.y or hi.y
		local a, b = max (lo.x, nlo.x), min (hi.x, nhi.x)
		if a > b then a = Clamp ((nlo.x + nhi.x) / 2, lo.x, hi.x) b = a end
		return { x = a, y = y }, { x = b, y = y }
	end
	local x = how == GO_WEST and lo.x or hi.x
	local a, b = max (lo.y, nlo.y), min (hi.y, nhi.y)
	if a > b then a = Clamp ((nlo.y + nhi.y) / 2, lo.y, hi.y) b = a end
	return { x = x, y = a }, { x = x, y = b }
end

local function SameSide (s, t)
	return s.from.x == t.from.x and s.from.y == t.from.y and s.to.x == t.to.x and s.to.y == t.to.y
end

function LinkSides (area)
	local sides = {}
	for _, way in ipairs (area.ways) do
		local how = way.how
		if type (how) ~= "number" or how < 0 or how >= Obstruction.TRAVERSE_TYPES or how % 1 ~= 0 then
			local crossing = "to " .. tostring (way.to) .. " is crossed by " .. tostring (how)
			RefuseWay (area, crossing .. ", no NavTraverseType")
		end
		local side
		if how <= GO_WEST then
			if not (way.lo and way.hi) then RefuseWay (area, "to " .. tostring (way.to) .. " has no lo and hi") end
			local from, to = SharedEdge (area, how, way.lo, way.hi)
			side = { from = from, to = to }
		else
			if not way.at then RefuseWay (area, "to " .. tostring (way.to) .. " has no point") end
			local at = { x = Clamp (way.at.x, area.lo.x, area.hi.x), y = Clamp (way.at.y, area.lo.y, area.hi.y) }
			side = { from = at, to = at }
		end
		local key = Obstruction.Link (way.to, how)
		local held = sides [key]
		if held == nil then
			sides [key] = side
		else
			local list = held [1] and held or { held }
			local known = false
			for _, s in ipairs (list) do known = known or SameSide (s, side) end
			if not known then list [#list + 1] = side end
			sides [key] = list [2] and list or list [1]
		end
	end
	return sides
end

function FloorHeight (area, x, y)
	local lo, hi, z = area.lo, area.hi, area.z
	local w, h = hi.x - lo.x, hi.y - lo.y
	local u = w > 0 and Clamp ((x - lo.x) / w, 0, 1) or 0
	local v = h > 0 and Clamp ((y - lo.y) / h, 0, 1) or 0
	return z.nw * (1 - u) * (1 - v) + z.ne * u * (1 - v) + z.sw * (1 - u) * v + z.se * u * v
end

function JudgeArea (area, props, body, step)
	local lo, hi = area.lo, area.hi
	-- as many cells each way as the extent holds, rounded: every centre within it, and a side on
	-- its far edge taken to the last of them
	local cols = max (1, floor ((hi.x - lo.x) / step + 0.5))
	local rows = max (1, floor ((hi.y - lo.y) / step + 0.5))
	local grid = Cells.New (lo, cols, rows, step, function (x, y) return FloorHeight (area, x, y) end)
	-- The walker's hull is flat at its own centre's floor and reaches half each way, so over the
	-- floor under a point of a prop it stands up to half times the floor's steepest rise lower or
	-- higher: the slab widened by that both ways leaves free no cell whose hull meets a prop, on a
	-- planar area (past its extent, or warped, see JudgeArea's note above).
	local z, w, h = area.z, hi.x - lo.x, hi.y - lo.y
	local riseX = w > 0 and max (abs (z.ne - z.nw), abs (z.se - z.sw)) / w or 0
	local riseY = h > 0 and max (abs (z.sw - z.nw), abs (z.se - z.ne)) / h or 0
	local margin = body.half * (riseX + riseY)
	local slab = { low = body.low - margin, high = body.high + margin }
	local function FloorAt (x, y) return FloorHeight (area, x, y) end
	local polygons = {}
	for _, prop in ipairs (props) do
		local silhouettes = ConvexSilhouette.ConvexSilhouettes (prop.convexes, prop.matrix, FloorAt, slab, body.half)
		for _, polygon in ipairs (silhouettes) do
			polygons [#polygons + 1] = polygon
		end
	end
	return Obstruction.JudgeFloor (area.id, Obstruction.CoverCells (grid, polygons), LinkSides (area))
end

local function SameList (a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a [i] ~= b [i] then return false end
	end
	return true
end

-- Whether two rasters free the same cells: the host places a position by its judgement's.
local function SameCells (a, b)
	if a.cols ~= b.cols or a.rows ~= b.rows then return false end
	for c = 1, a.cols do
		for r = 1, a.rows do
			if (a:Get (c, r) == nil) ~= (b:Get (c, r) == nil) then return false end
		end
	end
	return true
end

function SameRouting (a, b)
	if a == nil or b == nil then return a == b end
	if a.components ~= b.components or a.width ~= b.width then return false end
	for key, list in pairs (a.links) do
		if not (b.links [key] and SameList (list, b.links [key])) then return false end
	end
	for key in pairs (b.links) do
		if not a.links [key] then return false end
	end
	return true
end

function SameJudgement (a, b)
	if a == nil or b == nil then return a == b end
	return SameRouting (a, b) and SameCells (a.grid, b.grid)
end

function WhollyCovered (judgement) return judgement.components == 0 end

-- The tracker.

local Tracker = {}
Tracker.__index = Tracker

function New ()
	return setmetatable ({ props = {}, over = {}, judged = {} }, Tracker)
end

local function AscendingIds (set)
	local list = {}
	for id in pairs (set) do list [#list + 1] = id end
	sort (list)
	return list
end

function Tracker:LiftProp (key)
	local held = self.props [key]
	if not held then return {} end
	for id in pairs (held.areas) do
		local over = self.over [id]
		over [key] = nil
		if next (over) == nil then self.over [id] = nil end
	end
	self.props [key] = nil
	return AscendingIds (held.areas)
end

function Tracker:SettleProp (key, prop, ids)
	local marked = {}
	for _, id in ipairs (self:LiftProp (key)) do marked [id] = true end
	local areas = {}
	for _, id in ipairs (ids) do
		areas [id], marked [id] = true, true
		self.over [id] = self.over [id] or {}
		self.over [id] [key] = true
	end
	self.props [key] = { prop = prop, areas = areas }
	return AscendingIds (marked)
end

function Tracker:TrackedProp (key)
	local held = self.props [key]
	return held and held.prop
end

function Tracker:PropKeys ()
	local keys = {}
	for key in pairs (self.props) do keys [#keys + 1] = key end
	sort (keys)
	return keys
end

function Tracker:PropsOver (id)
	local props = {}
	for _, key in ipairs (AscendingIds (self.over [id] or {})) do props [#props + 1] = self.props [key].prop end
	return props
end

function Tracker:RecordJudgement (id, judgement)
	if SameJudgement (self.judged [id], judgement) then return false end
	self.judged [id] = judgement
	return true
end

function Tracker:JudgementOf (id) return self.judged [id] end
function Tracker:JudgedAreas () return AscendingIds (self.judged) end

function Tracker:Clear ()
	local judged = AscendingIds (self.judged)
	self.props, self.over, self.judged = {}, {}, {}
	return judged
end
