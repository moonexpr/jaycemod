-- nextsoldier.behavior.gib_behaviors' cohesion, read from the legs' teammates (LegsTeammates: the
-- squad's other members, where each stands and whether it is in a clear line), as L4D2's legs read
-- the team situation: a member staying close to its leader but covered by no teammate it can see
-- keeps closer still; a member in a mode that regroups, out of sight of every teammate for
-- GroupIdentity.WORRY_TIME, regroups, and waits the worry time again before it does once more; a
-- member told of no teammates does neither.
local T = dofile ("tests/harness.lua")
local F = dofile ("tests/fake_legs.lua")
local GroupIdentity = nextsoldier.behavior.group_identity
local GIB = nextsoldier.behavior.gib_behaviors
local MODE, GAIT = GroupIdentity.MODE, GIB.GAIT

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end
local function Distance (a, b) return math.sqrt ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function Close ()
	local order = GroupIdentity.Muster (P (0, 0))
	order:SetMode (MODE.CLOSE)
	local leader = F.OnOrder (order, P (50, 0))
	leader.at = P (0, 0)
	order:Lead (leader)
	local me, action = F.OnOrder (order, P (100, 0))
	me.at = P (0, 100)
	return order, leader, me, action
end

T.test ("staying close, a member near its leader covered by a teammate stays where it stands", function ()
	local _, _, me, action = Close ()
	me.teammates = { { at = P (0, 0), visible = true } }
	action:Update (me)
	T.eq (me.spot, me.at)
	T.eq (me.gait, GAIT.WALK)
end)

T.test ("staying close, a member near its leader but covered by no teammate it can see runs closer", function ()
	local _, _, me, action = Close ()
	me.teammates = { { at = P (0, 0), visible = false }, { at = P (2000, 0), visible = true } }
	action:Update (me)
	T.eq (Distance (me.spot, P (0, 0)) <= GIB.STAY_CLOSE_RADIUS + 0.001, true, "a spot near its leader")
	T.eq (me.gait, GAIT.RUN)
end)

T.test ("staying close, a member told of no teammates keeps to the range alone", function ()
	local _, _, me, action = Close ()
	action:Update (me)
	T.eq (me.spot, me.at)
	T.eq (me.gait, GAIT.WALK)
end)

local function Patrolling ()
	local order = GroupIdentity.Muster (P (0, 0))
	order:SetMode (MODE.ALERT)
	local me, action = F.OnOrder (order, P (100, 0))
	me.at = P (100, 0)
	return me, action
end

T.test ("patrolling out of sight of every teammate for the worry time, a member regroups", function ()
	local me, action = Patrolling ()
	me.teammates = { { at = P (0, 900), visible = false } }
	me.now = 0
	T.eq (action:Update (me).kind, nil, "its first update: in touch until shown otherwise")
	me.now = GroupIdentity.WORRY_TIME
	T.eq (action:Update (me).kind, nil, "not past the worry time yet")
	me.now = GroupIdentity.WORRY_TIME + 0.1
	local result = action:Update (me)
	T.eq (result.action and result.action.name, "LegsRegroup", "regroups")
	me.now = GroupIdentity.WORRY_TIME + 0.2
	T.eq (action:Update (me).kind, nil, "waits the worry time again")
end)

T.test ("patrolling with a teammate in sight, a member keeps patrolling", function ()
	local me, action = Patrolling ()
	me.teammates = { { at = P (0, 900), visible = true } }
	me.now = 0
	action:Update (me)
	me.now = GroupIdentity.WORRY_TIME * 3
	T.eq (action:Update (me).kind, nil)
end)

T.test ("patrolling with no teammates told of, a member never regroups for want of them", function ()
	local me, action = Patrolling ()
	me.now = 0
	action:Update (me)
	me.now = GroupIdentity.WORRY_TIME * 3
	T.eq (action:Update (me).kind, nil)
end)

T.finish ()
