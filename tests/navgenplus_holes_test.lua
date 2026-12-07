-- Coverage holes (navgenplus.holes): GMod's generator samples every 25 units, so a strip a
-- walker fits through by less than a sample's width (dev_nb2_lake's case_corners: 48 beside a
-- pillar, a 32-wide walker) is meshed or not by where its grid fell, and two areas a step apart
-- meet only over the pillar's top or the long way round. Such a pair is found by its stretch,
-- the route through the mesh against the straight line, the gap sampled finely with the
-- walker's own traces, the free floor no area covers cut into rectangles, each on its plane,
-- linked; a fill that leaves the pair as far apart is not kept.
local T = dofile ("tests/harness.lua")
local Holes = navgenplus.holes

local CLIMB = 72

local function Area (id, x0, y0, x1, y1, z, links)
	z = z or 0
	return { id = id, lo = { x = x0, y = y0 }, hi = { x = x1, y = y1 }, z = { nw = z, ne = z, se = z, sw = z }, attributes = 0, links = links or {} }
end

-- Where a 32-wide walker's centre stands in a box, minus boxes it cannot stand in (an obstacle
-- grown by the walker's half width), the floor at height(x, y).
local function Standable (x0, y0, x1, y1, blocked, height)
	return function (x, y)
		if x < x0 or x > x1 or y < y0 or y > y1 then return nil end
		for _, b in ipairs (blocked or {}) do
			if x > b [1] and x < b [3] and y > b [2] and y < b [4] then return nil end
		end
		return height and height (x, y) or 0
	end
end

-- case_corners' bend: a corridor 112 wide (walls at y 0 and 112), a 32-square pillar at x 200
-- to 232, y 32 to 64; a 32-wide walker's centre stands from y 16 to 96, nowhere within 16 of
-- the pillar: north of it a band 16 wide, south of it none. The generator meshed both sides,
-- not the band: the two meet only over the pillar's top, 128 up.
local function Bend ()
	local west, east = Area (1, 0, 16, 176, 96, 0, { 3 }), Area (2, 256, 16, 400, 96, 0, { 3 })
	local top = Area (3, 200, 32, 232, 64, 128, { 1, 2 })
	return { west, east, top }, Standable (0, 16, 400, 96, { { 184, 16, 248, 80 } })
end

local function Contains (area, x, y)
	return x >= area.lo.x and x <= area.hi.x and y >= area.lo.y and y <= area.hi.y
end

