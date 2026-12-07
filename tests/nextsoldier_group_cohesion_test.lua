-- nextsoldier.behavior.group_identity's cohesion, as L4D2's SurvivorTeamSituation keeps it: how
-- many teammates cover a member (within NEIGHBOR_RANGE with a clear line), which members are
-- orphaned (no other within NEIGHBOR_RANGE), which orphan is a member's own to go and cover (the
-- one it is nearest to by travel, nearer than any other member), and when a member out of sight
-- of every teammate for WORRY_TIME should regroup.
local T = dofile ("tests/harness.lua")
local GroupIdentity = nextsoldier.behavior.group_identity

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end

T.test ("the tuning is defined", function ()
	T.defined (GroupIdentity.NEIGHBOR_RANGE, "NEIGHBOR_RANGE")
	T.defined (GroupIdentity.WORRY_TIME,     "WORRY_TIME")
end)

T.test ("coverage counts the teammates near enough and in a clear line", function ()
	local near = GroupIdentity.NEIGHBOR_RANGE - 1
	local teammates =
	{
		{ at = P (near, 0), visible = true },
		{ at = P (0, near), visible = false },
		{ at = P (GroupIdentity.NEIGHBOR_RANGE + 1, 0), visible = true }
	}
	T.eq (GroupIdentity.Coverage (P (0, 0), teammates), 1)
	T.eq (GroupIdentity.Coverage (P (0, 0), {}), 0, "alone")
end)

T.test ("an orphan is a member with no other within neighbour range", function ()
	local members =
	{
		{ who = "a", at = P (0, 0) },
		{ who = "b", at = P (100, 0) },
		{ who = "c", at = P (2000, 0) }
	}
	local orphans = GroupIdentity.Orphans (members)
	T.eq (#orphans,        1)
	T.eq (orphans [1].who, "c")
	T.eq (#GroupIdentity.Orphans ({ members [1] }), 1, "a member alone in the squad is orphaned")
end)

-- Travel distances by name: a map of "from>to" to a distance; a pair not in it is unreachable.
local function Travel (table)
	return function (from, to) return table [from .. ">" .. to] end
end

T.test ("the orphan a member owns is the one it is nearest to by travel, nearer than any other member", function ()
	local members =
	{
		{ who = "me", at = P (0, 0) },
		{ who = "buddy", at = P (100, 0) },
		{ who = "far", at = P (2000, 0) }
	}
	T.eq (GroupIdentity.OwnedOrphan ("me", members, Travel ({ ["me>far"] = 2000, ["buddy>far"] = 2100 })), "far")
	T.eq (GroupIdentity.OwnedOrphan ("me", members, Travel ({ ["me>far"] = 2000, ["buddy>far"] = 1900 })), nil, "the buddy is nearer: its orphan")
	T.eq (GroupIdentity.OwnedOrphan ("me", members, Travel ({ ["buddy>far"] = 1900 })), nil, "unreachable to me")
	T.eq (GroupIdentity.OwnedOrphan ("me", members, Travel ({ ["me>far"] = 2000 })), "far", "unreachable to the buddy: mine")
end)

T.test ("an orphan is never its own; of two the nearer is owned", function ()
	local members =
	{
		{ who = "me", at = P (0, 0) },
		{ who = "x", at = P (2000, 0) },
		{ who = "y", at = P (-3000, 0) }
	}
	T.eq (GroupIdentity.OwnedOrphan ("x", members, Travel ({ ["x>y"] = 100, ["x>me"] = 100 })), "me", "an orphan itself, it owns another")
	T.eq (GroupIdentity.OwnedOrphan ("me", members, Travel ({ ["me>x"] = 2000, ["me>y"] = 3000 })), "x")
end)

T.test ("out of sight of every teammate for the worry time, a member should regroup", function ()
	T.eq (GroupIdentity.OutOfTouch (GroupIdentity.WORRY_TIME + 0.1), true)
	T.eq (GroupIdentity.OutOfTouch (GroupIdentity.WORRY_TIME),       false)
	T.eq (GroupIdentity.OutOfTouch (0),                              false)
end)

T.finish ()
