-- The experiment's server side (README.md): one bot player walked from BLU's spawn to mid on
-- ctf_2fort, by one of three followers, and what happened measured. Loaded with
-- `dt gmod/lua -f follow.lua`, driven by run.py:
--
--   PathFollowerExperiment.StartRun (leg, route, countLua)   a fresh nextbot_walker joins BLU and
--                                                  walks it; countLua: the Lua calls into the
--                                                  followers' files are counted (slower)
--   PathFollowerExperiment.RunPhase (leg)          "joining", "settling", "running" or "done"
--   PathFollowerExperiment.RunReport (leg)         the run's measurements, as JSON
--
-- The routes, each from BLU's upper spawn room through its door:
--   mid      to the ground under the bridge: over the battlements and down a drop
--   stairs   down the base's stairs to its lower floor
--   door     along the upper floor, no change of level
-- and two from the hall outside that door, for what a follower does once past it:
--   hall_stairs, hall_mid
--
-- The legs:
--   delegate        today's: nav_route's route, path_delegate following it, keys made in Lua
--   engine_walker   the product's: the walker's own WalkTo with nb2_walker_follow_engine on
--   engine_lua      the engine's PathFollower run from a Lua Think hook, the bot's ILocomotion
--                   answered by its Lua component, keys made in Lua
--   engine_native   the engine's PathFollower run from the bot's Upkeep with its ILocomotion
--                   answered in Rust (nextbot2.engine.DispatchVInputs with commands.path), keys made natively
local Player = nextbot2.player
local PathDelegate = nextbot2.locomotion.path_delegate

local WALKER_CLASS = "nextbot_walker"
local TEAM_NAME, TEAM_INDEX = "blue", 3
local SPAWN_POINT = Vector (-1888, -1280, 257)
local HALL_POINT = Vector (-1400, -1440, 257)
local ROUTES =
{
	mid = { start = SPAWN_POINT, goal = Vector (0, -212, 6) },
	stairs = { start = SPAWN_POINT, goal = Vector (200, -2537, 31) },
	door = { start = SPAWN_POINT, goal = Vector (-175, -1600, 256) },
	hall_stairs = { start = HALL_POINT, goal = Vector (200, -2537, 31) },
	hall_mid = { start = HALL_POINT, goal = Vector (0, -212, 6) }
}
local HOOK_NAME = "moonexpr/bot-player-pathfollower/advance-runs"

-- Arrived: this near the goal across the ground, and this near its height.
local ARRIVE_RANGE, ARRIVE_HEIGHT = 64, 80
local RUN_TIMEOUT = 60
-- A stall: slower than this across the ground for this long, while it has not arrived.
local STALL_SPEED, STALL_TIME = 20, 0.5
local SETTLE_TIME = 1
local TRACK_INTERVAL = 0.5

-- Every ILocomotion slot an actor may take (nb_player/component.rs), which engine_lua counts.
local LOCOMOTION_SLOTS =
{
	"Reset", "Update", "Approach", "DriveTo", "Jump", "IsClimbingOrJumping", "IsScrambling", "Run", "Walk",
	"Stop", "IsRunning", "SetDesiredSpeed", "GetDesiredSpeed", "SetSpeedLimit", "GetSpeedLimit", "IsOnGround",
	"GetGroundSpeed", "IsUsingLadder", "FaceTowards", "IsAbleToJumpAcrossGaps", "IsAbleToClimb",
	"GetStepHeight", "GetMaxJumpHeight", "GetDeathDropHeight", "GetRunSpeed", "GetWalkSpeed",
	"GetMaxAcceleration", "GetMaxDeceleration", "GetSpeed", "GetTraversableSlopeLimit",
	"IsEntityTraversable", "IsStuck", "GetStuckDuration", "IsAttemptingToMove", "ShouldCollideWith"
}

local Experiment = PathFollowerExperiment or { runs = {} }
PathFollowerExperiment = Experiment

