-- NavGen+: GMod's nav mesh generation, improved, for any gamemode. GMod's generator walks out
-- from seeds and leaves what it cannot see: no nav ladders, stairs broken under a map's slanted
-- clips, seams between areas no route crosses, gaps a running jump clears. NavGen+ seeds a map's
-- spawns and pickups, opens its doors while it generates, and repairs what the generator left,
-- once, saving the mesh. On foundation alone; it reads nothing of NextBot2 or any gamemode,
-- which hand it what it needs through navgenplus.host.
--   gaps    the seams between areas and the sprint jumps across gaps: where to cross, what fits
--   stairs  a map's slanted player clips read as stairs, and the ramp replacing a broken flight
-- Server only: clients walk no mesh. One line a file, never a loop.
navgenplus = navgenplus or {}

-- A harness outside GMod, neither realm, runs it as the server does.
local function Load (path)
	if not CLIENT then include (path) end
end

Load ("navgenplus/gaps.lua")
Load ("navgenplus/stairs.lua")
