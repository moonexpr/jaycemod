-- NavGen+'s console variables: every tunable of the pipeline, created once here as mp_nav_*
-- (beside mp_nav_generate), archived, and read by the pipeline as it runs, never copied, so a
-- change takes at the next run. Each a field named for what it tunes:
--   DOOR_WAIT    mp_nav_door_wait    seconds a generation waits for the map's doors to settle
--   LOAD_WAIT    mp_nav_load_wait    seconds the repairs wait for the mesh after the map loads
--   BATCH        mp_nav_batch        seams and sprint jumps swept a tick
--   CLEARANCE_MS mp_nav_clearance_ms ms a tick a hull's clearance is measured over the mesh
--   SPRINT_RUN   mp_nav_sprint_run   the run sprint jumps are reckoned at (a fast class's)
--   SPRINT_DROP  mp_nav_sprint_drop  the farthest a sprint jump lands below its ledge
--   REPAIR       mp_nav_repair       whether the mesh is repaired as it loads
--   SMOOTH       mp_nav_smooth       whether the repairs smooth it (corners, notches, holes, slivers)
-- ALL lists them. Server only.
local Convars = {}
navgenplus.convars = Convars

local function Range (name, default, help, min, max)
	return CreateConVar ("mp_nav_" .. name, default, FCVAR_ARCHIVE, help, min, max)
end

local function Switch (name, default, help)
	return Range (name, default, help, 0, 1)
end

Convars.DOOR_WAIT = Range ("door_wait", "60",
	"Seconds mp_nav_generate waits for the map's doors and gates to stop moving before it generates", 0, 600)
Convars.LOAD_WAIT = Range ("load_wait", "60",
	"Seconds the navigation mesh's repairs wait for it to load after the map's entities (a map without one never has it)", 1, 600)
Convars.BATCH = Range ("batch", "64",
	"Seams and sprint jumps between navigation areas swept a tick, as the mesh is bridged; fewer keeps the tick shorter", 1, 4096)
Convars.CLEARANCE_MS = Range ("clearance_ms", "2",
	"Milliseconds a tick spent measuring where a body's hull fits the navigation mesh, from when the first such body asks until the mesh is measured for it; its routes wait for that", 0.1, 100)
Convars.SPRINT_RUN = Range ("sprint_run", "300",
	"The run, in units a second, a sprint jump across a gap in the navigation mesh is reckoned at; each bot then keeps only those its own run and jump carry", 1, 2000)
Convars.SPRINT_DROP = Range ("sprint_drop", "200",
	"The farthest, in units, a sprint jump across a gap in the navigation mesh may land below the ledge it leaves", 0, 2000)
Convars.REPAIR = Switch ("repair", "1",
	"1: once the navigation mesh has loaded, build the map's ladders it lacks, smooth it, make broken stairs ramps and bridge its seams; 0: leave it as GMod made it")
Convars.SMOOTH = Switch ("smooth", "1",
	"1: the repairs smooth the navigation mesh once for each nav file saved (spiked corners put back, areas grown to the walls, holes filled, slivers merged); 0: leave its areas as they are")

Convars.ALL = { Convars.DOOR_WAIT, Convars.LOAD_WAIT, Convars.BATCH, Convars.CLEARANCE_MS, Convars.SPRINT_RUN, Convars.SPRINT_DROP, Convars.REPAIR, Convars.SMOOTH }
