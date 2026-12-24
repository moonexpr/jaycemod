-- includes.headcrab: the headcrab's pure rules (docs/headcrab-class-plan.md): what is behind a
-- victim and in reach of its head, whether a crab may latch and what a leap's contact does, the
-- crab's states, where it burrows out, and the record of a body it takes. No GMod global is read.
local T = dofile ("tests/harness.lua")
local Headcrab = T.require ("includes.headcrab")

local STATE, REFUSALS = Headcrab.STATE, Headcrab.REFUSALS

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end

-- A victim at the origin facing east (+x): behind it is west.
local VICTIM, EAST = P (0, 0, 0), P (1, 0, 0)

T.test ("the engine's names are one table, each a string, a list of strings or a number", function ()
	local names = Headcrab.UNVERIFIED
	T.eq (type (names.MODEL),           "string", "the crab's model")
	T.eq (type (names.HEAD_ATTACHMENT), "string", "the head's attachment")
	T.eq (type (names.HEAD_BONE),       "string", "the head's bone")
	for _, key in ipairs ({ "BURROW_OUT", "IDLE", "RUN", "LEAP" }) do
		T.eq (type (names.SEQUENCES [key]), "string", "the sequence " .. key)
	end
	for _, key in ipairs ({ "BURROW_OUT", "ATTACK", "BITE", "PAIN", "DIE" }) do
		T.eq (type (names.SOUNDS [key]), "string", "the sound " .. key)
	end
	T.defined (names.HULL_HALF_WIDTH, "the hull's half width")
	T.defined (names.HULL_HEIGHT,     "the hull's height")
	T.defined (names.VIEW_HEIGHT,     "the eyes' height")
	T.defined (names.BURROW_SECONDS,  "the burrow's duration")
end)

T.test ("the crab's body is a movement body by the table's hull, its eyes inside it", function ()
	local body, names = Headcrab.BODY, Headcrab.UNVERIFIED
	T.eq (body.hullMax.x,             names.HULL_HALF_WIDTH,  "half width")
	T.eq (body.hullMin.x,             -names.HULL_HALF_WIDTH, "the other side")
	T.eq (body.hullMax.z,             names.HULL_HEIGHT,      "height")
	T.eq (body.duckHullMax.z,         names.HULL_HEIGHT,      "crouching changes nothing")
	T.eq (body.view,                  names.VIEW_HEIGHT,      "eyes")
	T.eq (body.duckView,              names.VIEW_HEIGHT,      "eyes crouching")
	T.eq (body.view < body.hullMax.z, true,                   "the eyes are inside the hull")
	for key in pairs (gameplay.movement.TF2) do T.eq (body [key] ~= nil, true, "says " .. key .. ", as any body") end
	T.eq (Headcrab.BODY, Headcrab.BODY, "one table, so a hull check by identity holds")
end)

T.test ("behind is dead astern and sixty degrees either side of it, across the ground", function ()
	local dot = Headcrab.BEHIND_DOT
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-50, 0), dot),  true,  "dead astern")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (50, 0), dot),   false, "in front")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (0, 50), dot),   false, "beside")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (0, -50), dot),  false, "the other side")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-50, 40), dot), true,  "astern and a little aside")
end)

T.test ("behind takes a dot over its threshold: one exactly at it is not behind", function ()
	-- the way from the crab to the victim is exactly east: its dot with east is exactly 1
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-10, 0), 1),     false, "a dot of 1 is not over 1")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-10, 0), 0.999), true,  "and is over 0.999")
	-- a 3-4-5 triangle: the way to the victim is (0.6, 0.8), its dot with east exactly 0.6
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-3, -4), 0.6),  false, "a dot of 0.6 is not over 0.6")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-3, -4), 0.59), true,  "and is over 0.59")
end)

T.test ("behind leaves height out: of the crab's place and of the victim's facing", function ()
	local dot = Headcrab.BEHIND_DOT
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (-50, 0, 500), dot), true,  "a crab far above, astern")
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (50, 0, -500), dot), false, "a crab far below, in front")
	-- a victim looking steeply up and east faces east
	local steeplyUp = P (0.1, 0, 0.99)
	T.eq (Headcrab.IsBehind (VICTIM, steeplyUp, P (-50, 0), dot), true, "the facing's pitch is not its direction")
