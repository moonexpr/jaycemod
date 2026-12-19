-- includes.npc_manager.bot_steering: how a bot player's body takes its group's push, the spacing the
-- engine's tree beside its main one works out (addons/nextsoldier/native's behavior/main_nextlegs.rs).
-- Its way along a route is the engine's follower's; this steps it aside where it stands.
local T = dofile ("tests/harness.lua")
local BotSteering = T.require ("includes.npc_manager.bot_steering")

local push = { 0, 0 }
nextbot2.engine = { GroupPush = function () return push [1], push [2] end }

local BOT = {}
local AT = { x = 0, y = 0, z = 0 }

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
	local engine = nextbot2.engine
	nextbot2.engine = {}
	T.eq (BotSteering.Spread (BOT, AT), nil, "nothing to read")
	nextbot2.engine = engine
end)

T.finish ()
