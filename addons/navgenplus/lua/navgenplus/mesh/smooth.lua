-- The mesh smoothed, as the generator should have left it: spiked corners put back onto the
-- floor (navgenplus.corners), flat areas grown out to the walls they stop short of
-- (navgenplus.notches: the floor beside a pillar the generator left none of), the holes its grid
-- missed filled (navgenplus.holes), then the slivers merged into rectangles (navgenplus.merge).
-- Traced once for each mesh saved: the nav file's time after the save is kept in
-- data/navgenplus/<map>.txt, and a mesh saved since (a new generation, an editor's) is smoothed
-- again.
--   SmoothMesh(done[, again]) -> smooths the mesh unless it was for this nav file (again: even so),
--     then done(); saved when anything changed. An area removed leaves the mesh after the
--     frame's timers, so the save and done wait Walker.REMOVED_WAIT for the slivers merged
--   MeshSmoothed() -> whether this nav file was
local Corners, Holes, Merge, Notches = navgenplus.corners, navgenplus.holes, navgenplus.merge, navgenplus.notches
local NavGaps = navgenplus.gaps
local Walker = navgenplus.mesh.walker
local abs = math.abs
local format = string.format

local Smoothing = {}
navgenplus.mesh.smooth = Smoothing

local Point = Walker.ToPoint
local MARKER_DIR = "navgenplus"
local CORNER_NAMES = { nw = 0, ne = 1, se = 2, sw = 3 }
-- how far above and below a point its floor is looked for: a step
local FLOOR_REACH = 18
-- a strip's floor this far off the area's height, or nearer, is the area's floor
local STRIP_FLOOR = 4
-- the height a walker needs over a strip, from a step up
local HEADROOM = 72
local STANDABLE = 0.7

local function NavFile () return "maps/" .. game.GetMap () .. ".nav" end
local function Marker () return MARKER_DIR .. "/" .. game.GetMap () .. ".txt" end

function Smoothing.MeshSmoothed ()
	return file.Read (Marker (), "DATA") == tostring (file.Time (NavFile (), "GAME"))
end

local function Model (area)
	local extent, links = area:GetExtentInfo (), {}
	for i, other in ipairs (area:GetAdjacentAreas ()) do links [i] = other:GetID () end
	return
	{
		id = area:GetID (), lo = Point (extent.lo), hi = Point (extent.hi), links = links,
		attributes = area:GetAttributes (), ladders = #area:GetLadders () > 0,
		z =
		{
			nw = area:GetCorner (0).z, ne = area:GetCorner (1).z,
			se = area:GetCorner (2).z, sw = area:GetCorner (3).z
		}
	}
end

local function Models ()
	local models = {}
	for i, area in ipairs (navmesh.GetAllNavAreas ()) do models [i] = Model (area) end
	return models
end

local function Floor (x, y, z, mask)
	local tr = util.TraceLine ({ start = Vector (x, y, z + FLOOR_REACH), endpos = Vector (x, y, z - FLOOR_REACH), mask = mask })
	if not tr.Hit or tr.StartSolid or tr.HitNormal.z < STANDABLE then return nil end
	return tr.HitPos.z
end

-- Whether a walker stands all over the strip: floor at the area's height at its corners and
-- middle, and nothing in the way above a step.
local function Clear (lo, hi, z, mask)
	local inset = 1
	local points = { { lo.x + inset, lo.y + inset }, { hi.x - inset, lo.y + inset }, { hi.x - inset, hi.y - inset },
		{ lo.x + inset, hi.y - inset }, { (lo.x + hi.x) / 2, (lo.y + hi.y) / 2 } }
	for _, p in ipairs (points) do
		local floor = Floor (p [1], p [2], z, mask)
		if not floor or abs (floor - z) > STRIP_FLOOR then return false end
	end
	local middle = Vector ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, z)
	local half = Vector ((hi.x - lo.x) / 2, (hi.y - lo.y) / 2, 0)
	local tr = util.TraceHull (
		{
			start = middle, endpos = middle, mask = mask,
			mins = Vector (-half.x, -half.y, NavGaps.STEP_HEIGHT), maxs = Vector (half.x, half.y, HEADROOM)
		}
	)
	return not (tr.Hit or tr.StartSolid)
end

-- Where the host's walker stands with its centre at x, y: its floor near z, and its body clear
-- above a step from there; the floor's height, or nil.
local function Standable (x, y, z, mask)
	local floor = Floor (x, y, z, mask)
	if not floor then return nil end
	local body, at = Walker.SweptBody (), Vector (x, y, floor)
	local tr = util.TraceHull (
		{
			start = at, endpos = at, mask = mask,
			mins = Vector (body.crossMins.x, body.crossMins.y, NavGaps.STEP_HEIGHT), maxs = body.bodyMaxs
		}
	)
	if tr.Hit or tr.StartSolid then return nil end
	return floor