end)

T.test ("behind is false where there is no direction to judge by", function ()
	T.eq (Headcrab.IsBehind (VICTIM, EAST, P (0, 0, 30), Headcrab.BEHIND_DOT), false, "a crab on top of the victim")
	T.eq (Headcrab.IsBehind (VICTIM, P (0, 0, 1), P (-50, 0), Headcrab.BEHIND_DOT), false, "a victim looking straight up")
end)

T.test ("a contact is judged from where the crab came from: back along its flight across the ground", function ()
	local back = Headcrab.APPROACH_BACK
	local from = Headcrab.ApproachPoint (P (10, 5, 90), P (3, 0, -4), back)
	T.near (from.x, 10 - back, 1e-9, "back along the way it flies, across the ground alone")
	T.near (from.y, 5,         1e-9, "not aside")
	T.eq (from.z, 90, "its height kept")
	local aslant = Headcrab.ApproachPoint (P (0, 0, 0), P (1, 1, 0), back)
	T.near (aslant.x, -back / math.sqrt (2), 1e-9, "whichever way that is")
	local dropped = Headcrab.ApproachPoint (P (10, 5, 90), P (0, 0, -1), back)
	T.eq (dropped.x, 10, "falling straight down it came from where it is")
	T.eq (dropped.y, 5,  "exactly")
	-- on a victim's head past its middle, having come over its back: behind by where it came from
	local victim, facing = P (0, 0, 0), P (1, 0, 0)
	T.eq (Headcrab.IsBehind (victim, facing, P (20, 0, 90), Headcrab.BEHIND_DOT), false, "where it is: in front")
	local came = Headcrab.ApproachPoint (P (20, 0, 90), P (1, 0, -1), back)
	T.eq (Headcrab.IsBehind (victim, facing, came, Headcrab.BEHIND_DOT), true, "where it came from: behind")
	T.eq (back >= 48, true, "further back than a crab can be past a victim's middle and touch it")
end)

T.test ("no rule asks how high a leap's contact lands: the crab climbs to the head", function ()
	T.eq (Headcrab.IsOnBody,           nil, "no height rule")
	T.eq (Headcrab.LATCH_HEIGHT_SHARE, nil, "no share of the victim's height")
	T.eq (Headcrab.REFUSALS.LOW,       nil, "no refusal for a low contact")
end)

T.test ("the leap is swept a little over one tick's flight ahead, so contact is contact", function ()
	local tick = 1 / 66
	T.eq (Headcrab.LATCH_RANGE >= Headcrab.LEAP_SPEED * tick, true, "no tick's flight passes a body unswept")
	T.eq (Headcrab.LATCH_RANGE <= 16,                         true, "and nothing is struck from afar")
end)

-- A leap's contact with everything in the crab's favour.
local function Facts (changed)
	local facts =
	{
		state = STATE.LEAPING,
		allied = false,
		victimAlive = true,
		victimIsPlayer = true,
		victimIsCrab = false,
		behind = true
	}
	for key, value in pairs (changed or {}) do facts [key] = value end
	return facts
end

T.test ("a crab out of the ground, behind a living enemy player, may latch", function ()
	local may, why = Headcrab.MayLatch (Facts ())
	T.eq (may,                                                 true, "it may")
	T.eq (why,                                                 nil,  "with no refusal")
	T.eq (Headcrab.MayLatch (Facts ({ state = STATE.LOOSE })), true, "loose or mid-leap alike")
end)

T.test ("each thing against a latch refuses it by its own name", function ()
	local cases =
	{
		{ { state = STATE.BURROWING }, REFUSALS.NOT_LOOSE },
		{ { state = STATE.NONE }, REFUSALS.NOT_LOOSE },
		{ { allied = true }, REFUSALS.ALLY },
		{ { victimAlive = false }, REFUSALS.DEAD },
		{ { victimIsPlayer = false }, REFUSALS.NOT_A_PLAYER },
		{ { victimIsCrab = true }, REFUSALS.CRAB },
		{ { behind = false }, REFUSALS.FRONT }
	}
	local named = {}
	for _, case in ipairs (cases) do
		local may, why = Headcrab.MayLatch (Facts (case [1]))
		T.eq (may,        false,    tostring (case [2]) .. " refuses")
		T.eq (why,        case [2], tostring (case [2]) .. " by name")
		T.eq (type (why), "string", "a refusal is a name")
		named [why] = true
	end
	for name, refusal in pairs (REFUSALS) do T.eq (named [refusal], true, name .. " has a case") end
end)

