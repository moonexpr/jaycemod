-- What NavGen+ needs of the gamemode it serves, one port: who may run it, what a run must do
-- first and after, where its progress goes, the map's lumps, the masks and the body walkers
-- move under. NavGen+ reads nothing of any gamemode but this.
--   Allowed(ply) -> whether ply (nil: the server console) may generate the mesh or build its
--     ladders
--   Begin(ply, idle) -> true, resume when a run may start (idle: an idle server's own; resume:
--     Finish is to put back what Begin changed), or false, why (told to ply). Spawns locked,
--     rounds halted: the gamemode's
--   Finish(resume) -> after a run, the map reset: what Begin changed, put back
--   Progress(stage, areas) -> a run's stage told to whoever follows it (navgenplus.mesh's OPENING, GENERATING, DONE)
--   MapFile(lumps) -> the map's BSP lumps by name (ENTITIES, BRUSHES, BRUSHSIDES, PLANES)
--   Masks() -> { solid, brushes }: the masks walkers move under on this map
--   Body() -> { hullMin, hullMax, jump }: the standard walker's hull and the height its
--     crouch jump clears
--   IsFloor(size) -> whether a door this size is a floor (flat and wide: a bridge), laid out by
--     closing it
local error, ipairs, type = error, ipairs, type
module ("navgenplus.host")

METHODS = { "Allowed", "Begin", "Finish", "Progress", "MapFile", "Masks", "Body", "IsFloor" }

current = nil

-- The host installed, held to METHODS whole: a host lacking one is refused, naming it.
function Install (host)
	for _, name in ipairs (METHODS) do
		if type (host [name]) ~= "function" then error ("navgenplus.host: the host lacks " .. name, 2) end
	end
	current = host
	return host
end

-- The host installed, or an error naming what is missing.
function Current ()
	if not current then error ("navgenplus.host: no host installed (navgenplus.host.Install)", 2) end
	return current
end
