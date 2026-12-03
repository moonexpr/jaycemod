-- shadow-probe: does a prop striking a NextBot's physics shadow reach Source's impact damage
-- (CBaseCombatCharacter::VPhysicsShadowCollision), as it does a classic NPC's?
-- Server autorun; `gg_shadow_probe` runs it and writes data/ggshadow.json.

local log = {}
local REPORT = { log = log }
local function Note (kind, fields)
	fields.kind = kind
	fields.t = math.Round (CurTime (), 3)
	log [#log + 1] = fields
end

local function Describe (value)
	if isentity (value) then
		if not IsValid (value) then return "NULL" end
		return value:GetClass () .. "#" .. value:EntIndex ()
	end
	return tostring (value)
end

-- How each target's shadow is made.
local SHADOWS = {
	-- a box the size of the hull, made a shadow by Lua (the first probe's)
	lua_box = function (self)
		local mins, maxs = self:GetCollisionBounds ()
		self:PhysicsInitBox (mins, maxs)
		self:MakePhysicsObjectAShadow (false, false)
	end,
	-- the engine's VPhysicsInitShadow on the player model (a ragdoll's .phy)
	init_shadow = function (self)
		self:PhysicsInitShadow (false, false)
	end,
	-- as an NPC makes its own (CAI_BaseNPC::SetupVPhysicsHull): physics may move it
	init_shadow_move = function (self)
		self:PhysicsInitShadow (true, false)
	end,
	-- the same, with a body's mass, as CAI_BaseNPC sets its shadow's from the model
	init_shadow_move_mass = function (self)
		self:PhysicsInitShadow (true, false)
		self:GetPhysicsObject ():SetMass (85)
	end,
	-- the engine's VPhysicsInitShadow on a model with one convex
	init_shadow_crate = function (self)
		self:SetModel ("models/props_junk/wood_crate001a.mdl")
		self:PhysicsInitShadow (false, false)
	end
}

for name, make in pairs (SHADOWS) do
	local ENT = { Base = "base_nextbot", Type = "nextbot" }
	function ENT:Initialize ()
		self:SetModel ("models/player/kleiner.mdl")
		self:SetHealth (100000)
		make (self)
		self:AddCallback ("PhysicsCollide", function (ent, data)
			Note (
				"collide",
				{
					victim = Describe (ent),
					other = Describe (data.HitEntity),
					speed = math.Round (data.Speed),
					theirSpeed = math.Round (data.TheirOldVelocity:Length ())
				}
			)
		end)
	end
	function ENT:RunBehaviour ()
		while true do coroutine.wait (1) end
	end
	scripted_ents.Register (ENT, "gg_shadow_" .. name)
end

-- Every damage anything takes in the probe, from whatever path.
hook.Add ("EntityTakeDamage", "gg_shadow_probe", function (victim, info)
	if not victim.ggShadowProbe then return end
	Note (
		"damage",
		{
			victim = Describe (victim),
			amount = info:GetDamage (),
			type = info:GetDamageType (),
			attacker = Describe (info:GetAttacker ()),
			inflictor = Describe (info:GetInflictor ())
		}
	)
end)

local DRUM = "models/props_c17/oildrum001.mdl"
local SPEEDS = { 600, 1200, 2000 }

local function Physics (ent)
	local phys = ent:GetPhysicsObject ()
	if not IsValid (phys) then return { valid = false } end
	return
	{
		valid = true,
		mass = phys:GetMass (),
		moveable = phys:IsMoveable (),
		motion = phys:IsMotionEnabled (),
		collisions = phys:IsCollisionEnabled (),
		movetype = ent:GetMoveType (),
		solid = ent:GetSolid ()
	}
end

local function Run ()
	local tr = util.TraceLine ({ start = Vector (0, 0, 1000), endpos = Vector (0, 0, -20000) })
	local floor = tr.HitPos + Vector (0, 0, 2)
	local classes = {
		"npc_citizen", "gg_shadow_lua_box", "gg_shadow_init_shadow", "gg_shadow_init_shadow_move",
		"gg_shadow_init_shadow_move_mass", 		"gg_shadow_init_shadow_crate"
	}
	local targets = {}
	for i, class in ipairs (classes) do
		local at = Vector (3000, (i - 1) * 300, 0)
		local below = util.TraceLine ({ start = at + Vector (0, 0, 1000), endpos = at - Vector (0, 0, 20000), mask = MASK_NPCSOLID })
		local home = below.HitPos + Vector (0, 0, 2)
		local ent = ents.Create (class)
		ent:SetPos (home)
		ent:Spawn ()
		ent:Activate ()
		ent.ggShadowProbe = true
		if ent:IsNPC () then
			ent:SetHealth (100000)
			ent:AddCallback ("PhysicsCollide", function () Note ("collide", { victim = Describe (ent) }) end)
		end
		targets [#targets + 1] = { ent = ent, home = home }
		Note ("target", { victim = Describe (ent), model = ent:GetModel (), physics = Physics (ent) })
	end

	local at = 2
	for _, target in ipairs (targets) do
		for _, speed in ipairs (SPEEDS) do
			timer.Simple (at, function ()
				local ent = target.ent
				if not IsValid (ent) then return end
				ent:SetPos (target.home)
				local start = ent:WorldSpaceCenter () - Vector (80, 0, 0)
				local drum = ents.Create ("prop_physics")
				drum:SetModel (DRUM)
				drum:SetPos (start)
				drum:Spawn ()
				drum:GetPhysicsObject ():SetVelocity (Vector (speed, 0, 0))
				Note ("launch", { victim = Describe (ent), speed = speed })
				timer.Simple (0.5, function ()
					if not IsValid (drum) then return end
					Note (
						"after",
						{
							victim = Describe (ent),
							speed = speed,
							travelled = math.Round (drum:GetPos ().x - start.x),
							health = ent:Health (),
							shoved = math.Round (ent:GetPos ():Distance (target.home))
						}
					)
					drum:Remove ()
				end)
			end)
			at = at + 1.2
		end
	end
	timer.Simple (at + 1, function ()
		file.Write ("ggshadow.json", util.TableToJSON (REPORT, true))
		print ("[gg_shadow_probe] done: data/ggshadow.json")
	end)
end

concommand.Add ("gg_shadow_probe", function (ply)
	if IsValid (ply) then return end
	Run ()
end)
