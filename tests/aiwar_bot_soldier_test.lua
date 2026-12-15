local T = dofile ("tests/harness.lua")
-- The walker's seam (nextsoldier.locomotion.path_walker), recording the model each spec's
-- pricer and twin were made of in place of the binary's handle.
nextsoldier.locomotion.path_walker.New = function (model) return { model = model }, { model = model } end

local goal = { x = 1000, y = 0, z = 400 }
local position = { x = 0, y = 0, z = 0 }

local PathDelegate = nextbot2.locomotion.path_delegate

-- The npc controller as the bot soldier reads it: how many times the blockers have changed, and
-- whether the mesh snapshot is ready (its spawn rooms and uncrossable links, a route spec's).
local npcFeature = { generation = 0, ready = true }
function npcFeature:BlockerGeneration () return self.generation end
function npcFeature:NavMeshReady () return self.ready end

-- The server's tick, which a search the budget refuses waits one of.
local tick = 1

-- A PathFollower as the engine's search leaves it: the points laid on it, each a segment.
local function FakePath (kind)
	local path = { kind = kind, points = nil }
	function path:IsValid () return self.points ~= nil end
	function path:GetAllSegments ()
		local segments = {}
		for i, pos in ipairs (self.points or {}) do segments [i] = { pos = pos } end
		return segments
	end
	return path
end

local Vec
local VectorMeta = { __add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end, __sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end }
VectorMeta.__index = VectorMeta
function VectorMeta:Distance (to) return math.sqrt ((to.x - self.x) ^ 2 + (to.y - self.y) ^ 2 + (to.z - self.z) ^ 2) end
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, VectorMeta) end

local environment = setmetatable (
	{
		Vector = Vec,
		util =
		{
			TraceHull = function () return { Hit = false } end,
			TraceLine = function (trace) return { Hit = trace.start.z ~= trace.endpos.z } end
		},
		MASK_PLAYERSOLID = 1,
		FCVAR_ARCHIVE = 128,
		Path = setmetatable ({ SearchBound = function (distance) return distance * 4 end },
			{ __call = function (_, kind) return FakePath (kind) end }),
		engine = { TickCount = function () return tick end },
		CreateConVar = function () return { GetBool = function () return false end } end,
		IsValid = function (ent) return ent ~= nil and ent.gone ~= true end,
		isentity = function (value) return type (value) == "table" end,
		CurTime = function () return 1 end,
		WS =
		{
			require = T.require,
			Feature = function () return npcFeature end
		},
		nextbot2 = setmetatable (
			{
				senses = { sight = {} },
				body = { player_body = {} },
				locomotion = { path_delegate = PathDelegate },
				-- a bot's input controller, the fake each soldier's player carries (NewSoldier)
				player = setmetatable ({ InputController = function (ply) return ply.inputController end },
					{ __index = nextbot2.player })
			}, { __index = nextbot2 }),
		gameplay = { movement = gameplay.movement, teams = {} }
	}, { __index = _G })

local Map =
{
	ToVector = function (point) return Vec (point.x, point.y, point.z) end,
	Point = function (point) return point end,
	DoorOpenable = function () return false end,
	WALK_MAXS = { z = 72 },
	WALK_LIFT = { x = 0, y = 0, z = 0 },
	WALK_MAX_RISE = 18
}
-- GMod's include of a file by its LUA path, among the same globals (the soldier trait)
-- The trait's facts about the map are this fixture's (Map), for the port's parts that read them.
environment.include = function (path)
	local returned = setfenv (assert (loadfile (T.File (path))), environment) ()
	if path == "wetsands/gamemode/includes/trait_soldier.lua" then
		for name, fake in pairs (Map) do returned [name] = fake end
	end
	return returned