T.test ("refusals come in the order the plan names them, the first that holds", function ()
	local _, why = Headcrab.MayLatch (Facts ({ allied = true, victimAlive = false, behind = false }))
	T.eq (why, REFUSALS.ALLY, "an ally before all else about the victim")
	_, why = Headcrab.MayLatch (Facts ({ victimIsCrab = true, behind = false }))
	T.eq (why, REFUSALS.CRAB, "what the victim is before where the crab came from")
	_, why = Headcrab.MayLatch (Facts ({ state = STATE.BURROWING, allied = true }))
	T.eq (why, REFUSALS.NOT_LOOSE, "the crab's own state first")
end)

T.test ("a leap's contact latches, bites or passes", function ()
	local STRIKE = Headcrab.STRIKE
	T.eq (Headcrab.StrikeOf (Facts ()),                            STRIKE.LATCH, "from behind: a latch")
	T.eq (Headcrab.StrikeOf (Facts ({ behind = false })),          STRIKE.BITE,  "from the front: a bite")
	T.eq (Headcrab.StrikeOf (Facts ({ victimIsPlayer = false })),  STRIKE.BITE,  "an enemy that is no player: a bite")
	T.eq (Headcrab.StrikeOf (Facts ({ victimIsCrab = true })),     STRIKE.BITE,  "an enemy crab: a bite")
	T.eq (Headcrab.StrikeOf (Facts ({ allied = true })),           STRIKE.PASS,  "an ally: nothing")
	T.eq (Headcrab.StrikeOf (Facts ({ victimAlive = false })),     STRIKE.PASS,  "the dead: nothing")
	T.eq (Headcrab.StrikeOf (Facts ({ state = STATE.BURROWING })), STRIKE.PASS,  "a crab still in the ground: nothing")
	T.eq (Headcrab.BITE_DAMAGE,                                    10,           "a bite is the operator's ten")
end)

T.test ("the crab burrows out once, then leaps and lands as often as it likes", function ()
	T.eq (Headcrab.MoveState (STATE.BURROWING, STATE.LOOSE),          STATE.LOOSE, "out of the ground")
	T.eq (Headcrab.MoveState (STATE.LOOSE, STATE.LEAPING),            STATE.LEAPING, "a leap")
	T.eq (Headcrab.MoveState (STATE.LEAPING, STATE.LOOSE),            STATE.LOOSE, "landed")
	T.eq (Headcrab.States:New (STATE.BURROWING):Is (STATE.BURROWING), true, "States is a state machine's definition")
end)

T.test ("a move the states do not allow is refused", function ()
	local refused =
	{
		{ STATE.BURROWING, STATE.LEAPING },
		{ STATE.LOOSE, STATE.BURROWING },
		{ STATE.LEAPING, STATE.BURROWING },
		{ STATE.LOOSE, STATE.LOOSE },
		{ STATE.LOOSE, STATE.NONE }
	}
	for _, move in ipairs (refused) do
		local ok, err = pcall (Headcrab.MoveState, move [1], move [2])
		T.eq (ok, false, move [1] .. " to " .. move [2] .. " is refused")
		T.eq (tostring (err):find ("no transition", 1, true) ~= nil, true, "by the machine: " .. tostring (err))
		T.eq (Headcrab.CanMoveState (move [1], move [2]), false, "and asked first, answered no")
	end
	T.eq (Headcrab.CanMoveState (STATE.LOOSE, STATE.LEAPING), true,  "a move it allows is answered yes")
	T.eq (pcall (Headcrab.MoveState, 99, STATE.LOOSE),        false, "a state that is none of them is refused")
end)

