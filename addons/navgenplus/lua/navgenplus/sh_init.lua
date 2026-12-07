-- NavGen+: GMod's nav mesh generation, improved, for any gamemode. GMod's generator walks out
-- from seeds and leaves what it cannot see: no nav ladders, stairs broken under a map's slanted
-- clips, seams between areas no route crosses, gaps a running jump clears. NavGen+ seeds a map's
-- spawns and pickups, opens its doors while it generates, and repairs what the generator left,
-- once, saving the mesh. On foundation alone; it reads nothing of NextBot2 or any gamemode,
-- which hand it what it needs through navgenplus.host. Server only: clients walk no mesh. One
-- line a file, never a loop; a file after the ones it reads.
--
-- The port and the console variables:
--   host       what the gamemode hands it: who may run it, what a run does first and after
--   convars    the pipeline's tunables, mp_nav_*, read as it runs
-- The planners, pure Lua on plain tables, which a harness runs without GMod:
--   gaps       the seams between areas and the sprint jumps across gaps: where to cross, what fits
--   stairs     a map's slanted player clips read as stairs, and the ramp replacing a broken flight
--   clearance  whether an agent's hull fits an area and crosses a link, traced and kept
--   cells      grids of floor cells: sampled, flooded, cut into the largest rectangles on their
--              planes
--   obstruction  an area's free floor against the props on it: its components, each link's,
--              the narrowest passage between two, a position's component
--   convex_silhouette  a prop's collision convexes as the walker meets them: clipped to its body's
--              slab over the floor, hulled each, grown by its half-width
--   obstacles  the props over an area judged together on its floor's plane, its link sides
--              found from its ways, and which props stand over which areas
--   corners    a corner raised off its area's plane put back onto the floor
--   notches    a flat area grown up to the wall, pillar or area it stopped short of
--   holes      the floor the generator's grid missed between two areas, found by the stretch
--              of the route between them, sampled finely and filled
--   merge      linked slivers on one plane joined into one rectangle
-- The pipeline on GMod's navmesh (navgenplus.mesh.*), on hooks and traces as it loads, the
-- server's alone; a harness loads it with fakes of them (tests/navgenplus_mesh_test.lua):
--   mesh/walker    the standard walker as the traces measure it, and what every part shares
--   mesh/links     the seams and sprint jumps bridged, and whether a walker crosses a link
--   mesh/ladders   the map's ladders built as nav ladders
--   mesh/ramps     the stairs the generator broke made ramps
--   mesh/smooth    the mesh smoothed: corners, notches, holes, slivers
--   mesh/generate  a generation: seeds, doors, GMod's generator, the map reset
--   mesh/obstacles the settled physics props judged over the areas, told to the host
--   mesh           the pipeline's face (navgenplus.mesh) and the repairs as the mesh loads
-- The console commands, mp_nav_*, which a client's console knows too, for its autocomplete:
--   sh_commands    their names and help, both realms'
--   commands       what each does, on the server, and the ones clients send run as them
--   cl_commands    a client's own copy of each, sent to the server when typed
navgenplus = navgenplus or {}

if SERVER then AddCSLuaFile ("navgenplus/sh_init.lua") end

-- A harness outside GMod, neither realm, runs it as the server does.
local function Load (path)
	if not CLIENT then include (path) end
end

-- On GMod's navmesh, hooks, convars and traces: the server's alone. A harness loads these with
-- fakes of them.
local function LoadGMod (path)
	if SERVER then include (path) end
end

-- Both realms', sent to clients.
local function LoadShared (path)
	if SERVER then AddCSLuaFile (path) end
	include (path)
end

-- A client's alone, sent to it.
local function LoadClient (path)
	if SERVER then AddCSLuaFile (path) end
	if CLIENT then include (path) end
end

Load ("navgenplus/host.lua")
LoadGMod ("navgenplus/convars.lua")
Load ("navgenplus/gaps.lua")
Load ("navgenplus/stairs.lua")
Load ("navgenplus/clearance.lua")
Load ("navgenplus/cells.lua")
Load ("navgenplus/obstruction.lua")
Load ("navgenplus/convex_silhouette.lua")
Load ("navgenplus/obstacles.lua")
Load ("navgenplus/corners.lua")
Load ("navgenplus/notches.lua")
Load ("navgenplus/holes.lua")
Load ("navgenplus/merge.lua")
LoadGMod ("navgenplus/mesh/walker.lua")
LoadGMod ("navgenplus/mesh/links.lua")
LoadGMod ("navgenplus/mesh/ladders.lua")
LoadGMod ("navgenplus/mesh/ramps.lua")
LoadGMod ("navgenplus/mesh/smooth.lua")
LoadGMod ("navgenplus/mesh/generate.lua")
LoadGMod ("navgenplus/mesh/obstacles.lua")
LoadGMod ("navgenplus/mesh.lua")
LoadShared ("navgenplus/sh_commands.lua")
LoadGMod ("navgenplus/commands.lua")
LoadClient ("navgenplus/cl_commands.lua")
