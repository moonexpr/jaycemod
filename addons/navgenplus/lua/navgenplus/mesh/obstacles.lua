-- The physics props over the mesh, judged (docs/navgenplus-obstacles-plan.md §3, step 5): the
-- GMod face of navgenplus.obstacles. Every mp_nav_obstacle_poll seconds it looks at each prop in
-- VPHYSICS: one that counts (Counts) and has settled (asleep, or its motion off) is kept over the
-- areas under it, and kept again when it settles somewhere else; one that wakes, stops counting
-- or goes is let go, and EntityRemoved lets one go at once (game.CleanUpMap runs it for each
-- prop it sweeps). Each area whose props changed is judged again over its props together, and a
-- judgement that changed is told: the host's Obstructed (id, judgement), nil once its last prop
-- has gone, and the hook NavGenPlusObstructed (OBSTRUCTED) with the same. A repair that changes
-- the links (NavGenPlusLinked) judges every judged area again, since its links are what a
-- judgement names. mp_nav_obstacles off lets every prop go.
--
-- Counts(ent, phys) -> whether a prop is judged: at least mp_nav_obstacle_mass, held by no
--   player, and what the host's Obstacle (ent, byClass) answers (without one, byClass: a
--   prop_physics*)
-- Settled(phys) -> asleep, or its motion off
-- Area(area) -> a CNavArea as navgenplus.obstacles' area: its extent, its corners' heights, its
--   ways out (by side, its ladders) and in (one-way connections into it, by its side)
-- Prop(ent, phys) -> a prop as navgenplus.obstacles takes it: its convexes (by its model, read
--   once), its matrix, its point
-- Under(ent) -> the ids of the areas a prop may stand over: its box grown by the walker's half
--   each way and down by its height
-- Poll() -> a look; Judge(ids) -> those areas judged again and told; Judgement(id), Judged()
-- Body() -> the walker as the planner takes it, { half, low, high }, from the host's Body
-- Blocks() -> NavGen+'s own Obstructed, for a host without one: the engine's flag marked on an
--   area wholly covered, and its own cleared when that ends, never one blocked before it, one
--   with NAV_MESH_NAV_BLOCKER or one under a func_nav_blocker (whose BlockNav clears every
--   block under it as it spawns: a block there would outlive nothing and lie meanwhile)
-- TIMER, OBSTRUCTED
local Convars = navgenplus.convars
local Host = navgenplus.host
local Links = navgenplus.mesh.links
local NavGaps = navgenplus.gaps
local Plan = navgenplus.obstacles
local Walker = navgenplus.mesh.walker

local Obstacles = {}
navgenplus.mesh.obstacles = Obstacles

Obstacles.TIMER = "navgenplus_obstacles"
Obstacles.OBSTRUCTED = "NavGenPlusObstructed"

-- Source's NavTraverseType and CNavLadder's directions.
local GO_WEST, GO_LADDER_UP, GO_LADDER_DOWN = 3, 4, 5
local LADDER_UP, LADDER_DOWN = 0, 1
local LADDER_HEADS = { "GetTopForwardArea", "GetTopLeftArea", "GetTopRightArea", "GetTopBehindArea" }
local NAV_MESH_NAV_BLOCKER = 0x80000000

local tracker = Plan.New ()
local convexes = {}

function Obstacles.Body ()
	local hull = Host.Current ().Body ()
	return { half = hull.hullMax.x, low = NavGaps.STEP_HEIGHT, high = hull.hullMax.z - hull.hullMin.z }
end

function Obstacles.Counts (ent, phys)
	if phys:GetMass () < Convars.OBSTACLE_MASS:GetFloat () or ent:IsPlayerHolding () then return false end
	local byClass = string.sub (ent:GetClass (), 1, 12) == "prop_physics"
	local host = Host.Current ()
	if host.Obstacle then return host.Obstacle (ent, byClass) == true end
	return byClass
end

function Obstacles.Settled (phys)
	return phys:IsAsleep () or not phys:IsMotionEnabled ()
end

local function Flat (v) return { x = v.x, y = v.y } end

-- Every ladder by the ids of the areas it joins, its foot's and its heads', whichever of them
-- lists it: GMod's ladder need not be listed by the area at its head (gm_construct's is not), and
-- the engine climbs into that area all the same. Keyed by the ladder's id: GMod hands a ladder
-- as a new userdata each time. A walk of every area (about 19 ms on 2000), so kept until the
-- links change (Links.LINKED, which NavGen+ runs for a ladder built too).
local ladderIndex = nil

