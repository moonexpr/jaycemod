-- The gate to phase 2 (docs/navgenplus-obstacles-plan.md §3, "Measured, the gate to phase 2"):
-- props (a crate, a couch, a dumpster) dropped by a seeded draw across a map's narrow areas,
-- judged by NavGen+; pairs of areas drawn by the same seed, kept where the control route (no
-- parts) touches a judged area;
-- each routed by navsearch (exact) and by the engine's Path:Compute under base_nextbot2's Lua
-- cost and its check (Model.PricedInLua, Model.Checked), with the parts and again without.
-- Wrong: with parts, the engine refuses what navsearch routes, or its route is over 1.25 times
-- as long, and the same pair is not so already without parts. Apart from the gate, a stratum of
-- CUT_PAIRS pairs starting beside a cut area (one the props part, empty or close a link of),
-- whose control route crosses a cut area: where an engine with one parent an area could miss.
-- Pairs touching an area whose silhouette raster and traced raster part it differently are left
-- out and listed (§5.1). The two rasters are also counted cell by cell: covered by the silhouette
-- alone (over) and by the traces alone (under), each area with either listed; the silhouette
-- judged afresh from the props over the area then, and apart, how far the judgement NavGen+ kept
-- is from it (stale); traced against the props NavGen+ holds, the cells only a prop it does not
-- hold yet covers (one still awake) counted apart (untracked).
--
-- Run on the server (the Docker one: no NextBot2 binary, so the engine's cost is the Lua twin):
--   dt gmod/lua -f bench.lua, after setting NAVGENPLUS_GATE_ARGS = { seed, props, pairs,
--   cutPairs, unblock }
-- It runs over the ticks and writes data/navgenplus_gate/<map>_<seed>_<props>.json, its result also
-- the global NAVGENPLUS_GATE (status "running" until done); Watch.Emit ("navgenplus_gate").
local ARGS = NAVGENPLUS_GATE_ARGS or {}
local SEED, PROPS, PAIRS = ARGS.seed or 1, ARGS.props or 30, ARGS.pairs or 200
-- the stratum apart from the gate: pairs starting beside an area the props cut, where the
-- engine's one parent an area is put to the test (counted apart; the gate is the plan's draw)
local CUT_PAIRS = ARGS.cutPairs or 100
-- areas the map blocks (a setup gate's door: cp_dustbowl's) unblocked first, so the control
-- run's engine is not refused what navsearch's snapshot, which reads no blocks, routes
local UNBLOCK = ARGS.unblock == true
local MAX_DRAWS, LONGER, PLACE_TICKS = ARGS.draws or 20000, 1.25, 20
-- a crate, a couch, a dumpster: from one that rarely parts a corridor to one that shuts it
local MODELS =
{
	"models/props_junk/wood_crate001a.mdl",
	"models/props_c17/furniturecouch001a.mdl",
	"models/props_junk/trashdumpster01a.mdl"
}
local GO_LADDER_UP, GO_LADDER_DOWN = 4, 5
local LADDER_HEADS = { "GetTopForwardArea", "GetTopLeftArea", "GetTopRightArea", "GetTopBehindArea" }

local NavSearch, Obstruction, Cells = wetsands.navsearch, navgenplus.obstruction, navgenplus.cells
local Plan, Obstacles, Convars = navgenplus.obstacles, navgenplus.mesh.obstacles, navgenplus.convars
local Model = include ("entities/base_nextbot2/locomotion/sv_model.lua")
local Ground = wetsands.path.ground
local Pathfinder = graph.pathfinder

local result = { status = "running", map = game.GetMap (), seed = SEED, props = PROPS, pairs = PAIRS }
NAVGENPLUS_GATE = result

-- A seeded source of its own, so nothing else's draws move it (a Park-Miller generator).
local state = SEED % 2147483646 + 1
local function Random (low, high)
	state = state * 16807 % 2147483647
	return low + state % (high - low + 1)
end

local function Shuffled (list)
	local out = {}
	for i, v in ipairs (list) do out [i] = v end
	for i = #out, 2, -1 do
		local j = Random (1, i)
		out [i], out [j] = out [j], out [i]
	end
	return out
end

