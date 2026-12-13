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

T.finish ()
