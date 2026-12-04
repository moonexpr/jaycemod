-- nextbot_cscanner: HL2's city scanner (npc_scanner.cpp, npc_basescanner.cpp). Its behaviour
-- (entities/nextbot_cscanner/behavior.lua) is a family of actions. The family's responders are three questions,
-- ShouldEvacuate, ShouldAttack and ShouldFollow, which every scanner action answers for itself;
-- its monitor asks them of what it runs and suspends for the most urgent, each action keeping on
-- while its own answer holds.
local T = dofile ("tests/harness.lua")
local Action = nextbot2.behavior.action
local SCANNER = "entities/nextbot_cscanner/"
local Scanner = dofile (T.File (SCANNER .. "behavior.lua"))
local Registry = action_registry
local Geometry = math.geometry
local StateChart = generator.state_chart

for _, name in ipairs ({ "PATROL_REACH", "PATROL_REST", "FOLLOW_DISTANCE", "FOLLOW_LOSE", "PHOTO_NEAR", "PHOTO_FAR",
	"PHOTO_MIN_DELAY", "PHOTO_MAX_DELAY", "INSPECT_LENGTH", "INSPECT_DELAY", "ATTACK_DISTANCE", "ATTACK_RANGE",
	"ATTACK_MIN_DELAY", "ATTACK_MAX_DELAY", "EVACUATE_HEALTH", "HURT_WINDOW", "EVACUATE_DISTANCE", "EVACUATE_SECONDS" }) do
		T.defined (Scanner [name], name)
	end

-- HL2's own, from npc_scanner.cpp and npc_basescanner.h.
T.test ("its distances and times are HL2's", function ()
	T.eq (Scanner.FOLLOW_DISTANCE, 96, "between SCANNER_PHOTO_NEAR_DIST and _FAR_DIST")
	T.eq (Scanner.PHOTO_NEAR, 64)
	T.eq (Scanner.PHOTO_FAR,  128)
	T.eq (Scanner.PHOTO_MIN_DELAY, 5, "TASK_CSCANNER_PHOTOGRAPH's SetWait (5, 10)")
	T.eq (Scanner.PHOTO_MAX_DELAY, 10)
	T.eq (Scanner.INSPECT_LENGTH,   5,    "SCANNER_CIT_INSPECT_LENGTH")
	T.eq (Scanner.INSPECT_DELAY,    10,   "SCANNER_CIT_INSPECT_DELAY")
	T.eq (Scanner.FOLLOW_LOSE,      1500, "SCANNER_CIT_INSPECT_FLY_DIST")
	T.eq (Scanner.ATTACK_DISTANCE,  225,  "between SCANNER_ATTACK_NEAR_DIST and _FAR_DIST")
	T.eq (Scanner.ATTACK_RANGE,     350,  "SCANNER_ATTACK_RANGE")
	T.eq (Scanner.ATTACK_MIN_DELAY, 8,    "SCANNER_ATTACK_MIN_DELAY")
	T.eq (Scanner.ATTACK_MAX_DELAY, 12,   "SCANNER_ATTACK_MAX_DELAY")
	T.eq (Scanner.EVACUATE_HEALTH,  0.75, "3 * sk_scanner_health / 4")
	T.eq (Scanner.HURT_WINDOW,      1,    "SCANNER_EVADE_TIME")
end)

local YES, NO = Action.ANSWER_YES, Action.ANSWER_NO

