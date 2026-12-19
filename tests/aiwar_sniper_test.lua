-- The AI war's snipers' main tree (entities.soldier.sniper; TF2's CTFBotSniperLurk and
-- CTFBotSniperAttack): its legs walk it on its mission (nextsoldier.squad.behaviors.snipe); where they
-- stand it to snipe it scopes in and looks over the theater, it fights what it sees from afar, and a
-- dominating sniper keeps to a trespasser in its zone. Driven as scenarios against tests/fake_soldier.lua.
local T = dofile ("tests/harness.lua")
local FS = dofile ("tests/fake_soldier.lua")
local N = npc.nextbot
local AiWar = T.require ("battle_brawlers.model")
local Sniper = T.require ("battle_brawlers.sniper")
local Doctrine = T.require ("entities.soldier.doctrine")
local Intention = T.require ("entities.soldier.intention")
local Snipe = nextsoldier.squad.behaviors.snipe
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

local ZONE = { center = P (3000, 0), radius = 500 }

local function Field (players)
	return
	{
		phase = AiWar.PHASES.running,
		carts = { [BLUE] = Cart (1000) },
		doctrine = Doctrine.PAYLOAD,
		sniperZones = { [BLUE] = ZONE },
		players = players or { [RED] = {}, [BLUE] = {} }
	}
end

-- A sniper of BLU, enlisted as the controller enlists a sniper-class bot, its mission's order on
-- its roster entry (mission: the one its legs drew), through its first update.
local function Enlist (t)
	local war = AiWar.War.New ()
	war:Assign ({ [BLUE] = true })
	war:SetField (t.field or Field ())
	local member = war:Enlist ("me", BLUE, false, AiWar.SNIPER)
	local order = Snipe.Snipe ({ point = P (0, 0), claims = world.lease.New () })
	order.drawn = t.mission or "dominate"
	member.snipe = order
	local me = FS.Soldier (t)
	local npc = N.Npc.New (Intention, { war = war, member = member, behaviors = BEHAVIORS }, me)
	npc:Update (TICK)
	return me, npc, order, member
end

local function Tick (me, npc, n)
	for _ = 1, n or 1 do
		me:Advance (TICK)
		npc:Update (TICK)
	end
end

local function Has (npc, name) return npc:Describe ():find (name, 1, true) ~= nil end

T.test ("a sniper lurks under ScenarioMonitor, in no squad", function ()
	local me, npc, _, member = Enlist ({})
	Tick (me, npc)
	T.eq (Has (npc, "ScenarioMonitor/BeachBotSniperLurk"), true,         npc:Describe ())
	T.eq (member.role,                                     AiWar.SNIPER, "its job")
	T.eq (member.fireTeam,                                 nil,          "in no fire team")
end)

