-- entities/weapons/weapon_sand_headcrab.lua: the headcrab's leap and what it does to whom it lands
-- on (docs/headcrab-class-plan.md, phase 4). The weapon's file and sv_headcrab.lua are the real
-- ones, the rules includes/headcrab.lua's, in a world of boxes: fighters stand as the live game's
-- bodies do (gameplay.movement's TF2 body: 48 wide, 82 tall, eyes at 72; 62 and 45 crouched), the
-- crab flies the leap the weapon throws it on, a tick at a time under gravity, and the hull trace
-- the weapon asks for is answered by geometry: the swept box against each body's. So a strike
-- happens where the real weapon's sweep would first meet a body on that flight, or not at all.
-- What is not held: that a player's velocity lifts it off the ground, that the engine's hull trace
-- meets a player's hull as a box does, and that bodies stop one another (here the crab flies on).
local T = dofile ("tests/harness.lua")
local Headcrab = T.require ("includes.headcrab")
local Movement = gameplay.movement

local FILE = "addons/sandcastle/gamemodes/wetsands/entities/weapons/weapon_sand_headcrab.lua"
local STATE, NAMES = Headcrab.STATE, Headcrab.UNVERIFIED
local RED, BLUE = 2, 3
local DMG_SLASH = 4
-- The server's tick and sv_gravity, as the live game has them.
local TICK, GRAVITY = 1 / 66, 800
local BODY = Movement.TF2

local Vec = {}
Vec.__index = Vec
local function V (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Vec) end
Vec.__add = function (a, b) return V (a.x + b.x, a.y + b.y, a.z + b.z) end
Vec.__sub = function (a, b) return V (a.x - b.x, a.y - b.y, a.z - b.z) end
Vec.__mul = function (a, k) return V (a.x * k, a.y * k, a.z * k) end

local function Forward (yaw)
	local radians = math.rad (yaw)
	return V (math.cos (radians), math.sin (radians), 0)
end

-- A fighter standing at pos on team t, looking along yaw, in the TF2 body: a player unless told
-- otherwise. It takes a DamageInfo as the game would with nothing in the way: all of it, armour
-- first.
local function Fighter (t, pos, yaw, fields)
	local ent =
	{
		team = t, pos = pos, yaw = yaw or 0, health = 100, armor = 0, alive = true, isPlayer = true,
		class = "player_hl2_rebel", velocity = V (0, 0, 0), onGround = true,
		mins = BODY.hullMin, maxs = BODY.hullMax, view = BODY.view
	}
	ent.nw, ent.taken, ent.sounds = {}, {}, {}
	for key, value in pairs (fields or {}) do ent [key] = value end
	function ent:IsPlayer () return self.isPlayer end
	function ent:IsNPC () return not self.isPlayer and not self.isProp end
	function ent:IsNextBot () return false end
	function ent:Team () return self.team end
	function ent:Alive () return self.alive end
	function ent:Health () return self.health end
	function ent:Armor () return self.armor end
	function ent:GetPos () return self.pos end
	function ent:EyePos () return self.pos + V (0, 0, self.view) end
	function ent:EyeAngles () return { p = 0, y = self.yaw, r = 0 } end
	function ent:GetAimVector () return self.aim or Forward (self.yaw) end
	function ent:GetVelocity () return self.velocity end
	function ent:SetVelocity (added) self.velocity = self.velocity + added end
	function ent:IsOnGround () return self.onGround end
	function ent:EmitSound (name) self.sounds [#self.sounds + 1] = name end
	function ent:SetNW2Int (key, value) self.nw [key] = value end
	function ent:GetNW2Int (key, default)
		if self.nw [key] == nil then return default end
		return self.nw [key]
	end
	function ent:TakeDamageInfo (info)
		self.taken [#self.taken + 1] = info
		if self.spared then return end
		self.health = self.health + self.armor - info:GetDamage ()
		self.armor = 0
		if self.health <= 0 then self.alive = false end
	end
	return ent
end

local function Crouched (fields)
	local crouched = { mins = BODY.duckHullMin, maxs = BODY.duckHullMax, view = BODY.duckView }
	for key, value in pairs (fields or {}) do crouched [key] = value end
	return crouched
end

-- Where along its sweep (0 to 1) a box of mins, maxs moved from start to finish first meets the
-- box of ent, or nil: a ray against the two boxes' sum.
local function SweepMeets (trace, ent)
	local entry, exit = 0, 1
	for _, axis in ipairs ({ "x", "y", "z" }) do
		local low = ent.pos [axis] + ent.mins [axis] - trace.maxs [axis]
		local high = ent.pos [axis] + ent.maxs [axis] - trace.mins [axis]
		local origin, travel = trace.start [axis], trace.endpos [axis] - trace.start [axis]
		if math.abs (travel) < 1e-12 then
			if origin < low or origin > high then return nil end
		else
			local a, b = (low - origin) / travel, (high - origin) / travel
			if a > b then a, b = b, a end
			if a > entry then entry = a end
			if b < exit then exit = b end
			if entry > exit then return nil end
		end
	end
	return entry
end

-- The weapon in a crab's hands, BLU, loose and on the ground at start (the origin unless given)
-- looking along +x. world.bodies is who stands in the world.
local function Weapon (start, crabFields)
	local world = { now = 50, tick = 7, floor = 0, bodies = {}, traces = 0 }
	world.skillShots, world.described, world.possessed, world.hooks, world.timers = {}, {}, {}, {}, {}
	local body = Headcrab.BODY
	local crab = Fighter (BLUE, start or V (0, 0, 0), 0,
		{ class = Headcrab.CLASS, health = 40, mins = body.hullMin, maxs = body.hullMax, view = body.view }
	)
	crab.nw [Headcrab.STATE_KEY] = STATE.LOOSE
	for key, value in pairs (crabFields or {}) do crab [key] = value end
	local SWEP = {}
	local env = setmetatable (
		{
			SWEP = SWEP, SERVER = true, CLIENT = false,
			AddCSLuaFile = function () end,
			DMG_SLASH = DMG_SLASH, MASK_SHOT_HULL = "shot hull", FL_NOTARGET = 65536,
			CurTime = function () return world.now end,
			IsValid = function (ent) return ent ~= nil end,
			Vector = V,
			Angle = function (p, y) return { p = p, y = y, Forward = function (self) return Forward (self.y) end } end,
			engine = { TickCount = function () return world.tick end },
			hook = { Add = function (event, _, fn) world.hooks [event] = fn end },
			timer = { Simple = function (delay, fn) world.timers [#world.timers + 1] = fn end },
			player_manager = { GetPlayerClass = function (ply) return ply.class end },
			team_manager = { Allied = function (a, b) return a == b end },
			util =
			{
				-- the nearest body the swept box meets, the filter's aside
				TraceHull = function (trace)
					world.trace, world.traces = trace, world.traces + 1
					local nearest, at
					for _, ent in ipairs (world.bodies) do
						local met = ent ~= trace.filter and SweepMeets (trace, ent)
						if met and (not at or met < at) then nearest, at = ent, met end
					end
					if not nearest then return { Hit = false } end
					return { Hit = true, Entity = nearest, HitPos = trace.start + (trace.endpos - trace.start) * at }
				end
			},
			DamageInfo = function ()
				local info = {}
				return setmetatable ({},
					{
						__index = function (_, key)
							local field = key:sub (4)
							if key:sub (1, 3) == "Set" then return function (_, value) info [field] = value end end
							return function () return info [field] end
						end
					}
				)
			end,
			WS =
			{
				require = T.require,
				TeamNumber = function (ent) return ent.team end,
				Combatant = function (ent) return ent:IsPlayer () or ent:IsNPC () end,
				SkillShot = function (ent)
					world.skillShots [#world.skillShots + 1] = { ent = ent, health = ent.health }
				end
			}
		}, { __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "sv_headcrab.lua")), env) ()
	-- phase 5's, held by tests/sand_headcrab_classes_test.lua: here only that they are asked, and when
	env.WS.Headcrab.DescribeVictim = function (victim)
		world.described [#world.described + 1] = { victim = victim, alive = victim.alive }
		return { class = victim.class, model = "models/victim.mdl" }
	end
	env.WS.Headcrab.Possess = function (ply, record)
		world.possessed [#world.possessed + 1] = { ply = ply, record = record }
	end
	setfenv (assert (loadfile (FILE)), env) ()
	function SWEP:GetOwner () return crab end
	function SWEP:SetNextPrimaryFire (at) world.nextFire = at end
	function SWEP:GetNextPrimaryFire () return world.nextFire or 0 end
	return SWEP, crab, world, env
end

local function StateOf (ply) return ply.nw [Headcrab.STATE_KEY] end

-- The crab leaps, and flies until its leap is over: each tick gravity, the move, then the
-- weapon's think, as the server runs them. Bodies do not stop it. Returns the ticks flown.
local function Fly (SWEP, crab, world)
	SWEP:PrimaryAttack ()
	if StateOf (crab) ~= STATE.LEAPING then return 0 end
	crab.onGround = false
	for tick = 1, 400 do
		world.now, world.tick = world.now + TICK, world.tick + 1
		crab.velocity = crab.velocity + V (0, 0, -GRAVITY * TICK)
		crab.pos = crab.pos + crab.velocity * TICK
		if crab.pos.z <= world.floor then
			crab.pos = V (crab.pos.x, crab.pos.y, world.floor)
			crab.velocity, crab.onGround = V (0, 0, 0), true
		end
		SWEP:Think ()
		if StateOf (crab) ~= STATE.LEAPING then return tick end
	end
	error ("the leap never ended")
end

-- A crab leaps from distance units from victim, who stands at the origin looking along +x:
-- dead astern, or degrees round from there (90 its side, 180 its front), aimed at the victim.
-- What came of it: "latch", "bite" or "nothing".
local function LeapAt (victim, distance, crabFields, degrees)
	local round = math.rad (degrees or 0)
	local start = V (-distance * math.cos (round), -distance * math.sin (round), 0)
	crabFields = crabFields or {}
	crabFields.aim = crabFields.aim or V (math.cos (round), math.sin (round), 0)
	local SWEP, crab, world = Weapon (start, crabFields)
	world.bodies = { victim }
	Fly (SWEP, crab, world)
	local outcome = "nothing"
	if #victim.taken > 0 then outcome = #world.skillShots > 0 and "latch" or "bite" end
	return outcome, SWEP, crab, world
end

local function Standing (yaw, fields) return Fighter (RED, V (0, 0, 0), yaw or 0, fields) end

T.test ("the weapon has no models, no ammo, and is no spawn menu's", function ()
	local SWEP = Weapon ()
	T.eq (SWEP.ViewModel,         "",     "no view model")
	T.eq (SWEP.WorldModel,        "",     "no world model")
	T.eq (SWEP.Spawnable,         false,  "not in the spawn menu")
	T.eq (SWEP.Primary.Ammo,      "none", "no ammo")
	T.eq (SWEP.Primary.Automatic, false,  "a leap a press")
	T.eq (SWEP.DrawAmmo,          false,  "no ammo drawn")
end)

T.test ("a leap throws a loose crab the way it aims and makes it leaping", function ()
	local SWEP, crab, world = Weapon ()
	SWEP:PrimaryAttack ()
	local velocity = Headcrab.LeapVelocity (V (1, 0, 0))
	T.near (crab.velocity.x, velocity.x, 1e-9, "forward, at the leap's speed")
	T.near (crab.velocity.z, velocity.z, 1e-9, "and up")
	T.eq (StateOf (crab),  STATE.LEAPING,               "leaping")
	T.eq (world.nextFire,  50 + Headcrab.LEAP_COOLDOWN, "the next no sooner than the cooldown")
	T.eq (crab.sounds [1], NAMES.SOUNDS.ATTACK,         "its cry, the table's")
end)

T.test ("a leap replaces what the crab was moving at, whatever that was", function ()
	local SWEP, crab = Weapon (nil, { velocity = V (-300, 120, 0) })
	SWEP:PrimaryAttack ()
	local velocity = Headcrab.LeapVelocity (V (1, 0, 0))
	T.near (crab.velocity.x, velocity.x, 1e-9, "forward")
	T.near (crab.velocity.y, 0,          1e-9, "no drift kept")
end)

T.test ("no leap from the ground while burrowing, in the air, mid-leap or within the cooldown", function ()
	local function Refused (what, prepare)
		local SWEP, crab, world = Weapon ()
		prepare (SWEP, crab, world)
		local before, sounds = crab.velocity, #crab.sounds
		SWEP:PrimaryAttack ()
		T.eq (crab.velocity, before, what .. ": not thrown")
		T.eq (#crab.sounds,  sounds, what .. ": no cry")
		return crab
	end
	local crab = Refused ("burrowing", function (_, c) c.nw [Headcrab.STATE_KEY] = STATE.BURROWING end)
	T.eq (StateOf (crab), STATE.BURROWING, "burrowing: still burrowing")
	Refused ("no state",                   function (_, c) c.nw [Headcrab.STATE_KEY] = nil end)
	Refused ("in the air",                 function (_, c) c.onGround = false end)
	Refused ("mid-leap",                   function (SWEP) SWEP:PrimaryAttack () end)
	Refused ("landed within the cooldown", function (SWEP, c, world)
		SWEP:PrimaryAttack ()
		c.nw [Headcrab.STATE_KEY] = STATE.LOOSE
		world.now = world.now + Headcrab.LEAP_COOLDOWN - 0.1
	end)
end)

T.test ("after the cooldown a landed crab leaps again", function ()
	local SWEP, crab, world = Weapon ()
	SWEP:PrimaryAttack ()
	crab.nw [Headcrab.STATE_KEY] = STATE.LOOSE
	world.now = world.now + Headcrab.LEAP_COOLDOWN
	SWEP:PrimaryAttack ()
	T.eq (StateOf (crab), STATE.LEAPING, "leaping again")
	T.eq (#crab.sounds,   2,             "a second cry")
end)

-- The reach
-- ---------
-- The leap as it flies, against the bodies of the live game.

T.test ("a level leap from 100, 150 and 200 units dead astern of a standing victim latches", function ()
	for _, distance in ipairs ({ 100, 150, 200 }) do
		local victim = Standing ()
		local outcome = LeapAt (victim, distance)
		T.eq (outcome,      "latch", "from " .. distance .. " units")
		T.eq (victim.alive, false,   "from " .. distance .. " units: the victim dies of it")
	end
end)

-- The hulls touch with their centres this far apart.
local TOUCHING = BODY.hullMax.x + NAMES.HULL_HALF_WIDTH

-- Every level leap from dead astern of victims made by Make, from the hulls touching out past the
-- leap's range, every 2 units: those that bit, and the last distance that reached at all. A leap
-- reaches or it falls short; once one falls short, none further reaches.
local function Astern (Make)
	local bitten, last, short = {}, nil, nil
	for distance = TOUCHING, 400, 2 do
		local outcome = LeapAt (Make (), distance)
		if outcome == "bite" then bitten [#bitten + 1] = distance end
		if outcome == "nothing" then
			short = short or distance
		else
			T.eq (short, nil, "a leap from " .. distance .. " reached though one from nearer fell short")
			last = distance
		end
	end
	return table.concat (bitten, " "), last
end

T.test ("from dead astern of a standing victim every leap that reaches latches, hulls touching included", function ()
	local bitten, last = Astern (function () return Standing () end)
	T.eq (bitten, "",  "the distances that bit: none, near or far")
	T.eq (last,   292, "out to the last distance a leap reaches at all")
end)

T.test ("the same of a crouched victim", function ()
	local bitten, last = Astern (function () return Standing (0, Crouched ()) end)
	T.eq (bitten, "",  "the distances that bit: none")
	T.eq (last,   292, "out to the last distance a leap reaches at all")
end)

T.test ("how high the contact lands does not matter: a short hop at the heels latches", function ()
	local outcome, _, crab = LeapAt (Standing (), TOUCHING)
	T.eq (outcome,         "latch", "the hulls touching, level")
	T.eq (crab.pos.z < 10, true,    "struck barely off the floor: " .. crab.pos.z)
end)

T.test ("off dead astern it latches while still behind, and bites once it is not", function ()
	for _, distance in ipairs ({ TOUCHING + 10, 100, 200 }) do
		for _, side in ipairs ({ 1, -1 }) do
			for _, degrees in ipairs ({ 30, 45, 55 }) do
				local where = (side * degrees) .. " degrees off, from " .. distance
				T.eq (LeapAt (Standing (), distance, nil, side * degrees), "latch", where)
			end
			for _, degrees in ipairs ({ 65, 90, 135, 180 }) do
				local where = (side * degrees) .. " degrees off, from " .. distance
				T.eq (LeapAt (Standing (), distance, nil, side * degrees), "bite", where)
			end
		end
	end
	T.eq (Headcrab.BEHIND_DOT, 0.5, "behind is within 60 degrees of dead astern")
end)

T.test ("the same leaps from the front, and from the side, are bites", function ()
	for _, distance in ipairs ({ 100, 150, 200 }) do
		for what, yaw in pairs ({ ["the front"] = 180, ["its left"] = 90, ["its right"] = -90 }) do
			local victim = Standing (yaw)
			local outcome, _, crab = LeapAt (victim, distance)
			local where = "from " .. distance .. " units at " .. what
			T.eq (outcome,                    "bite",                     where)
			T.eq (victim.health,              100 - Headcrab.BITE_DAMAGE, where .. ": ten the worse, alive")
			T.eq (crab.sounds [#crab.sounds], NAMES.SOUNDS.BITE,          where .. ": its bite's sound")
		end
	end
end)

T.test ("a leap that falls short strikes no one and ends on the ground", function ()
	for _, distance in ipairs ({ 320, 400, 900 }) do
		local victim = Standing ()
		local outcome, _, crab = LeapAt (victim, distance)
		T.eq (outcome,                      "nothing",   "from " .. distance .. " units")
		T.eq (#victim.taken,                0,           "from " .. distance .. " units: no blow")
		T.eq (StateOf (crab),               STATE.LOOSE, "from " .. distance .. " units: landed, loose")
		T.eq (crab.pos.x < -BODY.hullMax.x, true,        "from " .. distance .. " units: short of the victim")
	end
end)

-- Every leap from distance units at degrees round from dead astern, aimed up from level to
-- nearly straight up: how many came to each outcome, and (past) how many of those that struck
-- did so with the crab already past the victim's middle, come down on it from above.
local function Lobbed (degrees)
	local outcomes = { past = 0 }
	local round = math.rad (degrees)
	for distance = TOUCHING, 300, 6 do
		for pitch = 0, 88, 4 do
			local up = math.rad (pitch)
			local aim = V (math.cos (up) * math.cos (round), math.cos (up) * math.sin (round), math.sin (up))
			local outcome, _, crab = LeapAt (Standing (), distance, { aim = aim }, degrees)
			outcomes [outcome] = (outcomes [outcome] or 0) + 1
			local along = crab.pos.x * math.cos (round) + crab.pos.y * math.sin (round)
			if outcome ~= "nothing" and along > 0 then outcomes.past = outcomes.past + 1 end
		end
	end
	return outcomes
end

T.test ("a leap lobbed from dead astern latches wherever it comes down, past the victim's middle too", function ()
	local astern = Lobbed (0)
	T.eq (astern.bite,               nil,  "from dead astern, at any aim and distance, no leap bites")
	T.eq ((astern.latch or 0) > 100, true, "and most reach: " .. tostring (astern.latch))
	T.eq (astern.past > 0,           true, "some of them on its head, past its middle: " .. astern.past)
end)

T.test ("lobbed from the front it is a bite wherever it comes down", function ()
	local front = Lobbed (180)
	T.eq (front.latch,             nil,  "no latch from the front, at any aim and distance")
	T.eq (front.past > 0,          true, "though some come down behind its middle: " .. front.past)
	T.eq ((front.bite or 0) > 100, true, "bites: " .. tostring (front.bite))
end)

T.test ("aiming up from point blank latches too", function ()
	local up = math.rad (60)
	local aim = V (math.cos (up), 0, math.sin (up))
	T.eq (LeapAt (Standing (), TOUCHING + Headcrab.LATCH_RANGE + 20, { aim = aim }), "latch", "a steep leap")
end)

-- What a strike does
-- ------------------

T.test ("a latch kills outright, all the victim's health and armour, the crab's kill by its weapon", function ()
	local victim = Standing (0, { health = 100, armor = 50 })
	local _, SWEP, crab, world = LeapAt (victim, 150)
	local info = victim.taken [1]
	T.eq (#victim.taken,               1,           "one blow")
	T.eq (info:GetDamage (),           150,         "all its health and its armour")
	T.eq (info:GetAttacker (),         crab,        "the crab's")
	T.eq (info:GetInflictor (),        SWEP,        "by its weapon")
	T.eq (info:GetDamageType (),       DMG_SLASH,   "a slash, as the knife's")
	T.eq (victim.alive,                false,       "dead")
	T.eq (world.skillShots [1].ent,    victim,      "told as a skill shot, so the damage cap lets it kill")
	T.eq (world.skillShots [1].health, 100,         "before the blow")
	T.eq (victim.sandBodyTaken,        world.tick,  "marked taken this tick, so its death leaves no ragdoll")
	T.eq (StateOf (crab),              STATE.LOOSE, "the leap is over")
end)

T.test ("the blow lands where the leap met the body, on its back", function ()
	local victim = Standing ()
	LeapAt (victim, 150)
	local at = victim.taken [1]:GetDamagePosition ()
	T.eq (at.x < 0,                      true, "behind the victim's middle")
	T.eq (at.x > -(BODY.hullMax.x + 40), true, "and at it, not far off")
end)

T.test ("the body is described while it lives and possessed only once it is dead", function ()
	local victim = Standing ()
	local _, _, crab, world = LeapAt (victim, 150)
	T.eq (world.described [1].victim,       victim,              "the victim is described")
	T.eq (world.described [1].alive,        true,                "while it still had its weapons")
	T.eq (#world.possessed,                 1,                   "possessed once")
	T.eq (world.possessed [1].ply,          crab,                "by the crab")
	T.eq (world.possessed [1].record.class, victim.class,        "with the record made of it")
	T.eq (world.possessed [1].record.model, "models/victim.mdl", "its body")
end)

T.test ("a victim the game spares is not possessed: the rules of damage are the game's", function ()
	local victim = Standing (0, { spared = true })
	local _, _, crab, world = LeapAt (victim, 150)
	T.eq (#victim.taken,    1,           "the blow was dealt")
	T.eq (victim.alive,     true,        "and survived (invulnerable, or its side's fire spared)")
	T.eq (#world.possessed, 0,           "no body taken")
	T.eq (StateOf (crab),   STATE.LOOSE, "and the leap is over all the same")
end)

T.test ("a bite is the crab's by its weapon, no skill shot and no body marked", function ()
	local victim = Standing (180)
	local _, SWEP, crab, world = LeapAt (victim, 150)
	T.eq (#victim.taken,                    1,                    "one blow")
	T.eq (victim.taken [1]:GetDamage (),    Headcrab.BITE_DAMAGE, "the bite's damage")
	T.eq (victim.taken [1]:GetAttacker (),  crab,                 "the crab's")
	T.eq (victim.taken [1]:GetInflictor (), SWEP,                 "by its weapon")
	T.eq (#world.skillShots,                0,                    "no skill shot")
	T.eq (victim.sandBodyTaken,             nil,                  "no body marked")
	T.eq (#world.possessed,                 0,                    "none taken")
	T.eq (StateOf (crab),                   STATE.LOOSE,          "the leap is over")
end)

T.test ("what is no player, and another side's crab, are bitten from behind, never taken", function ()
	local npc = Standing (0, { isPlayer = false })
	npc.EyeAngles = nil
	local enemyCrab = Standing (0, { class = Headcrab.CLASS })
	for what, victim in pairs ({ ["an NPC"] = npc, ["a crab"] = enemyCrab }) do
		local outcome, _, _, world = LeapAt (victim, 150)
		T.eq (outcome,          "bite", what .. ": bitten")
		T.eq (#world.possessed, 0,      what .. ": not taken")
	end
end)

T.test ("an ally, the dead and what is no fighter are passed through: no blow, the leap goes on", function ()
	local cases =
	{
		["an ally"] = Fighter (BLUE, V (0, 0, 0), 0),
		["a dead enemy"] = Standing (0, { alive = false, health = 0 }),
		["a prop"] = Standing (0, { isPlayer = false, isProp = true })
	}
	for what, victim in pairs (cases) do
		local outcome, _, crab, world = LeapAt (victim, 150)
		T.eq (outcome,          "nothing", what .. ": no blow")
		T.eq (#world.possessed, 0,         what .. ": none taken")
		T.eq (crab.pos.x > 0,   true,      what .. ": the leap went on past it")
	end
end)

T.test ("the sweep is the crab's own hull from its feet, the way it flies, past itself", function ()
	local SWEP, crab, world = Weapon ()
	SWEP:PrimaryAttack ()
	crab.pos, crab.onGround, crab.velocity = V (0, 0, 30), false, V (0, 300, 0)
	SWEP:Think ()
	local trace = world.trace
	T.eq (trace.filter,  crab,        "not itself")
	T.eq (trace.mask,    "shot hull", "what a melee swing meets")
	T.eq (trace.start.z, 30,          "from where it is")
	T.near (trace.endpos.y - trace.start.y, Headcrab.LATCH_RANGE, 1e-9, "its reach along the way it flies")
	T.near (trace.endpos.x - trace.start.x, 0,                    1e-9, "not the way it looks")
	T.eq (trace.maxs.x, NAMES.HULL_HALF_WIDTH,  "the crab's own width")
	T.eq (trace.mins.x, -NAMES.HULL_HALF_WIDTH, "either side")
	T.eq (trace.mins.z, 0,                      "from its feet")
	T.eq (trace.maxs.z, NAMES.HULL_HEIGHT,      "to its top")
end)

T.test ("a crab not leaping sweeps nothing, and bites no one it stands beside", function ()
	local victim = Standing ()
	local SWEP, _, world = Weapon (V (-40, 0, 0))
	world.bodies = { victim }
	SWEP:Think ()
	T.eq (world.traces,  0, "no sweep")
	T.eq (#victim.taken, 0, "no blow")
end)

T.test ("its think ends a leap on landing, and leaves the burrow to its own clock", function ()
	local SWEP, crab, world = Weapon ()
	local ticks = Fly (SWEP, crab, world)
	T.eq (StateOf (crab), STATE.LOOSE, "landed: loose again")
	T.eq (ticks > 20,     true,        "after a flight, not at once: " .. ticks .. " ticks")
	crab.nw [Headcrab.STATE_KEY] = STATE.BURROWING
	crab.sandHeadcrabSince = world.now
	world.now = world.now + NAMES.BURROW_SECONDS + 5
	SWEP:Think ()
	T.eq (StateOf (crab), STATE.BURROWING, "the burrow is not the weapon's to end (sv_headcrab.lua's timer)")
end)

T.test ("a client's weapon predicts the leap and decides nothing else", function ()
	local SWEP, crab, world, env = Weapon (V (-60, 0, 0))
	env.SERVER, env.CLIENT = false, true
	env.WS.Headcrab = nil
	local victim = Standing ()
	world.bodies = { victim }
	SWEP:PrimaryAttack ()
	T.eq (crab.velocity.x > 0, true,        "thrown, as the server will throw it")
	T.eq (StateOf (crab),      STATE.LOOSE, "its state is the server's to set")
	SWEP:Think ()
	T.eq (#victim.taken, 0, "and it strikes no one")
	T.eq (world.traces,  0, "nor sweeps")
end)

T.finish ()
