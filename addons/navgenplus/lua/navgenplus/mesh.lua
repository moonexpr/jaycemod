-- The map's navigation mesh, generated and repaired on GMod's navmesh, for whichever gamemode
-- installs a host (navgenplus.host): the pipeline's face, and where its parts are put together.
-- A generation (navgenplus.mesh.generate) seeds the map, opens its doors and runs GMod's
-- generator, then builds the map's ladders (navgenplus.mesh.ladders), makes the stairs it broke
-- ramps (navgenplus.mesh.ramps) and bridges its seams (navgenplus.mesh.links). Once a mesh is
-- loaded, it is repaired where the generator left it short (Repair, when mp_nav_repair): the
-- map's ladders it lacks built (GMod's generator changes level once it has saved, so a run's
-- work after it is lost), the mesh smoothed (navgenplus.mesh.smooth, when mp_nav_smooth), broken
-- stairs made ramps, the seams linked where a walker crosses and sprint jumps laid across gaps a
-- running jump clears. A repair that changes the links runs the hook NavGenPlusLinked (LINKED):
-- routes planned before may lack the ways just linked. The commands are navgenplus.commands'.
-- A part reloaded live is bound here by its table, so reload this file after it.
--
-- MeshUsable() -> whether a mesh with areas is loaded
-- TraceMasks() -> the host's { solid, brushes }
-- HullClearance(entity, mask[, climb]) -> navgenplus.clearance's, for the entity's hull (and how
--   high it climbs over what stands across a link)
-- LinkCrossable(a, b[, hullMins, hullMaxs]) -> whether a walker crosses the link from a into b
-- BridgeGaps() -> sweeps the seams and the sprint jumps afresh
-- RepairStairs(done) -> the broken flights made ramps, then done()
-- SmoothMesh(done[, again]) -> spiked corners, wall notches, holes and slivers smoothed once for each
--   nav file saved (again: even so), then done(); MeshSmoothed() -> whether this nav file was
-- BuildLadders() -> the map's ladders the mesh lacks built, saved; how many
-- RepairMesh() -> the repairs a loaded mesh gets: ladders, smoothing, stairs, then the bridging
-- GenerateMesh(ply) -> generates for ply (nil: the console) when the host allows; whether it started
-- GenerateIdle() -> generates for an idle server on a map with no mesh; whether it started
-- RebuildLadders(ply) -> the map's ladders built again over the mesh as it stands
-- UnderWay() -> whether a generation is on
-- PlayerAllowed(ply, what) -> whether the host lets ply do what; told why not
-- TellPlayer(ply, text) -> text to ply's chat, or the console's
-- OPENING, GENERATING, DONE: the stages the host's Progress is told; LINKED
local Clearance = navgenplus.clearance
local Convars = navgenplus.convars
local Host = navgenplus.host
local Generation, Ladders, Links = navgenplus.mesh.generate, navgenplus.mesh.ladders, navgenplus.mesh.links
local Ramps, Smoothing, Walker = navgenplus.mesh.ramps, navgenplus.mesh.smooth, navgenplus.mesh.walker

local Mesh = navgenplus.mesh

Mesh.OPENING, Mesh.GENERATING, Mesh.DONE = Generation.OPENING, Generation.GENERATING, Generation.DONE
Mesh.LINKED = Links.LINKED

function Mesh.MeshUsable () return Walker.MeshUsable () end
function Mesh.TraceMasks () return Walker.TraceMasks () end
function Mesh.LinkCrossable (a, b, hullMins, hullMaxs) return Links.LinkCrossable (a, b, hullMins, hullMaxs) end
function Mesh.BridgeGaps () return Links.BridgeGaps () end
function Mesh.RepairStairs (done) return Ramps.RepairStairs (done) end
function Mesh.SmoothMesh (done, again) return Smoothing.SmoothMesh (done, again) end
function Mesh.MeshSmoothed () return Smoothing.MeshSmoothed () end
function Mesh.BuildLadders () return Ladders.BuildLadders () end
function Mesh.UnderWay () return Generation.UnderWay () end

function Mesh.HullClearance (entity, mask, climb)
	return Clearance.New (entity, mask, util.TraceHull, Vector, climb)
end

function Mesh.TellPlayer (ply, text)
	if IsValid (ply) then ply:ChatPrint (text) else print (text) end
end

function Mesh.PlayerAllowed (ply, what)
	if Host.CurrentHost ().PlayerAllowed (ply) then return true end
	Mesh.TellPlayer (ply, "Navigation mesh: you may not " .. what)
	return false
end

-- What follows a generation, and a loaded mesh's smoothing: the stairs, then the bridging.
local function RepairStairsThenBridge ()
	Ramps.RepairStairs (Links.BridgeGaps)
end

local function Run (ply, idle)
	local function Say (text) Mesh.TellPlayer (ply, text) end
	return Generation.RunGeneration (ply, idle, Say, RepairStairsThenBridge)
end

function Mesh.GenerateMesh (ply)
	if not Mesh.PlayerAllowed (ply, "generate it") then return false end
	return Run (ply, false)
end

function Mesh.GenerateIdle ()
	if Mesh.MeshUsable () or Mesh.UnderWay () or navmesh.IsGenerating () then return false end
	if not Run (nil, true) then return false end
	print ("Navigation mesh: the server is idle and " .. game.GetMap () .. " has none; generating one")
	return true
end

function Mesh.RebuildLadders (ply)
	if not Mesh.PlayerAllowed (ply, "build its ladders") then return end
	if Mesh.UnderWay () or navmesh.IsGenerating () then
		Mesh.TellPlayer (ply, "Navigation mesh: a generation is under way, and builds them")
		return
	end
	Ladders.RebuildLadders (function (text) Mesh.TellPlayer (ply, text) end)
end

function Mesh.RepairMesh ()
	Ladders.BuildLadders ()
	if Convars.SMOOTH:GetBool () then
		Smoothing.SmoothMesh (RepairStairsThenBridge)
	else
		RepairStairsThenBridge ()
	end
end

-- GMod loads the mesh after the map's entities: the repairs wait for it, a
-- second at a time, up to mp_nav_load_wait (a map without one never has it).
hook.Add ("InitPostEntity", "moonexpr/navgenplus/repair", function ()
	timer.Create (Links.GAP_TIMER, 1, Convars.LOAD_WAIT:GetInt (), function ()
		if not Mesh.MeshUsable () then return end
		timer.Remove (Links.GAP_TIMER)
		if Convars.REPAIR:GetBool () then Mesh.RepairMesh () end
	end)
end)
