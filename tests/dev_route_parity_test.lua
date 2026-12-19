-- The aiwar_route_parity probe over fakes of the war, the mesh and the two searches: which goals
-- it picks, how it compares two routes, and what it reports of a team's soldier priced both ways.
local T = dofile ("tests/harness.lua")

local PROBE = "addons/sandcastle_dev/lua/sandcastle_dev/probes/aiwar_route_parity.lua"
local HL2Path = nextsoldier.locomotion.path_hl2
local RED, BLUE = 2, 3

local function Area (id)
	local center = { x = id * 10, y = id * 20, z = id * 30, area = id }
	return { GetID = function () return id end, GetCenter = function () return center end }
end

-- A world of `count` areas, a war with an enlisted npc_nextsoldier of each of `teams`, and the
-- two searches: routes.old (goal area id) and routes.new (goal area id) give each its area ids,
-- or nil for no path.
local function World (count, teams, routes)
	local world = { areas = {}, asked = { old = {}, new = {} }, soldiers = {}, entries = {} }
	for id = count, 1, -1 do world.areas [#world.areas + 1] = Area (id) end
	for i, team in ipairs (teams) do
		local ent = { index = 100 + i, team = team }
		function ent:GetClass () return "npc_nextsoldier" end
		function ent:EntIndex () return self.index end
		function ent:GetPathCostSpec (cost, bound, links)
			return { cost = cost, clearance = "the hull's", bound = bound, links = links }
		end
		function ent:GetNativePathSpec (bound, links) return { pricer = "the war's", bound = bound, links = links } end
		world.soldiers [ent] = true
		world.entries [ent] = { soldier = { team = team, Bot = function () return { team = team } end } }
	end
	local player = { IsPlayer = function () return true end, GetClass = function () return "player" end }
	world.soldiers [player] = true
	local function Segments (ids)
		local segments = {}
		for i, id in ipairs (ids or {}) do segments [i] = { area = Area (id) } end
		return segments
	end
	local war =
	{
		war = {},
		soldiers = world.soldiers,
		-- the doors noted shut to a team: an area of its own number, tenfold
		doors = { ShutAreas = function (_, team) return { areas = { [team * 10] = true }, stamp = 1 } end }
	}
	function war:Enlistment (ent) return world.entries [ent] end
	-- the npc controller's snapshot: the areas the blockers close to a team (its own number)
	local npcs = { navMesh = "the snapshot", navUncrossable = "the uncrossable links", ready = true }
	function npcs:NavMeshReady () return self.ready end
	function npcs:ClosedFor (team) return { [team] = true } end
	function npcs:SpawnRooms () return "the spawn rooms" end
	world.npcs = npcs
	world.war = war
	world.env = setmetatable (
		{
			WS =
			{
				require = T.require,
				TEAM_RED = RED,
				TEAM_BLUE = BLUE
			},
			GAMEMODE = T.FakeGamemode (function (name)
				assert (name == "npc_manager", "the probe finds the war through the library, loading nothing: " .. tostring (name))
				return npcs
			end),
			battle_brawlers =
			{
				FindDirector = function () return war end,
				IsRunning = function () return war.war ~= nil end
			},
			graph = setmetatable (
				{
					meshsearch =
					{
						Told = function (mesh, told) return { mesh = mesh, told = told } end,
						Calculator = function (known, pricer) return { known = known, pricer = pricer } end
					}
				},
				{ __index = graph }
			),
			game = { GetMap = function () return "a_map" end },
			navmesh = { GetAllNavAreas = function () return world.areas end },
			include = function (path)
				T.eq (path, "entities/base_nextbot2/locomotion/sv_model.lua", "the base's Lua twin of the cost")
				return { PricedInLua = function (spec) return { priced = spec } end }
			end,
			IsValid = function (value) return value ~= nil end,
			Path = function (kind)
				T.eq (kind, "Follow")
				local path = { segments = {} }
				function path:Compute (ent, goal, generator)
					world.asked.old [#world.asked.old + 1] = { ent = ent, goal = goal, generator = generator }
					local ids = routes.old (goal.area)
					self.segments = Segments (ids)
					return ids ~= nil
				end
				function path:GetAllSegments () return self.segments end
				return path
			end,
			nextbot2 =
			{
				engine =
				{
					ComputePath = function (path, ent, goal, spec)
						world.asked.new [#world.asked.new + 1] = { ent = ent, goal = goal, spec = spec }
						local ids = routes.new (goal.area)
						path.segments = Segments (ids)
						return ids ~= nil
					end
				}
			}
		}, { __index = _G })
	function world:Probe (...)
		return setfenv (assert (loadfile (PROBE)), self.env) (...)
	end
	return world
end

local function Straight (goal) return { 1, 2, goal } end

T.test ("the goals are area centres spread over the mesh by id, the same every run", function ()
	local world = World (100, { RED, BLUE }, { old = Straight, new = Straight })
	world:Probe ()
	local Parity = world.env.AIWarRouteParity
	local goals = Parity.PickGoals (world.areas, 20, 0)
	T.eq (#goals, 20)
	local seen = {}
	for i, area in ipairs (goals) do
		T.eq (seen [area:GetID ()], nil, "each once")
		seen [area:GetID ()] = true
		if i > 1 then T.eq (area:GetID () > goals [i - 1]:GetID (), true, "in id order, whatever the mesh's") end
	end
	T.eq (goals [20]:GetID () - goals [1]:GetID () >= 90, true, "across the whole mesh")
	local again = Parity.PickGoals (world.areas, 20, 0)
	for i = 1, 20 do T.eq (again [i]:GetID (), goals [i]:GetID (), "the same goals") end
	local shifted = Parity.PickGoals (world.areas, 20, 1)
	T.eq (shifted [1]:GetID () ~= goals [1]:GetID (),        true, "another team's are others")
	T.eq (#Parity.PickGoals ({ Area (1), Area (2) }, 20, 0), 2,    "a mesh of fewer areas gives them all")
end)

T.test ("two routes are alike area for area, or differ first at an index", function ()
	local world = World (40, {}, { old = Straight, new = Straight })
	world:Probe ()
	local Compare = world.env.AIWarRouteParity.CompareRoutes
	T.eq (Compare ({ 1, 2, 3 }, { 1, 2, 3 }), nil, "alike")
	T.eq (Compare ({}, {}),                   nil, "no path either way is alike")
	T.eq (Compare ({ 1, 2, 3 }, { 1, 9, 3 }), 2,   "the first that differs")
	T.eq (Compare ({ 1, 2 }, { 1, 2, 3 }),    3,   "one longer: where the shorter ends")
	T.eq (Compare ({ 1, 2, 3 }, { 1, 2 }), 3)
	T.eq (Compare ({}, { 1 }), 1, "a path against none")
end)

T.test ("each team's soldier is priced both ways to 20 goals, and routes alike are counted", function ()
	local world = World (100, { RED, BLUE }, { old = Straight, new = Straight })
	local report = world:Probe ()
	T.eq (report.map,             "a_map")
	T.eq (report.compared,        40)
	T.eq (report.alike,           40)
	T.eq (#report.differences,    0)
	T.eq (#report.teams,          2)
	T.eq (report.teams [1].team,  RED)
	T.eq (report.teams [1].alike, 20)
	T.eq (report.teams [1].goals, 20)
	T.eq (report.teams [2].team,  BLUE)
	T.eq (#world.asked.old,       40)
	T.eq (#world.asked.new,       40)
	local old, new = world.asked.old [1], world.asked.new [1]
	T.eq (old.ent:GetClass (), "npc_nextsoldier", "an NPC soldier, never a bot player")
	T.eq (old.ent,             new.ent,           "the same soldier")
	T.eq (old.goal,            new.goal,          "the same goal")
	local spec = old.generator.priced
	T.eq (spec ~= nil,    true,         "the old pricing through the Lua twin")
	T.eq (spec.clearance, "the hull's", "over the base's spec")
	local told = spec.cost.known.told
	T.eq (spec.cost.known.mesh,            "the snapshot",          "a calculator over the snapshot")
	T.eq (told.closed [old.ent.team],      true,                    "the areas the blockers close to its team")
	T.eq (told.closed [old.ent.team * 10], true,                    "and the doors noted shut to it")
	T.eq (told.marks,                      "the spawn rooms",       "the spawn rooms, each area's mark")
	T.eq (told.uncrossable,                "the uncrossable links", "the links no soldier crosses")
	local step = { traversable = true, mark = 0, attributes = HL2Path.NAV_MESH_CROUCH, distance = 100, rise = 0, soFar = 0, areaId = 1, ladder = true }
	T.eq (spec.cost.pricer (step), 100, "priced by HL2's walker at a soldier's limits: it crouches and climbs")
	step.mark = old.ent.team
	T.eq (spec.cost.pricer (step), 100, "for its soldier's bot: its own room is open")
	step.mark = old.ent.team + 1
	T.eq (spec.cost.pricer (step), nextsoldier.locomotion.path_walker.IMPASSABLE, "another team's closed")
	T.eq (new.spec.pricer,         "the war's",                                   "the new pricing by its native spec")
end)

T.test ("a goal whose routes differ is listed with both routes and where they part", function ()
	local world = World (100,
		{ RED, BLUE },
		{
			old = Straight,
			new = function (goal)
				if goal == 6 then return { 1, 7, 8, goal } end
				if goal == 11 then return nil end
				return Straight (goal)
			end
		}
	)
	local report = world:Probe ()
	T.eq (report.compared,     40)
	T.eq (report.alike,        38)
	T.eq (#report.differences, 2)
	local first, second = report.differences [1], report.differences [2]
	T.eq (first.team,      RED)
	T.eq (first.goal.area, 6)
	T.eq (first.goal.x, 60, "the goal's position, as numbers")
	T.eq (table.concat (first.old, " "), "1 2 6")
	T.eq (table.concat (first.new, " "), "1 7 8 6")
	T.eq (first.first,                   2)
	T.eq (first.soldier,                 101)
	T.eq (second.goal.area,              11)
	T.eq (second.oldFound,               true)
	T.eq (second.newFound, false, "a path one way and none the other")
	T.eq (second.first,           1)
	T.eq (report.teams [1].alike, 18)
	T.eq (report.teams [2].alike, 20)
end)

T.test ("as many goals a team as asked", function ()
	local world = World (100, { RED, BLUE }, { old = Straight, new = Straight })
	T.eq (world:Probe (5).compared, 10)
end)

T.test ("a team with no enlisted NPC soldier is said so, and no war at all is refused", function ()
	local world = World (100, { BLUE }, { old = Straight, new = Straight })
	local report = world:Probe ()
	T.eq (report.compared,         20)
	T.eq (#report.teams,           1)
	T.eq (#report.missing,         1)
	T.eq (report.missing [1].team, RED)
	world.war.war = nil
	local none = world:Probe ()
	T.eq (none.compared, 0)
	T.eq (type (none.error), "string", "why")
end)

T.finish ()
