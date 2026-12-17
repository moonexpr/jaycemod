-- Whether a body's hull fits the mesh, as NextBot2 asks the binary for it
-- (nextbot2.locomotion.clearance): the hull and the mask handed over, the mesh read again whenever
-- it may have changed, and a budget measured each tick. The measuring and the memo are the
-- binary's (native/src/nb_locomotion/clearance), over a fake of it here.
local T = dofile ("tests/harness.lua")

local CLEARANCE_FILE = "nextbot2/locomotion/clearance.lua"

-- The server with the binary's engine (game.refused: one that measures no clearance), its mesh's
-- areas (game.areas), its clock and its budget in ms.
local function LoadClearance (game)
	game.read, game.measured, game.forgot, game.made = 0, {}, 0, {}
	game.areas, game.now, game.ms = game.areas or { "a", "b" }, 0, 2
	local engine = { HullClearanceRefused = game.refused }
	if not game.refused then
		function engine.HullClearance (...)
			game.made [#game.made + 1] = { ... }
			return "clearance"
		end
		function engine.ReadNavAreas (areas) game.read, game.handed, game.outdated = game.read + 1, areas, false end
		function engine.MeasureClearances (seconds)
			game.measured [#game.measured + 1] = seconds
			return 0, game.outdated == true
		end
		function engine.ForgetClearances () game.forgot = game.forgot + 1 end
	end
	local environment = setmetatable (
		{
			nextbot2 = { engine = game.unbound and { refused = "no binary" } or engine, locomotion = {} },
			navmesh =
			{
				GetAllNavAreas = function () return game.areas end,
				GetNavAreaCount = function () return #game.areas end
			},
			hook = { Add = function (event, _, run) if event == "Tick" then game.Tick = run end end },
			CurTime = function () return game.now end,
			FCVAR_ARCHIVE = 128,
			CreateConVar = function (name, default)
				game.convar, game.default = name, default
				return { GetFloat = function () return game.ms end }
			end
		},
		{ __index = _G }
	)
	setfenv (assert (loadfile (T.File (CLEARANCE_FILE))), environment) ()
	return nextbot2.locomotion.clearance
end

local function Body (fields)
	local body = { GetCollisionBounds = function () return "mins", "maxs" end }
	for key, value in pairs (fields or {}) do body [key] = value end
	return body
end

T.test ("a body is measured by its collision bounds, a player by its standing hull whatever its posture", function ()
	local game = {}
	local clearance = LoadClearance (game)
	T.eq (clearance.OfBody (Body ({ CrouchHeight = 62 }), 7, 64), "clearance", "the binary's handle")
	T.eq (table.concat (game.made [1], " "), "mins maxs 7 62 64", "its hull, the mask, its crouch height, its climb")
	clearance.OfBody (Body ({ GetHull = function () return "hull mins", "hull maxs" end }), 7)
	T.eq (game.made [2] [1], "hull mins", "a player's")
	T.eq (game.made [2] [2], "hull maxs")
end)

T.test ("no body has a clearance where the binary measures none", function ()
	T.eq (LoadClearance ({ refused = "layout" }).OfBody (Body (), 7), nil)
	T.eq (LoadClearance ({ unbound = true }).OfBody (Body (), 7),     nil)
	local game = { refused = "layout" }
	local clearance = LoadClearance (game)
	clearance.ForgetVerdicts ()
	T.eq (game.Tick, nil, "and nothing runs each tick")
end)

T.test ("each tick measures the budget the convar says, nothing read or measured before a body asks", function ()
	local game = {}
	local clearance = LoadClearance (game)
	T.eq (game.convar, "nextbot2_clearance_ms")
	game.Tick ()
	T.eq (game.read, 0, "no hull to measure for")
	T.eq (#game.measured, 0)
	clearance.OfBody (Body (), 7)
	game.ms = 5
	game.Tick ()
	T.eq (game.read,         1,          "the mesh handed over")
	T.eq (game.handed,       game.areas, "all of it")
	T.eq (game.measured [1], 0.005,      "seconds")
	game.Tick ()
	T.eq (game.read,      1, "once")
	T.eq (#game.measured, 2, "and measured on")
end)

T.test ("a mesh not loaded yet is not read", function ()
	local game = { areas = {} }
	local clearance = LoadClearance (game)
	clearance.OfBody (Body (), 7)
	game.Tick ()
	T.eq (game.read, 0)
	game.areas = { "a" }
	game.Tick ()
	T.eq (game.read, 1, "as it loads")
end)

T.test ("the mesh is read again when areas come or go, and when it is told its links changed", function ()
	local game = {}
	local clearance = LoadClearance (game)
	clearance.OfBody (Body (), 7)
	game.Tick ()
	game.areas = { "a", "b", "c" }
	game.Tick ()
	T.eq (game.read, 2, "an area more")
	clearance.RereadMesh ()
	T.eq (game.read, 2, "not in the call that says so")
	game.Tick ()
	T.eq (game.read,   3, "the links changed")
	T.eq (game.forgot, 0, "what was measured is kept")
end)

T.test ("a brush switched forgets every verdict at once, and the mesh is read again", function ()
	local game = {}
	local clearance = LoadClearance (game)
	clearance.OfBody (Body (), 7)
	game.Tick ()
	clearance.ForgetVerdicts ()
	T.eq (game.forgot, 1, "before any search may read one")
	game.Tick ()
	T.eq (game.read, 2)
end)

T.test ("a move a search met that the mesh as read lacks has it read again, once a second at most", function ()
	local game = {}
	local clearance = LoadClearance (game)
	clearance.OfBody (Body (), 7)
	game.Tick ()
	game.outdated = true
	game.Tick ()
	T.eq (game.read, 1, "read just now")
	game.now = 1
	game.Tick ()
	T.eq (game.read, 2)
	game.now, game.outdated = 1.5, true
	game.Tick ()
	T.eq (game.read, 2)
	game.now = 2
	game.Tick ()
	T.eq (game.read, 3)
end)

T.finish ()
