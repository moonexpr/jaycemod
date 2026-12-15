-- nextbot_walker (NextBot2's nextbots/nextbot_walker/): the bot player any gamemode can put in
-- the game, whose input controller walks it where it is sent over the nav mesh
-- (nextbot2.locomotion.nav_route) by its path delegate and the keys its locomotion presses; and
-- the console commands that make one and send it. Over fakes of the services, the player and the
-- mesh, unbound (no binary).
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player
local Walker = Player.Get ("nextbot_walker")
local PathDelegate = nextbot2.locomotion.path_delegate

-- Two flat areas side by side, and a ledge above a step beside the second.
local AREAS =
{
	{ lo = { 0, 0 }, hi = { 100, 100 }, z = 0, links = { 2 } },
	{ lo = { 100, 0 }, hi = { 200, 100 }, z = 0, links = { 1, 3 } },
	{ lo = { 200, 0 }, hi = { 300, 100 }, z = 40, links = { 2 } }
}

local function Clamp (v, lo, hi) return math.max (lo, math.min (hi, v)) end

local MESH = {}
function MESH:AreaAt (p)
	for id, area in ipairs (AREAS) do
		if p.x >= area.lo [1] and p.x <= area.hi [1] and p.y >= area.lo [2] and p.y <= area.hi [2] then return id end
	end
end
function MESH:Neighbors (id) return AREAS [id].links end
function MESH:Center (id)
	local area = AREAS [id]
	return { x = (area.lo [1] + area.hi [1]) / 2, y = (area.lo [2] + area.hi [2]) / 2, z = area.z }
end
function MESH:Closest (id, p)
	local area = AREAS [id]
	return { x = Clamp (p.x, area.lo [1], area.hi [1]), y = Clamp (p.y, area.lo [2], area.hi [2]), z = area.z }
end

-- A bot player the engine makes, standing at pos; every straight walk clear, and its
-- locomotion steering straight at the point it makes for.
local function FakePlayer (name)
	local ply = { name = name, pos = { x = 50, y = 50, z = 0 }, alive = true, told = {} }
	function ply:GetTable () return self end
	function ply:Nick () return self.name end
	function ply:Alive () return self.alive end
	function ply:GetPos () return self.pos end
	function ply:IsOnGround () return true end
	function ply:PrintMessage (_, text) self.told [#self.told + 1] = text end
	function ply:GetEyeTrace () return { HitPos = { x = 150, y = 50, z = 0 } } end
	return ply
end

local function Services ()
	local services = { hooks = {}, now = 10, made = {} }
	function services.CreateBot (name)
		local ply = FakePlayer (name)
		services.made [#services.made + 1] = ply
		return ply
	end
	services.Engine = { refused = "no binary in a harness" }
	function services.Now () return services.now end
	function services.Angle (p, y, r) return { p = p, y = y, r = r } end
	function services.RunConCommand () return false end
	function services.AddHook (name, _, fn) services.hooks [name] = fn end
	return services
end

-- The mesh, and the walks, the fakes give every walker made in these tests.
local class = Player.Get (Walker.NAME)
class.NavMesh = function () return MESH end
class.WalkClear = function () return true end
class.WalkSteer = function (_, _, _, point) return point end

local function Made ()
	local services = Services ()
	Player.Install (services)
	local ply = Player.Create (Walker.NAME, "Walker")
	-- started, then updated: the unbound root's first two ticks
	services.hooks.Think ()
	return ply, services, Player.InputController (ply)
end

local function Tick (services)
	services.now = services.now + 0.1
	services.hooks.Think ()
end

T.test ("a walker is a bot player of its own class, on the base's", function ()
	local ply, _, inputController = Made ()
	T.eq (Player.Of (ply),                   Walker.NAME, "its class")
	T.eq (inputController.Behavior,          Walker.ROOT_NAME, "its root")
	T.eq (inputController:WalkStatus (ply),  nil, "sent nowhere yet")
	T.eq (class.Folder,                      "nextbots/nextbot_walker", "loaded from its folder")
	T.eq (class.LocomotionDefaults.RunSpeed, Player.Get (Player.ROOT_CLASS).LocomotionDefaults.RunSpeed, "a player's paces")
end)

T.test ("sent somewhere, it makes for its route's points, then stops there", function ()
	local ply, services, inputController = Made ()
	local goal = { x = 150, y = 50, z = 0 }
	T.eq (#inputController:WalkTo (ply, goal) > 0, true,                "a route")
	T.eq (inputController:WalkStatus (ply),        PathDelegate.MOVING, "under way")
	Tick (services)
	local going = inputController.state.loco.goal
	T.eq (going ~= nil,        true, "its locomotion has a point to make for")
	T.eq (going.x > ply.pos.x, true, "ahead, toward the goal")
	ply.pos = { x = 150, y = 50, z = 0 }
	Tick (services)
	T.eq (inputController:WalkStatus (ply), PathDelegate.REACHED, "there")
	T.eq (inputController.state.loco.goal,  nil,                  "and stopped")
end)

T.test ("somewhere it cannot walk to, it does not set out", function ()
	local ply, _, inputController = Made ()
	T.eq (inputController:WalkTo (ply, { x = 250, y = 50, z = 40 }), nil,                "a ledge above its step")
	T.eq (inputController:WalkStatus (ply),                          Walker.UNREACHABLE, "said so")
	T.eq (inputController.state.loco.goal,                           nil,                "standing")
end)

T.test ("no nearer its waypoint a while, it is stuck and stops", function ()
	local ply, services, inputController = Made ()
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	for _ = 1, (PathDelegate.STALL_TIME + 1) * 10 do Tick (services) end
	T.eq (inputController:WalkStatus (ply), PathDelegate.STUCK, "stuck")
	T.eq (inputController.state.loco.goal,  nil,                "stopped")
end)

T.test ("a death, or a new life, ends the walk", function ()
	local ply, services, inputController = Made ()
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	inputController:OnKilled (ply, {})
	T.eq (inputController:WalkStatus (ply), nil, "killed")
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	services.hooks.PlayerSpawn (ply)
	T.eq (inputController:WalkStatus (ply), nil, "respawned")
end)

-- The console commands, installed with a recording add and an allowed rule, the bots of the
-- tests before removed.
local function Commands (allowed)
	local services = Player.current
	for _, ply in ipairs (Player.All ()) do services.hooks.EntityRemoved (ply) end
	local commands, told = {}, {}
	Walker.InstallCommands (
		function (name, run) commands [name] = run end,
		function (ply) return allowed end,
		function (ply, text) told [#told + 1] = text end
	)
	return commands, told
end

T.test ("nb2_walker_add puts a walker in the game, named or not", function ()
	local services = Services ()
	Player.Install (services)
	local commands, told = Commands (true)
	commands.nb2_walker_add (nil, "nb2_walker_add", { "Pat" })
	T.eq (#services.made,                1,           "one made")
	T.eq (services.made [1].name,        "Pat",       "as named")
	T.eq (Player.Of (services.made [1]), Walker.NAME, "a walker")
	commands.nb2_walker_add (nil, "nb2_walker_add", {})
	T.eq (services.made [2].name ~= nil, true, "a name of its own")
	T.eq (#told,                         2,    "each told")
end)

T.test ("nb2_walker_goto sends every walker to a point, else where its caller looks", function ()
	local services = Services ()
	Player.Install (services)
	local commands, told = Commands (true)
	commands.nb2_walker_add (nil, "nb2_walker_add", {})
	local ply = services.made [1]
	local inputController = Player.InputController (ply)
	commands.nb2_walker_goto (nil, "nb2_walker_goto", { "150", "50", "0" })
	T.eq (inputController:WalkStatus (ply), PathDelegate.MOVING, "sent to the point given")
	inputController:WalkTo (ply, { x = 250, y = 50, z = 40 })
	local caller = FakePlayer ("admin")
	commands.nb2_walker_goto (caller, "nb2_walker_goto", {})
	T.eq (inputController:WalkStatus (ply),             PathDelegate.MOVING, "sent where its caller looks")
	T.eq (told [#told]:find ("1 of 1", 1, true) ~= nil, true,                "how many have a route")
	commands.nb2_walker_goto (nil, "nb2_walker_goto", { "x" })
	T.eq (told [#told]:find ("x y z", 1, true) ~= nil, true, "a point that is no point refused")
end)

T.test ("the commands are refused to whoever may not use them", function ()
	local services = Services ()
	Player.Install (services)
	local commands, told = Commands (false)
	commands.nb2_walker_add (FakePlayer ("guest"), "nb2_walker_add", {})
	T.eq (#services.made, 0, "none made")
	T.eq (#told,          0, "nothing said")
end)

-------------------------------------------------------------------------------
-- Its walks by the engine's follower (nb2_walker_follow_engine): the path searched for and
-- followed by the binary, nothing of its route planned or steered in Lua.

-- GMod's own, as far as a followed walk reads them.
Vector = Vector or function (x, y, z) return { x = x, y = y, z = z } end
engine = engine or { TickInterval = function () return 1 / 66 end }

-- The binary's side of a followed walk, as a walker asks it: what it was told, in order.
local function FollowingEngine (found)
	local engine = { told = {}, found = found }
	function engine.Body (ply, measures) engine.told [#engine.told + 1] = { "Body", ply, measures } end
	function engine.ComputePath (path, ply, goal, spec)
		engine.told [#engine.told + 1] = { "ComputePath", path, goal, spec }
		path.valid = engine.found
		return engine.found, 0
	end
	function engine.Drive (ply, orders) engine.told [#engine.told + 1] = { "Drive", ply, orders } end
	function engine.Undrive (ply) engine.told [#engine.told + 1] = { "Undrive", ply } end
	return engine
end

local function FakePath ()
	local path = { valid = false }
	function path:IsValid () return self.valid end
	function path:GetAllSegments () return { { pos = { x = 60, y = 50, z = 0 } }, { pos = { x = 150, y = 50, z = 0 } } } end
	return path
end

local MEASURES = { stepHeight = 18, hullWidth = 32 }

-- A walker whose walks are the engine's, and the engine it asks.
local function MadeFollowing (found)
	local ply, services, inputController = Made ()
	local engine = FollowingEngine (found)
	services.Engine = engine
	inputController.FollowsEngine = function () return true end
	inputController.NewPath = function () return FakePath () end
	inputController.BodyMeasures = function () return MEASURES end
	inputController.PathClearance = function () return "clearance" end
	return ply, services, inputController, engine
end

local function Told (engine, name)
	for _, call in ipairs (engine.told) do
		if call [1] == name then return call end
	end
end

T.test ("by the engine's follower, it is sent with a path fitted to its body and steers nothing in Lua", function ()
	local ply, services, inputController, engine = MadeFollowing (true)
	local goal = { x = 150, y = 50, z = 0 }
	local points = inputController:WalkTo (ply, goal)
	T.eq (#points,                   2,        "the path's own points")
	T.eq (Told (engine, "Body") [3], MEASURES, "its measures given the binary")
	local compute = Told (engine, "ComputePath")
	T.eq (compute [4].fit,       MEASURES,    "the path laid where its body fits")
	T.eq (compute [4].clearance, "clearance", "its hull's clearance priced")
	local orders = Told (engine, "Drive") [3]
	T.eq (orders.path,                      compute [2],                       "driven along that path")
	T.eq (orders.speed,                     class.LocomotionDefaults.RunSpeed, "at its run")
	T.eq (orders.target,                    nil,                               "and sent to no point")
	T.eq (inputController:WalkStatus (ply), PathDelegate.MOVING,               "under way")
	Tick (services)
	T.eq (inputController.state.walk,      nil, "no path delegate")
	T.eq (inputController.state.loco.goal, nil, "its Lua locomotion asked nothing")
end)

T.test ("by the engine's follower, its keys are its drive's while it follows", function ()
	local ply, _, inputController = MadeFollowing (true)
	local composed = 0
	inputController.ComposeUserCmd = function () composed = composed + 1 return nextbot2.player.usercmd.New ({}) end
	local cmd = { SetButtons = function () end, SetForwardMove = function () end, SetSideMove = function () end,
		SetViewAngles = function () end, SetImpulse = function () end, SetUpMove = function () end }
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	inputController:StartCommand (ply, cmd)
	T.eq (composed, 0, "no command composed in Lua")
end)

T.test ("by the engine's follower, its path let go at its goal is a walk reached, elsewhere one stuck", function ()
	local ply, _, inputController, engine = MadeFollowing (true)
	local goal = { x = 150, y = 50, z = 0 }
	inputController:WalkTo (ply, goal)
	local path = Told (engine, "ComputePath") [2]
	path.valid = false
	T.eq (inputController:WalkStatus (ply), PathDelegate.STUCK, "its follower gave up short of the goal")
	ply.pos = { x = 140, y = 50, z = 0 }
	T.eq (inputController:WalkStatus (ply), PathDelegate.REACHED, "there")
end)

T.test ("by the engine's follower, no path to its goal is no walk", function ()
	local ply, _, inputController, engine = MadeFollowing (false)
	T.eq (inputController:WalkTo (ply, { x = 250, y = 50, z = 40 }), nil,                "no route")
	T.eq (inputController:WalkStatus (ply),                          Walker.UNREACHABLE, "said so")
	T.eq (Told (engine, "Drive"),                                    nil,                "and it is not driven")
end)

T.test ("by the engine's follower, a death ends the walk and its drive", function ()
	local ply, _, inputController, engine = MadeFollowing (true)
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	inputController:OnDeath (ply)
	T.eq (inputController:WalkStatus (ply), nil, "no walk")
	T.eq (Told (engine, "Undrive") [2],     ply, "its keys its own again")
end)

T.test ("the switch is on unless asked otherwise, and nothing follows by the engine without the binary", function ()
	local ply, _, inputController = Made ()
	T.eq (Walker.FOLLOW_ENGINE_DEFAULT,        "1",      "on by default")
	T.eq (inputController:FollowsEngine (ply), false,    "unbound: its path delegate's")
	T.eq (type (Walker.FOLLOW_ENGINE_CONVAR),  "string", "the switch's name")
end)

T.finish ()
