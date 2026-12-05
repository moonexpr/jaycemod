-- nextbot2.locomotion.flight: a physics flyer's locomotion, as nextbot2.components' interface,
-- whole in the binary (nextbot2.engine.AdoptFlight's CLuaNextBotFlight, which the native tests
-- hold: its maths, routes and push). This holds what the Lua puts together over it: what it hands
-- the binary as it is made, the physics box it gives the bot, its routes read once a map and hull,
-- its tick, and its intention's ways to move as orders to the binary. The engine is a fake that
-- keeps what it was asked; the module is loaded afresh over it, in an environment of GMod's fakes.
local T = dofile ("tests/harness.lua")
local Components = nextbot2.components
local Pursuit = nextbot2.extensions.pursuit

local FLIGHT = "nextbot2/locomotion/flight.lua"
local HULL_TINY_CENTERED = 6

local function Vec (x, y, z) return { x = x, y = y, z = z } end

-- The binary's CLuaNextBotFlight as AdoptFlight hands it back: what it was asked, in order.
local function FakeHandle ()
	local handle = { calls = {} }
	local function Keep (name)
		handle [name] = function (self, ...) self.calls [#self.calls + 1] = { name, ... } end
	end
	for _, name in ipairs ({ "FlyTo", "Hover", "Replan", "SetRoutes", "Update" }) do Keep (name) end
	-- the last call of name, or nil
	function handle:Last (name)
		for i = #self.calls, 1, -1 do
			if self.calls [i] [1] == name then return self.calls [i] end
		end
	end
	return handle
end

-- nextbot2.engine as the flyer reads it: what AdoptFlight and NodeRoutes were asked.
local function FakeEngine ()
	local engine = { adopted = {}, routes = {}, handle = FakeHandle () }
	function engine.AdoptFlight (bot, config)
		engine.adopted [#engine.adopted + 1] = { bot = bot, config = config }
		return engine.handle
	end
	function engine.NodeRoutes (graph, medium, hull)
		local routes = { graph = graph, medium = medium, hull = hull }
		engine.routes [#engine.routes + 1] = routes
		return routes
	end
	return engine
end

-- The module loaded afresh over engine (nil: no binary), its GMod in world: the map, its files
-- (path -> data), what was read, the time, the physics environment's gravity.
local function LoadFlight (engine, world)
	world.read = {}
	local loaded
	local env = setmetatable (
		{
			nextbot2             = setmetatable ({ engine = engine }, { __index = nextbot2 }),
			module               = function () loaded = {} setfenv (2, loaded) end,
			CurTime              = function () return world.now end,
			FrameTime            = function () return 0.015 end,
			IsValid              = function (x) return x ~= nil end,
			MOVETYPE_VPHYSICS    = 6,
			SOLID_BBOX           = 2,
			FSOLID_NOT_STANDABLE = 16,
			game                 = { GetMap = function () return world.map end },
			physenv              = { GetGravity = function () return Vec (0, 0, -world.gravity) end },
			nodegraph            = { Decode = function (data) return { decoded = data } end },
			file                 =
			{
				Read = function (path)
					world.read [#world.read + 1] = path
					return world.files [path]
				end
			}
		},
		{ __index = _G }
	)
	setfenv (assert (loadfile (T.File (FLIGHT))), env) ()
	return loaded
end

local function World ()
	return { map = "gm_test", files = { ["maps/graphs/gm_test.ain"] = "ain" }, now = 12, gravity = 450 }
end

-- A bot as its locomotion is made over it: what it was set to, its physics object (nil: none);
-- where it is, the test's to set.
local function FakeBot ()
	local bot = { phys = { woken = 0 }, pos = Vec (10, 20, 30) }
	function bot.phys:Wake () self.woken = self.woken + 1 end
	function bot:PhysicsInitBox (mins, maxs) self.box = { mins, maxs } end
	function bot:SetMoveType (t) self.movetype = t end
	function bot:SetSolid (s) self.solid = s end
	function bot:AddSolidFlags (f) self.flags = f end
	function bot:GetPhysicsObject () return self.phys end
	function bot:GetPos () return self.pos end
	function bot:GetAngles () return { p = 0, y = 90, r = 0 } end
	return bot
end

local function Config ()
	local drawn = 0
	return
	{
		speed   = 250,
		hover   = 72,
		mins    = Vec (-6, -6, -4),
		maxs    = Vec (6, 6, 4),
		hull    = HULL_TINY_CENTERED,
		random  = function () drawn = drawn + 1 return drawn / 10 end,
		look    = function (bot) return bot.looking end,
		alarmed = function (bot) return bot.alarmed == true end
	}
end

-- A flyer made over a fake bot and engine.
local function Flyer ()
	local engine, world, bot = FakeEngine (), World (), FakeBot ()
	local Flight = LoadFlight (engine, world)
	return Flight.New (bot, Config ()), bot, engine.handle, engine, world
end

-- Something standing or moving, as a goal or a chased target.
local function Thing (pos, velocity)
	local thing = { pos = pos, velocity = velocity or Vec (0, 0, 0) }
	function thing:GetPos () return self.pos end
	function thing:GetVelocity () return self.velocity end
	return thing
end

T.test ("with no binary, a flyer is refused, saying why", function ()
	local Flight = LoadFlight (nil, World ())
	local ok, why = pcall (Flight.New, FakeBot (), Config ())
	T.eq (ok, false)
	T.eq (tostring (why):find ("nextbot2.engine is not loaded", 1, true) ~= nil, true, tostring (why))
end)

T.test ("a binary that cannot adopt its locomotion refuses it, saying why", function ()
	local engine = FakeEngine ()
	function engine.AdoptFlight () error ("CLuaLocomotion is not in server.dll") end
	local ok, why = pcall (LoadFlight (engine, World ()).New, FakeBot (), Config ())
	T.eq (ok, false)
	T.eq (tostring (why):find ("CLuaLocomotion is not in server.dll", 1, true) ~= nil, true, tostring (why))
end)

T.test ("made, it hands the binary its measures, where it is and the time, and its bob's draws", function ()
	local loco, bot, _, engine = Flyer ()
	T.eq (#engine.adopted, 1, "its ground locomotion adopted once")
	T.eq (engine.adopted [1].bot, bot)
	local config = engine.adopted [1].config
	T.eq (config.speed,  250)
	T.eq (config.hover,  72)
	T.eq (config.maxs.z, 4)
	T.eq (#config.draws, 4, "four draws for its bob")
	T.eq (config.draws [4], 0.4)
	T.eq (config.at,        bot.pos)
	T.eq (config.yaw,       90)
	T.eq (config.now,       12)
	T.eq (loco.operator,    bot)
	T.eq (config.force, nil, "no motor given: the base flyer's")
	T.eq (config.turn, nil)
end)

T.test ("it hands the binary the physics environment's gravity, downward, as it is when made", function ()
	local engine, world, bot = FakeEngine (), World (), FakeBot ()
	local Flight = LoadFlight (engine, world)
	Flight.New (bot, Config ())
	world.gravity = 800
	Flight.New (bot, Config ())
	T.eq (engine.adopted [1].config.gravity, 450, "what its braking reckons its push against")
	T.eq (engine.adopted [2].config.gravity, 800, "a life made after it changed")
end)

T.test ("its motor's limits, when given, are handed the binary", function ()
	local engine, world, bot = FakeEngine (), World (), FakeBot ()
	local config = Config ()
	config.force, config.turn = 500, { calm = 350, inspecting = 500, alarmed = 800 }
	LoadFlight (engine, world).New (bot, config)
	local handed = engine.adopted [1].config
	T.eq (handed.force,        500)
	T.eq (handed.turn.alarmed, 800)
end)

T.test ("made, it gives the bot a physics box, woken, that nothing stands on", function ()
	local _, bot = Flyer ()
	T.eq (bot.box [2].z, 4)
	T.eq (bot.movetype, 6,  "MOVETYPE_VPHYSICS")
	T.eq (bot.solid,    2,  "SOLID_BBOX")
	T.eq (bot.flags,    16, "FSOLID_NOT_STANDABLE")
	T.eq (bot.phys.woken, 1)
end)

T.test ("a box with no physics object refuses it", function ()
	local Flight = LoadFlight (FakeEngine (), World ())
	local bot = FakeBot ()
	bot.phys = nil
	T.eq (pcall (Flight.New, bot, Config ()), false)
end)

T.test ("it answers nextbot2.components' locomotion whole, and climbs nothing", function ()
	local loco = Flyer ()
	T.eq (Components.Conforms (Components.LOCOMOTION, loco), true)
	T.eq (loco:CanClimb (),                                  false)
	T.eq (pcall (loco.Begin, loco, {}), false, "a climb begun on it is its caller's mistake")
	T.eq (loco:Path (),                 nil,   "it has no nav path to give")
	T.eq (loco:PlanFollow (Vec (0, 0, 0), 20, 0), nil)
end)

T.test ("its routes are the map's air routes for its hull, read once a map and hull", function ()
	local _, _, handle, engine, world = Flyer ()
	T.eq (#engine.routes,           1)
	T.eq (engine.routes [1].medium, "air")
	T.eq (engine.routes [1].hull,   HULL_TINY_CENTERED)
	T.eq (engine.routes [1].graph.decoded, "ain",             "the map's nodegraph, decoded")
	T.eq (handle:Last ("SetRoutes") [2],   engine.routes [1], "handed to the binary")
	local Flight = LoadFlight (engine, world)
	T.eq (Flight.Routes (HULL_TINY_CENTERED), Flight.Routes (HULL_TINY_CENTERED), "kept")
	T.eq (#world.read,                        1,                                  "read once")
	Flight.Routes (1)
	T.eq (#world.read, 2, "another hull reads again")
	world.map, world.files ["maps/graphs/gm_other.ain"] = "gm_other", "other"
	T.eq (Flight.Routes (HULL_TINY_CENTERED).graph.decoded, "other", "another map, its own")
end)

T.test ("a map with no nodegraph has no routes: it flies straight", function ()
	local engine, world = FakeEngine (), World ()
	world.files = {}
	local Flight = LoadFlight (engine, world)
	Flight.New (FakeBot (), Config ())
	T.eq (#engine.routes, 0)
	local set = engine.handle:Last ("SetRoutes")
	T.eq (set ~= nil and set [2], nil, "the binary told it has none")
	Flight.Routes (HULL_TINY_CENTERED)
	T.eq (#world.read, 1, "none is kept too")
end)

T.test ("a tick hands the binary its physics object, the time, where it looks and whether alarmed", function ()
	local loco, bot, handle = Flyer ()
	bot.looking, bot.alarmed = Vec (1, 2, 3), true
	loco:Update (20)
	local update = handle:Last ("Update")
	T.eq (update [2], bot.phys)
	T.eq (update [3], 20)
	T.eq (update [4], 0.015, "the frame's time")
	T.eq (update [5], bot.looking)
	T.eq (update [6], true)
	bot.phys = nil
	local before = #handle.calls
	loco:Update (21)
	T.eq (#handle.calls, before, "no physics object, no flight that tick")
end)

T.test ("its orders: fly to a point, or hold where it is", function ()
	local loco, bot, handle = Flyer ()
	loco:Cmd_FlyTo (Vec (300, 0, 10))
	T.eq (handle:Last ("FlyTo") [2].x, 300)
	bot.pos = Vec (120, 0, 80)
	loco:Cmd_Hover ()
	T.eq (handle:Last ("Hover") [2].x, 120, "held where it is when told")
end)

T.test ("followed, it flies to its goal, and has reached it once over it within the tolerance", function ()
	local loco, bot, handle = Flyer ()
	bot.pos = Vec (0, 0, 72)
	T.eq (loco:Follow (Vec (300, 0, 0), nil, 0), "moving")
	T.eq (handle:Last ("FlyTo") [2].x, 300, "ordered there")
	bot.pos = Vec (300, Pursuit.Mode ("follow").tolerance, 72)
	T.eq (loco:Follow (Vec (300, 0, 0), nil, 0),         "reached", "over it, however high it hovers")
	T.eq (loco:Follow (Vec (300, 0, 0), 4, 0),           "moving",  "a tolerance given is the one kept")
	T.eq (loco:Follow (Thing (Vec (300, 0, 0)), nil, 0), "reached", "an entity, where it stands")
end)

T.test ("precisely, within a few units of its goal", function ()
	local loco, bot = Flyer ()
	bot.pos = Vec (300, 10, 72)
	T.eq (loco:Precise (Vec (300, 0, 0), 0), "moving")
	bot.pos = Vec (300, Pursuit.Mode ("precise").tolerance, 72)
	T.eq (loco:Precise (Vec (300, 0, 0), 0), "reached")
end)

-- TF2's ChasePath (PredictSubjectPosition): led by the time it takes to get there at its top speed,
-- at most LEAD_MAX, along the ground.
T.test ("chasing, it flies to where its target is going, and has it once over the target itself", function ()
	local loco, bot, handle = Flyer ()
	bot.pos = Vec (0, 0, 72)
	local target = Thing (Vec (100, 0, 0), Vec (100, 0, 0))
	T.eq (loco:Chase (target, 0), "moving")
	local lead = math.min (math.sqrt (100 * 100 + 72 * 72) / 250, Pursuit.LEAD_MAX)
	T.near (handle:Last ("FlyTo") [2].x, 100 + 100 * lead, 1e-4, "led by its time to get there")
	target.pos = Vec (1000, 0, 0)
	loco:Chase (target, 0)
	T.near (handle:Last ("FlyTo") [2].x, 1000 + 100 * Pursuit.LEAD_MAX, 1e-4, "far off, led LEAD_MAX at most")
	bot.pos = Vec (1000 + Pursuit.Mode ("chase").tolerance, 0, 72)
	T.eq (loco:Chase (target, 0), "reached", "over the target, not its lead")
end)

T.test ("repathed, its course over the air nodes is planned again", function ()
	local loco, _, handle = Flyer ()
	loco:Repath ()
	T.eq (handle:Last ("Replan") ~= nil, true)
end)

T.finish ()
