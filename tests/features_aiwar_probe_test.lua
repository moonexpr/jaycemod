-- battle_brawlers/sv_probe.lua: ns_lanes_probe sends one of NextSoldier's path followers along
-- each lane of each team, from the lane's first point, given the rest to walk (GiveProbe), on
-- the lane's team. A follower walks its points only when it spawns as a probe's (ProbeManaged
-- set before it spawns: npc_pathfollower's InitialAction); else it waits for a console's task.
-- A follower opens no door of its own (base_nextbot2 has no doors), so the war opens its team's
-- doors before it as it does a soldier's (the doors' OpenFor), while any follower is out.
local T = dofile ("tests/harness.lua")

-- GMod's enum: an NPC that collides with no other NPC
COLLISION_GROUP_NPC_SCRIPTED = COLLISION_GROUP_NPC_SCRIPTED or 19

local function Point (x, y, z) return { x = x, y = y, z = z } end

-- The floor under a point is the point; a spawn lifted by SPAWN_LIFT, added as Vectors add.
local Added = { __add = function (a, b) return Point (a.x + b.x, a.y + b.y, a.z + b.z) end }

-- The controller's part over a world whose ents.Create makes a follower keeping how it was set
-- up, whose doors are `doors` (entity -> where it stands), and whose timers are kept to run by
-- hand. -> the controller, the followers made, the teams set, the timers.
local function Probes (laneSets, doors)
	local made, teams, timers = {}, {}, {}
	doors = doors or {}
	local saved = { ents = ents, IsValid = IsValid, WS = WS, timer = timer }
	ents =
	{
		Create = function (class)
			local ent = { class = class }
			function ent:SetPos (pos) self.pos = pos end
			function ent:GetPos () return self.pos end
			function ent:SetCollisionGroup (group) self.group = group end
			function ent:Spawn () self.probeAtSpawn = self.ProbeManaged == true end
			function ent:Activate () end
			function ent:GiveProbe (points) self.points = points end
			function ent:Remove () self.removed = true end
			made [#made + 1] = ent
			return ent
		end,
		FindInSphere = function (center, radius)
			local found = {}
			for door, at in pairs (doors) do
				local dx, dy, dz = at.x - center.x, at.y - center.y, at.z - center.z
				if dx * dx + dy * dy + dz * dz <= radius * radius then found [#found + 1] = door end
			end
			return found
		end
	}
	IsValid = function (ent) return ent ~= nil and not ent.removed end
	WS = { SetTeamMember = function (ent, team) teams [ent] = team end }
	timer =
	{
		Create = function (name, _, _, fn) timers [name] = fn end,
		Remove = function (name) timers [name] = nil end
	}
	local opened = {}
	local Controller =
	{
		laneSets = laneSets,
		doors = { OpenFor = function (_, door, team) opened [#opened + 1] = { door = door, team = team } end }
	}
	local Map =
	{
		ToVector = function (p) return p end,
		OnFloor = function (p) return setmetatable (Point (p.x, p.y, p.z), Added) end,
		SPAWN_LIFT = Point (0, 0, 8),
		IsDoor = function (ent) return doors [ent] ~= nil end
	}
	local chunk = assert (loadfile (T.ROOT .. "battle_brawlers/sv_probe.lua"))
	local ok, err = pcall (chunk, Controller, Map)
	if ok then ok, err = pcall (Controller.ProbeLanes, Controller) end
	local function Restore () ents, IsValid, WS, timer = saved.ents, saved.IsValid, saved.WS, saved.timer end
	if not ok then
		Restore ()
		error (err, 0)
	end
	return { controller = Controller, made = made, teams = teams, timers = timers, opened = opened, Restore = Restore }
end

local LANES =
{
	[2] = { { points = { Point (0, 0, 0), Point (100, 0, 0), Point (200, 0, 0) } } },
	[3] = { { points = { Point (0, 500, 0), Point (0, 600, 0) } } }
}

-- Each of the timers kept, run once.
local function Tick (world)
	local fns = {}
	for _, fn in pairs (world.timers) do fns [#fns + 1] = fn end
	for _, fn in ipairs (fns) do fn () end
end

T.test ("one follower a lane, each on its lane's team", function ()
	local world = Probes (LANES)
	world.Restore ()
	T.eq (#world.made, 2, "one a lane")
	for _, ent in ipairs (world.made) do T.eq (ent.class, "npc_pathfollower", "NextSoldier's follower") end
	local byTeam = {}
	for ent, team in pairs (world.teams) do byTeam [team] = ent end
	T.eq (#byTeam [2].points, 2, "team 2's lane: its points after the first")
	T.eq (#byTeam [3].points, 1, "team 3's lane")
end)

T.test ("each spawns as a probe's, so it walks its points rather than waiting for a task", function ()
	local world = Probes (LANES)
	world.Restore ()
	for _, ent in ipairs (world.made) do T.eq (ent.probeAtSpawn, true, "a probe's as it spawns") end
end)

T.test ("the followers of a team's lanes, all starting at its spawn, pass through each other", function ()
	local world = Probes (LANES)
	world.Restore ()
	for _, ent in ipairs (world.made) do T.eq (ent.group, COLLISION_GROUP_NPC_SCRIPTED, "no NPC in its way") end
end)

T.test ("a door beside a follower is opened for its team, one far from every follower is not", function ()
	local near, far = { name = "near" }, { name = "far" }
	local world = Probes ({ [2] = LANES [2] }, { [near] = Point (40, 0, 8), [far] = Point (4000, 0, 0) })
	Tick (world)
	world.Restore ()
	T.eq (#world.opened,         1,    "one door opened")
	T.eq (world.opened [1].door, near, "the one beside it")
	T.eq (world.opened [1].team, 2,    "for its team")
end)

T.test ("with every follower gone, the doors are let be", function ()
	local world = Probes (LANES)
	for _, ent in ipairs (world.made) do ent:Remove () end
	Tick (world)
	world.Restore ()
	T.eq (next (world.timers), nil, "nothing left running")
end)

T.finish ()
