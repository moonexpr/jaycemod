-- features/aiwar/sv_probe.lua: ns_lanes_probe sends one of NextSoldier's path followers along
-- each lane of each team, from the lane's first point, given the rest to walk (GiveProbe), on
-- the lane's team. A follower walks its points only when it spawns as a probe's (ProbeManaged
-- set before it spawns: npc_pathfollower's InitialAction); else it waits for a console's task.
local T = dofile ("tests/harness.lua")

local function Point (x, y, z) return { x = x, y = y, z = z } end

-- The controller's part over a world whose ents.Create makes a follower keeping how it was set up.
local function Probes (laneSets)
	local made, teams = {}, {}
	local saved = { ents = ents, IsValid = IsValid, WS = WS }
	ents =
	{
		Create = function (class)
			local ent = { class = class }
			function ent:SetPos (pos) self.pos = pos end
			function ent:Spawn () self.probeAtSpawn = self.ProbeManaged == true end
			function ent:Activate () end
			function ent:GiveProbe (points) self.points = points end
			function ent:Remove () self.removed = true end
			made [#made + 1] = ent
			return ent
		end
	}
	IsValid = function (ent) return ent ~= nil and not ent.removed end
	WS = { SetTeamMember = function (ent, team) teams [ent] = team end }
	local Controller = { laneSets = laneSets }
	-- the floor under a point is the point; its spawn lifted by SPAWN_LIFT, added as Vectors add
	local Added = { __add = function (a, b) return Point (a.x + b.x, a.y + b.y, a.z + b.z) end }
	local Map =
	{
		ToVector = function (p) return p end,
		OnFloor = function (p) return setmetatable (Point (p.x, p.y, p.z), Added) end,
		SPAWN_LIFT = Point (0, 0, 8)
	}
	local chunk = assert (loadfile (T.ROOT .. "features/aiwar/sv_probe.lua"))
	local ok, err = pcall (chunk, Controller, Map)
	if ok then ok, err = pcall (Controller.ProbeLanes, Controller) end
	ents, IsValid, WS = saved.ents, saved.IsValid, saved.WS
	assert (ok, err)
	return made, teams
end

local LANES =
{
	[2] = { { points = { Point (0, 0, 0), Point (100, 0, 0), Point (200, 0, 0) } } },
	[3] = { { points = { Point (0, 500, 0), Point (0, 600, 0) } } }
}

T.test ("one follower a lane, each on its lane's team", function ()
	local made, teams = Probes (LANES)
	T.eq (#made, 2, "one a lane")
	for _, ent in ipairs (made) do T.eq (ent.class, "npc_pathfollower", "NextSoldier's follower") end
	local byTeam = {}
	for ent, team in pairs (teams) do byTeam [team] = ent end
	T.eq (#byTeam [2].points, 2, "team 2's lane: its points after the first")
	T.eq (#byTeam [3].points, 1, "team 3's lane")
end)

T.test ("each spawns as a probe's, so it walks its points rather than waiting for a task", function ()
	local made = Probes (LANES)
	for _, ent in ipairs (made) do T.eq (ent.probeAtSpawn, true, "a probe's as it spawns") end
end)

T.finish ()
