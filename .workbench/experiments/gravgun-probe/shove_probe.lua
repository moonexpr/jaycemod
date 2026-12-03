-- shove-probe: does a NextBot's movable physics shadow (PhysicsInitShadow (true, false), a body's
-- mass) move the NextBot itself, at rest, when struck, or while it walks; and does the shadow
-- keep up with the body as it walks?
-- Server autorun; `gg_shove_probe` runs it and writes data/ggshove.json.

local log = {}
local REPORT = { log = log }
local function Note (kind, fields)
	fields.kind = kind
	fields.t = math.Round (CurTime (), 3)
	log [#log + 1] = fields
end

local DRUM = "models/props_c17/oildrum001.mdl"
local WALK_SPEED = 120

local SHADOWS = {
	plain = function () end,
	static = function (self) self:PhysicsInitShadow (false, false) end,
	movable = function (self)
		self:PhysicsInitShadow (true, false)
		self:GetPhysicsObject ():SetMass (85)
	end,
	-- the same, its solid put back to the box NextBot's own traces were made for
	bbox = function (self)
		self:PhysicsInitShadow (true, false)
		self:GetPhysicsObject ():SetMass (85)
		self:SetSolid (SOLID_BBOX)
	end,
	-- the same, and its shadow moved onto the body every tick (synced in the Think below)
	synced = function (self)
		self:PhysicsInitShadow (true, false)
		self:GetPhysicsObject ():SetMass (85)
		self:SetSolid (SOLID_BBOX)
		self.ggSync = true
	end
}

for name, make in pairs (SHADOWS) do
	local ENT = { Base = "base_nextbot", Type = "nextbot" }
	function ENT:Initialize ()
		self:SetModel ("models/player/kleiner.mdl")
		self:SetHealth (100000)
		make (self)
	end
	-- Walks straight toward walkTo while it is set, without a path: loco:Approach alone.
	function ENT:RunBehaviour ()
		while true do
			if self.walkTo then
				self.loco:SetDesiredSpeed (WALK_SPEED)
				self.loco:Approach (self.walkTo, 1)
				self.loco:FaceTowards (self.walkTo)
			end
			coroutine.yield ()
		end
	end
	scripted_ents.Register (ENT, "gg_shove_" .. name)
end

-- One window: a target watched every tick from now for `span` seconds, summarised as how far it
-- strayed from where it began (at rest) or from its line (walking, along y: the stray is in x),
-- and how far its shadow was from its body.
local windows = {}
local function Watch (ent, label, span, walking)
	local phys = ent:GetPhysicsObject ()
	windows [#windows + 1] = {
		ent = ent,
		label = label,
		walking = walking,
		start = ent:GetPos (),
		began = CurTime (),
		until_ = CurTime () + span,
		stray = 0,
		strayAt = 0,
		gap = 0,
		travelled = 0,
		hasShadow = IsValid (phys)
	}
end

-- Raw samples: the shadowed targets' body and shadow every third tick, from spawn.
local traced = {}
local samples = {}
REPORT.samples = samples
hook.Add ("Think", "gg_shove_probe", function ()
	local now = CurTime ()
	for _, ent in ipairs (ents.FindByClass ("gg_shove_synced")) do
		local phys = ent:GetPhysicsObject ()
		if IsValid (phys) then phys:UpdateShadow (ent:GetPos (), ent:GetAngles (), FrameTime ()) end
	end
	if engine.TickCount () % 3 == 0 then
		for _, ent in ipairs (traced) do
			local phys = IsValid (ent) and ent:GetPhysicsObject ()
			if IsValid (phys) then
				local body, shadow = ent:GetPos (), phys:GetPos ()
				samples [#samples + 1] = {
					t = math.Round (now, 3),
					victim = ent:GetClass (),
					body = { math.Round (body.x), math.Round (body.y), math.Round (body.z) },
					shadow = { math.Round (shadow.x), math.Round (shadow.y), math.Round (shadow.z) },
					asleep = phys:IsAsleep ()
				}
			end
		end
	end
	for i = #windows, 1, -1 do
		local w = windows [i]
		if not IsValid (w.ent) then
			table.remove (windows, i)
		elseif now > w.until_ then
			Note (
				"window",
				{
					victim = w.ent:GetClass (),
					label = w.label,
					stray = math.Round (w.stray, 1),
					strayAt = math.Round (w.strayAt, 2),
					shadowGap = w.hasShadow and math.Round (w.gap, 1) or "none",
					travelled = math.Round (w.travelled, 1)
				}
			)
			table.remove (windows, i)
		else
			local pos = w.ent:GetPos ()
			local stray = w.walking and math.abs (pos.x - w.start.x) or pos:Distance (w.start)
			if stray > w.stray then
				w.stray, w.strayAt = stray, now - w.began
			end
			w.travelled = math.max (w.travelled, math.abs (pos.y - w.start.y))
			local phys = w.ent:GetPhysicsObject ()
			if IsValid (phys) then
				w.gap = math.max (w.gap, phys:GetPos ():Distance (pos))
			end
		end
	end
end)

local function Launch (ent, speed, lead)
	local start = ent:WorldSpaceCenter () - Vector (100, 0, 0) + (lead or Vector ())
	local drum = ents.Create ("prop_physics")
	drum:SetModel (DRUM)
	drum:SetPos (start)
	drum:Spawn ()
	drum:GetPhysicsObject ():SetVelocity (Vector (speed, 0, 0))
	timer.Simple (1.5, function () if IsValid (drum) then drum:Remove () end end)
	return drum
end

-- The floor under a point, a little above it: gm_flatgrass's floor is not one height (it drops
-- 512 units off the spawn platform round the origin), so each target is set on its own, out on
-- the open floor at x 3000.
function FloorUnder (at)
	local tr = util.TraceLine ({ start = at + Vector (0, 0, 1000), endpos = at - Vector (0, 0, 20000), mask = MASK_NPCSOLID })
	return tr.HitPos + Vector (0, 0, 2)
