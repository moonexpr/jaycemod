-- base_nextbot2's two words on a jump made on a command (locomotion/sv_jumps.lua): PerformVault
-- (a direction or a plan) and PerformSprintJump (a point or a nav area). Each answers whether it
-- took the jump, and false with why where it is too far or cannot be made; the rest of a vault
-- and of a sprint jump is its locomotion's, asked through the module's own table.
local T = dofile ("tests/harness.lua")

local FOLDER = "entities/base_nextbot2/locomotion/"

local VectorMeta = {}
VectorMeta.__index = VectorMeta
local function Vector (x, y, z) return setmetatable ({ x = x or 0, y = y or 0, z = z or 0 }, VectorMeta) end
VectorMeta.__sub = function (a, b) return Vector (a.x - b.x, a.y - b.y, a.z - b.z) end
VectorMeta.__add = function (a, b) return Vector (a.x + b.x, a.y + b.y, a.z + b.z) end
VectorMeta.__mul = function (a, k) return Vector (a.x * k, a.y * k, a.z * k) end
function VectorMeta:Length2D () return math.sqrt (self.x * self.x + self.y * self.y) end
function VectorMeta:LengthSqr () return self.x * self.x + self.y * self.y + self.z * self.z end
function VectorMeta:Normalize ()
	local length = math.sqrt (self:LengthSqr ())
	self.x, self.y, self.z = self.x / length, self.y / length, self.z / length
end

-- An area of the mesh by its id.
local function Area (id) return { GetID = function () return id end, valid = true } end

-- The module and its class, over a mesh whose one laid sprint jump goes from area 1 into area 2.
local function Load (world)
	local ENT = {}
	local env
	env = setmetatable (
		{
			ENT      = ENT,
			Vector   = Vector,
			isvector = function (value) return getmetatable (value) == VectorMeta end,
			IsValid  = function (value) return value ~= nil and value.valid == true end,
			CurTime  = function () return world.now end,
			navmesh  =
			{
				GetNearestNavArea = function () return world.here end,
				GetSprintJump     = function (from, to) return world.laid [from .. ">" .. to] end
			},
			include = function (file)
				local chunk = assert (loadfile (T.File (FOLDER .. file)))
				setfenv (chunk, env)
				return chunk ()
			end
		},
		{ __index = _G }
	)
	local Jumps = env.include ("sv_jumps.lua")
	return ENT, Jumps
end

