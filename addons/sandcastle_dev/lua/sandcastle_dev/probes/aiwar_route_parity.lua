-- Whether the war's NPC soldiers take the same routes priced by the engine's search as by the Lua calculator.
--
--   dt gmod/lua 'return dev.probe("aiwar_route_parity")'    20 goals a team: the report
--   dt gmod/lua 'return dev.probe("aiwar_route_parity", 5)' 5 goals a team
--   rcon dev_probe aiwar_route_parity                       the same report as JSON
--
-- With a war running with NPC soldiers (ns_soldiers_actor npc): for one enlisted npc_nextsoldier
-- of each team, a route from where it stands to each of the goals (nav area centres spread over
-- the mesh by id, the same every run), computed twice into paths of the probe's own, which the
-- soldier never follows:
--   old  Path:Compute with the Lua twin of the cost over a graph.meshsearch Calculator (HL2 at
--        the soldier's limits, the team's closed areas and the doors noted shut to it, the spawn
--        rooms, the uncrossable links: made here, as the npc controller made it): what an
--        enlisted soldier's GetPathGenerator made before its spec was a walker's
--   new  nextbot2.engine.ComputePath with the soldier's GetNativePathSpec (its strategy's walker,
--        registered by nextsoldier.engine.CreatePathWalker, as the spec's pricer)
-- Neither search is bounded, so each route is whole. The report: how many compared and alike,
-- each team's soldier and count, and for each difference the goal, both routes as area ids and
-- the first index where they part. 80 unbounded searches in one call, half of them a Lua call a
-- link: a hitch, a dev server's tool.
local HL2Path = nextsoldier.locomotion.path_hl2
local PathWalker = nextsoldier.locomotion.path_walker
local NavSearch = graph.meshsearch
local Locomotion = include ("entities/base_nextbot2/locomotion/sv_model.lua")

AIWarRouteParity = AIWarRouteParity or {}
local Parity = AIWarRouteParity

local GOALS_A_TEAM = 20
local SOLDIER_CLASS = "npc_nextsoldier"

-- `count` of the areas, evenly spread through them in id order; `shift` moves each pick that many
-- places on, so two teams are given different goals. A mesh of fewer areas gives them all.
function Parity.PickGoals (areas, count, shift)
	local sorted = {}
	for i, area in ipairs (areas) do sorted [i] = area end
	table.sort (sorted, function (a, b) return a:GetID () < b:GetID () end)
	if #sorted <= count then return sorted end
	local stride, goals = #sorted / count, {}
	for i = 1, count do
		local place = (math.floor ((i - 1) * stride) + shift) % #sorted
		goals [i] = sorted [place + 1]
	end
	return goals
end

-- The first index where two routes (lists of area ids) differ, or nil where they are alike. One
-- a prefix of the other differs where the shorter ends.
function Parity.CompareRoutes (old, new)
	for i = 1, math.max (#old, #new) do
		if old [i] ~= new [i] then return i end
	end
	return nil
end

-- The areas a computed path crosses, in order, as ids.
local function RouteAreas (path)
	local ids = {}
	for _, segment in ipairs (path:GetAllSegments () or {}) do
		if IsValid (segment.area) then ids [#ids + 1] = segment.area:GetID () end
	end
	return ids
end

-- The enlisted NPC soldier of each team with the lowest entity index: team -> entity.
local function PickSoldiers (war)
	local picked = {}
	for ent in pairs (war.soldiers) do
		if IsValid (ent) and ent:GetClass () == SOLDIER_CLASS then
			local team = war:Enlistment (ent).soldier.team
			if not picked [team] or ent:EntIndex () < picked [team]:EntIndex () then picked [team] = ent end
		end
	end
	return picked
end

-- The cost an enlisted soldier's path search took before its spec was a walker's: the Lua twin
-- over the base's spec, its cost a navsearch calculator over what its team knew (the areas the
-- blockers close to it and the doors noted shut, the spawn rooms, the uncrossable links); nil
-- while the mesh snapshot is built.
local function OldGenerator (war, ent, team)
	local npcs = GAMEMODE:Include ("npc_manager")
	if not npcs:NavMeshReady () then return nil end
	local closed = {}
	for id in pairs (npcs:ClosedFor (team)) do closed [id] = true end
	for id in pairs (war.doors:ShutAreas (team).areas) do closed [id] = true end
	local known = NavSearch.Told (npcs.navMesh,
		{ closed = closed, marks = npcs:SpawnRooms (), uncrossable = npcs.navUncrossable })
	local model = HL2Path.WalkerModel (HL2Path.SOLDIER_LIMITS, war:Enlistment (ent).soldier:Bot ())
	local cost = NavSearch.Calculator (known, PathWalker.NewPricer (model))
	return Locomotion.PricedInLua (ent:GetPathCostSpec (cost, nil, nil))
end

-- One goal's routes by both pricings: { old, new, oldFound, newFound }.
local function ComputeBoth (ent, goal, generator, spec)
	local old, new = Path ("Follow"), Path ("Follow")
	local oldFound = old:Compute (ent, goal, generator) == true
	local newFound = nextbot2.engine.ComputePath (new, ent, goal, spec) == true
	return { old = RouteAreas (old), new = RouteAreas (new), oldFound = oldFound, newFound = newFound }
end

-- A team's soldier compared over its goals, added to the report.
local function CompareTeam (report, war, team, ent, goals)
	local generator, spec = OldGenerator (war, ent, team), ent:GetNativePathSpec (nil, nil)
	if not generator or not spec then
		report.missing [#report.missing + 1] = { team = team, why = "the mesh snapshot is not built yet" }
		return
	end
	local alike = 0
	for _, area in ipairs (goals) do
		local goal = area:GetCenter ()
		local routes = ComputeBoth (ent, goal, generator, spec)
		local first = Parity.CompareRoutes (routes.old, routes.new)
		if first == nil and routes.oldFound == routes.newFound then
			alike = alike + 1
		else
			report.differences [#report.differences + 1] =
			{
				team = team,
				soldier = ent:EntIndex (),
				goal = { area = area:GetID (), x = goal.x, y = goal.y, z = goal.z },
				old = routes.old,
				new = routes.new,
				oldFound = routes.oldFound,
				newFound = routes.newFound,
				first = first
			}
		end
	end
	report.teams [#report.teams + 1] = { team = team, soldier = ent:EntIndex (), goals = #goals, alike = alike }
	report.compared, report.alike = report.compared + #goals, report.alike + alike
end

-- The report, `count` goals a team (GOALS_A_TEAM when none is given).
function Parity.Run (count)
	local war = battle_brawlers.FindDirector ()
	local report = { map = game.GetMap (), compared = 0, alike = 0, teams = {}, differences = {}, missing = {} }
	if not battle_brawlers.IsRunning () then
		report.error = "no war is running: start one with NPC soldiers (ns_soldiers_actor npc)"
		return report
	end
	local soldiers, areas = PickSoldiers (war), navmesh.GetAllNavAreas ()
	for shift, team in ipairs ({ WS.TEAM_RED, WS.TEAM_BLUE }) do
		local ent = soldiers [team]
		if ent then
			CompareTeam (report, war, team, ent, Parity.PickGoals (areas, tonumber (count) or GOALS_A_TEAM, shift - 1))
		else
			report.missing [#report.missing + 1] = { team = team, why = "no enlisted " .. SOLDIER_CLASS }
		end
	end
	return report
end

return Parity.Run (...)
