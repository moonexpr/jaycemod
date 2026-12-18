-- How often a base_nextbot2 looks is its vision's to decide, in Rust (pacing = "set"): its class
-- sets the urgency it looks with (vision:SetUrgency, its ShouldWorry and its battery) once a
-- think, never asked during a look, and each look's cost comes back among its vision's events
-- (OnLooked), which its battery spends on (vision/sv_vision.lua).
local T = dofile ("tests/harness.lua")

-- The engine's vision is a userdata: under plain LuaJIT, a newproxy whose fields are a fake's.
local function Handle (fake)
	local handle = newproxy (true)
	local meta = getmetatable (handle)
	meta.__index, meta.__newindex = fake, fake
	return handle
end

-- A vision keeping the urgency it was set and handing back the events given it.
local function Vision (events)
	local vision = { urgency = nil, events = events or {} }
	function vision:SetUrgency (urgency) self.urgency = urgency end
	function vision:Events () return self.events end
	return Handle (vision)
end

-- The convar change callbacks sv_vision.lua adds, by convar; and nextbot2_vision_pvs's value as
-- it loads.
local changed, pvs = {}, true

-- vision/sv_vision.lua loaded over its own ENT; Parts is what it returns, its plumbing.
local Parts
local function Load ()
	local ENT = {}
	local cvars = { AddChangeCallback = function (name, fn) changed [name] = fn end }
	local convar = { GetBool = function () return pvs end }
	local env = setmetatable (
		{ ENT = ENT, CreateConVar = function () return convar end, FCVAR_ARCHIVE = 128, cvars = cvars },
		{ __index = _G })
	Parts = setfenv (assert (loadfile ("addons/nextsoldier/lua/entities/base_nextbot2/vision/sv_vision.lua")), env) ()
	return ENT
end

-- A bot whose hurry, stress and adherence are given, its battery spent as told.
local function Bot (ENT, fields)
	local bot = setmetatable (
		{
			vision = Vision (fields.events),
			spent = {},
			BatteryDefaults = { ScanCurve = fields.curve or 1 },
			state = { attention = {} }
		}, { __index = ENT })
	function bot:ShouldWorry () return fields.hurry or 0, fields.stress or 0, fields.adherence or 1 end
	function bot:IsExhausted () return fields.exhausted == true end
	function bot:SpendBattery (kind, amount) self.spent [#self.spent + 1] = { kind, amount } end
	return bot
end

T.test ("its urgency is set from its scan factors and its battery", function ()
	local ENT = Load ()
	local bot = Bot (ENT, { hurry = 1, stress = 0.5, adherence = 0.25, exhausted = true })
	Parts.Pace (bot, 10)
	local urgency = bot.vision.urgency
	T.eq (urgency and urgency.hurry,     1,    "its hurry")
	T.eq (urgency and urgency.stress,    0.5,  "its mode's stress")
	T.eq (urgency and urgency.adherence, 0.25, "its adherence")
	T.eq (urgency and urgency.exhausted, true, "its battery spent")
end)

T.test ("each look its vision took costs its battery, by how quick it was", function ()
	local ENT = Load ()
	local bot = Bot (ENT, { curve = 2, events = { { kind = "OnLooked", interval = 0.2, quickness = 0.5 } } })
	Parts.Drain (bot)
	T.eq (#bot.spent,        1,          "one look, one cost")
	T.eq (bot.spent [1] [1], "ScanCost", "a scan's")
	T.eq (bot.spent [1] [2], 0.25,       "its quickness by its curve")
end)

T.test ("its vision is made to be paced by what it is set", function ()
	local ENT = Load ()
	local made
	local engine, host = nextbot2.engine, nextbot2.host.current
	nextbot2.engine = { SetupVision = function (_, given) made = given return Vision () end }
	nextbot2.host.current = { Marksmanship = function () return { track = { alpha = 1 } } end }
	local bot = Bot (ENT, {})
	bot.NextBotDefaults = {}
	local ok, err = pcall (Parts.Setup, bot)
	nextbot2.engine, nextbot2.host.current = engine, host
	T.eq (ok and "made" or err, "made",      "made")
	T.eq (made.hostility,       "relations", "hostile by its relations")
	T.eq (made.pacing,          nil,         "paced as it is set, always: no mode to say")
	T.eq (made.threats,         nil,         "its threats ranked in Rust, always")
	T.eq (made.opinion,         nil,         "no opinion: the vision never calls into Lua")
end)

T.test ("nextbot2_vision_pvs is told to the binary as it loads and as it changes; with no binary, nothing", function ()
	local engine, told = nextbot2.engine, {}
	nextbot2.engine = { SetCullByPVS = function (cull) told [#told + 1] = cull end }
	pvs = false
	Load ()
	pvs = true
	changed.nextbot2_vision_pvs ("nextbot2_vision_pvs", "0", "1")
	changed.nextbot2_vision_pvs ("nextbot2_vision_pvs", "1", "0")
	nextbot2.engine = nil
	local ok = pcall (changed.nextbot2_vision_pvs, "nextbot2_vision_pvs", "0", "1")
	nextbot2.engine = engine
	T.eq (#told,    3,     "told as it loaded and at each change")
	T.eq (told [1], false, "as it loads: the convar's 0")
	T.eq (told [2], true,  "changed to 1: cull")
	T.eq (told [3], false, "changed to 0: trace for all")
	T.eq (ok,       true,  "no binary: no vision to tell")
end)

T.test ("the threat its orders keep to is pinned once a think; none, and it is let go", function ()
	local ENT = Load ()
	local bot = Bot (ENT, {})
	local pinned = "unset"
	function bot.vision:Pin (ent) pinned = ent end
	local target = setmetatable ({}, { __index = { IsValid = function () return true end } })
	local engine = nextbot2.engine
	local answer = target
	nextbot2.engine = { Query = function (_, name) return name == "ThreatToKeep" and answer or nil end }
	local saved = { isentity = isentity, IsValid = IsValid }
	isentity, IsValid = function (v) return v == target end, function (v) return v == target end
	Parts.Pin (bot)
	local kept = pinned
	answer = 0 -- ANSWER_UNDEFINED
	Parts.Pin (bot)
	nextbot2.engine, isentity, IsValid = engine, saved.isentity, saved.IsValid
	T.eq (kept,   target, "its orders' threat")
	T.eq (pinned, nil,    "none: let go")
end)

T.finish ()
