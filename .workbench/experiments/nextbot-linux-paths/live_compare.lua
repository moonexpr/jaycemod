-- Slice 6's live acceptance (items 3 and 4): engine.ComputePath against GMod's own Path:Compute
-- priced by the Lua cost, and the native cost (path_cost.New, its direct reads) against the Lua
-- cost, link by link and path by path. Run on the server with lua_run; it spawns one
-- npc_pathfollower, moves it to each start, and leaves its results in NS_SLICE6 (read them with
-- live_read.lua). It removes the follower when done.

local SEED = 6
local STARTS = 8
local GOALS_PER_START = 4
-- seconds a move is given before the follower's last known area is read
local SETTLE = 0.5
-- a goal no mesh is near: GetNearestNavArea finds none, so the goal's ground is asked
local OFF_MESH = Vector (30000, 30000, 30000)

NS_SLICE6 = { status = "running" }
local out = NS_SLICE6

local function Ids (path)
	local ids, kinds, points = {}, {}, {}
	for i, segment in ipairs (path:GetAllSegments () or {}) do
		ids [i] = IsValid (segment.area) and segment.area:GetID () or 0
		kinds [i] = segment.type
		points [i] = segment.pos
	end
	return ids, kinds, points
end

local function Same (a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a [i] ~= b [i] then return false end
	end
	return true
end

local function SamePoints (a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a [i]:DistToSqr (b [i]) > 1e-4 then return false end
	end
	return true
end

-- The route's cost: its last area's cost so far, read right after its search.
local function Cost (ids)
	local area = navmesh.GetNavAreaByID (ids [#ids] or 0)
	return IsValid (area) and area:GetCostSoFar () or nil
end

-- The areas reachable from `start` by any link (the mesh's own component).
local function Component (start)
	local seen, queue = { [start:GetID ()] = true }, { start }
	local head = 1
	while queue [head] do
		local area = queue [head]
		head = head + 1
		for _, next in ipairs (area:GetAdjacentAreas ()) do
			if not seen [next:GetID ()] then
				seen [next:GetID ()] = true
				queue [#queue + 1] = next
			end
		end
		for _, ladder in ipairs (area:GetLadders ()) do
			for _, next in ipairs ({ ladder:GetTopForwardArea (), ladder:GetTopLeftArea (),
				ladder:GetTopRightArea (), ladder:GetTopBehindArea (), ladder:GetBottomArea () }) do
					if IsValid (next) and not seen [next:GetID ()] then
						seen [next:GetID ()] = true
						queue [#queue + 1] = next
					end
				end
		end
	end
	return seen
end

-- The pairs: spread starts with random goals, then the links that drop, jump and climb a
-- ladder, an area out of the start's component and a goal off the mesh.
local function Pairs ()
	math.randomseed (SEED)
	local areas = navmesh.GetAllNavAreas ()
	table.sort (areas, function (a, b) return a:GetID () < b:GetID () end)
	local roomy = {}
	for _, area in ipairs (areas) do
		if area:GetSizeX () >= 40 and area:GetSizeY () >= 40 and not area:IsUnderwater () then
			roomy [#roomy + 1] = area
		end
	end
	local biggest, best = nil, 0
	for i = 1, 5 do
		local area = roomy [math.random (#roomy)]
		local reach = table.Count (Component (area))
		if reach > best then biggest, best = area, reach end
	end
	local main = Component (biggest)
	local inMain = {}
	for _, area in ipairs (roomy) do
		if main [area:GetID ()] then inMain [#inMain + 1] = area end
	end
	local list = {}
	for s = 1, STARTS do
		local start = inMain [math.floor ((s - 0.5) * #inMain / STARTS) + 1]
		for g = 1, GOALS_PER_START do
			local goal = inMain [math.random (#inMain)]
			list [#list + 1] = { start = start, goal = goal:GetCenter (), kind = "random" }
		end
	end
	local drops, jumps, ladders, outside = 0, 0, 0, nil
	for _, area in ipairs (areas) do
		if main [area:GetID ()] then
			for _, next in ipairs (area:GetAdjacentAreas ()) do
				local rise = area:ComputeAdjacentConnectionHeightChange (next)
				if drops < 3 and rise < -80 and rise > -200 then
					drops = drops + 1
					list [#list + 1] = { start = area, goal = next:GetCenter (), kind = "drop" }
				elseif jumps < 3 and rise > 24 and rise < 56 then
					jumps = jumps + 1
					list [#list + 1] = { start = area, goal = next:GetCenter (), kind = "jump" }
				end
			end
		elseif not outside and area:GetSizeX () >= 25 then
			outside = area
		end
		-- a map's ladders, wherever they are (gm_construct's one is off the main component)
		for _, ladder in ipairs (area:GetLadders ()) do
			local top = ladder:GetTopForwardArea ()
			local bottom = ladder:GetBottomArea ()
			if ladders < 3 and IsValid (top) and IsValid (bottom) and bottom == area then
				ladders = ladders + 1
				list [#list + 1] = { start = bottom, goal = top:GetCenter (), kind = "ladder up" }
				list [#list + 1] = { start = top, goal = bottom:GetCenter (), kind = "ladder down" }
			end
		end
	end
	if outside then
		list [#list + 1] = { start = inMain [1], goal = outside:GetCenter (), kind = "unreachable" }
	end
	list [#list + 1] = { start = inMain [2], goal = OFF_MESH, kind = "off mesh" }
	return list, #inMain
end

-- Item 4's first half: every link's price, the native's (direct reads) against Lua's.
local function Steps (bot)
	local native = nextbot2.locomotion.path_cost.New (bot:PathCostSpec ())
	local lua = bot:GetPathGenerator ()
	local steps, differ, largest, refusedAlike = 0, 0, 0, 0
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		local links = {}
		for _, next in ipairs (area:GetAdjacentAreas ()) do
			links [#links + 1] = { next, nil, area:GetCenter ():Distance (next:GetCenter ()) }
			links [#links + 1] = { next, nil, -1 }
		end
		for _, ladder in ipairs (area:GetLadders ()) do
			local top = ladder:GetTopForwardArea ()
			if IsValid (top) and top ~= area then links [#links + 1] = { top, ladder, -1 } end
			local bottom = ladder:GetBottomArea ()
			if IsValid (bottom) and bottom ~= area then links [#links + 1] = { bottom, ladder, -1 } end
		end
		for _, link in ipairs (links) do
			local a = native (link [1], area, link [2], nil, link [3])
			local b = lua (link [1], area, link [2], nil, link [3])
			steps = steps + 1
			if a < 0 and b < 0 then
				refusedAlike = refusedAlike + 1
			else
				local d = math.abs (a - b)
				if d > largest then largest = d end
				if d > 1e-3 * math.max (1, math.abs (b)) then differ = differ + 1 end
			end
		end
	end
	return { steps = steps, differ = differ, largest = largest, refusedAlike = refusedAlike }
end

local function Compare (bot, pair)
	local engine = nextbot2.engine
	local lua, native, engined = Path ("Follow"), Path ("Follow"), Path ("Follow")
	local began = SysTime ()
	local luaFound = lua:Compute (bot, pair.goal, bot:GetPathGenerator ())
	local luaTime = SysTime () - began
	local luaIds, luaKinds, luaPoints = Ids (lua)
	local luaCost = Cost (luaIds)
	native:Compute (bot, pair.goal, nextbot2.locomotion.path_cost.New (bot:PathCostSpec ()))
	local nativeIds = Ids (native)
	local nativeCost = Cost (nativeIds)
	began = SysTime ()
	local found = engine.ComputePath (engined, bot, pair.goal, bot:NativePathSpec ())
	local engineTime = SysTime () - began
	local ids, kinds, points = Ids (engined)
	local cost = Cost (ids)
	local moves = {}
	for _, kind in ipairs (luaKinds) do moves [kind] = true end
	return
	{
		kind = pair.kind,
		start = pair.start:GetID (),
		goal = tostring (pair.goal),
		segments = #luaIds,
		moves = table.concat (table.GetKeys (moves), ","),
		luaFound = luaFound,
		found = found,
		areas = Same (luaIds, ids),
		whole = Same (luaKinds, kinds) and SamePoints (luaPoints, points),
		nativeAreas = Same (luaIds, nativeIds),
		luaCost = luaCost,
		cost = cost,
		nativeCost = nativeCost,
		luaMs = luaTime * 1000,
		engineMs = engineTime * 1000,
		luaIds = not Same (luaIds, ids) and table.concat (luaIds, " ") or nil,
		ids = not Same (luaIds, ids) and table.concat (ids, " ") or nil
	}
end

local bot = ents.Create ("npc_pathfollower")
local list, roomy = Pairs ()
bot:SetPos (list [1].start:GetCenter () + Vector (0, 0, 4))
bot:Spawn ()
out.pairs, out.roomy, out.results = #list, roomy, {}

local index = 0
local function Next ()
	if not IsValid (bot) then
		out.status = "bot gone"
		return
	end
	if index > 0 then
		local ok, result = pcall (Compare, bot, list [index])
		out.results [index] = ok and result or { kind = list [index].kind, error = result }
	end
	index = index + 1
	local pair = list [index]
	if not pair then
		local ok, steps = pcall (Steps, bot)
		out.steps = ok and steps or { error = steps }
		bot:Remove ()
		out.status = "done"
		return
	end
	bot:SetPos (pair.start:GetCenter () + Vector (0, 0, 4))
	timer.Simple (SETTLE, function ()
		if IsValid (bot) and bot:GetLastKnownArea () ~= pair.start then
			pair.start = IsValid (bot:GetLastKnownArea ()) and bot:GetLastKnownArea () or pair.start
		end
		Next ()
	end)
end
timer.Simple (SETTLE, Next)
return "started " .. #list .. " pairs"
