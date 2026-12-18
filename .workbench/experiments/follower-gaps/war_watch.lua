-- The experiment's war evidence (README.md): what a window of an AI war of bot players shows of
-- how its bots get about, whichever follower walks them. Loaded with `dt gmod/lua -f
-- war_watch.lua`, driven by run.py:
--
--   WarWatch.Start (seconds)   watch the running war that long
--   WarWatch.Data ()           the window as JSON, once it has closed
--
-- Kept: each recovery (the observer's: sv_posts.lua's Recover) with its reason and where; how
-- often a walk stalled and a route failed (the port's WalkStalled and RouteFailed), the stalls
-- with where and how far from where the bot was sent; each time the engine's own stuck monitor
-- fired (the class's OnStuck); each stuck
-- spell (a bot with a route to walk and no fight that moved less than MOVED in WINDOW seconds),
-- with where; each death by what killed it; how many are enlisted and alive, sampled.
WarWatch = WarWatch or {}
local Watch = WarWatch

local SAMPLE_TIMER, WINDOW_TIMER, DEATH_HOOK = "war_watch_sample", "war_watch_window", "war_watch_death"
local FOLLOW_HOOK = "moonexpr/follower-gaps/followed-paths"
local SAMPLE, WINDOW, MOVED = 2, 8, 32
local BOT_CLASS = "player_beachbot"
-- How many stalled walks are kept with where they happened.
local STALLS_KEPT = 200

local function PlainPoint (v) return { math.Round (v.x), math.Round (v.y), math.Round (v.z) } end

local function AreaAt (pos)
	local area = navmesh.GetNearestNavArea (pos, false, 64)
	return area and area:GetID () or nil
end

-- Whether a soldier has a route it is walking: its path delegate's, or the engine's follower's.
local function Walking (soldier)
	if soldier.walk then return not soldier.walk:Done () end
	return soldier.following == true
end

local function SampleStuck (run, war, now)
	for ent in pairs (war.soldiers) do
		if IsValid (ent) and ent:IsPlayer () then
			local soldier = war:Enlistment (ent).soldier
			local busy = ent:Alive () and not ent:IsFrozen () and soldier.moveTarget ~= nil and Walking (soldier)
				and not soldier:HasEnemy ()
			local history = run.history [ent]
			if not busy then
				run.history [ent], run.stuck [ent] = nil, nil
			else
				local pos = ent:GetPos ()
				history = history or {}
				run.history [ent] = history
				history [#history + 1] = { at = now, pos = pos }
				while #history > 1 and now - history [1].at > WINDOW do table.remove (history, 1) end
				local first = history [1]
				if now - first.at >= WINDOW - SAMPLE then
					if first.pos:Distance (pos) < MOVED then
						local spell = run.stuck [ent]
						if spell then
							spell.seconds = now - spell.from
						else
							spell = { bot = ent:Nick (), from = now - WINDOW, seconds = WINDOW, pos = PlainPoint (pos), area = AreaAt (pos) }
							run.stuck [ent] = spell
							run.spells [#run.spells + 1] = spell
						end
					else
						run.stuck [ent] = nil
					end
				end
			end
		end
	end
end

local function SampleCounts (run, war)
	local enlisted, alive, walking = 0, 0, 0
	for ent in pairs (war.soldiers) do
		if IsValid (ent) and ent:IsPlayer () then
			enlisted = enlisted + 1
			if ent:Alive () then
				alive = alive + 1
				if Walking (war:Enlistment (ent).soldier) then walking = walking + 1 end
			end
		end
	end
	run.counts [#run.counts + 1] = { enlisted = enlisted, alive = alive, walking = walking, bots = #player.GetBots () }
end

function Watch.Stop ()
	local run = Watch.run
	if not run or run.done then return end
	timer.Remove (SAMPLE_TIMER)
	timer.Remove (WINDOW_TIMER)
	hook.Remove ("PlayerDeath", DEATH_HOOK)
	hook.Remove ("Tick",        FOLLOW_HOOK)
	run.restore ()
	run.elapsed = CurTime () - run.started
	run.done = true
end

function Watch.Start (seconds)
	if Watch.run and not Watch.run.done then return "a window is open" end
	local war = battle_brawlers.FindDirector ()
	if not (war and battle_brawlers.IsRunning ()) then return "no war is running" end
	local run =
	{
		started = CurTime (),
		-- the switch is gone (the engine's follower is the only one): 1 where there is none to read
		follow = GetConVar ("ns_bots_follow_engine") and GetConVar ("ns_bots_follow_engine"):GetInt () or 1,
		recoveries = {},
		walkStalled = 0,
		stalls = {},
		engineStuck = {},
		routeFailed = 0,
		spells = {},
		deaths = {},
		counts = {},
		history = {},
		-- each bot's followed path as of the last tick it was valid: what its follower was at
		following = {},
		stuck = {}
	}
	Watch.run = run
	local port = nextbot2.player.Get (BOT_CLASS).warPort
	local Recover, WalkStalled, RouteFailed = rawget (war, "Recover"), port.WalkStalled, port.RouteFailed
	local recover = war.Recover
	war.Recover = function (self, ent, entry, reason, pos)
		local at = ent:GetPos ()
		run.recoveries [#run.recoveries + 1] =
		{
			bot = ent:IsPlayer () and ent:Nick () or tostring (ent),
			reason = reason,
			pos = PlainPoint (at),
			area = AreaAt (at),
			at = CurTime () - run.started
		}
		return recover (self, ent, entry, reason, pos)
	end
	port.WalkStalled = function (self)
		run.walkStalled = run.walkStalled + 1
		-- where, how far from where it is sent, and how its path's end stood to that
		local at, goal, last = self.ent:GetPos (), self:Driving (), self.followEnd
		local stalls = run.stalls
		if #stalls < STALLS_KEPT then
			stalls [#stalls + 1] =
			{
				bot = self.ent:Nick (),
				pos = PlainPoint (at),
				area = AreaAt (at),
				goal = goal and { math.Round (goal.x), math.Round (goal.y), math.Round (goal.z) } or nil,
				range = goal and math.Round (math.sqrt ((at.x - goal.x) ^ 2 + (at.y - goal.y) ^ 2)) or nil,
				rise = goal and math.Round (goal.z - at.z) or nil,
				canWalk = goal and self:CanWalkTo (goal) or nil,
				endRange = last and math.Round (math.sqrt ((at.x - last.x) ^ 2 + (at.y - last.y) ^ 2)) or nil,
				endRise = last and math.Round (last.z - at.z) or nil,
				before = run.following [self.ent],
				planning = self.plan ~= nil,
				at = CurTime () - run.started
			}
		end
		return WalkStalled (self)
	end
	local class = nextbot2.player.Get (BOT_CLASS)
	local OnStuck, inherited = rawget (class, "OnStuck"), class.OnStuck
	class.OnStuck = function (self, me)
		local at = me:GetPos ()
		run.engineStuck [#run.engineStuck + 1] = { bot = me:Nick (), pos = PlainPoint (at), area = AreaAt (at) }
		return inherited (self, me)
	end
	port.RouteFailed = function (self)
		run.routeFailed = run.routeFailed + 1
		return RouteFailed (self)
	end
	run.restore = function ()
		war.Recover = Recover
		port.WalkStalled, port.RouteFailed = WalkStalled, RouteFailed
		class.OnStuck = OnStuck
	end
	hook.Add ("PlayerDeath", DEATH_HOOK, function (victim, inflictor, attacker)
		local by
		if attacker == victim then
			by = "itself"
		elseif IsValid (attacker) and (attacker:IsPlayer () or attacker:IsNPC () or attacker:IsNextBot ()) then
			by = "enemy"
		else
			by = IsValid (attacker) and attacker:GetClass () or (IsValid (inflictor) and inflictor:GetClass () or "world")
		end
		local at = victim:GetPos ()
		run.deaths [#run.deaths + 1] = { bot = victim:Nick (), by = by, pos = PlainPoint (at), area = AreaAt (at) }
	end)
	hook.Add ("Tick", FOLLOW_HOOK, function ()
		for ent in pairs (war.soldiers) do
			local soldier = IsValid (ent) and ent:IsPlayer () and war:Enlistment (ent).soldier
			local path = soldier and soldier.followPath
			if path and path:IsValid () then
				local goal, last, at = path:GetCurrentGoal (), path:LastSegment (), ent:GetPos ()
				run.following [ent] =
				{
					goalType = goal and goal.type,
					goalRange = goal and math.Round (at:Distance2D (goal.pos)),
					goalRise = goal and math.Round (goal.pos.z - at.z),
					goalIsLast = goal and last and goal.pos == last.pos,
					lastRange = last and math.Round (at:Distance2D (last.pos)),
					age = math.Round (path:GetAge (), 2),
					onGround = ent:OnGround (),
					sent = soldier.following == true
				}
			end
		end
	end)
	timer.Create (SAMPLE_TIMER, SAMPLE, 0, function ()
		local now = CurTime ()
		SampleStuck (run, war, now)
		SampleCounts (run, war)
	end)
	timer.Create (WINDOW_TIMER, seconds, 1, Watch.Stop)
	return string.format ("watching %d s, follow %d", seconds, run.follow)
end

function Watch.Data ()
	local run = Watch.run
	if not run or not run.done then
		return util.TableToJSON ({ error = run and "watching" or "no window was watched" })
	end
	return util.TableToJSON (
		{
			follow = run.follow,
			elapsed = run.elapsed,
			recoveries = run.recoveries,
			walkStalled = run.walkStalled,
			stalls = run.stalls,
			engineStuck = run.engineStuck,
			routeFailed = run.routeFailed,
			spells = run.spells,
			deaths = run.deaths,
			counts = run.counts
		}
	)
end

return "WarWatch defined"