end
-- the port's class as its class's folder makes it: the port, then what its other files add to it
local BotSoldier = T.BotSoldierPort (environment, { "sv_port.lua", "sv_walk.lua", "sv_legs.lua" })
-- The realm its locomotion steers and cleans its routes up in (nextbot2.player.actors' traces
-- are the server's own): the same world as the soldier's.
util, Vector, MASK_PLAYERSOLID = environment.util, Vec, 1

-- The war's planning time as these tests' looks need it: a plan made as it is asked for.
local AT_ONCE =
{
	Spawn = function (_, plan) plan () end,
	CheckYield = function () return false end
}

T.test ("its port class takes the shared half from the soldier trait, reading through to nothing", function ()
	T.eq (getmetatable (BotSoldier), nil, "no metatable: nothing of the war's beneath it")
	local port = setmetatable ({}, BotSoldier)
	T.eq (nextsoldier.behavior.PORT:Check (port), port, "a soldier port")
	local source = debug.getinfo (port.FindHealthKits, "S").short_src
	T.eq (source:match ("trait_soldier%.lua$") ~= nil, true, "the trait's FindHealthKits")
end)

-- A soldier whose searches its input controller answers as the engine's own would (NextBot2's
-- base_nextbot_player ComputePath, a fake here): route laid on the path it is handed (nil: no
-- path), found or not; soldier.searched keeps what it was asked, and how many times.
local function NewSoldier (route, found, plans)
	local searched = { count = 0 }
	local inputController = {}
	function inputController:ComputePath (me, path, to, spec)
		if searched.refused then return nil end
		searched.count = searched.count + 1
		searched.me, searched.path, searched.goal, searched.spec = me, path, to, spec
		path.points = route
		return found == true
	end
	local soldier = setmetatable (
		{
			moveTarget = goal,
			director = { plans = plans or AT_ONCE },
			ent =
			{
				inputController = inputController,
				GetPos = function () return position end,
				GetHull = function () return Vec (-24, -24, 0), Vec (24, 24, 82) end
			},
			nextPlan = 0,
			searched = searched,
			MeshGoal = function (_, target) return target end,
			RouteSpec = function () return {} end,
			RangeTo = function () return 1000 end,
			CanWalkTo = function () return false end
		}, BotSoldier)
	return soldier
end

T.test ("a failed route does not steer the bot directly at its goal", function ()
	local soldier = NewSoldier (nil)
	soldier:Steer (1)
	T.eq (soldier.steer, nil, "wait for a route instead of bypassing obstacles")
end)

T.test ("an exhausted partial route does not steer directly at its goal", function ()
	local soldier = NewSoldier ({})
	soldier:Steer (1)
	T.eq (soldier.steer, nil, "do not bypass obstacles after the last partial waypoint")
end)

T.test ("the engine's trivial path, from where it stands straight to a far goal, is no route", function ()
	local soldier = NewSoldier ({ position, goal })
	soldier:Steer (1)
	T.eq (soldier.walk,  nil, "not walked: it runs into whatever lies between")
	T.eq (soldier.steer, nil, "waits for a route, as when none was found")
end)

T.test ("a straight path the engine found, within one area, is a route however far", function ()
	local soldier = NewSoldier ({ position, goal }, true)
	soldier:Steer (1)
	T.eq (soldier.walk ~= nil, true, "walked: a nav area has nothing in it to run into")
	T.eq (soldier.steer,       goal, "on its way, past where it stands")
end)

T.test ("a route short of its goal is planned again on a timer, whether or not its goal has moved", function ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal })
	soldier:Steer (1)
	T.eq (soldier.searched.count, 1, "its first")
	soldier:Steer (1.5)
	T.eq (soldier.searched.count, 1, "not every look: not within the least of its interval")
	soldier:Steer (3.1)
	T.eq (soldier.searched.count, 2, "and again, its goal where it was")
end)

-- A soldier that has walked its first, whole route (the search reached the goal), its timer due.
local function Routed ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal }, true)
	soldier:Steer (1)
	return soldier, soldier.searched
end