function Obstacles.Ladders ()
	if ladderIndex then return ladderIndex end
	local by, seen = {}, {}
	local function Add (area, ladder)
		local id = area:GetID ()
		by [id] = by [id] or {}
		by [id] [#by [id] + 1] = ladder
	end
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		for _, side in ipairs ({ LADDER_UP, LADDER_DOWN }) do
			for _, ladder in ipairs (area:GetLaddersAtSide (side)) do
				local id = ladder:GetID ()
				if not seen [id] then
					seen [id] = true
					local foot = ladder:GetBottomArea ()
					if IsValid (foot) then Add (foot, ladder) end
					for _, head in ipairs (LADDER_HEADS) do
						local top = ladder [head] (ladder)
						if IsValid (top) then Add (top, ladder) end
					end
				end
			end
		end
	end
	ladderIndex = by
	return by
end

-- An area as the planner reads it: its ways out and in by side, and by every ladder it is a foot
-- or a head of (ladders: Ladders (), made once a batch; made here where not given).
function Obstacles.Area (area, ladders)
	ladders = ladders or Obstacles.Ladders ()
	local extent, ways = area:GetExtentInfo (), {}
	for how = 0, GO_WEST do
		for _, other in ipairs (area:GetAdjacentAreasAtSide (how)) do
			local e = other:GetExtentInfo ()
			ways [#ways + 1] = { to = other:GetID (), how = how, lo = Flat (e.lo), hi = Flat (e.hi) }
		end
		-- the way in from an area linked one way into this one is named by the way back: this side
		for _, other in ipairs (area:GetIncomingConnectionsAtSide (how)) do
			local e = other:GetExtentInfo ()
			ways [#ways + 1] = { to = other:GetID (), how = how, lo = Flat (e.lo), hi = Flat (e.hi) }
		end
	end
	local id = area:GetID ()
	for _, ladder in ipairs (ladders [id] or {}) do
		-- one removed since the index was made (a rebuild's) joins nothing
		local foot = IsValid (ladder) and ladder:GetBottomArea () or nil
		if IsValid (foot) and foot:GetID () == id then
			local at = Flat (ladder:GetBottom ())
			for _, head in ipairs (LADDER_HEADS) do
				local top = ladder [head] (ladder)
				if IsValid (top) then ways [#ways + 1] = { to = top:GetID (), how = GO_LADDER_UP, at = at } end
			end
		end
		for _, head in ipairs (LADDER_HEADS) do
			local top = ladder [head] (ladder)
			if IsValid (foot) and IsValid (top) and top:GetID () == id then
				ways [#ways + 1] = { to = foot:GetID (), how = GO_LADDER_DOWN, at = Flat (ladder:GetTop ()) }
			end
		end
	end
	local nw, ne, se, sw = area:GetCorner (0), area:GetCorner (1), area:GetCorner (2), area:GetCorner (3)
	return
	{
		id   = area:GetID (),
		lo   = Flat (extent.lo),
		hi   = Flat (extent.hi),
		z    = { nw = nw.z, ne = ne.z, se = se.z, sw = sw.z },
		ways = ways
	}
end

-- A model's convexes as the planner reads them, nil where its physics object is no mesh (a prop
-- made spherical, PhysicsInitSphere): asked of the physics object each time, the model's mesh
-- turned to the planner's points once.
local function Convexes (ent, phys)
	local raw = phys:GetMeshConvexes ()
	if raw == nil or #raw == 0 then return nil end
	local model = ent:GetModel ()
	local held = convexes [model]
	if held then return held end
	held = {}
	for i, convex in ipairs (raw) do
		local soup = {}
		for j, point in ipairs (convex) do soup [j] = { x = point.pos.x, y = point.pos.y, z = point.pos.z } end
		held [i] = soup
	end
	convexes [model] = held
	return held
end

-- A prop as the planner reads it, nil where it has no convexes (it is no obstacle); its floor read
-- under its box's centre, which a model's origin need not be over.
function Obstacles.Prop (ent, phys)
	local hull = Convexes (ent, phys)
	if hull == nil then return nil end
	return { convexes = hull, matrix = ent:GetWorldTransformMatrix ():ToTable (), at = Flat (ent:WorldSpaceCenter ()) }
end

function Obstacles.Under (ent)
	local body = Obstacles.Body ()
	local mins, maxs = ent:WorldSpaceAABB ()
	local grow = Vector (body.half, body.half, 0)
	local ids = {}
	for _, area in ipairs (navmesh.FindInBox (mins - grow - Vector (0, 0, body.high), maxs + grow)) do
		ids [#ids + 1] = area:GetID ()
	end
	return ids
end

local function Tell (id, judgement)
	local host = Host.Current ()
	local told = host.Obstructed or Obstacles.Default
	told (id, judgement)
	hook.Run (Obstacles.OBSTRUCTED, id, judgement)
end

function Obstacles.Judge (ids)
	local body, step = Obstacles.Body (), Convars.OBSTACLE_STEP:GetFloat ()
	local ladders = #ids > 0 and Obstacles.Ladders () or nil
	for _, id in ipairs (ids) do
		local area, props = navmesh.GetNavAreaByID (id), tracker:Over (id)
		local judgement = nil
		if IsValid (area) and #props > 0 then
			judgement = Plan.Judge (Obstacles.Area (area, ladders), props, body, step)
		end
		if tracker:Record (id, judgement) then Tell (id, judgement) end
	end
end

function Obstacles.Judgement (id) return tracker:Judgement (id) end
function Obstacles.Judged () return tracker:Judged () end

-- Whether a prop kept has not moved: a matrix the same to a hundredth.
local function Still (held, matrix)
	for r = 1, 3 do
		for c = 1, 4 do
			if math.abs (held.matrix [r] [c] - matrix [r] [c]) > 0.01 then return false end
		end
	end
	return true
end

function Obstacles.Poll ()
	if not Convars.OBSTACLES:GetBool () or not Walker.Usable () then
		local judged = tracker:Clear ()
		for _, id in ipairs (judged) do Tell (id, nil) end
		return
	end
	local seen, marked = {}, {}
	for _, ent in ipairs (ents.GetAll ()) do
		if ent:GetMoveType () == MOVETYPE_VPHYSICS then
			local phys = ent:GetPhysicsObject ()
			if IsValid (phys) and Obstacles.Settled (phys) and Obstacles.Counts (ent, phys) then
				local key = ent:EntIndex ()
				local held, matrix = tracker:Tracked (key), ent:GetWorldTransformMatrix ():ToTable ()
				if held and Still (held, matrix) then
					seen [key] = true
				else
					local prop = Obstacles.Prop (ent, phys)
					if prop then
						seen [key] = true
						local under = Obstacles.Under (ent)
						for _, id in ipairs (tracker:Settle (key, prop, under)) do marked [id] = true end
					end
				end
			end
		end
	end
	for _, key in ipairs (tracker:Keys ()) do
		if not seen [key] then
			for _, id in ipairs (tracker:Lift (key)) do marked [id] = true end
		end
	end
	local ids = {}
	for id in pairs (marked) do ids [#ids + 1] = id end
	table.sort (ids)
	Obstacles.Judge (ids)
end

-- NavGen+'s own Obstructed.
function Obstacles.Blocks ()
	local owned = {}
	return function (id, judgement)
		local area = navmesh.GetNavAreaByID (id)
		if not IsValid (area) then
			owned [id] = nil
			return
		end
		local covered = judgement ~= nil and Plan.Wholly (judgement)
		if covered and not owned [id] then
			if area:IsBlocked () or bit.band (area:GetAttributes (), NAV_MESH_NAV_BLOCKER) ~= 0 then return end
			local extent = area:GetExtentInfo ()
			for _, blocker in ipairs (ents.FindByClass ("func_nav_blocker")) do
				local mins, maxs = blocker:WorldSpaceAABB ()
				if mins.x <= extent.hi.x and maxs.x >= extent.lo.x and mins.y <= extent.hi.y and maxs.y >= extent.lo.y
					and mins.z <= extent.hi.z + 72 and maxs.z >= extent.lo.z then
					return
				end
			end
			area:MarkAsBlocked ()
			owned [id] = true
		elseif not covered and owned [id] then
			area:MarkAsUnblocked ()
			owned [id] = nil
		end
	end
end

Obstacles.Default = Obstacles.Blocks ()

hook.Add ("EntityRemoved", "moonexpr/navgenplus/obstacles", function (ent)
	Obstacles.Judge (tracker:Lift (ent:EntIndex ()))
end)

hook.Add (Links.LINKED, "moonexpr/navgenplus/obstacles", function ()
	-- the links changed, ladders among them: the index is made again by the next judgement
	ladderIndex = nil
	Obstacles.Judge (tracker:Judged ())
end)

timer.Create (Obstacles.TIMER, Convars.OBSTACLE_POLL:GetFloat (), 0, Obstacles.Poll)
