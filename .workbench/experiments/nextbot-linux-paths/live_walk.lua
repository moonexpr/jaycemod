-- Slice 6's live acceptance (item 5): an npc_pathfollower given a task (GiveTask: a follower
-- made by the console starts in PathTask, which SetGoal does not reach) walks the longest route
-- live_compare.lua found to its goal, its paths computed by engine.ComputePath (counted by a
-- wrapper put back when it is done). Results in NS_SLICE6_WALK (read with live_walk_read.lua),
-- with the task's own report.

-- seconds it has to arrive (the task's own nearness, sv_task ARRIVE, counts as there)
local TIMEOUT = 90

local longest
for _, result in ipairs (NS_SLICE6 and NS_SLICE6.results or {}) do
	if result.found and (not longest or result.segments > longest.segments) then longest = result end
end
if not longest then return "run live_compare.lua first" end

local engine = nextbot2.engine
local compute = engine.ComputePath
local walk = { status = "walking", calls = 0, found = 0, segments = longest.segments }
NS_SLICE6_WALK = walk
engine.ComputePath = function (...)
	walk.calls = walk.calls + 1
	local found = compute (...)
	if found then walk.found = walk.found + 1 end
	return found
end

local start = navmesh.GetNavAreaByID (longest.start):GetCenter ()
local goal = Vector (longest.goal)
local bot = ents.Create ("npc_pathfollower")
bot:SetPos (start + Vector (0, 0, 4))
bot:Spawn ()
walk.start, walk.goal = tostring (start), tostring (goal)
walk.straight = start:Distance (goal)
local began = CurTime ()

local function Finish (status)
	engine.ComputePath = compute
	walk.status = status
	walk.seconds = CurTime () - began
	walk.distance = IsValid (bot) and bot:GetPos ():Distance (goal) or nil
	walk.final = IsValid (bot) and tostring (bot:GetPos ()) or nil
	if IsValid (bot) then bot:Remove () end
	timer.Remove ("ns_slice6_walk")
end

hook.Add ("NSPathFollowerDone", "ns_slice6_walk", function (follower, report)
	if follower ~= bot then return end
	hook.Remove ("NSPathFollowerDone", "ns_slice6_walk")
	walk.report = { status = report.status, seconds = report.seconds, distance = report.distance }
	walk.final = tostring (follower:GetPos ())
	walk.distance = follower:GetPos ():Distance (goal)
	walk.seconds = CurTime () - began
	engine.ComputePath = compute
	walk.status = report.status or "done"
	timer.Remove ("ns_slice6_walk")
end)

timer.Simple (0.5, function ()
	if not IsValid (bot) then return Finish ("bot gone") end
	bot:GiveTask (goal, TIMEOUT)
	-- a guard: the task reports itself; this only puts the wrapper back if it never does
	timer.Create ("ns_slice6_walk", 1, 0, function ()
		if walk.status ~= "walking" then return timer.Remove ("ns_slice6_walk") end
		if not IsValid (bot) then return Finish ("bot gone") end
		if CurTime () - began > TIMEOUT + 10 then return Finish ("timed out") end
	end)
end)
return "walking " .. longest.segments .. " segments, " .. math.floor (walk.straight) .. " units straight"