T.test ("a leap ends by the clock, at its time or on landing; no other state does", function ()
	local burrow, leap = Headcrab.UNVERIFIED.BURROW_SECONDS, Headcrab.LEAP_SECONDS
	-- since is 0: a sum of times is not exact, and the edges here are
	local function Next (state, since, now, onGround)
		return Headcrab.NextState ({ state = state, since = since, now = now, onGround = onGround })
	end
	T.eq (Next (STATE.BURROWING, 0, burrow - 0.01, true),       nil,         "a burrow is not this clock's")
	T.eq (Next (STATE.BURROWING, 0, burrow + 60, true),         nil,         "however long: the server's timer ends it")
	T.eq (Next (STATE.LEAPING, 0, leap, false),                 STATE.LOOSE, "a leap spent in the air")
	T.eq (Next (STATE.LEAPING, 0, leap - 0.01, false),          nil,         "still in the air")
	T.eq (Next (STATE.LEAPING, 0, Headcrab.LEAP_LIFTOFF, true), STATE.LOOSE, "landed early")
	T.eq (Next (STATE.LEAPING, 0, 0, true),                     nil,         "not landed before it has left the ground")
	T.eq (Next (STATE.LOOSE, 0, 1000, true),                    nil,         "loose until it leaps")
	T.eq (Next (STATE.NONE, 0, 1000, true),                     nil,         "no crab, no state")
	T.defined (Headcrab.LEAP_COOLDOWN, "the leap's cooldown")
end)

T.test ("a leap goes the way the crab looks, up off the ground", function ()
	local velocity = Headcrab.LeapVelocity (P (1, 0, 0))
	T.eq (velocity.x, Headcrab.LEAP_SPEED, "its speed, ahead")
	T.eq (velocity.y, 0,                   "none aside")
	T.eq (velocity.z, Headcrab.LEAP_UP,    "and its lift")
	local up = Headcrab.LeapVelocity (P (0.6, 0, 0.8))
	T.near (up.x, Headcrab.LEAP_SPEED * 0.6,                    1e-9, "aimed up: less ahead")
	T.near (up.z, Headcrab.LEAP_SPEED * 0.8 + Headcrab.LEAP_UP, 1e-9, "more up")
	local down = Headcrab.LeapVelocity (P (0, 0, -1))
	T.eq (down.z >= Headcrab.LEAP_UP, true, "aimed at the floor it still leaves it")
end)

T.test ("the crab plays a sequence by its state, and by whether it moves while loose", function ()
	local SEQUENCES = Headcrab.UNVERIFIED.SEQUENCES
	T.eq (Headcrab.SequenceFor (STATE.BURROWING, false), SEQUENCES.BURROW_OUT, "coming out of the ground")
	T.eq (Headcrab.SequenceFor (STATE.BURROWING, true), SEQUENCES.BURROW_OUT, "which it does standing still")
	T.eq (Headcrab.SequenceFor (STATE.LOOSE, false), SEQUENCES.IDLE, "loose, still")
	T.eq (Headcrab.SequenceFor (STATE.LOOSE, true), SEQUENCES.RUN, "loose, moving")
	T.eq (Headcrab.SequenceFor (STATE.LEAPING, true), SEQUENCES.LEAP, "mid-leap")
	T.eq (Headcrab.SequenceFor (STATE.NONE, true), SEQUENCES.RUN, "no state yet (a client before it hears): loose")
	T.eq (Headcrab.SequenceFor (STATE.NONE, false), SEQUENCES.IDLE, "and still")
end)

T.test ("the classes, the weapon and the networked state are named once, for sand", function ()
	T.eq (Headcrab.CLASS,                            "player_hl2_headcrab", "the crab's class, HL2's by its name")
	T.eq (Headcrab.HOST_CLASS,                       "player_headcrab_host", "the possessed body's, of no universe")
	T.eq (Headcrab.WEAPON,                           "weapon_sand_headcrab", "the weapon")
	T.eq (Headcrab.STATE_KEY,                        "sand_headcrab_state", "the state's key")
	T.eq (Headcrab.HOST_CLASS:find ("^player_hl2_"), nil, "no roster rule takes the host for a class of HL2's")
end)

-- Where a crab burrows out
-- ------------------------

local function Rules (changed)
	local rules = { fieldOpen = true, Sees = function () return false end, IsBarred = function () return false end }
	for key, value in pairs (changed or {}) do rules [key] = value end
	return rules
end

local function First (low) return low end
local function Last (_, high) return high end

T.test ("no spot while the field is shut, and none where there are none", function ()
	local spots = { P (0, 0), P (5000, 0) }
	T.eq (Headcrab.PickSpawn (spots, {}, Rules ({ fieldOpen = false }), First), nil, "the field shut")
	T.eq (Headcrab.PickSpawn ({}, {}, Rules (), First),                         nil, "no spots")
	T.eq (Headcrab.PickSpawn ({}, { P (0, 0) }, Rules (), First),               nil, "no spots, an enemy about")
end)

