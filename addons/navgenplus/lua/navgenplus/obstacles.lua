-- The props over the nav areas, judged (docs/navgenplus-obstacles-plan.md §3, step 5): pure Lua
-- on plain tables, which navgenplus.mesh.obstacles feeds from GMod's navmesh and props. An area
-- is { id, lo, hi (its extent's corners, { x, y }), z = { nw, ne, se, sw } (its corners'
-- heights; north is lo.y, west lo.x, as Source's), ways }: each way { to (an area's id), how
-- (Source's NavTraverseType), lo, hi (a floor way's: its neighbour's extent) or at (another's:
-- its point, a ladder's foot or top, a jump's) }, the ways out of it and into it alike, each
-- named as the searches read it: out by Link (to, how), in by the way back.
--
-- Sides(area) -> Link -> its side, as navgenplus.obstruction's Judge takes them: a floor way's
--   the edge the two areas share on the area's side of it (where they share none, a drop, the
--   point of that edge nearest the neighbour), another way's its point held to the area. Two ways
--   under one key with different sides (a jump there and a jump back: Link reverses a jump to
--   itself) give it both; the same side twice is one. Refused: a how Source does not name, a
--   floor way without its neighbour's extent, another without its point
-- Floor(area, x, y) -> the height of the area's plane under (x, y), held to its extent
-- Judge(area, props, body, step) -> navgenplus.obstruction's judgement of the area: its floor
--   sampled every step from lo (as many cells each way as the extent holds, rounded, a cell at
--   least: every centre within it), each prop's silhouette (navgenplus.silhouette) taken over
--   the area's floor under the prop's own point (a prop at a ramp's top stands on the ramp
--   there, not at its middle) and covered. props: { convexes, matrix, at = { x, y } }s; body: { half, low, high }, the
--   walker's half-width and the slab its body fills over the floor
-- Same(a, b) -> whether two judgements (or none) route alike: their components, each link's and
--   the width; Wholly(judgement) -> whether the area has no free floor at all (no component): an
--   area whose links are all covered but whose floor is not stays a place a route may end
-- New() -> a tracker of which props stand over which areas, and of what was told of each:
--   tracker:Settle(key, prop, ids) -> the ids to judge again (those it left and those it came
--     to), ascending; tracker:Lift(key) -> its ids (none for a key not held); tracker:Tracked(key);
--     tracker:Keys() -> the keys held, ascending
--   tracker:Over(id) -> the props over an area, by their keys ascending
--   tracker:Record(id, judgement) -> whether it changed what was told (Same); nil clears it
--   tracker:Judgement(id), tracker:Judged() -> the ids with one, ascending
--   tracker:Clear() -> every id judged, ascending, all forgotten
local error, ipairs, next, pairs, tostring, type = error, ipairs, next, pairs, tostring, type
local setmetatable = setmetatable
local floor, max, min = math.floor, math.max, math.min
local sort = table.sort
local Cells = navgenplus.cells
local Obstruction = navgenplus.obstruction
local Silhouette = navgenplus.silhouette
module ("navgenplus.obstacles")

local GO_NORTH, GO_EAST, GO_SOUTH, GO_WEST = 0, 1, 2, 3

local function Clamp (value, low, high) return max (low, min (high, value)) end

local function Refuse (area, why)
	error ("navgenplus.obstacles: area " .. tostring (area.id) .. "'s way " .. why, 3)
end

-- The edge of the area on side how, shared with an extent from nlo to nhi: from and to.
local function Edge (area, how, nlo, nhi)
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

local function Alike (s, t)
	return s.from.x == t.from.x and s.from.y == t.from.y and s.to.x == t.to.x and s.to.y == t.to.y
end

