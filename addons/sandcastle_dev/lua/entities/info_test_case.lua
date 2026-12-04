-- info_test_case: one scenario a map lays out for a bot to be tested on, the dev workbench's
-- test kit. Start spawns its bot at its info_test_playerstart (`start`) and drives it along its
-- info_test_waypoint chain (`waypoint`, then each one's `next`); while it runs, each waypoint its
-- bot comes within reach of, in order, fires that waypoint's OnReached and is noted. The map's
-- triggers judge it, their activator its bot (another's touch is not its): Objective notes one
-- met, Pass passes it, Fail fails it; past `timeout` seconds (default 60) it fails. Each result
-- is reported (data/sandcastle_dev/test_cases/<name>.json) and kept for Result(). Players are
-- shown each step at the centre of the screen, with a sound as it starts and ends.
--   Inputs   Start, Objective (a name), Pass, Fail (a reason)
--   Outputs  OnStart, OnPass, OnFail, OnTimeout
ENT.Type = "point"
ENT.Base = "base_point"

local DEFAULT_TIMEOUT = 60
-- how often a running case looks at its bot
local THINK = 0.1
-- what each cue plays to every player
local SOUNDS = { start = "buttons/blip1.wav", pass = "buttons/bell1.wav", fail = "buttons/button10.wav" }

-- What it does in the world, apart from its rules: a test replaces them.
ENT.Ports =
{
	Spawn = function (class, pos, angles)
		local bot = ents.Create (class)
		if not IsValid (bot) then return bot end
		bot:SetPos (pos)
		bot:SetAngles (angles)
		bot:Spawn ()
		return bot
	end,
	-- the case walker walks the points it is given (nb2_case_walker's WalkPoints)
	Drive = function (bot, points) if bot.WalkPoints then bot:WalkPoints (points) end end,
	Report = function (name, result)
		file.CreateDir ("sandcastle_dev/test_cases")
		file.Write ("sandcastle_dev/test_cases/" .. name .. ".json", util.TableToJSON (result, true))
	end,
	-- text at the centre of every player's screen, and the cue's sound (start, pass, fail) if any
	Announce = function (text, cue)
		PrintMessage (HUD_PRINTCENTER, text)
		if cue then BroadcastLua (string.format ("surface.PlaySound (%q)", SOUNDS [cue])) end
	end
}

local function ParseText (value) return value ~= "" and value or nil end
local function ParseNumber (value) return tonumber (value) end

-- Its keyvalues by their lower-case names (a map's are case-free), each with its parser.
local KEYVALUES =
{
	title    = ParseText,
	start    = ParseText,
	waypoint = ParseText,
	timeout  = ParseNumber
}

-- Its outputs by their lower-case names, each to the name it is fired by.
local OUTPUTS = { onstart = "OnStart", onpass = "OnPass", onfail = "OnFail", ontimeout = "OnTimeout" }

function ENT:KeyValue (key, value)
	key = string.lower (key)
	-- GMod sets a map's keyvalues before Initialize
	self.keyvalues = self.keyvalues or {}
	if KEYVALUES [key] then
		self.keyvalues [key] = KEYVALUES [key] (value)
	elseif OUTPUTS [key] then
		self:StoreOutput (OUTPUTS [key], value)
	end
end

function ENT:Initialize ()
	self.keyvalues = self.keyvalues or {}
	self.result = { status = "idle", objectives = {} }
end

local function Named (name) return name and ents.FindByName (name) [1] or nil end

-- Its route: the waypoints from `waypoint` along each `next`; or nil and which name is missing.
function ENT:Route ()
	local route, seen, name = {}, {}, self.keyvalues.waypoint
	while name and name ~= "" and not seen [name] do
		seen [name] = true
		local waypoint = Named (name)
		if not IsValid (waypoint) then return nil, name end
		route [#route + 1] = waypoint
		name = waypoint:Next ()
	end
	return route
end

-- What players are shown of it: its title, else its name, then what happened.
function ENT:Announce (text, cue)
	local title = self.keyvalues.title or self:GetName ()
	self.Ports.Announce (title .. ": " .. text, cue)
end

function ENT:Settle (status, reason, output)
	if self.result.status ~= "running" then return end
	self.result.status = status
	self.result.reason = reason
	self.result.elapsed = CurTime () - self.startedAt
	if output then self:TriggerOutput (output, self.bot, reason) end
	self:TriggerOutput (status == "passed" and "OnPass" or "OnFail", self.bot, reason)
	self.Ports.Report (self:GetName (), self:Result ())
	if status == "passed" then
		self:Announce (string.format ("PASSED in %.1f s", self.result.elapsed), "pass")
	else
		self:Announce ("FAILED" .. (reason and " (" .. reason .. ")" or ""), "fail")
	end
end

-- Start: spawns its bot and drives it along its route, a run under way ended first.
function ENT:InputStart ()
	if IsValid (self.bot) then self.bot:Remove () end
	self.bot = nil
	self.result = { status = "running", objectives = {}, title = self.keyvalues.title }
	self.startedAt = CurTime ()
	self:Announce ("started", "start")
	local start = Named (self.keyvalues.start)
	if not IsValid (start) then return self:Settle ("failed", "no info_test_playerstart '" .. tostring (self.keyvalues.start) .. "'") end
	local route, missing = self:Route ()
	if not route then return self:Settle ("failed", "no info_test_waypoint '" .. missing .. "'") end
	self.route, self.next = route, 1
	local class = start:BotClass ()
	self.bot = self.Ports.Spawn (class, start:GetPos (), start:GetAngles ())
	if not IsValid (self.bot) then return self:Settle ("failed", "the server makes no '" .. class .. "'") end
	local points = {}
	for i, waypoint in ipairs (route) do points [i] = waypoint:GetPos () end
	self.Ports.Drive (self.bot, points)
	self:TriggerOutput ("OnStart", self.bot, "")
end

-- Whether ent is its bot: what the map's triggers judge it by.
function ENT:IsMine (ent) return ent ~= nil and ent == self.bot end

function ENT:Think ()
	if self.result.status == "running" then
		if CurTime () - self.startedAt >= (self.keyvalues.timeout or DEFAULT_TIMEOUT) then
			self:Settle ("failed", "timeout", "OnTimeout")
		elseif IsValid (self.bot) then
			local waypoint = self.route [self.next]
			if waypoint then
				local at, there = self.bot:GetPos (), waypoint:GetPos ()
				local dx, dy, dz = at.x - there.x, at.y - there.y, at.z - there.z
				local reach = waypoint:Tolerance ()
				if dx * dx + dy * dy + dz * dz <= reach * reach then
					waypoint:Reached (self.bot)
					self:Note ("waypoint " .. waypoint:GetName ())
					self:Announce (string.format ("waypoint %s (%d/%d)", waypoint:GetName (), self.next, #self.route))
					self.next = self.next + 1
				end
			end
		end
	end
	self:NextThink (CurTime () + THINK)
	return true
end

function ENT:Note (name)
	local objectives = self.result.objectives
	objectives [#objectives + 1] = { name = name, at = CurTime () - (self.startedAt or CurTime ()) }
end

-- Objective: one met, noted, when its bot is the activator.
function ENT:InputObjective (value, activator)
	if self.result.status == "running" and self:IsMine (activator) then
		self:Note (value)
		self:Announce (value)
	end
end

-- Pass and Fail (a reason): its bot judged by the map's triggers.
function ENT:InputPass (value, activator)
	if self:IsMine (activator) then self:Settle ("passed") end
end

function ENT:InputFail (value, activator)
	if self:IsMine (activator) then self:Settle ("failed", value ~= "" and value or nil) end
end

-- Its inputs by their lower-case names (a map's I/O is case-free).
local INPUTS =
{
	start     = ENT.InputStart,
	objective = ENT.InputObjective,
	pass      = ENT.InputPass,
	fail      = ENT.InputFail
}

function ENT:AcceptInput (name, activator, caller, value)
	local input = INPUTS [string.lower (name)]
	if not input then return false end
	input (self, value, activator, caller)
	return true
end

-- How it went, as data: status (idle, running, passed, failed), reason, elapsed, objectives
-- ({ name, at } in order), title.
function ENT:Result () return self.result end