T.test ("with the field shut neither the spots nor the random source is asked", function ()
	local asked = 0
	local function Asked ()
		asked = asked + 1
		return 1
	end
	local rules = Rules ({ fieldOpen = false, Sees = Asked, IsBarred = Asked })
	Headcrab.PickSpawn ({ P (0, 0) }, { P (5000, 0) }, rules, Asked)
	T.eq (asked, 0, "nothing asked")
end)

T.test ("a spot within the minimum distance of an enemy is dropped, one exactly at it kept", function ()
	local min = Headcrab.MIN_ENEMY_DISTANCE
	local enemy = P (0, 0)
	T.eq (Headcrab.PickSpawn ({ P (min - 1, 0) }, { enemy }, Rules (), First), nil, "too near")
	local at = P (min, 0)
	T.eq (Headcrab.PickSpawn ({ at }, { enemy }, Rules (), First), at, "exactly the minimum away")
	local near, far = P (100, 0), P (min + 100, 0)
	T.eq (Headcrab.PickSpawn ({ near, far }, { enemy }, Rules (), First), far, "the near one dropped, the far one left")
	T.eq (Headcrab.PickSpawn ({ far }, { enemy, P (min + 150, 0) }, Rules (), First), nil, "near any enemy is near")
end)

T.test ("a spot an enemy sees is dropped, and a barred one", function ()
	local min = Headcrab.MIN_ENEMY_DISTANCE
	local enemy, seen, hidden, barred = P (0, 0), P (min + 10, 0), P (min + 20, 0), P (min + 30, 0)
	local rules = Rules (
		{
			Sees = function (who, spot)
				T.eq (who, enemy, "Sees is asked of the enemy itself")
				return spot == seen
			end,
			IsBarred = function (spot) return spot == barred end
		}
	)
	for _, draw in ipairs ({ First, Last }) do
		T.eq (Headcrab.PickSpawn ({ seen, hidden, barred }, { enemy }, rules, draw), hidden, "only the hidden one is left")
	end
	T.eq (Headcrab.PickSpawn ({ seen, barred }, { enemy }, rules, First), nil, "every spot dropped: none")
end)

-- A source that walks a fixed sequence, so a run is the same every time.
local function Sequence (seed)
	local state = seed
	return function (low, high)
		state = (state * 1103515245 + 12345) % 2147483648
		return low + state % (high - low + 1)
	end
end

T.test ("the draw is from the band of spots near enough to the fight, not from those beyond it", function ()
	local min, max = Headcrab.MIN_ENEMY_DISTANCE, Headcrab.MAX_ENEMY_DISTANCE
	local enemy = P (0, 0)
	local inBand, atEdge, beyond = P (min + 100, 0), P (max, 0), P (max + 1, 0)
	for seed = 1, 40 do
		local spot = Headcrab.PickSpawn ({ beyond, inBand, atEdge }, { enemy }, Rules (), Sequence (seed))
		T.eq (spot == inBand or spot == atEdge, true, "seed " .. seed .. ": within the band, its far edge included")
	end
	T.eq (max > min, true, "the band has a width")
end)

T.test ("with no spot in the band the draw is from those beyond it", function ()
	local max = Headcrab.MAX_ENEMY_DISTANCE
	local far, farther = P (max + 500, 0), P (max + 900, 0)
	local drawn = {}
	for seed = 1, 40 do drawn [Headcrab.PickSpawn ({ far, farther }, { P (0, 0) }, Rules (), Sequence (seed))] = true end
	T.eq (drawn [far] and drawn [farther], true, "either of them")
end)

T.test ("the band is by the nearest enemy: a spot far from one and near another is in it", function ()
	local min, max = Headcrab.MIN_ENEMY_DISTANCE, Headcrab.MAX_ENEMY_DISTANCE
	local west, east = P (0, 0), P (50000, 0)
	local byEast, nowhere = P (50000, min + 1), P (25000, 0)
	for seed = 1, 20 do
		T.eq (Headcrab.PickSpawn ({ nowhere, byEast }, { west, east }, Rules (), Sequence (seed)), byEast, "seed " .. seed)
	end
	T.eq (25000 > max, true, "the other is beyond the band of both")
end)

