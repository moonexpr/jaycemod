-- battle_brawlers.nav_routes' ladders: the points a route walks to climb one. (Which of an area's
-- ladders are links of the searches' mesh is the gameplay unit's Npcs' own now, a local of
-- gameplay/npcs_mesh.lua.)
local T = dofile ("tests/harness.lua")

-- the war's requests, handed their table as WS.require hands it, so module (...) makes no global
local MODULE = "battle_brawlers.nav_routes"
local Routes = {}
package.loaded [MODULE] = Routes
setfenv (assert (loadfile (T.ROOT .. "battle_brawlers/nav_routes.lua")),
	setmetatable ({ WS = { TEAM_UNASSIGNED = 0 } }, { __index = _G })) (MODULE)
package.loaded [MODULE] = nil

T.test ("a ladder is climbed from before its foot to its head, and down from its head to before its foot", function ()
	local foot, head, out = { x = 100, y = 0, z = 0 }, { x = 100, y = 0, z = 256 }, { x = 1, y = 0, z = 0 }
	local up = Routes.LadderPoints (foot, head, out, true)
	T.eq (#up,                                                             2,                       "two points")
	T.eq (up [1].x > foot.x and up [1].y == foot.y and up [1].z == foot.z, true,                    "it comes to stand out from the ladder's face")
	T.eq (up [2].x .. " " .. up [2].z,                                     head.x .. " " .. head.z, "then its head")
	local down = Routes.LadderPoints (foot, head, out, false)
	T.eq (down [1].z,                                      head.z, "down: from its head")
	T.eq (down [2].x == up [1].x and down [2].z == foot.z, true,   "to where a climber stands before its foot")
	T.defined (Routes.LADDER_STAND_OUT, "how far out a body stands")
	T.near (up [1].x - foot.x, Routes.LADDER_STAND_OUT, 0.001, "out by that much")
end)

T.finish ()
