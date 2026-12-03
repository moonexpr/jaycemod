-- gravgun-probe: the stock gravity gun against a NextBot, on a plain sandbox server.
-- Server autorun; `gg_probe` runs it and writes data/ggprobe.json.

local REPORT = {}
local log = {}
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
	if isvector (value) or isangle (value) then return tostring (value) end
	return tostring (value)
end

-- Every hook.Call naming the gravity gun or the physgun, once per name and tick.
local seen = {}
local Call = hook.Call
function hook.Call (name, gm, ...)
	local lower = string.lower (name)
	if string.find (lower, "grav") or string.find (lower, "physgun") or string.find (lower, "punt") then
		local key = name .. engine.TickCount ()
		if not seen [key] then
			seen [key] = true
			local args = {}
			for i = 1, select ("#", ...) do args [i] = Describe ((select (i, ...))) end
			Note ("hook", { name = name, args = args })
		end
	end
	return Call (name, gm, ...)
end

-- The target: a NextBot that only stands and records what hurts it.
local TARGET = {
	Base = "base_nextbot",
	Type = "nextbot"
}
function TARGET:Initialize ()
	self:SetModel ("models/player/kleiner.mdl")
	self:SetHealth (100000)
end
function TARGET:RunBehaviour ()
	while true do coroutine.wait (1) end
end
function TARGET:OnInjured (info)
	Note (
		"damage",
		{
			amount = info:GetDamage (),
			type = info:GetDamageType (),
			attacker = Describe (info:GetAttacker ()),
			inflictor = Describe (info:GetInflictor ()),
			force = info:GetDamageForce ():Length ()
		}
	)
end
scripted_ents.Register (TARGET, "gg_probe_target")

-- The same target with a physics shadow: a box the size of its hull, as VPhysics sees it.
local SHADOW = table.Copy (TARGET)
function SHADOW:Initialize ()
	TARGET.Initialize (self)
	local mins, maxs = self:GetCollisionBounds ()
	self:PhysicsInitBox (mins, maxs)
	self:MakePhysicsObjectAShadow (false, false)
	local phys = self:GetPhysicsObject ()
	Note ("shadow", { valid = IsValid (phys), mins = tostring (mins), maxs = tostring (maxs) })
end
scripted_ents.Register (SHADOW, "gg_probe_shadow")

local CONVARS = {
	"physcannon_minforce", "physcannon_maxforce", "physcannon_maxmass", "physcannon_tracelength",
	"physcannon_pullforce", "physcannon_cone", "physcannon_punt_cone", "player_throwforce",
	"physcannon_chargetime", "physgun_maxrange", "physgun_limited", "sv_gravity"
}

local DRUM = "models/props_c17/oildrum001.mdl"

local function Spawn (class, pos, model)
	local ent = ents.Create (class)
	if model then ent:SetModel (model) end
	ent:SetPos (pos)
	ent:Spawn ()
	ent:Activate ()
	return ent
end

-- The bot's commands, set by the steps below and read by StartCommand.
local drive = { buttons = 0, angles = Angle () }
hook.Add ("StartCommand", "gg_probe", function (ply, cmd)
	if not ply.ggProbe then return end
	cmd:ClearMovement ()
	cmd:ClearButtons ()
	cmd:SetButtons (drive.buttons)
	cmd:SetViewAngles (drive.angles)
	ply:SetEyeAngles (drive.angles)
end)

local function Aim (ply, at)
	drive.angles = (at - ply:EyePos ()):Angle ()
end

local function Speed (ent)
	local phys = IsValid (ent) and ent:GetPhysicsObject ()
	return IsValid (phys) and phys:GetVelocity ():Length () or -1
end

