-- features.npc.bot_steering: how a bot player's body takes its group's push, the spacing the
-- engine's tree beside its main one works out (addons/nextsoldier/native's behavior/main_nextlegs.rs).
-- Its way along a route is its locomotion's (nextsoldier.player.actors' Steer); this leans it.
local T = dofile ("tests/harness.lua")
local BotSteering = T.require ("features.npc.bot_steering")

local push = { 0, 0 }
nextsoldier.engine = { GroupPush = function () return push [1], push [2] end }

local BOT = {}
local AT = { x = 0, y = 0, z = 0 }
local AHEAD = { x = 500, y = 0, z = 0 }

T.test ("with no push its way is as it was", function ()
	push = { 0, 0 }
	T.eq (BotSteering.Lean (BOT, AHEAD), AHEAD, "as it was")
end)

T.test ("walking, its group's push leans its way aside", function ()
	push = { 0, 1 }
	local point = BotSteering.Lean (BOT, AHEAD)
	T.eq (point.y > 0, true, "off to where it is pushed")
	T.eq (point.x,     500,  "still going where it goes")
	T.eq (point.z,     0,    "at its way's height")
end)

T.test ("standing with a teammate on it, it moves aside", function ()
	push = { 1, 0 }
	local point = BotSteering.Spread (BOT, AT)
	T.eq (point.x > 16, true, "far enough for a body to start walking")
end)

T.test ("with room enough it stands, not shuffling for a slight push", function ()
	push = { 0, 0 }
	T.eq (BotSteering.Spread (BOT, AT), nil, "no push")
	push = { 0.05, 0 }
	T.eq (BotSteering.Spread (BOT, AT), nil, "a slight one")
end)

T.test ("where the binary lacks it, there is no push", function ()
	local engine = nextsoldier.engine
	nextsoldier.engine = {}
	T.eq (BotSteering.Spread (BOT, AT),  nil,   "nothing to read")
	T.eq (BotSteering.Lean (BOT, AHEAD), AHEAD, "its way as it was")
	nextsoldier.engine = engine
end)

T.finish ()