T.test ("a whole route to a goal where it was is kept when its timer comes, not searched again", function ()
	local soldier, searched = Routed ()
	-- on its way along it, so the walk is not stalled
	soldier.ent.GetPos = function () return { x = 100, y = 25, z = 0 } end
	soldier:Steer (3.1)
	soldier.ent.GetPos = function () return { x = 195, y = 48, z = 0 } end
	soldier:Steer (6.2)
	T.eq (soldier.searched.count, 1,    "the one it has still gets it there")
	T.eq (soldier.walk ~= nil,    true, "and it walks it")
end)

T.test ("a whole route is planned again once its goal has moved", function ()
	local soldier, searched = Routed ()
	soldier.moveTarget = { x = goal.x + 512, y = goal.y, z = goal.z }
	soldier:Steer (3.1)
	T.eq (soldier.searched.count, 2, "the goal it was planned for is not this one")
end)

T.test ("a whole route is planned again once a blocker has changed", function ()
	local soldier, searched = Routed ()
	npcFeature.generation = npcFeature.generation + 1
	soldier:Steer (3.1)
	T.eq (soldier.searched.count, 2, "a door shut or a way opened since")
end)

T.test ("its orders asking for a route have one planned though the whole route holds", function ()
	local soldier, searched = Routed ()
	environment.CurTime = function () return 1.5 end
	soldier:Repath ()
	soldier:Steer (3.1)
	T.eq (soldier.searched.count, 2, "the orders know something the route does not")
	environment.CurTime = function () return 1 end
end)

T.test ("a goal moved within a step of where it was keeps the whole route", function ()
	local soldier, searched = Routed ()
	soldier.moveTarget = { x = goal.x + 8, y = goal.y, z = goal.z }
	soldier:Steer (3.1)
	T.eq (soldier.searched.count, 1, "the same place to go")
end)

T.test ("a route run out short of its goal is planned again, not stood at", function ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal })
	soldier.walk = { Update = function () return PathDelegate.REACHED end }
	soldier.nextPlan = 2
	soldier:Steer (1)
	T.eq (soldier.steer, nil, "nothing to walk to this moment")
	soldier:Steer (2)
	T.eq (soldier.searched.count, 1,    "so it has another")
	T.eq (soldier.steer ~= nil,   true, "and goes on")
end)

T.test ("its orders asking for a route brings the next one forward", function ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal })
	soldier.nextPlan = 1000
	environment.CurTime = function () return 5 end
	soldier:Repath ()
	T.eq (soldier.nextPlan <= 7, true, "not its far-off turn")
	local brought = soldier.nextPlan
	soldier:Repath ()
	T.eq (soldier.nextPlan <= brought, true, "asking again does not put it off")
end)

T.test ("a found route steers to its first waypoint", function ()
	local waypoint = { x = 200, y = 50, z = 0 }
	local soldier = NewSoldier ({ waypoint, goal })
	soldier:Steer (1)
	T.eq (soldier.steer, waypoint, "follow the computed route")
end)

T.test ("a nearby clear goal still uses the direct walk", function ()
	local soldier = NewSoldier (nil)
	soldier.RangeTo = function () return 100 end
	soldier.CanWalkTo = function () return true end
	soldier:Steer (1)
	T.eq (soldier.steer, goal, "keep the short clear-walk behavior")
end)

T.test ("with nowhere to be it steps aside from a teammate, unless it has a fight to see to", function ()
	local engine = nextbot2.engine
	nextbot2.engine = { GroupPush = function () return 1, 0 end }
	local soldier = NewSoldier (nil)
	soldier.moveTarget = nil
	soldier.ent.GetPos = function () return Vec (0, 0, 0) end
	soldier.HasEnemy = function () return false end
	soldier:Steer (1)
	T.eq (soldier.steer.x > 16, true, "aside")
	soldier.HasEnemy = function () return true end
	soldier:Steer (2)
	T.eq (soldier.steer, nil, "the fight is its body's to steer")
	nextbot2.engine = engine
end)

