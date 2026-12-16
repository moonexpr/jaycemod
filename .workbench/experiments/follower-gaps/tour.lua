-- The experiment's route sweep (README.md): the war's own bot players (ws_bot_soldier) sent over
-- the same routes by each follower, and what each made of them. Loaded with
-- `dt gmod/lua -f tour.lua`, driven by run.py, a war of bot players running:
--
--   FollowerTour.Start (seed, count)   BLU's bots walk `count` routes drawn by `seed`, one after
--                                      another each, with the follower ns_bots_follow_engine names
--   FollowerTour.Phase ()              "none", "touring" or "done"
--   FollowerTour.Report (first, last)  the legs first..last as JSON; FollowerTour.Count ()
--
-- A route: from one nav area's centre to another's, 600 to 3200 units apart, neither in a spawn
-- room, the same list for a seed whatever the follower. A leg: a bot set down on the route's start, pinned to its goal
-- (ns_bots_goto's pin) after it has settled, and watched until it arrives, its time runs out or
-- no route was planned for it. RED's bots are set down in their spawn and pinned there, every bot
-- is made invulnerable and a walker is told of no enemy, so a leg measures a walk, not a fight
-- (`fought` is how long its vision had one all the same).
FollowerTour = FollowerTour or {}
local Tour = FollowerTour

local HOOK_NAME = "moonexpr/follower-gaps/tour"
local TOURING_TEAM = 3
local ROUTE_NEAREST, ROUTE_FARTHEST = 600, 3200
-- An area this small across is no place to set a body down on.
local AREA_LEAST = 60
-- Arrived: this near the goal across the ground, and this near its height.
local ARRIVE_RANGE, ARRIVE_HEIGHT = 64, 80
-- A leg's time: the straight line at this speed, this many times over, plus a margin.
local SLOWEST_SPEED, DETOUR, MARGIN, LONGEST = 200, 4, 15, 75
-- A stall: slower than this across the ground for this long.
local STALL_SPEED, STALL_TIME = 20, 0.5
local SETTLE_TIME = 1
-- Farther than this from where it was a tick ago, it was put there, not walked.
local SET_DOWN = 128
-- Every walker's speed over the tour: a class's own would tell the legs apart, not the followers.
local TOUR_SPEED = 260
local TRACK_INTERVAL = 0.5
-- No route by this long after its pin: the leg is over, unroutable.
local ROUTE_PATIENCE = 8

-- A linear congruential draw, so a seed gives the same routes on every run.
local function Draws (seed)
	local state = seed
	return function (most)
		state = (state * 1103515245 + 12345) % 2147483648
		return state % most + 1
	end
end

-- A spawn room is closed to the other team's routes, and the observer puts a bot it finds in one
-- back in its own: no route begins or ends in either's.
local function Standable (area, rooms)
	return area:GetSizeX () >= AREA_LEAST and area:GetSizeY () >= AREA_LEAST and not area:IsUnderwater ()
		and rooms [area:GetID ()] == nil
end

function Tour.PickRoutes (seed, count)
	local areas, rooms = {}, WS.Feature ("npc"):SpawnRooms ()
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		if Standable (area, rooms) then areas [#areas + 1] = area end
	end
	table.sort (areas, function (a, b) return a:GetID () < b:GetID () end)
	local draw, routes, tries = Draws (seed), {}, 0
	while #routes < count and tries < count * 200 do
		tries = tries + 1
		local from, to = areas [draw (#areas)], areas [draw (#areas)]
		local range = from:GetCenter ():Distance (to:GetCenter ())
		if from ~= to and range >= ROUTE_NEAREST and range <= ROUTE_FARTHEST then
			routes [#routes + 1] =
			{
				index = #routes + 1,
				from = from:GetCenter (),
				to = to:GetCenter (),
				fromArea = from:GetID (),
				toArea = to:GetID (),
				range = range
			}
		end
	end
	return routes
end

local function PlainPoint (v) return { x = math.Round (v.x), y = math.Round (v.y), z = math.Round (v.z) } end

local function Soldiers ()
	local war = war_director.FindDirector ()
	local list = {}
	for ent in pairs (war and war.soldiers or {}) do
		if IsValid (ent) and ent:IsPlayer () and ent:Alive () then
			list [#list + 1] = { ent = ent, soldier = war:Enlistment (ent).soldier }
		end
	end
	table.sort (list, function (a, b) return a.ent:EntIndex () < b.ent:EntIndex () end)
	return list
end

local function Across (pos, goal)
	return math.sqrt ((pos.x - goal.x) ^ 2 + (pos.y - goal.y) ^ 2)
end

local function HasArrived (pos, goal)
	return Across (pos, goal) <= ARRIVE_RANGE and math.abs (pos.z - goal.z) <= ARRIVE_HEIGHT
end

local function EndLeg (walker, now, ended)
	local leg, ent, soldier = walker.leg, walker.ent, walker.soldier
	local pos = ent:GetPos ()
	soldier.WalkStalled, soldier.RouteFailed = nil, nil
	Tour.run.legs [#Tour.run.legs + 1] =
	{
		route = leg.route.index,
		fromArea = leg.route.fromArea,
		toArea = leg.route.toArea,
		from = PlainPoint (leg.route.from),
		to = PlainPoint (leg.route.to),
		range = math.Round (leg.route.range),
		bot = ent:Nick (),
		speed = ent:GetWalkSpeed (),
		jumpPower = ent:GetJumpPower (),
		ended = ended,
		arrived = ended == "arrived",
		seconds = now - leg.pinnedAt,
		routedAfter = leg.routedAt and leg.routedAt - leg.pinnedAt or nil,
		left = math.Round (Across (pos, leg.route.to)),
		leftHeight = math.Round (pos.z - leg.route.to.z),
		stalls = leg.stalls,
		stalledSeconds = leg.stalledSeconds,
		walkStalled = leg.walkStalled,
		routeFailed = leg.routeFailed,
		jumps = leg.jumps,
		fought = leg.fought,
		track = leg.track
	}
	walker.leg = nil
end

local function BeginLeg (walker, now)
	local run = Tour.run
	local route = table.remove (walker.queue, 1)
	if not route then
		walker.over = true
		return
	end
	local ent = walker.ent
	ent:SetPos (route.from + Vector (0, 0, 4))
	ent:SetLocalVelocity (vector_origin)
	-- it stands on the start until its goal is given it
	walker.soldier:Pin ({ x = route.from.x, y = route.from.y, z = route.from.z })
	walker.leg =
	{
		route = route,
		settledAt = now + SETTLE_TIME,
		stalls = 0,
		stalledSeconds = 0,
		walkStalled = 0,
		routeFailed = 0,
		jumps = 0,
		fought = 0,
		track = {},
		trackAt = now
	}
end

local function PinLeg (walker, now)
	local leg, soldier = walker.leg, walker.soldier
	local goal = leg.route.to
	soldier:Pin ({ x = goal.x, y = goal.y, z = goal.z })
	local class = getmetatable (soldier)
	soldier.WalkStalled = function (self)
		leg.walkStalled = leg.walkStalled + 1
		return class.WalkStalled (self)
	end
	soldier.RouteFailed = function (self)
		leg.routeFailed = leg.routeFailed + 1
		return class.RouteFailed (self)
	end
	leg.pinnedAt = now
	leg.most = math.min (LONGEST, leg.route.range / SLOWEST_SPEED * DETOUR + MARGIN)
end

local function WatchLeg (walker, now, interval)
	local leg, ent, soldier = walker.leg, walker.ent, walker.soldier
	if not leg.pinnedAt then
		if now >= leg.settledAt then PinLeg (walker, now) end
		return
	end
	local pos = ent:GetPos ()
	-- set down elsewhere (the observer's recovery, a respawn): the leg is no walk any more
	if leg.lastPos and pos:Distance (leg.lastPos) > SET_DOWN then return EndLeg (walker, now, "set down elsewhere") end
	leg.lastPos = pos
	if now >= leg.trackAt then
		leg.track [#leg.track + 1] = PlainPoint (pos)
		leg.trackAt = now + TRACK_INTERVAL
	end
	if not leg.routedAt and (soldier.walk or soldier.followPath or soldier.steer) then leg.routedAt = now end
	if getmetatable (soldier).HasEnemy (soldier) then leg.fought = leg.fought + interval end
	if ent:GetVelocity ():Length2D () >= STALL_SPEED then
		leg.slowSince, leg.isStalled = nil, false
	elseif leg.routedAt then
		leg.slowSince = leg.slowSince or now
		local stalled = now - leg.slowSince >= STALL_TIME
		if stalled and not leg.isStalled then leg.stalls = leg.stalls + 1 end
		if stalled then leg.stalledSeconds = leg.stalledSeconds + interval end
		leg.isStalled = stalled
	end
	if HasArrived (pos, leg.route.to) then return EndLeg (walker, now, "arrived") end
	if not leg.routedAt and now - leg.pinnedAt >= ROUTE_PATIENCE then return EndLeg (walker, now, "no route") end
	if now - leg.pinnedAt >= leg.most then return EndLeg (walker, now, "timeout") end
end

local function Advance ()
	local run = Tour.run
	if not run or run.phase ~= "touring" then return end
	local now, interval = CurTime (), FrameTime ()
	local touring = false
	for _, walker in ipairs (run.walkers) do
		if not IsValid (walker.ent) or not walker.ent:Alive () then
			walker.over = true
			if walker.leg then walker.leg = nil end
		elseif not walker.over then
			if not walker.leg then BeginLeg (walker, now) end
			if walker.leg then WatchLeg (walker, now, interval) end
		end
		touring = touring or not walker.over
	end
	if not touring then Tour.Stop () end
end

function Tour.Stop ()
	local run = Tour.run
	if not run or run.phase == "done" then return end
	hook.Remove ("Think",     HOOK_NAME)
	hook.Remove ("SetupMove", HOOK_NAME)
	for _, each in ipairs (Soldiers ()) do
		each.soldier.WalkStalled, each.soldier.RouteFailed = nil, nil
		each.soldier.Enemy, each.soldier.HasEnemy = nil, nil
		each.soldier:Unpin ()
		each.ent:GodDisable ()
	end
	run.phase = "done"
end

function Tour.Start (seed, count)
	if Tour.run and Tour.run.phase == "touring" then return "a tour is under way" end
	if not war_director.IsRunning () then return "no war is running" end
	local walkers, war = {}, war_director.FindDirector ()
	for _, each in ipairs (Soldiers ()) do
		each.ent:GodEnable ()
		if each.ent:Team () == TOURING_TEAM and each.soldier.driven then
			walkers [#walkers + 1] = each
			each.queue = {}
			-- every walker as fast as the next, whatever its class
			each.ent:SetWalkSpeed (TOUR_SPEED)
			-- a walker sees no enemy: its legs are what is measured
			each.soldier.Enemy = function () return nil end
			each.soldier.HasEnemy = function () return false end
		else
			-- the others wait out the tour in their own spawn
			local at = war:SpawnSpot (each.ent:Team ()) or each.ent:GetPos ()
			each.ent:SetPos (at + Vector (0, 0, 4))
			each.soldier:Pin ({ x = at.x, y = at.y, z = at.z })
		end
	end
	if #walkers == 0 then return "no driven bot to tour with" end
	-- a route is the same walker's place in the line every run
	local routes = Tour.PickRoutes (seed, count)
	for i, route in ipairs (routes) do
		local queue = walkers [(i - 1) % #walkers + 1].queue
		queue [#queue + 1] = route
	end
	Tour.run =
	{
		phase = "touring",
		-- the switch is gone (the engine's follower is the only one): 1 where there is none to read
		follow = GetConVar ("ns_bots_follow_engine") and GetConVar ("ns_bots_follow_engine"):GetInt () or 1,
		routes = #routes,
		walkers = walkers,
		legs = {}
	}
	hook.Add ("Think",     HOOK_NAME, Advance)
	hook.Add ("SetupMove", HOOK_NAME, function (ply, move)
		if not move:KeyPressed (IN_JUMP) then return end
		for _, walker in ipairs (walkers) do
			if walker.ent == ply and walker.leg then walker.leg.jumps = walker.leg.jumps + 1 end
		end
	end)
	return string.format ("%d walkers over %d routes, follow %d", #walkers, Tour.run.routes, Tour.run.follow)
end

function Tour.Phase () return Tour.run and Tour.run.phase or "none" end
function Tour.Count () return Tour.run and #Tour.run.legs or 0 end

function Tour.Report (first, last)
	local legs = {}
	for i = first, math.min (last, Tour.Count ()) do legs [#legs + 1] = Tour.run.legs [i] end
	return util.TableToJSON (legs)
end

return "FollowerTour defined"
