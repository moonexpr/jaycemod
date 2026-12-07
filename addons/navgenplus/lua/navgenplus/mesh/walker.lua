-- The standard walker, as the traces over GMod's navmesh measure it: the host's Body (a TF2
-- player's hull and crouch jump) as the boxes swept across a seam, along a jump's arc and down
-- for a floor, kept for the host it was read from. What every part of the pipeline shares:
--   MeshUsable() -> whether a mesh with areas is loaded
--   TraceMasks() -> the host's { solid, brushes }: the masks walkers move under on this map
--   SweptBody() -> { crossMins, crossMaxs, bodyMaxs, jump }: the walker's hull above step height
--     (crossMins..crossMaxs), whole (crossMins..bodyMaxs), and the height its crouch jump clears
--   ToPoint(v) -> a Vector as a plain { x, y, z }, which the planners read; ToVector(p) back
--   CrossesSeam(from, to, mask) -> whether the hull sweeps across from one point to the other, a
--     step up, past doors and spawn room visualizers, and finds floor (a clip brush counts)
--     under the middle
--   BodyFits(lo, hi, side, otherLo, otherHi, z, mask[, hullMins, hullMaxs]) -> whether the
--     body (or the hull given) fits somewhere along the opening (navgenplus.gaps' FitLines)
--   ArcClear(candidate, gravity, mask) -> whether the hull sweeps clear along a sprint jump's
--     arc and finds floor at the landing
--   FloorReach(p, dir, mask) -> how far the floor goes on from p at its level along dir
--   STEP: a step's height, as a Vector up
--   REMOVED_WAIT: seconds an area or ladder removed is waited for before the mesh is saved or
--	 read again: it leaves the mesh after the frame's timers, so a timer of 0 still finds it
local Clearance, NavGaps = navgenplus.clearance, navgenplus.gaps
local Host = navgenplus.host
local Trajectory = math.trajectory

local Walker = {}
navgenplus.mesh = navgenplus.mesh or {}
navgenplus.mesh.walker = Walker

Walker.STEP = Vector (0, 0, NavGaps.STEP_HEIGHT)
Walker.REMOVED_WAIT = 0.5
local STEP = Walker.STEP
-- the floor under a seam is looked for under the feet, not the shoulders
local FLOOR_MINS, FLOOR_MAXS = Vector (-12, -12, 0), Vector (12, 12, 1)
-- How far the floor goes on from a point along a direction is looked for, up to LEDGE_MAX:
-- stepped LEDGE_STEP at a time, then halved twice between the last floor and the first none.
-- Floor is a line traced down within a step of the point's height, standable (gaps'
-- SprintCandidates).
local LEDGE_STEP, LEDGE_MAX, LEDGE_UP = 4, 48, 0.7
-- a sprint jump's arc, swept in this many pieces
local SPRINT_STEPS = 8

local bodies = setmetatable ({}, { __mode = "k" })

function Walker.MeshUsable ()
	return navmesh.IsLoaded () and navmesh.GetNavAreaCount () > 0
end

function Walker.TraceMasks ()
	return Host.CurrentHost ().TraceMasks ()
end

function Walker.SweptBody ()
	local host = Host.CurrentHost ()
	local body = bodies [host]
	if not body then
		local hull = host.WalkerHull ()
		body =
		{
			crossMins = Vector (hull.hullMin.x, hull.hullMin.y, 0),
			crossMaxs = Vector (hull.hullMax.x, hull.hullMax.y, hull.hullMax.z - NavGaps.STEP_HEIGHT),
			bodyMaxs = Vector (hull.hullMax.x, hull.hullMax.y, hull.hullMax.z),
			jump = hull.jump
		}
		bodies [host] = body
	end
	return body
end

function Walker.ToPoint (v) return { x = v.x, y = v.y, z = v.z } end
function Walker.ToVector (p) return Vector (p.x, p.y, p.z) end
local ToVector = Walker.ToVector

-- What a walker passes as the seams are swept: a door, which opens, and a spawn room's
-- visualizer, which stops the other team alone. Routes are told both as they stand (a gamemode's
-- blockers and spawn rooms), so neither keeps a seam unlinked.
local PASSED = { func_door = true, func_door_rotating = true, prop_door_rotating = true, func_respawnroomvisualizer = true }

local function Stops (ent) return not PASSED [ent:GetClass ()] end

function Walker.CrossesSeam (from, to, mask)
	local body = Walker.SweptBody ()
	local across = util.TraceHull ({ start = from + STEP, endpos = to + STEP, mins = body.crossMins, maxs = body.crossMaxs, mask = mask, filter = Stops })
	if across.Hit or across.StartSolid then return false end
	local middle = (from + to) / 2
	local below = util.TraceHull ({ start = middle + STEP, endpos = middle - STEP, mins = FLOOR_MINS, maxs = FLOOR_MAXS, mask = mask })
	return below.Hit and not below.StartSolid
end

-- Whether the standard body fits, or a supplied agent hull fits, somewhere
-- along the opening (navgenplus.gaps' FitLines, middle first).
function Walker.BodyFits (lo, hi, side, otherLo, otherHi, z, mask, hullMins, hullMaxs)
	local body = Walker.SweptBody ()
	local lines = NavGaps.FitLines (lo, hi, side, otherLo, otherHi, z)
	return Clearance.FitsLines (lines, hullMins or body.crossMins, hullMaxs or body.bodyMaxs, mask, util.TraceHull, Vector)
end

function Walker.ArcClear (c, gravity, mask)
	local body = Walker.SweptBody ()
	local last, arc = ToVector (c.from), Trajectory.New (c.from, c.to, c.flight, gravity)
	for i = 1, SPRINT_STEPS do
		local p = ToVector (arc:At (i / SPRINT_STEPS))
		local tr = util.TraceHull ({ start = last + STEP, endpos = p + STEP, mins = body.crossMins, maxs = body.crossMaxs, mask = mask })
		if tr.Hit or tr.StartSolid then return false end
		last = p
	end
	local below = util.TraceHull ({ start = ToVector (c.to) + STEP, endpos = ToVector (c.to) - STEP, mins = FLOOR_MINS, maxs = FLOOR_MAXS, mask = mask })
	return below.Hit and not below.StartSolid
end

local function FloorAt (p, along, dir, mask)
	local x, y = p.x + dir.x * along, p.y + dir.y * along
	local tr = util.TraceLine ({ start = Vector (x, y, p.z + NavGaps.STEP_HEIGHT),
		endpos = Vector (x, y, p.z - NavGaps.STEP_HEIGHT), mask = mask })
	return tr.Hit and not tr.StartSolid and tr.HitNormal.z >= LEDGE_UP
end

function Walker.FloorReach (p, dir, mask)
	local good = 0
	while good + LEDGE_STEP <= LEDGE_MAX and FloorAt (p, good + LEDGE_STEP, dir, mask) do good = good + LEDGE_STEP end
	if good + LEDGE_STEP > LEDGE_MAX then return good end
	local bad = good + LEDGE_STEP
	for _ = 1, 2 do
		local middle = (good + bad) / 2
		if FloorAt (p, middle, dir, mask) then good = middle else bad = middle end
	end
	return good
end
