-- nextbot2.player: the CLuaNextBotPlayer, a bot player (NextBotPlayer<CGMOD_Player>) run
-- by an input controller, an instance of its BOT class: base_nextbot2's interface for a player, its
-- profile, its root in the engine's Behavior, its life; and what a player has besides: the
-- console commands it runs and the user command it is given. The input controller is handed the player as
-- me, as an action is; nothing of it goes in the player. Its components (locomotion, body,
-- vision) answer the engine from Lua tables (nextbot2.engine.OverrideComponent). Over fakes of the engine
-- and of the player.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player
local VInputCmd = VInputCmd
local PlayerBody = nextbot2.body.player_body

local Vec
local VecMeta = {}
VecMeta.__index = VecMeta
function VecMeta:Length2D () return math.sqrt (self.x * self.x + self.y * self.y) end
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, VecMeta) end

-- GMod's math.NormalizeAngle: an angle in degrees brought into [-180, 180).
function math.NormalizeAngle (a) return (a + 180) % 360 - 180 end

-- A bot player as the engine makes one: the fields it is given live in its entity table.
local function FakePlayer (name)
	local ply = { said = {}, selected = {}, health = 0, alive = true, onGround = true, crouching = false }
	-- its eyes, where the engine last turned them
	ply.eyes = { p = 0, y = 0, r = 0 }
	function ply:GetTable () return self end
	function ply:Nick () return name end
	function ply:IsPlayer () return true end
	function ply:GetClass () return "player" end
	function ply:SetHealth (h) self.health = h end
	function ply:SetMaxHealth (h) self.maxHealth = h end
	function ply:Alive () return self.alive end
	function ply:GetPos () return Vec (0, 0, 0) end
	function ply:EyePos () return Vec (0, 0, 64) end
	function ply:EyeAngles () return self.eyes end
	function ply:IsOnGround () return self.onGround end
	function ply:Crouching () return self.crouching end
	function ply:GetVelocity () return Vec (3, 4, 0) end
	-- its hulls and step, which its base's searches give the engine as its body's measures
	function ply:GetHull () return Vec (-16, -16, 0), Vec (16, 16, 72) end
	function ply:GetHullDuck () return Vec (-16, -16, 0), Vec (16, 16, 36) end
	function ply:GetStepSize () return 18 end
	function ply:Say (text, team) self.said [#self.said + 1] = { text = text, team = team or false } end
	function ply:Kill () self.alive = false end
	function ply:SelectWeapon (class) self.selected [#self.selected + 1] = class end
	return ply
end

-- The engine as the binary publishes it, recording what it is asked.
local function FakeEngine ()
	local engine = { inserted = {}, puppeted = {}, ended = {} }
	function engine.Insert (bot, action, me) engine.inserted [#engine.inserted + 1] = { bot = bot, action = action, me = me } end
	function engine.End (bot) engine.ended [#engine.ended + 1] = bot end
	-- what a bot player's keys and walks are the engine's by (nextbot2.player.Refused asks for them)
	function engine.DispatchVInputs () end
	function engine.ComputePath () end
	function engine.SetBodyMeasures () end
	-- no drive left it on a ladder
	function engine.LettingGoOfLadder () return false end
	function engine.Stack () return {} end
	function engine.GroupStack () return {} end
	function engine.OverrideComponent (bot, kind, puppet)
		engine.puppeted [kind] = { bot = bot, puppet = puppet }
		return {}
	end
	return engine
end

local function Services (engine, made)
	local services = { hooks = {}, ran = {}, now = 10 }
	function services.CreateBot (name)
		local ply = made or FakePlayer (name)
		return ply
	end
	services.Engine = engine
	function services.Now () return services.now end
	function services.Angle (p, y, r) return { p = p, y = y, r = r } end
	function services.RunConCommand (ply, name, args, argStr)
		services.ran [#services.ran + 1] = { ply = ply, name = name, args = args, argStr = argStr }
		return true
	end
	function services.AddHook (name, id, fn) services.hooks [name] = fn end
	return services
end

-- A bot of class over a fake engine (fields added to it): the player, the engine, the
-- services, and the bot's input controller.
local function Made (class, fields)
	local engine = FakeEngine ()
	for k, v in pairs (fields or {}) do engine [k] = v end
	local services = Services (engine)
	Player.Install (services)
	local ply = Player.Create (class, "Bot")
	return ply, engine, services, Player.InputController (ply)
end

-- The component of kind the engine was handed for a bot (Made's engine).
local function Handed (engine, kind) return engine.puppeted [kind].puppet end

-- A class's own behaviour, deriving from the base's root, as base_nextbot2's classes do.
local BaseRoot = action_registry.Get ("NextBotPlayer")
local TestRoot = action_registry.Register ("TestPlayerRoot", {}, "NextBotPlayer")
function TestRoot:OnStart (me)
	local inputController = Player.InputController (me)
	inputController.started = inputController.started + 1
	return self:Continue ()
end
function TestRoot:Update (me, interval)
	local inputController = Player.InputController (me)
	inputController.updated = inputController.updated + interval
	return BaseRoot.Update (self, me, interval)
end

Player.Register ("test_player",
	{
		Base = "base_nextbot_player",
		Behavior = "TestPlayerRoot",
		LocomotionDefaults = { RunSpeed = 300 },
		started = 0,
		updated = 0
	}
)
local TestClass = Player.Get ("test_player")
function TestClass:GetInitialAction (me) return { name = "TestFirst", me = me } end

T.test ("the services are held to their port", function ()
	T.eq (pcall (Player.Install, {}), false, "a table lacking them is refused")
end)

T.test ("a class reads through to its base, its profile's tables too", function ()
	local class = Player.Get ("test_player")
	T.eq (class.LocomotionDefaults.RunSpeed,  300, "its own")
	T.eq (class.LocomotionDefaults.WalkSpeed, Player.Get ("base_nextbot_player").LocomotionDefaults.WalkSpeed, "its base's")
	T.eq (type (class.Initialize),            "function", "its base's methods")
end)

T.test ("a class is refused when its base is not one", function ()
	Player.Register ("test_orphan", { Base = "no_such_base" })
	T.eq (pcall (Player.Get, "test_orphan"),           false, "an unknown base")
	T.eq (pcall (Player.Get, "test_never_registered"), false, "an unknown class")
	Player.Register ("test_loop", { Base = "test_loop" })
	T.eq (pcall (Player.Get, "test_loop"), false, "its own base")
end)

-- What a class's file asks as it loads, to find what its last load left on the class (a table it
-- keeps across a reload): Get refuses a name not registered.
T.test ("a name is registered once a class is, whatever its base, and not before", function ()
	T.eq (Player.IsRegistered ("test_player"),           true,  "a class registered")
	T.eq (Player.IsRegistered ("test_orphan"),           true,  "one whose base is not, all the same")
	T.eq (Player.IsRegistered ("test_never_registered"), false, "a name never registered")
end)

T.test ("a class's bot gets its input controller, root and components, and its health is the game's", function ()
	local ply, engine, _, inputController = Made ("test_player")
	T.eq (Player.Of (ply),           "test_player", "it is one")
	T.eq (inputController ~= nil,    true,          "its input controller")
	T.eq (inputController.ClassName, "test_player", "of its class")
	T.eq (ply.health,                0,             "a regular player's: the gamemode spawns it")
	T.eq (#engine.inserted,          1,             "its root inserted")
	local root = engine.inserted [1]
	T.eq (root.bot,         ply,              "on it")
	T.eq (root.me,          ply,              "handing its actions the player")
	T.eq (root.action.name, "TestPlayerRoot", "its class's behaviour")
	for _, kind in ipairs ({ "locomotion", "body", "vision" }) do
		T.eq (engine.puppeted [kind] and engine.puppeted [kind].bot, ply, kind .. " overridden")
	end
	local loco = Handed (engine, "locomotion")
	T.eq (loco.inputController,        inputController,            "its locomotion is its input controller's")
	T.eq (getmetatable (loco).__index, nextbot2.player.Locomotion, "the base's locomotion")
end)

T.test ("nothing of its input controller goes in the player: GMod's own methods cannot hide one", function ()
	local ply, _, _, inputController = Made ("test_player")
	for _, name in ipairs ({ "StartCommand", "Initialize", "OnSpawn", "Think", "LocomotionDefaults", "Behavior", "state" }) do
		T.eq (rawget (ply, name), nil, name .. " not on the player")
	end
	T.eq (type (inputController.StartCommand),      "function", "its class's methods are its input controller's")
	T.eq (rawget (inputController, "state") ~= nil, true,       "its state is its input controller's own")
end)

T.test ("each bot's input controller is its own: its state and its profile, read through to its class's", function ()
	local a, _, _, controllerA = Made ("test_player")
	local b, _, _, controllerB = Made ("test_player")
	T.eq (controllerA ~= controllerB,             true, "two input controllers")
	T.eq (controllerA.state ~= controllerB.state, true, "two states")
	controllerA.LocomotionDefaults.RunSpeed = 50
	T.eq (controllerA.LocomotionDefaults.RunSpeed,                50,          "changed on one")
	T.eq (controllerB.LocomotionDefaults.RunSpeed,                300,         "not the other's")
	T.eq (Player.Get ("test_player").LocomotionDefaults.RunSpeed, 300,         "nor its class's")
	T.eq (Player.InputController (a),                             controllerA, "each player's own")
	T.eq (Player.InputController (b),                             controllerB, "each player's own")
end)

T.test ("with no binary no bot player is made, saying why", function ()
	local made = 0
	local services = Services ({ refused = "server.dll is not loaded" })
	function services.CreateBot ()
		made = made + 1
		return FakePlayer ("Bot")
	end
	Player.Install (services)
	local ply, why = Player.Create ("test_player", "Bot")
	T.eq (ply, nil, "none made")
	T.eq (made, 0, "no player asked of the game: none to be left without an input controller")
	T.eq (why:find ("server.dll is not loaded", 1, true) ~= nil, true, "the binding's own reason")
	T.eq (Player.Refused (), why, "what the server answers anyone who asks")
	local stray = FakePlayer ("Stray")
	local ok, refusal = pcall (Player.Attach, stray, "test_player")
	T.eq (ok,                                                        false, "nor is a player made one")
	T.eq (refusal:find ("server.dll is not loaded", 1, true) ~= nil, true,  "saying why")
	T.eq (Player.Of (stray),                                         nil,   "left a plain player")
end)

T.test ("a binary that drives no bot player, or follows no path, makes none either", function ()
	local undriven = FakeEngine ()
	undriven.DispatchVInputs = nil
	Player.Install (Services (undriven))
	local ply, why = Player.Create ("test_player", "Bot")
	T.eq (ply,                                                    nil,  "none: its keys would be no one's")
	T.eq (why:find ("dispatches no bot player's VInputs") ~= nil, true, "why")
	local searchless = FakeEngine ()
	searchless.ComputePath, searchless.ComputePathRefused = nil, "Path:Compute is not read"
	Player.Install (Services (searchless))
	ply, why = Player.Create ("test_player", "Bot")
	T.eq (ply,                                                   nil,  "none: nothing would find its way")
	T.eq (why:find ("Path:Compute is not read", 1, true) ~= nil, true, "the binary's own reason")
	local pathless = FakeEngine ()
	pathless.DispatchVInputsPathRefused = "PathFollower::Update is not read"
	Player.Install (Services (pathless))
	ply, why = Player.Create ("test_player", "Bot")
	T.eq (ply,                                                           nil,  "none: nothing would walk it")
	T.eq (why:find ("PathFollower::Update is not read", 1, true) ~= nil, true, "the binary's own reason")
	local unmeasured = FakeEngine ()
	unmeasured.HullClearanceRefused = "a nav area's corners are not read"
	Player.Install (Services (unmeasured))
	ply, why = Player.Create ("test_player", "Bot")
	T.eq (ply, nil, "none: its paths would lead where it does not fit")
	T.eq (why:find ("a nav area's corners are not read", 1, true) ~= nil, true, "the binary's own reason")
	Player.Install (Services (FakeEngine ()))
	T.eq (Player.Refused (), nil, "a binary that does both refuses nothing")
end)

T.test ("bound, its Think leaves its root to the engine", function ()
	local _, _, services, inputController = Made ("test_player")
	services.hooks.Think ()
	services.now = services.now + 1
	services.hooks.Think ()
	T.eq (inputController.started, 0, "the engine starts it")
	T.eq (inputController.updated, 0, "the engine updates it")
end)

T.test ("no slot for a bot makes none", function ()
	local services = Services (FakeEngine ())
	function services.CreateBot () return nil end
	Player.Install (services)
	local ply, why = Player.Create ("test_player", "Bot")
	T.eq (ply, nil,            "none")
	T.eq (why, Player.NO_SLOT, "and why: the game's, not the binary's")
end)

T.test ("a kind the binary does not override is driven from Lua and says why; the rest are overridden", function ()
	local why = "ILocomotion's slot order is not yet read from the binary"
	local ply, engine, _, inputController = Made ("test_player", { OverrideComponentRefused = { locomotion = why } })
	T.eq (engine.puppeted.locomotion,                            nil, "locomotion not overridden")
	T.eq (inputController.state.components.refused.locomotion,   why, "why")
	T.eq (engine.puppeted.body and engine.puppeted.body.bot,     ply, "its body overridden")
	T.eq (engine.puppeted.vision and engine.puppeted.vision.bot, ply, "its vision overridden")
end)

-- The components are tables of methods on the collection itself, by the engine's names for them
-- in COMPONENTS; no module of their own.
T.test ("the components are published on nextbot2.player, and nextbot2.player.actors is gone", function ()
	T.eq (type (Player.Locomotion),                  "table",           "Locomotion")
	T.eq (type (Player.Body),                        "table",           "Body")
	T.eq (type (Player.Vision),                      "table",           "Vision")
	T.eq (Player.COMPONENTS.locomotion,              Player.Locomotion, "COMPONENTS: locomotion")
	T.eq (Player.COMPONENTS.body,                    Player.Body,       "body")
	T.eq (Player.COMPONENTS.vision,                  Player.Vision,     "vision")
	T.eq (Player.actors,                             nil,               "no actors on the collection")
	T.eq (package.loaded ["nextbot2.player.actors"], nil,               "nor a module of that name")
end)

T.test ("a class supplies a kind's table by GetComponentClass and reaches its own by GetComponent", function ()
	local ply, engine, _, inputController = Made ("test_player")
	for _, kind in ipairs ({ "locomotion", "body", "vision" }) do
		T.eq (inputController:GetComponentClass (ply, kind), Player.COMPONENTS [kind], kind .. ": the base's")
		T.eq (inputController:GetComponent (ply, kind), Handed (engine, kind), kind .. ": the one handed the engine")
	end
	local base = Player.Get ("base_nextbot_player")
	T.eq (base.Actor,                   nil, "no Actor")
	T.eq (base.ActorOf,                 nil, "no ActorOf")
	T.eq (base.ActorComponents,         nil, "no ActorComponents")
	T.eq (inputController.state.actors, nil, "no state.actors")
end)

T.test ("a class answering no table for a kind leaves that component the engine's own", function ()
	Player.Register ("test_player_plain", { Base = "test_player" })
	local Plain = Player.Get ("test_player_plain")
	function Plain:GetComponentClass (me, kind)
		if kind ~= "body" then return Player.COMPONENTS [kind] end
	end
	local ply, engine, _, inputController = Made ("test_player_plain")
	T.eq (engine.puppeted.body,                          nil,             "its body not overridden")
	T.eq (inputController:GetComponent (ply, "body"),    nil,             "and it has none")
	T.eq (Handed (engine, "locomotion").inputController, inputController, "its locomotion overridden")
end)

-- The command it presses this tick, as StartCommand writes it.
local function Pressed (ply)
	local cmd, set = {}, {}
	function cmd:ClearMovement () end
	function cmd:ClearButtons () end
	function cmd:SetButtons (b) set.buttons = b end
	function cmd:SetForwardMove (v) set.forward = v end
	function cmd:SetSideMove (v) set.side = v end
	function cmd:SetUpMove (v) set.up = v end
	function cmd:SetImpulse (v) set.impulse = v end
	function cmd:SetMouseX (x) set.mousex = x end
	function cmd:SetMouseY (y) set.mousey = y end
	-- the engine turns the player's eyes to the command's
	function cmd:SetViewAngles (a) set.angles, ply.eyes = a, a end
	Player.InputController (ply):StartCommand (ply, cmd)
	return set
end

-- A Source server's tick, TF2's 66 a second: the time between the commands Turned presses.
local TICK = 1 / 66

-- Ticks enough for its eyes to settle after a turn of degrees: the turn at TURN_RATE, plus its first
-- tick, which has no time behind it to turn in, and for an aim's pan, ten periods of its hand's spring.
local function SettleTicks (inputController, degrees, pans)
	local ticks = math.ceil (degrees / (PlayerBody.TURN_RATE * TICK)) + 1
	if pans then ticks = ticks + math.ceil (10 / (inputController.VInputsPan.frequency * TICK)) end
	return ticks
end

-- The command it presses on the last of ticks, the clock moved a tick after each; before, when
-- given, runs ahead of each, as an engine's calls come ahead of the command.
local function Turned (ply, services, ticks, before)
	local set
	for _ = 1, ticks do
		if before then before () end
		set = Pressed (ply)
		services.now = services.now + TICK
	end
	return set
end

T.test ("its root sets its pace each update: its run, held to its walk while its battery is spent (batteries on)", function ()
	nextbot2.behavior.battery.Enable (true)
	local ply, engine, _, inputController = Made ("test_player")
	local root = engine.inserted [1].action
	root:Update (ply, 0.1)
	T.eq (inputController.state.loco.pace,                                                     300,  "its run")
	T.eq (inputController:GetBattery ():Level (10) < inputController.BatteryDefaults.Capacity, true, "a sprint is paid for")
	inputController:SpendBattery (ply, inputController.BatteryDefaults.Capacity)
	T.eq (inputController:IsExhausted (ply), true, "spent")
	root:Update (ply, 0.1)
	T.eq (inputController.state.loco.pace, inputController.LocomotionDefaults.WalkSpeed, "held to its walk")
	T.eq (root:ShouldRetreat (ply),        nextbot2.behavior.action.ANSWER_YES,          "it would rather retreat")
	Handed (engine, "locomotion"):Approach (ply, Vec (1000, 0, 0), 1)
	T.near (Pressed (ply).forward, inputController.LocomotionDefaults.WalkSpeed, 1e-6, "its command at that pace")
	nextbot2.behavior.battery.Enable (false)
end)

T.test ("batteries off (the default), its run is never held to its walk however it sprints", function ()
	local ply, engine, _, inputController = Made ("test_player")
	local root = engine.inserted [1].action
	inputController:SpendBattery (ply, inputController.BatteryDefaults.Capacity)
	T.eq (inputController:IsExhausted (ply), false, "never spent")
	root:Update (ply, 0.1)
	T.eq (inputController.state.loco.pace,                                 300,   "its run")
	T.eq (root:ShouldRetreat (ply) == nextbot2.behavior.action.ANSWER_YES, false, "no retreat for want of charge")
end)

-- A bot player has no legs of its own: the responder a class equips (GetResponder), the tree
-- beside its behaviour, goes in when it answers one, and a Legs field names nothing.
T.test ("the responder its class equips goes in beside its behaviour; none by default", function ()
	local responder = { name = "TestResponder" }
	Player.Register ("test_equipped", { Base = "test_player", GetResponder = function (self, me) return responder end })
	local grouped
	local function Group (bot, action, me) grouped = { bot = bot, action = action, me = me } end
	local ply = Made ("test_equipped", { InsertGroup = Group })
	T.eq (grouped and grouped.bot, ply,       "inserted on it")
	T.eq (grouped.me,              ply,       "handing its actions the player")
	T.eq (grouped.action,          responder, "the responder it answered")
	grouped = nil
	Made ("test_player", { InsertGroup = Group })
	T.eq (grouped, nil, "the base equips none")
	Player.Register ("test_legged", { Base = "test_player", Legs = "TestPlayerRoot" })
	Made ("test_legged", { InsertGroup = Group })
	T.eq (grouped, nil, "a Legs field names nothing")
	local base = Player.Get ("base_nextbot_player")
	T.eq (base.LegsAction,          nil,        "no LegsAction")
	T.eq (type (base.GetResponder), "function", "GetResponder in its place")
end)

T.test ("its root starts the bot, updates it and contains its first action, handed the player", function ()
	local ply, engine, _, inputController = Made ("test_player")
	local root = engine.inserted [1].action
	root:OnStart (ply)
	T.eq (inputController.started, 1, "its behaviour started")
	root:Update (ply, 0.25)
	T.eq (inputController.updated, 0.25, "updated, told the interval")
	local first = root:InitialContainedAction (ply)
	T.eq (first.name, "TestFirst", "its first action")
	T.eq (first.me,   ply,         "its input controller told the player")
end)

T.test ("a command the engine hands its root (nb_command) is a command it runs", function ()
	local ply, engine = Made ("test_player")
	engine.inserted [1].action:OnCommandString (ply, "say hi")
	T.eq (ply.said [1] and ply.said [1].text, "hi", "said")
end)

T.test ("its commands: its class first, then held keys, a player's own, then Lua's", function ()
	local ply, _, services, inputController = Made ("test_player")
	local heard, heardBy
	function inputController:OnCommand (me, name, args)
		if name == "taunt" then heard, heardBy = args [1], me return true end
	end
	inputController:RunCommand (ply, "taunt loud; +attack; say_team go; kill; use weapon_smg1; mycmd 1 2")
	T.eq (heard, "loud", "its class's")
	T.eq (heardBy, ply, "as the player")
	T.eq (VInputCmd.Has (inputController.state.input.held, "attack"), true, "held")
	T.eq (ply.said [1].text, "go", "said")
	T.eq (ply.said [1].team, true, "to its team")
	T.eq (ply.alive, false, "killed")
	T.eq (ply.selected [1], "weapon_smg1", "its weapon")
	T.eq (#services.ran, 1, "only the one left over goes to Lua's console commands")
	T.eq (services.ran [1].name, "mycmd", "named")
	T.eq (services.ran [1].ply, ply, "as it")
	T.eq (services.ran [1].argStr, "1 2", "its argument string")
end)

T.test ("sent somewhere through its locomotion, it runs at it, looking where it goes", function ()
	local ply, engine, services, inputController = Made ("test_player")
	local Loco = Handed (engine, "locomotion")
	T.eq (Loco:Approach (ply, Vec (0, 1000, 0), 1), true, "the engine's call handled")
	T.eq (Loco:IsAttemptingToMove (ply),            true, "moving")
	local set = Turned (ply, services, SettleTicks (inputController, 90))
	T.near (set.angles.y, 90,                                          1e-6, "faces its way")
	T.near (set.forward,  inputController.LocomotionDefaults.RunSpeed, 1e-6, "runs ahead")
	T.near (set.side,     0,                                           1e-6, "straight")
	Loco:Stop (ply)
	set = Pressed (ply)
	T.eq (set.forward, 0, "stopped")
end)

T.test ("it walks at a walk, and jumps once when asked", function ()
	local ply, engine, _, inputController = Made ("test_player")
	local Loco = Handed (engine, "locomotion")
	Loco:Walk (ply)
	T.eq (Loco:IsRunning (ply), false, "walking")
	Loco:Approach (ply, Vec (1000, 0, 0), 1)
	Loco:Jump (ply)
	local set = Pressed (ply)
	T.near (set.forward, inputController.LocomotionDefaults.WalkSpeed, 1e-6, "at a walk")
	T.eq (VInputCmd.Has (set.buttons, "jump"),           true,  "jumps")
	T.eq (VInputCmd.Has (Pressed (ply).buttons, "jump"), false, "once")
end)

T.test ("its goal reached, it stands and is let go", function ()
	local ply, engine = Made ("test_player")
	local Loco = Handed (engine, "locomotion")
	Loco:Approach (ply, Vec (nextbot2.body.player_body.ARRIVE - 1, 0, 0), 1)
	local set = Pressed (ply)
	T.eq (set.forward,                   0,     "stands")
	T.eq (Loco:IsAttemptingToMove (ply), false, "let go")
end)

T.test ("turned by its locomotion, it looks level that way, this tick only", function ()
	local ply, engine, services, inputController = Made ("test_player")
	local function Face () Handed (engine, "locomotion"):FaceTowards (ply, Vec (0, 1000, -500)) end
	local set = Turned (ply, services, SettleTicks (inputController, 90), Face)
	T.near (set.angles.y, 90, 1e-6, "that way")
	T.eq (set.angles.p,                                       0,     "level")
	T.eq (Handed (engine, "body"):IsHeadAimingOnTarget (ply), false, "not an aim")
	T.eq (Pressed (ply).angles,                               nil,   "once")
end)

T.test ("aimed at an entity, it looks at its centre", function ()
	local ply, engine, services, inputController = Made ("test_player")
	local target = { WorldSpaceCenter = function () return Vec (-1000, 0, 64) end }
	-- the aim lasts while its eyes pan there, which takes longer than a second
	local ticks = SettleTicks (inputController, 180, true)
	Handed (engine, "body"):AimHeadTowardsEntity (ply, target, 1, ticks * TICK, "test")
	T.near (math.abs (Turned (ply, services, ticks).angles.y), 180, 1e-6, "-x")
end)

T.test ("its head aims where its body is told, over where it goes", function ()
	local ply, engine, services, inputController = Made ("test_player")
	local Body = Handed (engine, "body")
	Handed (engine, "locomotion"):Approach (ply, Vec (1000, 0, 0), 1)
	-- the aim lasts while its eyes pan there, which takes longer than a second
	local ticks = SettleTicks (inputController, 90, true)
	T.eq (Body:AimHeadTowards (ply, Vec (0, -1000, 64), 1, ticks * TICK, "test"), true, "handled")
	local set = Turned (ply, services, ticks)
	T.near (set.angles.y, -90,                                          1e-6, "looks at it")
	T.near (set.side,     -inputController.LocomotionDefaults.RunSpeed, 1e-6, "still goes east: to its left")
	T.eq (Body:IsHeadAimingOnTarget (ply), true, "on target")
end)

T.test ("an aim lasts its duration; a lower priority does not take it before", function ()
	local ply, engine, services, inputController = Made ("test_player")
	local Body = Handed (engine, "body")
	-- the aims last while its eyes pan there, which takes longer than a second
	local ticks = SettleTicks (inputController, 90, true)
	local lasts, aimed = ticks * TICK, services.now
	Body:AimHeadTowards (ply, Vec (0, 1000, 64),  2, lasts, "important")
	Body:AimHeadTowards (ply, Vec (0, -1000, 64), 1, lasts, "boring")
	T.near (Turned (ply, services, ticks).angles.y, 90, 1e-6, "the important one")
	services.now = aimed + 2 * lasts
	T.eq (Pressed (ply).angles, nil, "over: its eyes are its own")
end)

T.test ("crouched by its body's posture, it ducks", function ()
	local ply, engine = Made ("test_player")
	local Body = Handed (engine, "body")
	Body:SetDesiredPosture (ply, Body.CROUCH)
	T.eq (Body:GetDesiredPosture (ply),                  Body.CROUCH, "desired")
	T.eq (VInputCmd.Has (Pressed (ply).buttons, "duck"), true,        "ducks")
	ply.crouching = true
	T.eq (Body:GetActualPosture (ply), Body.CROUCH, "crouched")
end)

T.test ("a user command given replaces what it would press, once, held keys and all", function ()
	local ply, _, _, inputController = Made ("test_player")
	inputController:RunCommand (ply, "+duck; impulse 100")
	local given = { forward = 7, buttons = { "attack" }, pitch = 1, yaw = 2, weapon = "weapon_ar2" }
	inputController:SetVInputCmd (ply, given)
	local set = Pressed (ply)
	T.eq (set.forward,                           7,            "its move")
	T.eq (VInputCmd.Has (set.buttons, "attack"), true,         "its buttons")
	T.eq (VInputCmd.Has (set.buttons, "duck"),   true,         "and those held")
	T.eq (set.impulse,                           100,          "the impulse asked")
	T.eq (set.angles.y,                          2,            "its eyes")
	T.eq (ply.selected [1],                      "weapon_ar2", "its weapon")
	set = Pressed (ply)
	T.eq (set.forward,                         0,    "once")
	T.eq (set.impulse,                         0,    "the impulse once")
	T.eq (VInputCmd.Has (set.buttons, "duck"), true, "held still")
end)

T.test ("a class has the last word on its command", function ()
	local ply, _, _, inputController = Made ("test_player")
	function inputController:OnVInputCmd (me, cmd) return VInputCmd.With (cmd, VInputCmd.Buttons ({ "reload" })) end
	T.eq (VInputCmd.Has (Pressed (ply).buttons, "reload"), true, "its own")
end)

T.test ("a user command that is not one is refused as it is given", function ()
	local ply, _, _, inputController = Made ("test_player")
	T.eq (pcall (inputController.SetVInputCmd, inputController, ply, { forwrad = 1 }), false, "refused")
end)

T.test ("its components answer the engine from its input controller's profile", function ()
	local ply, engine, _, inputController = Made ("test_player")
	local Loco, Body, Vision = Handed (engine, "locomotion"), Handed (engine, "body"), Handed (engine, "vision")
	T.eq (Loco:GetRunSpeed (ply),   300,                                           "run")
	T.eq (Loco:GetWalkSpeed (ply),  inputController.LocomotionDefaults.WalkSpeed,  "walk")
	T.eq (Loco:GetStepHeight (ply), inputController.LocomotionDefaults.StepHeight, "step")
	T.eq (Loco:IsOnGround (ply),    true,                                          "on the ground")
	T.near (Loco:GetSpeed (ply), 5, 1e-6, "its speed across the ground")
	T.eq (Loco:SetDesiredSpeed (ply, 42), true,                                       "handled")
	T.eq (Loco:GetDesiredSpeed (ply),     42,                                         "kept")
	T.eq (Body:GetHullHeight (ply),       inputController.BodyDefaults.HullHeight,    "hull")
	T.eq (Vision:GetFieldOfView (ply),    inputController.VisionDefaults.FieldOfView, "its default view")
	Vision:SetFieldOfView (ply, 45)
	T.eq (Vision:GetFieldOfView (ply),        45,                                            "narrowed")
	T.eq (Vision:GetDefaultFieldOfView (ply), inputController.VisionDefaults.FieldOfView,    "its default kept")
	T.eq (Vision:GetMaxVisionRange (ply),     inputController.VisionDefaults.MaxVisionRange, "range")
	local ignored
	function inputController:IsIgnoring (me, ent) ignored = { me, ent } return true end
	T.eq (Vision:IsIgnored (ply, "ent"),               true, "its input controller's IsIgnoring")
	T.eq (ignored [1] == ply and ignored [2] == "ent", true, "handed the player and the entity")
end)

T.test ("the game's hooks reach its bots' input controllers, handing them the player, and only them", function ()
	local ply, engine, services, inputController = Made ("test_player")
	local hooks = services.hooks
	for _, name in ipairs ({ "StartCommand", "PlayerSpawn", "EntityTakeDamage", "DoPlayerDeath", "Think", "EntityRemoved" }) do
		T.eq (type (hooks [name]), "function", name)
	end
	local other = FakePlayer ("human")
	T.eq (pcall (hooks.EntityTakeDamage, other, {}), true, "another player is let be")

	local hurt, died, thought
	function inputController:OnInjured (me, dmg) hurt = { me, dmg } end
	function inputController:OnDeath (me, dmg) died = { me, dmg } end
	function inputController:Think (me) thought = me end
	local dmg = { GetAttacker = function () return other end }
	hooks.EntityTakeDamage (ply, dmg)
	T.eq (hurt [1] == ply and hurt [2] == dmg, true, "hurt")
	hooks.Think ()
	T.eq (thought, ply, "thinks")
	hooks.DoPlayerDeath (ply, other, dmg)
	T.eq (died [1] == ply and died [2] == dmg, true,  "its death")
	T.eq (inputController:IsAlive (ply),       true,  "its life is the player's")
	T.eq (inputController.state.life.alive,    false, "this life over")
	hooks.PlayerSpawn (ply)
	T.eq (inputController.state.life.alive, true, "a new life")
	hooks.EntityRemoved (ply)
	T.eq (engine.ended [1], ply, "its actions ended")
	T.eq (Player.Of (ply),  nil, "forgotten")
end)

-- A class whose mode inserts each life's tree itself (engine.End, then Insert): it has no root.
local Hosted = Player.Register ("test_player_hosted", { Base = "base_nextbot_player" })
function Hosted:GetRootAction (me) end

T.test ("a class that leaves its tree to its mode inserts none, and is debugged all the same", function ()
	local _, engine, _, inputController = Made ("test_player_hosted")
	T.eq (#engine.inserted,                   0,    "nothing inserted")
	T.eq (inputController.state.debug ~= nil, true, "its stacks shown")
end)

T.test ("after the game has done it, a bot hears it was hurt and that it died, and only its bots", function ()
	local ply, _, services, inputController = Made ("test_player")
	local hooks = services.hooks
	local other = FakePlayer ("human")
	local hurt, died
	function inputController:OnHurt (me, attacker, healthLeft, damage) hurt = { me, attacker, healthLeft, damage } end
	function inputController:OnDied (me, inflictor, attacker) died = { me, inflictor, attacker } end
	hooks.PlayerHurt (ply, other, 40, 60)
	T.eq (hurt and hurt [1], ply,   "the player")
	T.eq (hurt and hurt [2], other, "by whom")
	T.eq (hurt and hurt [3], 40,    "its health left")
	T.eq (hurt and hurt [4], 60,    "the damage taken")
	hooks.PlayerDeath (ply, "inflictor", other)
	T.eq (died and died [1],                           ply,         "the player")
	T.eq (died and died [2],                           "inflictor", "with what")
	T.eq (died and died [3],                           other,       "by whom")
	T.eq (pcall (hooks.PlayerHurt, other, ply, 10, 5), true,        "another player is let be")
	T.eq (pcall (hooks.PlayerDeath, other, ply, ply),  true,        "another's death too")
end)

T.test ("a class registered again reaches its live bots' input controllers, their profiles and state kept", function ()
	Player.Register ("test_player_reloaded", { Base = "base_nextbot_player", Answer = function () return 1 end })
	local ply, _, _, inputController = Made ("test_player_reloaded")
	local _, _, _, other = Made ("test_player")
	inputController.LocomotionDefaults.RunSpeed = 50
	inputController.state.mark = true
	Player.Register ("test_player_reloaded",
		{
			Base = "base_nextbot_player",
			Answer = function () return 2 end,
			LocomotionDefaults = { WalkSpeed = 77 }
		}
	)
	T.eq (Player.Refresh ("test_player_reloaded"),      1,               "one bot refreshed")
	T.eq (inputController:Answer (),                    2,               "its new method")
	T.eq (inputController.LocomotionDefaults.RunSpeed,  50,              "its own profile kept")
	T.eq (inputController.LocomotionDefaults.WalkSpeed, 77,              "reading through to the new class's")
	T.eq (inputController.state.mark,                   true,            "its state kept")
	T.eq (Player.InputController (ply),                 inputController, "the same input controller")
	T.eq (other.Answer,                                 nil,             "another class's bot let be")
end)

T.test ("its default hooks are base_nextbot2's", function ()
	local base = Player.Get ("base_nextbot_player")
	for _, name in ipairs ({ "SetupProfile", "OnProfile", "GetRootAction", "GetInitialAction", "Reset", "IsAlive", "IsDead",
		"OnInjured", "OnKilled", "OnDeath", "OnRemove", "GetDesiredSpeed", "Think",
		"BodyUpdate", "DebugStack", "DebugWatch", "DebugBehaviorChanged", "GetBattery", "IsExhausted",
		"SpendBattery", "RewardBattery", "OnNewEnemy", "OnEnemyChange", "OnLastEnemy",
		"OnSpotted", "OnLost", "GetAnimation", "OnHurt", "OnDied" }) do
			T.eq (type (base [name]), "function", name)
		end
end)

-- A bot player's path search: the engine's own, on the player itself, under the budget every
-- bot shares, bound by the annotations that bind it.
local function WithPathWorld (run)
	local world = { computed = {}, answer = true, reports = {}, told = nil }
	local saved = { Path = Path, hook = hook, Annotator = nav_notes.Annotator, host = nextbot2.host.current,
		SysTime = SysTime, CurTime = CurTime, IsValid = IsValid }
	Path =
	{
		ComputeBudgeted = function (path, bot, goal, spec)
			world.computed [#world.computed + 1] = { path = path, bot = bot, goal = goal, spec = spec, annotations = spec.annotations }
			return world.answer
		end
	}
	hook = { Run = function (name, ent, report) world.reports [#world.reports + 1] = { name = name, ent = ent, report = report } end }
	SysTime, CurTime = function () return 0 end, function () return 5 end
	IsValid = function (value) return value ~= nil end
	nav_notes.Annotator = function ()
		return { BriefPathCost = function (_, bot)
			world.briefed = bot
			return world.told
		end }
	end
	nextbot2.host.current =
	{
		PathDebug = function ()
			return
			{
				SOURCE_ENGINE = "engine",
				MoveOfSegment = function (kind) return "move" .. kind end,
				NewPathReport = function (report) return report end
			}
		end
	}
	local ok, why = pcall (run, world)
	Path, hook, SysTime, CurTime, IsValid = saved.Path, saved.hook, saved.SysTime, saved.CurTime, saved.IsValid
	nav_notes.Annotator, nextbot2.host.current = saved.Annotator, saved.host
	if not ok then error (why, 0) end
end

local function FakePath (points)
	local segments = {}
	for i, pos in ipairs (points) do segments [i] = { pos = pos, type = 0 } end
	return { GetAllSegments = function () return segments end }
end

T.test ("its path is searched for by the engine on the player itself, under the shared budget", function ()
	WithPathWorld (function (world)
		local ply, _, _, inputController = Made ("test_player")
		local path, goal, spec = FakePath ({}), Vec (1, 2, 3), { pricer = {} }
		T.eq (inputController:ComputePath (ply, path, goal, spec), true, "found")
		local asked = world.computed [1]
		T.eq (asked.path,        path, "its path")
		T.eq (asked.bot,         ply,  "the player: no other body searches for it")
		T.eq (asked.goal,        goal, "its goal")
		T.eq (asked.spec,        spec, "the spec it gave")
		T.eq (asked.annotations, nil,  "no annotation binds it")
		world.answer = nil
		T.eq (inputController:ComputePath (ply, path, goal, spec), nil, "refused by the tick's budget: it asks again")
		world.answer = false
		T.eq (inputController:ComputePath (ply, path, goal, spec), false, "no way found")
	end)
end)

T.test ("the annotations binding it close and price its search", function ()
	WithPathWorld (function (world)
		local ply, _, _, inputController = Made ("test_player")
		world.told = { closed = { [7] = true }, factors = {} }
		inputController:ComputePath (ply, FakePath ({}), Vec (1, 2, 3), {})
		T.eq (world.briefed,                              ply, "briefed as itself: its class, its team, a player")
		T.eq (world.computed [1].annotations,             world.told, "handed the search")
		T.eq (inputController:GetPricedAnnotations (ply), world.told, "and its to read")
	end)
end)

T.test ("a watched search is reported as the bot's own, and one refused or unwatched is not", function ()
	WithPathWorld (function (world)
		local ply, _, _, inputController = Made ("test_player")
		local path = FakePath ({ Vec (0, 0, 0), Vec (9, 0, 0) })
		inputController:ComputePath (ply, path, Vec (9, 0, 0), {})
		T.eq (#world.reports, 0, "unwatched")
		inputController.DebugPathWatch = {}
		world.answer = nil
		inputController:ComputePath (ply, path, Vec (9, 0, 0), {})
		T.eq (#world.reports, 0, "refused: nothing was searched")
		world.answer = true
		inputController:ComputePath (ply, path, Vec (9, 0, 0), {})
		local told = world.reports [1]
		T.eq (told.name,                   "OnPathComputed",                 "the report NextBot2's debugger hears")
		T.eq (told.ent,                    ply,                              "of the player")
		T.eq (told.report.strategy,        "test_player:engine.ComputePath", "its class's, by the engine's search")
		T.eq (told.report.found,           true,                             "found")
		T.eq (#told.report.points,         2,                                "the path's points")
		T.eq (told.report.points [2].move, "move0",                          "each with its move")
		inputController.DebugPathWatch = nil
		ply.DebugPathWatch = {}
		inputController:ComputePath (ply, path, Vec (9, 0, 0), {})
		T.eq (#world.reports, 2, "a watch on the player counts too (the mode's debugger sets it there)")
	end)
end)

T.finish ()