-- Whether the plan's areas, with the old, join from and to on the level (no climb over CLIMB).
local function Joined (areas, plan, from, to)
	local nodes, byId = {}, {}
	for _, a in ipairs (areas) do
		nodes [#nodes + 1] = { area = a, links = {} }
		byId [a.id] = nodes [#nodes]
	end
	for _, a in ipairs (areas) do
		for _, id in ipairs (a.links) do table.insert (byId [a.id].links, byId [id]) end
	end
	for i, fill in ipairs (plan) do
		nodes [#nodes + 1] = { area = fill, links = {} }
		byId ["new" .. i] = nodes [#nodes]
	end
	for i, fill in ipairs (plan) do
		local node = byId ["new" .. i]
		for _, id in ipairs (fill.links) do
			table.insert (node.links,      byId [id])
			table.insert (byId [id].links, node)
		end
		for _, j in ipairs (fill.joins) do table.insert (node.links, byId ["new" .. j]) end
	end
	local seen, queue = { [byId [from]] = true }, { byId [from] }
	while #queue > 0 do
		local node = table.remove (queue, 1)
		if node == byId [to] then return true end
		for _, next in ipairs (node.links) do
			if not seen [next] and next.area.z.nw - node.area.z.nw <= CLIMB then
				seen [next] = true
				queue [#queue + 1] = next
			end
		end
	end
	return false
end

T.test ("the band beside a pillar the generator missed is filled, and the two sides join on the floor", function ()
	local areas, standable = Bend ()
	local plan = Holes.PlanFills (areas, standable, CLIMB)
	T.eq (#plan > 0, true)
	local covered = false
	for _, fill in ipairs (plan) do
		if Contains (fill, 216, 88) then covered = true end
	end
	T.eq (covered,                    true, "north of the pillar")
	T.eq (Joined (areas, plan, 1, 2), true, "west to east without the pillar's top")
end)

T.test ("no fill overlaps an area, nor stands where the walker cannot", function ()
	local areas, standable = Bend ()
	for _, fill in ipairs (Holes.PlanFills (areas, standable, CLIMB)) do
		for _, area in ipairs ({ areas [1], areas [2] }) do
			local dx = math.min (fill.hi.x, area.hi.x) - math.max (fill.lo.x, area.lo.x)
			local dy = math.min (fill.hi.y, area.hi.y) - math.max (fill.lo.y, area.lo.y)
			T.eq (dx > 0 and dy > 0, false, "overlaps area " .. area.id)
		end
		T.eq (fill.hi.y <= 96 + Holes.STEP / 2, true, "not into the wall")
	end
end)

T.test ("each fill is linked to the areas it touches, both sides of the band reached", function ()
	local areas, standable = Bend ()
	local linked = {}
	for _, fill in ipairs (Holes.PlanFills (areas, standable, CLIMB)) do
		for _, id in ipairs (fill.links) do linked [id] = true end
	end
	T.eq (linked [1] and linked [2], true)
	T.eq (linked [3], nil, "never the pillar's top")
end)

T.test ("a fill off the samples' grid is held off the area beside it", function ()
	local areas, standable = Bend ()
	-- a scrap of area in the band, its edges between the samples (laid from the pair's faces):
	-- a fill cut on the grid would reach 3 into it
	areas [4] = Area (4, 202, 84, 211, 96)
	local plan = Holes.PlanFills (areas, standable, CLIMB)
	T.eq (#plan > 0, true)
	for _, fill in ipairs (plan) do
		local dx = math.min (fill.hi.x, 211) - math.max (fill.lo.x, 202)
		local dy = math.min (fill.hi.y, 96) - math.max (fill.lo.y, 84)
		T.eq (dx > 0 and dy > 0, false, "into the scrap")
	end
end)

T.test ("an area a storey up over the band does not hide the floor beneath it", function ()
	local areas, standable = Bend ()
	areas [4] = Area (4, 150, 70, 280, 110, 128)
	local plan = Holes.PlanFills (areas, standable, CLIMB)
	T.eq (Joined (areas, plan, 1, 2), true)
end)

T.test ("a fill that would join neither (a pit between them) is not kept", function ()
	-- free floor all through, but 30 down: a fill there touches neither area on its level
	local west, east = Area (1, 0, 0, 100, 100), Area (2, 140, 0, 240, 100)
	local function Pit (x) return (x > 100 and x < 140) and -30 or 0 end
	T.eq (#Holes.PlanFills ({ west, east }, Standable (0, 0, 240, 100, nil, Pit), CLIMB), 0)
end)

T.test ("a fill over a plinth is split, each part's plane on its own floor", function ()
	-- a plinth 12 high from x 112 to 128 in the gap: no one plane holds it and the floor round it
	local function Plinth (x) return (x >= 112 and x < 128) and 12 or 0 end
	local west, east = Area (1, 0, 0, 100, 100), Area (2, 140, 0, 240, 100)
	local plan = Holes.PlanFills ({ west, east }, Standable (0, 0, 240, 100, nil, Plinth), CLIMB)
	T.eq (#plan > 1, true)
	for _, fill in ipairs (plan) do
		for x = fill.lo.x + Holes.STEP / 2, fill.hi.x, Holes.STEP do
			local z = fill.z.nw + (fill.z.ne - fill.z.nw) * (x - fill.lo.x) / (fill.hi.x - fill.lo.x)
			T.near (z, Plinth (x), Holes.SPIKE, "at x " .. x)
		end
	end
end)

T.test ("areas a route already joins closely are not looked at", function ()
	local west, east = Area (1, 0, 0, 100, 100, 0, { 2 }), Area (2, 120, 0, 220, 100, 0, { 1 })
	local asked = 0
	local plan = Holes.PlanFills ({ west, east }, function () asked = asked + 1 return 0 end, CLIMB)
	T.eq (#plan, 0)
	T.eq (asked, 0, "no traces spent")
end)

T.test ("areas either side of a wall stay apart: the walker stands nowhere between", function ()
	local west, east = Area (1, 0, 0, 100, 100), Area (2, 132, 0, 232, 100)
	local plan = Holes.PlanFills ({ west, east }, Standable (0, 0, 232, 100, { { 92, -100, 140, 200 } }), CLIMB)
	T.eq (#plan, 0)
end)

T.test ("an area a storey up is not paired with the floor beneath it", function ()
	local floor, balcony = Area (1, 0, 0, 100, 100, 0), Area (2, 120, 0, 220, 100, 128)
	local asked = 0
	Holes.PlanFills ({ floor, balcony }, function () asked = asked + 1 return 0 end, CLIMB)
	T.eq (asked, 0)
end)

T.test ("free floor reaching only one side is no repair, and is not kept", function ()
	-- the band ends in a wall short of the east area
	local west, east = Area (1, 0, 0, 100, 100), Area (2, 160, 0, 260, 100)
	local plan = Holes.PlanFills ({ west, east }, Standable (0, 0, 260, 100, { { 130, -100, 156, 200 } }), CLIMB)
	T.eq (#plan, 0)
end)

T.test ("a fill on a sloped floor takes the floor's plane", function ()
	local function Ramp (x) return x / 10 end
	local west = Area (1, 0, 0, 100, 100)
	west.z = { nw = 0, ne = 10, se = 10, sw = 0 }
	local east = Area (2, 140, 0, 240, 100)
	east.z = { nw = 14, ne = 24, se = 24, sw = 14 }
	local plan = Holes.PlanFills ({ west, east }, Standable (0, 0, 240, 100, nil, Ramp), CLIMB)
	T.eq (#plan > 0, true)
	for _, fill in ipairs (plan) do
		T.near (fill.z.nw, fill.lo.x / 10, 0.01, "nw on the ramp")
		T.near (fill.z.se, fill.hi.x / 10, 0.01, "se on the ramp")
	end
end)

T.test ("the samples asked are STEP apart, inside the gap and a margin round it", function ()
	local west, east = Area (1, 0, 0, 100, 100), Area (2, 140, 0, 240, 100)
	local xs = {}
	Holes.PlanFills ({ west, east }, function (x, y, z)
		xs [#xs + 1] = x
		T.eq (z, 0, "asked at the pair's height")
		return nil
	end, CLIMB)
	table.sort (xs)
	T.eq (#xs > 0,                     true)
	T.eq (xs [1] >= 100 - Holes.PAD,   true)
	T.eq (xs [#xs] <= 140 + Holes.PAD, true)
end)

T.finish ()
