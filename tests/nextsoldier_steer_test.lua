-- base_nextbot2's locomotion model (locomotion/sv_model.lua): Steering, how a body steers along
-- a route by its locomotion's rules, the traces behind them its own hull's. A path delegate's
-- walker steers by it (nextsoldier.locomotion.path_delegate), and so does a bot player's
-- locomotion (nextsoldier.player.actors).
local T = dofile ("tests/harness.lua")
local Model = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

T.defined (Model.STEP_OFF_DEPTH, "STEP_OFF_DEPTH")
T.defined (Model.STEP_OFF_NEAR,  "STEP_OFF_NEAR")

local Vec
local Meta =
{
	__add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end,
	__sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end
}
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Meta) end

-- A world whose hull sweeps hit where hull(trace) says and whose lines hit where line(trace)
-- says (by default a sweep meets nothing, and a line down always a floor, one across nothing),
-- keeping every sweep made.
local function Down (trace) return trace.start.z ~= trace.endpos.z end
local function World (hull, line)
	line = line or Down
	local world = { sweeps = {}, mask = 1, Vector = Vec }
	world.util =
	{
		TraceHull = function (trace)
			world.sweeps [#world.sweeps + 1] = trace
			local hit = hull and hull (trace)
			if type (hit) == "table" then return hit end
			return { Hit = hit == true, HitPos = trace.endpos }
		end,
		TraceLine = function (trace) return { Hit = line (trace) } end
	}
	return world
end

local BODY = { GetHull = function () return Vec (-24, -24, 0), Vec (24, 24, 82) end }
local function Hull (ent) return ent:GetHull () end
local AT = Vec (0, 0, 0)
local AHEAD = { x = 500, y = 0, z = 0 }

T.test ("a way with nothing beside it is steered straight on", function ()
	local steering = Model.Steering (World (), BODY, Hull)
	T.eq (steering:Steer (AT, AHEAD), AHEAD, "as it was")
end)

T.test ("a jamb on one shoulder veers it off that side, the hull's feelers from its shoulders", function ()
	local world = World (function (trace) return trace.start.y > 0 end)
	local point = Model.Steering (world, BODY, Hull):Steer (AT, AHEAD)
	T.eq (point.y < 0, true, "away from the jamb on its left")
	T.eq (point.x > 0, true, "still on its way")
	T.eq (#world.sweeps, 2,  "one feeler a shoulder")
end)

-- A ledge at z 100, from x -40 to 40, over a floor at -100, the landing at x 10 below. A level
-- sweep (the way ahead) meets nothing; one down from over a point meets the ledge's top there,
-- else the floor.
local LEDGE = Vec (0, 0, 100)
local BELOW = { x = 10, y = 0, z = -100 }
local function Ledge (trace)
	if trace.start.z == trace.endpos.z then return false end
	local floor = math.abs (trace.endpos.x) < 40 and LEDGE.z or BELOW.z
	if trace.endpos.z > floor then return false end
	return { Hit = true, HitPos = Vec (trace.endpos.x, trace.endpos.y, floor) }
end

T.test ("a route's point a drop below it is stepped off: past where it falls, at its own height", function ()
	local point = Model.Steering (World (Ledge), BODY, Hull):Steer (LEDGE, BELOW)
	T.eq (point.z,      LEDGE.z, "at its own height")
	T.eq (point.x >= 40, true,   "past where it falls, still walking as it does")
end)

T.test ("stepping off a drop says so; a way on its level does not", function ()
	local steering = Model.Steering (World (Ledge), BODY, Hull)
	T.eq (select (2, steering:Steer (LEDGE, BELOW)), true,  "off the ledge")
	T.eq (select (2, steering:Steer (AT, AHEAD)),    false, "on its level")
end)

T.test ("the way off a drop is found once a landing", function ()
	local world = World (Ledge)
	local steering = Model.Steering (world, BODY, Hull)
	local first = steering:Steer (LEDGE, BELOW)
	local swept = #world.sweeps
	T.eq (steering:Steer (LEDGE, BELOW), first, "the same way")
	T.eq (#world.sweeps, swept,                "no sweep again")
end)

T.test ("a drop with no way off within reach is made for as it is", function ()
	local steering = Model.Steering (World (function () return true end), BODY, Hull)
	T.eq (steering:Steer (LEDGE, BELOW), BELOW, "the point itself")
end)

T.test ("a route's points it cannot stand on are moved to where it can, its ends kept", function ()
	-- a pillar it cannot stand within 24 of, at the origin
	local function Pillar (trace)
		return trace.start.x == trace.endpos.x and math.abs (trace.start.x) < 24 and math.abs (trace.start.y) < 24
	end
	local route = { { x = 0, y = -200, z = 0 }, { x = 0, y = 0, z = 0 }, { x = 0, y = 200, z = 0 } }
	local stood = Model.Steering (World (Pillar), BODY, Hull):StandOnRoute (route)
	T.eq (stood [1], route [1], "the start stays")
	T.eq (stood [3], route [3], "the end stays")
	T.eq (math.abs (stood [2].x) >= 24 or math.abs (stood [2].y) >= 24, true, "the middle off the pillar")
end)

T.test ("a route planned over several ticks stops tracing once told to give way", function ()
	local world = World ()
	local route = { { x = 0, y = 0, z = 0 }, { x = 0, y = 100, z = 0 }, { x = 0, y = 200, z = 0 } }
	Model.Steering (world, BODY, Hull):StandOnRoute (route, function () return false end)
	T.eq (#world.sweeps, 0, "nothing traced")
end)

T.finish ()
