-- includes.npc_manager.search_step: how many areas a route search expands between looks at the clock. A
-- search priced from data alone takes several, so it is not spent crossing into the module, and
-- so does one asking Lua the areas it avoids; none asks whether a body fits, nor is one watched
-- step by step (a soldier's own routes are NextBot2's to search).
local T = dofile ("tests/harness.lua")
local SearchStep = T.require ("includes.npc_manager.search_step")

T.defined (SearchStep.MESH, "the expansions a step of a search on data alone")

T.test ("a search on data alone takes several areas a step", function ()
	T.eq (SearchStep.Expansions ({}), SearchStep.MESH, "the mesh's own step")
	T.eq (SearchStep.MESH > 1,        true,            "more than one, or it would cross into the module for each")
end)

T.test ("the doors a request avoids are no reason to take less", function ()
	T.eq (SearchStep.Expansions ({ avoid = true }), SearchStep.MESH, "a table read an area")
end)

T.finish ()