end

local function Reshape (area, lo, hi, z)
	area:SetCorner (CORNER_NAMES.nw, Vector (lo.x, lo.y, z.nw))
	area:SetCorner (CORNER_NAMES.se, Vector (hi.x, hi.y, z.se))
	area:SetCorner (CORNER_NAMES.ne, Vector (hi.x, lo.y, z.ne))
	area:SetCorner (CORNER_NAMES.sw, Vector (lo.x, hi.y, z.sw))
end

local function Link (a, b)
	if not a:IsConnected (b) then a:ConnectTo (b) end
	if not b:IsConnected (a) then b:ConnectTo (a) end
end

local function PutBackCorners (mask)
	local plans = Corners.PlanCorners (Models (), function (x, y, z) return Floor (x, y, z, mask) end)
	for _, plan in ipairs (plans) do
		local area = navmesh.GetNavAreaByID (plan.id)
		for name, index in pairs (CORNER_NAMES) do
			local corner = area:GetCorner (index)
			area:SetCorner (index, Vector (corner.x, corner.y, plan.z [name]))
		end
	end
	return #plans
end

local function GrowNotches (mask)
	local models = {}
	for _, model in ipairs (Models ()) do
		if not model.ladders then models [#models + 1] = model end
	end
	local plans = Notches.PlanNotches (models, function (lo, hi, z) return Clear (lo, hi, z, mask) end)
	for _, plan in ipairs (plans) do
		local area = navmesh.GetNavAreaByID (plan.id)
		Reshape (area, plan.lo, plan.hi, plan.z)
		for _, id in ipairs (plan.links) do Link (area, navmesh.GetNavAreaByID (id)) end
	end
	return #plans
end

local function FillHoles (mask)
	local function Stands (x, y, z) return Standable (x, y, z, mask) end
	local fills, created = Holes.PlanFills (Models (), Stands, Walker.SweptBody ().jump), {}
	for i, plan in ipairs (fills) do
		local lo, hi = Vector (plan.lo.x, plan.lo.y, plan.z.nw), Vector (plan.hi.x, plan.hi.y, plan.z.se)
		local area = navmesh.CreateNavArea (lo, hi)
		Reshape (area, plan.lo, plan.hi, plan.z)
		created [i] = area
		for _, id in ipairs (plan.links) do Link (area, navmesh.GetNavAreaByID (id)) end
	end
	for i, plan in ipairs (fills) do
		for _, j in ipairs (plan.joins) do Link (created [i], created [j]) end
	end
	return #fills
end

-- The slivers merged; how many rectangles they became, and how many were taken into them.
local function MergeSlivers ()
	local plans, absorbed = Merge.PlanMerges (Models ()), 0
	for _, plan in ipairs (plans) do
		local keep, gone = navmesh.GetNavAreaByID (plan.keep), {}
		for _, id in ipairs (plan.absorb) do gone [id] = true end
		Reshape (keep, plan.lo, plan.hi, plan.z)
		for _, id in ipairs (plan.absorb) do
			local area = navmesh.GetNavAreaByID (id)
			for _, other in ipairs (area:GetAdjacentAreas ()) do
				if other ~= keep and not gone [other:GetID ()] and not keep:IsConnected (other) then keep:ConnectTo (other) end
			end
			for _, other in ipairs (area:GetIncomingConnections ()) do
				if other ~= keep and not gone [other:GetID ()] and not other:IsConnected (keep) then other:ConnectTo (keep) end
			end
			area:Remove ()
			absorbed = absorbed + 1
		end
	end
	return #plans, absorbed
end

function Smoothing.SmoothMesh (done, again)
	if Smoothing.MeshSmoothed () and not again then return done () end
	local mask = Walker.TraceMasks ().brushes
	local corners = PutBackCorners (mask)
	local grown = GrowNotches (mask)
	local filled = FillHoles (mask)
	local merged, absorbed = MergeSlivers ()
	local said = "Navigation mesh: smoothed: %d corners put back, %d areas grown to the walls, %d laid in holes, %d merged into %d"
	print (format (said, corners, grown, filled, absorbed + merged, merged))
	timer.Simple (Walker.REMOVED_WAIT, function ()
		if corners + grown + filled + merged > 0 then navmesh.Save () end
		file.CreateDir (MARKER_DIR)
		file.Write (Marker (), tostring (file.Time (NavFile (), "GAME")))
		done ()
	end)
end