local function Run ()
	log = {}
	REPORT = { map = game.GetMap (), version = VERSIONSTR, convars = {}, log = log }
	for _, name in ipairs (CONVARS) do
		local cv = GetConVar (name)
		REPORT.convars [name] = cv and cv:GetString () or "absent"
	end

	local origin = Vector (0, 0, 0)
	local tr = util.TraceLine ({ start = origin + Vector (0, 0, 1000), endpos = origin - Vector (0, 0, 1000) })
	local floor = tr.HitPos + Vector (0, 0, 2)
	REPORT.floor = tostring (floor)

	local ply = player.CreateNextBot ("ggprobe")
	ply.ggProbe = true
	ply:SetPos (floor)
	ply:Give ("weapon_physcannon")
	ply:SelectWeapon ("weapon_physcannon")

	local target = Spawn ("gg_probe_target", floor + Vector (400, 0, 0))
	local drum = Spawn ("prop_physics", floor + Vector (80, 0, 24), DRUM)
	REPORT.drumMass = drum:GetPhysicsObject ():GetMass ()
	REPORT.targetIsNPC = target:IsNPC ()
	REPORT.targetIsNextBot = target:IsNextBot ()

	local steps = {
		-- 1: punt the drum toward the target
		{ 1.0, function () Aim (ply, drum:WorldSpaceCenter ()); Note ("step", { name = "punt aim" }) end },
		{ 1.3, function () drive.buttons = IN_ATTACK end },
		{ 1.5, function () drive.buttons = 0 end },
		{ 1.6, function () Note ("speed", { name = "punted drum", speed = Speed (drum) }) end },
		-- 2: pick up a second drum and throw it
		{ 4.0, function ()
			drum = Spawn ("prop_physics", ply:GetPos () + Vector (80, 0, 24), DRUM)
			Aim (ply, drum:WorldSpaceCenter ())
			Note ("step", { name = "pickup aim" })
		end },
		{ 4.3, function () drive.buttons = IN_ATTACK2 end },
		{ 5.5, function () drive.buttons = 0; Aim (ply, target:WorldSpaceCenter ()) end },
		{ 6.0, function ()
			Note ("held", { name = "held drum", dist = drum:GetPos ():Distance (ply:EyePos ()), speed = Speed (drum) })
			drive.buttons = IN_ATTACK
		end },
		{ 6.2, function () drive.buttons = 0 end },
		{ 6.3, function () Note ("speed", { name = "thrown drum", speed = Speed (drum) }) end },
		-- 3: try to pick up the NextBot itself
		{ 9.0, function ()
			target:SetPos (ply:GetPos () + Vector (90, 0, 0))
			Aim (ply, target:WorldSpaceCenter ())
			Note ("step", { name = "grab nextbot", at = tostring (target:GetPos ()) })
		end },
		{ 9.3, function () drive.buttons = IN_ATTACK2 end },
		{ 10.5, function ()
			drive.buttons = 0
			Note ("step", { name = "nextbot after grab", at = tostring (target:GetPos ()) })
		end },
		{ 10.7, function () drive.buttons = IN_ATTACK end },
		{ 10.9, function () drive.buttons = 0 end }
	}
	-- 4: drums launched straight at each target, speed by speed; where each drum ends up says
	-- whether it struck the target or passed through it
	local shadow = Spawn ("gg_probe_shadow", floor + Vector (0, 400, 0))
	local at = 13
	for _, victim in ipairs ({ target, shadow }) do
		for _, speed in ipairs ({ 300, 600, 900, 1200, 1500, 2000 }) do
			steps [#steps + 1] = { at, function ()
				local home = victim == target and Vector (400, 0, 0) or Vector (0, 400, 0)
				victim:SetPos (floor + home)
				local start = victim:WorldSpaceCenter () - Vector (120, 0, 0)
				local d = Spawn ("prop_physics", start, DRUM)
				d:GetPhysicsObject ():SetVelocity (Vector (speed, 0, 0))
				Note ("launch", { victim = Describe (victim), speed = speed })
				timer.Simple (0.5, function ()
					if not IsValid (d) then return end
					Note (
						"after",
						{
							victim = Describe (victim),
							speed = speed,
							travelled = math.Round (d:GetPos ().x - start.x),
							passedTarget = d:GetPos ().x > victim:GetPos ().x + 20,
							drumSpeed = math.Round (Speed (d))
						}
					)
					d:Remove ()
				end)
			end }
			at = at + 1.5
		end
	end
	steps [#steps + 1] = { at + 1, function ()
		file.Write ("ggprobe.json", util.TableToJSON (REPORT, true))
		print ("[gg_probe] done: data/ggprobe.json")
		ply:Kick ("probe done")
	end }

	local start = CurTime ()
	for _, step in ipairs (steps) do
		timer.Simple (step [1], step [2])
	end
	print ("[gg_probe] started at " .. start)
end

concommand.Add ("gg_probe", function (ply)
	if IsValid (ply) then return end
	Run ()
end)