-- Its routes' spec: what NextBot2's search prices a bot player's path by, over fakes of the npc
-- controller's snapshot and of its body.
local function Speccing (ready)
	local asked = { refreshed = 0, forgot = 0 }
	local rooms, uncrossable = { [5] = 2 }, { [1] = { [2] = true } }
	local npcs =
	{
		NavMeshReady = function () return ready end,
		RefreshBlockers = function () asked.refreshed = asked.refreshed + 1 end,
		SpawnRooms = function () return rooms end,
		navUncrossable = uncrossable
	}
	local clearance =
	{
		Area = function () return true end,
		Link = function () return true end,
		IsWarm = function () return asked.cold ~= true end
	}
	local saved =
	{
		feature = environment.WS.Feature,
		hull = environment.WS.NavHullClearance,
		masks = environment.WS.ClipMasks,
		number = environment.GetConVarNumber,
		convar = environment.GetConVar,
		reach = environment.gameplay.movement.JumpReach
	}
	environment.WS.Feature = function () return npcs end
	environment.WS.NavHullClearance = function (ent)
		asked.hullOf = ent
		return clearance
	end
	environment.WS.ClipMasks = function () return { brushes = 1 } end
	environment.GetConVarNumber = function () return 800 end
	environment.GetConVar = function (name)
		asked.convar = name
		return { GetInt = function () return asked.links or 0 end }
	end
	environment.gameplay.movement.JumpReach = function (power) return power / 4 end
	local soldier = setmetatable (
		{
			team = 3,
			director = { doors = { ForgetOpened = function () asked.forgot = asked.forgot + 1 end } },
			ent =
			{
				EntIndex = function () return 12 end,
				GetPos = function () return Vec (0, 0, 0) end,
				GetHull = function () return Vec (-24, -24, 0), Vec (24, 24, 82) end,
				GetHullDuck = function () return Vec (-24, -24, 0), Vec (24, 24, 62) end,
				GetGravity = function () return 1 end,
				GetJumpPower = function () return 280 end
			}
		}, BotSoldier)
	local function Done ()
		environment.WS.Feature, environment.WS.NavHullClearance = saved.feature, saved.hull
		environment.WS.ClipMasks = saved.masks
		environment.GetConVarNumber, environment.GetConVar = saved.number, saved.convar
		environment.gameplay.movement.JumpReach = saved.reach
	end
	return soldier, asked, { rooms = rooms, uncrossable = uncrossable, clearance = clearance }, Done
end

T.test ("its routes are priced as TF2's bots' are, as data: a walker at its body's limits, for its team", function ()
	local TFBot = nextsoldier.locomotion.path_tfbot
	local soldier, _, _, Done = Speccing (true)
	local spec = soldier:RouteSpec ({ x = 300, y = 400, z = 0 })
	local limits = { stepHeight = 18, jumpHeight = 70, deathDropHeight = 300, ladders = true }
	local now = environment.CurTime ()
	local bot = { entIndex = 12, now = now, team = 3, route = TFBot.FASTEST_ROUTE, miniBoss = false, roundWon = false }
	local priced = TFBot.WalkerModel (limits, bot)
	local model = spec.pricer.model
	for key, value in pairs (priced) do T.eq (model [key], value, "its walker's " .. key) end
	for key in pairs (model) do T.eq (priced [key] ~= nil, true, "nothing more in its walker: " .. key) end
	T.eq (model.team,            3,     "the enemy's spawn rooms are closed to its team")
	T.eq (spec.pricerTwin.model, model, "the same walker's twin, for a price in Lua")
	T.eq (spec.walker,           nil,   "no model in the spec: NextBot2 reads none")
	T.eq (spec.cost,             nil,   "no Lua prices a link")
	T.eq (spec.extra,            nil,   "nor adds to one")
	Done ()
end)

T.test ("its spec carries what its team's searches know and its own body's fit", function ()
	local soldier, asked, known, Done = Speccing (true)
	local spec = soldier:RouteSpec ({ x = 300, y = 400, z = 0 })
	T.eq (spec.rooms,       known.rooms,       "the spawn rooms")
	T.eq (spec.uncrossable, known.uncrossable, "the links no body crosses (a clip along a rail)")
	T.eq (spec.clearance,   known.clearance,   "an area or opening its body does not fit is routed around")
	T.eq (asked.hullOf,     soldier.ent,       "by its own hull")
	T.eq (spec.annotations, nil,               "the areas closed to it are its base's to add, not the war's to merge")
	Done ()
end)

