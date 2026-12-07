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
	end
}
Vec = function (x, y, z) return setmetatable ({ x = x or 0, y = y or 0, z = z or 0 }, VectorMeta) end

local function Gib (props)
	local phys = { spun = nil }
	function phys:IsValid () return true end
	function phys:SetVelocity (v) self.velocity = v end
	function phys:AddAngleVelocity (v) self.spun = v end
	function phys:Wake () end
	local gib = { phys = phys }
	function gib:SetCollisionGroup () end
	function gib:GetPhysicsObject () return self.phys end
	function gib:SetPos () end
	function gib:SetAngles () end
	function gib:Spawn () end
	props [#props + 1] = gib
	return gib
end

-- The effect as GMod loads it: EFFECT the table being made while the file runs, gone after.
local function LoadEffect (played)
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
			timer = { Simple = function () end },
			util =
			{
				Effect = function (name, data) played [#played + 1] = name played [name] = (played [name] or 0) + 1
					if name == "bloodspray" then played.sprays = played.sprays or {} played.sprays [#played.sprays + 1] = data end
				end,
				Decal = function () end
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

T.finish ()