-- A bot standing at `at`: running 300, jumping 60 high under gravity 800, what it was asked kept.
local function Bot (ENT, Jumps, at)
	local asked = { climbs = {}, jumps = 0, spent = {}, faced = {} }
	local bot = setmetatable (
		{
			asked              = asked,
			exhausted          = false,
			LocomotionDefaults = { RunSpeed = 300, SprintJumps = true },
			state              = { jumps = Jumps.New () },
			loco               =
			{
				GetJumpHeight = function () return 60 end,
				GetGravity    = function () return 800 end,
				SetJumpHeight = function () end,
				Jump          = function () asked.jumps = asked.jumps + 1 end
			}
		},
		{ __index = ENT }
	)
	function bot:GetPos () return at end
	function bot:GetCollisionBounds () return Vector (-16, -16, 0), Vector (16, 16, 72) end
	function bot:IsExhausted () return self.exhausted end
	function bot:SpendBattery (name) asked.spent [#asked.spent + 1] = name end
	function bot:FaceTowards (p) asked.faced [#asked.faced + 1] = p end
	function bot:PerformClimb (climb) asked.climbs [#asked.climbs + 1] = climb end
	return bot, asked
end

local function World ()
	return { now = 0, here = Area (1), laid = { ["1>2"] = { from = { x = 0, y = 0, z = 0 }, to = { x = 100, y = 0, z = 0 } } } }
end

T.test ("a sprint jump to a point is taken when its run and jump carry it there", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	local took, why = bot:PerformSprintJump (Vector (100, 0, 0))
	T.eq (took,            true,             "accepted")
	T.eq (why,             nil,              "with nothing to say")
	T.eq (#asked.climbs,   1,                "the jump begun")
	T.eq (asked.spent [1], "SprintJumpCost", "at its battery's cost")
	local landed = asked.climbs [1].at (1)
	T.eq (landed.x, 100, "landing on the point")
end)

T.test ("a sprint jump to a point too high for its jump is refused, saying why", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	local took, why = bot:PerformSprintJump (Vector (100, 0, 400))
	T.eq (took,          false,    "rejected")
	T.eq (type (why),    "string", "and why")
	T.eq (#asked.climbs, 0,        "no jump begun")
	T.eq (#asked.spent,  0,        "nothing spent")
end)

T.test ("a spent bot takes no sprint jump", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	bot.exhausted = true
	local took, why = bot:PerformSprintJump (Vector (100, 0, 0))
	T.eq (took,          false,   "rejected")
	T.eq (why,           "spent", "for want of charge")
	T.eq (#asked.climbs, 0,       "no jump begun")
end)

T.test ("a sprint jump into a nav area is the one the mesh laid into it from where it stands", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (10, 0, 0))
	T.eq (bot:PerformSprintJump (Area (2)), true, "accepted near its take-off")
	T.eq (asked.climbs [1].at (1).x,        100,  "landing where the mesh laid it")
end)

T.test ("a sprint jump into a nav area is refused where none is laid, or its take-off is too far", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (10, 0, 0))
	local took, why = bot:PerformSprintJump (Area (3))
	T.eq (took,       false,    "no jump laid into that area")
	T.eq (type (why), "string", "and why")
	local far = Bot (ENT, Jumps, Vector (-500, 0, 0))
	local tookFar, whyFar = far:PerformSprintJump (Area (2))
	T.eq (tookFar,       false,    "too far from the take-off")
	T.eq (type (whyFar), "string", "and why")
	T.eq (whyFar ~= why, true,     "a different reason")
	T.eq (#asked.climbs, 0,        "no jump begun")
	bot.LocomotionDefaults.SprintJumps = false
	T.eq (bot:PerformSprintJump (Area (2)), false, "nor by a class that makes no laid sprint jumps")
end)

T.test ("a vault by a plan is run: a jump now, its push across kept for its locomotion", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	local plan = { from = { x = 0, y = 0, z = 0 }, top = { x = 20, y = 0, z = 40 }, land = { x = 60, y = 0, z = 0 } }
	local vaulted, why = bot:PerformVault (plan)
	T.eq (vaulted,                     true, "accepted")
	T.eq (why,                         nil,  "with nothing to say")
	T.eq (asked.jumps,                 1,    "it jumps")
	T.eq (bot.state.jumps.push ~= nil, true, "its push across waits for its rise")
end)

T.test ("a vault in no direction is refused, saying why", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	local vaulted, why = bot:PerformVault (Vector (0, 0, 1))
	T.eq (vaulted,     false,    "a direction straight up is none across the ground")
	T.eq (type (why),  "string", "and why")
	T.eq (asked.jumps, 0,        "no jump")
end)

T.test ("the bot has no other word on vaults or sprint jumps: they are the module's", function ()
	local ENT, Jumps = Load (World ())
	for _, name in ipairs (
		{ "Vault", "VaultPlan", "VaultRun", "VaultPush", "SprintLimits", "SprintTold", "SprintJumpOf", "SprintPathGoal" }
	) do
		T.eq (ENT [name], nil, name .. " is no method of the bot")
	end
	for _, name in ipairs ({ "PlanVault", "PushVault", "VaultPath", "SprintTold", "SprintJumpOf", "SprintPathGoal" }) do
		T.eq (type (Jumps [name]), "function", name .. " is the module's")
	end
end)

T.test ("a hop is made the way it is told, and says so", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	bot.LocomotionDefaults.ClimbLedgesMaxHeight = 64
	local pushed
	bot.loco.SetVelocity = function (_, velocity) pushed = velocity end
	local hopped, why = bot:PerformHop (Vector (1, 0, 0))
	T.eq (hopped,                        true, "accepted")
	T.eq (why,                           nil,  "with nothing to say")
	T.eq (asked.jumps,                   1,    "its locomotion jumped")
	T.eq (pushed.x > 0 and pushed.z > 0, true, "pushed along and up")
end)

T.test ("a hop no way at all is refused, saying why", function ()
	local ENT, Jumps = Load (World ())
	local bot, asked = Bot (ENT, Jumps, Vector (0, 0, 0))
	local hopped, why = bot:PerformHop (Vector (0, 0, 0))
	T.eq (hopped,      false,    "rejected")
	T.eq (type (why),  "string", "and why")
	T.eq (asked.jumps, 0,        "no jump made")
end)

T.finish ()
