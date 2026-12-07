-- Fragment merging (navgenplus.merge): GMod's generator leaves a floor in slivers, and a route
-- across them zigzags from centre to centre. Linked areas that share a whole edge, have the
-- same attributes and lie on one plane join into one rectangle, greedily, up to MAX_EDGE on a
-- side; an area a ladder stands on keeps its shape.
local T = dofile ("tests/harness.lua")
local Merge = navgenplus.merge

local function Area (id, x0, y0, x1, y1, z, links)
	z = z or { nw = 0, ne = 0, se = 0, sw = 0 }
	return { id = id, lo = { x = x0, y = y0 }, hi = { x = x1, y = y1 }, z = z, attributes = 0, links = links or {} }
end

T.test ("two linked areas sharing a whole edge on one floor become one", function ()
	local plan = Merge.PlanMerges ({ Area (1, 0, 0, 50, 100, nil, { 2 }), Area (2, 50, 0, 100, 100, nil, { 1 }) })
	T.eq (#plan, 1)
	T.eq (plan [1].keep, 1, "the lower id kept")
	T.eq (plan [1].absorb [1], 2)
	T.eq (plan [1].lo.x,       0)
	T.eq (plan [1].hi.x,       100)
	T.eq (plan [1].hi.y,       100)
end)

T.test ("a row of slivers becomes one area, while it fits MAX_EDGE", function ()
	local areas = {}
	for i = 1, 4 do
		local links = {}
		if i > 1 then links [#links + 1] = i - 1 end
		if i < 4 then links [#links + 1] = i + 1 end
		areas [i] = Area (i, (i - 1) * 25, 0, i * 25, 100, nil, links)
	end
	local plan = Merge.PlanMerges (areas)
	T.eq (#plan,            1)
	T.eq (#plan [1].absorb, 3)
	T.eq (plan [1].hi.x,    100)
	local long = {}
	for i = 1, 30 do
		local links = {}
		if i > 1 then links [#links + 1] = i - 1 end
		if i < 30 then links [#links + 1] = i + 1 end
		long [i] = Area (i, (i - 1) * 25, 0, i * 25, 100, nil, links)
	end
	for _, merged in ipairs (Merge.PlanMerges (long)) do
		T.eq (merged.hi.x - merged.lo.x <= Merge.MAX_EDGE, true, "no side longer than MAX_EDGE")
	end
end)

T.test ("areas whose shared edges differ in length stay apart: the union is no rectangle", function ()
	T.eq (#Merge.PlanMerges ({ Area (1, 0, 0, 50, 100, nil, { 2 }), Area (2, 50, 0, 100, 80, nil, { 1 }) }), 0)
end)

T.test ("areas linked one way only, or not at all, stay apart", function ()
	T.eq (#Merge.PlanMerges ({ Area (1, 0, 0, 50, 100, nil, { 2 }), Area (2, 50, 0, 100, 100) }), 0)
	T.eq (#Merge.PlanMerges ({ Area (1, 0, 0, 50, 100), Area (2, 50, 0, 100, 100) }),             0)
end)

T.test ("areas of different attributes stay apart (a crouch area beside a standing one)", function ()
	local b = Area (2, 50, 0, 100, 100, nil, { 1 })
	b.attributes = 1
	T.eq (#Merge.PlanMerges ({ Area (1, 0, 0, 50, 100, nil, { 2 }), b }), 0)
end)

T.test ("one plane rising across both merges; a crease between them does not", function ()
	local function Z (a, b) return { nw = a, ne = b, se = b, sw = a } end
	local left = Area (1, 0, 0, 50, 100, Z (0, 10), { 2 })
	T.eq (#Merge.PlanMerges ({ left, Area (2, 50, 0, 100, 100, Z (10, 20), { 1 }) }), 1)
	T.eq (#Merge.PlanMerges ({ left, Area (2, 50, 0, 100, 100, Z (10, 10), { 1 }) }), 0)
end)

T.test ("the merged area's links are both areas', the two themselves left out", function ()
	local plan = Merge.PlanMerges ({ Area (1, 0, 0, 50, 100, nil, { 2, 9 }), Area (2, 50, 0, 100, 100, nil, { 1, 8 }), Area (8, 100, 0, 150, 50), Area (9, -50, 0, 0, 50) })
	local links = {}
	for _, id in ipairs (plan [1].links) do links [id] = true end
	T.eq (links [8] and links [9], true)
	T.eq (links [1] or links [2],  nil)
end)

T.test ("an area a ladder stands on keeps its shape", function ()
	local a = Area (1, 0, 0, 50, 100, nil, { 2 })
	a.ladders = true
	T.eq (#Merge.PlanMerges ({ a, Area (2, 50, 0, 100, 100, nil, { 1 }) }), 0)
end)

T.finish ()