T.test ("its search is bounded as every NextBot2 search is: by its cost for the distance, and its links", function ()
	local soldier, asked, _, Done = Speccing (true)
	local spec = soldier:RouteSpec ({ x = 300, y = 400, z = 0 })
	T.eq (spec.bound,   environment.Path.SearchBound (500), "a route dearer than its distance allows is none")
	T.eq (spec.links,   nil,                                "no limit on its links where the convar sets none")
	T.eq (asked.convar, "nextbot2_path_links",              "NextBot2's own limit")
	asked.links = 4000
	T.eq (soldier:RouteSpec ({ x = 300, y = 400, z = 0 }).links, 4000, "the convar's links")
	Done ()
end)

T.test ("each spec asks that the blockers' and the shut doors' notes are fresh, which close areas to it", function ()
	local soldier, asked, _, Done = Speccing (true)
	soldier:RouteSpec ({ x = 300, y = 400, z = 0 })
	T.eq (asked.refreshed, 1, "the blockers looked at (at most once a second: theirs to hold)")
	T.eq (asked.forgot,    1, "and the doors seen open since let go")
	Done ()
end)

-- A search reading a clearance with no verdicts has every area and link it meets traced in its
-- own tick (ctf_2fort: 2,600 in one search, 220 ms), so it waits for the mesh's warm-up of it.
T.test ("while its body's clearance is measured over the mesh there is no spec, then there is", function ()
	local soldier, asked, known, Done = Speccing (true)
	asked.cold = true
	T.eq (soldier:RouteSpec ({ x = 300, y = 400, z = 0 }), nil, "no search reads a cold clearance")
	asked.cold = false
	T.eq (soldier:RouteSpec ({ x = 300, y = 400, z = 0 }).clearance, known.clearance, "warm, it is searched with")
	Done ()
end)

T.test ("while the mesh snapshot is built there is no spec, and it plans none until there is", function ()
	local unready, _, _, Done = Speccing (false)
	T.eq (unready:RouteSpec (goal), nil, "no rooms nor uncrossable links to give yet")
	Done ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal })
	local kept = { Update = function () return PathDelegate.MOVING end }
	soldier.walk = kept
	npcFeature.ready = false
	soldier:Steer (1)
	T.eq (soldier.searched.count, 0,    "the engine is not asked for a route it cannot price")
	T.eq (soldier.walk,           kept, "the route it had is kept")
	npcFeature.ready = true
	soldier:Steer (1.1)
	T.eq (soldier.searched.count, 1, "planned at its next look, not a whole interval later")
end)

-- A route with turns enough to clean up, and a clock every hull trace of the clean-up takes a
-- millisecond of: the war's planning time (list.schedule) is then spent within a few traces.
local WINDING =
{
	{ x = 0, y = 0, z = 0 },
	{ x = 300, y = 0, z = 0 },
	{ x = 300, y = 300, z = 0 },
	{ x = 600, y = 300, z = 0 },
	{ x = 600, y = 600, z = 0 },
	{ x = 900, y = 600, z = 0 }
}
local PLANNING_SLICE = 0.002

local function Planning ()
	local clock = { at = 0 }
	function clock:Now () return self.at end
	local plans = list.schedule.New (clock)
	local soldier = NewSoldier (WINDING, true, plans)
	local hull = environment.util.TraceHull
	local traced = 0
	environment.util.TraceHull = function (trace)
		traced = traced + 1
		clock.at = clock.at + 0.001
		return hull (trace)
	end
	local function Run ()
		local runs = 0
		while plans:Count () > 0 do
			plans:Run (PLANNING_SLICE)
			runs = runs + 1
			if runs > 1000 then error ("the plan never finished") end
		end
		return runs
	end
	local function Done ()
		environment.util.TraceHull = hull
		return traced
	end
	return soldier, plans, Run, Done
