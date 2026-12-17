-- nextsoldier.behavior.gib_behaviors: what NextLegs does under its root, as L4D2's
-- legs do beside its survivors' behaviour: an order's action, and under it its squad's mode's.
local T = dofile ("tests/harness.lua")
local Action = nextbot2.behavior.action
local GroupIdentity = nextsoldier.behavior.group_identity
local GIB = nextsoldier.behavior.gib_behaviors
local MODE, GAIT = GroupIdentity.MODE, GIB.GAIT

for _, name in ipairs ({ "PATROL_RADIUS", "PATROL_REST", "WANDER_RADIUS", "WANDER_REST", "EVACUATE_DISTANCE",
	"REST_RADIUS", "EXIT_CLEARANCE", "HIDE_APART", "STAY_CLOSE_RANGE", "STAY_CLOSE_RADIUS", "REGROUP_RANGE",
	"REGROUP_NEAR", "STACK_PATIENCE", "STAGE_REACH", "ENTER_REACH", "CLEAR_GRACE", "DECOY_PATIENCE", "HOP_PAUSE",
	"TIMER_SPREAD", "RETREAT_CLEAR", "RETREAT_UNSEEN", "RETREAT_MOVED", "RETREAT_REACH" }) do
		T.defined (GIB [name], name)
	end

T.eq (type (GIB.FALL_BACK_LINE), "string", "the line its leader calls")
T.eq (type (GIB.SIGNAL_LINE),    "string", "the line its leader signals an assault in by")
T.eq (type (GIB.CLEAR_LINE),     "string", "the line its leader calls a room clear by")

