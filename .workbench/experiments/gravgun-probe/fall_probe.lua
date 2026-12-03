-- fall-probe: why a stock NextBot given a physics object falls through the world. Each tick it
-- replays NextBotGroundLocomotion::UpdateGroundConstraint's floor trace (a hull from a step above
-- the feet to a step below, the body's solid mask, the body filtered out) and records what a
-- physics object could change: collision group, solid flags, solid mask, move type.
-- Server autorun; `gg_fall_probe` runs it and writes data/ggfall.json.

local REPORT = { variants = {}, ticks = {} }

local VARIANTS = {
	plain = function () end,
	shadow = function (self) self:PhysicsInitShadow (false, false) end,
	-- the shadow kept, its collisions off: is it the shadow's collisions, or its being there?
	nocollide = function (self)
		self:PhysicsInitShadow (false, false)
		self:GetPhysicsObject ():EnableCollisions (false)
	end,
	-- the shadow made and destroyed again: does it leave anything behind?
	destroyed = function (self)
		self:PhysicsInitShadow (false, false)
		self:PhysicsDestroy ()
	end
}

local function State (ent)
	return
	{
		group = ent:GetCollisionGroup (),
		solid = ent:GetSolid (),
		solidFlags = ent:GetSolidFlags (),
		solidMask = ent:GetSolidMask (),
		movetype = ent:GetMoveType (),
		hasPhysics = IsValid (ent:GetPhysicsObject ())
	}
end

for name, make in pairs (VARIANTS) do
	local ENT = { Base = "base_nextbot", Type = "nextbot" }
	function ENT:Initialize ()
		self:SetModel ("models/player/kleiner.mdl")
		REPORT.variants [name] = { before = State (self) }
		make (self)
		REPORT.variants [name].after = State (self)
	end
	function ENT:RunBehaviour ()
		while true do coroutine.yield () end
	end
	scripted_ents.Register (ENT, "gg_fall_" .. name)
end

-- UpdateGroundConstraint's trace, as the SDK writes it.
local function GroundTrace (ent)
	local step = ent.loco:GetStepHeight ()
	local mins, maxs = ent:GetCollisionBounds ()
	local half = (maxs.x - mins.x) / 2
	local pos = ent:GetPos ()
	return util.TraceHull (
		{
			start = pos + Vector (0, 0, step + 0.001),
			endpos = pos - Vector (0, 0, step + 0.01),
			mins = Vector (-half, -half, 0),
			maxs = Vector (half, half, step),
			mask = ent:GetSolidMask (),
			filter = ent
		}
	)
end

local watched = {}
hook.Add ("Think", "gg_fall_probe", function ()
	for name, ent in pairs (watched) do
		if IsValid (ent) and #REPORT.ticks < 400 then
			local tr = GroundTrace (ent)
			REPORT.ticks [#REPORT.ticks + 1] = {
				t = math.Round (CurTime (), 3),
				variant = name,
				z = math.Round (ent:GetPos ().z, 1),
				onGround = ent.loco:IsOnGround (),
				vz = math.Round (ent.loco:GetVelocity ().z, 1),
				startSolid = tr.StartSolid,
				allSolid = tr.AllSolid,
				fraction = math.Round (tr.Fraction, 3),
				hit = IsValid (tr.Entity) and tr.Entity:GetClass () or (tr.HitWorld and "world" or "none")
			}
		end
	end
end)

local function Run ()
	local tr = util.TraceLine ({ start = Vector (0, 0, 1000), endpos = Vector (0, 0, -20000) })
	local floor = tr.HitPos + Vector (0, 0, 2)
	REPORT.floorZ = tr.HitPos.z
	local i = 0
	for name in pairs (VARIANTS) do
		local ent = ents.Create ("gg_fall_" .. name)
		ent:SetPos (floor + Vector (0, i * 300, 0))
		ent:Spawn ()
		ent:Activate ()
		watched [name] = ent
		i = i + 1
	end
	timer.Simple (1.5, function ()
		for name, ent in pairs (watched) do
			REPORT.variants [name].final = { z = math.Round (ent:GetPos ().z, 1), state = State (ent) }
		end
		file.Write ("ggfall.json", util.TableToJSON (REPORT, true))
		print ("[gg_fall_probe] done: data/ggfall.json")
	end)
end

concommand.Add ("gg_fall_probe", function (ply)
	if IsValid (ply) then return end
	Run ()
end)
