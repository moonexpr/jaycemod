-- A prop's silhouette on the ground (navgenplus.convex_silhouette): each collision convex put in the
-- world, clipped to the slab the walker's body fills over the floor, hulled on its own, and grown
-- by the walker's half-width as the Minkowski sum with an axis-aligned square, so a free cell of
-- the raster is a place the walker's centre stands. docs/navgenplus-obstacles-plan.md §3.
local T = dofile ("tests/harness.lua")
local Cells = navgenplus.cells
local Obstruction = navgenplus.obstruction
local ConvexSilhouettes = navgenplus.convex_silhouette.ConvexSilhouettes

local SLAB, HALF = { low = 18, high = 72 }, 16
local IDENTITY = { { 1, 0, 0, 0 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0 }, { 0, 0, 0, 1 } }

-- A level floor at z: its height wherever it is asked.
local function Level (z) return function () return z end end
local LEVEL = Level (0)

-- A convex as GMod's GetMeshConvexes gives it: a triangle soup, three points a triangle.
local function Soup (points, faces)
	local soup = {}
	for _, face in ipairs (faces) do
		for _, i in ipairs (face) do
			local p = points [i]
			soup [#soup + 1] = { x = p [1], y = p [2], z = p [3] }
		end
	end
	return soup
end

-- A box from (x0, y0, z0) to (x1, y1, z1): 12 triangles, 36 points, its corners repeated.
local function Cuboid (x0, y0, z0, x1, y1, z1)
	local points =
	{
		{ x0, y0, z0 }, { x1, y0, z0 }, { x1, y1, z0 }, { x0, y1, z0 },
		{ x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 }
	}
	local faces =
	{
		{ 1, 3, 2 }, { 1, 4, 3 }, { 5, 6, 7 }, { 5, 7, 8 }, { 1, 2, 6 }, { 1, 6, 5 },
		{ 2, 3, 7 }, { 2, 7, 6 }, { 3, 4, 8 }, { 3, 8, 7 }, { 4, 1, 5 }, { 4, 5, 8 }
	}
	return Soup (points, faces)
end

-- How many polygons one convex unmoved, on a level floor at 0, gives.
local function CountAtOrigin (convex) return #ConvexSilhouettes ({ convex }, IDENTITY, LEVEL, SLAB, HALF) end

-- A pyramid on a square base at z0, half-width w, its apex at z1 over the centre.
local function Pyramid (w, z0, z1)
	local points = { { -w, -w, z0 }, { w, -w, z0 }, { w, w, z0 }, { -w, w, z0 }, { 0, 0, z1 } }
	return Soup (points, { { 1, 3, 2 }, { 1, 4, 3 }, { 1, 2, 5 }, { 2, 3, 5 }, { 3, 4, 5 }, { 4, 1, 5 } })
end

-- A matrix turning by yaw degrees about z and moving by (x, y, z), as VMatrix:ToTable gives one.
local function Placed (yaw, x, y, z)
	local c, s = math.cos (math.rad (yaw)), math.sin (math.rad (yaw))
	return { { c, -s, 0, x }, { s, c, 0, y }, { 0, 0, 1, z }, { 0, 0, 0, 1 } }
end

-- A polygon as text: its vertices to a thousandth, from the lowest x (then y), in its order.
local function Shape (polygon)
	local first = 1
	for i, p in ipairs (polygon) do
		local f = polygon [first]
		if p.x < f.x - 1e-9 or (math.abs (p.x - f.x) <= 1e-9 and p.y < f.y) then first = i end
	end
	local out = {}
	for k = 0, #polygon - 1 do
		local p = polygon [(first - 1 + k) % #polygon + 1]
		out [#out + 1] = string.format ("%.3f,%.3f", p.x, p.y)
	end
	return table.concat (out, " ")
end

local function Refused (fn)
	local ok = pcall (fn)
	return not ok
end

T.test ("a 40 box on the floor is its footprint grown by the walker's half-width", function ()
	local polygons = ConvexSilhouettes ({ Cuboid (-20, -20, 0, 20, 20, 40) }, IDENTITY, LEVEL, SLAB, HALF)
	T.eq (#polygons,            1)
	T.eq (Shape (polygons [1]), "-36.000,-36.000 36.000,-36.000 36.000,36.000 -36.000,36.000")
end)

T.test ("each polygon winds anticlockwise, with no point repeated and none in line", function ()
	local polygon = ConvexSilhouettes ({ Cuboid (-20, -20, 0, 20, 20, 40) }, IDENTITY, LEVEL, SLAB, HALF) [1]
	for i = 1, #polygon do
		local a, b, c = polygon [i], polygon [i % #polygon + 1], polygon [(i + 1) % #polygon + 1]
		local cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
		T.eq (cross > 1e-6, true, "a left turn at " .. i)
	end
end)

T.test ("a box yawed 45 degrees is the turned square's Minkowski sum, not its bounding box", function ()
	local polygon = ConvexSilhouettes ({ Cuboid (-20, -20, 0, 20, 20, 40) }, Placed (45, 0, 0, 0), LEVEL, SLAB, HALF) [1]
	local r = 20 * math.sqrt (2) + HALF
	T.eq (#polygon, 8)
	T.eq (
		Shape (polygon),
		Shape (
			{
				{ x = -r, y = -HALF }, { x = -HALF, y = -r }, { x = HALF, y = -r }, { x = r, y = -HALF },
				{ x = r, y = HALF }, { x = HALF, y = r }, { x = -HALF, y = r }, { x = -r, y = HALF }
			}
		)
	)
end)

T.test ("a box is placed by its matrix, and the slab stands on the floor given", function ()
	local polygons = ConvexSilhouettes ({ Cuboid (-20, -20, 0, 20, 20, 40) }, Placed (0, 100, 200, 50), Level (50), SLAB, HALF)
	T.eq (Shape (polygons [1]), "64.000,164.000 136.000,164.000 136.000,236.000 64.000,236.000")
	T.eq (#ConvexSilhouettes ({ Cuboid (-20, -20, 0, 20, 20, 40) }, Placed (0, 0, 0, 50), LEVEL, SLAB, HALF), 1)
	T.eq (#ConvexSilhouettes ({ Cuboid (-20, -20, 0, 20, 20, 10) }, Placed (0, 0, 0, 80), LEVEL, SLAB, HALF), 0, "above")
end)

T.test ("the slab stands on the floor under each point, so a sloping floor tilts it", function ()
	-- the floor falls 0.02 a unit toward +x; a seat's flat top at 17.7 is under the step where the
	-- floor is level with its centre, over it (18.5) at its low end: in the slab from x = 15 on
	local falling = function (x) return -0.02 * x end
	local polygons = ConvexSilhouettes ({ Cuboid (-40, -20, -10, 40, 20, 17.7) }, IDENTITY, falling, SLAB, HALF)
	T.eq (#polygons,            1)
	T.eq (Shape (polygons [1]), "-1.000,-36.000 56.000,-36.000 56.000,36.000 -1.000,36.000")
	local rising = function (x) return 0.02 * x end
	local mirrored = ConvexSilhouettes ({ Cuboid (-40, -20, -10, 40, 20, 17.7) }, IDENTITY, rising, SLAB, HALF)
	T.eq (Shape (mirrored [1]), "-56.000,-36.000 1.000,-36.000 1.000,36.000 -56.000,36.000", "the other way")
end)

T.test ("a 96-tall locker, no vertex in the slab, still fills it: its footprint", function ()
	local polygons = ConvexSilhouettes ({ Cuboid (-15, -10, 0, 15, 10, 96) }, IDENTITY, LEVEL, SLAB, HALF)
	T.eq (#polygons,            1)
	T.eq (Shape (polygons [1]), "-31.000,-26.000 31.000,-26.000 31.000,26.000 -31.000,26.000")
end)

T.test ("a plank lying flat under the step height is stepped over: no polygon", function ()
	T.eq (CountAtOrigin (Cuboid (-40, -10, 0, 40, 10, 4)), 0)
end)

T.test ("a prop whose top is the slab's foot, or whose bottom is its head, only touches: no polygon", function ()
	T.eq (CountAtOrigin (Cuboid (-20, -20, 0, 20, 20, 18)),   0, "18 tall: stepped onto")
	T.eq (CountAtOrigin (Cuboid (-20, -20, 72, 20, 20, 90)),  0, "its foot at the head")
	T.eq (CountAtOrigin (Cuboid (-20, -20, 0, 20, 20, 18.5)), 1, "a half past it counts")
end)

T.test ("a shelf wholly above the walker is walked under: no polygon", function ()
	T.eq (CountAtOrigin (Cuboid (-40, -10, 80, 40, 10, 90)), 0)
end)

T.test ("a box sunk into the floor counts by the part of it in the slab", function ()
	T.eq (CountAtOrigin (Cuboid (-20, -20, -20, 20, 20, 20)), 1, "its top in the slab")
	T.eq (CountAtOrigin (Cuboid (-20, -20, -20, 20, 20, 10)), 0, "its top under it")
end)

T.test ("a pyramid sunk into the floor is its cross-section at the slab's foot, not its base", function ()
	-- base half-width 40 at z -20, apex at z 60: at z 18 the half-width is 40 * (1 - 38 / 80) = 21
	local polygons = ConvexSilhouettes ({ Pyramid (40, -20, 60) }, IDENTITY, LEVEL, SLAB, HALF)
	T.eq (#polygons,            1)
	T.eq (Shape (polygons [1]), "-37.000,-37.000 37.000,-37.000 37.000,37.000 -37.000,37.000")
end)

T.test ("a U of three convexes is three polygons, its gap open once rasterised", function ()
	local u =
	{
		Cuboid (-60, -60, 0, -50, 60, 40), -- the left arm
		Cuboid (50, -60, 0, 60, 60, 40),   -- the right arm
		Cuboid (-60, -60, 0, 60, -50, 40)  -- the base
	}
	local polygons = ConvexSilhouettes (u, IDENTITY, LEVEL, SLAB, HALF)
	T.eq (#polygons, 3)
	local floor = Cells.New ({ x = -100, y = -100 }, 50, 50, 4, function () return 0 end)
	local free = Obstruction.CoverCells (floor, polygons)
	T.eq (free:Get (26, 26) ~= nil, true, "the cell at the U's middle, (2, 2), is free")
	T.eq (free:Get (26, 9),         nil,  "the base, at y -64 to -32 grown, is covered")
end)

T.test ("an arch's top above the slab leaves its two legs alone", function ()
	local arch =
	{
		Cuboid (-60, -10, 0, -40, 10, 100),
		Cuboid (40, -10, 0, 60, 10, 100),
		Cuboid (-60, -10, 100, 60, 10, 120)
	}
	local polygons = ConvexSilhouettes (arch, IDENTITY, LEVEL, SLAB, HALF)
	T.eq (#polygons,            2)
	T.eq (Shape (polygons [1]), "-76.000,-26.000 -24.000,-26.000 -24.000,26.000 -76.000,26.000")
	T.eq (Shape (polygons [2]), "24.000,-26.000 76.000,-26.000 76.000,26.000 24.000,26.000")
end)

T.test ("the real wood_crate001a, settled on the floor, is its footprint grown, its points repeated", function ()
	local convexes = {}
	for n, convex in ipairs (dofile ("tests/fixtures/wood_crate001a_convexes.lua")) do
		convexes [n] = {}
		for k, p in ipairs (convex) do convexes [n] [k] = { x = p [1], y = p [2], z = p [3] } end
	end
	-- its lowest point, -19.9458 in its space, on the floor
	local polygons = ConvexSilhouettes (convexes, Placed (0, 0, 0, 19.9458), LEVEL, SLAB, HALF)
	T.eq (#polygons,            1)
	T.eq (Shape (polygons [1]), "-36.027,-35.869 35.943,-35.869 35.943,35.880 -36.027,35.880")
	-- the walker's standing trace out from its centre (probe_trace.lua) hit it at 24 and was free
	-- at 40: the silhouette's edge lies between
	local east = -math.huge
	for _, p in ipairs (polygons [1]) do east = math.max (east, p.x) end
	T.eq (east > 24 and east < 40, true)
	T.eq (#ConvexSilhouettes (convexes, Placed (30, 0, 0, 19.9458), LEVEL, SLAB, HALF) [1], 8, "yawed, an octagon")
end)

T.test ("no convexes, no polygons", function ()
	T.eq (#ConvexSilhouettes ({}, IDENTITY, LEVEL, SLAB, HALF), 0)
end)

T.test ("a convex edge-on, flat in the ground's plane, grows to a strip; with no half, nothing", function ()
	-- a vertical sheet along x: its points project onto one line
	local sheet = Soup (
		{ { -20, 0, 0 }, { 20, 0, 0 }, { 20, 0, 40 }, { -20, 0, 40 } },
		{ { 1, 2, 3 }, { 1, 3, 4 } }
	)
	local polygons = ConvexSilhouettes ({ sheet }, IDENTITY, LEVEL, SLAB, HALF)
	T.eq (Shape (polygons [1]), "-36.000,-16.000 36.000,-16.000 36.000,16.000 -36.000,16.000")
	T.eq (#ConvexSilhouettes ({ sheet }, IDENTITY, LEVEL, SLAB, 0), 0, "a line covers no cell's centre")
end)

T.test ("a slab with no height, a half-width under zero, or a soup not of triangles is refused", function ()
	local box = Cuboid (-20, -20, 0, 20, 20, 40)
	T.eq (Refused (function () ConvexSilhouettes ({ box }, IDENTITY, LEVEL, { low = 72, high = 18 }, HALF) end), true)
	T.eq (Refused (function () ConvexSilhouettes ({ box }, IDENTITY, LEVEL, { low = 18, high = 18 }, HALF) end), true)
	T.eq (Refused (function () ConvexSilhouettes ({ box }, IDENTITY, LEVEL, SLAB, -1) end),                      true)
	T.eq (Refused (function () ConvexSilhouettes ({ { box [1], box [2] } }, IDENTITY, LEVEL, SLAB, HALF) end),   true)
end)

T.finish ()
