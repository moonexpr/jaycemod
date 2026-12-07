-- The AI war's snipers (features.aiwar.nextsoldier.sniper; TF2's CTFBotSniperLurk and
-- CTFBotSniperAttack): a SNIPER walks to a spot overlooking its goal, scopes in and waits there,
-- moves on when bored, fights what it sees from afar, falls back from what comes close. Driven as
-- scenarios against tests/fake_soldier.lua.
local T = dofile ("tests/harness.lua")
local FS = dofile ("tests/fake_soldier.lua")
local N = npc.nextbot
local AiWar = T.require ("features.aiwar.model")
local Sniper = T.require ("features.aiwar.sniper")
local Orders = T.require ("features.aiwar.nextsoldier.behaviors")
local Track = math.polyline
local Teams = gameplay.teams
local BEHAVIORS = nextbot2.behavior.action.Registered ()

local RED, BLUE = Teams.RED, Teams.BLUE
local P = FS.Point
local TICK = 0.25

local function Cart (distance)
	local track = Track.New ({ P (0, 0), P (4000, 0) })
	return { track = track, distance = distance, pos = track:PointAt (distance) }
end

local function Spot (x, y) return { vantage = P (x, y), theater = P (x + 2000, y) } end

local function Field (spots)
	return
	{
		phase = AiWar.PHASES.running,
		carts = { [BLUE] = Cart (1000) },
		doctrine = Orders.PAYLOAD,
		sniperSpots = { [BLUE] = spots or {} }
	}
end

-- A sniper of BLU, enlisted as the controller enlists a sniper-class bot, through its first update.
local function Enlist (t)
	local war = t.war or AiWar.War.New ()
	war:Assign ({ [BLUE] = true })
	war:SetField (t.field or Field ({}))
	local member = war:Enlist (t.handle or "me", BLUE, false, AiWar.SNIPER)
	local me = FS.Soldier (t)
	local npc = N.Npc.New (Orders, { war = war, member = member, behaviors = BEHAVIORS }, me)
	npc:Update (TICK)
	return me, npc, war, member
end

local function Tick (me, npc, n)
	for _ = 1, n or 1 do
		me:Advance (TICK)
		npc:Update (TICK)
	end
end

local function Has (npc, name) return npc:Describe ():find (name, 1, true) ~= nil end

T.test ("a sniper lurks under ScenarioMonitor, in no squad", function ()
	local me, npc, _, member = Enlist ({ field = Field ({ Spot (500, 500) }) })
	Tick (me, npc)
	T.eq (Has (npc, "ScenarioMonitor/SniperLurk"), true,         npc:Describe ())
	T.eq (member.role,                             AiWar.SNIPER, "its job")
	T.eq (member.fireTeam,                         nil,          "in no fire team")
end)

