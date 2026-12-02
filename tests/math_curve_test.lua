-- math.curve: a map from t in [0, 1] to points, and the shapes a walker is moved along (an arc
-- onto a ledge, a vault over a top).
local T = dofile ("tests/harness.lua")
local Curve = math.curve

local function Point (x, y, z) return { x = x, y = y, z = z } end

local function Near (p, q, what)
	T.near (p.x, q.x, 1e-9, what .. ": x")
	T.near (p.y, q.y, 1e-9, what .. ": y")
	T.near (p.z, q.z, 1e-9, what .. ": z")
end

T.test ("a curve is its map, t held to its ends", function ()
	local curve = Curve.New (function (t) return Point (10 * t, 0, 0) end)
	Near (curve:At (0.25), Point (2.5, 0, 0), "a quarter of the way")
	Near (curve:At (-1),   Point (0, 0, 0),   "before its start: its start")
	Near (curve:At (3),    Point (10, 0, 0),  "past its end: its end")
end)

T.test ("its length is measured over straight pieces, as many as it is told", function ()
	local line = Curve.New (function (t) return Point (3 * t, 4 * t, 0) end)
	T.near (line:Length (),  5, 1e-9, "a line, in its default pieces")
	T.near (line:Length (1), 5, 1e-9, "in one")
	local bend = Curve.New (function (t) return t <= 0.5 and Point (2 * t, 0, 0) or Point (1, 2 * t - 1, 0) end)
	T.near (bend:Length (1), math.sqrt (2), 1e-9, "one piece cuts the corner")
	T.near (bend:Length (2), 2,             1e-9, "two follow it")
end)

T.test ("an arc onto a ledge rises first, crosses after halfway, and ends past the lip above it", function ()
	local from, lip, clearance, over = Point (0, 0, 0), Point (30, 40, 64), 8, 10
	local arc = Curve.Arc (from, lip, clearance, over)
	Near (arc:At (0), from, "its start")
	local half = arc:At (0.5)
	T.near (half.x, 0,                1e-9, "not yet across by halfway")
	T.near (half.z, (64 + 8) * 7 / 8, 1e-9, "7/8 of the way up by halfway")
	Near (arc:At (1), Point (30 + 10 * 0.6, 40 + 10 * 0.8, 72), "over past the lip, clearance above it")
end)

T.test ("an arc onto a ledge straight above rises only", function ()
	local arc = Curve.Arc (Point (5, 5, 0), Point (5, 5, 40), 4, 10)
	Near (arc:At (1), Point (5, 5, 44), "straight up")
end)

T.test ("a vault goes up, across past the top, then on to its landing", function ()
	local from, top, land = Point (0, 0, 0), Point (40, 0, 32), Point (100, 0, -16)
	local vault = Curve.Vault (from, top, land, 6, 12, 0.3, 0.6)
	Near (vault:At (0),   from,              "its start")
	Near (vault:At (0.3), Point (0, 0, 38),  "up to clearance above the top, by rise")
	Near (vault:At (0.6), Point (52, 0, 38), "across to over past the top, by cross")
	Near (vault:At (1),   land,              "its landing")
	T.eq (vault:At (0.15).x, 0, "rising, not yet across")
	local falling = vault:At (0.8)
	T.eq (falling.z > -16 and falling.z < 38, true, "on its way down")
end)

T.finish ()
