-- NavGen+'s console commands, mp_nav_*: what an admin (whoever the host's Allowed lets, and the
-- server console) runs on the map's navigation mesh, each reaching the pipeline through
-- navgenplus.mesh alone and telling its caller what it did (the details go to the server
-- console, as the pipeline prints them).
--   mp_nav_generate  generate the mesh: seeds, doors open, GMod's generator, then the repairs
--   mp_nav_ladders   build the map's ladders again over the mesh, with no generation
--   mp_nav_smooth    smooth the mesh now, even one smoothed for this nav file, then bridge it
--   mp_nav_stairs    make the stairs the generator broke ramps, then bridge the mesh
--   mp_nav_bridge    sweep the seams and sprint jumps afresh (they live only in memory)
--   mp_nav_status    what stands: the map, its areas, whether it is smoothed, a run under way
-- ALL names them. Server only.
local Mesh = navgenplus.mesh

local Commands = {}
navgenplus.commands = Commands

local function Add (name, help, fn)
	concommand.Add (name, fn, nil, help)
	return name
end

-- A repair run on command: for one the host allows, on a map with a mesh.
local function Repairing (name, what, help, run)
	return Add (name, help, function (ply)
		if not Mesh.Allowed (ply, what) then return end
		if not Mesh.Usable () then
			Mesh.Tell (ply, "Navigation mesh: " .. game.GetMap () .. " has none; mp_nav_generate makes one")
			return
		end
		run (ply)
	end)
end

local function Status (ply)
	if not Mesh.Allowed (ply, "read its status") then return end
	local map = game.GetMap ()
	if not Mesh.Usable () then
		Mesh.Tell (ply, "Navigation mesh: " .. map .. " has no navigation mesh; mp_nav_generate makes one")
	else
		local smoothed = Mesh.Smoothed () and "smoothed" or "not yet smoothed"
		Mesh.Tell (ply, "Navigation mesh: " .. map .. ": " .. navmesh.GetNavAreaCount () .. " areas, " .. smoothed)
	end
	if Mesh.UnderWay () or navmesh.IsGenerating () then Mesh.Tell (ply, "Navigation mesh: a generation is under way") end
end

Commands.ALL =
{
	Add ("mp_nav_generate",
		"Generate this map's navigation mesh from its spawns, pickups and ladders, its doors open (admins); takes a few minutes and resets the map",
		function (ply) Mesh.Generate (ply) end),
	Add ("mp_nav_ladders",
		"Build this map's ladders again over its navigation mesh and save it, keeping its areas and not resetting the map (admins)",
		function (ply) Mesh.RebuildLadders (ply) end),
	Repairing ("mp_nav_smooth", "smooth it",
		"Smooth this map's navigation mesh now, even one smoothed for this nav file (corners, notches, holes, slivers), save it and bridge it again (admins)",
		function (ply)
			Mesh.Tell (ply, "Navigation mesh: smoothing " .. game.GetMap () .. "'s; the console says what changed")
			Mesh.Smooth (Mesh.Bridge, true)
		end
	),
	Repairing ("mp_nav_stairs", "repair its stairs",
		"Make the stairs GMod's generator broke under this map's slanted player clips ramps in its navigation mesh, save it and bridge it again (admins)",
		function (ply)
			Mesh.Tell (ply, "Navigation mesh: repairing " .. game.GetMap () .. "'s clipped stairs; the console says how many")
			Mesh.RepairStairs (Mesh.Bridge)
		end
	),
	Repairing ("mp_nav_bridge", "bridge it",
		"Sweep this map's navigation mesh for the seams a walker crosses and the gaps a sprint jump clears, and link them again (admins)",
		function (ply)
			Mesh.Tell (ply, "Navigation mesh: bridging " .. game.GetMap () .. "'s seams and sprint jumps afresh; the console says how many")
			Mesh.Bridge ()
		end
	),
	Add ("mp_nav_status",
		"Say whether this map has a navigation mesh, how many areas it has, whether it is smoothed, and whether a generation is under way (admins)",
		Status)
}