end

T.test ("a look asks for its route and goes on: the route is planned in the war's planning time", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	T.eq (soldier.searched.count, 0,   "the look did not search")
	T.eq (soldier.walk,           nil, "nor has it a route yet")
	plans:Run (PLANNING_SLICE)
	T.eq (soldier.searched.count, 1, "the planning time did")
	Run ()
	T.eq (soldier.walk ~= nil, true, "and its route is its to walk")
	T.eq (Done () > 0,         true, "cleaned up for its body on the way")
end)

T.test ("a plan's clean-up gives way once the planning time is spent, and goes on in the next", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	plans:Run (PLANNING_SLICE)
	T.eq (soldier.walk,   nil, "not finished in one slice")
	T.eq (plans:Count (), 1,   "still under way")
	Run ()
	Done ()
	T.eq (soldier.walk ~= nil, true, "finished in those after")
end)

T.test ("a plan takes as many slices as its clean-up needs, none of them much over", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	local runs = Run ()
	local traced = Done ()
	T.eq (soldier.walk ~= nil, true, "finished")
	T.eq (runs > 1,            true, "over more than one slice")
	-- a millisecond a trace: a slice lets through the traces its time holds and the one that spends it
	T.eq (traced <= runs * (PLANNING_SLICE / 0.001 + 1), true, "no slice ran on past its time")
end)

T.test ("it asks for one route at a time, however many looks pass while it is planned", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	soldier:Steer (3.1)
	soldier:Steer (4)
	Run ()
	Done ()
	T.eq (soldier.searched.count, 1, "one search")
end)

T.test ("set down elsewhere while its route is planned, the plan is dropped and not walked", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	plans:Run (PLANNING_SLICE)
	soldier.ent.GetPos = function () return { x = 5000, y = 5000, z = 0 } end
	soldier:Steer (1.2)
	Run ()
	Done ()
	T.eq (soldier.walk, nil, "a route from where it no longer stands is no route")
end)

T.test ("a bot gone while its route is planned ends the plan quietly", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	plans:Run (PLANNING_SLICE)
	local before = Done ()
	soldier.ent.gone = true
	local traced = 0
	local hull = environment.util.TraceHull
	environment.util.TraceHull = function (trace)
		traced = traced + 1
		return hull (trace)
	end
	Run ()
	environment.util.TraceHull = hull
	T.eq (before > 0,   true, "it was under way")
	T.eq (traced,       0,    "nothing more is traced for a body that is not there")
	T.eq (soldier.walk, nil,  "and no route is kept")
end)

-- The war ending kicks its bots between ticks, and the plans they asked for are still queued.
T.test ("a bot gone before its plan's first turn ends the plan untraced", function ()
	local soldier, plans, Run, Done = Planning ()
	soldier:Steer (1)
	soldier.ent.gone = true
	Run ()
	T.eq (Done (),        0,   "nothing is traced for a body that is not there")
	T.eq (soldier.walk,   nil, "no route is kept")
	T.eq (soldier.plan,   nil, "and the plan is over")
	T.eq (plans:Count (), 0,   "its task gone")
end)

T.test ("a plan that fails is raised where the plans are run, and its bot asks again", function ()
	local soldier, plans, Run, Done = Planning ()
	local controller = soldier.ent.inputController
	local computePath = controller.ComputePath
	controller.ComputePath = function () error ("the search broke") end
	soldier:Steer (1)
	local ok, why = pcall (plans.Run, plans, PLANNING_SLICE)
	T.eq (ok,                                                               false, "our bug is not swallowed")
	T.eq (string.find (tostring (why), "the search broke", 1, true) ~= nil, true,  "and says what broke")
	controller.ComputePath = computePath
	soldier:Steer (10)
	Run ()
	Done ()
	T.eq (soldier.searched.count, 1,    "it asked again")
	T.eq (soldier.walk ~= nil,    true, "and has its route")
end)