-- The areas in the mesh's largest piece, its links taken both ways.
local function LargestPiece ()
	local seen, best = {}, {}
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		if not seen [area:GetID ()] then
			local piece, queue = {}, { area }
			seen [area:GetID ()] = true
			while #queue > 0 do
				local a = table.remove (queue)
				piece [#piece + 1] = a
				local near = a:GetAdjacentAreas ()
				for _, b in ipairs (a:GetIncomingConnections ()) do near [#near + 1] = b end
				for _, b in ipairs (near) do
					if not seen [b:GetID ()] then
						seen [b:GetID ()] = true
						queue [#queue + 1] = b
					end
				end
			end
			if #piece > #best then best = piece end
		end
	end
	table.sort (best, function (a, b) return a:GetID () < b:GetID () end)
	return best
end

-- Narrow, flat, dry areas with ways on two sides at least: corridors and doorways.
local function Narrow (area)
	local e = area:GetExtentInfo ()
	local zs = { area:GetCorner (0).z, area:GetCorner (1).z, area:GetCorner (2).z, area:GetCorner (3).z }
	if math.max (unpack (zs)) - math.min (unpack (zs)) > 2 or area:IsUnderwater () then return false end
	local short, long = math.min (e.SizeX, e.SizeY), math.max (e.SizeX, e.SizeY)
	if short < 40 or short > 128 or long < 60 then return false end
	local sides = 0
	for how = 0, 3 do
		if #area:GetAdjacentAreasAtSide (how) > 0 then sides = sides + 1 end
	end
	return sides >= 2
end

-- The navsearch mesh, as sv_routes' NavMeshReady lays it: floor links by side, ladders.
local function SearchMesh ()
	local mesh, areas = NavSearch.Mesh (), navmesh.GetAllNavAreas ()
	for _, area in ipairs (areas) do
		local c = area:GetCenter ()
		mesh:Area (area:GetID (), c.x, c.y, c.z, area:GetAttributes () % 4294967296)
	end
	for _, area in ipairs (areas) do
		local id, c = area:GetID (), area:GetCenter ()
		for how = 0, 3 do
			for _, other in ipairs (area:GetAdjacentAreasAtSide (how)) do
				local rise = area:ComputeAdjacentConnectionHeightChange (other)
				mesh:Link (id, other:GetID (), other:GetCenter ():Distance (c), rise, how)
			end
		end
		for _, ladder in ipairs (area:GetLaddersAtSide (0)) do
			for _, head in ipairs (LADDER_HEADS) do
				local top = ladder [head] (ladder)
				if IsValid (top) then mesh:Ladder (id, top:GetID (), ladder:GetLength (), GO_LADDER_UP) end
			end
		end
		for _, ladder in ipairs (area:GetLaddersAtSide (1)) do
			local foot = ladder:GetBottomArea ()
			if IsValid (foot) then mesh:Ladder (id, foot:GetID (), ladder:GetLength (), GO_LADDER_DOWN) end
		end
	end
	mesh:Seal ()
	return mesh
end

-- A route's length over its areas' centres (one yardstick for both searches).
local function Length (ids)
	local total = 0
	for i = 2, #ids do
		local from, to = navmesh.GetNavAreaByID (ids [i - 1]), navmesh.GetNavAreaByID (ids [i])
		total = total + from:GetCenter ():Distance (to:GetCenter ())
	end
	return total
end

local function Touches (ids, set)
	for _, id in ipairs (ids or {}) do
		if set [id] then return true end
	end
	return false
end

-- The traced raster of a judged area (§5.1): a cell free where the walker's body, standing on
-- the floor's plane there, meets no physics prop; judged as the silhouette's raster is. The
-- world is left out: its walls are the mesh's own edges, which the silhouette does not model
-- (traced with them, two thirds of ctf_2fort's pairs read as a disagreement).
local function PropsOnly (ent) return ent:GetMoveType () == MOVETYPE_VPHYSICS end
local function Traced (area, body, step, mask, filter)
	local model = Obstacles.AreaShape (area)
	local lo, hi = model.lo, model.hi
	local cols = math.max (1, math.floor ((hi.x - lo.x) / step + 0.5))
	local rows = math.max (1, math.floor ((hi.y - lo.y) / step + 0.5))
	local mins, maxs = Vector (-body.half, -body.half, body.low), Vector (body.half, body.half, body.high)
	local grid = Cells.New (lo, cols, rows, step, function (x, y)
		local z = Plan.FloorHeight (model, x, y)
		local p = Vector (x, y, z)
		local tr = util.TraceHull (
			{
				start = p, endpos = p, mins = mins, maxs = maxs, mask = mask, ignoreworld = true,
				filter = filter or PropsOnly
			}
		)
		if tr.Hit or tr.StartSolid then return nil end
		return z
	end)
	return Obstruction.JudgeFloor (model.id, grid, Plan.LinkSides (model))
end

-- Whether two judgements part an area alike: components and each link's, the width aside.
local function Agree (a, b)
	if a.components ~= b.components then return false end
	for key, list in pairs (a.links) do
		local other = b.links [key]
		if not other or table.concat (list, ",") ~= table.concat (other, ",") then return false end
	end
	return true
end

-- The two rasters cell by cell (one extent, columns and rows, so one cell is one place): both
-- free, both covered, covered by the silhouette alone (over: a route refused that fits) and by
-- the traces alone (under: a route promised through a prop), added into tally.
local function TallyCells (silhouette, traced, tally)
	local a, b = silhouette.grid, traced.grid
	local over, under = 0, 0
	for c = 1, a.cols do
		for r = 1, a.rows do
			local free, clear = a:Get (c, r) ~= nil, b:Get (c, r) ~= nil
			if free and clear then
				tally.free = tally.free + 1
			elseif not free and not clear then
				tally.covered = tally.covered + 1
			elseif clear then
				over = over + 1
			else
				under = under + 1
			end
		end
	end
	tally.over, tally.under = tally.over + over, tally.under + under
	return over, under
end

-- NavGen+'s tracker, which mesh/obstacles keeps to itself: the props over an area now.
local function TrackerOf ()
	for i = 1, 16 do
		local name, value = debug.getupvalue (Obstacles.JudgementOf, i)
		if name == "tracker" then return value end
		if name == nil then break end
	end
	error ("navgenplus.mesh.obstacles' tracker is not JudgementOf's upvalue")
end

local function Mean (list)
	if #list == 0 then return nil end
	local sum = 0
	for _, v in ipairs (list) do sum = sum + v end
	return sum / #list
end

local function Run ()
	-- 1. the crates, dropped on a seeded draw of the narrow areas
	for _, ent in ipairs (ents.FindByClass ("prop_physics")) do
		if ent.navgenplusGate then ent:Remove () end
	end
	coroutine.yield ()
	local unblocked = 0
	if UNBLOCK then
		for _, area in ipairs (navmesh.GetAllNavAreas ()) do
			if area:IsBlocked (-2) then
				area:MarkAsUnblocked (-2)
				unblocked = unblocked + 1
			end
		end
	end
	result.unblocked = unblocked
	local piece = LargestPiece ()
	local narrow = {}
	for _, area in ipairs (piece) do
		if Narrow (area) then narrow [#narrow + 1] = area end
	end
	result.areas, result.piece, result.narrow = navmesh.GetNavAreaCount (), #piece, #narrow
	local crates = {}
	for i, area in ipairs (Shuffled (narrow)) do
		if i > PROPS then break end
		local crate = ents.Create ("prop_physics")
		crate:SetModel (MODELS [Random (1, #MODELS)])
		crate:SetPos (area:GetCenter () + Vector (0, 0, 40))
		-- along the area or across it, a little askew
		crate:SetAngles (Angle (0, Random (0, 1) * 90 + Random (-10, 10), 0))
		crate:Spawn ()
		crate.navgenplusGate = true
		crates [#crates + 1] = crate
	end
	-- 2. settled, and judged at the next looks
	local waited = 0
	while waited < 30 do
		local awake = 0
		for _, crate in ipairs (crates) do
			if IsValid (crate) and not crate:GetPhysicsObject ():IsAsleep () then awake = awake + 1 end
		end
		if awake == 0 then break end
		waited = waited + FrameTime ()
		coroutine.yield ()
	end
	local resume = CurTime () + 3 * Convars.OBSTACLE_POLL:GetFloat ()
	while CurTime () < resume do coroutine.yield () end
	local judged, judgements, cut, cuts = {}, {}, {}, {}
	for _, id in ipairs (Obstacles.JudgedAreas ()) do
		local judgement = Obstacles.JudgementOf (id)
		judged [id] = true
		judgements [#judgements + 1] = judgement
		local closed = judgement.components ~= 1
		for _, components in pairs (judgement.links) do closed = closed or #components == 0 end
		if closed then
			cut [id] = true
			cuts [#cuts + 1] = id
		end
	end
	result.cut = #cuts
	result.crates, result.judged, result.awake = #crates, #judgements, 0
	for _, crate in ipairs (crates) do
		if IsValid (crate) and not crate:GetPhysicsObject ():IsAsleep () then result.awake = result.awake + 1 end
	end
	-- 3. the silhouette against the traces, per judged area
	local body, step = Obstacles.WalkerBody (), Convars.OBSTACLE_STEP:GetFloat ()
	local mask = navgenplus.host.CurrentHost ().TraceMasks ().solid
	local disagree, disagreeing = {}, {}
	-- the silhouette judged afresh from the props over the area now; the judgement kept against it
	-- counted apart as stale (before d013f47a the tracker kept the first of two that routed alike)
	local tracker = TrackerOf ()
	local cells, inexact = { free = 0, covered = 0, over = 0, under = 0 }, {}
	local stale, staleAreas = { free = 0, covered = 0, over = 0, under = 0 }, {}
	local untracked = { free = 0, covered = 0, over = 0, under = 0 }
	local function Tracked (ent) return PropsOnly (ent) and tracker:TrackedProp (ent:EntIndex ()) ~= nil end
	for _, judgement in ipairs (judgements) do
		local area = navmesh.GetNavAreaByID (judgement.area)
		local traced = Traced (area, body, step, mask)
		local fresh = Plan.JudgeArea (Obstacles.AreaShape (area), tracker:PropsOver (judgement.area), body, step)
		-- the shape alone: traced against the props NavGen+ holds (one still awake it judges later)
		local held = Traced (area, body, step, mask, Tracked)
		local over, under = TallyCells (fresh, held, cells)
		TallyCells (held, traced, untracked)
		if over + under > 0 then
			inexact [#inexact + 1] = { area = judgement.area, over = over, under = under }
		end
		local kept, gained = TallyCells (judgement, fresh, stale)
		if kept + gained > 0 then
			staleAreas [#staleAreas + 1] = { area = judgement.area, covered = kept, free = gained }
		end
		if not Agree (judgement, traced) then
			disagree [judgement.area] = true
			disagreeing [#disagreeing + 1] =
			{
				area = judgement.area, silhouette = judgement.components, traced = traced.components
			}
		end
		coroutine.yield ()
	end
	result.disagreeing, result.cells, result.inexact = disagreeing, cells, inexact
	result.stale, result.staleAreas, result.untracked = stale, staleAreas, untracked.under
	-- 4. the searches' faces
	local parts = Obstruction.ToldParts (judgements)
	-- the snapshot's judgements, not NavGen+'s live ones: a prop settling meanwhile is no part
	local byId = {}
	for _, judgement in ipairs (judgements) do byId [judgement.area] = judgement end
	local function Component (id, pos)
		local j = byId [id]
		if not j then return NavSearch.ANY end
		return j:ComponentAt (pos.x, pos.y) or j:NearestComponent (pos.x, pos.y) or NavSearch.ANY
	end
	local mesh = SearchMesh ()
	local told = NavSearch.Told (mesh, { parts = parts })
	scripted_ents.Register (
		{
			Base = "base_nextbot", Type = "nextbot",
			RunBehaviour = function () while true do coroutine.yield () end end
		},
		"navgenplus_gate_probe"
	)
	local probe = ents.Create ("navgenplus_gate_probe")
	probe:SetModel ("models/player/kleiner.mdl")
	probe:SetPos (piece [1]:GetCenter () + Vector (0, 0, 8))
	probe:Spawn ()
	coroutine.yield ()
	local limits =
	{
		stepHeight = probe.loco:GetStepHeight (),
		jumpHeight = probe.loco:GetJumpHeight (),
		deathDropHeight = probe.loco:GetDeathDropHeight ()
	}
	result.limits = limits
	local function Search (start, goal, withParts)
		local began = SysTime ()
		local goalPos = navmesh.GetNavAreaByID (goal):GetCenter ()
		local s
		if withParts then
			-- navsearch's ends: none for an area not judged; a judged goal with no free floor no goal
			local ends = {}
			if byId [start] then ends.from = Component (start, navmesh.GetNavAreaByID (start):GetCenter ()) end
			if byId [goal] then
				ends.to = Component (goal, goalPos)
				if ends.to == NavSearch.ANY then return false, nil, SysTime () - began end
			end
			s = NavSearch.New (mesh, Ground, limits, {}, start, goal, goalPos, 1e9, told, nil, ends)
		else
			s = NavSearch.New (mesh, Ground, limits, {}, start, goal, goalPos, 1e9)
		end
		while s.status == Pathfinder.RUNNING do s:Step (1e9) end
		local found = s.status == Pathfinder.FOUND
		local route = found and s:Route () or nil
		return found, route, SysTime () - began
	end
	-- the engine's: the probe stood in the start's area, Path:Compute to the goal's centre
	local function Engine (start, goal, withParts)
		local area = navmesh.GetNavAreaByID (start)
		probe:SetPos (area:GetCenter () + Vector (0, 0, 8))
		local ticks = 0
		local function Placed ()
			local last = probe:GetLastKnownArea ()
			return IsValid (last) and last:GetID () == start
		end
		while not Placed () and ticks < PLACE_TICKS do
			ticks = ticks + 1
			coroutine.yield ()
		end
		if probe:GetLastKnownArea ():GetID () ~= start then return nil end
		local goalPos = navmesh.GetNavAreaByID (goal):GetCenter ()
		local path = Path ("Follow")
		local began = SysTime ()
		local found, rechecks, broken
		if withParts then
			local spec =
			{
				parts = parts, start = start, from = Component (start, area:GetCenter ()), goal = goal,
				to = Component (goal, goalPos), refused = {},
				jumpHeight = limits.jumpHeight, deathDropHeight = limits.deathDropHeight
			}
			found, rechecks, broken = Model.Checked (spec,
				function () return path:Compute (probe, goalPos, Model.PricedInLua (spec)) end,
				function ()
					-- the last route read, for a failure's report
					local segments = {}
					for _, seg in ipairs (path:GetAllSegments () or {}) do
						local id = IsValid (seg.area) and seg.area:GetID () or -1
						segments [#segments + 1] = { area = id, how = seg.how, type = seg.type }
					end
					result.lastRoute = { start = start, goal = goal, segments = segments }
					return Model.PartsRoute (path:GetAllSegments () or {})
				end
			)
		else
			local spec = { jumpHeight = limits.jumpHeight, deathDropHeight = limits.deathDropHeight }
			found = path:Compute (probe, goalPos, Model.PricedInLua (spec))
		end
		local seconds = SysTime () - began
		local ids = {}
		for _, seg in ipairs (path:GetAllSegments () or {}) do
			local id = IsValid (seg.area) and seg.area:GetID ()
			if id and ids [#ids] ~= id then ids [#ids + 1] = id end
		end
		return
		{
			found = found and not broken, route = ids, seconds = seconds, rechecks = rechecks or 0, broken = broken
		}
	end
	-- 5. the pairs: drawn until PAIRS are kept, the control route touching a judged area; then
	-- the cut stratum's, from beside a cut area, its control route crossing one
	local inPiece = {}
	for _, area in ipairs (piece) do inPiece [area:GetID ()] = true end
	local besideCut = {}
	for _, id in ipairs (cuts) do
		for _, near in ipairs (navmesh.GetNavAreaByID (id):GetAdjacentAreas ()) do
			if inPiece [near:GetID ()] then besideCut [#besideCut + 1] = near:GetID () end
		end
	end
	local draws, kept, rows, cutDraws, cutKept = 0, 0, {}, 0, 0
	while (kept < PAIRS or cutKept < CUT_PAIRS and #besideCut > 0) and draws + cutDraws < MAX_DRAWS do
		local stratum = kept < PAIRS and "gate" or "cut"
		local start
		if stratum == "gate" then
			draws = draws + 1
			start = piece [Random (1, #piece)]:GetID ()
		else
			cutDraws = cutDraws + 1
			start = besideCut [Random (1, #besideCut)]
		end
		local goal = piece [Random (1, #piece)]:GetID ()
		if start ~= goal then
			local found, route = Search (start, goal, false)
			if found and Touches (route, stratum == "gate" and judged or cut) then
				if stratum == "gate" then kept = kept + 1 else cutKept = cutKept + 1 end
				local row = { start = start, goal = goal, stratum = stratum, crossesCut = Touches (route, cut) }
				row.nav = { found = true, length = Length (route), route = route }
				local pf, proute, pseconds = Search (start, goal, true)
				row.navParts =
				{
					found = pf, length = pf and Length (proute) or nil, route = proute, seconds = pseconds
				}
				local ec = Engine (start, goal, false)
				local ep = ec and Engine (start, goal, true)
				if ec and ep then
					row.engine =
					{
						found = ec.found, length = ec.found and Length (ec.route) or nil, route = ec.route,
						seconds = ec.seconds
					}
					row.engineParts =
					{
						found = ep.found, length = ep.found and Length (ep.route) or nil, route = ep.route,
						seconds = ep.seconds, rechecks = ep.rechecks, broken = ep.broken
					}
				else
					row.unplaced = true
				end
				rows [#rows + 1] = row
			end
		end
		if (draws + cutDraws) % 10 == 0 then coroutine.yield () end
	end
	probe:Remove ()
	-- 6. the counts: the gate's over its draw; the cut stratum's apart
	local counted, wrong, controlWrong, excluded, unplaced, unsound, rechecked, brokenLeft = 0, 0, 0, 0, 0, 0, 0, 0
	local wrongRows = {}
	local navTimes, engineTimes = {}, {}
	local function Wrong (nav, engine)
		return nav.found and (not engine.found or engine.length > LONGER * nav.length)
	end
	local strata = { gate = {}, cut = {} }
	for name in pairs (strata) do
		strata [name] = { counted = 0, wrong = 0, controlWrong = 0, rerouted = 0, crossesCut = 0 }
	end
	for _, row in ipairs (rows) do
		local stratum = strata [row.stratum]
		if row.unplaced or Touches (row.nav.route, disagree) or Touches (row.navParts.route, disagree)
			or Touches (row.engineParts.route, disagree) then
			-- left out of both strata, as of the gate
			row.excluded = true
		else
			stratum.counted = stratum.counted + 1
			if row.crossesCut then stratum.crossesCut = stratum.crossesCut + 1 end
			if row.navParts.found ~= row.nav.found or row.navParts.length ~= row.nav.length then
				stratum.rerouted = stratum.rerouted + 1
			end
			local control = Wrong (row.nav, row.engine)
			if control then stratum.controlWrong = stratum.controlWrong + 1 end
			if Wrong (row.navParts, row.engineParts) and not control then stratum.wrong = stratum.wrong + 1 end
		end
	end
	for _, stratum in pairs (strata) do
		stratum.share = stratum.counted > 0 and stratum.wrong / stratum.counted or nil
	end
	result.strata, result.cutDraws, result.cutKept, result.besideCut = strata, cutDraws, cutKept, #besideCut
	for _, row in ipairs (rows) do
		if row.stratum ~= "gate" then
			-- the gate's counts below are the plan's draw alone
		elseif row.unplaced then
			unplaced = unplaced + 1
		elseif row.excluded then
			excluded = excluded + 1
		else
			counted = counted + 1
			navTimes [#navTimes + 1] = row.navParts.seconds
			engineTimes [#engineTimes + 1] = row.engineParts.seconds
			if row.engineParts.rechecks > 0 then rechecked = rechecked + 1 end
			if row.engineParts.broken then brokenLeft = brokenLeft + 1 end
			if row.engineParts.found and not row.navParts.found then unsound = unsound + 1 end
			local control = Wrong (row.nav, row.engine)
			if control then controlWrong = controlWrong + 1 end
			if Wrong (row.navParts, row.engineParts) and not control then
				wrong = wrong + 1
				wrongRows [#wrongRows + 1] =
				{
					start = row.start, goal = row.goal, nav = row.navParts.length, engine = row.engineParts.length
				}
			end
		end
	end
	result.draws, result.kept, result.counted = draws, kept, counted
	result.excluded, result.unplaced = excluded, unplaced
	result.wrong, result.controlWrong, result.unsound = wrong, controlWrong, unsound
	result.rechecked, result.brokenLeft, result.wrongRows = rechecked, brokenLeft, wrongRows
	result.navMs, result.engineMs = (Mean (navTimes) or 0) * 1000, (Mean (engineTimes) or 0) * 1000
	result.share = counted > 0 and wrong / counted or nil
	result.remedy = counted > 0 and wrong >= 5 and wrong / counted > 0.02
	result.rows = rows
	result.status = "done"
	file.CreateDir ("navgenplus_gate")
	local name = "navgenplus_gate/" .. result.map .. "_" .. SEED .. "_" .. PROPS .. ".json"
	file.Write (name, util.TableToJSON (result, true))
	if Watch then Watch.Emit ("navgenplus_gate", result.map .. " done") end
end

local co = coroutine.create (Run)
hook.Add ("Think", "navgenplus_gate", function ()
	local ok, err = coroutine.resume (co)
	if not ok then
		result.status, result.error = "failed", tostring (err) .. "\n" .. debug.traceback (co)
		hook.Remove ("Think", "navgenplus_gate")
		if Watch then Watch.Emit ("navgenplus_gate", "failed: " .. tostring (err)) end
	elseif coroutine.status (co) == "dead" then
		hook.Remove ("Think", "navgenplus_gate")
	end
end)
return "started"
