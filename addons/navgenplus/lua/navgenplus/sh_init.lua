-- NavGen+: GMod's nav mesh generation, improved, for any gamemode. GMod's generator walks out
-- from seeds and leaves what it cannot see: no nav ladders, stairs broken under a map's slanted
-- clips, seams between areas no route crosses, gaps a running jump clears. NavGen+ seeds a map's
-- spawns and pickups, opens its doors while it generates, and repairs what the generator left,
-- once, saving the mesh. On foundation alone; it reads nothing of NextBot2 or any gamemode,
-- which hand it what it needs through navgenplus.host.
--   host       what the gamemode hands it: who may run it, what a run does first and after
--   gaps       the seams between areas and the sprint jumps across gaps: where to cross, what fits
--   stairs     a map's slanted player clips read as stairs, and the ramp replacing a broken flight
--   clearance  whether an agent's hull fits an area and crosses a link, traced and kept
--   corners    a corner raised off its area's plane put back onto the floor
--   notches    a flat area grown up to the wall, pillar or area it stopped short of
--   holes      the floor the generator's grid missed between two areas, found by the stretch
--              of the route between them, sampled finely and filled
--   merge      linked slivers on one plane joined into one rectangle
--   mesh       the pipeline on GMod's navmesh: generation, ladders, seams, sprint jumps, stairs
-- Server only: clients walk no mesh. One line a file, never a loop.
navgenplus = navgenplus or {}

-- A harness outside GMod, neither realm, runs it as the server does.
local function Load (path)
	if not CLIENT then include (path) end
end

-- On GMod's navmesh, hooks and traces as it loads: the server's alone. A harness loads it with
-- fakes of them (tests/navgenplus_mesh_test.lua).
local function LoadGMod (path)
	if SERVER then include (path) end
end

Load ("navgenplus/host.lua")
Load ("navgenplus/gaps.lua")
Load ("navgenplus/stairs.lua")
Load ("navgenplus/clearance.lua")
Load ("navgenplus/corners.lua")
Load ("navgenplus/notches.lua")
Load ("navgenplus/holes.lua")
Load ("navgenplus/merge.lua")
LoadGMod ("navgenplus/mesh.lua")
