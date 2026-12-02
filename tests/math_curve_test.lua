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

-- The Lua twin (the oracle) and the native one, which a server runs, give the same doubles for
-- the shapes a walker is moved along, at every share of them, and their lengths.
-- (the Lua twin by its index's name, as the parity test reads it: the global is the native one
-- in the native pass)
local LUA = T.require (T.Published.module ["math.curve"])
local NATIVE = T.native ("foundation").math.curve

T.test ("the Lua and native twins agree exactly on arcs and vaults", function ()
	local function Agree (lua, native, what)
		for step = -1, 21 do
			local t = step / 20
			local a, b = lua:At (t), native:At (t)
			T.eq (b.x == a.x and b.y == a.y and b.z == a.z, true, what .. " at " .. t)
		end
		T.eq (native:Length (),  lua:Length (),  what .. ": its length")
		T.eq (native:Length (5), lua:Length (5), what .. ": its length in 5")
	end
	for _, lip in ipairs ({ Point (30, 40, 64), Point (0, 0, 40), Point (-12.5, 7.75, 18) }) do
		local from = Point (0, 0, 0)
		Agree (LUA.Arc (from, lip, 8, 10), NATIVE.Arc (from, lip, 8, 10), "an arc onto " .. lip.x .. " " .. lip.y)
	end
	local from, top, land = Point (3, 4, 0), Point (40, 9, 32.5), Point (100, 21, -16)
	Agree (LUA.Vault (from, top, land, 6, 12, 0.3, 0.6), NATIVE.Vault (from, top, land, 6, 12, 0.3, 0.6), "a vault")
	local line = function (t) return Point (3 * t, 4 * t, t * t) end
	Agree (LUA.New (line), NATIVE.New (line), "a curve of a function")
end)

T.finish ()
