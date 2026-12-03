-- The map's navigation mesh, generated and repaired on GMod's navmesh, for whichever gamemode
-- installs a host (navgenplus.host). GMod's generator walks out from seeds, and TF2 maps spawn
-- players at info_player_teamspawn, which it does not seed from, so every spawn point and
-- control point is a seed, as is every health and ammo pack: a map puts them where players are
-- meant to get, and some only by ways the generator cannot walk up (arena_watchtower's west
-- pipe, reached by logs too narrow for its 25-unit steps). It walks only what stands in place.
-- Existing hiding spots and ladder endpoints are seeds too; nav ladders are built from the map's
-- ladder entities (func_simpleladder too, which GMod spawns but its generator builds nothing
-- of), connected to the generated areas and saved after generation. A map's spawn doors, setup
-- gates and bridges (cp_steel's slide out to its last point as the others fall) stand shut or
-- drawn back: every door is unlocked, and opened, or closed when it is a floor (the host's
-- IsFloor: flat and wide, a bridge, laid out by closing it), spawn barriers are made passable,
-- and it begins once no door moves (or after DOOR_WAIT). The generator walks through every door
-- (Source's IsEntityWalkable), a laid bridge too, so each floor gets a stand-in it walks on: an
-- always-solid func_brush of the floor's own brush where it lies, gone with the map reset. What
-- a run needs of the game first (no rounds to close a door, nobody spawning) is the host's
-- Begin, put back by its Finish; meanwhile every spawn limit (sbox_max<kind>, one per cleanup
-- kind) is 0 so nothing new stands in its way. When it is done GMod has saved maps/<map>.nav,
-- the limits are put back, the map is reset (its doors and gates put back), and the one who
-- started it is told. The host's Progress follows each stage.
--
-- Once a mesh is loaded, and after a generation, the mesh is repaired where the generator left
-- it short: the map's ladders it lacks built (GMod's generator changes level once it has saved,
-- so a run's work after it is lost: they are built here), the mesh smoothed (Smooth: spiked corners,
-- wall notches, slivers), broken stairs made ramps (navgenplus.stairs),
-- the seams between areas linked where a walker crosses and sprint jumps laid across gaps a
-- running jump clears (navgenplus.gaps). A repair that changes the links runs the hook
-- NavGenPlusLinked: routes planned before may lack the ways just linked.
--
-- Usable() -> whether a mesh with areas is loaded
-- Masks() -> the host's { solid, brushes }
-- HullClearance(entity, mask) -> navgenplus.clearance's, for the entity's hull
-- LinkCrossable(a, b[, hullMins, hullMaxs]) -> whether a walker crosses the link from a into b
-- Bridge() -> sweeps the seams and the sprint jumps afresh
-- RepairStairs(done) -> the broken flights made ramps, then done()
-- Smooth(done) -> spiked corners, wall notches, holes and slivers smoothed once for each nav file
--   saved, then done(); Smoothed() -> whether this nav file was
-- BuildLadders() -> the map's ladders the mesh lacks built, saved; how many
-- Generate(ply) -> generates for ply (nil: the console) when the host allows; whether it started
-- Idle() -> generates for an idle server on a map with no mesh; whether it started
-- RebuildLadders(ply) -> the map's ladders built again over the mesh as it stands
-- OPENING, GENERATING, DONE: the stages the host's Progress is told
local Clearance, NavGaps, NavStairs = navgenplus.clearance, navgenplus.gaps, navgenplus.stairs
local Corners, Holes, Merge, Notches = navgenplus.corners, navgenplus.holes, navgenplus.merge, navgenplus.notches
local Host = navgenplus.host
local PairMap, Trajectory = world.pairmap, math.trajectory
local CurTime, GetConVar, IsValid, Vector = CurTime, GetConVar, IsValid, Vector
local ipairs, pairs, print, setmetatable, tonumber, tostring = ipairs, pairs, print, setmetatable, tonumber, tostring
local abs, huge, max, min, sqrt = math.abs, math.huge, math.max, math.min, math.sqrt
local format, match, lower = string.format, string.match, string.lower
local HasValue = table.HasValue
local cleanup, ents, file, game, hook, navmesh, timer, util = cleanup, ents, file, game, hook, navmesh, timer, util
local MASK_NPCSOLID_BRUSHONLY, NAV_MESH_STAIRS = MASK_NPCSOLID_BRUSHONLY, NAV_MESH_STAIRS
module ("navgenplus.mesh")

OPENING, GENERATING, DONE = "opening", "generating", "done"
LINKED = "NavGenPlusLinked"

local SEEDS = { "info_player_teamspawn", "info_player_start", "team_control_point", "item_healthkit_small",
	"item_healthkit_medium", "item_healthkit_full", "item_ammopack_small", "item_ammopack_medium", "item_ammopack_full" }
-- From where, and how far down, a seed's floor is looked for: a crouching
-- body's height over it (VEC_DUCK_HULL_MAX.z - 0.1) and DeathDrop.
local SEED_RISE = Vector (0, 0, 35.9)
local SEED_DROP = Vector (0, 0, 400)
local LADDER_CLASSES = { func_ladder = true, func_useableladder = true, info_ladder = true }
local SIMPLE_LADDER = "func_simpleladder"
local LADDER_WIDTH = 32
local LADDER_TOP_ADJUST = 128
local LADDER_DISMOUNT_REACH = 128
local LADDER_AREA_REACH = 128
-- How far off a ladder's brush its wall is looked for (GenerationStepSize).
local LADDER_WALL_STEP = 25
-- How far over its wall a ladder's upper floor is looked for.
local LADDER_OVER = 32
-- A ladder's foot this near a func_simpleladder's (across the ground, and in height) is its.
local SAME_FOOT = 32
local LADDERS_REBUILD = "navgenplus_ladders"
-- Seconds a removed ladder is waited for: it goes after the frame's timers, so
-- a timer of 0 would save it beside its replacement.
local LADDERS_REMOVED_WAIT = 0.5
local DOORS = { "func_door", "func_door_rotating", "prop_door_rotating" }
local BARRIERS = { "func_respawnroomvisualizer" }
local DOOR_WAIT = 60
local POLL = "navgenplus_generate"

-- func_door's m_toggle_state while opening or closing; prop_door_rotating's
-- m_eDoorState
local TOGGLE_MOVING = { [2] = true, [3] = true }
local PROP_DOOR_MOVING = { [1] = true, [3] = true }

local underWay = false

function Usable ()
	return navmesh.IsLoaded () and navmesh.GetNavAreaCount () > 0
end

function Masks ()
	return Host.Current ().Masks ()
end

function HullClearance (entity, mask)
	return Clearance.New (entity, mask, util.TraceHull, Vector)
end

-- The mesh's seams (navgenplus.gaps), linked both ways where a walker
-- crosses: the standard body's hull above step height sweeps across clear under the
-- clip masks, and finds floor (a clip brush counts) under the seam. Swept
-- GAP_BATCH a tick, to keep the tick short; once the map's mesh has loaded
-- and after a generation, since the links live only in memory.
local GAP_BATCH = 64
local GAP_TIMER = "navgenplus_gaps"
local STEP = Vector (0, 0, NavGaps.STEP_HEIGHT)
-- the floor under a seam is looked for under the feet, not the shoulders
local FLOOR_MINS, FLOOR_MAXS = Vector (-12, -12, 0), Vector (12, 12, 1)

-- The standard walker as the traces measure it (the host's Body): a seam a narrower box
-- crosses can be too narrow for the walkers' shoulders. Kept for the host it was read from.
local walker = setmetatable ({}, { __mode = "k" })

local function Walker ()
	local host = Host.Current ()
	local w = walker [host]
	if not w then
		local body = host.Body ()
		w =
		{
			crossMins = Vector (body.hullMin.x, body.hullMin.y, 0),
			crossMaxs = Vector (body.hullMax.x, body.hullMax.y, body.hullMax.z - NavGaps.STEP_HEIGHT),
			bodyMaxs = Vector (body.hullMax.x, body.hullMax.y, body.hullMax.z),
			jump = body.jump
		}
		walker [host] = w
	end
	return w
end

local function V (p) return Vector (p.x, p.y, p.z) end
local function Point (v) return { x = v.x, y = v.y, z = v.z } end

local function Crosses (from, to, mask)
	local w = Walker ()
	local across = util.TraceHull ({ start = from + STEP, endpos = to + STEP, mins = w.crossMins, maxs = w.crossMaxs, mask = mask })
	if across.Hit or across.StartSolid then return false end
	local middle = (from + to) / 2
	local below = util.TraceHull ({ start = middle + STEP, endpos = middle - STEP, mins = FLOOR_MINS, maxs = FLOOR_MAXS, mask = mask })
	return below.Hit and not below.StartSolid
end

-- Whether a walker crosses the link from area a into area b (a lane over
-- it): its lines across the opening (navgenplus.gaps' CrossingLines,
-- as a path may cross anywhere along it) clear at a step's, a waist's and a
-- chest's height under the clip masks' brushes (the map alone, not who
-- stands there), so a players' map's clip along a rail (a bullet passes it,
-- a player does not) refuses the drop past it the nav mesh links, and a
-- wall's end refuses the link the mesh draws past it beside a doorway.
-- Kept for the mesh (cleared as the gaps are bridged anew: after it loads
-- and is generated).
local CROSS_HEIGHTS = { NavGaps.STEP_HEIGHT + 2, 36, 60 }
-- The map as it stands for good: the world and the brushes that never move
-- (a window, a wall). Not a door, which opens, nor a spawn room's
-- visualizer, solid to the other team alone: the answer is kept.
local STATIC_BRUSHES = { func_brush = true, func_wall = true }
local function StaticMap (ent)
	return ent:IsWorld () or STATIC_BRUSHES [ent:GetClass ()] == true
end
-- How far down a drop's floor is looked for.
local FLOOR_DEPTH = 1000
-- each link's answer, by its two areas' ids: asked for every link a path
-- weighs, so looked up without building a key
local crossable = PairMap.New ()
-- the answers for an agent's hull, by its bounds and then the link: a NextBot's path asks
-- every link it weighs with its hull, and asks again on its next compute, so unkept each was
-- traced afresh, some 85 us a link
local crossableByHull = {}

local function HullMemo (mins, maxs)
	local key = mins.x .. " " .. mins.y .. " " .. mins.z .. " " .. maxs.x .. " " .. maxs.y .. " " .. maxs.z
	local memo = crossableByHull [key]
	if not memo then
		memo = PairMap.New ()
		crossableByHull [key] = memo
	end
	return memo
end

-- Whether the standard body fits, or a supplied agent hull fits, somewhere
-- along the opening (navgenplus.gaps' FitLines, middle first).
local function BodyFits (lo, hi, side, otherLo, otherHi, z, mask, hullMins, hullMaxs)
	local w = Walker ()
	local lines = NavGaps.FitLines (lo, hi, side, otherLo, otherHi, z)
	return Clearance.FitsLines (lines, hullMins or w.crossMins, hullMaxs or w.bodyMaxs, mask, util.TraceHull, Vector)
end

function LinkCrossable (a, b, hullMins, hullMaxs)
	local aId, bId = a:GetID (), b:GetID ()
	-- a sprint jump (BridgeSprintJumps) is the jumper's alone, which prices its own paths: the
	-- walkers asking here (bot players, HL2's routes, the lanes) cannot fly its arc
	if navmesh.GetSprintJump (aId, bId) then return false end
	local agentHull = hullMins ~= nil and hullMaxs ~= nil
	local memo = agentHull and HullMemo (hullMins, hullMaxs) or crossable
	local known = memo:Get (aId, bId)
	if known ~= nil then return known end
	-- across the side the link leaves by (filed on none: the side toward b),
	-- where b borders it
	local center = a:GetCenter ()
	local side = NavGaps.SideToward (Point (center), Point (b:GetCenter ()))
	for dir = 0, 3 do
		if HasValue (a:GetAdjacentAreasAtSide (dir), b) then side = dir break end
	end
	local extent, other = a:GetExtentInfo (), b:GetExtentInfo ()
	local lo, hi, otherLo, otherHi = Point (extent.lo), Point (extent.hi), Point (other.lo), Point (other.hi)
	-- heights where the areas meet, not at their centres: a ramp's centre
	-- stands well above or below its edge, which meets the next area flush
	local middleStart, middleFinish = NavGaps.CrossingLine (lo, hi, side, otherLo, otherHi, 0)
	local seamFrom, seamTo = a:GetZ (V (middleFinish)), b:GetZ (V (middleFinish))
	-- the lines run above the floor all along them
	local z = max (a:GetZ (V (middleStart)), seamFrom, seamTo)
	local mask = Masks ().brushes
	local clear = true
	for _, line in ipairs (NavGaps.CrossingLines (lo, hi, side, otherLo, otherHi, z)) do
		for _, h in ipairs (CROSS_HEIGHTS) do
			local up = Vector (0, 0, h)
			if util.TraceLine ({ start = V (line.start) + up, endpos = V (line.finish) + up, mask = mask, filter = StaticMap }).Hit then
				clear = false
				break
			end
		end
		if not clear then break end
	end
	if clear then
		local _, finish = NavGaps.CrossingLine (lo, hi, side, otherLo, otherHi, z)
		local floor = util.TraceLine ({ start = V (finish) + STEP, endpos = V (finish) - Vector (0, 0, FLOOR_DEPTH), mask = mask, filter = StaticMap })
		clear = NavGaps.FallsAway (seamFrom, seamTo, floor.Hit and floor.HitPos.z or nil)
	end
	clear = clear and BodyFits (lo, hi, side, otherLo, otherHi, z, mask, hullMins, hullMaxs)
	memo:Set (aId, bId, clear)
	return clear
end

-- The mesh's sprint jumps (navgenplus.gaps' SprintCandidates): gaps a running jump
-- crosses, as onto cp_steel's last point, linked one way where the standard body's hull sweeps
-- clear along the arc and finds floor at the landing, and laid for the jumpers
-- (navmesh.LaySprintJump: NextBot2's registry, base_nextbot2's sv_jumps). Candidates are
-- reckoned at SPRINT_RUN, a fast class's run: each bot then makes only those its own run and
-- jump carry. Swept GAP_BATCH a tick, after the seams.
local SPRINT_TIMER = "navgenplus_sprints"
local SPRINT_RUN, SPRINT_DROP, SPRINT_STEPS = 300, 200, 8

local function ArcClear (c, gravity, mask)
	local w = Walker ()
	local last, arc = V (c.from), Trajectory.New (c.from, c.to, c.flight, gravity)
	for i = 1, SPRINT_STEPS do
		local p = V (arc:At (i / SPRINT_STEPS))
		local tr = util.TraceHull ({ start = last + STEP, endpos = p + STEP, mins = w.crossMins, maxs = w.crossMaxs, mask = mask })
		if tr.Hit or tr.StartSolid then return false end
		last = p
	end
	local below = util.TraceHull ({ start = V (c.to) + STEP, endpos = V (c.to) - STEP, mins = FLOOR_MINS, maxs = FLOOR_MAXS, mask = mask })
	return below.Hit and not below.StartSolid
end

-- How far the floor goes on from p at its level along dir (a unit { x, y }), up to LEDGE_MAX:
-- stepped LEDGE_STEP at a time, then halved twice between the last floor and the first none.
-- Floor is a line traced down within a step of p's height, standable (gaps' SprintCandidates).
local LEDGE_STEP, LEDGE_MAX, LEDGE_UP = 4, 48, 0.7

local function FloorAt (p, along, dir, mask)
	local x, y = p.x + dir.x * along, p.y + dir.y * along
	local tr = util.TraceLine ({ start = Vector (x, y, p.z + NavGaps.STEP_HEIGHT),
		endpos = Vector (x, y, p.z - NavGaps.STEP_HEIGHT), mask = mask })
	return tr.Hit and not tr.StartSolid and tr.HitNormal.z >= LEDGE_UP
end

local function FloorReach (p, dir, mask)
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

local function BridgeSprintJumps (byId, areas)
	local gravity = GetConVar ("sv_gravity"):GetFloat ()
	local limits = { run = SPRINT_RUN, height = Walker ().jump, gravity = gravity, drop = SPRINT_DROP }
	local candidates = NavGaps.SprintCandidates (areas,
		function (id, x, y) return byId [id]:GetZ (Vector (x, y, 0)) end,
		function (from, to) return byId [from]:IsConnected (byId [to]) end, limits,
		function (p, dir) return FloorReach (p, dir, Masks ().brushes) end)
	local mask, next, laid = Masks ().brushes, 1, 0
	timer.Create (SPRINT_TIMER, 0, 0, function ()
		for i = next, min (next + GAP_BATCH - 1, #candidates) do
			local c = candidates [i]
			local a, b = byId [c.a], byId [c.b]
			if IsValid (a) and IsValid (b) and ArcClear (c, gravity, mask) then
				if not a:IsConnected (b) then a:ConnectTo (b) end
				navmesh.LaySprintJump (c)
				laid = laid + 1
			end
		end
		next = next + GAP_BATCH
		if next > #candidates then
			timer.Remove (SPRINT_TIMER)
			print (format ("Navigation mesh: laid %d of %d sprint jumps between areas", laid, #candidates))
			if laid > 0 then hook.Run (LINKED) end
		end
	end)
end

function Bridge ()
	timer.Remove (GAP_TIMER)
	timer.Remove (SPRINT_TIMER)
	navmesh.ClearSprintJumps ()
	crossable:Clear ()
	crossableByHull = {}
	Clearance.Clear ()
	if not Usable () then return end
	local byId, areas = {}, {}
	for i, area in ipairs (navmesh.GetAllNavAreas ()) do
		local extent = area:GetExtentInfo ()
		byId [area:GetID ()] = area
		areas [i] = { id = area:GetID (), lo = Point (extent.lo), hi = Point (extent.hi) }
	end
	local candidates = NavGaps.Candidates (areas,
		function (id, x, y) return byId [id]:GetZ (Vector (x, y, 0)) end,
		function (from, to) return byId [from]:IsConnected (byId [to]) end)
	local mask, next, linked = Masks ().brushes, 1, 0
	timer.Create (GAP_TIMER, 0, 0, function ()
		for i = next, min (next + GAP_BATCH - 1, #candidates) do
			local c = candidates [i]
			local a, b = byId [c.a], byId [c.b]
			if IsValid (a) and IsValid (b) and Crosses (V (c.from), V (c.to), mask) then
				if not a:IsConnected (b) then a:ConnectTo (b) end
				if not b:IsConnected (a) then b:ConnectTo (a) end
				linked = linked + 1
			end
		end
		next = next + GAP_BATCH
		if next > #candidates then
			timer.Remove (GAP_TIMER)
			print (format ("Navigation mesh: linked %d of %d seams between areas", linked, #candidates))
			-- routes planned before may lack the ways just linked
			if linked > 0 then hook.Run (LINKED) end
			BridgeSprintJumps (byId, areas)
		end
	end)
end

-- How far around a clip's bounds a flight's floors are looked for: the mesh's areas
-- stop short of a clip's end, and they stand up to a step or so off its height.
local STAIR_REACH = Vector (NavStairs.END_REACH, NavStairs.END_REACH, 32)
local CORNER_NW, CORNER_NE, CORNER_SE, CORNER_SW = 0, 1, 2, 3

local function StairArea (area)
	local extent, links = area:GetExtentInfo (), {}
	for i, other in ipairs (area:GetAdjacentAreas ()) do links [i] = other:GetID () end
	return
	{
		id = area:GetID (), lo = Point (extent.lo), hi = Point (extent.hi), links = links,
		z =
		{
			nw = area:GetCorner (CORNER_NW).z, ne = area:GetCorner (CORNER_NE).z,
			se = area:GetCorner (CORNER_SE).z, sw = area:GetCorner (CORNER_SW).z
		}
	}
end

-- The ramp a plan lays (navgenplus.stairs), in place of the fragments.
local function LayRamp (plan)
	local nw = Vector (plan.lo.x, plan.lo.y, plan.z.nw)
	local se = Vector (plan.hi.x, plan.hi.y, plan.z.se)
	local ramp = navmesh.CreateNavArea (nw, se)
	if not IsValid (ramp) then return false end
	ramp:SetCorner (CORNER_NW, nw)
	ramp:SetCorner (CORNER_NE, Vector (plan.hi.x, plan.lo.y, plan.z.ne))
	ramp:SetCorner (CORNER_SE, se)
	ramp:SetCorner (CORNER_SW, Vector (plan.lo.x, plan.hi.y, plan.z.sw))
	ramp:AddAttributes (NAV_MESH_STAIRS)
	for _, id in ipairs (plan.remove) do navmesh.GetNavAreaByID (id):Remove () end
	for _, id in ipairs (plan.connect) do
		local other = navmesh.GetNavAreaByID (id)
		ramp:ConnectTo (other)
		other:ConnectTo (ramp)
	end
	return true
end

-- The stairs the generator broke, by the map's slanted player clips, each made
-- one ramp; the mesh saved when any was, so a map is repaired once. An area
-- removed leaves the mesh a tick later, so the save and then done wait for it.
function RepairStairs (done)
	local brushes = Host.Current ().MapFile ({ "BRUSHES", "BRUSHSIDES", "PLANES" }).BRUSHES
	local slopes = NavStairs.Slopes (brushes)
	local repaired = 0
	for _, slope in ipairs (slopes) do
		local mins = Vector (slope.lo.x, slope.lo.y, slope.lo.z) - STAIR_REACH
		local maxs = Vector (slope.hi.x, slope.hi.y, slope.hi.z) + STAIR_REACH
		local areas = {}
		for i, area in ipairs (navmesh.FindInBox (mins, maxs)) do areas [i] = StairArea (area) end
		local plan = NavStairs.Plan (slope, areas)
		if plan and LayRamp (plan) then repaired = repaired + 1 end
	end
	print (format ("Navigation mesh: %d of %d clipped stairs repaired", repaired, #slopes))
	if repaired == 0 then return done () end
	timer.Simple (0, function ()
		navmesh.Save ()
		done ()
	end)
end

local function Tell (ply, text)
	if IsValid (ply) then ply:ChatPrint (text) else print (text) end
end

local function Each (classes, fn)
	for _, class in ipairs (classes) do
		for _, ent in ipairs (ents.FindByClass (class)) do fn (ent) end
	end
end

local function IsFloor (door)
	local mins, maxs = door:OBBMins (), door:OBBMaxs ()
	return Host.Current ().IsFloor ({ x = maxs.x - mins.x, y = maxs.y - mins.y, z = maxs.z - mins.z })
end

local function ParseVector (value)
	local x, y, z = match (value or "", "^%s*(%S+)%s+(%S+)%s+(%S+)%s*$")
	x, y, z = tonumber (x), tonumber (y), tonumber (z)
	if not x or not y or not z or x ~= x or y ~= y or z ~= z
		or abs (x) == huge or abs (y) == huge or abs (z) == huge then
		return nil
	end
	return Vector (x, y, z)
end

local function Cardinal (vector)
	if not vector then return nil end
	if abs (vector.x) >= abs (vector.y) and abs (vector.x) > 0 then
		return Vector (vector.x > 0 and 1 or -1, 0, 0)
	elseif abs (vector.y) > 0 then
		return Vector (0, vector.y > 0 and 1 or -1, 0)
	end
	return nil
end

local function ParseBounds (values)
	local function Coordinate (key)
		local value = tonumber (values [key])
		if not value or value ~= value or abs (value) == huge then return nil end
		return value
	end
	local minX, minY, minZ = Coordinate ("mins.x"), Coordinate ("mins.y"), Coordinate ("mins.z")
	local maxX, maxY, maxZ = Coordinate ("maxs.x"), Coordinate ("maxs.y"), Coordinate ("maxs.z")
	if not (minX and minY and minZ and maxX and maxY and maxZ) then return nil end
	local mins, maxs = Vector (minX, minY, minZ), Vector (maxX, maxY, maxZ)
	if mins.x > maxs.x or mins.y > maxs.y or mins.z >= maxs.z then return nil end
	return mins, maxs
end

local function BoundsDistance (pos, mins, maxs)
	local x = max (mins.x - pos.x, 0, pos.x - maxs.x)
	local y = max (mins.y - pos.y, 0, pos.y - maxs.y)
	local z = max (mins.z - pos.z, 0, pos.z - maxs.z)
	return sqrt (x * x + y * y + z * z)
end

local function BoundsDirection (mins, maxs, dismounts)
	local xSize, ySize = maxs.x - mins.x, maxs.y - mins.y
	local axis = xSize <= ySize and "x" or "y"
	local center = (mins [axis] + maxs [axis]) / 2
	local nearest, nearestDistance
	for _, pos in ipairs (dismounts) do
		local distance = BoundsDistance (pos, mins, maxs)
		if not nearestDistance or distance < nearestDistance then
			nearest, nearestDistance = pos, distance
		end
	end
	if not nearest or nearestDistance > LADDER_DISMOUNT_REACH then return nil end
	local offset = nearest [axis] - center
	if offset == 0 then return nil end
	if axis == "x" then return Vector (offset > 0 and 1 or -1, 0, 0) end
	return Vector (0, offset > 0 and 1 or -1, 0)
end

-- A ladder's facing with no dismount beside it (any plain CS map), as
-- CNavMesh::BuildLadders finds it: a line up each side of the brush, one step
-- off and clear of the floor and ceiling. The side that hits is its wall, and
-- it faces the other; both or neither says nothing.
local function WallFacing (mins, maxs)
	local axis = maxs.x - mins.x <= maxs.y - mins.y and "x" or "y"
	local center = Vector ((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, 0)
	local function Walled (sign)
		local from, to = Vector (center.x, center.y, mins.z + LADDER_WALL_STEP / 2), Vector (center.x, center.y, maxs.z - LADDER_WALL_STEP / 2)
		from [axis], to [axis] = center [axis] + sign * LADDER_WALL_STEP, center [axis] + sign * LADDER_WALL_STEP
		local trace = util.TraceLine ({ start = from, endpos = to, mask = MASK_NPCSOLID_BRUSHONLY })
		return trace.Hit or trace.StartSolid
	end
	local plus, minus = Walled (1), Walled (-1)
	if plus == minus then return nil end
	local away = plus and -1 or 1
	if axis == "x" then return Vector (away, 0, 0) end
	return Vector (0, away, 0)
end

-- func_simpleladder's Open (1 or -1: the side of its thin axis it is climbed from), read as the
-- map's keyvalues arrive: GMod spawns the class built in, so no Lua entity of the name reads it.
local opens = setmetatable ({}, { __mode = "k" })

hook.Add ("EntityKeyValue", "navgenplus_simpleladder", function (ent, key, value)
	if ent:GetClass () ~= SIMPLE_LADDER or lower (key) ~= "open" then return end
	local open = tonumber (value)
	opens [ent] = (open == 1 or open == -1) and open or nil
end)

-- A func_simpleladder as Valve's CNavMesh::BuildLadders makes it: up the face of its volume
-- it is climbed from (its Open, else the side away from its wall), centred across it.
local function SimpleLadder (ent)
	local mins, maxs = ent:WorldSpaceAABB ()
	local axis = maxs.x - mins.x <= maxs.y - mins.y and "x" or "y"
	local across = axis == "x" and "y" or "x"
	local open = opens [ent]
	if not open then
		local facing = WallFacing (mins, maxs)
		open = facing and facing [axis] or nil
	end
	local id = SIMPLE_LADDER .. " " .. ent:MapCreationID ()
	if not open then return { id = id } end
	local function At (z)
		local p = Vector (0, 0, z)
		p [axis], p [across] = open > 0 and maxs [axis] or mins [axis], (mins [across] + maxs [across]) / 2
		return p
	end
	local direction = Vector (0, 0, 0)
	direction [axis] = open
	return { top = At (maxs.z), bottom = At (mins.z), width = maxs [across] - mins [across], direction = direction, id = id }
end

local function SimpleLadders ()
	local ladders = {}
	for _, ent in ipairs (ents.FindByClass (SIMPLE_LADDER)) do ladders [#ladders + 1] = SimpleLadder (ent) end
	return ladders
end

local function Ladders ()
	local entities = Host.Current ().MapFile ({ "ENTITIES" }).ENTITIES
	local ladders, dismounts, records = {}, {}, {}
	for _, pairs in ipairs (entities) do
		local values = {}
		for _, pair in ipairs (pairs) do values [pair.key] = pair.value end
		if values.classname == "info_ladder_dismount" then
			local pos = ParseVector (values.origin)
			if pos then dismounts [#dismounts + 1] = pos end
		elseif LADDER_CLASSES [values.classname] then
			records [#records + 1] = values
		end
	end
	for _, values in ipairs (records) do
		if values.classname == "info_ladder" then
			local mins, maxs = ParseBounds (values)
			if mins and maxs then
				ladders [#ladders + 1] =
				{
					top = Vector ((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxs.z),
					bottom = Vector ((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, mins.z),
					width = max (maxs.x - mins.x, maxs.y - mins.y),
					direction = BoundsDirection (mins, maxs, dismounts) or WallFacing (mins, maxs),
					mins = mins,
					maxs = maxs,
					id = values.hammerid or values.targetname or values.classname
				}
			end
		end
	end
	for _, values in ipairs (records) do
		if values.classname == "func_ladder" or values.classname == "func_useableladder" then
			local first, second = ParseVector (values.point0), ParseVector (values.point1)
			if first and second and first.z ~= second.z then
				local top, bottom = first, second
				if top.z < bottom.z then top, bottom = bottom, top end
				local duplicatesBounds = false
				for _, ladder in ipairs (ladders) do
					if ladder.mins then
						local overlap = min (top.z, ladder.maxs.z) - max (bottom.z, ladder.mins.z)
						if overlap > 0 and BoundsDistance (Vector ((top.x + bottom.x) / 2, (top.y + bottom.y) / 2, (top.z + bottom.z) / 2), ladder.mins, ladder.maxs) <= LADDER_WIDTH then
							duplicatesBounds = true
							break
						end
					end
				end
				if not duplicatesBounds then
					local midpoint = (top + bottom) / 2
					local nearest, nearestDistance
					for _, pos in ipairs (dismounts) do
						local distance = pos:DistToSqr (midpoint)
						if not nearestDistance or distance < nearestDistance then
							nearest, nearestDistance = pos, distance
						end
					end
					ladders [#ladders + 1] =
					{
						top = top,
						bottom = bottom,
						direction = Cardinal (ParseVector (values.normal))
							or (nearestDistance and nearestDistance <= LADDER_DISMOUNT_REACH * LADDER_DISMOUNT_REACH
								and Cardinal (nearest - midpoint) or nil),
						id = values.hammerid or values.targetname or values.classname
					}
				end
			end
		end
	end
	for _, ladder in ipairs (SimpleLadders ()) do ladders [#ladders + 1] = ladder end
	return ladders
end

-- The floor under a map seed, as CNavMesh::FindGroundForNode finds it: from a
-- crouching body's height over it down a lethal fall; nil inside solid. The
-- engine keeps a seed's height, and TF2's spawns stand 16 units up: a seed
-- left there is a node in the air, raising a corner of the four areas round it.
local function SeedGround (pos)
	local floor = util.TraceLine ({ start = pos + SEED_RISE, endpos = pos - SEED_DROP, mask = MASK_NPCSOLID_BRUSHONLY })
	if floor.AllSolid then return nil end
	return floor.HitPos
end

local function AddWalkableSeeds (ladders)
	local up, count, hidingSpots = Vector (0, 0, 1), 0, 0
	local function Add (pos)
		navmesh.AddWalkableSeed (pos, up)
		count = count + 1
	end
	Each (
		SEEDS,
		function (ent)
			local ground = SeedGround (ent:GetPos ())
			if ground then Add (ground) end
		end
	)
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		for _, pos in ipairs (area:GetHidingSpots (255) or {}) do
			Add (pos)
			hidingSpots = hidingSpots + 1
		end
	end
	for _, ladder in ipairs (ladders) do
		if ladder.top then
			Add (ladder.top)
			Add (ladder.bottom)
		end
	end
	return count, hidingSpots
end

local function LadderArea (pos)
	local area = navmesh.GetNearestNavArea (pos, true, LADDER_AREA_REACH, false, false)
	if not IsValid (area) or area:GetClosestPointOnArea (pos):DistToSqr (pos) > LADDER_AREA_REACH * LADDER_AREA_REACH then
		return nil
	end
	return area
end

local function TopConnected (native)
	return IsValid (native:GetTopForwardArea ()) or IsValid (native:GetTopLeftArea ())
		or IsValid (native:GetTopRightArea ()) or IsValid (native:GetTopBehindArea ())
end

-- The area a ladder's foot stands on: the nearest below its middle, else, for
-- one hanging over a floor far beneath, the floor under it out from its wall.
local function FootArea (ladder, middle)
	local nearest = LadderArea (ladder.bottom)
	if IsValid (nearest) and nearest:GetCenter ().z < middle then return nearest end
	local out = ladder.direction
	local from = Vector (ladder.bottom.x + out.x * LADDER_OVER, ladder.bottom.y + out.y * LADDER_OVER, ladder.bottom.z)
	local floor = util.TraceLine ({ start = from, endpos = Vector (from.x, from.y, from.z - FLOOR_DEPTH), mask = MASK_NPCSOLID_BRUSHONLY })
	local beneath = LadderArea (floor.HitPos)
	if IsValid (beneath) and beneath:GetCenter ().z < middle then return beneath end
	return nil
end

-- The engine connects a ladder as it creates it, both ways, to the areas it
-- finds; those stand (the area nearest a foot can be a nook no body walks out
-- of), but for a foot above the ladder's middle, the floor over a hanging
-- ladder, which moves to the floor beneath. An end it left gets the nearest
-- area on that side of the middle: the upper floor looked for over the wall,
-- behind the ladder.
local function ConnectLadder (native, ladder)
	local middle = (ladder.top.z + ladder.bottom.z) / 2
	local bottom = native:GetBottomArea ()
	if not IsValid (bottom) or bottom:GetCenter ().z >= middle then
		local foot = FootArea (ladder, middle)
		if not foot then return false end
		if IsValid (bottom) then bottom:Disconnect (native) end
		native:ConnectTo (foot)
		foot:ConnectTo (native)
	end
	if not TopConnected (native) then
		local over = ladder.direction
		local top = LadderArea (Vector (ladder.top.x - over.x * LADDER_OVER, ladder.top.y - over.y * LADDER_OVER, ladder.top.z))
		if not IsValid (top) or top == native:GetBottomArea () or top:GetCenter ().z <= middle then return false end
		native:ConnectTo (top)
		top:ConnectTo (native)
	end
	return IsValid (native:GetBottomArea ()) and TopConnected (native)
end

local function CreateLadders (ladders)
	local created, skipped = 0, 0
	for _, ladder in ipairs (ladders) do
		if ladder.direction then
			local native = navmesh.CreateNavLadder (ladder.top, ladder.bottom, ladder.width or LADDER_WIDTH, ladder.direction, LADDER_TOP_ADJUST)
			if not IsValid (native) then
				skipped = skipped + 1
				print ("Navigation mesh: could not create ladder " .. ladder.id)
			elseif ConnectLadder (native, ladder) then
				created = created + 1
			else
				skipped = skipped + 1
				native:Remove ()
				print ("Navigation mesh: could not connect ladder " .. ladder.id .. " to nav areas")
			end
		else
			skipped = skipped + 1
			print ("Navigation mesh: ladder " .. ladder.id .. " has no cardinal facing direction")
		end
	end
	if created > 0 then navmesh.Save () end
	return created, skipped
end

-- The mesh's ladders' feet, found from its areas (GMod lists no ladders whole).
local function LadderFeet ()
	local feet, seen = {}, {}
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		for _, ladder in ipairs (area:GetLadders ()) do
			if not seen [ladder] then
				seen [ladder] = true
				feet [#feet + 1] = ladder:GetBottom ()
			end
		end
	end
	return feet
end

local function Stands (foot, ladder)
	return abs (foot.x - ladder.bottom.x) <= SAME_FOOT and abs (foot.y - ladder.bottom.y) <= SAME_FOOT
		and abs (foot.z - ladder.bottom.z) <= SAME_FOOT
end

-- GMod's generator changes level once it has saved the mesh, so a run's work after it is lost:
-- the map's ladders are built here, as the mesh loads, each the mesh lacks (none at its foot).
function BuildLadders ()
	local marks = Ladders ()
	if #marks == 0 then return 0 end
	local feet, missing = LadderFeet (), {}
	for _, ladder in ipairs (marks) do
		local found = false
		if ladder.bottom then
			for _, foot in ipairs (feet) do
				if Stands (foot, ladder) then
					found = true
					break
				end
			end
		end
		if not found then missing [#missing + 1] = ladder end
	end
	if #missing == 0 then return 0 end
	local created = CreateLadders (missing)
	print (format ("Navigation mesh: %d of %d missing ladders built", created, #missing))
	return created
end

local function AnyDoorMoving ()
	local moving = false
	Each (DOORS, function (door)
		if door:GetClass () == "prop_door_rotating" then
			moving = moving or PROP_DOOR_MOVING [door:GetInternalVariable ("m_eDoorState")] == true
		else
			moving = moving or TOGGLE_MOVING [door:GetInternalVariable ("m_toggle_state")] == true
		end
	end)
	return moving
end

-- Generates the mesh for ply (nil: the console; idle: an idle server's own run). Whether it
-- started.
local function Run (ply, idle)
	if underWay or navmesh.IsGenerating () then
		Tell (ply, "Navigation mesh: already being generated")
		return false
	end
	local host = Host.Current ()
	local began, resume = host.Begin (ply, idle)
	if not began then
		Tell (ply, "Navigation mesh: " .. resume)
		return false
	end
	local ladders = Ladders ()
	local seeds, hidingSpots = AddWalkableSeeds (ladders)
	underWay = true
	local limits = {}
	for _, kind in ipairs (cleanup.GetTable ()) do
		local limit = GetConVar ("sbox_max" .. kind)
		if limit then
			limits [limit] = limit:GetString ()
			limit:SetString ("0")
		end
	end
	Each (DOORS, function (door)
		door:Fire ("Unlock")
		door:Fire (IsFloor (door) and "Close" or "Open")
	end)
	Each (BARRIERS, function (barrier) barrier:SetNotSolid (true) end)
	local seedDetails = hidingSpots > 0 and (", including " .. hidingSpots .. " hiding spots") or ""
	local ladderDetails = #ladders > 0 and (", including endpoints of " .. #ladders .. " ladders") or ""
	Tell (ply, "Navigation mesh: opening " .. game.GetMap () .. "'s doors, then generating from " .. seeds
		.. " seeds" .. seedDetails .. ladderDetails .. "; this takes a few minutes")
	local started = CurTime ()
	host.Progress (OPENING)
	local giveUp, generating = started + DOOR_WAIT, false
	timer.Create (POLL, 1, 0, function ()
		if not generating then
			if AnyDoorMoving () and CurTime () < giveUp then return end
			generating = true
			Each (DOORS, function (door)
				if not IsFloor (door) then return end
				local standIn = ents.Create ("func_brush")
				standIn:SetModel (door:GetModel ())
				standIn:SetPos (door:GetPos ())
				standIn:SetAngles (door:GetAngles ())
				standIn:SetKeyValue ("Solidity", "2")
				standIn:Spawn ()
			end)
			navmesh.BeginGeneration ()
			host.Progress (GENERATING)
			return
		end
		if navmesh.IsGenerating () then return end
		timer.Remove (POLL)
		underWay = false
		local laddersCreated, laddersSkipped = CreateLadders (ladders)
		for limit, value in pairs (limits) do limit:SetString (value) end
		game.CleanUpMap ()
		host.Finish (resume)
		RepairStairs (Bridge)
		host.Progress (DONE, navmesh.GetNavAreaCount ())
		local ladderSummary = #ladders > 0 and (", " .. laddersCreated .. " ladders created, " .. laddersSkipped .. " skipped") or ""
		Tell (ply, "Navigation mesh: done, " .. navmesh.GetNavAreaCount () .. " areas" .. ladderSummary
			.. ", saved as maps/" .. game.GetMap () .. ".nav; the map was reset")
	end)
	return true
end

function Generate (ply)
	if not Host.Current ().Allowed (ply) then
		Tell (ply, "Navigation mesh: you may not generate it")
		return false
	end
	return Run (ply, false)
end

-- An idle server's own run, on a map with no mesh.
function Idle ()
	if Usable () or underWay or navmesh.IsGenerating () then return false end
	if not Run (nil, true) then return false end
	print ("Navigation mesh: the server is idle and " .. game.GetMap () .. " has none; generating one")
	return true
end

-- The map's ladders built again over the mesh as it stands, its areas kept and
-- the map not reset; saved, as a generation saves them. A ladder removed does
-- not go at once, its areas holding it till then, so the new ones wait.
function RebuildLadders (ply)
	if not Host.Current ().Allowed (ply) then
		Tell (ply, "Navigation mesh: you may not build its ladders")
		return
	end
	if underWay or navmesh.IsGenerating () then
		Tell (ply, "Navigation mesh: a generation is under way, and builds them")
		return
	end
	local removed = {}
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		for _, ladder in ipairs (area:GetLadders ()) do
			if not removed [ladder] then
				removed [ladder] = true
				ladder:Remove ()
			end
		end
	end
	timer.Create (LADDERS_REBUILD, LADDERS_REMOVED_WAIT, 1, function ()
		local ladders = Ladders ()
		local created, skipped = CreateLadders (ladders)
		Tell (ply, "Navigation mesh: " .. created .. " ladders built, " .. skipped .. " skipped of the map's " .. #ladders)
	end)
end

-- The mesh smoothed, as the generator should have left it: spiked corners put back onto the
-- floor (navgenplus.corners), flat areas grown out to the walls they stop short of
-- (navgenplus.notches: the floor beside a pillar the generator left none of), then the slivers
-- merged into rectangles (navgenplus.merge). Traced once for each mesh saved: the nav file's
-- time after the save is kept in data/navgenplus/<map>.txt, and a mesh saved since (a new
-- generation, an editor's) is smoothed again.
local SMOOTHED_DIR = "navgenplus"
local CORNER_NAMES = { nw = 0, ne = 1, se = 2, sw = 3 }
-- how far above and below a point its floor is looked for: a step
local FLOOR_REACH = 18
-- a strip's floor this far off the area's height, or nearer, is the area's floor
local STRIP_FLOOR = 4
-- the height a walker needs over a strip, from a step up
local HEADROOM = 72
local STANDABLE = 0.7

local function NavFile () return "maps/" .. game.GetMap () .. ".nav" end
local function Marker () return SMOOTHED_DIR .. "/" .. game.GetMap () .. ".txt" end

function Smoothed ()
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
	local w, at = Walker (), Vector (x, y, floor)
	local tr = util.TraceHull (
		{
			start = at, endpos = at, mask = mask,
			mins = Vector (w.crossMins.x, w.crossMins.y, NavGaps.STEP_HEIGHT), maxs = w.bodyMaxs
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

-- Smooths the mesh unless it was for this nav file, then done(); saved when anything changed.
-- An area removed leaves the mesh a tick later, so the save and done wait for it.
function Smooth (done)
	if Smoothed () then return done () end
	local mask = Masks ().brushes
	local corners = Corners.Plan (Models (), function (x, y, z) return Floor (x, y, z, mask) end)
	for _, plan in ipairs (corners) do
		local area = navmesh.GetNavAreaByID (plan.id)
		for name, index in pairs (CORNER_NAMES) do
			local corner = area:GetCorner (index)
			area:SetCorner (index, Vector (corner.x, corner.y, plan.z [name]))
		end
	end
	local models = {}
	for _, model in ipairs (Models ()) do
		if not model.ladders then models [#models + 1] = model end
	end
	local grown = Notches.Plan (models, function (lo, hi, z) return Clear (lo, hi, z, mask) end)
	for _, plan in ipairs (grown) do
		local area = navmesh.GetNavAreaByID (plan.id)
		Reshape (area, plan.lo, plan.hi, plan.z)
		for _, id in ipairs (plan.links) do Link (area, navmesh.GetNavAreaByID (id)) end
	end
	local function Stands (x, y, z) return Standable (x, y, z, mask) end
	local fills, created = Holes.Plan (Models (), Stands, Walker ().jump), {}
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
	local merged, absorbed = Merge.Plan (Models ()), 0
	for _, plan in ipairs (merged) do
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
	local said = "Navigation mesh: smoothed: %d corners put back, %d areas grown to the walls, %d laid in holes, %d merged into %d"
	print (format (said, #corners, #grown, #fills, absorbed + #merged, #merged))
	timer.Simple (0, function ()
		if #corners + #grown + #fills + #merged > 0 then navmesh.Save () end
		file.CreateDir (SMOOTHED_DIR)
		file.Write (Marker (), tostring (file.Time (NavFile (), "GAME")))
		done ()
	end)
end

-- GMod loads the mesh after the map's entities: the repairs wait for it, a
-- second at a time, up to NAV_LOAD_WAIT (a map without one never has it).
local NAV_LOAD_WAIT = 60

hook.Add ("InitPostEntity", "navgenplus_repair", function ()
	timer.Create (GAP_TIMER, 1, NAV_LOAD_WAIT, function ()
		if Usable () then
			timer.Remove (GAP_TIMER)
			BuildLadders ()
			Smooth (function () RepairStairs (Bridge) end)
		end
	end)
end)