local function PlainPoint (v) return { x = math.Round (v.x), y = math.Round (v.y), z = math.Round (v.z) } end

-- The engine marks the area under a shut door blocked, and its search stops there; the AI war
-- clears those marks as it runs (includes/npc_manager/sv_blockers.lua). Here they are cleared by hand.
local function UnblockAreas ()
	local cleared = {}
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		if area:IsBlocked (TEAM_INDEX) then
			area:MarkAsUnblocked ()
			cleared [#cleared + 1] = area:GetID ()
		end
	end
	return cleared
end

-- fitted: by NextBot2's own search, the hull's clearance priced and the path laid where the body
-- fits (spec.fit); else by GMod's default cost, as the engine lays it.
local function ComputePath (run, path, fitted)
	run.path = path
	run.unblocked = UnblockAreas ()
	local found, moved
	if fitted then
		local controller, bot = run.controller, run.bot
		local defaults = controller.LocomotionDefaults
		found, moved = nextbot2.engine.ComputePath (
			path,
			bot,
			run.goal,
			{
				clearance = nextbot2.host.current:PathClearance (bot),
				jumpHeight = defaults.MaxJumpHeight,
				deathDropHeight = defaults.DeathDropHeight,
				fit = controller:GetBodyMeasures (bot)
			}
		)
		run.fitted = moved
	else
		found = path:Compute (run.bot, run.goal)
	end
	local types, points = {}, {}
	for i, segment in ipairs (path:GetAllSegments () or {}) do
		types [i] = segment.type
		points [i] = PlainPoint (segment.pos)
	end
	run.compute = { found = found, length = path:GetLength (), segmentTypes = types, points = points }
end

local LEGS = {}

-- The walker's own walk, by its switch (nb2_walker_follow_engine): its path delegate in Lua, or
-- the engine's follower.
local WALKER_SWITCH = "nb2_walker_follow_engine"

local function WalkerLeg (followEngine)
	return
	{
		Begin = function (run)
			-- the switch as the leg found it, put back when the leg is over (Finish)
			run.switchWas = GetConVar (WALKER_SWITCH):GetBool ()
			GetConVar (WALKER_SWITCH):SetBool (followEngine)
			run.unblocked = UnblockAreas ()
			local goal = { x = run.goal.x, y = run.goal.y, z = run.goal.z }
			local points = run.controller:WalkTo (run.bot, goal)
			run.compute = { found = points ~= nil, pointCount = points and #points or 0 }
			run.followedByEngine = run.controller.state.follow ~= nil
		end,
		Tick = function (run)
			local status = run.controller:WalkStatus (run.bot)
			if status == PathDelegate.MOVING then return end
			run.followerStatus = tostring (status)
			return true
		end,
		Finish = function (run)
			local report = nextbot2.engine.VInputsReport (run.bot)
			if report then run.updates = report.updates end
			GetConVar (WALKER_SWITCH):SetBool (run.switchWas)
		end
	}
end

LEGS.delegate = WalkerLeg (false)
LEGS.engine_walker = WalkerLeg (true)

LEGS.engine_lua =
{
	Begin = function (run)
		local controller, counts = run.controller, {}
		local base = controller:GetComponent (run.bot, "locomotion")
		local counting = { inputController = controller }
		for _, name in ipairs (LOCOMOTION_SLOTS) do
			counting [name] = function (_, ply, ...)
				counts [name] = (counts [name] or 0) + 1
				local own = base [name]
				if own then return own (base, ply, ...) end
			end
		end
		nextbot2.engine.OverrideComponent (run.bot, "locomotion", counting)
		run.counts, run.updates = counts, 0
		ComputePath (run, Path ("follow"))
	end,
	Tick = function (run)
		if not run.path:IsValid () then
			run.followerStatus = "path invalid"
			return true
		end
		run.path:Update (run.bot)
		run.updates = run.updates + 1
	end,
	Finish = function (run) end
}

-- The product's: engine.DispatchVInputs with commands.path. Its locomotion audited (every slot counted), its
-- measures the player's own, its path fitted; commands sent once, nothing after.
local DRIVE_PAN = { frequency = 2, damping = 1, pursuit = 1 }

LEGS.engine_native =
{
	Begin = function (run)
		local controller, bot = run.controller, run.bot
		-- its keys are its VInputs: the class's Lua command would clear them each tick
		controller.StartCommand = function () end
		local path = Path ("follow")
		nextbot2.engine.SetBodyMeasures (bot, controller:GetBodyMeasures (bot))
		ComputePath (run, path, true)
		nextbot2.engine.DispatchVInputs (
			bot,
			{
				now = CurTime (),
				interval = engine.TickInterval (),
				speed = controller.LocomotionDefaults.RunSpeed,
				pan = DRIVE_PAN,
				path = path,
				audit = true
			}
		)
	end,
	Tick = function (run)
		if run.path:IsValid () then return end
		run.followerStatus = "path invalid"
		return true
	end,
	Finish = function (run)
		local report = nextbot2.engine.VInputsReport (run.bot)
		if report then run.counts, run.updates = report.counts, report.updates end
		nextbot2.engine.StopDispatchingVInputs (run.bot)
	end
}

-- The Lua a follower runs: calls into these files are counted over a run (debug.sethook), by
-- file and function. path_delegate follows a route, sv_model steers along it, components is the bot player's Lua
-- locomotion and body, nav_route plans in Lua.
local FOLLOWER_FILES = { "path_delegate.lua", "locomotion/sv_model.lua", "player/components.lua", "nav_route.lua" }

local function CountFollowerCalls (run)
	local calls = {}
	run.luaCalls = calls
	debug.sethook (function ()
		local info = debug.getinfo (2, "Sn")
		for _, file in ipairs (FOLLOWER_FILES) do
			if string.find (info.short_src, file, 1, true) then
				local key = file .. " " .. (info.name or "?")
				calls [key] = (calls [key] or 0) + 1
			end
		end
	end, "c")
end

local function HasArrived (run, pos)
	local goal = run.goal
	local across = math.sqrt ((pos.x - goal.x) ^ 2 + (pos.y - goal.y) ^ 2)
	return across <= ARRIVE_RANGE and math.abs (pos.z - goal.z) <= ARRIVE_HEIGHT, across
end

local function FinishRun (run, now, why)
	local pos = run.bot:GetPos ()
	local arrived, across = HasArrived (run, pos)
	debug.sethook ()
	LEGS [run.leg].Finish (run)
	run.result =
	{
		leg = run.leg,
		route = run.route,
		ended = why,
		arrived = arrived,
		seconds = now - run.beganAt,
		distanceLeft = across,
		travelled = run.travelled,
		stalls = run.stalls,
		stalledSeconds = run.stalledSeconds,
		keys = run.keys,
		stuckEvents = run.stuckEvents,
		followerStatus = run.followerStatus,
		compute = run.compute,
		luaCalls = run.luaCalls,
		followedByEngine = run.followedByEngine,
		ticks = run.ticks,
		fitted = run.fitted,
		unblocked = run.unblocked,
		counts = run.counts,
		updates = run.updates,
		finalPos = PlainPoint (pos),
		track = run.track
	}
	run.phase = "done"
	run.bot:Kick ("bot-player-pathfollower: run over")
end

-- A tick of a run under way: its follower's, then what the bot did since the last.
local function SampleRun (run, now)
	local bot = run.bot
	if not bot:Alive () then return FinishRun (run, now, "died") end
	run.ticks = (run.ticks or 0) + 1
	local over = LEGS [run.leg].Tick (run)
	local pos = bot:GetPos ()
	run.travelled = run.travelled + pos:Distance (run.lastPos)
	run.lastPos = pos
	if now >= run.trackAt then
		run.track [#run.track + 1] = PlainPoint (pos)
		run.trackAt = now + TRACK_INTERVAL
	end
	if bot:GetVelocity ():Length2D () >= STALL_SPEED then
		run.slowSince = nil
	else
		run.slowSince = run.slowSince or now
		local stalled = now - run.slowSince >= STALL_TIME
		if stalled and not run.isStalled then run.stalls = run.stalls + 1 end
		if stalled then run.stalledSeconds = run.stalledSeconds + FrameTime () end
		run.isStalled = stalled
	end
	if run.slowSince == nil then run.isStalled = false end
	if HasArrived (run, pos) then return FinishRun (run, now, "arrived") end
	if over then return FinishRun (run, now, "follower ended") end
	if now - run.beganAt >= RUN_TIMEOUT then return FinishRun (run, now, "timeout") end
end

local function BeginRun (run, now)
	local bot = run.bot
	run.controller.OnStuck = function () run.stuckEvents = run.stuckEvents + 1 end
	run.beganAt, run.lastPos, run.trackAt = now, bot:GetPos (), now
	run.phase = "running"
	LEGS [run.leg].Begin (run)
	-- what the follower runs once it is under way: planning its route is not following it
	if run.countLua then CountFollowerCalls (run) end
end

local function AdvanceRun (run, now)
	local bot = run.bot
	if not IsValid (bot) then
		run.phase, run.result = "done", { leg = run.leg, ended = "bot removed" }
		return
	end
	if run.phase == "running" then return SampleRun (run, now) end
	if run.phase == "joining" then
		if bot:Team () ~= TEAM_INDEX then WS.JoinTeam (bot, TEAM_NAME) end
		-- a first player's joining starts the round, which spawns everyone again
		if WS.State () ~= WS.STATE.RND_RUNNING then return end
		if bot:Team () ~= TEAM_INDEX or not bot:Alive () then return end
		bot:SetPos (run.start)
		bot:SetLocalVelocity (vector_origin)
		run.phase, run.settledAt = "settling", now + SETTLE_TIME
		return
	end
	if run.phase == "settling" and now >= run.settledAt then BeginRun (run, now) end
end

-- No engine event says a tick passed for a bot's follower: the runs are advanced each Think.
hook.Add ("Think", HOOK_NAME, function ()
	local now = CurTime ()
	for _, run in pairs (Experiment.runs) do
		if run.phase ~= "done" then AdvanceRun (run, now) end
	end
end)

hook.Add ("SetupMove", HOOK_NAME, function (ply, move)
	for _, run in pairs (Experiment.runs) do
		if run.bot == ply and run.phase == "running" then
			local keys = run.keys
			if move:KeyPressed (IN_JUMP) then keys.jump = keys.jump + 1 end
			if move:KeyPressed (IN_DUCK) then keys.duck = keys.duck + 1 end
			if move:KeyPressed (IN_USE) then keys.use = keys.use + 1 end
		end
	end
end)

function Experiment.StartRun (leg, route, countLua)
	if not LEGS [leg] then error ("no leg " .. tostring (leg), 2) end
	if not ROUTES [route] then error ("no route " .. tostring (route), 2) end
	local bot = Player.Create (WALKER_CLASS, "PF " .. leg)
	if not bot then error ("the game made no player", 2) end
	Experiment.runs [leg] =
	{
		leg = leg,
		route = route,
		start = ROUTES [route].start,
		goal = ROUTES [route].goal,
		bot = bot,
		controller = Player.InputController (bot),
		phase = "joining",
		countLua = countLua == true,
		travelled = 0,
		stalls = 0,
		stalledSeconds = 0,
		stuckEvents = 0,
		keys = { jump = 0, duck = 0, use = 0 },
		track = {}
	}
	return bot:Nick ()
end

function Experiment.RunPhase (leg)
	local run = Experiment.runs [leg]
	return run and run.phase or "none"
end

function Experiment.RunReport (leg)
	local run = Experiment.runs [leg]
	return run and run.result and util.TableToJSON (run.result) or nil
end