T.test ("it walks to its spot unscoped, then holds there scoped, looking over the theater", function ()
	local spot = Spot (500, 500)
	local me, npc = Enlist ({ field = Field ({ spot }) })
	Tick (me, npc)
	T.eq (me.moving, spot.vantage, "going home")
	T.eq (me.scope,  0,            "unscoped on the way")
	me.pos = P (500, 500)
	Tick (me, npc)
	T.eq (me.holding,                   true,               "holding")
	T.eq (me.scope,                     Sniper.SCOPE_LEVEL, "scoped")
	T.eq (me.lookedAt [#me.lookedAt].p, spot.theater,       "looking over the theater")
end)

T.test ("bored at home without a target, it moves to another spot", function ()
	local first, second = Spot (500, 500), Spot (500 + Sniper.NEAR_SPOT - 1, 500)
	local me, npc = Enlist ({ field = Field ({ first, second }) })
	Tick (me, npc)
	local home = me.moving
	me.pos = P (home.x, home.y)
	Tick (me, npc, math.ceil (Sniper.PATIENCE / TICK) + 1)
	local other = home == first.vantage and second.vantage or first.vantage
	T.eq (me.moving, other, "the other spot")
end)

T.test ("two snipers of a side take different spots", function ()
	local spots = { Spot (500, 500), Spot (3000, 500) }
	local war = AiWar.War.New ()
	local a, an = Enlist ({ war = war, handle = "a", field = Field (spots) })
	local b, bn = Enlist ({ war = war, handle = "b", field = Field (spots) })
	Tick (a, an)
	Tick (b, bn)
	T.eq (a.moving ~= nil and b.moving ~= nil, true,  "both going")
	T.eq (a.moving == b.moving,                false, "to different spots")
end)

T.test ("with no spot, it heads for its goal, the cart", function ()
	local me, npc = Enlist ({ field = Field ({}) })
	Tick (me, npc)
	T.eq (me.moving.x, 1000, "the cart")
end)

T.test ("an enemy seen far off: it holds scoped and fights; lost, it lingers, then lurks again", function ()
	local me, npc = Enlist ({ field = Field ({ Spot (500, 500) }) })
	Tick (me, npc)
	me.enemy, me.enemyPos = true, P (3000, 0)
	Tick (me, npc, 2)
	T.eq (Has (npc, "SniperAttack"), true,               npc:Describe ())
	T.eq (me.scope,                  Sniper.SCOPE_LEVEL, "scoped")
	T.eq (me.holding,                true,               "standing still")
	me.enemy, me.enemyPos = false, nil
	Tick (me, npc, math.floor (Sniper.ATTACK_LINGER / TICK) - 1)
	T.eq (Has (npc, "SniperAttack"), true, "lingering: " .. npc:Describe ())
	Tick (me, npc, 3)
	T.eq (Has (npc, "SniperAttack"), false, "back to lurking: " .. npc:Describe ())
end)

T.test ("an enemy within FLEE_RANGE, or a hit: it falls back to cover, unscoped", function ()
	local cover = P (-400, 0)
	local me, npc = Enlist ({ field = Field ({ Spot (500, 500) }) })
	me.covers = { cover }
	Tick (me, npc)
	me.enemy, me.enemyPos = true, P (Sniper.FLEE_RANGE - 50, 0)
	Tick (me, npc, 3)
	T.eq (Has (npc, "SniperRetreat"), true,  npc:Describe ())
	T.eq (me.moving,                  cover, "to cover")
	T.eq (me.scope,                   0,     "unscoped")

	local hit, hitNpc = Enlist ({ field = Field ({ Spot (500, 500) }) })
	Tick (hit, hitNpc)
	hit.enemy, hit.enemyPos = true, P (3000, 0)
	Tick (hit, hitNpc)
	hit.hurtAt = hit.now
	Tick (hit, hitNpc, 2)
	T.eq (Has (hitNpc, "SniperRetreat"), true, "hurt: " .. hitNpc:Describe ())
end)

T.test ("an enemy within MELEE_RANGE: it unscopes and closes in", function ()
	local me, npc = Enlist ({ field = Field ({ Spot (500, 500) }) })
	Tick (me, npc)
	me.enemy, me.enemyPos = true, P (Sniper.MELEE_RANGE - 50, 0)
	Tick (me, npc)
	T.eq (me.scope,  0,           "unscoped")
	T.eq (me.moving, me.enemyPos, "at the enemy")
end)

T.test ("it takes the shot it has: ShouldAttack is yes", function ()
	local me, npc = Enlist ({ field = Field ({ Spot (500, 500) }) })
	Tick (me, npc)
	T.eq (npc:Query ("ShouldAttack", "them"), N.ANSWER_YES, "lurking")
	me.enemy, me.enemyPos = true, P (3000, 0)
	Tick (me, npc)
	T.eq (npc:Query ("ShouldAttack", "them"), N.ANSWER_YES, "attacking")
end)

T.test ("snipers snipe but under a doctrine that sends them to its objective (CTF)", function ()
	T.eq (Orders.Snipes (Orders.PAYLOAD),     true,  "payload")
	T.eq (Orders.Snipes ({ SNIPES = false }), false, "one that says no")
end)

T.finish ()