end

local function Run ()
	local classes = {
		"npc_citizen", "gg_shove_plain", "gg_shove_static", "gg_shove_movable", "gg_shove_bbox", "gg_shove_synced"
	}
	local targets = {}
	for i, class in ipairs (classes) do
		local ent = ents.Create (class)
		local home = FloorUnder (Vector (3000, -4000 + (i - 1) * 900, 0))
		ent:SetPos (home)
		ent:Spawn ()
		ent:Activate ()
		targets [i] = { ent = ent, home = home, class = class }
		if class ~= "npc_citizen" and class ~= "gg_shove_plain" then traced [#traced + 1] = ent end
		Note ("spawned", { victim = class, home = tostring (home), solid = ent:GetSolid () })
	end

	-- 1: at rest, untouched, for 2 s, after a second to settle
	timer.Simple (1, function ()
		for _, target in ipairs (targets) do Watch (target.ent, "rest, untouched", 2, false) end
	end)
	-- 2: at rest, struck by a drum at 1200 u/s
	timer.Simple (4, function ()
		for _, target in ipairs (targets) do
			target.ent:SetPos (target.home)
			Watch (target.ent, "rest, struck at 1200", 1.5, false)
			Launch (target.ent, 1200)
		end
	end)
	-- 3: walking along y at WALK_SPEED, untouched, then 4: struck halfway (the NextBots only)
	timer.Simple (7, function ()
		for _, target in ipairs (targets) do
			if target.class ~= "npc_citizen" then
				target.ent:SetPos (target.home)
				target.ent.walkTo = target.home + Vector (0, 800, 0)
				Watch (target.ent, "walking, untouched", 2, true)
			end
		end
	end)
	timer.Simple (9.5, function ()
		for _, target in ipairs (targets) do
			if target.class ~= "npc_citizen" then
				Watch (target.ent, "walking, struck at 1200", 1.5, true)
				-- lead it by how far it walks while the drum crosses 100 units
				Launch (target.ent, 1200, Vector (0, WALK_SPEED * 100 / 1200, 0))
			end
		end
	end)
	timer.Simple (12, function ()
		for _, target in ipairs (targets) do target.ent.walkTo = nil end
		file.Write ("ggshove.json", util.TableToJSON (REPORT, true))
		print ("[gg_shove_probe] done: data/ggshove.json")
	end)
end

concommand.Add ("gg_shove_probe", function (ply)
	if IsValid (ply) then return end
	Run ()
end)