T.test ("where its legs stand it to snipe, it scopes in, looking over the theater; walking, unscoped", function ()
	local me, npc, order = Enlist ({})
	Tick (me, npc)
	T.eq (me.scope, 0, "walking: unscoped")
	local spot = { vantage = P (500, 500), theater = P (2500, 500) }
	order.home, order.holding = spot, true
	Tick (me, npc)
	T.eq (me.scope,                     Sniper.SCOPE_LEVEL, "scoped")
	T.eq (me.lookedAt [#me.lookedAt].p, spot.theater,       "looking over the theater")
	T.eq (#me.moves,                    0,                  "its legs move it, never its main tree")
end)

T.test ("an enemy seen far off: it scopes and fights; lost, it lingers, then lurks again", function ()
	local me, npc = Enlist ({})
	Tick (me, npc)
	me.enemy, me.enemyPos = true, P (3000, 0)
	Tick (me, npc, 2)
	T.eq (Has (npc, "BeachBotSniperAttack"), true,               npc:Describe ())
	T.eq (me.scope,                          Sniper.SCOPE_LEVEL, "scoped")
	me.enemy, me.enemyPos = false, nil
	Tick (me, npc, math.floor (Sniper.ATTACK_LINGER / TICK) - 1)
	T.eq (Has (npc, "BeachBotSniperAttack"), true, "lingering: " .. npc:Describe ())
	Tick (me, npc, 3)
	T.eq (Has (npc, "BeachBotSniperAttack"), false, "back to lurking: " .. npc:Describe ())
	T.eq (#me.moves,                         0,     "never moved by its main tree")
end)

T.test ("an enemy within MELEE_RANGE: it unscopes, for the knife Arms gives it", function ()
	local me, npc = Enlist ({})
	Tick (me, npc)
	me.enemy, me.enemyPos = true, P (Sniper.MELEE_RANGE - 50, 0)
	Tick (me, npc, 2)
	T.eq (me.scope, 0, "unscoped")
end)

T.test ("it takes the shot it has: ShouldAttack is yes", function ()
	local me, npc = Enlist ({})
	Tick (me, npc)
	T.eq (npc:Query ("ShouldAttack", "them"), N.ANSWER_YES, "lurking")
	me.enemy, me.enemyPos = true, P (3000, 0)
	Tick (me, npc, 2)
	T.eq (npc:Query ("ShouldAttack", "them"), N.ANSWER_YES, "attacking")
end)

T.test ("dominating or roaming, it keeps to a trespasser in its zone; lurking over the objective, not", function ()
	local players = { [RED] = { { handle = "intruder", pos = P (3100, 0) } }, [BLUE] = {} }
	for _, mission in ipairs ({ "dominate", "roam" }) do
		local me, npc = Enlist ({ field = Field (players), mission = mission })
		Tick (me, npc)
		T.eq (npc:Query ("ThreatToKeep"), "intruder", mission)
	end
	local me, npc = Enlist ({ field = Field (players), mission = "objective" })
	Tick (me, npc)
	T.eq (npc:Query ("ThreatToKeep") == "intruder", false, "the objective's lurker")
end)

-- What moves the body from the main tree holds the legs meanwhile, or a sniper's legs would walk it
-- off mid-retreat (L4D2's SurvivorLegsWait).
T.test ("an immediate threat first, whatever its mission: an enemy sniper aiming its way", function ()
	local aiming = { handle = "sniper", pos = P (4000, 0), class = "sniper", forward = { x = -1, y = 0, z = 0 } }
	local intruder = { handle = "intruder", pos = P (3100, 0), class = "scout", forward = { x = 1, y = 0, z = 0 } }
	local players = { [RED] = { intruder, aiming }, [BLUE] = {} }
	for _, mission in ipairs ({ "dominate", "objective" }) do
		local me, npc = Enlist ({ field = Field (players), mission = mission })
		Tick (me, npc)
		T.eq (npc:Query ("ThreatToKeep"), "sniper", mission)
	end
end)

T.test ("the main tree's retreats, trips for health and the round's end hold the legs", function ()
	local registry = nextbot2.behavior.action.Registered ()
	local events = {}
	local engine = nextbot2.engine
	nextbot2.engine = { Event = function (_, event) events [#events + 1] = event end }
	local holders = { "BBotRetreatToCover", "BeachBotFindHealth", "BeachBotHumiliated", "BBotSeekAndDestroy" }
	for _, name in ipairs (holders) do
		events = {}
		local class = registry:Get (name)
		local action = class:New ({ war = AiWar.War.New (), member = { team = BLUE } }, { pos = P (0, 0) })
		pcall (action.OnStart, action, FS.Soldier ({}))
		T.eq (events [1], nextbot2.behavior.action.LEGS_HOLD, name .. " holds them")
	end
	nextbot2.engine = engine
end)

T.test ("snipers snipe but under a doctrine that sends them to its objective (CTF)", function ()
	T.eq (Doctrine.Snipes (Doctrine.PAYLOAD),   true,  "payload")
	T.eq (Doctrine.Snipes ({ SNIPES = false }), false, "one that says no")
end)

T.finish ()
