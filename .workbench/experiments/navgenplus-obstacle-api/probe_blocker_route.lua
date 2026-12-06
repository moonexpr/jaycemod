-- NavGen+ obstacles, the blocker route probe: whether the engine's own search routes into a
-- func_nav_blocker's areas, the blocker on and off, beside what Lua's IsBlocked reads. For each
-- blocker: a goal area under it, a start area beside it not under any, a bare NextBot at the
-- start, and the default Path:Compute to the goal's centre, its route's last area read; as found,
-- after BlockNav, after UnblockNav, with a Lua MarkAsBlocked on the goal (the control: a block
-- the search is known to refuse, or not), and with the blocker put back on. A bot has no nav area
-- until it has thought once, so the routes are computed a second on; the answer is in
-- NAVGENPLUS_BLOCKER_ROUTE (JSON, nil until ready).
local CLASS = "navgenplus_probe_bot"
if not scripted_ents.GetStored (CLASS) then
	scripted_ents.Register (
		{
			Base = "base_nextbot", Type = "nextbot",
			Initialize = function (self) self:SetModel ("models/player/kleiner.mdl") end,
			RunBehaviour = function (self) while true do coroutine.yield () end end
		},
		CLASS
	)
end
local NAV_BLOCKER = 0x80000000

local function AreasIn (ent)
	local mins, maxs = ent:WorldSpaceAABB ()
	local set = {}
	for _, area in ipairs (navmesh.FindInBox (mins, maxs)) do set [area:GetID ()] = area end
	return set
end

local under = {}
for _, blocker in ipairs (ents.FindByClass ("func_nav_blocker")) do
	for id in pairs (AreasIn (blocker)) do under [id] = true end
end

local function Route (bot, goal)
	local path = Path ("Follow")
	local ok = path:Compute (bot, goal:GetCenter ())
	local segments = path:GetAllSegments () or {}
	local last = segments [#segments]
	local lastArea = last and last.area
	return
	{
		computed = ok == true, valid = path:IsValid (), segments = #segments,
		lastArea = IsValid (lastArea) and lastArea:GetID () or nil,
		reaches = IsValid (lastArea) and lastArea == goal,
		goalReadsBlocked = goal:IsBlocked (), goalHasBlockerFlag = bit.band (goal:GetAttributes (), NAV_BLOCKER) ~= 0
	}
end

local report = { map = game.GetMap (), blockers = {} }
local runs = {}
for _, blocker in ipairs (ents.FindByClass ("func_nav_blocker")) do
	local areas = AreasIn (blocker)
	-- the goal: the blocker's largest area; the start: an area beside one of its areas, under none
	local goal, start
	for _, area in pairs (areas) do
		if not goal or area:GetSizeX () * area:GetSizeY () > goal:GetSizeX () * goal:GetSizeY () then goal = area end
	end
	for _, area in pairs (areas) do
		for _, near in ipairs (area:GetAdjacentAreas ()) do
			if not start and not under [near:GetID ()] then start = near end
		end
	end
	local row = { index = blocker:EntIndex (), areas = table.Count (areas) }
	if goal and start then
		row.goal, row.start = goal:GetID (), start:GetID ()
		local bot = ents.Create (CLASS)
		bot:SetPos (start:GetCenter () + Vector (0, 0, 8))
		bot:Spawn ()
		runs [#runs + 1] = { row = row, bot = bot, blocker = blocker, goal = goal }
	else
		row.skipped = "no start beside it under no blocker"
	end
	report.blockers [#report.blockers + 1] = row
end
NAVGENPLUS_BLOCKER_ROUTE = nil
timer.Simple (1, function ()
	for _, run in ipairs (runs) do
		local row, bot, blocker, goal = run.row, run.bot, run.blocker, run.goal
		row.botArea = IsValid (bot:GetLastKnownArea ()) and bot:GetLastKnownArea ():GetID () or nil
		row.asFound = Route (bot, goal)
		blocker:Input ("BlockNav")
		row.afterBlockNav = Route (bot, goal)
		blocker:Input ("UnblockNav")
		row.afterUnblockNav = Route (bot, goal)
		goal:MarkAsBlocked ()
		row.luaBlockOnGoal = Route (bot, goal)
		goal:MarkAsUnblocked ()
		blocker:Input ("BlockNav")
		row.blockerBackOn = Route (bot, goal)
		bot:Remove ()
	end
	NAVGENPLUS_BLOCKER_ROUTE = util.TableToJSON (report)
end)
return "routes computed in 1 s: NAVGENPLUS_BLOCKER_ROUTE"