local function Distance (a, b) return math.sqrt ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- A member as its legs see it: told an order and its place in it, asked to sense its group each
-- update, and heading where they say; where it stands, its clock, its draws (0 to 1, in turn),
-- the map's word on a spot (admit) and the seats it finds are the test's.
local function Member (order, place)
	local me = { order = order, place = place or { x = 100, y = 0, z = 0 }, sensed = 0, headed = 0, now = 0,
		draws = { 0.5 }, drawn = 0, refuse = function () return false end, seats = {}, asked = 0, said = {},
		repaths = 0, released = 0, waysAsked = 0 }
	function me:LegsOrder () return self.order end
	function me:LegsSense () self.sensed = self.sensed + 1 end
	function me:LegsPlace () return self.place end
	function me:LegsAt () return self.at or self.place end
	function me:Now () return self.now end
	function me:LegsDraw ()
		self.drawn = self.drawn + 1
		return self.draws [(self.drawn - 1) % #self.draws + 1]
	end
	function me:LegsAdmit ()
		return function (spot) if self.refuse (spot) then return nil end return spot end
	end
	function me:LegsSeats () self.asked = self.asked + 1 return self.seats end
	function me:LegsHeadFor (spot, gait, keepOut) self.headed, self.spot, self.gait, self.keepOut = self.headed + 1, spot, gait, keepOut end
	function me:LegsSay (line) self.said [#self.said + 1] = line end
	function me:LegsDanger () return self.danger end
	function me:LegsContact () return self.contact == true end
	function me:LegsTeammates () return self.teammates or {} end
	function me:LegsRepath () self.repaths = self.repaths + 1 end
	function me:LegsRelease () self.released = self.released + 1 end
	function me:LegsThreat () return self.threat end
	function me:LegsWayFrom (at, range)
		self.waysAsked, self.wayAsked = self.waysAsked + 1, { at = at, range = range }
		return self.wayFrom
	end
	function me:LegsPace () return self.pace or { exposedArea = 0, reaction = 0.5 } end
	return me
end

local function Muster () return GroupIdentity.Muster ({ x = 0, y = 0, z = 0 }) end

-- A member on its order, and the action its squad's mode puts under the order's.
local function OnOrder (order, place)
	local me = Member (order, place)
	local orders = GIB.LegsAtEase:New ():Update (me).action
	return me, orders:InitialContainedAction (me), orders
end

T.test ("its root is the engine's own, waiting first", function ()
	local given
	local engine = { NextLegs = function (config) given = config return "root" end }
	GroupIdentity.InitialAction (engine)
	T.eq (given.initial.name, "LegsWait", "it starts by waiting")
end)

T.test ("with no group to be part of, it waits", function ()
	T.eq (GIB.LegsWait:New ():Update ({}).type, Action.CONTINUE, "stays")
end)

T.test ("at ease, a member stays so and senses its group", function ()
	local me = Member (nil)
	T.eq (GIB.LegsAtEase:New ():Update (me).type, Action.CONTINUE, "stays")
	T.eq (me.sensed,                              1,               "sensed")
end)

T.test ("told an order, a member takes the action for it", function ()
	local result = GIB.LegsAtEase:New ():Update (Member (Muster ()))
	T.eq (result.type,        Action.CHANGE_TO, "changes")
	T.eq (result.action.name, "LegsMuster",     "to muster")
	local fallBack = GroupIdentity.FallBack ({ x = 0, y = 0, z = 0 }, { x = 500, y = 0, z = 0 })
	T.eq (GIB.LegsAtEase:New ():Update (Member (fallBack)).action.name, "LegsFallBack", "or fall back")
end)

T.test ("on its order, a member keeps to it and senses its group, heading nowhere itself", function ()
	local me, _, orders = OnOrder (Muster ())
	T.eq (orders:Update (me).type, Action.CONTINUE, "stays")
	T.eq (me.sensed,               2,               "each update")
	T.eq (me.headed,               0,               "its squad's mode heads")
end)

T.test ("a new order, even of the same kind, replaces the one it is on", function ()
	local me, _, orders = OnOrder (Muster ())
	me.order = Muster ()
	local result = orders:Update (me)
	T.eq (result.type,         Action.CHANGE_TO, "changes")
	T.eq (result.action.order, me.order,         "on the new one")
end)

T.test ("dissolved, a member goes back to ease, and its mode heads nowhere", function ()
	local me, mode, orders = OnOrder (Muster ())
	me.order = nil
	T.eq (mode:Update (me).type,          Action.CONTINUE, "its order's action changes it")
	T.eq (me.headed,                      0,               "not for the order it no longer has")
	T.eq (orders:Update (me).action.name, "LegsAtEase",    "at ease")
end)

local MODE_NAMES =
{
	[MODE.STATIONARY] = "LegsStationary",
	[MODE.ALERT] = "LegsPatrol",
	[MODE.CAUTIOUS] = "LegsWander",
	[MODE.PANIC] = "LegsEvacuate",
	[MODE.CLOSE] = "LegsStayClose"
}

T.test ("an order's action holds its squad's mode's", function ()
	for mode, name in pairs (MODE_NAMES) do
		local order = Muster ()
		order:SetMode (mode)
		local _, action = OnOrder (order)
		T.eq (action.name, name, MODE [mode])
	end
end)

T.test ("told its squad's new mode, a member changes to that mode's action", function ()
	local order = Muster ()
	local me, action = OnOrder (order)
	order:SetMode (MODE.CAUTIOUS)
	local result = action:Update (me)
	T.eq (result.type,        Action.CHANGE_TO, "changes")
	T.eq (result.action.name, "LegsWander",     "to wander")
	T.eq (me.headed,          0,                "heading nowhere on the old one")
end)

T.test ("stationary, a member rests at the seat nearest its place", function ()
	local me, action = OnOrder (Muster (), { x = 100, y = 0, z = 0 })
	me.seats = { { x = 300, y = 0, z = 0 }, { x = 120, y = 10, z = 0 } }
	action:Update (me)
	T.eq (me.spot, me.seats [2], "the nearer")
	T.eq (me.gait, GAIT.REST,    "to rest")
	action:Update (me)
	T.eq (me.asked, 1, "found once and kept")
end)

T.test ("stationary, members of a squad do not share a seat", function ()
	local order = Muster ()
	local seats = { { x = 120, y = 0, z = 0 }, { x = 400, y = 0, z = 0 } }
	local first, firstAction = OnOrder (order, { x = 100, y = 0, z = 0 })
	local second, secondAction = OnOrder (order, { x = 110, y = 0, z = 0 })
	first.seats, second.seats = seats, { { x = 120, y = 0, z = 0 }, { x = 400, y = 0, z = 0 } }
	firstAction:Update (first)
	secondAction:Update (second)
	T.eq (first.spot.x,  120, "the first takes the near one")
	T.eq (second.spot.x, 400, "the second the one left")
end)

T.test ("stationary with no seat near, a member rests at its place", function ()
	local me, action = OnOrder (Muster ())
	action:Update (me)
	T.eq (me.spot, me.place,  "its place")
	T.eq (me.gait, GAIT.REST, "resting")
end)

T.test ("alert, a member patrols round the squad's point on its own side, a spot at a time", function ()
	local order = Muster ()
	order:SetMode (MODE.ALERT)
	local me, action = OnOrder (order, { x = 100, y = 0, z = 0 })
	me.draws = { 0.1, 0.9, 0.5 }
	action:Update (me)
	local first = me.spot
	T.eq (Distance (first, order.point) <= GIB.PATROL_RADIUS + 0.001, true,      "within the patrol's reach")
	T.eq (first.x > 0,                                                true,      "on its own side of the point")
	T.eq (me.gait,                                                    GAIT.WALK, "walking")
	me.now = GIB.PATROL_REST - 0.1
	action:Update (me)
	T.eq (me.spot, first, "rests there")
	me.now = GIB.PATROL_REST
	action:Update (me)
	T.eq (me.spot ~= first, true, "then the next")
end)

T.test ("cautious, a member wanders near its own place, resting longer", function ()
	local order = Muster ()
	order:SetMode (MODE.CAUTIOUS)
	local me, action = OnOrder (order, { x = 100, y = 0, z = 0 })
	me.draws = { 0.3, 0.8, 0.5 }
	action:Update (me)
	local first = me.spot
	T.eq (Distance (first, me.place) <= GIB.WANDER_RADIUS + 0.001, true,      "near its place")
	T.eq (me.gait,                                                 GAIT.WALK, "walking")
	me.now = GIB.WANDER_REST - 0.1
	action:Update (me)
	T.eq (me.spot,                           first, "rests there")
	T.eq (GIB.WANDER_REST > GIB.PATROL_REST, true,  "longer than a patrol's")
end)

T.test ("where the map refuses every spot it draws, a member keeps to its place", function ()
	local order = Muster ()
	order:SetMode (MODE.CAUTIOUS)
	local me, action = OnOrder (order)
	me.refuse = function (spot) return spot ~= me.place end
	action:Update (me)
	T.eq (me.spot, me.place, "its place")
end)

T.test ("a member with no place heads nowhere", function ()
	for mode in pairs (MODE_NAMES) do
		local order = Muster ()
		order:SetMode (mode)
		local me, action = OnOrder (order)
		me.place = nil
		action:Update (me)
		T.eq (me.spot, nil, MODE [mode])
	end
end)

local function Panicked (exits)
	local order = GroupIdentity.FallBack ({ x = 0, y = 0, z = 0 }, { x = -500, y = 0, z = 0 })
	order:SetMode (MODE.PANIC)
	order:SetExits (exits)
	return order
end

T.test ("evacuating, a member runs out by the way out furthest from the threat", function ()
	local me, action = OnOrder (Panicked ({ { x = -300, y = 50, z = 0 }, { x = 400, y = -50, z = 0 } }), { x = 50, y = 0, z = 0 })
	action:Update (me)
	T.eq (me.spot.x > 400, true, "past the far way out, out of the room")
	T.near (math.sqrt ((me.spot.x - 400) ^ 2 + (me.spot.y + 50) ^ 2), GIB.EXIT_CLEARANCE, 0.001, "clear of it")
	T.eq (me.gait, GAIT.RUN, "running")
end)

T.test ("evacuating where the map refuses the ground past a way out, a member makes for the way out itself", function ()
	local me, action = OnOrder (Panicked ({ { x = 400, y = 0, z = 0 } }), { x = 50, y = 0, z = 0 })
	me.refuse = function (spot) return spot.x > 400 end
	action:Update (me)
	T.eq (me.spot.x, 400, "the way out")
end)

T.test ("evacuating, a member leaves by the way out from where it stands, not its place", function ()
	local exits = { { x = 0, y = 600, z = 0 }, { x = 0, y = -600, z = 0 } }
	local me, action = OnOrder (Panicked (exits), { x = 0, y = 500, z = 0 })
	me.at = { x = 0, y = -500, z = 0 }
	action:Update (me)
	T.eq (me.spot.y < -600, true, "out by the one beside it")
end)

T.test ("evacuating with no way out known, a member runs straight away from the threat", function ()
	local me, action = OnOrder (Panicked (nil), { x = 50, y = 0, z = 0 })
	action:Update (me)
	T.eq (me.spot.x > me.place.x, true,     "further from the threat than it stands")
	T.eq (me.gait,                GAIT.RUN, "running")
end)

T.test ("evacuating, a member keeps to the way out it chose", function ()
	local exits = { { x = 400, y = 0, z = 0 } }
	local me, action = OnOrder (Panicked (exits), { x = 50, y = 0, z = 0 })
	action:Update (me)
	local first = me.spot
	exits [1] = { x = 900, y = 0, z = 0 }
	action:Update (me)
	T.eq (me.spot, first, "the first")
end)

-- A squad of count members staying close, the first its leader, each standing where at says.
local function Close (count, at)
	local order = Muster ()
	order:SetMode (MODE.CLOSE)
	local squad = {}
	for i = 1, count do
		local me, action = OnOrder (order, { x = i * 50, y = 0, z = 0 })
		me.at = at [i]
		squad [i] = { me = me, action = action }
	end
	order:Lead (squad [1].me)
	return order, squad
end

T.test ("staying close, a member near its leader stays where it stands", function ()
	local _, squad = Close (2, { { x = 0, y = 0, z = 0 }, { x = 10, y = 20, z = 0 } })
	squad [2].action:Update (squad [2].me)
	T.eq (squad [2].me.spot, squad [2].me.at, "where it stands")
	T.eq (squad [2].me.gait, GAIT.WALK,       "walking")
end)

T.test ("staying close, a member too far from its leader runs to it, on its own side", function ()
	local far = GIB.STAY_CLOSE_RANGE * 3
	local _, squad = Close (2, { { x = 0, y = 0, z = 0 }, { x = far, y = 0, z = 0 } })
	local me = squad [2].me
	me.draws = { 0.2, 0.7 }
	squad [2].action:Update (me)
	T.eq (Distance (me.spot, { x = 0, y = 0 }) <= GIB.STAY_CLOSE_RADIUS + 0.001, true,     "near its leader")
	T.eq (me.spot.x >= 0,                                                        true,     "on its side")
	T.eq (me.gait,                                                               GAIT.RUN, "running")
end)

T.test ("staying close, the leader keeps to its place; with no leader, each does", function ()
	local order, squad = Close (2, { { x = 0, y = 0, z = 0 }, { x = 5000, y = 0, z = 0 } })
	squad [1].action:Update (squad [1].me)
	T.eq (squad [1].me.spot, squad [1].me.place, "the leader")
	order:Leave (squad [1].me)
	squad [2].action:Update (squad [2].me)
	T.eq (squad [2].me.spot, squad [2].me.place, "leaderless")
end)

T.test ("a mode's gait is held to the member's pace: a run walks where pace says walk, a rest still rests", function ()
	local Pace = nextsoldier.behavior.pace
	local far = GIB.STAY_CLOSE_RANGE * 3
	local _, squad = Close (2, { { x = 0, y = 0, z = 0 }, { x = far, y = 0, z = 0 } })
	local me, action = squad [2].me, squad [2].action
	action:Update (me)
	T.eq (me.gait, GAIT.RUN, "too far: running, its pace a run")
	me.pace = { movingBackward = true, exposedArea = 0, reaction = 0.5 }
	T.eq (Pace.Choose (me.pace), Pace.PACE.WALK, "its pace a walk")
	action:Update (me)
	T.eq (me.gait, GAIT.WALK, "held to a walk")
	me.pace = { hurry = true, exposedArea = 0, reaction = 0.5 }
	action:Update (me)
	T.eq (me.gait, GAIT.RUN, "told to hurry: running again")
	local order = Muster ()
	order:SetMode (MODE.STATIONARY)
	local rester, rest = OnOrder (order, { x = 100, y = 0, z = 0 })
	rester.pace = { hurry = true, exposedArea = 0, reaction = 0.5 }
	rest:Update (rester)
	T.eq (rester.gait, GAIT.REST, "a rest rests whatever its pace")
end)

T.test ("a member strayed far from its squad's point regroups, running for its place", function ()
	for _, mode in ipairs ({ MODE.STATIONARY, MODE.ALERT, MODE.CAUTIOUS }) do
		local order = Muster ()
		order:SetMode (mode)
		local me, action = OnOrder (order)
		me.at = { x = GIB.REGROUP_RANGE + 1, y = 0, z = 0 }
		local result = action:Update (me)
		T.eq (result.type,                    Action.SUSPEND_FOR, MODE [mode] .. " suspends")
		T.eq (result.action.name,             "LegsRegroup",      MODE [mode] .. " for regroup")
		T.eq (result.action:Update (me).type, Action.CONTINUE,    "regrouping")
		T.eq (me.spot,                        me.place,           "for its place")
		T.eq (me.gait,                        GAIT.RUN,           "running")
	end
end)

T.test ("evacuating or staying close, a member does not regroup on its squad's point", function ()
	for _, mode in ipairs ({ MODE.PANIC, MODE.CLOSE }) do
		local order = Muster ()
		order:SetMode (mode)
		local me, action = OnOrder (order)
		me.at = { x = GIB.REGROUP_RANGE * 2, y = 0, z = 0 }
		T.eq (action:Update (me).type, Action.CONTINUE, MODE [mode])
	end
end)

T.test ("regrouped near its place, or its squad evacuating, a member's regroup is done", function ()
	local order = Muster ()
	local me = Member (order)
	local regroup = GIB.LegsRegroup:New ({ order = order })
	me.at = { x = me.place.x + GIB.REGROUP_NEAR - 1, y = 0, z = 0 }
	T.eq (regroup:Update (me).type, Action.DONE, "near its place")
	me.at = { x = 5000, y = 0, z = 0 }
	order:SetMode (MODE.PANIC)
	T.eq (regroup:Update (me).type, Action.DONE, "evacuating")
end)

-- A full squad of count members on order, the first its leader, and its leader's order action.
local function Squad (count)
	local order = Muster ()
	local members = {}
	for i = 1, count do members [i] = { x = i * 80, y = 0, z = 0 } end
	order:Places (members, 72)
	local leader, _, orders = OnOrder (order)
	order:Lead (leader)
	return order, leader, orders
end

T.test ("a full squad's leader, its casualties heavy, calls the fall back once and its squad evacuates", function ()
	local order, leader, orders = Squad (4)
	order:Casualty ({})
	orders:Update (leader)
	T.eq (#leader.said, 0, "not yet")
	order:Casualty ({})
	orders:Update (leader)
	T.eq (leader.said [1], GIB.FALL_BACK_LINE, "called")
	T.eq (order.mode,      MODE.PANIC,         "evacuating")
	orders:Update (leader)
	T.eq (#leader.said, 1, "once")
end)

T.test ("a member who does not lead never calls the fall back", function ()
	local order, leader = Squad (4)
	local me, _, orders = OnOrder (order)
	order:Casualty ({})
	order:Casualty ({})
	orders:Update (me)
	T.eq (#me.said,     0,               "not its call")
	T.eq (order.mode,   MODE.STATIONARY, "nor its squad's")
	T.eq (leader ~= me, true,            "another leads")
end)

T.test ("a squad's leader told of a danger near its point calls the fall back once, the squad evacuating away from it", function ()
	local order, leader, orders = Squad (4)
	leader.danger = { x = 300, y = 0, z = 0 }
	orders:Update (leader)
	T.eq (leader.said [1], GIB.FALL_BACK_LINE, "called")
	T.eq (order.mode,      MODE.PANIC,         "evacuating")
	T.eq (order.from,      leader.danger,      "away from it")
	orders:Update (leader)
	T.eq (#leader.said, 1, "once")
end)

T.test ("a member who does not lead is not the one to call a danger", function ()
	local order = Squad (4)
	local me, _, orders = OnOrder (order)
	me.danger = { x = 300, y = 0, z = 0 }
	orders:Update (me)
	T.eq (#me.said,   0,               "not its call")
	T.eq (order.mode, MODE.STATIONARY, "nor its squad's")
end)

-- An assault on a room 800 square about the origin, its door in the west wall, seeing nothing
-- outside it; four members on the grass west of it, the first leading. Each member as its legs
-- see it, told its place in the room.
local function Assault ()
	local room = { center = { x = 0, y = 0, z = 0 }, lo = { x = -400, y = -400, z = 0 }, hi = { x = 400, y = 400, z = 0 },
		entry = { x = -400, y = 0, z = 0 }, seen = function (p) return p.x > -432 end, score = function (p) return p.x end }
	local order = GroupIdentity.Assault (room)
	local at = {}
	for i = 1, 4 do at [i] = { x = -700, y = -120 + i * 60, z = 0 } end
	local any = function (slot) return slot end
	local places = order:Places (at, 72, any, function () return any end)
	local squad = {}
	for i = 1, 4 do
		local me, action, orders = OnOrder (order, places [i])
		me.at = at [i]
		squad [i] = { me = me, action = action, orders = orders }
	end
	order:Lead (squad [1].me)
	return order, squad
end

T.test ("told an assault, a member takes it, and stages first", function ()
	local _, squad = Assault ()
	T.eq (squad [1].orders.name, "LegsAssault", "the assault")
	T.eq (squad [1].action.name, "LegsStage",   "staging first")
end)

T.test ("staging, a member walks to its place in the stack, not the room; there it is staged, ready", function ()
	local order, squad = Assault ()
	local me, stage = squad [2].me, squad [2].action
	local staging = order:StagingOf (me.place)
	stage:Update (me)
	T.eq (me.spot,             staging,   "for the stack")
	T.eq (me.gait,             GAIT.WALK, "walking")
	T.eq (order:StagedAt (me), nil,       "not staged on its way")
	me.at, me.now = staging, 3
	T.eq (stage:Update (me).type, Action.CONTINUE, "waiting")
	T.eq (me.gait,                GAIT.REST,       "ready there")
	T.eq (order:StagedAt (me),    3,               "staged")
end)

T.test ("on its way to the stack, a member hops: crouched on a doorway's near side a while, across at a run", function ()
	local order, squad = Assault ()
	local me, stage = squad [2].me, squad [2].action
	local near, far = { x = -100, y = 450, z = 0 }, { x = 100, y = 450, z = 0 }
	order.hops = { [me.place] = { { point = near, pause = true }, { point = far, cross = true } } }
	stage:Update (me)
	T.eq (me.spot, near,      "to the near side first")
	T.eq (me.gait, GAIT.WALK, "walking")
	me.at, me.now = near, 10
	stage:Update (me)
	T.eq (me.spot, near,      "there, it waits")
	T.eq (me.gait, GAIT.REST, "crouched")
	me.now = 10 + GIB.HOP_PAUSE
	stage:Update (me)
	T.eq (me.spot, far,      "then for the far side")
	T.eq (me.gait, GAIT.RUN, "across at a run")
	me.at = far
	stage:Update (me)
	T.eq (me.spot,             order:StagingOf (me.place), "then on to its stack")
	T.eq (order:StagedAt (me), nil,                        "not staged on its way")
end)

T.test ("staged, a member waits for the signal, then goes in", function ()
	local order, squad = Assault ()
	local me, stage = squad [2].me, squad [2].action
	me.at = order:StagingOf (me.place)
	stage:Update (me)
	order:Signal ()
	local result = stage:Update (me)
	T.eq (result.type,        Action.CHANGE_TO, "goes")
	T.eq (result.action.name, "LegsEnter",      "in")
end)

T.test ("going in, a member runs for its assault point, and there holds it", function ()
	local order, squad = Assault ()
	local me = squad [3].me
	local point = order:BreachOf (me.place)
	local enter = GIB.LegsEnter:New ({ order = order })
	T.eq (enter:Update (me).type, Action.CONTINUE, "on its way")
	T.eq (me.spot,                point,           "for its assault point, not its place")
	T.eq (me.gait,                GAIT.RUN,        "running")
	me.at, me.now = point, 7
	local result = enter:Update (me)
	T.eq (result.type,          Action.CHANGE_TO, "there")
	T.eq (result.action.name,   "LegsClear",      "holding it")
	T.eq (order:AllBreached (), false,            "the others not yet")
end)

-- Every member of the squad holding its assault point from `at`, each with its LegsClear.
local function Holding (order, squad, at)
	for _, m in ipairs (squad) do
		m.me.at, m.me.now = order:BreachOf (m.me.place), at
		m.clear = GIB.LegsEnter:New ({ order = order }):Update (m.me).action
	end
end

T.test ("holding its point, a member waits for the room to be clear, then goes to its place", function ()
	local order, squad = Assault ()
	Holding (order, squad, 0)
	local me, clear = squad [2].me, squad [2].clear
	me.now = GIB.CLEAR_GRACE - 0.1
	T.eq (clear:Update (me).type, Action.CONTINUE,           "not clear yet")
	T.eq (me.spot,                order:BreachOf (me.place), "holding")
	me.now = GIB.CLEAR_GRACE
	local result = clear:Update (me)
	T.eq (result.type,        Action.CHANGE_TO, "clear")
	T.eq (result.action.name, "LegsStationary", "its squad's mode, about its place")
end)

T.test ("a member meeting the enemy on its point keeps the room from being clear", function ()
	local order, squad = Assault ()
	Holding (order, squad, 0)
	local me, clear = squad [2].me, squad [2].clear
	me.contact, me.now = true, GIB.CLEAR_GRACE
	T.eq (clear:Update (me).type, Action.CONTINUE, "fighting")
	me.contact, me.now = false, GIB.CLEAR_GRACE * 2 - 0.1
	T.eq (clear:Update (me).type, Action.CONTINUE, "not clear so soon after")
	me.now = GIB.CLEAR_GRACE * 2
	T.eq (clear:Update (me).type, Action.CHANGE_TO, "clear at last")
end)

T.test ("the leader calls the room clear, once", function ()
	local order, squad = Assault ()
	Holding (order, squad, 0)
	local leader = squad [1].me
	leader.now = GIB.CLEAR_GRACE
	squad [1].clear:Update (leader)
	T.eq (leader.said [#leader.said], GIB.CLEAR_LINE, "called")
	local said = #leader.said
	squad [2].me.now = GIB.CLEAR_GRACE
	squad [2].clear:Update (squad [2].me)
	T.eq (#squad [2].me.said, 0,    "by the leader alone")
	T.eq (#leader.said,       said, "once")
end)

T.test ("a member with no assault point goes straight to its place", function ()
	local order, squad = Assault ()
	local me = squad [3].me
	order.breach [me.place] = nil
	local enter = GIB.LegsEnter:New ({ order = order })
	enter:Update (me)
	T.eq (me.spot, me.place, "for its place")
	me.at = me.place
	T.eq (enter:Update (me).action.name, "LegsStationary", "and its squad's mode")
end)

T.test ("the leader signals the assault in once its whole squad is staged, once", function ()
	local order, squad = Assault ()
	local leader, orders = squad [1].me, squad [1].orders
	for i = 1, 3 do order:Staged (squad [i].me, 0) end
	orders:Update (leader)
	T.eq (order:Signalled (), false, "three of four staged")
	order:Staged (squad [4].me, 0)
	orders:Update (leader)
	T.eq (order:Signalled (), true,            "all four")
	T.eq (leader.said [1],    GIB.SIGNAL_LINE, "called")
	orders:Update (leader)
	T.eq (#leader.said, 1, "once")
end)

T.test ("the leader staged and waiting STACK_PATIENCE signals with those it has", function ()
	local order, squad = Assault ()
	local leader, orders = squad [1].me, squad [1].orders
	order:Staged (leader, 0)
	leader.now = GIB.STACK_PATIENCE - 0.1
	orders:Update (leader)
	T.eq (order:Signalled (), false, "not yet")
	leader.now = GIB.STACK_PATIENCE
	orders:Update (leader)
	T.eq (order:Signalled (), true, "signalled")
end)

T.test ("a member who does not lead never signals", function ()
	local order, squad = Assault ()
	for i = 1, 4 do order:Staged (squad [i].me, 0) end
	squad [2].orders:Update (squad [2].me)
	T.eq (order:Signalled (), false, "not its call")
end)

T.test ("a member with no place in the stack is staged where it stands", function ()
	local order, squad = Assault ()
	local me = squad [2].me
	order.staging [me.place] = nil
	squad [2].action:Update (me)
	T.eq (order:StagedAt (me) ~= nil, true,  "staged")
	T.eq (me.spot,                    me.at, "where it stands")
end)

T.test ("evacuating, with its room's sight known, a member runs out of the room to hide out of its sight", function ()
	local seen = function (p) return p.x > -432 or (p.x > -560 and math.abs (p.y) < 64 + (-432 - p.x) * 4) end
	local order = GroupIdentity.FallBack ({ x = 0, y = 0, z = 0 }, { x = 300, y = 0, z = 0 })
	order:SetMode (MODE.PANIC)
	order:SetRoom ({ center = { x = 0, y = 0, z = 0 }, seen = seen, exits = { { x = -400, y = 0, z = 0 } } })
	local me, action = OnOrder (order, { x = 0, y = 0, z = 0 })
	action:Update (me)
	T.eq (me.spot.x < -400, true,     "out of the room")
	T.eq (seen (me.spot),   false,    "out of its sight")
	T.eq (me.gait,          GAIT.RUN, "running")
end)

-- An assault on a room with a door in each wall, RED's flow coming in by the west, which sees
-- out of each doorway a wedge; four members on the grass west of it, the first leading.
local DOORS4 = { { x = -400, y = 0, z = 0 }, { x = 0, y = 400, z = 0 }, { x = 0, y = -400, z = 0 }, { x = 400, y = 0, z = 0 } }

local function Seen4 (p)
	if math.abs (p.x) < 400 and math.abs (p.y) < 400 then return true end
	for _, door in ipairs (DOORS4) do
		local nx, ny = door.x / 400, door.y / 400
		local along, across = p.x * nx + p.y * ny, math.abs (p.x * ny - p.y * nx)
		if along > 400 and across < 64 + math.max (0, along - 432) * 4 then return true end
	end
	return false
end

local function Flanking ()
	local room = { center = { x = 0, y = 0, z = 0 }, lo = { x = -400, y = -400, z = 0 }, hi = { x = 400, y = 400, z = 0 },
		entry = DOORS4 [1], seen = Seen4, score = function (p) return p.x end, exits = DOORS4, entrances = {},
		inside = { [1] = true } }
	for i, door in ipairs (DOORS4) do room.entrances [i] = { pos = door, flow = i == 1 and 2 or 0 } end
	local order = GroupIdentity.Assault (room)
	local at = {}
	for i = 1, 4 do at [i] = { x = -700, y = -120 + i * 60, z = 0 } end
	local inside = function (p) return math.abs (p.x) < 400 and math.abs (p.y) < 400 end
	local admitAt = function (around)
		local within = inside (around)
		return function (slot) if inside (slot) == within then return slot end end
	end
	local places = order:Places (at, 72, admitAt ({ x = 0, y = 0 }), admitAt)
	local squad, decoy = {}, nil
	for i = 1, 4 do
		local me, action, orders = OnOrder (order, places [i])
		me.at = at [i]
		squad [i] = { me = me, action = action, orders = orders }
		if order:DecoyOf (places [i]) then decoy = squad [i] end
	end
	order:Lead (squad [1].me == decoy.me and squad [2].me or squad [1].me)
	return order, squad, decoy
end

T.test ("the decoy goes to hide beside the front first, staged there", function ()
	local order, _, decoy = Flanking ()
	T.eq (decoy.action.name, "LegsDecoy", "its own part")
	local part = order:DecoyOf (decoy.me.place)
	decoy.action:Update (decoy.me)
	T.eq (decoy.me.spot, part.hide, "for its hiding place")
	decoy.me.at = part.hide
	decoy.action:Update (decoy.me)
	T.eq (order:StagedAt (decoy.me) ~= nil, true,      "staged")
	T.eq (decoy.me.spot,                    part.hide, "and waits there while the rest stage")
end)

-- Every member staged where it is to be, the decoy hidden.
local function AllStaged (order, squad, decoy)
	for _, m in ipairs (squad) do
		m.me.at = m == decoy and order:DecoyOf (m.me.place).hide or order:StagingOf (m.me.place)
		m.action:Update (m.me)
	end
end

T.test ("the rest staged, the decoy runs out to show itself; drawing the enemy, it runs back to hide", function ()
	local order, squad, decoy = Flanking ()
	AllStaged (order, squad, decoy)
	local part = order:DecoyOf (decoy.me.place)
	decoy.action:Update (decoy.me)
	T.eq (decoy.me.spot, part.show, "out to show itself")
	T.eq (decoy.me.gait, GAIT.RUN,  "running")
	decoy.me.at = part.show
	decoy.action:Update (decoy.me)
	T.eq (order:Engaged (), false, "seen by none yet")
	decoy.me.contact = true
	decoy.action:Update (decoy.me)
	T.eq (order:Engaged (), true,      "the enemy drawn")
	T.eq (decoy.me.spot,    part.hide, "back to hide")
	T.eq (decoy.me.gait,    GAIT.RUN,  "running")
end)

T.test ("shown and drawing no one for DECOY_PATIENCE, the decoy takes the enemy as drawn", function ()
	local order, squad, decoy = Flanking ()
	AllStaged (order, squad, decoy)
	decoy.action:Update (decoy.me)
	decoy.me.at, decoy.me.now = order:DecoyOf (decoy.me.place).show, 1
	decoy.action:Update (decoy.me)
	decoy.me.now = 1 + GIB.DECOY_PATIENCE
	decoy.action:Update (decoy.me)
	T.eq (order:Engaged (), true, "drawn, or never there")
end)

T.test ("with a decoy, the leader signals once all are staged and the enemy is engaged", function ()
	local order, squad, decoy = Flanking ()
	AllStaged (order, squad, decoy)
	local leader = order.leader
	local mine
	for _, m in ipairs (squad) do if m.me == leader then mine = m end end
	mine.orders:Update (leader)
	T.eq (order:Signalled (), false, "staged, the enemy not engaged")
	order:Engage ()
	mine.orders:Update (leader)
	T.eq (order:Signalled (), true, "signalled")
end)

T.test ("hidden again once the rest go in, the decoy waits out the clearing, then goes to its place", function ()
	local order, squad, decoy = Flanking ()
	AllStaged (order, squad, decoy)
	order:Engage ()
	order:Signal ()
	decoy.me.at = order:DecoyOf (decoy.me.place).hide
	decoy.action:Update (decoy.me)
	T.eq (order.breachedAt [decoy.me] ~= nil, true, "holding its hiding place as its point")
	order.cleared = true
	for _, m in ipairs (squad) do order:Breached (m.me, 0) end
	decoy.me.now = GIB.CLEAR_GRACE
	local result = decoy.action:Update (decoy.me)
	T.eq (result.type,        Action.CHANGE_TO, "on")
	T.eq (result.action.name, "LegsStationary", "to its place")
end)

T.test ("an assault falling back leaves off staging, going in and holding, and evacuates", function ()
	local order, squad = Flanking ()
	order:SetMode (MODE.PANIC)
	local stage = GIB.LegsStage:New ({ order = order })
	T.eq (stage:Update (squad [2].me).action.name,                                 "LegsEvacuate", "staging")
	T.eq (GIB.LegsEnter:New ({ order = order }):Update (squad [2].me).action.name, "LegsEvacuate", "going in")
	T.eq (GIB.LegsClear:New ({ order = order, point = squad [2].me.place }):Update (squad [2].me).action.name, "LegsEvacuate",
		"holding")
end)

T.test ("half an assaulting squad lost, its leader calls the fall back and the squad evacuates", function ()
	local order, squad = Flanking ()
	order:Casualty ({})
	order:Casualty ({})
	local leader = order.leader
	for _, m in ipairs (squad) do
		if m.me == leader then m.orders:Update (leader) end
	end
	T.eq (order.mode,                 MODE.PANIC,         "falling back")
	T.eq (leader.said [#leader.said], GIB.FALL_BACK_LINE, "called")
end)

T.test ("its leader lost, the first of the squad to see it takes the lead and calls the fall back", function ()
	local order, squad = Muster (), {}
	local members = {}
	for i = 1, 4 do members [i] = { x = i * 80, y = 0, z = 0 } end
	order:Places (members, 72)
	for i = 1, 2 do
		local me, _, orders = OnOrder (order)
		squad [i] = { me = me, orders = orders }
	end
	order:Lead (squad [1].me)
	order:Casualty (squad [1].me)
	order:Casualty ({})
	squad [2].orders:Update (squad [2].me)
	T.eq (order.leader,          squad [2].me,       "the lead taken")
	T.eq (squad [2].me.said [1], GIB.FALL_BACK_LINE, "the fall back called")
	T.eq (order.mode,            MODE.PANIC,         "evacuating")
end)

T.test ("staging and hiding, a member keeps out of the room; going in, it does not", function ()
	local order, squad, decoy = Flanking ()
	local member = squad [1] == decoy and squad [2] or squad [1]
	member.action:Update (member.me)
	T.eq (member.me.keepOut, order.room.inside, "staging: the room's own ground kept out of")
	decoy.action:Update (decoy.me)
	T.eq (decoy.me.keepOut, order.room.inside, "the decoy hiding, too")
	GIB.LegsEnter:New ({ order = order }):Update (member.me)
	T.eq (member.me.keepOut, nil, "going in, the room open to it")
end)

T.test ("held by its main tree, any legs action waits until every holder has let go", function ()
	local order = Muster ()
	local me, _, orders = OnOrder (order)
	local first, second = {}, {}
	local held = orders:OnLegsHold (me, first)
	T.eq (held.type, Action.SUSPEND_FOR, "suspended for a wait")
	T.eq (held.priority, Action.RESULT_IMPORTANT)
	local wait = held.action
	T.eq (wait.name, "LegsWait")
	T.eq (wait:OnLegsHold (me, second).type,   Action.CONTINUE, "a second holder joins it")
	T.eq (wait:OnLegsRelease (me, first).type, Action.CONTINUE, "one let go: still held")
	T.eq (wait:Update (me).type, Action.CONTINUE)
	local done = wait:OnLegsRelease (me, second)
	T.eq (done.type, Action.DONE, "the last let go: done, its legs resume")
	T.eq (wait:Update (me).type, Action.DONE)
	for _, class in ipairs ({ GIB.LegsAtEase, GIB.LegsPatrol, GIB.LegsAssault, GIB.LegsRegroup }) do
		T.eq (class:New ({ order = order }):OnLegsHold (me, first).type, Action.SUSPEND_FOR, class.name .. " is held too")
	end
	local plain = GIB.LegsWait:New ()
	T.eq (plain:Update (me).type,               Action.CONTINUE,    "a plain wait, no holders: waits on")
	T.eq (plain:OnLegsRelease (me, first).type, Action.CONTINUE,    "not ended by a release")
	T.eq (plain:OnLegsHold (me, first).type,    Action.SUSPEND_FOR, "and held as any")
end)

-- Held, they let the body go: its main tree's action moves it (a sniper's legs drive its walks, and
-- a retreat or a trip for health above them must not be walked away from).
T.test ("held, a legs action lets the body go to its main tree", function ()
	local order = Muster ()
	local me, _, orders = OnOrder (order)
	local before = me.released
	orders:OnLegsHold (me, {})
	T.eq (me.released, before + 1, "let go")
end)

T.test ("every legs action, the wait among them, answers being held and let go", function ()
	local Registry = action_registry
	T.eq (Registry.BaseOf ("LegsWait"), "Legs", "the wait is a legs action")
	local order = Muster ()
	local me = OnOrder (order)
	T.eq (GIB.LegsPatrol:New ({ order = order }):OnLegsRelease (me, {}).type, Action.CONTINUE, "nothing to let go")
	Registry.Register ("LegsLoiter", {}, "Legs")
	T.eq (Registry.New ("LegsLoiter").name, "LegsLoiter", "a new legs action answers through Legs")
	T.eq (Registry.Unanswered ().LegsLoiter, nil)
	Registry.Responders ("Legs", { "OnLegsLoiter" })
	T.eq (pcall (Registry.New, "LegsLoiter"),     false, "a responder added to the family binds every legs action")
	T.eq (pcall (GIB.LegsWait.New, GIB.LegsWait), false, "the wait among them")
	Registry.Responders ("Legs", {})
	T.eq (GIB.LegsWait:New ().name, "LegsWait")
end)

T.test ("timers are drawn about their constants, so a squad never moves in lockstep", function ()
	local order = Muster ()
	order:SetMode (MODE.ALERT)
	local me, action = OnOrder (order, { x = 100, y = 0, z = 0 })
	me.draws = { 0.1, 0.9, 0 }
	action:Update (me)
	local first = me.spot
	me.now = GIB.PATROL_REST * (1 - GIB.TIMER_SPREAD)
	action:Update (me)
	T.eq (me.spot ~= first, true, "drawn low, its rest is short")
	local late = OnOrder (Muster (), { x = 100, y = 0, z = 0 })
	late.draws = { 0.1, 0.9, 1 }
	local _, patient = OnOrder (order, { x = 100, y = 0, z = 0 })
	local slow = Member (order, { x = 100, y = 0, z = 0 })
	slow.draws = { 0.1, 0.9, 1 }
	patient:Update (slow)
	first = slow.spot
	slow.now = GIB.PATROL_REST
	patient:Update (slow)
	T.eq (slow.spot, first, "drawn high, it rests past the constant")
	slow.now = GIB.PATROL_REST * (1 + GIB.TIMER_SPREAD)
	patient:Update (slow)
	T.eq (slow.spot ~= first, true, "and moves at the spread's end")
	T.eq (late ~= nil, true)
end)

T.test ("a leader's patience is drawn once, and kept", function ()
	local order, squad = Assault ()
	local leader, orders = squad [1].me, squad [1].orders
	leader.draws = { 1 }
	order:Staged (leader, 0)
	leader.now = GIB.STACK_PATIENCE
	orders:Update (leader)
	T.eq (order:Signalled (), false, "drawn high: not yet")
	leader.draws = { 0 }
	leader.now = GIB.STACK_PATIENCE * (1 + GIB.TIMER_SPREAD) - 0.1
	orders:Update (leader)
	T.eq (order:Signalled (), false, "the patience drawn is kept, not drawn again")
	leader.now = GIB.STACK_PATIENCE * (1 + GIB.TIMER_SPREAD)
	orders:Update (leader)
	T.eq (order:Signalled (), true, "signalled")
end)

T.test ("every legs action answers being stuck and a move's failure: a fresh route, and carrying on", function ()
	local order = Muster ()
	local me, action, orders = OnOrder (order)
	local stuck = orders:OnStuck (me)
	T.eq (stuck.type,                                                      Action.SUSTAIN,  "kept as it is")
	T.eq (me.repaths,                                                      1,               "its route asked afresh")
	T.eq (action:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS).type,       Action.CONTINUE, "a mode carries on")
	T.eq (GIB.LegsAtEase:New ():OnMoveToFailure (me, GIB.FAIL_STUCK).type, Action.CONTINUE, "ease too")
	T.eq (GIB.LegsWait:New ():OnStuck (me).type,                           Action.SUSTAIN,  "the wait too")
	local Registry = action_registry
	Registry.Register ("LegsLoiter2", {}, "Legs")
	local loiter = Registry.New ("LegsLoiter2")
	T.eq (loiter:OnStuck (me).type, Action.SUSTAIN, "a new legs action answers through Legs")
	T.eq (loiter:OnMoveToFailure (me, GIB.FAIL_STUCK).type, Action.CONTINUE)
	T.eq (GIB.FAIL_FELL_OFF, nil, "no reason a body reports")
end)

T.test ("resumed, a legs action asks a fresh route; ended, it lets the body go", function ()
	local order = Muster ()
	local me, action = OnOrder (order)
	T.eq (action:OnResume (me).type, Action.CONTINUE)
	T.eq (me.repaths, 1, "as L4D2's legs invalidate their path on resume")
	action:OnEnd (me)
	T.eq (me.released, 1, "released, the main tree's orders move it again")
end)

T.test ("a member that cannot reach its place gives up regrouping", function ()
	local order = Muster ()
	local me = Member (order, { x = 100, y = 0, z = 0 })
	local regroup = GIB.LegsRegroup:New ({ order = order })
	local result = regroup:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS)
	T.eq (result.type,     Action.DONE,            "done")
	T.eq (result.priority, Action.RESULT_CRITICAL, "whatever covers it")
end)

T.test ("going in, a member whose assault point is unreachable goes to its place instead", function ()
	local order, squad = Assault ()
	local me = squad [3].me
	local enter = GIB.LegsEnter:New ({ order = order })
	local result = enter:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS)
	T.eq (result.type, Action.CHANGE_TO, "changes")
	T.eq (result.priority, Action.RESULT_CRITICAL)
	T.eq (result.action.name, GIB.MODE_ACTIONS [order.mode].name, "to its squad's mode's")
	local clear = GIB.LegsClear:New ({ order = order, point = { x = 0, y = 0, z = 0 } })
	local held = clear:OnMoveToFailure (me, GIB.FAIL_STUCK)
	T.eq (held.action.name, GIB.MODE_ACTIONS [order.mode].name, "holding its point too")
end)

T.test ("evacuating, a member whose way out is unreachable takes another", function ()
	local exits = { { x = 300, y = 0, z = 0 }, { x = 0, y = 300, z = 0 } }
	local order = Panicked (exits)
	local me, action = OnOrder (order, { x = 100, y = 0, z = 0 })
	action:Update (me)
	T.eq (me.spot.x > 300, true, "past the first way out")
	T.eq (action:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS).type, Action.CONTINUE)
	action:Update (me)
	T.eq (me.spot.y > 300, true, "past the other")
end)

T.test ("a seat, a patrol spot or a stay-close spot unreachable is given up for another", function ()
	local order = Muster ()
	order:SetMode (MODE.STATIONARY)
	local me, action = OnOrder (order, { x = 100, y = 0, z = 0 })
	me.seats = { { x = 150, y = 0, z = 0 } }
	action:Update (me)
	T.eq (me.spot, me.seats [1], "its seat")
	action:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS)
	action:Update (me)
	T.eq (me.spot, me.place, "its place instead")
	order:SetMode (MODE.ALERT)
	local patroller, patrol = OnOrder (order, { x = 100, y = 0, z = 0 })
	patrol:Update (patroller)
	local first = patroller.spot
	patrol:OnMoveToFailure (patroller, GIB.FAIL_NO_PATH_EXISTS)
	patroller.draws = { 0.2, 0.3, 0.5 }
	patrol:Update (patroller)
	T.eq (patroller.spot ~= first, true, "another spot, before its rest is over")
	local far = GIB.STAY_CLOSE_RANGE * 3
	local _, squad = Close (2, { { x = 0, y = 0, z = 0 }, { x = far, y = 0, z = 0 } })
	local close = squad [2]
	close.action:Update (close.me)
	first = close.me.spot
	close.action:OnMoveToFailure (close.me, GIB.FAIL_NO_PATH_EXISTS)
	close.me.draws = { 0.9, 0.1 }
	close.action:Update (close.me)
	T.eq (close.me.spot ~= first, true, "another spot near its leader")
end)

T.test ("staging, a member whose stack is unreachable is staged where it stands", function ()
	local order, squad = Assault ()
	local me, stage = squad [2].me, squad [2].action
	stage:Update (me)
	T.eq (order:StagedAt (me), nil, "on its way")
	T.eq (stage:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS).type, Action.CONTINUE)
	stage:Update (me)
	T.eq (order:StagedAt (me) ~= nil, true,  "staged")
	T.eq (me.spot,                    me.at, "where it stands")
end)

-- A member with a danger near: a threat at `at`, to be cleared by `range`, in sight.
local function Endangered (order, place)
	local me, action, orders = OnOrder (order, place)
	me.at = { x = 100, y = 0, z = 0 }
	me.threat = { at = { x = 250, y = 0, z = 0 }, range = 200, visible = true }
	return me, action, orders
end

T.test ("a danger near, a member on orders or at ease retreats from it; one farther off is left alone", function ()
	local me, _, orders = Endangered (Muster ())
	local result = orders:Update (me)
	T.eq (result.type,        Action.SUSPEND_FOR, "the order's action suspends")
	T.eq (result.action.name, "LegsRetreat",      "for a retreat")
	local ease = GIB.LegsAtEase:New ()
	me.order = nil
	T.eq (ease:Update (me).action.name, "LegsRetreat", "at ease too")
	me.threat.at.x = 100 + 200 + 1
	T.eq (ease:Update (me).type, Action.CONTINUE, "a danger beyond its range is no reason to run")
	me.threat = nil
	T.eq (ease:Update (me).type, Action.CONTINUE, "none at all")
end)

T.test ("retreating, a member runs where the retreat search says, else straight away from the threat", function ()
	local me = Endangered (Muster ())
	me.wayFrom = { x = -500, y = 0, z = 0 }
	local retreat = GIB.LegsRetreat:New ()
	T.eq (retreat:Update (me).type, Action.CONTINUE)
	T.eq (me.spot,           me.wayFrom,      "where the search says")
	T.eq (me.gait,           GAIT.RUN,        "running")
	T.eq (me.wayAsked.at,    me.threat.at,    "asked from the threat")
	T.eq (me.wayAsked.range, me.threat.range, "to its range")
	local blind = Endangered (Muster ())
	GIB.LegsRetreat:New ():Update (blind)
	T.eq (blind.spot.x, 100 - 200, "straight away, the range off")
	T.eq (blind.spot.y, 0)
end)

T.test ("retreating, a member keeps its spot until the threat has moved, then plans again", function ()
	local me = Endangered (Muster ())
	me.wayFrom = { x = -500, y = 0, z = 0 }
	local retreat = GIB.LegsRetreat:New ()
	retreat:Update (me)
	me.threat.at = { x = 250 + GIB.RETREAT_MOVED - 1, y = 0, z = 0 }
	retreat:Update (me)
	T.eq (me.waysAsked, 1, "moved a little: the same way")
	me.threat.at = { x = 250 + GIB.RETREAT_MOVED + 1, y = 0, z = 0 }
	retreat:Update (me)
	T.eq (me.waysAsked, 2, "moved far: planned again")
end)

T.test ("at its spot and the danger still near, a retreat plans again from where it stands", function ()
	local me = Endangered (Muster ())
	me.wayFrom = { x = -50, y = 0, z = 0 }
	local retreat = GIB.LegsRetreat:New ()
	retreat:Update (me)
	T.eq (me.waysAsked, 1)
	me.at = { x = -50 + GIB.RETREAT_REACH - 1, y = 0, z = 0 }
	me.wayFrom = { x = -300, y = 0, z = 0 }
	retreat:Update (me)
	T.eq (me.waysAsked, 2, "asked again, from where it stands")
	T.eq (me.wayAsked.at, me.threat.at)
	T.eq (me.spot, me.wayFrom, "a range further")
end)

T.test ("retreated a safe distance, the threat gone, or out of its sight a while, a retreat is done", function ()
	local me = Endangered (Muster ())
	local retreat = GIB.LegsRetreat:New ()
	me.at = { x = 250 - GIB.RETREAT_CLEAR * 200 - 1, y = 0, z = 0 }
	T.eq (retreat:Update (me).type, Action.DONE, "a safe distance off")
	local gone = Endangered (Muster ())
	gone.threat = nil
	T.eq (GIB.LegsRetreat:New ():Update (gone).type, Action.DONE, "the threat gone")
	local hidden = Endangered (Muster ())
	local hiding = GIB.LegsRetreat:New ()
	hidden.threat.visible = false
	T.eq (hiding:Update (hidden).type, Action.CONTINUE, "just out of sight: it runs on")
	hidden.now = GIB.RETREAT_UNSEEN
	T.eq (hiding:Update (hidden).type, Action.DONE, "out of sight long enough")
	local seen = Endangered (Muster ())
	local watching = GIB.LegsRetreat:New ()
	seen.threat.visible = false
	watching:Update (seen)
	seen.threat.visible, seen.now = true, GIB.RETREAT_UNSEEN - 0.1
	watching:Update (seen)
	seen.threat.visible, seen.now = false, GIB.RETREAT_UNSEEN + 0.1
	T.eq (watching:Update (seen).type, Action.CONTINUE, "seen again meanwhile: the count starts over")
end)

T.test ("its way out unreachable, a retreat goes straight away from the threat, and failing that gives up", function ()
	local me = Endangered (Muster ())
	me.wayFrom = { x = -500, y = 0, z = 0 }
	local retreat = GIB.LegsRetreat:New ()
	retreat:Update (me)
	T.eq (retreat:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS).type, Action.CONTINUE, "another way")
	retreat:Update (me)
	T.eq (me.spot.x,    100 - 200, "straight away")
	T.eq (me.waysAsked, 1,         "the search not asked again")
	local result = retreat:OnMoveToFailure (me, GIB.FAIL_NO_PATH_EXISTS)
	T.eq (result.type, Action.DONE, "no way out: done")
	T.eq (result.priority, Action.RESULT_CRITICAL)
end)

T.test ("evacuating with no way out known, a member runs where the retreat search says, not straight away", function ()
	local order = Panicked (nil)
	local me, action = OnOrder (order, { x = 100, y = 0, z = 0 })
	me.wayFrom = { x = 900, y = 900, z = 0 }
	action:Update (me)
	T.eq (me.spot,           me.wayFrom,            "the search's")
	T.eq (me.wayAsked.at,    order.from,            "from the threat")
	T.eq (me.wayAsked.range, GIB.EVACUATE_DISTANCE, "as far as it evacuates")
end)

T.finish ()