-- The search itself: the engine's own, on the bot player (its input controller's ComputePath),
-- in the war's planning time and under the budget every bot's searches share.
local function PlanningTime ()
	local clock = { at = 0 }
	function clock:Now () return self.at end
	return list.schedule.New (clock), clock
end

T.test ("its route is one search of the engine's on the bot itself, laid as the path's points", function ()
	local waypoint = { x = 200, y = 50, z = 0 }
	local soldier = NewSoldier ({ waypoint, goal }, true)
	local spec = { pricer = {}, clearance = {} }
	soldier.RouteSpec = function (_, to)
		spec.askedFor = to
		return spec
	end
	soldier:Steer (1)
	local searched = soldier.searched
	T.eq (searched.count,      1,           "one search")
	T.eq (searched.me,         soldier.ent, "on the bot player itself: no other body stands in for it")
	T.eq (searched.spec,       spec,        "priced by its spec: its walker, its body's clearance")
	T.eq (spec.askedFor,       goal,        "made for this goal")
	T.eq (searched.spec.cost,  nil,         "no Lua a link")
	T.eq (searched.goal.x,     goal.x,      "to its goal")
	T.eq (searched.path.kind,  "Follow",    "a path follower of its own")
	T.eq (soldier.walk ~= nil, true,        "the path's points are its route")
	T.eq (soldier.steer,       waypoint,    "walked from the first")
	soldier:Steer (10)
	T.eq (soldier.searched.path, searched.path, "the same follower holds each of its searches")
end)

T.test ("the war's own route search is never asked for a bot's route", function ()
	local feature = environment.WS.Feature
	local npcs = setmetatable ({ RequestRoute = function () error ("the war's search asked for a bot's route") end },
		{ __index = npcFeature })
	environment.WS.Feature = function () return npcs end
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal }, true)
	soldier:Steer (1)
	environment.WS.Feature = feature
	T.eq (soldier.searched.count, 1,    "the engine's search answered")
	T.eq (soldier.walk ~= nil,    true, "with its route")
end)

T.test ("a search the tick's budget refuses waits a tick and asks again, the look not held", function ()
	local plans = PlanningTime ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal }, true, plans)
	soldier.searched.refused = true
	soldier:Steer (1)
	plans:Run (PLANNING_SLICE)
	T.eq (soldier.walk,   nil, "no route yet")
	T.eq (plans:Count (), 1,   "its search waits")
	soldier.searched.refused = false
	plans:Run (PLANNING_SLICE)
	T.eq (soldier.searched.count, 0, "not asked again in the tick that refused it")
	tick = tick + 1
	while plans:Count () > 0 do plans:Run (PLANNING_SLICE) end
	T.eq (soldier.searched.count, 1,    "asked in the next")
	T.eq (soldier.walk ~= nil,    true, "and its route is its to walk")
end)

T.test ("a search that finds no way leaves it no route, and it asks again in its turn", function ()
	local soldier = NewSoldier (nil, false)
	soldier.walk = { Update = function () return PathDelegate.REACHED end }
	soldier:Steer (1)
	T.eq (soldier.walk, nil, "no route")
	T.eq (soldier.plan, nil, "free to ask")
	soldier:Steer (10)
	T.eq (soldier.searched.count, 2, "asked again")
end)

T.test ("a search that never gets its turn is given up, and its late answer is not walked", function ()
	local plans = PlanningTime ()
	local soldier = NewSoldier ({ { x = 200, y = 50, z = 0 }, goal }, true, plans)
	soldier.searched.refused = true
	soldier:Steer (1)
	local first = soldier.plan
	T.defined (BotSoldier.PLAN_PATIENCE, "how long it waits for a route")
	soldier:Steer (1 + BotSoldier.PLAN_PATIENCE / 2)
	T.eq (soldier.plan, first, "still waited for within its patience")
	soldier:Steer (1 + BotSoldier.PLAN_PATIENCE + 0.1)
	T.eq (soldier.plan ~= first and soldier.plan ~= nil, true, "given up and asked afresh once it is spent")
	soldier.plan = nil
	soldier.searched.refused = false
	tick = tick + 1
	while plans:Count () > 0 do plans:Run (PLANNING_SLICE) end
	T.eq (soldier.searched.count, 0,   "a plan given up searches nothing")
	T.eq (soldier.walk,           nil, "and leaves no route")
end)

