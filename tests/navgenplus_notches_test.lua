-- Wall notches (navgenplus.notches): GMod's generator samples the floor every 25 units and
-- stops short where a sample fails, so an area often ends a step or more before the wall or
-- pillar it runs along, and beside a pillar it can leave no floor at all, the only way past
-- over the pillar's top (case_corners' bend). A flat area's side grows a step at a time into
-- floor no area covers, while a walker stands all over the strip (the server's traces say),
-- and is linked both ways to the areas it comes to touch.
local T = dofile ("tests/harness.lua")
local Notches = navgenplus.notches

local function Area (id, x0, y0, x1, y1, z)
	z = z or 0
	return { id = id, lo = { x = x0, y = y0 }, hi = { x = x1, y = y1 }, z = { nw = z, ne = z, se = z, sw = z } }
end

-- A walker stands in a box when it lies in [x0, x1] x [y0, y1] (the floor there).
local function Floor (x0, y0, x1, y1)
	return function (lo, hi) return lo.x >= x0 and hi.x <= x1 and lo.y >= y0 and hi.y <= y1 end
end

local function ById (plan)
	local by = {}
	for _, grown in ipairs (plan) do by [grown.id] = grown end
	return by
end

T.test ("a side short of the wall grows a step at a time up to it", function ()
	-- floor from x 0 to 150; the area stops at 100
	local plan = ById (Notches.PlanNotches ({ Area (1, 0, 0, 100, 100) }, Floor (0, 0, 150, 100)))
	T.eq (plan [1] ~= nil, true)
	T.eq (plan [1].hi.x, 150, "two steps east")
	T.eq (plan [1].lo.x, 0)
	T.eq (plan [1].hi.y, 100)
end)

T.test ("it grows no further than MAX_GROW", function ()
	local plan = ById (Notches.PlanNotches ({ Area (1, 0, 0, 100, 100) }, Floor (-1000, -1000, 1000, 1000)))
	T.eq (plan [1].hi.x, 100 + Notches.MAX_GROW)
	T.eq (plan [1].lo.x, -Notches.MAX_GROW)
end)

T.test ("an area already at the wall is left out of the plan", function ()
	T.eq (#Notches.PlanNotches ({ Area (1, 0, 0, 100, 100) }, Floor (0, 0, 100, 100)), 0)
end)

T.test ("a strip another area covers, at a walkable height, is not grown into", function ()
	local areas = { Area (1, 0, 0, 100, 100), Area (2, 100, 0, 200, 100) }
	local plan = ById (Notches.PlanNotches (areas, Floor (0, 0, 200, 100)))
	T.eq (plan [1], nil)
	T.eq (plan [2], nil)
end)

T.test ("an area another storey up does not cover the floor beneath it", function ()
	local plan = ById (Notches.PlanNotches ({ Area (1, 0, 0, 100, 100), Area (2, 100, 0, 200, 100, 128) }, Floor (0, 0, 150, 100)))
	T.eq (plan [1].hi.x, 150)
end)

T.test ("grown up to another area, the two are linked both ways", function ()
	-- a gap of 50 between them, floor all through: case_corners' hole beside the pillar
	local areas = { Area (1, 0, 0, 100, 100), Area (2, 150, 0, 250, 100) }
	local plan = ById (Notches.PlanNotches (areas, Floor (0, 0, 250, 100)))
	local grown = plan [1]
	T.eq (grown.hi.x, 150, "up to the other, no further")
	T.eq (grown.links [1], 2)
	T.eq (plan [2], nil, "the other finds the gap filled")
end)

T.test ("a sloped area keeps its shape: growing it would bend its plane", function ()
	local area = Area (1, 0, 0, 100, 100)
	area.z.ne, area.z.se = 20, 20
	T.eq (#Notches.PlanNotches ({ area }, Floor (0, 0, 150, 100)), 0)
end)

T.test ("the strips asked about are a step deep, the side's whole length, at its height", function ()
	local asked = {}
	Notches.PlanNotches ({ Area (1, 0, 0, 100, 100, 64) }, function (lo, hi, z)
		asked [#asked + 1] = { lo = lo, hi = hi, z = z }
		return false
	end)
	T.eq (#asked, 4, "one a side")
	local east
	for _, a in ipairs (asked) do if a.lo.x == 100 then east = a end end
	T.eq (east.hi.x, 100 + Notches.STEP)
	T.eq (east.lo.y, 0)
	T.eq (east.hi.y, 100)
	T.eq (east.z,    64)
end)

T.finish ()
