-- nextsoldier.behavior.danger: how much of a threat an enemy is to a soldier or its friend, in
-- two tiers as L4D2's survivors judge it (SurvivorIntention::IsDangerousTo,
-- IsImmediatelyDangerousTo): DANGEROUS, it will reach us (alert, or close, or far but in a pack);
-- IMMEDIATE, it attacks now (very close, alert, facing, in a clear line). One behind cover is no
-- danger. A soldier is available for helping (SurvivorBot::IsAvailable) when not hit lately, under
-- no immediate threat and able to move. The worse of two threats is the higher tier, then the nearer.
local T = dofile ("tests/harness.lua")
local Danger = nextsoldier.behavior.danger
local TIER = Danger.TIER

local function Threat (fields)
	local threat = { range = 1000, alert = false, facing = false, lineClear = true, boss = false, packNear = 0 }
	for key, value in pairs (fields or {}) do threat [key] = value end
	return threat
end

T.test ("the tuning is defined", function ()
	for _, name in ipairs ({ "VERY_CLOSE", "MEDIUM_RANGE", "FAR_RANGE", "VERY_FAR", "PACK_RANGE", "PACK_SIZE", "HIT_GRACE" }) do
		T.defined (Danger [name], name)
	end
	T.eq (TIER.NONE < TIER.DANGEROUS and TIER.DANGEROUS < TIER.IMMEDIATE, true, "a worse tier is a greater number")
end)

T.test ("a far, calm enemy on its own is no danger", function ()
	T.eq (Danger.Rate (Threat ({ range = Danger.FAR_RANGE + 1 })), TIER.NONE)
end)

T.test ("an alert enemy is dangerous at any range short of very far", function ()
	T.eq (Danger.Rate (Threat ({ alert = true, range = Danger.VERY_FAR - 1 })), TIER.DANGEROUS)
end)

T.test ("a calm enemy too close for comfort is dangerous", function ()
	T.eq (Danger.Rate (Threat ({ range = Danger.MEDIUM_RANGE - 1 })), TIER.DANGEROUS)
	T.eq (Danger.Rate (Threat ({ range = Danger.MEDIUM_RANGE })), TIER.NONE, "at the range it is not")
end)

T.test ("a calm enemy farther off is dangerous in a pack", function ()
	local far = Danger.FAR_RANGE - 1
	T.eq (Danger.Rate (Threat ({ range = far, packNear = Danger.PACK_SIZE })),     TIER.DANGEROUS)
	T.eq (Danger.Rate (Threat ({ range = far, packNear = Danger.PACK_SIZE - 1 })), TIER.NONE)
end)

T.test ("a dangerous enemy behind cover is no danger yet", function ()
	T.eq (Danger.Rate (Threat ({ alert = true, range = 200, lineClear = false })), TIER.NONE)
end)

T.test ("an alert enemy very close, facing us in a clear line, is immediate", function ()
	local close = Danger.VERY_CLOSE - 1
	T.eq (Danger.Rate (Threat ({ range = close, alert = true, facing = true })), TIER.IMMEDIATE)
	T.eq (Danger.Rate (Threat ({ range = close, alert = true, facing = false })), TIER.DANGEROUS, "not looking at us")
	T.eq (Danger.Rate (Threat ({ range = close, alert = false, facing = true })), TIER.DANGEROUS, "not roused")
	T.eq (Danger.Rate (Threat ({ range = close, alert = true, facing = true, lineClear = false })), TIER.NONE, "behind cover")
end)

T.test ("a boss is dangerous out to very far, and immediate within medium range", function ()
	T.eq (Danger.Rate (Threat ({ boss = true, range = Danger.VERY_FAR - 1 })),     TIER.DANGEROUS)
	T.eq (Danger.Rate (Threat ({ boss = true, range = Danger.VERY_FAR })),         TIER.NONE)
	T.eq (Danger.Rate (Threat ({ boss = true, range = Danger.MEDIUM_RANGE - 1 })), TIER.IMMEDIATE)
end)

T.test ("the worst of several ratings is the highest tier", function ()
	T.eq (Danger.Worst ({ TIER.NONE, TIER.IMMEDIATE, TIER.DANGEROUS }), TIER.IMMEDIATE)
	T.eq (Danger.Worst ({}),                                            TIER.NONE)
end)

T.test ("the more dangerous of two threats is the higher tier, then the nearer", function ()
	local far, near = Threat ({ alert = true, range = 900 }), Threat ({ alert = true, range = 400 })
	local calm = Threat ({ range = 50, alert = false, facing = false })
	T.eq (Danger.MoreDangerous (far, near), near, "both dangerous: the nearer")
	T.eq (Danger.MoreDangerous (calm, far), calm, "a calm one too close for comfort and a far alert one are both dangerous: the nearer")
	local none = Threat ({ range = 1200 })
	T.eq (Danger.MoreDangerous (none, far),                       far, "a danger over none")
	T.eq (Danger.MoreDangerous (none, Threat ({ range = 1100 })), nil, "neither dangerous: no opinion")
end)

T.test ("a soldier is available unless hit lately, under immediate threat or unable to move", function ()
	T.eq (Danger.Available ({ hurtSince = nil, worst = TIER.DANGEROUS, canMove = true }), true)
	T.eq (Danger.Available ({ hurtSince = Danger.HIT_GRACE - 0.1, worst = TIER.NONE, canMove = true }), false, "beaten upon")
	T.eq (Danger.Available ({ hurtSince = Danger.HIT_GRACE, worst = TIER.NONE, canMove = true }), true, "the grace over")
	T.eq (Danger.Available ({ hurtSince = nil, worst = TIER.IMMEDIATE, canMove = true }), false, "under imminent threat")
	T.eq (Danger.Available ({ hurtSince = nil, worst = TIER.NONE, canMove = false }), false, "cannot move")
end)

T.finish ()
