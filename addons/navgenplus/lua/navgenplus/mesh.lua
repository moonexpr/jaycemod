-- The map's navigation mesh, generated and repaired on GMod's navmesh, for whichever gamemode
-- installs a host (navgenplus.host): the pipeline's face, and where its parts are put together.
-- A generation (navgenplus.mesh.generate) seeds the map, opens its doors and runs GMod's
-- generator, then builds the map's ladders (navgenplus.mesh.ladders), makes the stairs it broke
-- ramps (navgenplus.mesh.ramps) and bridges its seams (navgenplus.mesh.links). Once a mesh is
-- loaded, it is repaired where the generator left it short (Repair, when mp_nav_repair): the
-- map's ladders it lacks built (GMod's generator changes level once it has saved, so a run's
-- work after it is lost) and each listed by the areas at its ends, the mesh smoothed
-- (navgenplus.mesh.smooth, when mp_nav_smooth), broken stairs made ramps, the seams linked where
-- a walker crosses and sprint jumps laid across gaps a running jump clears. Before the links are
-- laid again the hook NavGenPlusRelinking (RELINKING) runs: what was measured of the mesh may no
-- longer hold. A repair that changes them runs
-- NavGenPlusLinked (LINKED): routes planned before may lack the ways just linked. The commands are navgenplus.commands'.
-- A part reloaded live is bound here by its table, so reload this file after it.
--
-- Usable() -> whether a mesh with areas is loaded
-- Masks() -> the host's { solid, brushes }
-- LinkCrossable(a, b[, hullMins, hullMaxs]) -> whether a walker crosses the link from a into b
-- Bridge() -> sweeps the seams and the sprint jumps afresh
-- RepairStairs(done) -> the broken flights made ramps, then done()
-- Smooth(done[, again]) -> spiked corners, wall notches, holes and slivers smoothed once for each
--   nav file saved (again: even so), then done(); Smoothed() -> whether this nav file was
-- BuildLadders() -> the map's ladders the mesh lacks built, saved; how many
-- Repair() -> the repairs a loaded mesh gets: ladders (built, and listed by the areas at their
--   ends), smoothing, stairs, then the bridging
-- Generate(ply) -> generates for ply (nil: the console) when the host allows; whether it started
-- Idle() -> generates for an idle server on a map with no mesh; whether it started
-- RebuildLadders(ply) -> the map's ladders built again over the mesh as it stands
-- UnderWay() -> whether a generation is on
-- Allowed(ply, what) -> whether the host lets ply do what; told why not
-- Tell(ply, text) -> text to ply's chat, or the console's
-- OPENING, GENERATING, DONE: the stages the host's Progress is told; RELINKING, LINKED: the
--   hooks run as the links are laid again, and once some are
local Convars = navgenplus.convars
local Host = navgenplus.host
local Generation, Ladders, Links = navgenplus.mesh.generate, navgenplus.mesh.ladders, navgenplus.mesh.links
local Ramps, Smoothing, Walker = navgenplus.mesh.ramps, navgenplus.mesh.smooth, navgenplus.mesh.walker

local Mesh = navgenplus.mesh

Mesh.OPENING, Mesh.GENERATING, Mesh.DONE = Generation.OPENING, Generation.GENERATING, Generation.DONE
Mesh.RELINKING, Mesh.LINKED = Links.RELINKING, Links.LINKED

function Mesh.Usable () return Walker.Usable () end
function Mesh.Masks () return Walker.Masks () end
function Mesh.LinkCrossable (a, b, hullMins, hullMaxs) return Links.Crossable (a, b, hullMins, hullMaxs) end
function Mesh.Bridge () return Links.Bridge () end
function Mesh.RepairStairs (done) return Ramps.Repair (done) end
function Mesh.Smooth (done, again) return Smoothing.Smooth (done, again) end
function Mesh.Smoothed () return Smoothing.Smoothed () end
function Mesh.BuildLadders () return Ladders.Build () end
function Mesh.UnderWay () return Generation.UnderWay () end

function Mesh.Tell (ply, text)
	if IsValid (ply) then ply:ChatPrint (text) else print (text) end
end

function Mesh.Allowed (ply, what)
	if Host.Current ().Allowed (ply) then return true end
	Mesh.Tell (ply, "Navigation mesh: you may not " .. what)
	return false
end

-- What follows a generation, and a loaded mesh's smoothing: the stairs, then the bridging.
local function RepairStairsThenBridge ()
	Ramps.Repair (Links.Bridge)
end

local function Run (ply, idle)
	return Generation.Run (ply, idle, function (text) Mesh.Tell (ply, text) end, RepairStairsThenBridge)
end

function Mesh.Generate (ply)
	if not Mesh.Allowed (ply, "generate it") then return false end
	return Run (ply, false)
end

function Mesh.Idle ()
	if Mesh.Usable () or Mesh.UnderWay () or navmesh.IsGenerating () then return false end
	if not Run (nil, true) then return false end
	print ("Navigation mesh: the server is idle and " .. game.GetMap () .. " has none; generating one")
	return true
end

function Mesh.RebuildLadders (ply)
	if not Mesh.Allowed (ply, "build its ladders") then return end
	if Mesh.UnderWay () or navmesh.IsGenerating () then
		Mesh.Tell (ply, "Navigation mesh: a generation is under way, and builds them")
		return
	end
	Ladders.Rebuild (function (text) Mesh.Tell (ply, text) end)
end

function Mesh.Repair ()
	Ladders.Build ()
	Ladders.Reconnect ()
	if Convars.SMOOTH:GetBool () then
		Smoothing.Smooth (RepairStairsThenBridge)
	else
		RepairStairsThenBridge ()
	end
end

-- GMod loads the mesh after the map's entities: the repairs wait for it, a
-- second at a time, up to mp_nav_load_wait (a map without one never has it).
hook.Add ("InitPostEntity", "moonexpr/navgenplus/repair", function ()
	timer.Create (Links.GAP_TIMER, 1, Convars.LOAD_WAIT:GetInt (), function ()
		if not Mesh.Usable () then return end
		timer.Remove (Links.GAP_TIMER)
		if Convars.REPAIR:GetBool () then Mesh.Repair () end
	end)
end)