function Sides (area)
	local sides = {}
	for _, way in ipairs (area.ways) do
		local how = way.how
		if type (how) ~= "number" or how < 0 or how >= Obstruction.TRAVERSE_TYPES or how % 1 ~= 0 then
			Refuse (area, "to " .. tostring (way.to) .. " is crossed by " .. tostring (how) .. ", no NavTraverseType")
		end
		local side
		if how <= GO_WEST then
			if not (way.lo and way.hi) then Refuse (area, "to " .. tostring (way.to) .. " has no lo and hi") end
			local from, to = Edge (area, how, way.lo, way.hi)
			side = { from = from, to = to }
		else
			if not way.at then Refuse (area, "to " .. tostring (way.to) .. " has no point") end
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
			for _, s in ipairs (list) do known = known or Alike (s, side) end
			if not known then list [#list + 1] = side end
			sides [key] = list [2] and list or list [1]
		end
	end
	return sides
end

function Floor (area, x, y)
	local lo, hi, z = area.lo, area.hi, area.z
	local w, h = hi.x - lo.x, hi.y - lo.y
	local u = w > 0 and Clamp ((x - lo.x) / w, 0, 1) or 0
	local v = h > 0 and Clamp ((y - lo.y) / h, 0, 1) or 0
	return z.nw * (1 - u) * (1 - v) + z.ne * u * (1 - v) + z.sw * (1 - u) * v + z.se * u * v
end

function Judge (area, props, body, step)
	local lo, hi = area.lo, area.hi
	-- as many cells each way as the extent holds, rounded: every centre within it, and a side on
	-- its far edge taken to the last of them
	local cols = max (1, floor ((hi.x - lo.x) / step + 0.5))
	local rows = max (1, floor ((hi.y - lo.y) / step + 0.5))
	local grid = Cells.New (lo, cols, rows, step, function (x, y) return Floor (area, x, y) end)
	local slab = { low = body.low, high = body.high }
	local polygons = {}
	for _, prop in ipairs (props) do
		local ground = Floor (area, prop.at.x, prop.at.y)
		for _, polygon in ipairs (Silhouette.Of (prop.convexes, prop.matrix, ground, slab, body.half)) do
			polygons [#polygons + 1] = polygon
		end
	end
	return Obstruction.Judge (area.id, Obstruction.Cover (grid, polygons), Sides (area))
end

local function SameList (a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a [i] ~= b [i] then return false end
	end
	return true
end

function Same (a, b)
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

function Wholly (judgement) return judgement.components == 0 end

-- The tracker.

local Tracker = {}
Tracker.__index = Tracker

function New ()
	return setmetatable ({ props = {}, over = {}, judged = {} }, Tracker)
end

local function Ascending (set)
	local list = {}
	for id in pairs (set) do list [#list + 1] = id end
	sort (list)
	return list
end

function Tracker:Lift (key)
	local held = self.props [key]
	if not held then return {} end
	for id in pairs (held.areas) do
		local over = self.over [id]
		over [key] = nil
		if next (over) == nil then self.over [id] = nil end
	end
	self.props [key] = nil
	return Ascending (held.areas)
end

function Tracker:Settle (key, prop, ids)
	local marked = {}
	for _, id in ipairs (self:Lift (key)) do marked [id] = true end
	local areas = {}
	for _, id in ipairs (ids) do
		areas [id], marked [id] = true, true
		self.over [id] = self.over [id] or {}
		self.over [id] [key] = true
	end
	self.props [key] = { prop = prop, areas = areas }
	return Ascending (marked)
end

function Tracker:Tracked (key)
	local held = self.props [key]
	return held and held.prop
end

function Tracker:Keys ()
	local keys = {}
	for key in pairs (self.props) do keys [#keys + 1] = key end
	sort (keys)
	return keys
end

function Tracker:Over (id)
	local props = {}
	for _, key in ipairs (Ascending (self.over [id] or {})) do props [#props + 1] = self.props [key].prop end
	return props
end

function Tracker:Record (id, judgement)
	if Same (self.judged [id], judgement) then return false end
	self.judged [id] = judgement
	return true
end

function Tracker:Judgement (id) return self.judged [id] end
function Tracker:Judged () return Ascending (self.judged) end

function Tracker:Clear ()
	local judged = Ascending (self.judged)
	self.props, self.over, self.judged = {}, {}, {}
	return judged
end