T.test ("no source of the war's names the navigator or the searches the engine's replaced", function ()
	local files = io.popen ("find " .. T.ROOT .. "features/aiwar " .. T.ROOT .. "../entities/nextbots -name '*.lua'")
	local read = 0
	for path in files:lines () do
		local text = assert (io.open (path)):read ("*a")
		read = read + 1
		for _, name in ipairs ({ "ws_bot_navigator", "MeshSearch", "EngineSearch", "PrepareRoutes", "RouteCost",
			"ns_bots_routes_engine", "BotNavigator" }) do
				T.eq (text:find (name, 1, true), nil, path .. ": " .. name)
			end
	end
	files:close ()
	T.eq (read > 20, true, "it read the war's sources")
	local navigator = io.open (T.ROOT .. "../entities/entities/ws_bot_navigator.lua")
	T.eq (navigator, nil, "the navigator's entity is gone")
end)

T.test ("its vision is paced as it is set, always in a hurry, never asking the war during a look", function ()
	local made, set
	environment.nextbot2.senses.sight.Vision = function (_, host)
		made = host
		return { SetUrgency = function (_, urgency) set = urgency end }
	end
	environment.nextbot2.body.player_body.New = function () return {} end
	BotSoldier.New ({}, {}, 2, { track = {}, reaction = 0 }, system.personalities.EVEN_PROFILE)
	environment.nextbot2.senses.sight.Vision, environment.nextbot2.body.player_body.New = nil, nil
	T.eq (made and made.hostility, "teams", "hostile by the teams")
	T.eq (made and made.opinion,   nil,     "no opinion: the vision never calls into Lua")
	T.eq (set and set.hurry,       1,       "in a hurry")
	T.eq (set and set.exhausted,   false,   "never exhausted")
end)

-- Its vision as a bot of these skills' Awareness is made.
local function VisionFor (awareness)
	local made
	environment.nextbot2.senses.sight.Vision = function (_, host)
		made = host
		return { SetUrgency = function () end }
	end
	environment.nextbot2.body.player_body.New = function () return {} end
	local even = system.personalities.SKILL_EVEN
	local skills =
	{
		reflexes = even, tracking = even, awareness = awareness, composure = even, evasion = even, teamwork = even
	}
	local soldier = BotSoldier.New ({}, {}, 2, { track = {}, reaction = 0 }, { skills = skills, tempers = {} })
	environment.nextbot2.senses.sight.Vision, environment.nextbot2.body.player_body.New = nil, nil
	return made, soldier
end

T.test ("its personality's Awareness widens its vision, and it keeps the skill it was given", function ()
	local Personalities = system.personalities
	local even, keen = VisionFor (Personalities.SKILL_EVEN), VisionFor (Personalities.SKILL_MAX)
	local _, soldier = VisionFor (Personalities.SKILL_EVEN)
	T.eq (keen.range > even.range,             true, "sees farther")
	T.eq (keen.fieldOfView > even.fieldOfView, true, "sees wider")
	T.eq (keen.memory > even.memory,           true, "remembers longer")
	T.eq (keen.noticeNear > even.noticeNear,   true, "notices from farther")
	T.eq (soldier.skill.reaction,              0,    "its skill kept, read each tick for its hand")
end)

T.test ("the threat its orders keep to is pinned on its vision; an answer that is no body lets go", function ()
	local pinned = "unset"
	local soldier = setmetatable ({ vision = { Pin = function (_, ent) pinned = ent end } }, BotSoldier)
	local target = { gone = false }
	soldier:KeepThreat (target)
	local kept = pinned
	soldier:KeepThreat (0)
	T.eq (kept,   target, "its orders' threat")
	T.eq (pinned, nil,    "none: let go")
end)

T.finish ()
