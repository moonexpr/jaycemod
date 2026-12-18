-- The experiment's lifecycle check (README.md): a walker following a path by engine.DispatchVInputs, and
-- what owns that path put to the test mid-route. Loaded with `dt gmod/lua -f lifecycle.lua`:
--
--   PathLifecycle.Start (case)   a fresh walker walks the door route, and three seconds in:
--     "recompute"   its path object is computed again under it, then collected garbage
--     "replace"     its commands name a new path, the old one dropped and garbage collected
--     "undrive"     its VInputs stop being dispatched, its path dropped and garbage collected
--     "remove"      it is kicked
--     "none"        nothing (a map change is the caller's, while it walks)
--   PathLifecycle.Report ()      what happened, as JSON, or "pending"
local Player = nextbot2.player
local TEAM_NAME, TEAM_INDEX = "blue", 3
local START, GOAL = Vector (-1888, -1280, 257), Vector (-175, -1600, 256)
local PAN = { frequency = 2, damping = 1, pursuit = 1 }
local TIMER = "moonexpr/bot-player-pathfollower/lifecycle"
local ARRIVE_RANGE = 64

PathLifecycle = { result = nil }

local function Compute (bot, path)
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		if area:IsBlocked (TEAM_INDEX) then area:MarkAsUnblocked () end
	end
	local controller = Player.InputController (bot)
	local defaults = controller.LocomotionDefaults
	return nextbot2.engine.ComputePath (
		path,
		bot,
		GOAL,
		{
			clearance = nextbot2.host.current:PathClearance (bot),
			jumpHeight = defaults.MaxJumpHeight,
			deathDropHeight = defaults.DeathDropHeight,
			fit = controller:GetBodyMeasures (bot)
		}
	)
end

local function Commands (bot, path)
	return
	{
		now = CurTime (),
		interval = engine.TickInterval (),
		speed = Player.InputController (bot).LocomotionDefaults.RunSpeed,
		pan = PAN,
		path = path
	}
end

local CASES = {}

function CASES.recompute (bot, run)
	run.recomputed = Compute (bot, run.path)
	collectgarbage ()
end

function CASES.replace (bot, run)
	local path = Path ("follow")
	run.recomputed = Compute (bot, path)
	nextbot2.engine.DispatchVInputs (bot, Commands (bot, path))
	run.path = nil
	collectgarbage ()
	collectgarbage ()
	run.path = path
end

function CASES.undrive (bot, run)
	run.undriven = nextbot2.engine.StopDispatchingVInputs (bot)
	run.path = nil
	collectgarbage ()
	collectgarbage ()
end

function CASES.remove (bot, run) bot:Kick ("lifecycle: removed mid-route") end

function CASES.none () end

local function Walk (bot, case)
	local run = { case = case, path = Path ("follow") }
	local controller = Player.InputController (bot)
	controller.StartCommand = function () end
	bot:SetPos (START)
	timer.Simple (1, function ()
		if not IsValid (bot) then return end
		nextbot2.engine.SetBodyMeasures (bot, controller:GetBodyMeasures (bot))
		run.found = Compute (bot, run.path)
		nextbot2.engine.DispatchVInputs (bot, Commands (bot, run.path))
		-- the commands' table is the only thing in Lua that named the path, but for run.path
		timer.Simple (3, function ()
			if not IsValid (bot) then return end
			run.midway = tostring (bot:GetPos ())
			CASES [case] (bot, run)
			run.acted = true
		end)
		timer.Create (TIMER, 0.5, 40, function ()
			if not IsValid (bot) then
				run.ended = "bot gone"
			elseif bot:GetPos ():Distance2D (GOAL) <= ARRIVE_RANGE then
				run.ended = "arrived"
			elseif timer.RepsLeft (TIMER) == 0 then
				run.ended = "timeout at " .. tostring (bot:GetPos ())
			else
				return
			end
			timer.Remove (TIMER)
			if IsValid (bot) then
				local report = nextbot2.engine.VInputsReport (bot)
				run.following, run.updates = report and report.following, report and report.updates
				bot:Kick ("lifecycle: over")
			end
			run.path = nil
			collectgarbage ()
			PathLifecycle.result = run
		end)
	end)
end

function PathLifecycle.Start (case)
	if not CASES [case] then return "no such case" end
	PathLifecycle.result = nil
	local bot = Player.Create ("nextbot_walker", "Lifecycle " .. case)
	timer.Create (TIMER .. "/join", 0.5, 40, function ()
		if not IsValid (bot) then return end
		if bot:Team () ~= TEAM_INDEX then WS.JoinTeam (bot, TEAM_NAME) end
		if bot:Team () == TEAM_INDEX and bot:Alive () and WS.State () == WS.STATE.RND_RUNNING then
			timer.Remove (TIMER .. "/join")
			timer.Simple (1, function () if IsValid (bot) then Walk (bot, case) end end)
		end
	end)
	return true
end

function PathLifecycle.Report ()
	local run = PathLifecycle.result
	if not run then return "pending" end
	return util.TableToJSON (
		{
			case = run.case,
			found = run.found,
			midway = run.midway,
			acted = run.acted,
			recomputed = run.recomputed,
			undriven = run.undriven,
			ended = run.ended,
			following = run.following,
			updates = run.updates
		}
	)
end
