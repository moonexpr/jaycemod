-- What NavGen+ needs of the gamemode it serves, one port: who may run it, what a run must do
-- first and after, where its progress goes, the map's lumps, the masks and the body walkers
-- move under. NavGen+ reads nothing of any gamemode but this.
--   PlayerAllowed(ply) -> whether ply (nil: the server console) may generate the mesh or build its
--     ladders
--   BeginRun(ply, idle) -> true, resume when a run may start (idle: an idle server's own; resume:
--     Finish is to put back what Begin changed), or false, why (told to ply). Spawns locked,
--     rounds halted: the gamemode's
--   FinishRun(resume) -> after a run, the map reset: what Begin changed, put back
--   RunProgress(stage, areas) -> a run's stage told to whoever follows it (navgenplus.mesh's
--     OPENING, GENERATING, DONE)
--   MapFile(lumps) -> the map's BSP lumps by name (ENTITIES, BRUSHES, BRUSHSIDES, PLANES)
--   TraceMasks() -> { solid, brushes }: the masks walkers move under on this map
--   WalkerHull() -> { hullMin, hullMax, jump }: the standard walker's hull and the height its
--     crouch jump clears
--   IsFloor(size) -> whether a door this size is a floor (flat and wide: a bridge), laid out by
--     closing it
-- Optional (OPTIONAL), NavGen+'s own where a host has none (navgenplus.mesh.obstacles):
--   IsObstacle(ent, byClass) -> whether a settled physics prop over the mesh counts as an obstacle
--     (byClass: whether it is a prop_physics*, NavGen+'s own answer), so a mode keeps its payload
--     cart out; one under mp_nav_obstacle_mass or held by a player is never asked
--   AreaObstructed(id, judgement) -> an area's props judged anew (navgenplus.obstruction's
--     judgement), or nil: its last prop gone. Told only when the judgement changes. Without it,
--     NavGen+ marks the engine's flag for a wholly covered area, owned (mesh.obstacles' BlockCovered)
local error, ipairs, pairs, type = error, ipairs, pairs, type
module ("navgenplus.host")

METHODS = { "PlayerAllowed", "BeginRun", "FinishRun", "RunProgress", "MapFile", "TraceMasks", "WalkerHull", "IsFloor" }
OPTIONAL = { IsObstacle = true, AreaObstructed = true }

current = nil

-- The host installed, held to METHODS whole: a host lacking one is refused, naming it, as is one
-- whose optional method is not a function.
function InstallHost (host)
	for _, name in ipairs (METHODS) do
		if type (host [name]) ~= "function" then error ("navgenplus.host: the host lacks " .. name, 2) end
	end
	for name in pairs (OPTIONAL) do
		if host [name] ~= nil and type (host [name]) ~= "function" then
			error ("navgenplus.host: the host's " .. name .. " is a " .. type (host [name]) .. ", not a function", 2)
		end
	end
	current = host
	return host
end

-- The host installed, or an error naming what is missing.
function CurrentHost ()
	if not current then error ("navgenplus.host: no host installed (navgenplus.host.InstallHost)", 2) end
	return current
end
