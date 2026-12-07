-- A prop's silhouette on the ground (docs/navgenplus-obstacles-plan.md §3), in centre-space: what
-- of each collision convex the walker's body would meet over the floor, grown by the walker's
-- half-width, so a cell whose centre it does not cover (navgenplus.obstruction's Cover) is one the
-- walker's centre may stand on. Source's hulls are axis-aligned boxes that never yaw, so the
-- growth is the Minkowski sum with an axis-aligned square, exactly: the hull of each point moved
-- to the square's four corners.
--
-- ConvexSilhouettes(convexes, matrix, floorAt, slab, half) -> { polygon, ... }: one polygon a convex that
--   reaches the slab, none for one that does not, in the convexes' order. Each convex is a
--   triangle soup of { x, y, z } points in the prop's space (GMod's PhysObj:GetMeshConvexes, its
--   points' pos), put in the world by matrix (rows { r1, r2, r3, t }, VMatrix:ToTable's); clipped
--   to the slab, a point's height over the floor under it (floorAt(x, y) -> z) from slab.low to
--   slab.high (the walker steps over what is under the low plane and walks under what is over the
--   high one, a convex only touching a plane included), so on a sloping floor the slab tilts with
--   it (where the floor is a plane a point's height is linear along an edge, so the crossings
--   are exact; the walker's flat hull reaching half over the slope is the caller's margin):
--   its points inside it and the points where
--   its edges cross either plane, so a locker taller than the slab, no vertex in it, fills it by
--   its upright edges; projected on the ground, grown by half and hulled once. A polygon is
--   { { x, y }, ... }, anticlockwise, no point repeated and none in line; a convex that grows to
--   no area (a sheet seen edge-on, with no half) gives none. The convexes are not hulled
--   together: a U keeps its gap, an arch whose top is over the slab its legs alone. Refused: a
--   slab with no height, a half under zero, a convex whose points are not whole triangles.
local error, ipairs, tostring = error, ipairs, tostring
local huge, max, min = math.huge, math.max, math.min
local sort = table.sort
module ("navgenplus.convex_silhouette")

-- How far from a straight line a hull's turn must be to count as one: points this near in line
-- with their neighbours, or as near each other, are one.
local EPSILON = 1e-6

-- A point of the prop's space in the world.
local function ToWorld (m, p)
	local a, b, c = m [1], m [2], m [3]
	return
	a [1] * p.x + a [2] * p.y + a [3] * p.z + a [4],
	b [1] * p.x + b [2] * p.y + b [3] * p.z + b [4],
	c [1] * p.x + c [2] * p.y + c [3] * p.z + c [4]
end

-- The ground points of a convex's part between the heights low and high over the floor
-- (floorAt(x, y)): its points between them, and where each edge of its triangles crosses either.
-- A convex that only touches the slab, its top at the low plane or its bottom at the high (within
-- EPSILON), has no part in it: the walker steps onto the one and passes under the other.
local function ClipToSlab (soup, m, floorAt, low, high)
	local out = {}
	local world = {}
	local top, bottom = -huge, huge
	for i, p in ipairs (soup) do
		local x, y, z = ToWorld (m, p)
		z = z - floorAt (x, y)
		world [i] = { x = x, y = y, z = z }
		top, bottom = max (top, z), min (bottom, z)
		if z >= low and z <= high then out [#out + 1] = { x = x, y = y } end
	end
	if top <= low + EPSILON or bottom >= high - EPSILON then return {} end
	for t = 1, #world, 3 do
		for k = 0, 2 do
			local a, b = world [t + k], world [t + (k + 1) % 3]
			for _, plane in ipairs ({ low, high }) do
				if (a.z - plane) * (b.z - plane) < 0 then
					local s = (plane - a.z) / (b.z - a.z)
					out [#out + 1] = { x = a.x + (b.x - a.x) * s, y = a.y + (b.y - a.y) * s }
				end
			end
		end
	end
	return out
end

local function Cross (o, a, b) return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) end

-- The convex hull, anticlockwise (Andrew's monotone chain): a point in line with its
-- neighbours, or repeated, is left out; fewer than three points is no hull.
local function ConvexHull (points)
	sort (points, function (a, b)
		if a.x ~= b.x then return a.x < b.x end
		return a.y < b.y
	end)
	local hull = {}
	local function Add (p)
		while #hull >= 2 and Cross (hull [#hull - 1], hull [#hull], p) <= EPSILON do hull [#hull] = nil end
		hull [#hull + 1] = p
	end
	for i = 1, #points do Add (points [i]) end
	local lower = #hull + 1
	for i = #points - 1, 1, -1 do
		while #hull >= lower and Cross (hull [#hull - 1], hull [#hull], points [i]) <= EPSILON do hull [#hull] = nil end
		hull [#hull + 1] = points [i]
	end
	hull [#hull] = nil -- the first point, closed again
	if #hull < 3 then return nil end
	return hull
end

function ConvexSilhouettes (convexes, matrix, floorAt, slab, half)
	if not (slab.low < slab.high) then
		local span = tostring (slab.low) .. " to " .. tostring (slab.high)
		error ("navgenplus.convex_silhouette: a slab from " .. span, 2)
	end
	if not (half >= 0) then error ("navgenplus.convex_silhouette: a half-width of " .. tostring (half), 2) end
	local polygons = {}
	for n, soup in ipairs (convexes) do
		if #soup % 3 ~= 0 then
			error ("navgenplus.convex_silhouette: convex " .. n .. " has " .. #soup .. " points, not whole triangles", 2)
		end
		local grown = {}
		for _, p in ipairs (ClipToSlab (soup, matrix, floorAt, slab.low, slab.high)) do
			grown [#grown + 1] = { x = p.x - half, y = p.y - half }
			grown [#grown + 1] = { x = p.x + half, y = p.y - half }
			grown [#grown + 1] = { x = p.x + half, y = p.y + half }
			grown [#grown + 1] = { x = p.x - half, y = p.y + half }
		end
		local hull = #grown > 0 and ConvexHull (grown)
		if hull then polygons [#polygons + 1] = hull end
	end
	return polygons
end
