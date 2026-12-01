-- A bot player's locomotion (nextsoldier.player.actors' Locomotion) steers along a route by
-- base_nextbot2's locomotion model (Steering), the same rules every body walking a route has:
-- what a path delegate's walker asks of it (nextsoldier.locomotion.path_delegate).
local T = dofile ("tests/harness.lua")
local Locomotion = nextsoldier.player.actors.Locomotion

local Vec
local Meta =
{
	__add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end,
	__sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end
}
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Meta) end

-- The realm's world, as the server has it: a sweep hits where hull(trace) says, a line down
-- always meets a floor.
local function Realm (hull)
	local swept = 0
	util =
	{
		TraceHull = function (trace)
			swept = swept + 1
			return { Hit = hull ~= nil and hull (trace), HitPos = trace.endpos }
		end,
		TraceLine = function (trace) return { Hit = trace.start.z ~= trace.endpos.z } end
	}
	Vector, MASK_PLAYERSOLID = Vec, 1
	return function () return swept end
end

local function Bot ()
	return { GetHull = function () return Vec (-24, -24, 0), Vec (24, 24, 72) end }
end

local AT = Vec (0, 0, 0)
local AHEAD = { x = 500, y = 0, z = 0 }

T.test ("its locomotion steers it straight on where nothing is beside its way", function ()
	Realm ()
	T.eq (Locomotion:Steer (Bot (), AT, AHEAD), AHEAD, "as it was")
end)

T.test ("a jamb on one shoulder veers it off that side", function ()
	Realm (function (trace) return trace.start.y > 0 end)
	local point = Locomotion:Steer (Bot (), AT, AHEAD)
	T.eq (point.y < 0, true, "away from the jamb")
end)

T.test ("each bot keeps its own steering: a drop's way off is found once for it", function ()
	local swept = Realm (function () return true end)
	local bot = Bot ()
	local ledge, below = Vec (0, 0, 100), { x = 10, y = 0, z = -100 }
	Locomotion:Steer (bot, ledge, below)
	local once = swept ()
	Locomotion:Steer (bot, ledge, below)
	T.eq (swept (), once, "not again for the same landing")
	Locomotion:Steer (Bot (), ledge, below)
	T.eq (swept () > once, true, "another bot finds its own")
end)

T.test ("its route's points it cannot stand on are moved, and its turns rounded, by the same model", function ()
	Realm ()
	local route = { { x = 0, y = 0, z = 0 }, { x = 0, y = 100, z = 0 }, { x = 0, y = 200, z = 0 } }
	local stood = Locomotion:StandOnRoute (Bot (), route)
	T.eq (#stood, 3, "every point")
	T.eq (stood [2].y, 100, "one it stands on stays")
	local turned = { { x = 0, y = 0, z = 0 }, { x = 0, y = 100, z = 0 }, { x = 100, y = 100, z = 0 } }
	T.eq (#Locomotion:RoundCorners (Bot (), turned, function () return true end), 3, "a clear turn as it was")
end)

T.finish ()
