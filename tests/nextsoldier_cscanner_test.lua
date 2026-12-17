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

for _, name in ipairs ({ "PATROL_REACH", "PATROL_REST", "FOLLOW_DISTANCE", "PHOTO_NEAR", "PHOTO_FAR", "PHOTO_SPEED",
	"PHOTO_FACING", "PHOTO_MIN_DELAY", "PHOTO_MAX_DELAY", "PHOTO_FLASH", "INSPECT_LENGTH", "INSPECT_DELAY",
	"ATTACK_DISTANCE", "ATTACK_RANGE", "ATTACK_FACING", "PRE_FLASH", "SUIT_SHARE", "ATTACK_MIN_DELAY", "ATTACK_MAX_DELAY",
	"ATTACK_HEIGHT", "FOLLOW_HEIGHT", "EVACUATE_HEALTH", "HURT_WINDOW", "EVACUATE_DISTANCE", "EVACUATE_SECONDS" }) do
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
	T.eq (Scanner.PHOTO_SPEED,      64,   "COND_CSCANNER_CAN_PHOTOGRAPH: under 64 a second")
	T.eq (Scanner.PHOTO_FACING,     4,    "and its yaw within 4 degrees of the way to them")
	T.eq (Scanner.PHOTO_FLASH,      0.1,  "TASK_CSCANNER_PHOTOGRAPH's SetWait (0.1) before its next wait")
	T.eq (Scanner.ATTACK_FACING,    0.7,  "MeleeAttack1Conditions' flDot")
	T.eq (Scanner.PRE_FLASH,        1,    "TASK_CSCANNER_ATTACK_PRE_FLASH's SetWait (1)")
	T.eq (Scanner.SUIT_SHARE,       0.5,  "GetGoalDistance, IsEnemyPlayerInSuit")
	T.eq (Scanner.ATTACK_DISTANCE,  225,  "between SCANNER_ATTACK_NEAR_DIST and _FAR_DIST")
	T.eq (Scanner.ATTACK_RANGE,     350,  "SCANNER_ATTACK_RANGE")
	T.eq (Scanner.ATTACK_HEIGHT,    150,  "MoveToAttack's height over its enemy: SCANNER_ATTACK_NEAR_DIST")
	T.eq (Scanner.FOLLOW_HEIGHT,    32,   "MoveToPhotograph's height over whom it inspects")
	T.eq (Scanner.ATTACK_MIN_DELAY, 8,    "SCANNER_ATTACK_MIN_DELAY")
	T.eq (Scanner.ATTACK_MAX_DELAY, 12,   "SCANNER_ATTACK_MAX_DELAY")
	T.eq (Scanner.EVACUATE_HEALTH,  0.75, "3 * sk_scanner_health / 4")
	T.eq (Scanner.HURT_WINDOW,      1,    "SCANNER_EVADE_TIME")
end)

local YES, NO = Action.ANSWER_YES, Action.ANSWER_NO

-- A scanner as its actions see it: where it is, its health and clock, its draws (0 to 1), whom it
-- would inspect if it looked now (seen, at seenPos) and whom it inspects (target, at targetPos,
-- kept from Inspect until Release), whom it fights (each a handle and where it is), when it was
-- last hurt and from where, the spots it patrols, its speed, how far its facing is off the way to
-- what it looks at (degrees), whether it sees whom it inspects, whether its enemy wears the suit;
-- what it was told to fly to, whom it photographed, pre-flashed and flashed are the test's to read.
-- Ask goes to the machine running it, as a bot's intention would.
-- The time the scanner's file reads (CurTime).
local scannerNow = 0