T.test ("the same source draws the same spot", function ()
	local spots = {}
	for i = 1, 50 do spots [i] = P (Headcrab.MIN_ENEMY_DISTANCE + i * 10, 0) end
	local a = Headcrab.PickSpawn (spots, { P (0, 0) }, Rules (), Sequence (7))
	T.eq (Headcrab.PickSpawn (spots, { P (0, 0) }, Rules (), Sequence (7)), a, "the same seed, the same spot")
end)

T.test ("a static enemy does not teach where crabs come up: 200 spawns over 500 open spots use many", function ()
	local spots = {}
	for i = 1, 500 do spots [i] = P (i * 10, 0) end
	local source, used, count = Sequence (3), {}, 0
	for _ = 1, 200 do
		local spot = Headcrab.PickSpawn (spots, { P (-900, 0) }, Rules (), source)
		T.eq (spot ~= nil, true, "a spot every time")
		if not used [spot] then
			used [spot] = true
			count = count + 1
		end
	end
	T.eq (count >= 60, true, "distinct spots used: " .. count)
end)

T.test ("the ports are asked of a bounded few spots, whatever the mesh's size", function ()
	local tries = Headcrab.SPAWN_TRIES
	for _, size in ipairs ({ 200, 6000 }) do
		local spots, enemies = {}, {}
		for i = 1, size do spots [i] = P ((i % 100) * 64, math.floor (i / 100) * 64) end
		for i = 1, 12 do enemies [i] = P (-1500 - i * 40, -1500) end
		for _, answer in ipairs ({ false, true }) do
			local sees, barred = 0, 0
			local rules = Rules (
				{
					Sees = function ()
						sees = sees + 1
						return answer
					end,
					IsBarred = function ()
						barred = barred + 1
						return false
					end
				}
			)
			local spot = Headcrab.PickSpawn (spots, enemies, rules, Sequence (size))
			local what = size .. " spots, every spot " .. (answer and "seen" or "hidden")
			T.eq (barred <= tries,          true,   what .. ": IsBarred asked " .. barred .. " times")
			T.eq (sees <= tries * #enemies, true,   what .. ": Sees asked " .. sees .. " times")
			T.eq (spot == nil,              answer, what .. ": a spot only where one passes")
		end
	end
	T.eq (tries >= 4 and tries <= 32, true, "a few: " .. tries)
end)

T.test ("the cheap check comes first: a barred spot is never asked about being seen", function ()
	local sees = 0
	local rules = Rules ({ IsBarred = function () return true end, Sees = function () sees = sees + 1 return false end })
	local spots = {}
	for i = 1, 100 do spots [i] = P (Headcrab.MIN_ENEMY_DISTANCE + i, 0) end
	T.eq (Headcrab.PickSpawn (spots, { P (0, 0) }, rules, First), nil, "all barred: none")
	T.eq (sees,                                                   0,   "and no sightline traced")
end)

T.test ("a spot too near an enemy costs no port call at all", function ()
	local asked = 0
	local function Asked ()
		asked = asked + 1
		return false
	end
	local spots = {}
	for i = 1, 300 do spots [i] = P (i, 0) end
	T.eq (Headcrab.PickSpawn (spots, { P (0, 0) }, Rules ({ Sees = Asked, IsBarred = Asked }), First), nil, "all too near")
	T.eq (asked, 0, "dropped by arithmetic alone")
end)

T.test ("with no enemy the draw is from every spot", function ()
	local spots = {}
	for i = 1, 12 do spots [i] = P (i * 100, 0) end
	local barred = spots [12]
	local rules = Rules ({ IsBarred = function (spot) return spot == barred end })
	local first
	local spot = Headcrab.PickSpawn (spots, {}, rules, function (low, top)
		first = first or top
		return top
	end)
	T.eq (first,                          #spots, "drawn from them all")
	T.eq (spot ~= nil and spot ~= barred, true,   "a spot, not the barred one")
	T.eq (#spots,                         12,     "the caller's list is not touched")
end)

-- The record of a body taken
-- --------------------------

local function Victim (changed)
	local victim =
	{
		class = "player_hl2_rebel",
		model = "models/player/group03/male_07.mdl",
		skin = 2,
		bodygroups = { [0] = 0, [1] = 3 },
		weapons = { { class = "weapon_smg1", clip1 = 30, clip2 = 1 }, { class = "weapon_crowbar", clip1 = -1, clip2 = -1 } },
		ammo = { [4] = 90, [9] = 2 },
		walk = 200,
		run = 400,
		maxHealth = 150,
		pos = P (10, 20, 30),
		yaw = 90
	}
	for key, value in pairs (changed or {}) do victim [key] = value end
	return victim
end

T.test ("a possession records the victim's class, body, arms, pace, health and place", function ()
	local record = Headcrab.CreatePossession (Victim ())
	T.eq (record.class,                                                    "player_hl2_rebel", "class")
	T.eq (record.model,                                                    "models/player/group03/male_07.mdl", "model")
	T.eq (record.skin,                                                     2, "skin")
	T.eq (record.bodygroups [1],                                           3, "bodygroups")
	T.eq (record.bodygroups [0],                                           0, "the first bodygroup, numbered 0")
	T.eq (#record.weapons,                                                 2, "weapons")
	T.eq (record.weapons [1].class,                                        "weapon_smg1", "in order")
	T.eq (record.weapons [1].clip1,                                        30, "its clip")
	T.eq (record.weapons [1].clip2,                                        1, "its second clip")
	T.eq (record.ammo [4],                                                 90, "ammo by type")
	T.eq (record.walk,                                                     200, "walk")
	T.eq (record.run,                                                      400, "run")
	T.eq (record.maxHealth,                                                150, "full health")
	T.eq (record.pos.z,                                                    30, "where the victim stood")
	T.eq (record.yaw,                                                      90, "the way it faced")
	T.eq (record.ducking,                                                  false, "standing, unless told it ducked")
	T.eq (Headcrab.CreatePossession (Victim ({ ducking = true })).ducking, true, "whether it was ducking")
end)

T.test ("a possession is its own copy and is never changed once made", function ()
	local victim = Victim ()
	local record = Headcrab.CreatePossession (victim)
	victim.model = "changed"
	victim.weapons [1].clip1 = 0
	victim.weapons [3] = { class = "weapon_rpg", clip1 = 1, clip2 = 0 }
	victim.ammo [4] = 0
	victim.bodygroups [1] = 0
	victim.pos.z = 0
	T.eq (record.model, "models/player/group03/male_07.mdl", "the model is the record's own")
	T.eq (record.weapons [1].clip1, 30, "a weapon's clip")
	T.eq (#record.weapons, 2, "the list of weapons")
	T.eq (record.ammo [4], 90, "ammo")
	T.eq (record.bodygroups [1], 3, "bodygroups")
	T.eq (record.pos.z, 30, "the place")
	T.eq (pcall (function () record.model = "another" end), false, "a field set is refused")
	T.eq (pcall (function () record.owner = "another" end), false, "and a new one")
	T.eq (record.model, "models/player/group03/male_07.mdl", "still as made")
end)

T.test ("a possession is refused without a model or a class, naming what it lacks", function ()
	for _, lacking in ipairs ({ "model", "class" }) do
		for _, bad in ipairs ({ false, "" }) do
			local victim = Victim ()
			victim [lacking] = bad or nil
			local ok, err = pcall (Headcrab.CreatePossession, victim)
			T.eq (ok,                                            false, "without a " .. lacking .. " it is refused")
			T.eq (tostring (err):find (lacking, 1, true) ~= nil, true,  "naming it: " .. tostring (err))
		end
	end
end)

T.test ("a possession with no weapons, ammo or bodygroups is a body with empty hands", function ()
	local record = Headcrab.CreatePossession (Victim ({ weapons = false, ammo = false, bodygroups = false, skin = false }))
	T.eq (#record.weapons,          0,   "no weapons")
	T.eq (next (record.ammo),       nil, "no ammo")
	T.eq (next (record.bodygroups), nil, "no bodygroups")
	T.eq (record.skin,              0,   "the first skin")
end)

T.test ("a possession's weapon without a class is refused", function ()
	local ok = pcall (Headcrab.CreatePossession, Victim ({ weapons = { { clip1 = 3 } } }))
	T.eq (ok, false, "refused")
end)

T.finish ()
