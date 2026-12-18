-- util.TFBlastDamage (includes/extensions/util_gameplay.lua): CTFGameRules::RadiusDamage, a
-- games.gameplay.combat Explosion run against the world: the entities in the
-- radius, the trace to each, and the damage dealt. Once the combat feature's
-- Explode; the world here is fakes, the Explosion's own rules are
-- games_gameplay_combat_test's.
local T = dofile ("tests/harness.lua")
local Fake = dofile ("tests/fake_actor.lua")
local Combat = gameplay.combat
local Teams = gameplay.teams

local V = Fake.Vector
local ROOT = "addons/sandcastle/gamemodes/wetsands/gamemode/"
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
			MASK_SHOT = 0x4600400B,
			CONTENTS_HITBOX = 0x40000000,
			DMG_BLAST = DMG_BLAST,
			DMG_ACID = DMG_ACID,
			WS =
			{
				CritsEnabled = function () return toggles.crits ~= false end,
				FriendlyFire = function () return toggles.friendlyFire == true end
			},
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
	setfenv (assert (loadfile (ROOT .. "includes/extensions/util_gameplay.lua")), env) ()
	return env.util.TFBlastDamage
end

local function Blast (fields)
	local config = { origin = V (0, 0, 0), radius = 100, damage = 90, attackerTeam = RED }
	for k, v in pairs (fields or {}) do config [k] = v end
	return config
end

local function Expected (config, ent)
	return Combat.Explosion.New (config):DamageTo (
		{
			team = ent:Team (),
			isAttacker = false,
			distance = Distance (config.origin, ent.pos),
			visible = true
		}
	)
end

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
	T.eq (enemy.taken [1].damage, 90 * Combat.CRIT_MULTIPLIER,   "tripled")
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

T.finish ()
