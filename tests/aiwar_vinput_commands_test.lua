-- battle_brawlers.vinput_commands: what a bot soldier's look sends the engine
-- (nextbot2.engine.DispatchVInputs), which makes its keys every tick until the next look.
local T = dofile ("tests/harness.lua")
local Commands = T.require ("battle_brawlers.vinput_commands")

local PAN = { frequency = 3, damping = 1, pursuit = 1 }

-- What a look gathered, as sv_bots.lua's look gathers it.
local function Gathered (fields)
	local gathered =
	{
		now = 12,
		interval = 0.015,
		walk = false,
		walkSpeed = 200,
		slowWalkSpeed = 100,
		target = { x = 100, y = 0, z = 0 },
		pan = PAN,
		aimRadius = 16,
		aimLift = 28,
		fire = true
	}
	for k, v in pairs (fields or {}) do gathered [k] = v end
	return gathered
end

T.test ("a run is its walk speed, as its keys pressed no sprint; a walk its slow walk's, as IN_WALK did", function ()
	T.eq (Commands.Of (Gathered ()).speed,                200, "a run")
	T.eq (Commands.Of (Gathered ({ walk = true })).speed, 100, "a walk")
end)

T.test ("the commands carry what the look gathered, as engine.DispatchVInputs names it", function ()
	local weapon = { automatic = true, melee = false, reach = 1500, clip = 30, reserve = 90 }
	local look = { x = 0, y = 50, z = 64 }
	local commands = Commands.Of (Gathered (
		{
			crouchArea = true,
			jumpArea = false,
			hop = true,
			lowBlocked = true,
			headBlocked = false,
			doorAhead = true,
			look = look,
			lookPriority = true,
			chase = 1000,
			avoid = 750,
			weapon = weapon
		}
	))
	T.eq (commands.now,          12,     "game time")
	T.eq (commands.interval,     0.015,  "a tick")
	T.eq (commands.target.x,     100,    "where it is sent")
	T.eq (commands.crouchArea,   true,   "crouch area")
	T.eq (commands.jumpArea,     false,  "jump area")
	T.eq (commands.hop,          true,   "a hop")
	T.eq (commands.lowBlocked,   true,   "a hurdle")
	T.eq (commands.headBlocked,  false,  "no lintel")
	T.eq (commands.doorAhead,    true,   "a door")
	T.eq (commands.look,         look,   "where to look")
	T.eq (commands.lookPriority, true,   "over its enemy")
	T.eq (commands.pan,          PAN,    "its hand")
	T.eq (commands.aimRadius,    16,     "its enemy's width")
	T.eq (commands.aimLift,      28,     "how far above its enemy's centre it aims")
	T.eq (commands.chase,        1000,   "its weapon's chase")
	T.eq (commands.avoid,        750,    "and avoid")
	T.eq (commands.fire,         true,   "may fire")
	T.eq (commands.weapon,       weapon, "what it holds")
end)

T.test ("standing, with nothing in hand, it is sent nowhere and holds no weapon", function ()
	local commands = Commands.Of (Gathered ({ target = false, fire = false }))
	T.eq (commands.target, nil,   "sent nowhere")
	T.eq (commands.weapon, nil,   "nothing held")
	T.eq (commands.fire,   false, "holds its fire")
end)

T.test ("its heading is the way to where it is sent, across the ground; none standing", function ()
	T.near (Commands.Heading ({ x = 0, y = 0, z = 0 }, { x = 0, y = 100, z = 50 }), 90,  1e-9, "north")
	T.near (Commands.Heading ({ x = 10, y = 0, z = 0 }, { x = -90, y = 0, z = 0 }), 180, 1e-9, "west")
	T.eq (Commands.Heading ({ x = 0, y = 0, z = 0 }, nil), nil, "standing")
end)

T.test ("a path to follow goes with the commands, and none where its look gathered none", function ()
	local path = {}
	T.eq (Commands.Of (Gathered ({ path = path })).path,  path, "the engine's follower walks it")
	T.eq (Commands.Of (Gathered ()).path,                 nil,  "no path")
	T.eq (Commands.Of (Gathered ({ path = false })).path, nil,  "false is none")
end)

T.finish ()
