-- NavGen+'s console commands on the server: each of sh_commands.lua's CATALOG registered with
-- what it does, for whoever the host's Allowed lets (and the server console), each reaching the
-- pipeline through navgenplus.mesh alone and telling its caller what it did (the details go to
-- the server console, as the pipeline prints them). A client's console sends the command it
-- typed over FORWARD (cl_commands.lua): it runs here as that player, a name not in the catalog
-- dropped, and one player's held FORWARD_SPACING apart.
local Commands = navgenplus.commands
local Mesh = navgenplus.mesh

-- Seconds one client's forwarded commands are held apart: an admin's, none in a hurry.
local FORWARD_SPACING = 0.5

-- A repair run on command: for one the host allows, on a map with a mesh.
local function Repairing (what, run)
	return function (ply)
		if not Mesh.PlayerAllowed (ply, what) then return end
		if not Mesh.MeshUsable () then
			Mesh.TellPlayer (ply, "Navigation mesh: " .. game.GetMap () .. " has none; mp_nav_generate makes one")
			return
		end
		run (ply)
	end
end

local function Status (ply)
	if not Mesh.PlayerAllowed (ply, "read its status") then return end
	local map = game.GetMap ()
	if not Mesh.MeshUsable () then
		Mesh.TellPlayer (ply, "Navigation mesh: " .. map .. " has no navigation mesh; mp_nav_generate makes one")
	else
		local smoothed = Mesh.MeshSmoothed () and "smoothed" or "not yet smoothed"
		local areas = navmesh.GetNavAreaCount ()
		Mesh.TellPlayer (ply, "Navigation mesh: " .. map .. ": " .. areas .. " areas, " .. smoothed)
	end
	if Mesh.UnderWay () or navmesh.IsGenerating () then Mesh.TellPlayer (ply, "Navigation mesh: a generation is under way") end
end

local RUN =
{
	mp_nav_generate = function (ply) Mesh.GenerateMesh (ply) end,
	mp_nav_ladders = function (ply) Mesh.RebuildLadders (ply) end,
	mp_nav_smooth = Repairing ("smooth it", function (ply)
		Mesh.TellPlayer (ply, "Navigation mesh: smoothing " .. game.GetMap () .. "'s; the console says what changed")
		Mesh.SmoothMesh (Mesh.BridgeGaps, true)
	end),
	mp_nav_stairs = Repairing ("repair its stairs", function (ply)
		Mesh.TellPlayer (ply, "Navigation mesh: repairing " .. game.GetMap () .. "'s clipped stairs; the console says how many")
		Mesh.RepairStairs (Mesh.BridgeGaps)
	end),
	mp_nav_bridge = Repairing ("bridge it", function (ply)
		Mesh.TellPlayer (ply, "Navigation mesh: bridging " .. game.GetMap () .. "'s seams and sprint jumps afresh; the console says how many")
		Mesh.BridgeGaps ()
	end),
	mp_nav_status = Status
}

for _, entry in ipairs (Commands.CATALOG) do
	local run = RUN [entry.name]
	if not run then error ("navgenplus.commands: " .. entry.name .. " is in the catalog and does nothing") end
	concommand.Add (entry.name, run, nil, entry.help)
end

util.AddNetworkString (Commands.FORWARD)

local lastForward = setmetatable ({}, { __mode = "k" })

net.Receive (Commands.FORWARD, function (_, ply)
	local name, argString = net.ReadString (), net.ReadString ()
	local run = RUN [name]
	if not run then return end
	local now = CurTime ()
	if lastForward [ply] and now - lastForward [ply] < FORWARD_SPACING then return end
	lastForward [ply] = now
	run (ply, name, argString == "" and {} or string.Explode (" ", argString), argString)
end)
