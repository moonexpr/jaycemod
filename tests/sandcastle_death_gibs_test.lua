-- Sandcastle's death_gibs effect (entities/effects/death_gibs.lua): a body burst as it dies flings
-- HL2's gibs. GMod's EFFECT global exists only while an effect's file loads; an effect that reads it
-- later, as its gibs fly, errors on every burst ("attempt to index global 'EFFECT'", found on a
-- client watching a blast). The effect is loaded here as GMod loads it, the global taken away
-- after, and then run.
local T = dofile ("tests/harness.lua")

local SOURCE = "addons/sandcastle/gamemodes/sandcastle/entities/effects/death_gibs.lua"
local BLAST = 1

-- A vector as the effect does sums with it.
local Vec
local VectorMeta =
{
	__add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end,
	__sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end,
	__mul = function (a, k)
		if type (a) == "number" then a, k = k, a end
		return Vec (a.x * k, a.y * k, a.z * k)
	end,
	__index = { Length = function (a) return math.sqrt (a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end }
}
Vec = function (x, y, z) return setmetatable ({ x = x or 0, y = y or 0, z = z or 0 }, VectorMeta) end

local function Gib (props)
	local phys = { spun = nil }
	function phys:IsValid () return true end
	function phys:SetVelocity (v) self.velocity = v end
	function phys:AddAngleVelocity (v) self.spun = v end
	function phys:Wake () end
	local gib = { phys = phys, velocity = Vec (300, 0, 0) }
	function gib:SetCollisionGroup () end
	function gib:GetVelocity () return self.velocity end
	function gib:GetPos () return Vec (10, 0, 40) end
	function gib:AddCallback (event, fn) self.callbacks = self.callbacks or {} self.callbacks [event] = fn end
	function gib:GetPhysicsObject () return self.phys end
	function gib:SetPos () end
	function gib:SetAngles () end
	function gib:Spawn () end
	props [#props + 1] = gib
	return gib
end

-- The effect as GMod loads it: EFFECT the table being made while the file runs, gone after.
-- The effect's clock: its delayed and repeating timers, run when a test advances it.
local clock, drops, emitters

local function Advance (seconds)
	clock.now = clock.now + seconds
	for _, fn in pairs (clock.repeating) do fn () end
	local due = {}
	for i = #clock.later, 1, -1 do
		if clock.later [i].at <= clock.now then due [#due + 1] = table.remove (clock.later, i) end
	end
	for _, later in ipairs (due) do later.fn () end
end

local function LoadEffect (played)
	clock, drops, emitters = { now = 0, later = {}, repeating = {} }, {}, {}
	local props = {}
	local effect = {}
	local env = setmetatable (
		{
			EFFECT = effect,
			baseclass = { Get = function () return { BLAST = BLAST } end },
			Vector = Vec,
			VectorRand = function () return Vec (1, 0, 0) end,
			AngleRand = function () return {} end,
			vector_up = Vec (0, 0, 1),
			IsValid = function (x) return x ~= nil and (type (x) ~= "table" or x.IsValid == nil or x:IsValid ()) end,
			COLLISION_GROUP_DEBRIS = 1,
			BLOOD_COLOR_RED = 0,
			ents = { CreateClientProp = function () return Gib (props) end },
			timer =
			{
				Simple = function (seconds, fn) clock.later [#clock.later + 1] = { at = seconds, fn = fn } end,
				Create = function (name, interval, reps, fn) clock.repeating [name] = fn end,
				Remove = function (name) clock.repeating [name] = nil end
			},
			CurTime = function () return clock.now end,
			-- GMod's math, with its Rand
			math = setmetatable ({ Rand = function (low) return low end }, { __index = math }),
			ParticleEmitter = function ()
				local emitter = { finished = false }
				function emitter:Add (material, at)
					local particle = setmetatable ({ material = material, at = at }, { __index = function () return function () end end })
					drops [#drops + 1] = particle
					return particle
				end
				function emitter:Finish () self.finished = true end
				emitters [#emitters + 1] = emitter
				return emitter
			end,
			util =
			{
				Effect = function (name, data) played [#played + 1] = name played [name] = (played [name] or 0) + 1
					if name == "bloodspray" then played.sprays = played.sprays or {} played.sprays [#played.sprays + 1] = data end
				end,
				Decal = function (name) played.decals = (played.decals or 0) + 1 end
			},
			sound = { Play = function (name) played [#played + 1] = name end },
			-- what each effect is given, kept by its setter's name (SetFlags: Flags)
			EffectData = function ()
				local fields = {}
				return setmetatable (fields, { __index = function (_, key)
					return function (_, value) rawset (fields, key:gsub ("^Set", ""), value) end
				end })
			end
		}, { __index = _G }
	)
	setfenv (assert (loadfile (SOURCE)), env) ()
	env.EFFECT = nil
	return setmetatable ({}, { __index = effect }), props
end

-- GMod removes an effect once its Think answers false, the frame after Init: what its timers and
-- callbacks run later cannot read it. Its fields read nil, as a removed effect's do.
local function RemoveEffect (instance)
	setmetatable (instance, nil)
end

local function Data (flags)
	return
	{
		GetOrigin = function () return Vec (0, 0, 40) end,
		GetNormal = function () return Vec (1, 0, 0) end,
		GetMagnitude = function () return 1000 end,
		GetFlags = function () return flags end
	}
end

T.test ("a burst flings and spins its gibs once GMod's EFFECT global is gone", function ()
	local played = {}
	local effect, props = LoadEffect (played)
	effect:Init (Data (BLAST))
	T.eq (#props,                     effect.COUNT, "every gib made")
	T.eq (props [1].phys.spun ~= nil, true,         "spun")
	T.eq (props [1].phys.spun.x,      effect.SPIN,  "by the effect's own spin")
end)

T.test ("a blast adds the explosion; an impact does not", function ()
	local played = {}
	local blast = LoadEffect (played)
	blast:Init (Data (BLAST))
	local exploded = false
	for _, name in ipairs (played) do exploded = exploded or name == "Explosion" end
	T.eq (exploded, true, "a blast")
	played = {}
	local impact = LoadEffect (played)
	impact:Init (Data (2))
	exploded = false
	for _, name in ipairs (played) do exploded = exploded or name == "Explosion" end
	T.eq (exploded, false, "an impact")
end)

-- HL2's bloodspray flags (shareddefs.h): drops, gore, and the cloud, its red mist.
local DROPS, GORE, CLOUD = 0x01, 0x02, 0x04

local function SpraysWith (played, flag)
	local count = 0
	for _, data in ipairs (played.sprays or {}) do
		if bit.band (data.Flags, flag) ~= 0 then count = count + 1 end
	end
	return count
end

T.test ("every burst splashes blood about, drops and gore, as HL2's bloodspray throws it", function ()
	local played = {}
	local impact = LoadEffect (played)
	impact:Init (Data (2))
	T.eq (SpraysWith (played, DROPS) >= 1, true, "drops")
	T.eq (SpraysWith (played, GORE) >= 1,  true, "gore")
	T.eq (SpraysWith (played, CLOUD),      0,    "an impact leaves no mist")
	T.eq (played.sprays [1].Color,         0,    "red blood")
end)

T.test ("a blast leaves a red mist hanging where the body was", function ()
	local played = {}
	local blast = LoadEffect (played)
	blast:Init (Data (BLAST))
	T.eq (SpraysWith (played, CLOUD) >= 1, true, "a cloud of blood")
	T.eq (SpraysWith (played, DROPS) >= 1, true, "and the splash")
end)

T.test ("the splash lasts: its sprays come in waves, WAVE_GAP apart", function ()
	local played = {}
	local impact = LoadEffect (played)
	impact:Init (Data (2))
	local splashes, waves, gap = impact.SPLASHES, impact.SPLASH_WAVES, impact.WAVE_GAP
	RemoveEffect (impact)
	T.eq (#played.sprays, splashes, "the first wave at once")
	for _ = 1, waves do Advance (gap) end
	T.eq (#played.sprays, splashes * waves, "every wave, one after another, the effect long gone")
end)

T.test ("each gib bleeds a trail of blood as it flies, until BLEED_TIME is over", function ()
	local played = {}
	local effect, props = LoadEffect (played)
	effect:Init (Data (2))
	local interval, bleed, material = effect.BLEED_INTERVAL, effect.BLEED_TIME, effect.BLEED_MATERIAL
	RemoveEffect (effect)
	Advance (interval)
	T.eq (#drops,             #props,   "a drop behind each flying gib, the effect long gone")
	T.eq (drops [1].material, material, "of blood")
	props [1].velocity = Vec (0, 0, 0)
	local before = #drops
	Advance (interval)
	T.eq (#drops, before + #props - 1, "a gib at rest leaves none")
	Advance (bleed)
	before = #drops
	Advance (interval)
	T.eq (#drops,                before, "bled out")
	T.eq (emitters [1].finished, true,   "its emitter let go")
end)

T.test ("a gib striking hard splats blood where it lands, a few times at most", function ()
	local played = {}
	local effect, props = LoadEffect (played)
	effect:Init (Data (2))
	local speed, splats = effect.SPLAT_SPEED, effect.SPLATS
	RemoveEffect (effect)
	local strike = props [1].callbacks.PhysicsCollide
	local before = played.decals
	local hit = { Speed = speed + 1, HitPos = Vec (0, 0, 0), HitNormal = Vec (0, 0, 1) }
	strike (props [1], hit)
	T.eq (played.decals, before + 1, "a splat, the effect long gone")
	strike (props [1], { Speed = speed - 1, HitPos = Vec (0, 0, 0), HitNormal = Vec (0, 0, 1) })
	T.eq (played.decals, before + 1, "a soft touch leaves none")
	for _ = 1, splats + 2 do strike (props [1], hit) end
	T.eq (played.decals, before + splats, "no more than SPLATS a gib")
end)

T.finish ()
