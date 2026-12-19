-- battle_brawlers.sniper: the objective a lurking sniper overlooks (TF2's
-- CTFBot::SetupSniperSpotAccumulation's goal entity: the payload cart, the bot's control point), the
-- odds its mission is drawn by, and the trespasser a dominating one keeps to.
local T = dofile ("tests/harness.lua")
local Teams = gameplay.teams
local Sniper = T.require ("battle_brawlers.sniper")

local RED, BLUE = Teams.RED, Teams.BLUE

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end

local function Point (fields)
	local point =
	{
		pos = fields.pos,
		owner = fields.owner,
		locked = fields.locked or false,
		inRound = fields.inRound ~= false,
		hidden = false,
		mayCapture = { [RED] = fields.red ~= false, [BLUE] = fields.blue ~= false }
	}
	return point
end

T.test ("payload: the team's own cart to push, else the enemy's to block", function ()
	local pos, defending = Sniper.Goal ({ carts = { [BLUE] = { pos = P (1, 0) } } }, BLUE)
	T.eq (pos.x,     1,     "its own cart")
	T.eq (defending, false, "pushing")
	pos, defending = Sniper.Goal ({ carts = { [BLUE] = { pos = P (1, 0) } } }, RED)
	T.eq (pos.x,     1,    "the enemy's cart")
	T.eq (defending, true, "blocking")
end)

T.test ("points: one it may capture first, else its own the enemy may capture; none live, no goal", function ()
	local field =
	{
		carts = {},
		points =
		{
			Point ({ pos = P (1, 0), owner = RED, blue = true }),
			Point ({ pos = P (2, 0), owner = BLUE, red = true, blue = false })
		}
	}
	local pos, defending = Sniper.Goal (field, RED)
	T.eq (pos.x,     2,     "RED attacks BLU's point")
	T.eq (defending, false, "attacking")
	field.points [2].mayCapture [RED] = false
	pos, defending = Sniper.Goal (field, RED)
	T.eq (pos.x,     1,    "RED holds its own")
	T.eq (defending, true, "defending")
	field.points [1].locked = true
	T.eq (Sniper.Goal (field, RED), nil, "a locked point is fought over by no one")
end)

T.test ("flags: its own flag's home, defending it, where carts and points give none", function ()
	local field = { carts = {}, flags = { [RED] = { home = P (5, 0), pos = P (9, 0) }, [BLUE] = { home = P (7, 0) } } }
	local pos, defending = Sniper.Goal (field, RED)
	T.eq (pos.x,                                         5,    "its flag's home, not where the flag is now")
	T.eq (defending,                                     true, "defending")
	T.eq (Sniper.Goal ({ carts = {}, flags = {} }, RED), nil,  "no flag of its own")
end)

T.test ("a trespasser: the enemy in the zone nearest the sniper; none in it, none", function ()
	local zone = { center = P (0, 0), radius = 500 }
	local near, far, out = { handle = "near", pos = P (100, 0) }, { handle = "far", pos = P (-400, 0) }, { handle = "out", pos = P (900, 0) }
	T.eq (Sniper.Trespasser ({ far, out, near }, zone, P (1000, 0)), near, "the nearest of those in it")
	T.eq (Sniper.Trespasser ({ out }, zone, P (1000, 0)),            nil,  "none in it")
	T.eq (Sniper.Trespasser ({ near }, nil, P (1000, 0)),            nil,  "no zone")
end)

-- A sniper's mission is a draw by these odds (snipe's Draw): most dominate the open ground of the
-- front, some roam it, a few lurk over the objective; an attacking side's roam more.
T.test ("the missions' odds, an attacking side's leaning to roaming", function ()
	local holding, attacking = Sniper.Odds (false), Sniper.Odds (true)
	T.eq (holding.dominate > holding.objective, true,             "most dominate")
	T.eq (attacking.roam > holding.roam,        true,             "attacking, more roam")
	T.eq (attacking.dominate,                   holding.dominate, "the rest alike")
end)

-- TF2's CTFBotSniperAttack::IsImmediateThreat: an enemy sniper aiming at it, or a medic, first.
T.test ("an immediate threat: an enemy sniper aiming its way, else a medic; the nearest of them", function ()
	local me = P (0, 0)
	local aiming = { handle = "aiming", pos = P (2000, 0), class = "sniper", forward = { x = -1, y = 0, z = 0 } }
	local aside = { handle = "aside", pos = P (1000, 0), class = "sniper", forward = { x = 0, y = 1, z = 0 } }
	local medic = { handle = "medic", pos = P (1500, 0), class = "medic", forward = { x = 0, y = 1, z = 0 } }
	local soldier = { handle = "soldier", pos = P (100, 0), class = "soldier", forward = { x = -1, y = 0, z = 0 } }
	T.eq (Sniper.Immediate ({ soldier, aside, medic, aiming }, me), medic,  "the nearest: the medic")
	T.eq (Sniper.Immediate ({ soldier, aside, aiming }, me),        aiming, "a sniper aiming its way")
	T.eq (Sniper.Immediate ({ soldier, aside }, me),                nil,    "none: a sniper looking aside is not")
end)

-- TF2's CTFBotSniperAttack::SelectTargetPoint: the head (a unit above the eyes), where the line to
-- it is clear; else the chest (the centre, which its aim reads already).
T.test ("its aim's lift: to the head over the centre where the head is clear, else none", function ()
	T.eq (Sniper.AimLift (true, 64, 36),  64 + Sniper.HEAD_ABOVE_EYE - 36, "the head")
	T.eq (Sniper.AimLift (false, 64, 36), 0,                               "the chest")
end)

T.test ("the tuning is defined", function ()
	for _, name in ipairs ({ "ATTACK_LINGER", "MELEE_RANGE", "VISION_RANGE", "SCOPE_LEVEL", "CLOSE_RANGE", "ATTACK_ROAM", "AIMING_DOT", "HEAD_ABOVE_EYE" }) do
		T.defined (Sniper [name], name)
	end
end)

T.finish ()
