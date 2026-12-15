-- ws_bot_soldier's sv_legs.lua: the legs' port over the AI war's bot soldier: its legs' goal over
-- its orders' and under a pin, its walk's failures told to the trees, the dangers it senses, its
-- teammates, and the mesh's word on spots, seats and the way from a danger. Over fakes of the mesh,
-- the engine and the world's pipes.
local T = dofile ("tests/harness.lua")
local GIB = nextsoldier.behavior.gib_behaviors
local GAIT = GIB.GAIT
local PathDelegate = nextbot2.locomotion.path_delegate

local Vec
local VectorMeta =
{
	__add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end,
	__sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end,
	__index =
	{
		Distance = function (a, b) return math.sqrt ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end,
		Length2D = function (a) return math.sqrt (a.x ^ 2 + a.y ^ 2) end,
		Dot = function (a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
	}
}
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, VectorMeta) end

local told, pipes, retreats = {}, {}, {}
local pathOutcomes = setmetatable ({}, { __mode = "k" })
local convarDefaults = {}
-- The binary as the port asks it: the trees' events, how a followed path ended, and why it
-- follows no path where it does not (DrivePathRefused, set by a test).
local binary =
{
	Event = function (ent, name, ...) told [#told + 1] = { ent = ent, name = name, ... } end,
	PathOutcome = function (ent) return pathOutcomes [ent] end
}
local areas = {}

local function Area (id, center, hiding)
	local area = { id = id, center = center, hiding = hiding or {} }
	function area:GetID () return self.id end
	function area:GetCenter () return self.center end
	function area:GetAdjacentAreas () return {} end
	function area:GetClosestPointOnArea (p) return Vec (p.x, p.y, self.center.z) end
	function area:GetHidingSpots () return self.hiding end
	return area
end

local environment = setmetatable (
	{
		Vector = Vec,
		util = { TraceHull = function () return { Hit = false } end, TraceLine = function () return { Hit = false } end },
		MASK_PLAYERSOLID = 1,
		FCVAR_ARCHIVE = 128,
		CreateConVar = function (name, default)
			convarDefaults [name] = default
			return { GetBool = function () return default ~= "0" end }
		end,
		IsValid = function (ent) return ent ~= nil and ent.gone ~= true end,
		isentity = function (value) return type (value) == "table" end,
		CurTime = function () return 1 end,
		GetConVarNumber = function () return 800 end,
		WS = { require = T.require, Feature = function () return { BlockerGeneration = function () return 0 end } end },
		ents = { FindByClass = function () return pipes end },
		navmesh =
		{
			GetNearestNavArea = function (p) return p.x < 1000 and areas [1] or nil end,
			Find = function () return areas end,
			GetNavAreaByID = function (id) return areas [id] end
		},
		nextbot2 = setmetatable (
			{
				senses = { sight = {} },
				body = { player_body = {} },
				locomotion =
				{
					path_delegate = PathDelegate,
					retreat_search =
					{
						PlanRetreat = function (mesh, from, threat, range, limits)
							retreats [#retreats + 1] = { mesh = mesh, from = from, threat = threat, range = range, limits = limits }
							return Vec (-500, 0, 0)
						end
					}
				},
				world = nextbot2.world,
				player = nextbot2.player,
				engine = binary
			}, { __index = nextbot2 }),
		gameplay = { movement = gameplay.movement, teams = {} }
	}, { __index = _G })

local Map =
{
	ToVector = function (point) return Vec (point.x, point.y, point.z) end,
	Point = function (point) return { x = point.x, y = point.y, z = point.z } end,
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
util, Vector, MASK_PLAYERSOLID = environment.util, Vec, 1

local RED, BLUE = 2, 3
local goal = { x = 100, y = 0, z = 0 }

-- A bot soldier standing at the origin, its orders sending it to goal, every near goal walked
-- straight at, and a route found at once when one is asked.
local function NewSoldier ()
	local ent = { pos = Vec (0, 0, 0), said = {} }
	function ent:GetPos () return self.pos end
	function ent:GetHull () return Vec (-24, -24, 0), Vec (24, 24, 82) end
	function ent:GetHullDuck () return Vec (-24, -24, 0), Vec (24, 24, 62) end
	function ent:GetGravity () return 1 end
	function ent:GetJumpPower () return 289 end
	function ent:GetVelocity () return self.velocity or Vec (0, 0, 0) end
	function ent:EyeAngles () return { Forward = function () return Vec (1, 0, 0) end } end
	function ent:IsLineOfSightClear () return true end
	function ent:Say (line, team) self.said [#self.said + 1] = { line, team } end
	function ent:Nick () return "Bot" end
	local soldier = setmetatable (
		{
			ent = ent,
			team = RED,
			reaction = 0.4,
			moveTarget = goal,
			gait = "run",
			director = { plans = { Spawn = function (_, plan) plan () end, CheckYield = function () return false end } },
			nextPlan = 0,
			hurtAt = nil,
			MeshGoal = function (_, target) return target end,
			RouteSearch = function () return function (to, _, plan) plan:Answer ({ to }, true) end end,
			RangeTo = function () return 50 end,
			CanWalkTo = function () return true end,
			Now = function () return 1 end,
			HasEnemy = function () return false end,
			EnemyPosition = function () return nil end,
			HurtSince = function (self, t) return self.hurtAt ~= nil and self.hurtAt > t end,
			Repath = function (self) self.repathed = (self.repathed or 0) + 1 end
		}, BotSoldier)
	return soldier
end

T.test ("its legs' goal is walked to over its orders', at the legs' gait, until they let it go", function ()
	local soldier = NewSoldier ()
	soldier:Steer (1)
	T.eq (soldier.steer, goal, "its orders' goal")
	T.eq (soldier:Gait (), "run")
	local spot = { x = 0, y = 100, z = 0 }
	soldier:LegsHeadFor (spot, GAIT.WALK)
	soldier:Steer (1)
	T.eq (soldier.steer,   spot,   "the legs' spot")
	T.eq (soldier:Gait (), "walk", "walking, as the legs say")
	soldier:LegsRelease ()
	soldier:Steer (1)
	T.eq (soldier.steer,   goal,  "its orders' again")
	T.eq (soldier:Gait (), "run", "at its orders' gait")
end)

T.test ("a bench's pin outranks the legs", function ()
	local soldier = NewSoldier ()
	soldier:LegsHeadFor ({ x = 0, y = 100, z = 0 }, GAIT.RUN)
	local pinned = { x = 300, y = 300, z = 0 }
	soldier:Pin (pinned)
	T.eq (soldier:Driving (), pinned, "the pin")
	T.eq (soldier:Gait (), "run")
end)

T.test ("resting, it walks to its spot and stands within reach of it", function ()
	local soldier = NewSoldier ()
	soldier:LegsHeadFor ({ x = 0, y = 100, z = 0 }, GAIT.REST)
	soldier:Steer (1)
	T.eq (soldier.steer ~= nil, true, "walks there")
	T.eq (soldier:Gait (), "walk")
	soldier.ent.pos = Vec (0, 90, 0)
	soldier:Steer (1)
	T.eq (soldier.steer, nil, "within reach: it stands")
end)

T.test ("its walk stalled while the legs drive, the trees hear OnStuck; its orders' tells none", function ()
	local soldier = NewSoldier ()
	soldier.RangeTo = function () return 1000 end
	soldier.CanWalkTo = function () return false end
	told = {}
	soldier.nextPlan = math.huge
	soldier.walk = { Update = function () return PathDelegate.STUCK end }
	soldier:Steer (1)
	T.eq (#told, 0, "its orders' walk: nothing told")
	soldier.walk = { Update = function () return PathDelegate.STUCK end }
	soldier:LegsHeadFor ({ x = 0, y = 1000, z = 0 }, GAIT.RUN)
	soldier:Steer (1)
	T.eq (#told, 1, "told")
	T.eq (told [1].name, "OnStuck")
	T.eq (told [1].ent,  soldier.ent)
end)

T.test ("no route to the legs' goal, the trees hear OnMoveToFailure with no path", function ()
	local soldier = NewSoldier ()
	soldier.RangeTo = function () return 1000 end
	soldier.CanWalkTo = function () return false end
	soldier.RouteSearch = function () return function (_, _, plan) plan:Answer (nil, false) end end
	told = {}
	soldier:Steer (1)
	T.eq (#told, 0, "its orders' route: nothing told")
	soldier.nextPlan = 0
	soldier:LegsHeadFor ({ x = 0, y = 1000, z = 0 }, GAIT.RUN)
	soldier:Steer (1)
	T.eq (#told, 1, "told")
	T.eq (told [1].name, "OnMoveToFailure")
	T.eq (told [1] [1], GIB.FAIL_NO_PATH_EXISTS, "why")
end)

local function Pipe (team, x, radius)
	local pipe = { pos = Vec (x, 0, 0), config = { team = team, radius = radius } }
	function pipe:GetPos () return self.pos end
	function pipe:Config () return self.config end
	return pipe
end

T.test ("an enemy pipe within its blast's reach is the danger near; its own team's or one farther is none", function ()
	local soldier = NewSoldier ()
	pipes = { Pipe (BLUE, 100, 146), Pipe (BLUE, 150, 146), Pipe (RED, 50, 146), Pipe (BLUE, 400, 146) }
	soldier:SenseDangers ()
	local threat = soldier:LegsThreat ()
	T.eq (threat.at.x,  100,       "the nearest enemy pipe within reach")
	T.eq (threat.range, 146 * 1.5, "cleared by the blast and a half")
	T.eq (threat.visible, true)
	pipes = { Pipe (RED, 50, 146), Pipe (BLUE, 400, 146) }
	soldier:SenseDangers ()
	T.eq (soldier:LegsThreat (), nil, "none")
end)

T.test ("the way from a danger is the retreat search's over GMod's mesh, at its body's limits", function ()
	local soldier = NewSoldier ()
	retreats = {}
	local way = soldier:LegsWayFrom ({ x = 100, y = 0, z = 0 }, 200)
	T.eq (way.x, -500, "where the search says")
	T.eq (retreats [1].threat.x, 100)
	T.eq (retreats [1].range,    200)
	T.eq (retreats [1].from.x,             0,                 "from where it stands")
	T.eq (type (retreats [1].mesh.AreaAt), "function",        "over the mesh port")
	T.eq (retreats [1].limits.drop > 0,    true,              "its body's limits")
	T.eq (soldier:LegsMesh (),             retreats [1].mesh, "made once")
end)

T.test ("the map's word on a spot is its nearest area's point; its seats the hiding spots near its place", function ()
	local soldier = NewSoldier ()
	areas = { Area (1, Vec (50, 50, 10), { Vec (60, 60, 10), Vec (900, 900, 10) }) }
	local admit = soldier:LegsAdmit ({ x = 0, y = 0, z = 0 })
	T.eq (admit ({ x = 20, y = 20, z = 0 }).z, 10,  "on the area's floor")
	T.eq (admit ({ x = 2000, y = 0, z = 0 }),  nil, "off the mesh")
	local seats = soldier:LegsSeats ({ x = 50, y = 50, z = 10 }, 100)
	T.eq (#seats, 1, "the hiding spot within radius")
	T.eq (seats [1].x, 60)
end)

T.test ("the rest of the port: what it says, who it is with, its hurts and contact", function ()
	local soldier = NewSoldier ()
	T.eq (soldier:LegsOrder (), nil, "no order from the war yet")
	T.eq (soldier:LegsPlace (),   nil)
	T.eq (soldier:LegsDanger (),  nil)
	T.eq (soldier:LegsContact (), false)
	T.eq (soldier:LegsHurt (),    false)
	soldier.hurtAt = 0.5
	T.eq (soldier:LegsHurt (), true, "hurt recently")
	soldier:LegsSay ("Fall back!")
	T.eq (soldier.ent.said [1] [1], "Fall back!")
	T.eq (soldier.ent.said [1] [2], true, "to its team")
	T.eq (soldier:LegsNameOf (soldier), "Bot")
	soldier:LegsRepath ()
	T.eq (soldier.repathed, 1)
	local drawn = soldier:LegsDraw ()
	T.eq (drawn >= 0 and drawn < 1, true)
	T.eq (soldier:Now (),           1)
end)

T.test ("its pace's situation: its orders' hurry, its reaction, and whether it moves against its view", function ()
	local soldier = NewSoldier ()
	local situation = soldier:LegsPace ()
	T.eq (situation.hurry,    false)
	T.eq (situation.reaction, 0.4)
	T.eq (situation.movingBackward, false, "standing")
	T.eq (situation.exposedArea,    0,     "a player counts no exposure yet")
	T.eq (situation.buddyRange,     nil,   "no buddy")
	soldier.hurry = true
	soldier.ent.velocity = Vec (-100, 0, 0)
	situation = soldier:LegsPace ()
	T.eq (situation.hurry, true)
	T.eq (situation.movingBackward, true, "backing away from where it looks")
end)

-- A fire team's member standing at pos, its handle an entity the soldier may or may not see.
local function Teammate (pos, gone)
	local ent = { pos = pos, gone = gone }
	function ent:GetPos () return self.pos end
	return { handle = ent }
end

T.test ("its teammates are its fire team's other members, where each stands and whether it sees them", function ()
	local soldier = NewSoldier ()
	soldier:SenseTeammates ()
	T.eq (#soldier:LegsTeammates (), 0, "no war: none")
	local me = { handle = soldier.ent }
	local seen, hidden, gone = Teammate (Vec (200, 0, 0)), Teammate (Vec (0, 300, 0)), Teammate (Vec (50, 50, 0), true)
	me.fireTeam = { members = { [0] = me, [1] = seen, [2] = hidden, [3] = gone } }
	soldier.director.war = { Member = function (_, handle) return handle == soldier.ent and me or nil end }
	soldier.ent.IsLineOfSightClear = function (_, ent) return ent ~= hidden.handle end
	soldier:SenseTeammates ()
	local teammates = soldier:LegsTeammates ()
	T.eq (#teammates, 2, "the others still there, not itself")
	local byX = {}
	for _, teammate in ipairs (teammates) do byX [teammate.at.x] = teammate end
	T.eq (byX [200].visible, true,  "in a clear line")
	T.eq (byX [0].visible,   false, "hidden")
	T.eq (byX [0].at.y,      300,   "where it stands")
end)

-------------------------------------------------------------------------------
-- By the engine's follower (ns_bots_follow_engine): its route is the engine's path itself, which
-- the binary follows; nothing of it is laid, rounded or steered in Lua.

local function FakePath ()
	local path = { valid = true }
	function path:IsValid () return self.valid end
	return path
end

-- A soldier far from its goal, no straight walk there, whose walks are the engine's, and the
-- path its searches answer with.
local function NewFollower ()
	local soldier, path = NewSoldier (), FakePath ()
	soldier.RangeTo = function () return 1000 end
	soldier.CanWalkTo = function () return false end
	soldier.FollowsEngine = function () return true end
	soldier.RouteSearch = function () return function (to, _, plan) plan:Answer ({ to }, true, path) end end
	return soldier, path
end

T.test ("by the engine's follower, its route is the path itself: nothing laid, rounded or steered in Lua", function ()
	local Locomotion = nextbot2.player.actors.Locomotion
	local stood, rounded = Locomotion.StandOnRoute, Locomotion.RoundCorners
	local laid = 0
	Locomotion.StandOnRoute = function (...) laid = laid + 1 return stood (...) end
	Locomotion.RoundCorners = function (...) laid = laid + 1 return rounded (...) end
	local soldier, path = NewFollower ()
	soldier:Steer (1)
	soldier:Steer (1)
	Locomotion.StandOnRoute, Locomotion.RoundCorners = stood, rounded
	T.eq (laid,                     0,    "its route is not cleaned up in Lua")
	T.eq (soldier.walk,             nil,  "no path delegate")
	T.eq (soldier.steer,            nil,  "no point to make for")
	T.eq (soldier:FollowedPath (1), path, "the path its orders send")
	T.eq (soldier:Holds (goal),     true, "a whole route, kept at its timer")
end)

T.test ("by the engine's follower, a goal near and in a clear line is walked straight at", function ()
	local soldier = NewFollower ()
	soldier:Steer (1)
	soldier.RangeTo = function () return 50 end
	soldier.CanWalkTo = function () return true end
	soldier:Steer (1)
	T.eq (soldier.steer,            goal, "straight at it")
	T.eq (soldier:FollowedPath (1), nil,  "and no path with it")
end)

T.test ("by the engine's follower, nowhere to be is no path; standing still neither", function ()
	local soldier, path = NewFollower ()
	soldier:Steer (1)
	soldier:HoldStill (5)
	T.eq (soldier:FollowedPath (1), nil, "held still")
	soldier.stillUntil = 0
	T.eq (soldier:FollowedPath (1), path)
	soldier.moveTarget = nil
	soldier:Steer (1)
	T.eq (soldier:FollowedPath (1), nil, "its orders send it nowhere")
end)

T.test ("by the engine's follower, its path let go short of its goal is a walk stalled, planned anew", function ()
	local soldier, path = NewFollower ()
	soldier.PathOutcome = function () return "failed" end
	soldier:Steer (1)
	soldier:LegsHeadFor ({ x = 0, y = 1000, z = 0 }, GAIT.RUN)
	soldier.nextPlan = math.huge
	told = {}
	path.valid = false
	soldier:Steer (1)
	T.eq (soldier:FollowedPath (1),   nil,       "nothing to follow")
	T.eq (soldier:Holds (goal),       false,     "and no route held")
	T.eq (told [1] and told [1].name, "OnStuck", "the trees hear it")
end)

T.test ("by the engine's follower, its path let go at its end is a walk done: no stall, its route held", function ()
	local soldier, path = NewFollower ()
	soldier:Steer (1)
	soldier:LegsHeadFor ({ x = 0, y = 1000, z = 0 }, GAIT.RUN)
	soldier.nextPlan = math.huge
	told = {}
	-- wherever it has got to by this look, and no straight walk on to where it is sent now
	soldier.PathOutcome = function () return "arrived" end
	path.valid = false
	soldier:Steer (1)
	T.eq (soldier:FollowedPath (1), nil,  "nothing to follow")
	T.eq (#told,                    0,    "the trees hear of no stall")
	T.eq (soldier:Holds (goal),     true, "its route is held as one walked")
	local elsewhere = { x = goal.x + 500, y = goal.y, z = goal.z }
	T.eq (soldier:Holds (elsewhere), false, "for where it was planned to")
end)

T.test ("by the engine's follower, a path let go with no word of how is dropped: no stall, none held", function ()
	local soldier, path = NewFollower ()
	soldier.PathOutcome = function () return nil end
	soldier:Steer (1)
	soldier:LegsHeadFor ({ x = 0, y = 1000, z = 0 }, GAIT.RUN)
	soldier.nextPlan = math.huge
	told = {}
	path.valid = false
	soldier:Steer (1)
	T.eq (#told,                0,     "the trees hear of no stall")
	T.eq (soldier:Holds (goal), false, "planned again at its timer")
end)

T.test ("its path's outcome is the binary's word on the path it follows", function ()
	local soldier = NewFollower ()
	T.eq (soldier:PathOutcome (), nil, "under way")
	pathOutcomes [soldier.ent] = "arrived"
	T.eq (soldier:PathOutcome (), "arrived", "asked of its own body")
end)

T.test ("the switch turned off, a followed path is dropped for a route of its own", function ()
	local soldier = NewFollower ()
	soldier:Steer (1)
	soldier.FollowsEngine = function () return false end
	soldier.nextPlan = math.huge
	soldier:Steer (1)
	T.eq (soldier:FollowedPath (1), nil,   "no path")
	T.eq (soldier:Holds (goal),     false, "planned again at its timer")
end)

T.test ("its walks are the engine's unless asked otherwise, where the binary makes its keys and follows paths", function ()
	local soldier = NewSoldier ()
	T.eq (convarDefaults.ns_bots_follow_engine, "1",   "the switch is on by default")
	T.eq (soldier:FollowsEngine (),             false, "its keys made in Lua: its walks too")
	soldier.driven = true
	T.eq (soldier:FollowsEngine (), true, "driven")
	binary.DrivePathRefused = "PathFollower::Update is not read"
	local follows = soldier:FollowsEngine ()
	binary.DrivePathRefused = nil
	T.eq (follows, false, "a build that follows no path")
end)

T.test ("where the engine does not follow its paths, its route is its path delegate's", function ()
	local soldier = NewSoldier ()
	soldier.RangeTo = function () return 1000 end
	soldier.CanWalkTo = function () return false end
	soldier.RouteSearch = function () return function (to, _, plan) plan:Answer ({ to }, true, FakePath ()) end end
	T.eq (soldier:FollowsEngine (), false, "not driven by the binary")
	soldier:Steer (1)
	T.eq (soldier.walk ~= nil,      true, "a path delegate")
	T.eq (soldier:FollowedPath (1), nil,  "and no path sent")
end)

T.test ("its body's measures are its hull's and its route's limits", function ()
	local measures = NewSoldier ():BodyMeasures ()
	T.eq (measures.hullWidth, 48, "its hull")
	T.eq (measures.standHeight,  82)
	T.eq (measures.crouchHeight, 62)
	T.eq (measures.maxJumpHeight > measures.stepHeight,      true, "its crouch jump over a step")
	T.eq (measures.deathDropHeight > measures.maxJumpHeight, true, "the fall it survives")
	T.eq (measures.solidMask,                                1,    "what stops a player")
end)

T.finish ()
