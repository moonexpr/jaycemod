-- The links between areas a walker crosses, and the ones the generator left out: the mesh's
-- seams (navgenplus.gaps' Candidates), linked both ways where the standard body sweeps across
-- clear under the clip masks and finds floor under the seam, and its sprint jumps
-- (SprintCandidates): gaps a running jump crosses, as onto cp_steel's last point, linked one way
-- where the hull sweeps clear along the arc and finds floor at the landing, and laid for the
-- jumpers (navmesh.LaySprintJump: NextBot2's registry, base_nextbot2's sv_jumps). Candidates
-- are reckoned at mp_nav_sprint_run, a fast class's run: each bot then makes only those its own
-- run and jump carry. Swept mp_nav_batch a tick, to keep the tick short, the seams then the
-- jumps, each reckoned on the mesh as it stands when its sweep starts; once the map's mesh has loaded and after a generation, since the links live only in
-- memory. A sweep that links anything runs the hook LINKED (NavGenPlusLinked): routes planned
-- before may lack the ways just linked.
--   Crossable(a, b[, hullMins, hullMaxs]) -> whether a walker crosses the link from area a into
--     area b (a lane over it): its lines across the opening (navgenplus.gaps' CrossingLines, as
--     a path may cross anywhere along it) clear at a step's, a waist's and a chest's height under
--     the clip masks' brushes (the map alone, not who stands there), so a players' map's clip
--     along a rail (a bullet passes it, a player does not) refuses the drop past it the nav mesh
--     links, and a wall's end refuses the link the mesh draws past it beside a doorway. Kept
--     for the mesh, by link and by hull (cleared as the gaps are bridged anew)
--   Bridge() -> sweeps the seams and the sprint jumps afresh, forgetting what was kept; the hook
--     RELINKING (NavGenPlusRelinking) runs first, for who keeps what it measured of the mesh
--   RELINKING, LINKED, GAP_TIMER, SPRINT_TIMER
local NavGaps = navgenplus.gaps
local Convars = navgenplus.convars
local Walker = navgenplus.mesh.walker
local PairMap = world.pairmap
local max, min = math.max, math.min
local format = string.format

local Links = {}
navgenplus.mesh.links = Links

Links.RELINKING = "NavGenPlusRelinking"
Links.LINKED = "NavGenPlusLinked"
Links.GAP_TIMER = "navgenplus_gaps"
Links.SPRINT_TIMER = "navgenplus_sprints"

local Point, ToVector, STEP = Walker.Point, Walker.ToVector, Walker.STEP
local CROSS_HEIGHTS = { NavGaps.STEP_HEIGHT + 2, 36, 60 }
-- The map as it stands for good: the world and the brushes that never move
-- (a window, a wall). Not a door, which opens, nor a spawn room's
-- visualizer, solid to the other team alone: the answer is kept.
local STATIC_BRUSHES = { func_brush = true, func_wall = true }
-- How far down a drop's floor is looked for.
local FLOOR_DEPTH = 1000

local function StaticMap (ent)
	return ent:IsWorld () or STATIC_BRUSHES [ent:GetClass ()] == true
end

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

function Links.Crossable (a, b, hullMins, hullMaxs)
	local aId, bId = a:GetID (), b:GetID ()
	-- a sprint jump is the jumper's alone, which prices its own paths: the walkers asking here
	-- (bot players, HL2's routes, the lanes) cannot fly its arc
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
		if table.HasValue (a:GetAdjacentAreasAtSide (dir), b) then side = dir break end
	end
	local extent, other = a:GetExtentInfo (), b:GetExtentInfo ()
	local lo, hi, otherLo, otherHi = Point (extent.lo), Point (extent.hi), Point (other.lo), Point (other.hi)
	-- heights where the areas meet, not at their centres: a ramp's centre
	-- stands well above or below its edge, which meets the next area flush
	local middleStart, middleFinish = NavGaps.CrossingLine (lo, hi, side, otherLo, otherHi, 0)
	local seamFrom, seamTo = a:GetZ (ToVector (middleFinish)), b:GetZ (ToVector (middleFinish))
	-- the lines run above the floor all along them
	local z = max (a:GetZ (ToVector (middleStart)), seamFrom, seamTo)
	local mask = Walker.Masks ().brushes
	local clear = true
	for _, line in ipairs (NavGaps.CrossingLines (lo, hi, side, otherLo, otherHi, z)) do
		for _, h in ipairs (CROSS_HEIGHTS) do
			local up = Vector (0, 0, h)
			if util.TraceLine ({ start = ToVector (line.start) + up, endpos = ToVector (line.finish) + up, mask = mask, filter = StaticMap }).Hit then
				clear = false
				break
			end
		end
		if not clear then break end
	end
	if clear then
		local _, finish = NavGaps.CrossingLine (lo, hi, side, otherLo, otherHi, z)
		local floor = util.TraceLine ({ start = ToVector (finish) + STEP, endpos = ToVector (finish) - Vector (0, 0, FLOOR_DEPTH), mask = mask, filter = StaticMap })
		clear = NavGaps.FallsAway (seamFrom, seamTo, floor.Hit and floor.HitPos.z or nil)
	end
	clear = clear and Walker.BodyFits (lo, hi, side, otherLo, otherHi, z, mask, hullMins, hullMaxs)
	memo:Set (aId, bId, clear)
	return clear
end

-- The mesh as it stands: its areas by id, and each { id, lo, hi } for navgenplus.gaps. Read
-- afresh for each sweep: an area a repair removed just before (Ramps, Smoothing) leaves the mesh
-- a tick after Bridge, which the sprint jumps, reckoned once the seams are swept, come after.
local function Snapshot ()
	local byId, areas = {}, {}
	for i, area in ipairs (navmesh.GetAllNavAreas ()) do
		local extent = area:GetExtentInfo ()
		byId [area:GetID ()] = area
		areas [i] = { id = area:GetID (), lo = Point (extent.lo), hi = Point (extent.hi) }
	end
	return byId, areas
end

-- How long the sprint jumps' search runs in a tick before it pauses for the next: a map's
-- thousands of areas try hundreds of thousands of pairs (koth_brazil's 884,010, 15 s at once).
local SEARCH_SECONDS_PER_TICK = 0.004

-- The links the sprint jumps made, { from, to } areas: undone as the jumps are cleared, or the
-- next search, which skips linked pairs, finds none of them again, and their links stay plain.
local sprintLinks = {}

local function UnlinkSprintJumps ()
	for _, link in ipairs (sprintLinks) do
		local a, b = link [1], link [2]
		-- an area a repair removed since has taken its links with it
		if IsValid (a) and IsValid (b) then a:Disconnect (b) end
	end
	sprintLinks = {}
end

-- The arcs of the candidates found, mp_nav_batch a tick, each clear one linked and laid.
local function LaySprintJumps (byId, candidates, gravity)
	local mask, batch, next, laid = Walker.Masks ().brushes, Convars.BATCH:GetInt (), 1, 0
	timer.Create (Links.SPRINT_TIMER, 0, 0, function ()
		for i = next, min (next + batch - 1, #candidates) do
			local c = candidates [i]
			local a, b = byId [c.a], byId [c.b]
			if IsValid (a) and IsValid (b) and Walker.ArcClear (c, gravity, mask) then
				if not a:IsConnected (b) then
					a:ConnectTo (b)
					sprintLinks [#sprintLinks + 1] = { a, b }
				end
				navmesh.LaySprintJump (c)
				laid = laid + 1
			end
		end
		next = next + batch
		if next > #candidates then
			timer.Remove (Links.SPRINT_TIMER)
			print (format ("Navigation mesh: laid %d of %d sprint jumps between areas", laid, #candidates))
			if laid > 0 then hook.Run (Links.LINKED) end
		end
	end)
end

-- The candidates are searched for SEARCH_SECONDS_PER_TICK a tick, the search pausing between
-- pairs, then their arcs swept (LaySprintJumps, on the same timer).
local function BridgeSprintJumps ()
	local byId, areas = Snapshot ()
	local gravity = GetConVar ("sv_gravity"):GetFloat ()
	local limits = { run = Convars.SPRINT_RUN:GetFloat (), height = Walker.Body ().jump, gravity = gravity, drop = Convars.SPRINT_DROP:GetFloat () }
	local deadline = 0
	local function pause ()
		if SysTime () >= deadline then coroutine.yield () end
	end
	local search = coroutine.create (function ()
		return NavGaps.SprintCandidates (areas,
			function (id, x, y) return byId [id]:GetZ (Vector (x, y, 0)) end,
			function (from, to) return byId [from]:IsConnected (byId [to]) end, limits,
			function (p, dir) return Walker.FloorReach (p, dir, Walker.Masks ().brushes) end,
			pause)
	end)
	timer.Create (Links.SPRINT_TIMER, 0, 0, function ()
		deadline = SysTime () + SEARCH_SECONDS_PER_TICK
		local ok, candidates = coroutine.resume (search)
		if not ok then
			timer.Remove (Links.SPRINT_TIMER)
			error (debug.traceback (search, candidates), 0)
		end
		if coroutine.status (search) == "dead" then LaySprintJumps (byId, candidates, gravity) end
	end)
end

function Links.Bridge ()
	timer.Remove (Links.GAP_TIMER)
	timer.Remove (Links.SPRINT_TIMER)
	UnlinkSprintJumps ()
	navmesh.ClearSprintJumps ()
	crossable:Clear ()
	crossableByHull = {}
	hook.Run (Links.RELINKING)
	if not Walker.Usable () then return end
	local byId, areas = Snapshot ()
	local candidates = NavGaps.Candidates (areas,
		function (id, x, y) return byId [id]:GetZ (Vector (x, y, 0)) end,
		function (from, to) return byId [from]:IsConnected (byId [to]) end)
	local mask, batch, next, linked = Walker.Masks ().brushes, Convars.BATCH:GetInt (), 1, 0
	timer.Create (Links.GAP_TIMER, 0, 0, function ()
		for i = next, min (next + batch - 1, #candidates) do
			local c = candidates [i]
			local a, b = byId [c.a], byId [c.b]
			if IsValid (a) and IsValid (b) and Walker.Crosses (ToVector (c.from), ToVector (c.to), mask) then
				if not a:IsConnected (b) then a:ConnectTo (b) end
				if not b:IsConnected (a) then b:ConnectTo (a) end
				linked = linked + 1
			end
		end
		next = next + batch
		if next > #candidates then
			timer.Remove (Links.GAP_TIMER)
			print (format ("Navigation mesh: linked %d of %d seams between areas", linked, #candidates))
			if linked > 0 then hook.Run (Links.LINKED) end
			BridgeSprintJumps ()
		end
	end)
end
