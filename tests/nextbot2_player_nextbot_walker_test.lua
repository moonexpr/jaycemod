-- nextbot_walker (NextBot2's nextbots/nextbot_walker/): the bot player any gamemode can put in
-- the game, which the engine walks where it is sent (its path searched for and followed by the
-- binary, nothing of it planned or steered in Lua); and the console commands that make one and
-- send it. Over fakes of the services, the player and the binary's engine.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player
local Walker = Player.Get ("nextbot_walker")

-- GMod's own, as far as a walk reads them.
Vector = Vector or function (x, y, z) return { x = x, y = y, z = z } end
engine = engine or { TickInterval = function () return 1 / 66 end }

-- A bot player the engine makes, standing at pos.
local function FakePlayer (name)
	local ply = { name = name, pos = { x = 50, y = 50, z = 0 }, alive = true, told = {} }
	function ply:GetTable () return self end
	function ply:Nick () return self.name end
	function ply:GetClass () return "player" end
	function ply:Alive () return self.alive end
	function ply:GetPos () return self.pos end
	function ply:IsOnGround () return true end
	function ply:PrintMessage (_, text) self.told [#self.told + 1] = text end
	function ply:GetEyeTrace () return { HitPos = { x = 150, y = 50, z = 0 } } end
	return ply
end

-- The binary's engine, as a walker asks it: what it was told, in order. found: whether its
-- searches find their goals; outcome: what PathOutcome answers.
local function FakeEngine (found)
	local engine = { told = {}, found = found }
	function engine.Insert () end
	function engine.End () end
	function engine.Stack () return {} end
	function engine.GroupStack () return {} end
	function engine.OverrideComponent () return {} end
	function engine.SetBodyMeasures (ply, measures) engine.told [#engine.told + 1] = { "SetBodyMeasures", ply, measures } end
	function engine.ComputePath (path, ply, goal, spec)
		engine.told [#engine.told + 1] = { "ComputePath", path, goal, spec }
		path.valid = engine.found
		return engine.found, 0
	end
	function engine.DispatchVInputs (ply, commands)
		engine.told [#engine.told + 1] = { "DispatchVInputs", ply, commands }
	end
	function engine.StopDispatchingVInputs (ply) engine.told [#engine.told + 1] = { "StopDispatchingVInputs", ply } end
	function engine.PathOutcome () return engine.outcome end
	return engine
end

local function Services (found)
	local services = { hooks = {}, now = 10, made = {} }
	function services.CreateBot (name)
		local ply = FakePlayer (name)
		services.made [#services.made + 1] = ply
		return ply
	end
	services.Engine = FakeEngine (found ~= false)
	function services.Now () return services.now end
	function services.Angle (p, y, r) return { p = p, y = y, r = r } end
	function services.RunConCommand () return false end
	function services.AddHook (name, _, fn) services.hooks [name] = fn end
	return services
end

local function FakePath ()
	local path = { valid = false }
	function path:IsValid () return self.valid end
	function path:GetAllSegments () return { { pos = { x = 60, y = 50, z = 0 } }, { pos = { x = 150, y = 50, z = 0 } } } end
	return path
end

-- Its base's search under the tick's shared budget, which here never runs out: the engine's own
-- search, the walker's fake engine's. The harness's own is put back as the file ends.
local ComputeBudgeted = Path.ComputeBudgeted
function Path.ComputeBudgeted (path, ply, goal, spec)
	return Player.current.Engine.ComputePath (path, ply, goal, spec)
end

local MEASURES = { stepHeight = 18, hullWidth = 32 }

-- The path, the measures and the clearance the fakes give every walker made in these tests.
local class = Player.Get (Walker.NAME)
class.NewPath = function () return FakePath () end
class.GetBodyMeasures = function () return MEASURES end
class.PathClearance = function () return "clearance" end

-- A walker, its services, its input controller and the engine it asks.
local function Made (found)
	local services = Services (found)
	Player.Install (services)
	local ply = Player.Create (Walker.NAME, "Walker")
	return ply, services, Player.InputController (ply), services.Engine
end

local function Tick (services)
	services.now = services.now + 0.1
	services.hooks.Think ()
end

local function Told (engine, name)
	for _, call in ipairs (engine.told) do
		if call [1] == name then return call end
	end
end

T.test ("a walker is a bot player of its own class, on the base's", function ()
	local ply, _, inputController = Made ()
	T.eq (Player.Of (ply), Walker.NAME, "its class")
	T.eq (inputController.Behavior, Player.Get (Player.ROOT_CLASS).Behavior, "the base's root: it has nothing to tick")
	T.eq (inputController:WalkStatus (ply), nil, "sent nowhere yet")
	T.eq (class.Folder, "nextbots/nextbot_walker", "loaded from its folder")
	T.eq (class.LocomotionDefaults.RunSpeed, Player.Get (Player.ROOT_CLASS).LocomotionDefaults.RunSpeed, "a player's paces")
end)

T.test ("sent somewhere, it is driven along a path fitted to its body and steers nothing in Lua", function ()
	local ply, services, inputController, engine = Made ()
	local goal = { x = 150, y = 50, z = 0 }
	local points = inputController:WalkTo (ply, goal)
	T.eq (#points,                              2,        "the path's own points")
	T.eq (Told (engine, "SetBodyMeasures") [3], MEASURES, "its measures given the binary")
	local compute = Told (engine, "ComputePath")
	T.eq (compute [4].fit,       MEASURES,    "the path laid where its body fits")
	T.eq (compute [4].clearance, "clearance", "its hull's clearance priced")
	local orders = Told (engine, "DispatchVInputs") [3]
	T.eq (orders.path,                      compute [2],                       "driven along that path")
	T.eq (orders.speed,                     class.LocomotionDefaults.RunSpeed, "at its run")
	T.eq (orders.target,                    nil,                               "and sent to no point")
	T.eq (inputController:WalkStatus (ply), Walker.MOVING,                     "under way")
	Tick (services)
	T.eq (inputController.state.loco.goal, nil, "its Lua locomotion asked nothing")
end)

T.test ("its keys are its drive's while it follows", function ()
	local ply, _, inputController = Made ()
	local composed = 0
	inputController.ComposeUserCmd = function () composed = composed + 1 return nextbot2.player.usercmd.New ({}) end
	local cmd = { SetButtons = function () end, SetForwardMove = function () end, SetSideMove = function () end,
		SetViewAngles = function () end, SetImpulse = function () end, SetUpMove = function () end }
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	inputController:StartCommand (ply, cmd)
	T.eq (composed, 0, "no command composed in Lua")
end)

T.test ("how its walk stands is the engine's word on its path, wherever the walker stands", function ()
	local ply, _, inputController, engine = Made ()
	local goal = { x = 150, y = 50, z = 0 }
	inputController:WalkTo (ply, goal)
	T.eq (inputController:WalkStatus (ply), Walker.MOVING, "under way until the follower lets it go")
	-- at a ladder's foot under its goal, within reach across the ground and in height
	ply.pos = { x = 150, y = 50, z = -79 }
	engine.outcome = "failed"
	T.eq (inputController:WalkStatus (ply), Walker.STUCK, "let go short of it, however near it stands")
	engine.outcome = "stuck"
	T.eq (inputController:WalkStatus (ply), Walker.STUCK, "given up, stuck on the way")
	ply.pos = { x = 0, y = 0, z = 0 }
	engine.outcome = "arrived"
	T.eq (inputController:WalkStatus (ply), Walker.REACHED, "arrived, wherever the engine's goal had it stop")
end)

T.test ("a walk whose path something other than its follower let go of is over, short of its goal", function ()
	local ply, _, inputController, engine = Made ()
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	-- invalidated by Lua, or by the mesh changing under it: the follower ran on it and let it go of nothing
	Told (engine, "ComputePath") [2].valid = false
	T.eq (engine.outcome,                   nil,          "the engine has no word on it")
	T.eq (inputController:WalkStatus (ply), Walker.STUCK, "not under way, and not arrived")
	engine.outcome = "arrived"
	T.eq (inputController:WalkStatus (ply), Walker.REACHED, "the engine's word, where it has one, first")
end)

T.test ("the path its follower walks it along is among its paths, its locomotion's", function ()
	local ply, _, inputController, engine = Made ()
	T.eq (#inputController:GetPaths (ply), 0, "none before it is sent")
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	local paths = inputController:GetPaths (ply)
	T.eq (#paths,          1,                                "its one path")
	T.eq (paths [1].path,  Told (engine, "ComputePath") [2], "the followed path")
	T.eq (paths [1].owner, "locomotion",                     "its locomotion's")
	inputController:StopFollowing (ply)
	T.eq (#inputController:GetPaths (ply), 0, "none once let go")
end)

T.test ("somewhere the engine finds no path to, it does not set out", function ()
	local ply, _, inputController, engine = Made (false)
	T.eq (inputController:WalkTo (ply, { x = 250, y = 50, z = 40 }), nil,                "no route")
	T.eq (inputController:WalkStatus (ply),                          Walker.UNREACHABLE, "said so")
	T.eq (Told (engine, "DispatchVInputs"),                          nil,                "and it is not driven")
end)

T.test ("a death, or a new life, ends the walk and its drive", function ()
	local ply, services, inputController, engine = Made ()
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	inputController:OnDeath (ply)
	T.eq (inputController:WalkStatus (ply),            nil, "killed: no walk")
	T.eq (Told (engine, "StopDispatchingVInputs") [2], ply, "its keys its own again")
	inputController:WalkTo (ply, { x = 150, y = 50, z = 0 })
	services.hooks.PlayerSpawn (ply)
	T.eq (inputController:WalkStatus (ply), nil, "respawned: no walk")
end)

T.test ("nothing of it walks in Lua", function ()
	local text = assert (io.open ("addons/nextsoldier/lua/nextbots/nextbot_walker/init.lua")):read ("*a")
	for _, name in ipairs ({ "path_delegate", "nav_route", "follow_engine", "FollowsEngine", "UpdateWalk", "WalkSteer", "unbound" }) do
		T.eq (text:find (name, 1, true), nil, name)
	end
end)

-- The console commands, installed with a recording add and an allowed rule, the bots of the
-- tests before removed.
local function Commands (allowed)
	local services = Player.current
	for _, ply in nextbot2.player.Iterator () do services.hooks.EntityRemoved (ply) end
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
	T.eq (inputController:WalkStatus (ply), Walker.MOVING, "sent to the point given")
	inputController:OnDeath (ply)
	local caller = FakePlayer ("admin")
	commands.nb2_walker_goto (caller, "nb2_walker_goto", {})
	T.eq (inputController:WalkStatus (ply),             Walker.MOVING, "sent where its caller looks")
	T.eq (told [#told]:find ("1 of 1", 1, true) ~= nil, true,          "how many have a route")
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

T.test ("on a server that makes no bot player, nb2_walker_add adds none and says why", function ()
	local services = Services ()
	services.Engine = { refused = "no binary in a harness" }
	Player.Install (services)
	local commands, told = Commands (true)
	commands.nb2_walker_add (nil, "nb2_walker_add", { "Pat" })
	T.eq (#services.made,                                           0,    "none made")
	T.eq (told [1]:find ("no binary in a harness", 1, true) ~= nil, true, "the binding's own reason")
end)

Path.ComputeBudgeted = ComputeBudgeted

T.finish ()
