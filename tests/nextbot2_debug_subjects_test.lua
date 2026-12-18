-- What the nb2_debug layer shows of a bot, through one port (nextbot2.debug.subjects): a bot of
-- its own (base_nextbot2, a NextBotPlayer) answers from its entity, and a host offers the bots
-- it runs that the engine knows only as players (the hook NextBot2DebugBots).
local T = dofile ("tests/harness.lua")
local Subjects = nextbot2.debug.subjects

-- The engine's vision handle, a userdata (newproxy stands in for one under plain LuaJIT).
local function VisionHandle () return newproxy () end

local function Bot ()
	local ent = { vision = VisionHandle (), Vision = { fieldOfView = 90 }, state = { net = { looking = true } } }
	function ent:DebugStack () return "base_nextbot2", { { depth = 0, name = "Idle" } } end
	function ent:DebugWatch (log) self.watched = log end
	return ent
end

local function Offered ()
	local subject = { vision = {} }
	function subject:Stack () return "player", {} end
	function subject:Watch () end
	function subject:PathWatch () end
	function subject:Vision () return self.vision end
	function subject:GetVisionParameters () return nil end
	function subject:Look () return nil end
	return subject
end

T.test ("a bot of its own answers the port from its entity", function ()
	local ent = Bot ()
	local subject = Subjects.SUBJECT:Check (Subjects.Of (ent))
	local name, frames = subject:Stack ()
	T.eq (name,            "base_nextbot2")
	T.eq (frames [1].name, "Idle")
	local log, watch = {}, {}
	subject:Watch (log)
	T.eq (ent.watched, log, "its behaviour watched")
	subject:PathWatch (watch)
	T.eq (ent.DebugPathWatch, watch, "its searches watched as base_nextbot2 reads it")
	T.eq (subject:Vision (), ent.vision)
	T.eq (subject:GetVisionParameters (), ent.Vision, "the keys its vision is made with")
	T.eq (subject:Look ().looking,        true,       "its networked look")
end)

T.test ("a bot with no vision, vision parameters or look answers nil for each", function ()
	local ent = Bot ()
	ent.vision, ent.Vision, ent.state = nil, nil, nil
	local subject = Subjects.Of (ent)
	T.eq (subject:Vision (),              nil)
	T.eq (subject:GetVisionParameters (), nil)
	T.eq (subject:Look (),                nil)
end)

T.test ("the bots shown are its own and those a host offers, a host's for one both name", function ()
	local own, player = Bot (), {}
	local offered = Offered ()
	local all = Subjects.Collect ({ own, player }, { [player] = offered })
	T.eq (all [own]:Stack (), "base_nextbot2")
	T.eq (all [player], offered, "the host's subject for its bot player")
end)

T.test ("a host's subject lacking a method is refused where it is offered", function ()
	local broken = Offered ()
	broken.Look = nil
	local ok, why = pcall (Subjects.Collect, {}, { [{}] = broken })
	T.eq (ok, false)
	T.eq (tostring (why):find ("Look", 1, true) ~= nil, true, "names what it lacks: " .. tostring (why))
end)

T.test ("the port names GetVisionParameters, the keys a bot's vision is made with, and no Sight", function ()
	local methods = {}
	for _, name in ipairs (Subjects.SUBJECT:Methods ()) do methods [name] = true end
	T.eq (methods.GetVisionParameters, true)
	T.eq (methods.Vision, true, "the handle stays apart")
	T.eq (methods.Sight, nil)
end)

T.test ("a host's subject lacking GetVisionParameters is refused naming it", function ()
	local broken = Offered ()
	broken.GetVisionParameters = nil
	broken.Sight = function () return nil end
	local ok, why = pcall (Subjects.Collect, {}, { [{}] = broken })
	T.eq (ok, false)
	T.eq (tostring (why):find ("GetVisionParameters", 1, true) ~= nil, true, "names what it lacks: " .. tostring (why))
end)

T.test ("a bot's own subject is made once", function ()
	local own = Bot ()
	T.eq (Subjects.Collect ({ own }, {}) [own], Subjects.Collect ({ own }, {}) [own])
end)

T.test ("the cone is drawn by GetVisionCone from a subject's parameters, else the native vision's, and Sight is gone", function ()
	local Model = nextbot2.debug.model
	T.eq (Model.Sight, nil)
	local fov, notice = Model.GetVisionCone ({ fieldOfView = 90 })
	T.eq (fov,    90)
	T.eq (notice, Model.NOTICE_NEAR)
	fov, notice = Model.GetVisionCone (nil)
	T.eq (fov,    Model.FIELD_OF_VIEW)
	T.eq (notice, Model.NOTICE_NEAR)
end)

T.finish ()
