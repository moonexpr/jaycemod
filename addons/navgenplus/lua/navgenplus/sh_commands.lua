-- NavGen+'s console commands, mp_nav_*, as both realms know them: their names and help. The
-- server registers each with what it does (commands.lua); a client registers each too, for its
-- console's autocomplete, which lists only commands the client knows, and sends it to the server
-- over FORWARD, which runs it as that player (cl_commands.lua).
--   mp_nav_generate  generate the mesh: seeds, doors open, GMod's generator, then the repairs
--   mp_nav_ladders   build the map's ladders again over the mesh, with no generation
--   mp_nav_smooth    smooth the mesh now, even one smoothed for this nav file, then bridge it
--   mp_nav_stairs    make the stairs the generator broke ramps, then bridge the mesh
--   mp_nav_bridge    sweep the seams and sprint jumps afresh (they live only in memory)
--   mp_nav_status    what stands: the map, its areas, whether it is smoothed, a run under way
-- CATALOG holds them, { name, help } each; ALL their names.
local Commands = {}
navgenplus.commands = Commands

Commands.FORWARD = "moonexpr/navgenplus/command"

Commands.CATALOG =
{
	{
		name = "mp_nav_generate",
		help = "Generate this map's navigation mesh from its spawns, pickups and ladders, its doors open (admins); takes a few minutes and resets the map"
	},
	{
		name = "mp_nav_ladders",
		help = "Build this map's ladders again over its navigation mesh and save it, keeping its areas and not resetting the map (admins)"
	},
	{
		name = "mp_nav_smooth",
		help = "Smooth this map's navigation mesh now, even one smoothed for this nav file (corners, notches, holes, slivers), save it and bridge it again (admins)"
	},
	{
		name = "mp_nav_stairs",
		help = "Make the stairs GMod's generator broke under this map's slanted player clips ramps in its navigation mesh, save it and bridge it again (admins)"
	},
	{
		name = "mp_nav_bridge",
		help = "Sweep this map's navigation mesh for the seams a walker crosses and the gaps a sprint jump clears, and link them again (admins)"
	},
	{
		name = "mp_nav_status",
		help = "Say whether this map has a navigation mesh, how many areas it has, whether it is smoothed, and whether a generation is under way (admins)"
	}
}

Commands.ALL = {}
for i, entry in ipairs (Commands.CATALOG) do Commands.ALL [i] = entry.name end
