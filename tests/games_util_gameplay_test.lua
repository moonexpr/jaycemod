-- TF2's blast, Sandcastle's util (includes/extensions/util_gameplay.lua): util.TFExplosion, its
-- rules (CTFRadiusDamageInfo), and util.TFBlastDamage, CTFGameRules::RadiusDamage, the explosion
-- run against the world: the entities in the radius, the trace to each, and the damage dealt. The
-- world here is fakes.
local T = dofile ("tests/harness.lua")
local Fake = dofile ("tests/fake_actor.lua")
local Teams = gameplay.teams

local V = Fake.Vector
local FILE = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/extensions/util_gameplay.lua"
local RED, BLUE = Teams.RED, Teams.BLUE
local DMG_BLAST, DMG_ACID = 64, 1048576
local WORLD = { world = true }

-- An entity at pos (its centre and origin the same, its nearest point to
-- anything pos unless nearest says otherwise).
local function Entity (pos, team, fields)
	local ent = { pos = pos, team = team, taken = {} }
	for k, v in pairs (fields or {}) do ent [k] = v end
	function ent:Team () return self.team end
	function ent:IsPlayer () return self.player == true end
	function ent:GetPos () return self.pos end
	function ent:WorldSpaceCenter () return self.pos end
	function ent:NearestPoint ()
		local point = self.nearest or self.pos
		return { Distance = function (_, other) return (point - other):Length () end }
	end
	function ent:TakeDamageInfo (dmg) self.taken [#self.taken + 1] = dmg end
	return ent
end

local function Distance (a, b) return (a - b):Length () end

-- includes/extensions/util_gameplay.lua loaded into a world of the given entities; blocked
-- maps an entity to true when the world stands between it and the blast.
local function World (entities, toggles)
	toggles = toggles or {}
	local blocked = toggles.blocked or {}
	local env = setmetatable (
		{
			SERVER = true,
			Vector = V,
			MASK_SHOT = 0x4600400B,
			CONTENTS_HITBOX = 0x40000000,
			DMG_BLAST = DMG_BLAST,
			DMG_ACID = DMG_ACID,
			GetConVar = function (name)
				local on = name == "tf_weapon_criticals" and toggles.crits ~= false or
					name == "mp_friendlyfire" and toggles.friendlyFire == true
				return { GetBool = function () return on end }
			end,
			IsValid = function (ent) return ent ~= nil and not ent.removed end,
			game = { GetWorld = function () return WORLD end },
			ents =
			{
				FindInSphere = function (origin, radius)
					local found = {}
					for _, ent in ipairs (entities) do
						if Distance (ent.pos, origin) <= radius + (ent.reach or 0) then found [#found + 1] = ent end
					end
					return found
				end
			},
			DamageInfo = function ()
				local dmg = {}
				function dmg:SetDamage (v) self.damage = v end
				function dmg:SetDamageType (v) self.type = v end
				function dmg:SetAttacker (v) self.attacker = v end
				function dmg:SetInflictor (v) self.inflictor = v end
				function dmg:SetDamagePosition (v) self.position = v end
				return dmg
			end,
			util =
			{
				TraceLine = function (trace)
					for _, ent in ipairs (entities) do
						if trace.endpos == ent.pos then
							if blocked [ent] then return { Fraction = 0.5 } end
							return { Fraction = 1 }
						end
					end
					return { Fraction = 1 }
				end
			}
		}, { __index = _G })
	setfenv (assert (loadfile (FILE)), env) ()
	return env.util.TFBlastDamage
end

-- The rules alone, as a client loads them.
local function LoadRules ()
	local env = setmetatable (
		{
			SERVER = false,
			Vector = V,
			util = {},
			GetConVar = function () return { GetBool = function () return true end } end
		}, { __index = _G })
	setfenv (assert (loadfile (FILE)), env) ()
	return env.util
end

local Rules = LoadRules ()

local function Blast (fields)
	local config = { origin = V (0, 0, 0), radius = 100, damage = 90, attackerTeam = RED }
	for k, v in pairs (fields or {}) do config [k] = v end
	return config
end

local function Expected (config, ent)
	return Rules.TFExplosion (config):DamageTo (
		{
			team = ent:Team (),
			isAttacker = false,
			distance = Distance (config.origin, ent.pos),
			visible = true
		}
	)
end

-- The explosion's rules (CTFRadiusDamageInfo::CalculateFalloff and ApplyToEntity)

local RADIUS = 146 -- a rocket's
local DAMAGE = 90

local function Explosion (overrides)
	local config =
	{
		origin = V (0, 0, 0),
		radius = RADIUS,
		damage = DAMAGE,
		attackerTeam = Teams.RED,
		attacker = "attacker",
		halfFalloff = false,
		forceFriendlyFire = false,
		crit = false
	}
	for k, v in pairs (overrides or {}) do config [k] = v end
	return Rules.TFExplosion (config)
end

-- A BLU player in the open unless the case says otherwise.
local function Victim (overrides)
	local victim =
	{
		team = Teams.BLUE,
		isAttacker = false,
		distance = 0,
		visible = true
	}
	for k, v in pairs (overrides or {}) do victim [k] = v end
	return victim
end

-- CTFRadiusDamageInfo::CalculateFalloff and ApplyToEntity

T.test ("full damage at the centre, damage times damage/radius at the edge", function ()
	local e = Explosion ()
	T.near (e:DamageTo (Victim ({ distance = 0 })),          DAMAGE,                                  1e-9, "centre")
	T.near (e:DamageTo (Victim ({ distance = RADIUS })),     DAMAGE * DAMAGE / RADIUS,                1e-9, "edge")
	T.near (e:DamageTo (Victim ({ distance = RADIUS / 2 })), (DAMAGE + DAMAGE * DAMAGE / RADIUS) / 2, 1e-9, "halfway")
end)

T.test ("half falloff halves the damage at the edge", function ()
	local e = Explosion ({ halfFalloff = true })
	T.near (e:DamageTo (Victim ({ distance = 0 })),          DAMAGE,        1e-9, "centre")
	T.near (e:DamageTo (Victim ({ distance = RADIUS })),     DAMAGE / 2,    1e-9, "edge")
	T.near (e:DamageTo (Victim ({ distance = RADIUS / 2 })), DAMAGE * 0.75, 1e-9, "halfway")
end)

T.test ("beyond the radius the damage stays at the edge's", function ()
	local e = Explosion ({ halfFalloff = true })
	T.near (e:DamageTo (Victim ({ distance = 2 * RADIUS })), DAMAGE / 2, 1e-9, "clamped")
end)

T.test ("a crit triples what the falloff leaves", function ()
	local e = Explosion (
		{
			halfFalloff = true,
			crit = true
		}
	)
	T.near (e:DamageTo (Victim ({ distance = RADIUS })), DAMAGE / 2 * 3, 1e-9, "crit edge")
end)

T.test ("an explosion with no radius hurts nobody", function ()
	T.eq (Explosion ({ radius = 0 }):DamageTo (Victim ()), nil, "no radius")
end)

-- Sides

T.test ("an enemy is hurt, a teammate is not, and the attacker hurts itself", function ()
	local e = Explosion ()
	T.eq (e:DamageTo (Victim ({ team = Teams.BLUE })), DAMAGE, "enemy")
	T.eq (e:DamageTo (Victim ({ team = Teams.RED })),  nil,    "teammate")
	T.eq (e:DamageTo (Victim (
		{
			team = Teams.RED,
			isAttacker = true
		}
	)), DAMAGE, "self")
	T.eq (e:DamageTo (Victim ({ team = Teams.HALLOWEEN })), DAMAGE, "a skeleton")
end)

T.test ("a blast sparing its attacker hurts it no more than a teammate (a sentry's rocket, its builder)", function ()
	local e = Explosion ({ spareAttacker = true })
	T.eq (e:DamageTo (Victim ({ team = Teams.RED, isAttacker = true })), nil,    "its builder")
	T.eq (e:DamageTo (Victim ({ team = Teams.BLUE })),                   DAMAGE, "enemy")
end)

T.test ("forced friendly fire hurts teammates too", function ()
	local e = Explosion ({ forceFriendlyFire = true })
	T.eq (e:DamageTo (Victim ({ team = Teams.RED })), DAMAGE, "teammate")
end)

T.test ("a Halloween explosion spares Halloween NPCs and hurts both teams", function ()
	local e = Explosion ({ attackerTeam = Teams.HALLOWEEN })
	T.eq (e:DamageTo (Victim ({ team = Teams.HALLOWEEN })), nil,    "skeleton")
	T.eq (e:DamageTo (Victim ({ team = Teams.RED })),       DAMAGE, "red")
	T.eq (e:DamageTo (Victim ({ team = Teams.BLUE })),      DAMAGE, "blue")
end)

T.test ("an explosion with no team has no teammates", function ()
	local e = Explosion ({ attackerTeam = Teams.UNASSIGNED })
	T.eq (e:DamageTo (Victim ({ team = Teams.UNASSIGNED })), DAMAGE, "a teamless prop")
end)

-- Line of sight: nothing passes through the world.

T.test ("a victim the blast cannot see is not hurt, whatever its side", function ()
	local e = Explosion ({ forceFriendlyFire = true })
	T.eq (e:DamageTo (Victim ({ visible = false })), nil, "enemy behind a wall")
	T.eq (e:DamageTo (Victim (
		{
			team = Teams.RED,
			isAttacker = true,
			visible = false
		}
	)), nil, "self behind a wall")
end)

-- Distance: the nearer of the centre and the origin; a direct hit is 0.

T.test ("the distance is to the nearer of the victim's centre and origin", function ()
	local e = Explosion ({ origin = V (0, 0, 100) })
	T.eq (e:DistanceTo (V (30, 40, 100), V (30, 40, 64)),       50, "centre nearer")
	T.eq (e:DistanceTo (V (0, 0, 36), V (0, 0, 90)),            10, "origin nearer")
	T.eq (e:DistanceTo (V (30, 40, 100), V (30, 40, 64), true), 0,  "direct hit")
end)

T.test ("a whole blast: a rocket among a crowd", function ()
	local e = Explosion ({ origin = V (0, 0, 0) })
	local crowd =
	{
		{
			name = "enemy at the blast",
			team = Teams.BLUE,
			center = V (0, 0, 36),
			origin = V (0, 0, 0),
			visible = true,
			expected = DAMAGE
		},
		{
			name = "enemy hit directly",
			team = Teams.BLUE,
			center = V (100, 0, 36),
			origin = V (100, 0, 0),
			visible = true,
			direct = true,
			expected = DAMAGE
		},
		{
			name = "enemy at the edge",
			team = Teams.BLUE,
			center = V (RADIUS, 0, 36),
			origin = V (RADIUS, 0, 0),
			visible = true,
			expected = DAMAGE * DAMAGE / RADIUS
		},
		{
			name = "enemy behind a wall",
			team = Teams.BLUE,
			center = V (50, 0, 36),
			origin = V (50, 0, 0),
			visible = false
		},
		{
			name = "teammate",
			team = Teams.RED,
			center = V (10, 0, 36),
			origin = V (10, 0, 0),
			visible = true
		}
	}
	for _, v in ipairs (crowd) do
		local amount = e:DamageTo (
			{
				team = v.team,
				isAttacker = false,
				distance = e:DistanceTo (v.center, v.origin, v.direct),
				visible = v.visible
			}
		)
		if v.expected then
			T.near (amount, v.expected, 1e-9, v.name)
		else
			T.eq (amount, nil, v.name)
		end
	end
end)

-- The blast against the world

T.test ("an enemy in the radius takes the Explosion's damage as a blast, credited to the attacker", function ()
	local attacker = Entity (V (500, 0, 0), RED)
	local enemy = Entity (V (50, 0, 0), BLUE)
	local config = Blast ({ attacker = attacker })
	World ({ attacker, enemy }) (config)
	T.eq (#enemy.taken, 1, "one hit")
	local dmg = enemy.taken [1]
	T.eq (dmg.damage,      Expected (config, enemy), "the Explosion's amount")
	T.eq (dmg.type,        DMG_BLAST,                "a blast")
	T.eq (dmg.attacker,    attacker,                 "the attacker")
	T.eq (dmg.inflictor,   attacker,                 "with no inflictor, the attacker inflicts it")
	T.eq (dmg.position,    config.origin,            "at the blast")
	T.eq (#attacker.taken, 0,                        "the attacker, out of the radius, untouched")
end)

T.test ("a teammate is spared and the attacker hurts itself with its rocket", function ()
	local attacker = Entity (V (10, 0, 0), RED)
	local mate = Entity (V (20, 0, 0), RED)
	local rocket = Entity (V (0, 0, 0), RED)
	World ({ attacker, mate, rocket }) (Blast ({ attacker = attacker, inflictor = rocket }))
	T.eq (#mate.taken,     0, "teammate spared")
	T.eq (#attacker.taken, 1, "the attacker hurts itself")
	T.eq (#rocket.taken,   0, "the rocket does not")
end)

T.test ("with no inflictor the attacker inflicts the blast, so it is spared", function ()
	local attacker = Entity (V (10, 0, 0), RED)
	World ({ attacker }) (Blast ({ attacker = attacker }))
	T.eq (#attacker.taken, 0, "the attacker")
end)

T.test ("a victim's team is its own Team(), whatever it keeps it in", function ()
	local bomb = Entity (V (20, 0, 0), BLUE)
	World ({ bomb }) (Blast ({ attackerTeam = BLUE }))
	T.eq (#bomb.taken, 0, "a blue bomb spared by a blue blast")
end)

T.test ("mp_friendlyfire 1 hurts teammates, and the caller's config is left alone", function ()
	local mate = Entity (V (20, 0, 0), RED)
	local config = Blast ()
	World ({ mate }, { friendlyFire = true }) (config)
	T.eq (#mate.taken,              1,   "teammate hurt")
	T.eq (config.forceFriendlyFire, nil, "config untouched")
end)

T.test ("tf_weapon_criticals 0 takes the crit away, and the caller's config is left alone", function ()
	local enemy = Entity (V (0, 0, 0), BLUE)
	local config = Blast ({ crit = true })
	World ({ enemy }, { crits = false }) (config)
	T.eq (enemy.taken [1].damage, 90,        "full damage, not tripled")
	T.eq (enemy.taken [1].type,   DMG_BLAST, "no DMG_ACID")
	T.eq (config.crit,            true,      "config untouched")
end)

T.test ("a crit is tripled and carries DMG_ACID, Source's DMG_CRITICAL", function ()
	local enemy = Entity (V (0, 0, 0), BLUE)
	World ({ enemy }) (Blast ({ crit = true }))
	T.eq (enemy.taken [1].damage, 90 * 3,                        "tripled")
	T.eq (enemy.taken [1].type,   bit.bor (DMG_BLAST, DMG_ACID), "DMG_BLAST and DMG_ACID")
end)

T.test ("the inflictor is never hurt by its own blast", function ()
	local rocket = Entity (V (0, 0, 0), RED)
	local enemy = Entity (V (30, 0, 0), BLUE)
	World ({ rocket, enemy }) (Blast ({ inflictor = rocket, attackerTeam = BLUE }))
	T.eq (#rocket.taken, 0, "the rocket")
	T.eq (#enemy.taken,  0, "a teammate of the blast")
end)

T.test ("a box the sphere query finds is hurt only when its nearest point is in the radius", function ()
	local far = Entity (V (130, 0, 0), BLUE, { reach = 50, nearest = V (120, 0, 0) })
	local near = Entity (V (130, 0, 0), BLUE, { reach = 50, nearest = V (90, 0, 0) })
	World ({ far, near }) (Blast ())
	T.eq (#far.taken,  0, "nearest point out of the radius")
	T.eq (#near.taken, 1, "nearest point in the radius")
end)

T.test ("the world between the blast and a victim spares it", function ()
	local behind = Entity (V (40, 0, 0), BLUE)
	World ({ behind }, { blocked = { [behind] = true } }) (Blast ())
	T.eq (#behind.taken, 0, "blocked")
end)

T.test ("the enemy a projectile hit takes full damage wherever its centre is", function ()
	local enemy = Entity (V (90, 0, 0), BLUE)
	World ({ enemy }) (Blast ({ enemy = enemy }))
	T.eq (enemy.taken [1].damage, 90, "full damage")
end)

T.test ("an attacker that is gone is the world", function ()
	local gone = Entity (V (500, 0, 0), RED, { removed = true })
	local enemy = Entity (V (10, 0, 0), BLUE)
	World ({ enemy }) (Blast ({ attacker = gone }))
	T.eq (enemy.taken [1].attacker,  WORLD, "the world")
	T.eq (enemy.taken [1].inflictor, WORLD, "the world inflicts it")
end)

-- Who takes objectives: a player's class may say its players take none (its TakesObjectives
-- false: a creature too small to be found on a point), which the capture areas and the flag ask.
local function Gameplay (players, classes)
	local env = setmetatable (
		{
			SERVER = false,
			Vector = V,
			OBS_MODE_NONE = 0,
			util = {},
			GetConVar = function () return { GetBool = function () return true end } end,
			IsValid = function (ent) return ent ~= nil end,
			player = { GetAll = function () return players end },
			player_manager = { GetPlayerClass = function (ply) return ply.class end },
			baseclass = { Get = function (name) return classes [name] or {} end }
		}, { __index = _G })
	setfenv (assert (loadfile (FILE)), env) ()
	return env.util
end

local function Occupant (class, fields)
	local ply = { class = class, player = true, alive = true }
	for k, v in pairs (fields or {}) do ply [k] = v end
	function ply:IsPlayer () return self.player end
	function ply:Alive () return self.alive end
	function ply:GetObserverMode () return 0 end
	function ply:WorldSpaceCenter () return V (0, 0, 0) end
	return ply
end

local CLASSES = { soldier = {}, creature = { TakesObjectives = false }, eager = { TakesObjectives = true } }

T.test ("a player takes objectives unless their class says its players take none", function ()
	local util = Gameplay ({}, CLASSES)
	T.eq (util.CanTakeObjectives (Occupant ("soldier")),  true,  "a class that says nothing")
	T.eq (util.CanTakeObjectives (Occupant ("eager")),    true,  "a class that says so")
	T.eq (util.CanTakeObjectives (Occupant ("creature")), false, "a class that says not")
	T.eq (util.CanTakeObjectives (Occupant (nil)),        true,  "a player of no class")
	T.eq (util.CanTakeObjectives (Occupant ("unknown")),  true,  "a class nothing registered")
end)

T.test ("what is no player takes objectives as before: the question is a player class's", function ()
	local util = Gameplay ({}, CLASSES)
	T.eq (util.CanTakeObjectives (Occupant ("creature", { player = false })), true, "a soldier NPC")
end)

T.test ("the players inside a volume for an objective are those inside who take objectives", function ()
	local soldier, creature, dead = Occupant ("soldier"), Occupant ("creature"), Occupant ("soldier", { alive = false })
	local util = Gameplay ({ soldier, creature, dead }, CLASSES)
	local volume =
	{
		OBBMins = function () return V (-10, -10, -10) end,
		OBBMaxs = function () return V (10, 10, 10) end,
		WorldToLocal = function (_, point) return { WithinAABox = function () return point ~= nil end } end
	}
	local everyone = util.PlayersInside (volume)
	T.eq (#everyone, 2, "the living inside, for anything else that asks (a zapper, a dispenser)")
	local takers = util.ObjectivePlayersInside (volume)
	T.eq (#takers,    1,       "one takes objectives")
	T.eq (takers [1], soldier, "the soldier, not the creature")
end)

T.finish ()
