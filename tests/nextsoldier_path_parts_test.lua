-- The props' parts in a NextBot's path cost (docs/navgenplus-obstacles-plan.md §3, step 4): a
-- route enters and leaves a judged area by links of one component, its start's area left by the
-- start's component, its goal's entered by the goal's. Both costs, the native path_cost and its
-- Lua twin (base_nextbot2's PricedInLua), are run under a search as the engine runs it
-- (NavAreaBuildPath: one parent an area, re-parented when a cheaper way turns up, a closed area
-- reopened), and held to each other search by search; then the check on the finished route
-- (RouteBreak) and the search again (Checked).
local T = dofile ("tests/harness.lua")
T.native ("nextbot2")
local Native = nextbot2.locomotion.path_cost
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")
local NavSearch = graph.meshsearch
local Link, ANY = NavSearch.Link, NavSearch.ANY
local NORTH, EAST, SOUTH, WEST = NavSearch.GO_NORTH, NavSearch.GO_EAST, NavSearch.GO_SOUTH, NavSearch.GO_WEST
local UP, DOWN = NavSearch.GO_LADDER_UP, NavSearch.GO_LADDER_DOWN
local REVERSE = { [0] = 2, 3, 0, 1, 5, 4, 6, 8, 7 }

local function Vec (x, y, z)
	return
	{
		x = x, y = y, z = z,
		Distance = function (self, other)
			local dx, dy, dz = self.x - other.x, self.y - other.y, self.z - other.z
			return math.sqrt (dx * dx + dy * dy + dz * dz)
		end
	}
end

-- A mesh of fake areas as the engine hands them to a cost: ids, centres, the search's cost so
-- far, parent and how it was reached, and the sides they are joined at. places: id -> { x, y };
-- links: { from, to, how }s, each one way; ladders: { bottom, top, length }s.
local function Mesh (places, links, ladders)
	local mesh = { areas = {}, ladders = {} }
	for id, at in pairs (places) do
		local area = { id = id, center = Vec (at [1], at [2], 0), connect = {}, soFar = 0 }
		for how = NORTH, WEST do area.connect [how] = {} end
		function area:IsValid () return true end
		function area:GetID () return self.id end
		function area:GetCenter () return self.center end
		function area:GetCostSoFar () return self.soFar end
		function area:ComputeAdjacentConnectionHeightChange () return 0 end
		function area:GetParent () return self.parent end
		function area:GetParentHow () return self.parentHow end
		function area:IsConnectedAtSide (other, how)
			for _, joined in ipairs (self.connect [how]) do
				if joined == other then return true end
			end
			return false
		end
		mesh.areas [id] = area
	end
	for _, link in ipairs (links) do
		local list = mesh.areas [link [1]].connect [link [3]]
		list [#list + 1] = mesh.areas [link [2]]
	end
	for _, l in ipairs (ladders or {}) do
		local ladder = { bottom = mesh.areas [l [1]], top = mesh.areas [l [2]], length = l [3] }
		function ladder:IsValid () return true end
		function ladder:GetBottomArea () return self.bottom end
		function ladder:GetLength () return self.length end
		mesh.ladders [#mesh.ladders + 1] = ladder
	end
	return mesh
end

-- Two-way links: { a, b, how } lays a -> b by how and b -> a the way back.
local function Both (list)
	local out = {}
	for _, l in ipairs (list) do
		out [#out + 1] = { l [1], l [2], l [3] }
		out [#out + 1] = { l [2], l [1], REVERSE [l [3]] }
	end
	return out
end

-- The engine's search (NavAreaBuildPath, nav_pathfind.h) over a fake mesh: A* on the cost so
-- far plus the straight distance to the goal, one parent an area, an area reached cheaper
-- re-parented and reopened, closed or not; its neighbours by side, north to west, then its
-- ladders. -> found, the route's segments ({ area, how }, from the goal or the closest area back
-- along the parents as they stand at the end), and how many times an expanded area was
-- re-parented.
local function Search (mesh, start, goal, cost)
	for _, area in pairs (mesh.areas) do
		area.parent, area.parentHow, area.soFar, area.total, area.open, area.closed = nil, nil, 0, 0, false, false
	end
	local goalPos = goal.center
	local reparented, order = 0, 0
	local function Segments (last)
		local segments, area = {}, last
		while area do
			table.insert (segments, 1, { area = area, how = area.parentHow })
			area = area.parent
		end
		return segments
	end
	if start == goal then return true, Segments (start), 0 end
	local init = cost (start, nil, nil, nil, -1)
	if init < 0 then return false, {}, 0 end
	start.soFar, start.total, start.open = init, init + start.center:Distance (goalPos), true
	order = order + 1
	start.order = order
	local closest, closestDistance = start, start.center:Distance (goalPos)
	while true do
		local area
		for _, a in pairs (mesh.areas) do
			if a.open and (area == nil or a.total < area.total or a.total == area.total and a.order < area.order) then
				area = a
			end
		end
		if area == nil then return false, Segments (closest), reparented end
		area.open = false
		if area == goal then return true, Segments (goal), reparented end
		local tries = {}
		for how = NORTH, WEST do
			for _, other in ipairs (area.connect [how]) do tries [#tries + 1] = { other, how } end
		end
		for _, ladder in ipairs (mesh.ladders) do
			if ladder.bottom == area then tries [#tries + 1] = { ladder.top, UP, ladder } end
			if ladder.top == area then tries [#tries + 1] = { ladder.bottom, DOWN, ladder } end
		end
		for _, try in ipairs (tries) do
			local other, how, ladder = try [1], try [2], try [3]
			if other ~= area and other ~= area.parent then
				local price = cost (other, area, ladder, nil, -1)
				if price >= 0 and not ((other.open or other.closed) and other.soFar <= price) then
					if other.closed then reparented = reparented + 1 end
					other.parent, other.parentHow, other.soFar = area, how, price
					local distance = other.center:Distance (goalPos)
					other.total, other.closed, other.open = price + distance, false, true
					order = order + 1
					other.order = order
					if distance < closestDistance then closest, closestDistance = other, distance end
				end
			end
		end
		area.closed = true
	end
end

local LIMITS = { jumpHeight = 64, deathDropHeight = 200 }

-- A path cost's spec: the base rule's limits and fields.
local function Spec (fields)
	local spec = { jumpHeight = LIMITS.jumpHeight, deathDropHeight = LIMITS.deathDropHeight }
	for key, value in pairs (fields or {}) do spec [key] = value end
	return spec
end

-- The route's area ids, "found 1 2 3" or "failed 1 2".
local function Said (found, segments)
	local words = { found and "found" or "failed" }
	for _, step in ipairs (Locomotion.PartsRoute (segments)) do words [#words + 1] = step.id end
	return table.concat (words, " ")
end

-- One search from start to goal under the spec, by the native and by its twin, held alike:
-- what both said.
local function Run (mesh, start, goal, spec)
	local native = Said (Search (mesh, mesh.areas [start], mesh.areas [goal], Native.New (spec)))
	local lua = Said (Search (mesh, mesh.areas [start], mesh.areas [goal], Locomotion.PricedInLua (spec)))
	T.eq (native, lua, "the native as its Lua twin")
	return lua
end

-- A corridor, west to east: 1, 2, 3, 100 apart; 2 judged.
local LINE = { [1] = { 0, 0 }, [2] = { 100, 0 }, [3] = { 200, 0 } }
local CORRIDOR = Mesh (LINE, Both ({ { 1, 2, EAST }, { 2, 3, EAST } }))

-- 2's judgement: its west link (to 1) and its east (to 3) of the components given.
local function Corridor (west, east)
	return { [2] = { links = { [Link (1, WEST)] = west, [Link (3, EAST)] = east } } }
end

T.test ("with no parts, every route as before", function ()
	T.eq (Run (CORRIDOR, 1, 3, Spec ()), "found 1 2 3")
end)

T.test ("a corridor a prop severs is crossed by no route", function ()
	T.eq (Run (CORRIDOR, 1, 3, Spec ({ parts = Corridor ({ 1 }, { 2 }) })), "failed 1 2")
	T.eq (Run (CORRIDOR, 1, 3, Spec ({ parts = Corridor ({ 1 }, { 1 }) })), "found 1 2 3", "one component")
	T.eq (Run (CORRIDOR, 1, 3, Spec ({ parts = Corridor ({ 1 }, {}) })),    "failed 1 2",  "its east side covered")
	T.eq (Run (CORRIDOR, 3, 1, Spec ({ parts = Corridor ({ 1 }, { 2 }) })), "failed 3 2",  "nor the other way")
end)

T.test ("a start in a severed area leaves by its own half", function ()
	local function From (from, goal)
		return Run (CORRIDOR, 2, goal, Spec ({ parts = Corridor ({ 1 }, { 2 }), start = 2, from = from }))
	end
	T.eq (From (1, 1), "found 2 1")
	T.eq (From (1, 3), "failed 2")
	T.eq (From (2, 3), "found 2 3")
	T.eq (From (ANY, 3), "found 2 3", "ANY: by any link")
	T.eq (From (nil, 1), "found 2 1", "nil: ANY")
end)

-- graph.meshsearch's ANY: a start on no component leaves its area by any link, a covered one too
-- (live, gm_construct: a bot on an area a crate wholly covers was sealed in it, and the engine
-- fell back on a straight line through the crate).
T.test ("a start on no component leaves a wholly covered area by any link", function ()
	local covered = Corridor ({}, {})
	T.eq (Run (CORRIDOR, 2, 3, Spec ({ parts = covered, start = 2, from = ANY })), "found 2 3")
	T.eq (Run (CORRIDOR, 2, 1, Spec ({ parts = covered, start = 2, from = ANY })), "found 2 1", "either way")
	T.eq (Run (CORRIDOR, 1, 3, Spec ({ parts = covered })),                        "failed 1",  "entered by none")
	local spec = { parts = covered, start = 2, from = ANY, goal = 3 }
	T.eq (table.concat ({ Locomotion.RouteBreak (spec, { { id = 2 }, { id = 3, how = EAST } }) }, " "), "", "its check")
end)

T.test ("a goal in a judged area is entered by its own component", function ()
	local function To (to)
		return Run (CORRIDOR, 1, 2, Spec ({ parts = Corridor ({ 1 }, { 2 }), goal = 2, to = to }))
	end
	T.eq (To (1), "found 1 2")
	T.eq (To (2), "failed 1", "its component lies the other side")
	T.eq (To (ANY), "failed 1", "ANY enters no judged goal")
	T.eq (To (nil), "failed 1", "nor nil")
	T.eq (Run (CORRIDOR, 1, 2, Spec ({ parts = Corridor ({ 1 }, { 2 }) })), "found 1 2", "no goal named: no rule")
end)

-- A crossroads: 5 in the middle, judged, 1 north of it, 2 east, 3 south, 4 west; around it 6
-- joins 1 and 2, 7 joins 3 and 4.
local CROSS = Mesh (
	{
		[1] = { 0, 100 }, [2] = { 100, 0 }, [3] = { 0, -100 }, [4] = { -100, 0 }, [5] = { 0, 0 },
		[6] = { 150, 150 }, [7] = { -150, -150 }
	},
	Both (
		{
			{ 5, 1, NORTH }, { 5, 2, EAST }, { 5, 3, SOUTH }, { 5, 4, WEST },
			{ 1, 6, EAST }, { 6, 2, SOUTH }, { 3, 7, WEST }, { 7, 4, NORTH }
		}
	)
)

-- 5's two passages: north with east, south with west.
local PASSAGES =
{
	[5] =
	{
		links =
		{
			[Link (1, NORTH)] = { 1 },
			[Link (2, EAST)]  = { 1 },
			[Link (3, SOUTH)] = { 2 },
			[Link (4, WEST)]  = { 2 }
		}
	}
}

T.test ("across a parted area, the passage its entry is on is taken", function ()
	T.eq (Run (CROSS, 1, 2, Spec ({ parts = PASSAGES })), "found 1 5 2", "one passage")
	T.eq (Run (CROSS, 3, 4, Spec ({ parts = PASSAGES })), "found 3 5 4", "the other")
	T.eq (Run (CROSS, 1, 3, Spec ({ parts = PASSAGES })), "failed 1 5",  "across them, none")
	T.eq (Run (CROSS, 1, 3, Spec ()),                     "found 1 5 3", "with no parts, straight across")
end)

T.test ("a link a judgement leaves unnamed is covered", function ()
	local parts = { [5] = { links = { [Link (1, NORTH)] = { 1 } } } }
	T.eq (Run (CROSS, 1, 2, Spec ({ parts = parts })), "found 1 6 2", "round by 6")
end)

T.test ("a ladder is its own link, up or down", function ()
	-- 1 and 2 joined at a side and by a ladder up from 1; 2 judged: its side joins 3, its
	-- ladder's foot does not
	local mesh = Mesh (
		{ [1] = { 0, 0 }, [2] = { 100, 0 }, [3] = { 200, 0 } },
		Both ({ { 1, 2, EAST }, { 2, 3, EAST } }),
		{ { 1, 2, 10 } }
	)
	local function Parts (ladder)
		return
		{
			[2] = { links = { [Link (1, WEST)] = { 1 }, [Link (1, DOWN)] = { ladder }, [Link (3, EAST)] = { 1 } } }
		}
	end
	-- the ladder is the cheaper way in (10 against 100): taken where its foot leads on
	T.eq (Run (mesh, 1, 3, Spec ({ parts = Parts (1) })), "found 1 2 3")
	-- the known incompleteness (§3): the engine keeps one parent an area, so 2, reached first
	-- by the cheaper ladder whose foot leads nowhere, is never entered by its side, which does;
	-- held so a change to it is seen
	T.eq (Run (mesh, 1, 3, Spec ({ parts = Parts (2) })), "failed 1 2", "the side, dearer, never tried")
	local ladderOnly = Mesh (LINE, Both ({ { 2, 3, EAST } }), { { 1, 2, 10 } })
	T.eq (Run (ladderOnly, 1, 3, Spec ({ parts = Parts (2) })), "failed 1 2",  "by the ladder alone, none")
	T.eq (Run (ladderOnly, 3, 1, Spec ({ parts = Parts (1) })), "found 3 2 1", "and down it")
	T.eq (Run (ladderOnly, 3, 1, Spec ({ parts = Parts (2) })), "failed 3 2")
end)

T.test ("a pair joined at two sides passes by either", function ()
	-- 1 joined to 2 at its east and its north (a bent seam); 2 judged
	local mesh = Mesh (
		{ [1] = { 0, 0 }, [2] = { 100, 0 }, [3] = { 200, 0 } },
		{ { 1, 2, EAST }, { 1, 2, NORTH }, { 2, 1, WEST }, { 2, 1, SOUTH }, { 2, 3, EAST }, { 3, 2, WEST } }
	)
	local parts =
	{
		[2] = { links = { [Link (1, WEST)] = { 2 }, [Link (1, SOUTH)] = { 1 }, [Link (3, EAST)] = { 1 } } }
	}
	T.eq (Run (mesh, 1, 3, Spec ({ parts = parts })), "found 1 2 3")
end)

T.test ("a move the check refused is refused", function ()
	local spec = Spec ({ parts = {}, refused = { [1] = { [5] = true } } })
	T.eq (Run (CROSS, 1, 2, spec), "found 1 6 2")
end)

T.test ("a mode's strategy is gated too: a refused move never reaches it", function ()
	local asked = 0
	local function Cost (area, fromArea)
		asked = asked + 1
		return fromArea:GetCostSoFar () + area:GetCenter ():Distance (fromArea:GetCenter ())
	end
	T.eq (Run (CORRIDOR, 1, 3, Spec ({ cost = Cost, parts = Corridor ({ 1 }, { 2 }) })), "failed 1 2")
	T.eq (asked, 2, "1 -> 2 alone, by each; 2 -> 3 refused before it")
end)

T.test ("spec.parts is a table", function ()
	for _, make in ipairs ({ Native.New, Locomotion.PricedInLua }) do
		local ok, why = pcall (make, Spec ({ parts = 3 }))
		T.eq (ok, false)
		T.eq (tostring (why):find ("spec.parts is a table", 1, true) ~= nil, true, tostring (why))
	end
end)

-- A parted area re-parented after a move out of it was priced: X (5) entered from the north (1)
-- by its first passage, the move east (2) priced and taken; then a preferred way in from the
-- south (8, then 3), cheaper but on the other passage, turns up once X is closed, re-parents X,
-- and leaves 2's parent X: the route comes out south, X, east, across X's two passages. Every
-- area in the prefer_pass (a drop's factor 1/8) but the goal, which an avoid_pass (8) puts
-- behind them all; 9, north-east of 2, is the long way to it.
local REPARENT = Mesh (
	{
		[0] = { 0, 300 }, [1] = { 0, 100 }, [5] = { 0, 0 }, [2] = { 100, 0 }, [10] = { 200, 0 },
		[3] = { 0, -100 }, [8] = { -600, -600 }, [9] = { 100, 300 }
	},
	Both (
		{
			{ 0, 1, SOUTH }, { 1, 5, SOUTH }, { 5, 2, EAST }, { 5, 3, SOUTH }, { 3, 8, WEST },
			{ 8, 0, NORTH }, { 2, 10, EAST }, { 0, 9, EAST }, { 9, 2, SOUTH }
		}
	)
)
local REPARENT_FACTORS = { [1] = 1, [5] = 1 / 8, [2] = 1, [3] = 1 / 8, [8] = 1 / 64, [9] = 4, [10] = 8 }

local function Reparenting (fields)
	return Spec (
		{
			annotations = { closed = {}, factors = REPARENT_FACTORS },
			parts =
			{
				[5] = { links = { [Link (1, NORTH)] = { 1 }, [Link (2, EAST)] = { 1 }, [Link (3, SOUTH)] = { 2 } } }
			},
			refused = fields and fields.refused
		}
	)
end

T.test ("a preferred way in re-parents a judged area after a move out of it was priced", function ()
	local spec = Reparenting ()
	local from, goal = REPARENT.areas [0], REPARENT.areas [10]
	local found, segments, reparented = Search (REPARENT, from, goal, Locomotion.PricedInLua (spec))
	T.eq (reparented > 0, true, "an expanded area re-parented")
	T.eq (Said (found, segments), "found 0 8 3 5 2 10", "the route across X's two passages")
	T.eq (Said (Search (REPARENT, from, goal, Native.New (spec))), "found 0 8 3 5 2 10", "the native's too")
	local out, into = Locomotion.RouteBreak (spec, Locomotion.PartsRoute (segments))
	T.eq (out,  5, "caught by the check: out of X")
	T.eq (into, 2, "into 2")
end)

T.test ("a route the check breaks is searched again, the move refused", function ()
	for _, make in ipairs ({ Native.New, Locomotion.PricedInLua }) do
		local spec, segments = Reparenting (), nil
		local found, rechecks = Locomotion.Checked (
			spec,
			function ()
				local found_
				found_, segments = Search (REPARENT, REPARENT.areas [0], REPARENT.areas [10], make (spec))
				return found_
			end,
			function () return Locomotion.PartsRoute (segments) end
		)
		T.eq (found,    true)
		T.eq (rechecks, 1)
		local stands = select (3, Locomotion.Checked (spec, function () return found end, function () return {} end))
		T.eq (stands,                 nil,              "none stands")
		T.eq (Said (found, segments), "found 0 9 2 10", "the long way, by 9")
		T.eq (spec.refused [5] [2], true)
	end
end)

T.test ("the check gives up past RECHECKS, and on a start and goal apart in one area", function ()
	T.eq (Locomotion.RECHECKS, 3)
	local spec, computes = { parts = Corridor ({ 1 }, { 2 }) }, 0
	local broken = { { id = 1 }, { id = 2, how = EAST }, { id = 3, how = EAST } }
	local found, rechecks, stands = Locomotion.Checked (
		spec,
		function ()
			computes = computes + 1
			return true
		end,
		function () return broken end
	)
	T.eq (found,    false)
	T.eq (rechecks, 3)
	T.eq (stands,   true, "a break stands: its route is no path")
	T.eq (computes, 4,    "once, then three times again")
	T.eq (spec.refused [2] [3], true)
	-- one area, its start's component not its goal's: nothing to refuse, so refused at once
	spec, computes = { parts = Corridor ({ 1 }, { 2 }), start = 2, from = 1, goal = 2, to = 2 }, 0
	local function Count ()
		computes = computes + 1
		return true
	end
	found, rechecks = Locomotion.Checked (spec, Count, function () return { { id = 2 } } end)
	T.eq (found,    false)
	T.eq (rechecks, 0)
	T.eq (computes, 1)
end)

T.test ("the check walks a route's judged areas, entry and exit", function ()
	local spec = { parts = PASSAGES, start = 5, from = 2, goal = 5, to = 1 }
	local function Break (route) return table.concat ({ Locomotion.RouteBreak (spec, route) }, " ") end
	T.eq (Break ({ { id = 1 }, { id = 5, how = SOUTH }, { id = 2, how = EAST } }), "", "one passage")
	T.eq (Break ({ { id = 1 }, { id = 5, how = SOUTH }, { id = 3, how = SOUTH } }), "5 3", "across")
	T.eq (Break ({ { id = 5 }, { id = 2, how = EAST } }), "5 2", "the start's component left by")
	T.eq (Break ({ { id = 5 }, { id = 3, how = SOUTH } }), "", "its own")
	T.eq (Break ({ { id = 3 }, { id = 5, how = NORTH } }), "3 5", "the goal's entered by")
	T.eq (Break ({ { id = 1 }, { id = 5, how = SOUTH } }), "", "its own")
	T.eq (Break ({}), "", "no route")
end)

-- A judged area entered by a covered link: 2 is reached cheapest from 1 by its covered west side,
-- dearer from 4 by its free floor, and left east to 3. Parented by 1, it could leave by nothing,
-- and 4 would never re-parent it (live, ctf_2fort: 364, whose side to 604 a crate covers).
local DETOUR = Mesh (
	{ [1] = { 0, 0 }, [2] = { 100, 0 }, [3] = { 200, 0 }, [4] = { 50, -100 } },
	Both ({ { 1, 2, EAST }, { 2, 3, EAST }, { 1, 4, SOUTH }, { 4, 2, EAST } })
)
local DETOURED = { [2] = { links = { [Link (1, WEST)] = {}, [Link (4, WEST)] = { 1 }, [Link (3, EAST)] = { 1 } } } }

T.test ("no route enters a judged area by a covered link", function ()
	T.eq (Run (DETOUR, 1, 3, Spec ()),                     "found 1 2 3",   "the straight way, with no parts")
	T.eq (Run (DETOUR, 1, 3, Spec ({ parts = DETOURED })), "found 1 4 2 3", "by its free floor")
	T.eq (Run (DETOUR, 3, 1, Spec ({ parts = DETOURED })), "found 3 2 4 1", "and back")
end)

-- Path::Compute's trivial path (BuildTrivialPath): where its search reached no area past the
-- start, the start's area and the goal's nearest, both crossed NUM_TRAVERSE_TYPES, a straight
-- line by no link (live, gm_construct: a start the props sealed, 885 to 680).
local NO_LINK = NavSearch.TRAVERSE_TYPES

T.test ("the engine's trivial path crosses no link: a break that stands", function ()
	local spec = { parts = PASSAGES, start = 5, from = 2, goal = 2, to = ANY }
	local function Break (route) return table.concat ({ Locomotion.RouteBreak (spec, route) }, " ") end
	T.eq (Break ({ { id = 5, how = NO_LINK }, { id = 2, how = NO_LINK } }), "5", "out of a judged start")
	T.eq (Break ({ { id = 1, how = NO_LINK }, { id = 2, how = NO_LINK } }), "1", "between areas unjudged")
	T.eq (Break ({ { id = 5, how = NO_LINK } }), "", "within the start's area, its own component")
	local computes = 0
	local found, rechecks, broken = Locomotion.Checked (spec,
		function ()
			computes = computes + 1
			return false
		end,
		function () return { { id = 5, how = NO_LINK }, { id = 2, how = NO_LINK } } end)
	T.eq (found,    false)
	T.eq (rechecks, 0)
	T.eq (broken,   true)
	T.eq (computes, 1, "no move to refuse, so no search again")
end)

T.test ("a path's segments read as a route, one an area", function ()
	local A, B = CORRIDOR.areas [1], CORRIDOR.areas [2]
	local segments = { { area = A }, { area = B, how = EAST }, { area = B, how = EAST }, { area = nil } }
	local route = Locomotion.PartsRoute (segments)
	T.eq (#route,        2)
	T.eq (route [2].id,  2)
	T.eq (route [2].how, EAST)
end)

T.finish ()
