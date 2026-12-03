-- nb2-probe: does a movable physics shadow, made as an NPC's (PhysicsInitShadow (true, false), a
-- body's mass) and moved onto the body every tick, give base_nextbot2 Source's impact damage, at
-- rest and while it walks its path; and how far does the shadow lag the walking body?
-- Needs Wetsands and NextBot2's binary (win64 only). Server autorun; `gg_nb2_probe` runs it and
-- writes data/ggnb2.json.

local log = {}
local REPORT = { log = log }
local function Note (kind, fields)
	fields.kind = kind
	fields.t = math.Round (CurTime (), 3)
	log [#log + 1] = fields
end

local DRUM = "models/props_c17/oildrum001.mdl"
local SPEEDS = { 600, 1200, 2000 }
local SHADOW_MASS = 85

local function Describe (value)
	if not IsValid (value) then return "NULL" end
	return value:GetClass () .. "#" .. value:EntIndex ()
end

-- The shadow an NPC makes for itself (CAI_BaseNPC::SetupVPhysicsHull), at a body's mass.
local function GiveShadow (ent)
	ent:PhysicsInitShadow (true, false)
	local phys = ent:GetPhysicsObject ()
	if IsValid (phys) then phys:SetMass (SHADOW_MASS) end
	ent.ggSynced = true
	return IsValid (phys)
end

local probed = {}
hook.Add ("EntityTakeDamage", "gg_nb2_probe", function (victim, info)
	if not probed [victim] then return end
	Note (
		"damage",
		{
			victim = Describe (victim),
			amount = info:GetDamage (),
			type = info:GetDamageType (),
			attacker = Describe (info:GetAttacker ())
		}
	)
end)

-- Shadows synced each tick; the widest gap between a shadow and its body, per target and window.
local gaps = {}
hook.Add ("Think", "gg_nb2_probe", function ()
	for ent in pairs (probed) do
		if IsValid (ent) and ent.ggSynced then
			local phys = ent:GetPhysicsObject ()
			if IsValid (phys) then
				phys:UpdateShadow (ent:GetPos (), ent:GetAngles (), FrameTime ())
				local window = ent.ggWindow
				if window then
					local gap = phys:GetPos ():Distance (ent:GetPos ())
					gaps [window] = math.max (gaps [window] or 0, gap)
				end
			end
		end
	end
end)

local function FloorUnder (at)
	local tr = util.TraceLine ({ start = at + Vector (0, 0, 1000), endpos = at - Vector (0, 0, 20000), mask = MASK_NPCSOLID })
	return tr.HitPos + Vector (0, 0, 2)
end

-- A drum at `speed` along +x into the target's centre, led by `lead` (where the target will be).
local function Launch (target, speed, label)
	local ent = target.ent
	local lead = ent:GetVelocity () * (100 / speed)
	local start = ent:WorldSpaceCenter () - Vector (100, 0, 0) + Vector (0, lead.y, 0)
	local before = ent:Health ()
	local drum = ents.Create ("prop_physics")
	drum:SetModel (DRUM)
	drum:SetPos (start)
	drum:Spawn ()
	drum:GetPhysicsObject ():SetVelocity (Vector (speed, 0, 0))
	timer.Simple (0.6, function ()
		if not IsValid (ent) then return end
		Note (
			"strike",
			{
				victim = target.name,
				label = label,
				speed = speed,
				lost = before - ent:Health (),
				travelled = IsValid (drum) and math.Round (drum:GetPos ().x - start.x) or "gone",
				walkSpeed = math.Round (ent:GetVelocity ():Length2D ())
			}
		)
		if IsValid (drum) then drum:Remove () end
	end)
end

local TARGETS = {
	{ name = "npc_citizen", class = "npc_citizen" },
	{ name = "nb2_plain", class = "npc_pathfollower" },
	{ name = "nb2_shadow", class = "npc_pathfollower", shadow = true }
}

local function Run ()
	for i, target in ipairs (TARGETS) do
		target.home = FloorUnder (Vector (3000, -3000 + (i - 1) * 1500, 0))
		local ent = ents.Create (target.class)
		-- a tool's follower: Idle, then Travel to what SetGoal names (a console's runs a task)
		if target.class == "npc_pathfollower" then ent.ToolManaged = true end
		ent:SetPos (target.home)
		ent:Spawn ()
		ent:Activate ()
		target.ent = ent
		probed [ent] = true
		timer.Simple (0, function ()
			if not IsValid (ent) then
				Note ("refused", { victim = target.name })
				return
			end
			ent:SetHealth (100000)
			local made = target.shadow and GiveShadow (ent) or false
			local phys = ent:GetPhysicsObject ()
			Note (
				"spawned",
				{
					victim = target.name,
					shadow = made,
					mass = IsValid (phys) and phys:GetMass () or "none",
					solid = ent:GetSolid (),
					group = ent:GetCollisionGroup (),
					mask = ent:IsNextBot () and ent:GetSolidMask () or "npc",
					engine = ent.state and "nextbot2" or "stock"
				}
			)
		end)
	end

	-- at rest: one drum a speed, 1.2 s apart
	local at = 2
	for _, speed in ipairs (SPEEDS) do
		timer.Simple (at, function ()
			for _, target in ipairs (TARGETS) do
				if IsValid (target.ent) then
					target.ent:SetPos (target.home)
					Launch (target, speed, "rest")
				end
			end
		end)
		at = at + 1.2
	end

	-- walking: the followers sent 2000 units along +y; struck at each speed once under way
	timer.Simple (at, function ()
		for _, target in ipairs (TARGETS) do
			if IsValid (target.ent) and target.ent.SetGoal then
				target.ent:SetGoal (FloorUnder (target.home + Vector (0, 2000, 0)))
				target.ent.ggWindow = target.name .. " walking"
			end
		end
	end)
	at = at + 1.5
	for _, speed in ipairs (SPEEDS) do
		timer.Simple (at, function ()
			for _, target in ipairs (TARGETS) do
				if IsValid (target.ent) and target.ent.SetGoal then Launch (target, speed, "walking") end
			end
		end)
		at = at + 1.2
	end

	timer.Simple (at + 1, function ()
		REPORT.gaps = {}
		for window, gap in pairs (gaps) do REPORT.gaps [window] = math.Round (gap, 1) end
		file.Write ("ggnb2.json", util.TableToJSON (REPORT, true))
		print ("[gg_nb2_probe] done: data/ggnb2.json")
	end)
end

concommand.Add ("gg_nb2_probe", function (ply)
	if IsValid (ply) then return end
	Run ()
end)