-- A scanner as its actions see it: where it is, its health and clock, its draws (0 to 1), who it
-- inspects and who it fights (each a handle and where it is), when it was last hurt and from
-- where, the spots it patrols; what it was told to fly to, whom it photographed and whom it
-- flashed are the test's to read. Ask goes to the machine running it, as a bot's intention would.
local function Fake ()
	local me = { pos = { x = 0, y = 0, z = 0 }, health = 40, maxHealth = 40, now = 0, draw = 0.5, spots = {},
		flown = nil, hovering = false, photos = {}, flashes = {} }
	function me:Now () return self.now end
	function me:Random () return self.draw end
	function me:Health () return self.health end
	function me:MaxHealth () return self.maxHealth end
	function me:Position () return self.pos end
	function me:Target () return self.target end
	function me:TargetPosition () return self.targetPos end
	function me:Enemy () return self.enemy end
	function me:EnemyPosition () return self.enemyPos end
	function me:HurtSince (t) return self.hurtAt ~= nil and self.hurtAt > t end
	function me:HurtFrom () return self.hurtFrom end
	function me:PatrolSpot () return table.remove (self.spots, 1) end
	function me:FlyTo (p) self.flown, self.hovering = p, false end
	function me:Hover () self.flown, self.hovering = nil, true end
	function me:Photograph (who) self.photos [#self.photos + 1] = { who = who, at = self.now } end
	function me:Flash (who) self.flashes [#self.flashes + 1] = { who = who, at = self.now } end
	function me:Ask (name) return self.machine:Query (self, name) end
	return me
end

-- A scanner running its monitor, updated at its clock.
local function Running ()
	local me = Fake ()
	me.machine = StateChart.Behavior:New (Scanner.ScannerMonitor:New ())
	function me:Tick (seconds)
		self.now = self.now + (seconds or 0.1)
		self.machine:Update (self, seconds or 0.1)
	end
	function me:Doing ()
		local frames = self.machine:Stack ()
		for i = #frames, 1, -1 do
			if not frames [i].suspended then return frames [i].name end
		end
	end
	return me
end

-- What a draw of 0.5 makes of a range.
local function Middle (low, high) return low + 0.5 * (high - low) end

T.test ("the fake is the port its actions are written against", function ()
	T.eq (Scanner.PORT:Check (Fake ()) ~= nil, true)
end)

T.test ("every scanner action answers the family's three questions itself", function ()
	for _, name in ipairs ({ "ScannerPatrol", "ScannerFollow", "ScannerAttack", "ScannerEvacuate" }) do
		T.eq (Registry.BaseOf (name), "Scanner", name .. " is a scanner action")
		local class = Registry.Get (name)
		for _, query in ipairs ({ "ShouldFollow", "ShouldEvacuate", "ShouldAttack" }) do
			T.eq (type (rawget (class, query)), "function", name .. " answers " .. query .. " itself")
		end
	end
	T.eq (Registry.Unanswered ().ScannerPatrol, nil)
	Registry.Register ("ScannerDrift", {}, "Scanner")
	local ok, why = pcall (Registry.New, "ScannerDrift")
	T.eq (ok, false, "a scanner action with no answers is refused")
	T.eq (tostring (why):find ("ScannerDrift does not answer ShouldAttack, ShouldEvacuate, ShouldFollow (Scanner's)",
		1, true) ~= nil, true, tostring (why))
end)

T.test ("alone, it patrols its spots, resting at each", function ()
	local me = Running ()
	me.spots = { { x = 500, y = 0, z = 0 }, { x = 0, y = 500, z = 0 } }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerPatrol")
	T.eq (me.flown.x, 500, "off to its first spot")
	me.pos = { x = 500, y = 0, z = 0 }
	me:Tick ()
	T.eq (me.hovering, true, "arrived: it rests")
	me:Tick (Scanner.PATROL_REST)
	me:Tick ()
	T.eq (me.flown.y, 500, "rested: the next spot")
end)

-- Into its photograph range: 2D, strictly between PHOTO_NEAR and PHOTO_FAR.
local function Inspected (me)
	me.pos = { x = me.targetPos.x - Scanner.FOLLOW_DISTANCE, y = 0, z = 0 }
end

T.test ("one it sees it inspects: it holds off, photographs them in range, and again after a wait", function ()
	local me = Running ()
	me:Tick ()
	me.target, me.targetPos = "citizen", { x = 1000, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow")
	T.near (Geometry.Distance2D (me.flown, me.targetPos), Scanner.FOLLOW_DISTANCE, 0.01, "holds off")
	T.eq (#me.photos, 0, "out of range: no photograph")
	me:Tick (Scanner.INSPECT_LENGTH + 1)
	T.eq (me:Doing (), "ScannerFollow", "its inspection only counts from when it arrives")
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1, "in range: a photograph")
	T.eq (me.photos [1].who, "citizen")
	T.eq (#me.flashes, 0, "a photograph, not an attack's flash")
	me:Tick ()
	T.eq (#me.photos, 1, "not again so soon")
end)

T.test ("too near, it photographs no one until it has backed off", function ()
	local me = Running ()
	me:Tick ()
	me.target, me.targetPos = "citizen", { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	me.pos = { x = me.targetPos.x - Scanner.PHOTO_NEAR, y = 0, z = 0 }
	me:Tick ()
	T.eq (#me.photos, 0, "at PHOTO_NEAR: too near")
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1)
end)

T.test ("its inspection over, it lets them be until it looks again", function ()
	local me = Running ()
	me:Tick ()
	me.target, me.targetPos = "citizen", { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1)
	me:Tick (Scanner.INSPECT_LENGTH)
	me:Tick ()
	T.eq (me:Doing (),             "ScannerPatrol", "inspected: back to its patrol")
	T.eq (me:Ask ("ShouldFollow"), NO,              "not again so soon")
	me:Tick (Scanner.INSPECT_DELAY)
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow", "its delay over: it inspects again")
end)

T.test ("one that moves off is followed, its inspection kept, and photographed again after a drawn wait", function ()
	local me = Running ()
	me:Tick ()
	me.target, me.targetPos = "citizen", { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	Inspected (me)
	me.draw = 0
	me:Tick ()
	T.eq (#me.photos, 1)
	me.targetPos = { x = 800, y = 0, z = 0 }
	me:Tick (Scanner.PHOTO_MIN_DELAY - 0.5)
	T.eq (me:Doing (), "ScannerFollow", "following them, its inspection is not over")
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1, "its wait not over")
	me:Tick (0.6)
	T.eq (#me.photos, 2, "PHOTO_MIN_DELAY on a draw of 0")
end)

T.test ("one too far away is let go", function ()
	local me = Running ()
	me:Tick ()
	me.target, me.targetPos = "citizen", { x = 200, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow")
	me.targetPos = { x = Scanner.FOLLOW_LOSE + 1, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerPatrol")
end)

T.test ("an enemy it attacks, over anyone it inspects, flashing it in range on a drawn delay", function ()
	local me = Running ()
	me:Tick ()
	me.target, me.targetPos = "citizen", { x = 200, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	me.enemy, me.enemyPos = "player", { x = 0, y = 600, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerAttack", "attacking comes first")
	T.near (Geometry.Distance2D (me.flown, me.enemyPos), Scanner.ATTACK_DISTANCE, 0.01, "holds off")
	T.eq (#me.flashes, 0, "out of range")
	me.pos = { x = 0, y = 600 - Scanner.ATTACK_RANGE, z = 0 }
	me:Tick ()
	T.eq (#me.flashes, 1, "at its range: a flash")
	T.eq (me.flashes [1].who, "player")
	local delay = Middle (Scanner.ATTACK_MIN_DELAY, Scanner.ATTACK_MAX_DELAY)
	me:Tick (delay - 0.5)
	T.eq (#me.flashes, 1, "not before its delay")
	me:Tick (0.6)
	T.eq (#me.flashes, 2)
	me.enemy, me.enemyPos = nil, nil
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow", "its enemy gone: back to whom it inspected")
end)

T.test ("hurt badly fighting, it fights on: HL2's scanner takes cover only when alert", function ()
	local me = Running ()
	me:Tick ()
	me.enemy, me.enemyPos = "player", { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	me.health, me.hurtAt, me.hurtFrom = 1, me.now, me.enemyPos
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (),               "ScannerAttack")
	T.eq (me:Ask ("ShouldEvacuate"), NO)
end)

T.test ("hurt with no enemy, below three quarters of its health, it takes cover away from the hurt, once", function ()
	local me = Running ()
	me:Tick ()
	me.health = me.maxHealth * Scanner.EVACUATE_HEALTH - 1
	me.hurtAt, me.hurtFrom = me.now, { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerEvacuate")
	T.eq (me.flown.x < 0, true, "away from where it was hurt from")
	T.near (Geometry.Distance2D (me.flown, me.pos), Scanner.EVACUATE_DISTANCE, 0.01)
	me:Tick (Scanner.EVACUATE_SECONDS)
	me:Tick ()
	T.eq (me:Doing (), "ScannerPatrol", "covered, it patrols")
	me:Tick ()
	T.eq (me:Doing (), "ScannerPatrol", "not again for the same hurt")
	me.hurtAt = me.now
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerEvacuate", "hurt again")
end)

T.test ("hurt at three quarters of its health, it shrugs it off", function ()
	local me = Running ()
	me:Tick ()
	me.health = me.maxHealth * Scanner.EVACUATE_HEALTH
	me.hurtAt, me.hurtFrom = me.now, { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerPatrol")
end)

T.test ("a hurt older than its window is no reason to take cover", function ()
	local me = Running ()
	me:Tick ()
	me.health, me.hurtAt, me.hurtFrom = 1, me.now, { x = 300, y = 0, z = 0 }
	me:Tick (Scanner.HURT_WINDOW + 0.1)
	T.eq (me:Ask ("ShouldEvacuate"), NO)
end)

T.test ("its answers, as the soldier's intention is asked them", function ()
	local me = Running ()
	me:Tick ()
	T.eq (me:Ask ("ShouldFollow"),   NO)
	T.eq (me:Ask ("ShouldAttack"),   NO)
	T.eq (me:Ask ("ShouldEvacuate"), NO)
	me.target, me.targetPos = "citizen", { x = 200, y = 0, z = 0 }
	T.eq (me:Ask ("ShouldFollow"), YES, "its patrol says so before it follows")
end)

-- The entity is GMod's, so no more of it runs here than its files' top level, what they define, and
-- its locomotion made over a fake bot, whose engine and physics the test keeps.
local Components = nextbot2.components
local Pursuit = nextbot2.extensions.pursuit
dofile (T.File ("includes/air_traversal/flight.lua"))
local Flight = air_traversal.flight

local function Vec (x, y, z) return { x = x, y = y, z = z } end

-- The binary's CLuaNextBotFlight as AdoptFlight hands it back: the steering the test sets.
local function FakeFlight ()
	local flight = {}
	function flight:Steering () return self.toward, self.face end
	return flight
end

-- Its server files run as the server runs them, in env: init.lua and the shared.lua it includes
-- (behavior.lua is the one the test loaded; the flight library is loaded by path); ENT, and what
-- its engine was asked.
local function LoadScanner (engine)
	local ENT = {}
	local env = setmetatable (
		{
			ENT                  = ENT,
			AddCSLuaFile         = function () end,
			DEFINE_BASECLASS     = function () end,
			Vector               = Vec,
			ACT_IDLE             = 1,
			CLIENT               = false,
			SERVER               = true,
			now                  = 0,
			nextbot2             = setmetatable ({ engine = engine }, { __index = nextbot2 }),
			game                 = { GetMap = function () return "gm_test" end },
			file                 = { Read = function () return nil end },
			IsValid              = function (x) return x ~= nil end,
			FrameTime            = function () return 0.015 end,
			MOVETYPE_VPHYSICS    = 6,
			SOLID_BBOX           = 2,
			FSOLID_NOT_STANDABLE = 16
		}, { __index = _G })
	env.CurTime = function () return env.now end
	function env.include (path)
		if path == "behavior.lua" then return Scanner end
		if path:find ("/", 1, true) then return dofile (T.File (path)) end
		return setfenv (assert (loadfile (T.File (SCANNER .. path))), env) ()
	end
	env.include ("init.lua")
	return ENT, env
end

-- A bot as its locomotion is made over it: what it was set to, its physics object; where it is,
-- its enemy and whom it inspects, the test's to set.
local function FakeBot ()
	local bot = { calls = {}, phys = { woken = 0 }, pos = Vec (0, 0, 0) }
	function bot.phys:Wake () self.woken = self.woken + 1 end
	function bot:PhysicsInitBox (mins, maxs) self.box = { mins, maxs } end
	function bot:SetMoveType (t) self.movetype = t end
	function bot:SetSolid (s) self.solid = s end
	function bot:AddSolidFlags (f) self.flags = f end
	function bot:GetPhysicsObject () return self.phys end
	function bot:GetPos () return self.pos end
	function bot:GetAngles () return { p = 0, y = 90, r = 0 } end
	function bot:Enemy () return self.enemy end
	function bot:Target () return self.target end
	return bot
end

-- A scanner's locomotion over a fake bot, its engine's flight the test's.
local function Locomotor ()
	local flight = FakeFlight ()
	local ENT = LoadScanner ({ AdoptFlight = function () return flight end })
	local bot = FakeBot ()
	return ENT.Components.locomotion.make (bot), bot, flight
end

-- Something standing or moving, as a goal or a chased target.
local function Thing (pos, velocity)
	local thing = { pos = pos, velocity = velocity or Vec (0, 0, 0) }
	function thing:GetPos () return self.pos end
	function thing:GetVelocity () return self.velocity end
	return thing
end

T.test ("nextbot_cscanner gives its actions every method of their port", function ()
	local ENT = LoadScanner ({})
	T.eq (ENT.Base,                 "base_nextbot2")
	T.eq (type (ENT.InitialAction), "function")
	-- the native body's frame takes a crouch inside the hull (Frame::new): a flyer never crouches,
	-- but a player's 36 over a centred hull 4 high refuses it as it spawns (the live smoke run's)
	local _, maxs = ENT:_Hull ()
	T.eq (ENT.CrouchHeight ~= nil and ENT.CrouchHeight > 0 and ENT.CrouchHeight < maxs.z, true, "a crouch inside its hull")
	for _, method in ipairs (Scanner.PORT:Methods ()) do
		-- an entity's own, from the engine
		if method ~= "Health" then T.eq (type (ENT [method]), "function", "it defines " .. method) end
	end
end)

-- GMod runs no Lua motion controller for a nextbot (the Wine smoke run): its flight is its
-- locomotion, which the base updates every tick while it lives.
T.test ("its flight is its locomotion, nextbot2.components' interface, its ground locomotion adopted", function ()
	local adopted = {}
	local ENT, env = LoadScanner ({ AdoptFlight = function (bot) adopted [#adopted + 1] = bot return FakeFlight () end })
	T.eq (rawget (ENT, "Think"),           nil, "no think of its own: the base updates its locomotion")
	T.eq (rawget (ENT, "PhysicsSimulate"), nil, "no motion controller that never runs")
	local spec = ENT.Components.locomotion
	T.eq (type (spec.make), "function")
	local bot = FakeBot ()
	local loco = spec.make (bot)
	T.eq (Components.Conforms (Components.LOCOMOTION, loco), true, "it answers the interface whole")
	T.eq (#adopted,                                          1,    "its ground locomotion is adopted as it is made")
	T.eq (adopted [1],   bot)
	T.eq (loco.operator, bot)
	T.eq (bot.box [2].z, 4, "a physics box of HULL_TINY_CENTERED")
	T.eq (bot.movetype,   env.MOVETYPE_VPHYSICS)
	T.eq (bot.phys.woken, 1)
	T.eq (loco:CanClimb (),             false, "it climbs nothing")
	T.eq (pcall (loco.Begin, loco, {}), false, "so a climb begun on it is its caller's mistake")
	T.eq (loco:Path (),                 nil,   "and it has no nav path to give")
	T.eq (loco:PlanFollow (Vec (0, 0, 0), 20, 0), nil)
end)

T.test ("a binary that cannot adopt its locomotion refuses the spawn, saying why", function ()
	local ENT = LoadScanner ({ AdoptFlight = function () error ("CLuaLocomotion is not in server.dll") end })
	local ok, why = pcall (ENT.Components.locomotion.make, FakeBot ())
	T.eq (ok, false)
	T.eq (tostring (why):find ("CLuaLocomotion is not in server.dll", 1, true) ~= nil, true, tostring (why))
end)

T.test ("the velocity it wants at HL2's NPC think, its push every tick", function ()
	local loco = Locomotor ()
	local flown, pushed = {}, 0
	function loco:FlightMovementUpdate (now) flown [#flown + 1] = now end
	function loco:Push () pushed = pushed + 1 end
	for tick = 0, 10 do loco:Update (tick * 0.015) end
	T.eq (pushed, 11, "pushed every tick")
	T.eq (#flown, 2,  "steered at 0 and once THINK_INTERVAL had passed")
	T.near (flown [2], 0.105, 1e-9)
	T.eq (flown [2] - flown [1] >= Flight.THINK_INTERVAL, true)
end)

T.test ("its orders: fly to a point, or hold where it is", function ()
	local loco, bot = Locomotor ()
	T.eq (loco.route_goal, nil)
	T.eq (loco.route_holdAt, bot.pos, "made holding where it is")
	loco:Cmd_FlyTo (Vec (300, 0, 10))
	T.eq (loco.route_goal.x, 300)
	T.eq (loco.route_holdAt, nil)
	bot.pos = Vec (120, 0, 80)
	loco:Cmd_Hover ()
	T.eq (loco.route_goal, nil)
	T.eq (loco.route_holdAt.x, 120, "held where it is when told")
end)

T.test ("followed, it flies to its goal, and has reached it once over it within the tolerance", function ()
	local loco, bot = Locomotor ()
	T.eq (loco:Follow (Vec (300, 0, 0), nil, 0), "moving")
	T.eq (loco.route_goal.x, 300, "ordered there")
	bot.pos = Vec (300, Pursuit.Mode ("follow").tolerance, 72)
	T.eq (loco:Follow (Vec (300, 0, 0), nil, 0),         "reached", "over it, however high it hovers")
	T.eq (loco:Follow (Vec (300, 0, 0), 4, 0),           "moving",  "a tolerance given is the one kept")
	T.eq (loco:Follow (Thing (Vec (300, 0, 0)), nil, 0), "reached", "an entity, where it stands")
end)

T.test ("precisely, within a few units of its goal", function ()
	local loco, bot = Locomotor ()
	bot.pos = Vec (300, 10, 72)
	T.eq (loco:Precise (Vec (300, 0, 0), 0), "moving")
	bot.pos = Vec (300, Pursuit.Mode ("precise").tolerance, 72)
	T.eq (loco:Precise (Vec (300, 0, 0), 0), "reached")
end)

-- TF2's ChasePath (PredictSubjectPosition): led by the time it takes to get there at its top speed,
-- at most LEAD_MAX, along the ground.
T.test ("chasing, it flies to where its target is going, and has it once over the target itself", function ()
	local loco, bot = Locomotor ()
	bot.pos = Vec (0, 0, 72)
	local target = Thing (Vec (100, 0, 0), Vec (100, 0, 0))
	T.eq (loco:Chase (target, 0), "moving")
	local lead = math.min (math.sqrt (100 * 100 + 72 * 72) / 250, Pursuit.LEAD_MAX)
	T.near (loco.route_goal.x, 100 + 100 * lead, 1e-4, "led by its time to get there")
	T.eq (loco.route_goal.z, 0, "along the ground: it hovers over the lead")
	target.pos = Vec (1000, 0, 0)
	loco:Chase (target, 0)
	T.near (loco.route_goal.x, 1000 + 100 * Pursuit.LEAD_MAX, 1e-4, "far off, led LEAD_MAX at most")
	bot.pos = Vec (1000 + Pursuit.Mode ("chase").tolerance, 0, 72)
	T.eq (loco:Chase (target, 0), "reached", "over the target, not its lead")
end)

T.test ("repathed, its course over the air nodes is planned again", function ()
	local loco = Locomotor ()
	local replanned = 0
	function loco.route_course:Replan () replanned = replanned + 1 end
	loco:Repath ()
	T.eq (replanned, 1)
end)

-- Its CLuaNextBotFlight keeps what the engine asked of it (a PathFollower's Approach, a Lua
-- loco:Approach or FaceTowards): that steers it over its own orders while it is asked.
T.test ("where the engine asks it to fly, it flies straight there, over its own orders", function ()
	local loco, bot, flight = Locomotor ()
	function loco:FlightPoint (p) return Vec (p.x, p.y, 72) end
	loco:Cmd_FlyTo (Vec (300, 0, 0))
	T.eq (loco:Heading (bot.pos, 0).x, 300, "its order, nobody steering it")
	flight.toward = Vec (-50, 40, 0)
	local heading = loco:Heading (bot.pos, 0.1)
	T.eq (heading.x, -50, "the engine's steering")
	T.eq (heading.z, 72,  "at its hover height over it")
	flight.toward = nil
	T.eq (loco:Heading (bot.pos, 0.2).x, 300, "its order again once nobody steers it")
end)

T.test ("its head faces where it is asked to, else its enemy, whom it inspects, then its way", function ()
	local loco, bot, flight = Locomotor ()
	local way = Vec (500, 0, 0)
	T.eq (loco:LookAt (way).x, 500, "its way")
	bot.target = Thing (Vec (0, 200, 0))
	T.eq (loco:LookAt (way).y, 200, "whom it inspects")
	bot.enemy = Thing (Vec (0, -300, 0))
	T.eq (loco:LookAt (way).y, -300, "its enemy")
	flight.face = Vec (7, 7, 7)
	T.eq (loco:LookAt (way).x, 7, "where the engine asked it to face")
end)

T.finish ()
