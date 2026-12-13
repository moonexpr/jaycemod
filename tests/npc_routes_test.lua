-- The npc controller's routes (features/npc/sv_routes.lua): the whole-mesh searches the war's
-- planners ask (lanes, setup gates) on the navsearch snapshot, and the bosses' path cost. Over
-- fakes of the nav mesh and of wetsands.navsearch, which keep what they were asked.
local T = dofile ("tests/harness.lua")

local SOURCE = T.ROOT .. "features/npc/sv_routes.lua"
local Pathfinder = graph.pathfinder
local RED = 2

local function Area (id)
	local area = { id = id }
	function area:GetID () return self.id end
	function area:GetCenter () return { x = id * 100, y = 0, z = 0 } end
	return area
end

-- The controller's part run among fakes: a mesh of ten areas, the navsearch module (Told and
-- Calculator answer what they were given; New a search found in one step along route), and the
-- blockers' answers the part reads of its controller.
local function World ()
	local world = { now = 7, told = {}, calculated = {}, searched = {}, route = { 1, 2, 3 }, refreshed = 0 }
	local areas = {}
	for id = 1, 10 do areas [id] = Area (id) end
	world.closed, world.rooms, world.uncrossable = { [RED] = { [4] = true } }, { [5] = 3 }, { [1] = { [2] = true } }
	local clock = { Now = function () return 0 end }
	local controller =
	{
		searches = list.schedule.New (clock),
		pathWatch = {},
		searchKnown = setmetatable ({}, { __mode = "k" }),
		centers = {},
		neighbors = {},
		ladders = {},
		navMesh = "the snapshot",
		navUncrossable = world.uncrossable,
		navMeshGeneration = 0
	}
	function controller:RefreshBlockers () world.refreshed = world.refreshed + 1 end
	function controller:ClosedFor (team, ignoreBlockers)
		world.ignored = ignoreBlockers
		world.closed [team] = world.closed [team] or {}
		return world.closed [team]
	end
	function controller:SpawnRooms () return world.rooms end
	world.controller = controller
	world.env = setmetatable (
		{
			WS =
			{
				TEAM_UNASSIGNED = 0,
				require = T.require,
				NavLinkCrossable = function () return true end,
				TeamNumber = function (ent) return ent.team end
			},
			wetsands =
			{
				path = wetsands.path,
				navsearch =
				{
					Told = function (mesh, told)
						local known = { mesh = mesh, told = told }
						world.told [#world.told + 1] = known
						return known
					end,
					Calculator = function (known, strategy, limits, bot)
						local asked = { known = known, strategy = strategy, limits = limits, bot = bot, now = bot.now }
						world.calculated [#world.calculated + 1] = asked
						return function (...)
							asked.calls = (asked.calls or 0) + 1
							return 42
						end
					end,
					New = function (mesh, strategy, limits, bot, start, goal, goalPos, maxExpanded, known, rules)
						local search =
						{
							mesh = mesh, strategy = strategy, limits = limits, bot = bot, start = start, goal = goal,
							goalPos = goalPos, maxExpanded = maxExpanded, known = known, rules = rules,
							status = Pathfinder.RUNNING, steps = {}
						}
						function search:Step (budget)
							self.steps [#self.steps + 1] = budget
							self.status = Pathfinder.FOUND
							return self.status
						end
						function search:Route () return world.route end
						world.searched [#world.searched + 1] = search
						return search
					end
				}
			},
			graph =
			{
				pathfinder = setmetatable ({ New = function () error ("the Lua pathfinder asked for a route") end },
					{ __index = Pathfinder })
			},
			navmesh =
			{
				GetNearestNavArea = function (pos) return areas [pos.area] end,
				GetNavAreaByID = function (id) return areas [id] end,
				GetNavAreaCount = function () return #areas end
			},
			IsValid = function (value) return value ~= nil end,
			CurTime = function () return world.now end,
			SysTime = function () return 0 end
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), world.env) (controller)
	-- a request from area 1 to area 3, answered into world.done
	function world:Request (fields)
		local request =
		{
			from = { area = 1 },
			to = { area = 3 },
			strategy = "a strategy",
			limits = "its limits",
			bot = { entIndex = 9, team = RED },
			onDone = function (route, found) world.done = { route = route, found = found } end
		}
		for key, value in pairs (fields or {}) do request [key] = value end
		controller:RequestRoute (request)
		controller.searches:Run (1)
		return request, self.searched [#self.searched]
	end
	return world
end

T.test ("a route is searched for on the mesh snapshot, told what is closed to its team and the spawn rooms", function ()
	local world = World ()
	local request, search = world:Request ()
	T.eq (world.refreshed,               1,                  "the blockers looked at first")
	T.eq (search.mesh,                   "the snapshot",     "the snapshot")
	T.eq (search.strategy,               "a strategy",       "priced by the request's strategy")
	T.eq (search.limits,                 "its limits",       "at its limits")
	T.eq (search.bot,                    request.bot,        "for its bot")
	T.eq (search.start,                  1,                  "from the area it starts in")
	T.eq (search.goal,                   3,                  "to its goal's")
	T.eq (search.goalPos,                request.to,         "estimated to the goal itself")
	T.eq (search.known.told.closed,      world.closed [RED], "the areas closed to its team")
	T.eq (search.known.told.rooms,       world.rooms,        "the spawn rooms")
	T.eq (search.rules.traversable,      nil,                "no Lua asked an area")
	T.eq (search.rules.crossable,        nil,                "nor a link")
	T.eq (#world.done.route,             3,                  "answered with its areas")
	T.eq (world.done.route [2]:GetID (), 2,                  "in order")
	T.eq (world.done.found,              true,               "and that it reached its goal")
end)

T.test ("a request that crosses by the map's own rule is told the links the snapshot gathered", function ()
	local world = World ()
	local _, walking = world:Request ()
	T.eq (walking.known.told.uncrossable, nil, "a walker asked no crossing rule is told none")
	local _, crossing = world:Request ({ crossable = world.env.WS.NavLinkCrossable })
	T.eq (crossing.known.told.uncrossable, world.uncrossable, "told, not asked a link")
	T.eq (crossing.rules.crossable,        nil,               "so no Lua a link")
	local _, again = world:Request ({ crossable = world.env.WS.NavLinkCrossable })
	T.eq (again.known, crossing.known, "what a search knows is held while the blockers and rooms hold")
end)

T.test ("the areas a request avoids are asked as it goes, its goal's never", function ()
	local world = World ()
	local _, search = world:Request ({ avoid = function (area) return area:GetID () == 2 or area:GetID () == 3 end })
	T.eq (search.rules.traversable (2), false, "an area avoided")
	T.eq (search.rules.traversable (3), true,  "its goal's area is never avoided")
	T.eq (search.rules.traversable (6), true,  "any other is walked")
	T.eq (search.rules.traversable (4), false, "one closed to its team is not")
end)

T.test ("a request through the blockers is told nothing they close", function ()
	local world = World ()
	world:Request ({ ignoreBlockers = true })
	T.eq (world.ignored, true, "the gates' routes are looked for through the shut gates")
end)

T.test ("a watched NPC's request runs on the mesh as any other: no Lua pathfinder, a step of the mesh's", function ()
	local SearchStep = T.require ("features.npc.search_step")
	local world = World ()
	world.controller.pathWatch [9] = { costs = true }
	local _, search = world:Request ()
	T.eq (search ~= nil,    true,            "the native search")
	T.eq (search.steps [1], SearchStep.MESH, "expanding a step's worth between looks at the clock")
	T.eq (world.done.found, true,            "answered")
end)

T.test ("a body is no option of a request: a walker's fit is its own search's to price", function ()
	local world = World ()
	local body = { Area = function () error ("a body asked of an area") end, Link = function () error ("of a link") end }
	local _, search = world:Request ({ body = body })
	T.eq (search.rules.traversable, nil, "no rule asks it of an area")
	T.eq (search.rules.crossable,   nil, "nor of a link")
end)

T.test ("a request off the mesh is answered with no route", function ()
	local world = World ()
	world:Request ({ to = { area = 99 } })
	T.eq (world.done.route, nil, "no area under its goal")
	T.eq (#world.searched,  0,   "nothing searched")
end)

-- The bosses' cost (base_nextsoldier_npc's variants with a PATH): Path:Compute's generator.
T.test ("a boss's path cost is its strategy's calculator over what its team knows, made each compute", function ()
	local world = World ()
	local ent, bot = { team = RED }, { team = RED }
	local maker = world.controller:EnginePathCost (ent, "a strategy", "its limits", bot)
	local cost = maker ()
	local asked = world.calculated [1]
	T.eq (type (cost),                  "function",         "Path:Compute's generator")
	T.eq (asked.strategy,               "a strategy",       "its strategy")
	T.eq (asked.limits,                 "its limits",       "at its limits")
	T.eq (asked.now,                    world.now,          "its bot told the time of this compute")
	T.eq (asked.known.mesh,             "the snapshot",     "over the snapshot")
	T.eq (asked.known.told.closed,      world.closed [RED], "the areas closed to its team")
	T.eq (asked.known.told.rooms,       world.rooms,        "the spawn rooms")
	T.eq (asked.known.told.uncrossable, world.uncrossable,  "and the links no body crosses")
	maker ()
	T.eq (#world.told, 1, "what its team knows is held while nothing of it changes")
	world.closed [RED] = { [8] = true }
	maker ()
	T.eq (#world.told,                    2,    "and made again when the blockers change")
	T.eq (world.told [2].told.closed [8], true, "with what they close now")
end)

T.test ("a boss has no path cost while the mesh snapshot is built", function ()
	local world = World ()
	world.controller.navMesh, world.controller.navMeshBuilding = nil, 0
	local maker = world.controller:EnginePathCost ({ team = RED }, "a strategy", "its limits", { team = RED })
	T.eq (maker (), nil, "no path yet")
end)

T.test ("a boss's cost is counted and timed while a path probe measures its compute", function ()
	local world = World ()
	local ent = { team = RED, pathProbe = { costCalls = 0, costSeconds = 0 } }
	local cost = world.controller:EnginePathCost (ent, "a strategy", "its limits", { team = RED }) ()
	T.eq (cost (Area (2), Area (1)), 42, "the calculator's price")
	T.eq (ent.pathProbe.costCalls,   1,  "counted")
end)

T.test ("no source names the Lua route graph, nor the engine cost the war's soldiers left", function ()
	local RETIRED = { "NavGraph", "FillStep", "EngineKnown", "EngineCost", "ObserveRoute", "PublishRoute" }
	local roots = "addons/sandcastle/gamemodes addons/sandcastle_dev/lua addons/wartactics/lua addons/nextsoldier/lua"
		.. " .workbench/server_lua"
	local files = io.popen ("find " .. roots .. " -name '*.lua'")
	local read = 0
	for path in files:lines () do
		local text = assert (io.open (path)):read ("*a")
		read = read + 1
		for _, name in ipairs (RETIRED) do
			T.eq (text:find ("%f[%w_]" .. name .. "%f[^%w_]"), nil, path .. ": " .. name)
		end
	end
	files:close ()
	T.eq (read > 500, true, "it read the sources")
end)

T.finish ()
