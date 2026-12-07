-- Fragments merged. GMod's generator leaves a floor in slivers (its merge stops early), and a
-- route across them zigzags from one centre to the next. Areas linked both ways that share a
-- whole edge, have the same attributes and lie on one plane join into one rectangle, greedily
-- (the lowest id first, each with its lowest linked id), up to MAX_EDGE on a side; an area a
-- ladder stands on keeps its shape, as the ladder's ends are joined to it.
--
-- PlanMerges(areas) -> { { keep (the id kept), absorb (ids it takes in), lo, hi, z, links (the ids
--   the merged area leads to) } }. An area is { id, lo, hi, z = { nw, ne, se, sw }, attributes,
--   links (ids it leads to), ladders? }; nw is its lowest x and y, ne the highest x, sw the
--   highest y, se both.
local abs, ipairs, pairs, sort = math.abs, ipairs, pairs, table.sort
module ("navgenplus.merge")

MAX_EDGE = 400 -- no side of a merged area longer: a route still bends round what stands in it
PLANE = 1 -- heights this close lie on one plane
EDGE = 0.5 -- edges this close are one

local function Near (a, b) return abs (a - b) <= EDGE end

local function Lerp (a, b, t) return a + (b - a) * t end

-- The rectangle a and b make, first before second along axis, or nil: a whole shared edge, one
-- plane, no side over MAX_EDGE.
local function Join (first, second, axis)
	local across = axis == "x" and "y" or "x"
	if not Near (first.hi [axis], second.lo [axis]) then return nil end
	if not (Near (first.lo [across], second.lo [across]) and Near (first.hi [across], second.hi [across])) then return nil end
	local lo, hi = { x = first.lo.x, y = first.lo.y }, { x = second.hi.x, y = second.hi.y }
	if hi.x - lo.x > MAX_EDGE or hi.y - lo.y > MAX_EDGE then return nil end
	local a, b, t = first.z, second.z, (first.hi [axis] - first.lo [axis]) / (hi [axis] - lo [axis])
	local z
	if axis == "x" then
		z = { nw = a.nw, sw = a.sw, ne = b.ne, se = b.se }
		local top, bottom = Lerp (z.nw, z.ne, t), Lerp (z.sw, z.se, t)
		if abs (top - a.ne) > PLANE or abs (top - b.nw) > PLANE or abs (bottom - a.se) > PLANE or abs (bottom - b.sw) > PLANE then return nil end
	else
		z = { nw = a.nw, ne = a.ne, sw = b.sw, se = b.se }
		local left, right = Lerp (z.nw, z.sw, t), Lerp (z.ne, z.se, t)
		if abs (left - a.sw) > PLANE or abs (left - b.nw) > PLANE or abs (right - a.se) > PLANE or abs (right - b.ne) > PLANE then return nil end
	end
	return lo, hi, z
end

local function Merged (a, b)
	if a.ladders or b.ladders or a.attributes ~= b.attributes then return nil end
	if not (a.links [b.id] and b.links [a.id]) then return nil end
	for _, axis in ipairs ({ "x", "y" }) do
		local lo, hi, z = Join (a, b, axis)
		if lo then return lo, hi, z end
		lo, hi, z = Join (b, a, axis)
		if lo then return lo, hi, z end
	end
	return nil
end

local function Sorted (set)
	local list = {}
	for id in pairs (set) do list [#list + 1] = id end
	sort (list)
	return list
end

function PlanMerges (areas)
	local byId, ids = {}, {}
	for _, area in ipairs (areas) do
		local links = {}
		for _, id in ipairs (area.links or {}) do links [id] = true end
		byId [area.id] =
		{
			id = area.id, lo = area.lo, hi = area.hi, z = area.z, attributes = area.attributes or 0,
			ladders = area.ladders, links = links, absorb = {}
		}
		ids [#ids + 1] = area.id
	end
	sort (ids)
	local changed = true
	while changed do
		changed = false
		for _, id in ipairs (ids) do
			local a = byId [id]
			if a then
				for _, otherId in ipairs (Sorted (a.links)) do
					local b = byId [otherId]
					local lo, hi, z
					if b then lo, hi, z = Merged (a, b) end
					if lo then
						a.lo, a.hi, a.z = lo, hi, z
						for linked in pairs (b.links) do a.links [linked] = true end
						a.links [a.id], a.links [b.id] = nil, nil
						a.absorb [#a.absorb + 1] = b.id
						for _, absorbed in ipairs (b.absorb) do a.absorb [#a.absorb + 1] = absorbed end
						byId [b.id] = nil
						for _, other in pairs (byId) do
							if other.links [b.id] then
								other.links [b.id] = nil
								if other ~= a then other.links [a.id] = true end
							end
						end
						changed = true
						break
					end
				end
			end
		end
	end
	local plan = {}
	for _, id in ipairs (ids) do
		local a = byId [id]
		if a and #a.absorb > 0 then
			plan [#plan + 1] = { keep = a.id, absorb = a.absorb, lo = a.lo, hi = a.hi, z = a.z, links = Sorted (a.links) }
		end
	end
	return plan
end