local function Fake ()
	local me =
	{
		pos = { x = 0, y = 0, z = 0 },
		health = 40,
		maxHealth = 40,
		now = 0,
		draw = 0.5,
		spots = {},
		speed = 0,
		off = 0,
		sees = true,
		suited = false,
		flown = nil,
		hovering = false,
		photos = {},
		preflashes = {},
		flashes = {},
		inspected = 0
	}
	function me:Now () return self.now end
	function me:Random () return self.draw end
	function me:Health () return self.health end
	function me:MaxHealth () return self.maxHealth end
	function me:Position () return self.pos end
	function me:Speed () return self.speed end
	function me:YawTo (p) return self.off end
	function me:Target () return self.target end
	function me:TargetPosition () return self.targetPos end
	function me:Inspect ()
		self.inspected = self.inspected + 1
		self.target, self.targetPos = self.seen, self.seenPos
		return self.target
	end
	function me:Release () self.target, self.targetPos = nil, nil end
	function me:CanSeeEntity (who) return self.sees end
	function me:Enemy () return self.enemy end
	function me:EnemyPosition () return self.enemyPos end
	function me:EnemyInSuit () return self.suited end
	function me:HurtSince (t) return self.hurtAt ~= nil and self.hurtAt > t end
	function me:HurtFrom () return self.hurtFrom end
	function me:PatrolSpot () return table.remove (self.spots, 1) end
	function me:FlyTo (p) self.flown, self.hovering = p, false end
	function me:Hover () self.flown, self.hovering = nil, true end
	function me:Photograph (who) self.photos [#self.photos + 1] = { who = who, at = self.now } end
	function me:PreFlash (who) self.preflashes [#self.preflashes + 1] = { who = who, at = self.now } end
	function me:Flash (who) self.flashes [#self.flashes + 1] = { who = who, at = self.now } end
	function me:Ask (name) return self.machine:Query (self, name) end
	return me
end

-- A scanner running its monitor, updated at its clock, just made.
local function Fresh ()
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

-- A scanner running its monitor past the wait it is made with before it inspects anyone.
local function Running ()
	local me = Fresh ()
	me:Tick ()
	me:Tick (Scanner.INSPECT_DELAY)
	return me
end

-- Someone to inspect comes into its sight at pos: it locks on to them when it next looks.
local function Show (me, who, pos)
	me.seen, me.seenPos = who, pos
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

-- CNPC_CScanner::Spawn: m_fCheckCitizenTime = curtime + SCANNER_CIT_INSPECT_DELAY.
T.test ("just made, it inspects no one for its first INSPECT_DELAY", function ()
	local me = Fresh ()
	Show (me, "citizen", { x = 300, y = 0, z = 0 })
	me:Tick ()
	me:Tick (Scanner.INSPECT_DELAY - 0.5)
	T.eq (me:Doing (), "ScannerPatrol")
	T.eq (me.inspected, 0, "it has not looked")
	me:Tick (0.6)
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow", "its wait over")
end)

-- HL2's IdealGoalForMovement: back from them across the ground, its height over theirs its own
-- (the flyer lifts it off the floor), whatever height it flies at now.
T.test ("it holds its attack over its enemy and its inspection over whom it inspects, as HL2's", function ()
	for _, z in ipairs ({ 0, 300 }) do
		local me = Running ()
		me.pos = { x = 0, y = 0, z = z }
		Show (me, "citizen", { x = 1000, y = 0, z = 64 })
		me:Tick ()
		me:Tick ()
		T.near (Geometry.Distance2D (me.flown, me.targetPos), Scanner.FOLLOW_DISTANCE, 0.01, "inspecting, back")
		T.eq (me.flown.y, 0,                          "toward them")
		T.eq (me.flown.z, 64 + Scanner.FOLLOW_HEIGHT, "inspecting, over their eyes, from " .. z)
		me.enemy, me.enemyPos = "player", { x = 0, y = 600, z = -40 }
		me:Tick ()
		me:Tick ()
		T.near (Geometry.Distance2D (me.flown, me.enemyPos), Scanner.ATTACK_DISTANCE, 0.01, "attacking, back")
		T.eq (me.flown.z, -40 + Scanner.ATTACK_HEIGHT, "attacking, over its feet, from " .. z)
	end
end)

-- CNPC_BaseScanner::GetGoalDistance: SCANNER_FLY_ATTACK's distance halved for IsEnemyPlayerInSuit.
T.test ("a player in the suit it attacks from half as far", function ()
	local me = Running ()
	me.enemy, me.enemyPos, me.suited = "player", { x = 0, y = 600, z = 0 }, true
	me:Tick ()
	me:Tick ()
	T.near (Geometry.Distance2D (me.flown, me.enemyPos), Scanner.ATTACK_DISTANCE * Scanner.SUIT_SHARE, 0.01)
end)

-- Into its photograph range: 2D, strictly between PHOTO_NEAR and PHOTO_FAR.
local function Inspected (me)
	me.pos = { x = me.targetPos.x - Scanner.FOLLOW_DISTANCE, y = 0, z = 0 }
end

T.test ("one it sees it inspects: it holds off, photographs them in range, and not again so soon", function ()
	local me = Running ()
	Show (me, "citizen", { x = 1000, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow")
	T.near (Geometry.Distance2D (me.flown, me.targetPos), Scanner.FOLLOW_DISTANCE, 0.01, "holds off")
	T.eq (#me.photos, 0, "out of range: no photograph")
	me:Tick (Scanner.INSPECT_LENGTH + 1)
	T.eq (me:Doing (), "ScannerFollow", "its inspection only counts from its photograph")
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1, "in range: a photograph")
	T.eq (me.photos [1].who, "citizen")
	T.eq (#me.flashes, 0, "a photograph, not an attack's flash")
	me:Tick ()
	T.eq (#me.photos, 1, "not again so soon")
end)

-- COND_CSCANNER_CAN_PHOTOGRAPH (CNPC_CScanner::GatherConditions): in range, under 64 a second,
-- its yaw within 4 degrees of the way to them, nothing between.
T.test ("it photographs only once slowed, facing them, nothing between", function ()
	local me = Running ()
	Show (me, "citizen", { x = 300, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	Inspected (me)
	me.speed = Scanner.PHOTO_SPEED
	me:Tick ()
	T.eq (#me.photos, 0, "at PHOTO_SPEED: too fast")
	me.speed, me.off = Scanner.PHOTO_SPEED - 1, Scanner.PHOTO_FACING
	me:Tick ()
	T.eq (#me.photos, 0, "PHOTO_FACING off: not facing them")
	me.off, me.sees = Scanner.PHOTO_FACING - 1, false
	me:Tick ()
	T.eq (#me.photos, 0, "something between")
	me.sees = true
	me:Tick ()
	T.eq (#me.photos, 1)
end)

T.test ("too near, it photographs no one until it has backed off", function ()
	local me = Running ()
	Show (me, "citizen", { x = 300, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	me.pos = { x = me.targetPos.x - Scanner.PHOTO_NEAR, y = 0, z = 0 }
	me:Tick ()
	T.eq (#me.photos, 0, "at PHOTO_NEAR: too near")
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1)
end)

T.test ("its inspection over, it lets them go until it looks again", function ()
	local me = Running ()
	Show (me, "citizen", { x = 300, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	Inspected (me)
	me:Tick ()
	T.eq (#me.photos, 1)
	me:Tick (Scanner.INSPECT_LENGTH)
	me:Tick ()
	T.eq (me:Doing (),             "ScannerPatrol", "inspected: back to its patrol")
	T.eq (me.target,               nil,             "let go")
	T.eq (me:Ask ("ShouldFollow"), NO,              "not again so soon")
	me:Tick (Scanner.INSPECT_DELAY)
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow", "its delay over: it inspects again")
end)

-- MovingToInspectTarget: m_fInspectEndTime refreshed only until its photograph is taken.
T.test ("one that moves off is followed, until INSPECT_LENGTH after its photograph", function ()
	local me = Running ()
	Show (me, "citizen", { x = 300, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	Inspected (me)
	me.draw = 0
	me:Tick ()
	T.eq (#me.photos, 1)
	me.targetPos = { x = 800, y = 0, z = 0 }
	me:Tick (Scanner.INSPECT_LENGTH - 0.5)
	T.eq (me:Doing (),      "ScannerFollow", "following them")
	T.eq (me.flown.x > 600, true,            "where they went")
	Inspected (me)
	me:Tick (0.6)
	T.eq (me:Doing (), "ScannerPatrol", "its inspection over, though they moved off")
	T.eq (#me.photos,  1,               "one photograph: the next waits on its flash and draw")
end)

-- SetInspectTargetToEnt: whom it inspects is its target until the inspection ends, wherever they go.
T.test ("whom it inspects it keeps, however far they go or whoever else comes near", function ()
	local me = Running ()
	Show (me, "citizen", { x = 200, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow")
	me.targetPos = { x = 3000, y = 0, z = 0 }
	Show (me, "another", { x = 100, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow")
	T.eq (me.target,         "citizen", "the first")
	T.eq (me.flown.x > 2000, true,      "after them")
end)

-- A flash: TASK_CSCANNER_ATTACK_PRE_FLASH (red, a second), then TASK_CSCANNER_ATTACK_FLASH and
-- its blind; the next no sooner than its drawn delay.
local function Flashed (me) me:Tick (Scanner.PRE_FLASH) end

T.test ("an enemy it attacks, over anyone it inspects, flashing it in range on a drawn delay", function ()
	local me = Running ()
	Show (me, "citizen", { x = 200, y = 0, z = 0 })
	me:Tick ()
	me:Tick ()
	me.enemy, me.enemyPos = "player", { x = 0, y = 600, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerAttack", "attacking comes first")
	T.near (Geometry.Distance2D (me.flown, me.enemyPos), Scanner.ATTACK_DISTANCE, 0.01, "holds off")
	T.eq (#me.preflashes, 0, "out of range")
	me.pos = { x = 0, y = 600 - Scanner.ATTACK_RANGE, z = 0 }
	me:Tick ()
	T.eq (#me.preflashes, 1, "at its range: its red pre-flash")
	T.eq (me.preflashes [1].who, "player")
	T.eq (#me.flashes, 0, "not yet the flash")
	Flashed (me)
	T.eq (#me.flashes, 1, "the flash, a second on")
	T.eq (me.flashes [1].who, "player")
	local delay = Middle (Scanner.ATTACK_MIN_DELAY, Scanner.ATTACK_MAX_DELAY)
	local before = #me.preflashes
	me:Tick (delay - 0.5)
	T.eq (#me.preflashes, before, "not before its delay")
	me:Tick (0.6)
	T.eq (#me.preflashes > before, true)
	me.enemy, me.enemyPos = nil, nil
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerFollow", "its enemy gone: back to whom it inspected")
end)

-- MeleeAttack1Conditions: COND_NOT_FACING_ATTACK below a dot of 0.7 between its facing and the way
-- to its enemy, across the ground.
T.test ("it flashes only facing its enemy", function ()
	local me = Running ()
	me.enemy, me.enemyPos = "player", { x = 300, y = 0, z = 0 }
	me.off = math.deg (math.acos (Scanner.ATTACK_FACING)) + 1
	me:Tick ()
	me:Tick ()
	T.eq (#me.preflashes, 0, "not facing it")
	me.off = math.deg (math.acos (Scanner.ATTACK_FACING)) - 1
	me:Tick ()
	T.eq (#me.preflashes, 1)
end)

-- SCHED_CSCANNER_ATTACK_FLASH is interrupted only by a new enemy or its death.
T.test ("its flash begun goes off, though its enemy moves out of its range", function ()
	local me = Running ()
	me.enemy, me.enemyPos = "player", { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (#me.preflashes, 1)
	me.enemyPos = { x = 2000, y = 0, z = 0 }
	Flashed (me)
	T.eq (#me.flashes, 1)
end)

T.test ("hurt badly fighting, it fights on: HL2's scanner takes cover only when alert", function ()
	local me = Running ()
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
	me.health = me.maxHealth * Scanner.EVACUATE_HEALTH
	me.hurtAt, me.hurtFrom = me.now, { x = 300, y = 0, z = 0 }
	me:Tick ()
	me:Tick ()
	T.eq (me:Doing (), "ScannerPatrol")
end)

T.test ("a hurt older than its window is no reason to take cover", function ()
	local me = Running ()
	me.health, me.hurtAt, me.hurtFrom = 1, me.now, { x = 300, y = 0, z = 0 }
	me:Tick (Scanner.HURT_WINDOW + 0.1)
	T.eq (me:Ask ("ShouldEvacuate"), NO)
end)

T.test ("its answers, as the soldier's intention is asked them", function ()
	local me = Running ()
	T.eq (me:Ask ("ShouldFollow"),   NO)
	T.eq (me:Ask ("ShouldAttack"),   NO)
	T.eq (me:Ask ("ShouldEvacuate"), NO)
	Show (me, "citizen", { x = 200, y = 0, z = 0 })
	T.eq (me:Ask ("ShouldFollow"), YES, "its patrol says so before it follows")
end)

-- The entity is GMod's, so no more of it runs here than its files' top level, what they define, and
-- the locomotion it asks NextBot2's flyer for (nextbot2.locomotion.flight, its own test's), here a
-- fake that keeps what it was asked.
local HULL_TINY_CENTERED = 6

local function Vec (x, y, z) return { x = x, y = y, z = z } end

-- NextBot2's flyer as the scanner asks it: New's bot and config, kept.
local function FakeFlight ()
	local flight = { made = {} }
	function flight.New (bot, config)
		flight.made [#flight.made + 1] = { bot = bot, config = config }
		return { operator = bot }
	end
	return flight
end

-- GMod's HL2 classes (CLASS_*), as its enumerations number them.
local CLASSES =
{
	CLASS_NONE              = 0,
	CLASS_PLAYER            = 1,
	CLASS_PLAYER_ALLY       = 2,
	CLASS_PLAYER_ALLY_VITAL = 3,
	CLASS_ANTLION           = 4,
	CLASS_BARNACLE          = 5,
	CLASS_BULLSEYE          = 6,
	CLASS_CITIZEN_PASSIVE   = 7,
	CLASS_CITIZEN_REBEL     = 8,
	CLASS_COMBINE           = 9,
	CLASS_COMBINE_GUNSHIP   = 10,
	CLASS_CONSCRIPT         = 11,
	CLASS_HEADCRAB          = 12,
	CLASS_MANHACK           = 13,
	CLASS_METROPOLICE       = 14,
	CLASS_MILITARY          = 15,
	CLASS_SCANNER           = 16,
	CLASS_STALKER           = 17,
	CLASS_VORTIGAUNT        = 18,
	CLASS_ZOMBIE            = 19,
	CLASS_PROTOSNIPER       = 20,
	CLASS_MISSILE           = 21,
	CLASS_FLARE             = 22,
	CLASS_EARTH_FAUNA       = 23,
	CLASS_HACKED_ROLLERMINE = 24,
	CLASS_COMBINE_HUNTER    = 25
}

-- Its server files run as the server runs them, in env: init.lua and the shared.lua it includes
-- (behavior.lua is the one the test loaded); ENT, and the flyer it asked.
local function LoadScanner (flight)
	local ENT = {}
	local env = setmetatable (
		{
			ENT                = ENT,
			AddCSLuaFile       = function () end,
			DEFINE_BASECLASS   = function () end,
			Vector             = Vec,
			ACT_IDLE           = 1,
			CLIENT             = false,
			SERVER             = true,
			HULL_TINY_CENTERED = HULL_TINY_CENTERED,
			nextbot2           = setmetatable ({ locomotion = { flight = flight or FakeFlight () } }, { __index = nextbot2 }),
			BaseClass          = { Think = function (self) self.thought = true end },
			CurTime            = function () return scannerNow end,
			D_HT               = 1,
			D_NU               = 4,
			D_LI               = 3,
			ignorePlayers      = false
		}, { __index = _G })
	-- HL2's classes as GMod numbers them
	for name, class in pairs (CLASSES) do env [name] = class end
	env.GetConVar = function (name)
		assert (name == "ai_ignoreplayers", name)
		return { GetBool = function () return env.ignorePlayers end }
	end
	function env.include (path)
		if path == "behavior.lua" then return Scanner end
		return setfenv (assert (loadfile (T.File (SCANNER .. path))), env) ()
	end
	env.include ("init.lua")
	return ENT, env
end

-- Something standing, its enemy or whom it inspects.
local function Thing (pos)
	local thing = { pos = pos }
	function thing:GetPos () return self.pos end
	return thing
end

-- A bot as its locomotion is made over it: its enemy and whom it inspects, the test's to set.
local function FakeBot ()
	local bot = {}
	function bot:Enemy () return self.enemy end
	function bot:Target () return self.target end
	return bot
end

T.test ("nextbot_cscanner gives its actions every method of their port", function ()
	local ENT = LoadScanner ()
	T.eq (ENT.Base,                    "base_nextbot2")
	T.eq (type (ENT.GetInitialAction), "function")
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
-- locomotion, which the base updates every tick while it lives, NextBot2's flyer by HL2's
-- scanner's measures.
T.test ("its locomotion is NextBot2's flyer, by HL2's scanner's measures", function ()
	local flight = FakeFlight ()
	local ENT = LoadScanner (flight)
	T.eq (rawget (ENT, "PhysicsSimulate"), nil, "no motion controller that never runs")
	local bot = FakeBot ()
	local loco = ENT.NextBotOverrideComponents.locomotion.make (bot)
	T.eq (loco.operator, bot)
	T.eq (#flight.made,  1)
	local config = flight.made [1].config
	T.eq (config.speed, 250, "SCANNER_MAX_SPEED")
	T.eq (config.hover, 72,  "SCANNER_NOSPOTLIGHT_FLY_HEIGHT")
	T.eq (config.mins, ENT.HULL_MINS)
	T.eq (config.maxs, ENT.HULL_MAXS)
	T.eq (config.hull,                             HULL_TINY_CENTERED, "the air node links a tiny centred hull flies")
	T.eq (config.force,                            500,                "CNPC_BaseScanner::ClampMotorForces")
	T.eq (config.turn ~= nil and config.turn.calm, 350,                "GetHeadTurnRate")
	T.eq (config.turn.inspecting,                  500,                "CNPC_CScanner's, with someone to inspect")
	T.eq (config.turn.alarmed,                     800,                "with an enemy")
	T.eq (type (config.random), "function")
end)

T.test ("it faces its enemy, else whom it inspects, else its way; alarmed by an enemy", function ()
	local flight = FakeFlight ()
	LoadScanner (flight).NextBotOverrideComponents.locomotion.make (FakeBot ())
	local config, bot = flight.made [1].config, FakeBot ()
	T.eq (config.look (bot), nil, "nothing to face: its way")
	T.eq (config.alarmed (bot), false)
	bot.target = Thing (Vec (0, 200, 0))
	T.eq (config.look (bot).y,  200,   "whom it inspects")
	T.eq (config.alarmed (bot), false, "inspecting is no alarm")
	bot.enemy = Thing (Vec (0, -300, 0))
	T.eq (config.look (bot).y, -300, "its enemy, over whom it inspects")
	T.eq (config.alarmed (bot), true)
end)

T.test ("a flyer refused refuses the spawn, saying why", function ()
	local flight = { New = function () error ("CLuaLocomotion is not in server.dll") end }
	local ok, why = pcall (LoadScanner (flight).NextBotOverrideComponents.locomotion.make, FakeBot ())
	T.eq (ok, false)
	T.eq (tostring (why):find ("CLuaLocomotion is not in server.dll", 1, true) ~= nil, true, tostring (why))
end)

-- A player, or an NPC of an HL2 class.
local function Person (class)
	local person = { class = class }
	function person:IsPlayer () return self.class == nil end
	function person:IsNPC () return self.class ~= nil end
	function person:Classify () return self.class end
	return person
end

-- A scanner over a fake vision that keeps the relations it was given, in a world of players and
-- NPCs.
local function Relating (players, npcs)
	local ENT, env = LoadScanner ()
	env.player = { Iterator = function () return ipairs (players) end }
	env.ents = { FindByClass = function (pattern) assert (pattern == "npc_*", pattern) return npcs end }
	local bot = setmetatable ({ relations = {} }, { __index = ENT })
	bot.vision = {}
	function bot.vision.SetRelation (_, other, disposition, priority) bot.relations [other] = { disposition, priority } end
	return bot, env
end

-- CLuaNextBotVision never calls into Lua: whom it hates is its relations', which the scanner
-- sets as HL2's classes say. Its GetDisposition is its base's, the vision's answer.
T.test ("whom it fights is its vision's: it leaves GetDisposition to it", function ()
	local ENT = LoadScanner ()
	T.eq (rawget (ENT, "GetDisposition"), nil)
end)

-- hl2_gamerules.cpp's InitDefaultAIRelationships, CLASS_SCANNER's row. A citizen in GMod is
-- CLASS_PLAYER_ALLY (CNPC_Citizen::Classify; CLASS_CITIZEN_PASSIVE only under the map's
-- citizens_passive or gordon_precriminal), so hated.
T.test ("its vision regards each as HL2's scanner does, by class", function ()
	local C = CLASSES
	local hated = { C.CLASS_PLAYER_ALLY, C.CLASS_PLAYER_ALLY_VITAL, C.CLASS_CITIZEN_REBEL, C.CLASS_ANTLION,
		C.CLASS_CONSCRIPT, C.CLASS_VORTIGAUNT, C.CLASS_HACKED_ROLLERMINE }
	local liked = { C.CLASS_COMBINE, C.CLASS_COMBINE_GUNSHIP, C.CLASS_COMBINE_HUNTER, C.CLASS_MANHACK,
		C.CLASS_METROPOLICE, C.CLASS_MILITARY, C.CLASS_SCANNER, C.CLASS_STALKER, C.CLASS_PROTOSNIPER }
	local neutral = { C.CLASS_NONE, C.CLASS_CITIZEN_PASSIVE, C.CLASS_ZOMBIE, C.CLASS_HEADCRAB, C.CLASS_BARNACLE }
	local npcs, expect = {}, {}
	local ply = Person ()
	local bot, env = Relating ({ ply }, npcs)
	for _, group in ipairs ({ { hated, env.D_HT }, { liked, env.D_LI }, { neutral, env.D_NU } }) do
		for _, class in ipairs (group [1]) do
			local npc = Person (class)
			npcs [#npcs + 1], expect [npc] = npc, group [2]
		end
	end
	scannerNow = 10
	bot:Think ()
	T.eq (bot.thought,             true,     "its base's think kept")
	T.eq (bot.relations [ply] [1], env.D_HT, "a player")
	for npc, disposition in pairs (expect) do
		T.eq (bot.relations [npc] [1], disposition, "class " .. npc.class)
	end
end)

T.test ("ai_ignoreplayers turned is taken up within a second", function ()
	local ply = Person ()
	local bot, env = Relating ({ ply }, {})
	scannerNow = 10
	bot:Think ()
	env.ignorePlayers = true
	scannerNow = 10.5
	bot:Think ()
	T.eq (bot.relations [ply] [1], env.D_HT, "not before its interval")
	scannerNow = 11
	bot:Think ()
	T.eq (bot.relations [ply] [1], env.D_NU, "neutral once it looks again")
end)

-- HL2's scanner looks every think (CAI_BaseNPC's GetSenses, 0.1 s), within CAI_Senses' 2048
-- units, a cone whose half's cosine is its m_flFieldOfView of 0.2 (CNPC_BaseScanner::Spawn), and
-- fights whom it sees at once. NextBot2's vision, calm, looks once a second and waits a tenth
-- before it recognizes: one glimpse between two looks, and it never fights at all.
T.test ("it looks as HL2's scanner does: always at its quickest, its cone, no reaction delay", function ()
	local ENT = LoadScanner ()
	T.eq (ENT.Vision.reaction, 0,    "it recognizes whom it sees at once")
	T.eq (ENT.Vision.range,    2048, "CAI_Senses' look distance")
	T.eq (math.abs (ENT.Vision.fieldOfView - 2 * math.deg (math.acos (0.2))) < 1e-9, true,
		"a dot of 0.2 from its facing: " .. tostring (ENT.Vision.fieldOfView))
	local hurry, stress, adherence = ENT.ShouldWorry ({}, 10)
	T.eq (hurry, 1, "it looks as often as a vision can")
	T.eq (stress,  0)
	T.eq (adherence, 1)
end)

-- MoveToAttack aims from its enemy's last known position, its origin (GetEnemyLKP); an
-- inspection from whom it inspects' eyes (InspectTargetPosition).
T.test ("it aims from its enemy's feet and from the eyes of whom it inspects", function ()
	local ENT = LoadScanner ()
	local someone = Thing (Vec (1, 2, 3))
	function someone:EyePos () return Vec (1, 2, 67) end
	function someone:WorldSpaceCenter () return Vec (1, 2, 36) end
	local bot = setmetatable ({}, { __index = ENT })
	function bot:Enemy () return someone end
	function bot:Target () return someone end
	T.eq (bot:EnemyPosition ().z,  3,  "its feet")
	T.eq (bot:TargetPosition ().z, 67, "their eyes")
end)

-- Its vision keeps only the hostile it sees (CLuaNextBotVision's sight), so whom it inspects,
-- the neutral, is in its sight by its own eyes (HL2's FVisible).
T.test ("whom it inspects is in sight by its own eyes, not its vision's", function ()
	local ENT, env = LoadScanner ()
	local citizen = Person (CLASSES.CLASS_CITIZEN_PASSIVE)
	function citizen:Health () return 50 end
	function citizen:IsFlagSet () return false end
	function citizen:EyePos () return Vec (100, 0, 0) end
	local here = Vec (0, 0, 0)
	function here:DistToSqr (p) return p.x * p.x + p.y * p.y + p.z * p.z end
	env.ents = { FindInSphere = function () return { citizen } end }
	env.FL_NOTARGET = 128
	local bot = setmetatable ({ vision = { Visible = function () return false end } }, { __index = ENT })
	function bot:WorldSpaceCenter () return here end
	function bot:Visible (ent) return self.sees == ent end
	T.eq (bot:FindTarget (), nil, "out of its sight")
	bot.sees = citizen
	T.eq (bot:FindTarget (), citizen, "in its sight, though its vision keeps no neutral")
end)

-- A scanner whose inspection is looked for in a world of the given people, each in its sight.
local function Inspecting (people)
	local ENT, env = LoadScanner ()
	env.ents = { FindInSphere = function () return people end }
	env.FL_NOTARGET = 128
	env.IsValid = function (x) return x ~= nil end
	local here = Vec (0, 0, 0)
	function here:DistToSqr (p) return p.x * p.x + p.y * p.y + p.z * p.z end
	local bot = setmetatable ({}, { __index = ENT })
	function bot:WorldSpaceCenter () return here end
	function bot:Visible () return true end
	return bot, env
end

-- Someone alive, at x across the ground from it.
local function Alive (person, x)
	function person:Health () return 50 end
	function person:IsFlagSet () return false end
	function person:EyePos () return Vec (x, 0, 0) end
	return person
end

-- CNPC_CScanner::IsValidInspectTarget: only the liked are never inspected. A hated player it sees
-- is its enemy and fought first, but one out of its vision's cone it still flies to inspect.
T.test ("it inspects whom it does not like, a hated player too", function ()
	local ply = Alive (Person (), 100)
	local bot = Inspecting ({ ply })
	T.eq (bot:FindTarget (), ply)
end)

-- SetInspectTargetToEnt and ClearInspectTarget: kept from when it is picked until let go.
T.test ("whom it inspects it keeps until it lets them go", function ()
	local PASSIVE = CLASSES.CLASS_CITIZEN_PASSIVE
	local first, nearer = Alive (Person (PASSIVE), 300), Alive (Person (PASSIVE), 50)
	local people = { first }
	local bot = Inspecting (people)
	T.eq (bot:Target (), nil, "no one until it looks")
	T.eq (bot:Inspect (), first)
	people [2] = nearer
	T.eq (bot:Target (), first, "kept, though another is nearer")
	bot:Release ()
	T.eq (bot:Target (), nil)
	T.eq (bot:Inspect (), nearer, "looked again: the nearest")
end)

-- CNPC_BaseScanner::IsEnemyPlayerInSuit.
T.test ("its enemy in the suit is a player who wears it", function ()
	local bot = Inspecting ({})
	local ply = Person ()
	function ply:IsSuitEquipped () return self.suit == true end
	function bot:Enemy () return self.enemy end
	T.eq (bot:EnemyInSuit (), false, "no enemy")
	bot.enemy = ply
	T.eq (bot:EnemyInSuit (), false, "a player without it")
	ply.suit = true
	T.eq (bot:EnemyInSuit (), true)
	bot.enemy = Person (CLASSES.CLASS_CITIZEN_REBEL)
	T.eq (bot:EnemyInSuit (), false, "an NPC")
end)

-- GatherConditions' UTIL_AngleDiff (GetAbsAngles ().y, VecToYaw (...)), taken whole.
T.test ("how far its facing is off the way to a point, across the ground", function ()
	local bot = Inspecting ({})
	function bot:GetPos () return Vec (0, 0, 0) end
	function bot:GetAngles () return { p = 30, y = 90, r = 0 } end
	T.near (bot:YawTo (Vec (0, 100, 500)), 0,   1e-9, "ahead, whatever its height")
	T.near (bot:YawTo (Vec (100, 0, 0)),   90,  1e-9, "to its right")
	T.near (bot:YawTo (Vec (-100, 0, 0)),  90,  1e-9, "to its left, the same")
	T.near (bot:YawTo (Vec (0, -100, 0)),  180, 1e-9, "behind")
end)

T.test ("its speed is its physics object's", function ()
	local bot = Inspecting ({})
	local velocity = Vec (30, 40, 0)
	function velocity:Length () return 50 end
	function bot:GetPhysicsObject () return { GetVelocity = function () return velocity end } end
	T.eq (bot:Speed (), 50)
end)

-- Whether nothing opaque stands between it and them (GatherConditions' MASK_BLOCKLOS trace):
-- GMod's Visible.
T.test ("it sees whom it inspects by its own eyes", function ()
	local bot = Inspecting ({})
	function bot:Visible (who) return who == "seen" end
	T.eq (bot:CanSeeEntity ("seen"),   true)
	T.eq (bot:CanSeeEntity ("hidden"), false)
end)

T.finish ()
