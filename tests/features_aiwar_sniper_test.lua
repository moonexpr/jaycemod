-- features.aiwar.sniper: what a sniper overlooks (TF2's CTFBot::SetupSniperSpotAccumulation's goal
-- entity: the payload cart, the bot's control point) and which spot it makes its home
-- (CTFBotSniperLurk::FindHint, FindNewHome).
local T = dofile ("tests/harness.lua")
local Teams = gameplay.teams
local Sniper = T.require ("features.aiwar.sniper")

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

local function Spot (x, y) return { vantage = P (x, y), theater = P (x + 2000, y) } end

T.test ("a first home: the free spot the turn lands on; all taken, it doubles up", function ()
	local spots = { Spot (0, 0), Spot (1000, 0), Spot (2000, 0) }
	local taken = function (spot) return spot == spots [1] end
	T.eq (Sniper.Pick (spots, nil, 0, taken, 0),                       spots [2], "the first free")
	T.eq (Sniper.Pick (spots, nil, 0, taken, 1),                       spots [3], "the next free")
	T.eq (Sniper.Pick (spots, nil, 0, function () return true end, 0), spots [1], "doubled up")
	T.eq (Sniper.Pick ({}, nil, 0, taken, 0),                          nil,       "none")
end)

T.test ("bored once, it moves to a free spot near its last; with none near it fails; bored again, anywhere", function ()
	local spots = { Spot (0, 0), Spot (Sniper.NEAR_SPOT - 1, 0), Spot (Sniper.NEAR_SPOT * 3, 0) }
	local free = function () return false end
	T.eq (Sniper.Pick (spots, spots [1], 1, free, 1), spots [2], "near its last")
	local far = { spots [1], spots [3] }
	T.eq (Sniper.Pick (far, spots [1], 1, free, 0), nil,       "nothing near")
	T.eq (Sniper.Pick (far, spots [1], 2, free, 1), spots [3], "failed twice: anywhere")
end)

T.test ("the tuning is defined", function ()
	for _, name in ipairs ({ "PATIENCE", "TARGET_LINGER", "ATTACK_LINGER", "MELEE_RANGE", "FLEE_RANGE", "HOME_RANGE",
		"NEAR_SPOT", "FIND_HOME_WAIT", "VISION_RANGE", "SCOPE_LEVEL", "RETREAT_TIME", "RETREAT_COVER", "CLAIM_TERM",
		"HURT_RETREAT", "CLOSE_RANGE" }) do
			T.defined (Sniper [name], name)
		end
end)

T.finish ()
