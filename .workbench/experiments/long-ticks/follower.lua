-- What a leg of a war looks like from outside its hooks, wrapping nothing: each tick's length
-- (Tick hook to Tick hook), how its bots travel (sampled SAMPLE_SECONDS apart: the ground each
-- covers while alive, how long it moves, how long it stands), and the binary's path timers over
-- the whole window. compare.py runs it for each follower.
--
--   dt gmod/lua -f .workbench/experiments/long-ticks/follower.lua    defines FollowerWatch
--   dt gmod/lua 'return FollowerWatch.Start (150)'                   watch 150 s
--   dt gmod/lua 'return FollowerWatch.Data ()'                       the window as JSON
FollowerWatch = FollowerWatch or {}
local P = FollowerWatch

local SysTime = SysTime
local TICK_HOOK, SAMPLE_TIMER, WINDOW_TIMER = "follower_watch_tick", "follower_watch_travel", "follower_watch_window"
local SAMPLE_SECONDS = 0.25
-- Slower than this over a sample, a bot is standing.
local MOVING_SPEED = 20
-- A bot farther than this from where it was a sample ago was put there (a respawn), not walked.
local WALKED_MOST = 200

local function SampleTravel (run)
	local travel, last = run.travel, run.last
	for _, bot in ipairs (player.GetBots ()) do
		local id = bot:UserID ()
		local pos = bot:Alive () and bot:GetPos () or nil
		local before = last [id]
		local covered = pos and before and pos:Distance2D (before) or nil
		if covered and covered <= WALKED_MOST then
			travel.alive = travel.alive + SAMPLE_SECONDS
			travel.ground = travel.ground + covered
			if covered / SAMPLE_SECONDS >= MOVING_SPEED then
				travel.moving = travel.moving + SAMPLE_SECONDS
				travel.movingGround = travel.movingGround + covered
			end
		end
		if before and not pos then travel.deaths = travel.deaths + 1 end
		last [id] = pos
	end
end

function P.Stop ()
	local run = P.run
	if not run or run.done then return end
	hook.Remove ("Tick", TICK_HOOK)
	timer.Remove (SAMPLE_TIMER)
	timer.Remove (WINDOW_TIMER)
	run.elapsed = SysTime () - run.started
	run.path = nextbot2.engine.FreePathClocks and nextbot2.engine.FreePathClocks (false) or nil
	run.done = true
end

function P.Start (seconds)
	if P.run and not P.run.done then return "a window is open" end
	local run =
	{
		started = SysTime (),
		lengths = {},
		last = {},
		travel = { alive = 0, ground = 0, moving = 0, movingGround = 0, deaths = 0 }
	}
	P.run = run
	if nextbot2.engine.FreePathClocks then nextbot2.engine.FreePathClocks (true) end
	local last, lengths, count = SysTime (), run.lengths, 0
	hook.Add ("Tick", TICK_HOOK, function ()
		local now = SysTime ()
		count = count + 1
		lengths [count] = now - last
		last = now
	end)
	timer.Create (SAMPLE_TIMER, SAMPLE_SECONDS, 0, function () SampleTravel (run) end)
	timer.Create (WINDOW_TIMER, seconds,        1, P.Stop)
	return string.format ("watching %d s", seconds)
end

local function Percentile (sorted, share)
	return sorted [math.max (1, math.ceil (#sorted * share))] * 1000
end

function P.Data ()
	local run = P.run
	if not run or not run.done then
		return util.TableToJSON ({ error = run and "watching" or "no window was watched" })
	end
	local sorted, total = {}, 0
	local interval = engine.TickInterval ()
	local late, long = 0, 0
	for i, length in ipairs (run.lengths) do
		sorted [i], total = length, total + length
		if length > interval * 1.5 then late = late + 1 end
		if length > 0.1 then long = long + 1 end
	end
	table.sort (sorted)
	local travel = run.travel
	return util.TableToJSON (
		{
			elapsed = run.elapsed,
			ticks = #sorted,
			tick =
			{
				meanMs = total / #sorted * 1000,
				p50Ms = Percentile (sorted, 0.5),
				p95Ms = Percentile (sorted, 0.95),
				p99Ms = Percentile (sorted, 0.99),
				worstMs = sorted [#sorted] * 1000,
				late = late,
				long = long
			},
			travel =
			{
				aliveSeconds = travel.alive,
				groundSpeed = travel.ground / travel.alive,
				movingShare = travel.moving / travel.alive,
				movingSpeed = travel.movingGround / travel.moving,
				deaths = travel.deaths
			},
			path = run.path
		}
	)
end

return "FollowerWatch defined"
