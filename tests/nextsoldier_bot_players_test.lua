local T = dofile ("tests/harness.lua")
-- The walker's seam (nextsoldier.locomotion.path_walker), recording the model each spec's
-- pricer and twin were made of in place of the binary's handle.
nextsoldier.locomotion.path_walker.New = function (model) return { model = model }, { model = model } end

-- The bot player's soldier (sv_next_soldiers.lua) over fakes of the player and the
-- engine: what it sweeps with and what it prices its routes by.
local Vec
local Methods = {}
function Methods:Distance (other) return math.geometry.Distance (self, other) end
local Meta =
{
	__index = Methods,
	__add = function (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end,
	__sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end
}
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Meta) end

-- swept: its last hull trace; planned: the spec of its last search (nil: none searched); ready:
-- whether the mesh snapshot is.
local swept, planned, ready
-- The engine's search as NextBot2 answers it (Path.ComputeBudgeted, a fake): how many it made, the
-- points it lays on the path, whether it found the goal, and whether the tick's budget refuses it.
local search = { count = 0, points = { Vec (0, 0, 0), Vec (100, 0, 0) }, found = nil, refused = false }
-- warm: whether its body is measured over the whole mesh
local warm = true
local clearance = { IsWarm = function () return warm end }
local rooms, uncrossable = { [5] = 2 }, { [1] = { [2] = true } }
-- what the annotations binding the bot price its path by, and who was briefed
local priced, briefed = { closed = { [9] = true }, factors = {} }, nil
local refreshed = 0
local function FakePath (kind)
	local path = { kind = kind, points = nil }
	function path:IsValid () return self.points ~= nil end
	function path:GetCurrentGoal () return self.points and { pos = self.points [2] } or nil end
	function path:GetAllSegments ()
		local segments = {}
		for i, pos in ipairs (self.points or {}) do segments [i] = { pos = pos } end
		return segments
	end
	return path
end
local function ValidPlayer ()
	local ply = {}
	function ply:GetPos () return Vec (0, 0, 0) end
	function ply:Team () return 3 end
	function ply:EntIndex () return 7 end
	function ply:GetHull () return Vec (-24, -24, 0), Vec (24, 24, 82) end
	function ply:GetHullDuck () return Vec (-24, -24, 0), Vec (24, 24, 62) end
	function ply:GetRunSpeed () return 300 end
	function ply:Alive () return false end
	function ply:GetClass () return "player" end
	return ply
end
-- what the binary was told: each bot's standing VInput commands (engine.DispatchVInputs) and its body's measures
-- (engine.SetBodyMeasures), in the order they came
local driven, measured = {}, {}
local added
local hooks = {}
-- the timers it made, by name: { seconds, repetitions, run }
local timers = {}
local givenGroup
-- whom its legs' actions are told (group_identity.Give's me)
local legsActor
local inserted, ended = {}, {}
-- what its ctfbot tree was built with (InitialAction's options)
local treeOptions
local environment = setmetatable (
	{
		Vector = Vec,
		IsValid = function (value) return value ~= nil end,
		CurTime = function () return 1 end,
		GetConVar = function () return { GetInt = function () return 0 end } end,
		Path = setmetatable (
			{
				SearchBound = function (distance) return distance * 4 end,
				ComputeBudgeted = function (path, bot, to, spec)
					if search.refused then return nil end
					search.count, search.path, search.bot, search.goal = search.count + 1, path, bot, to
					planned = spec
					path.points = search.points
					return search.found == true
				end
			}, { __call = function (_, kind) return FakePath (kind) end }),
		MASK_PLAYERSOLID = 1,
		util = { TraceHull = function (trace) swept = trace return { Hit = false } end, TraceLine = function () return { Hit = true } end },
		navmesh = { GetNearestNavArea = function () return nil end },
		hook = { Add = function (name, _, run) hooks [name] = run end },
		timer = { Create = function (name, seconds, repetitions, run) timers [name] = { seconds, repetitions, run } end },
		engine = { TickInterval = function () return 0.015 end },
		concommand = { Add = function () end },
		wartactics = { scenarios = {} },
		WS =
		{
			TEAM_RED = 2,
			TEAM_BLUE = 3,
			SetPlayerTeam = function () end,
			require = function (name)
				if name == "includes.flag.soldier" then return { Apply = function () end } end
				return T.require (name)
			end,
			ClipMasks = function () return { brushes = 1 } end,
			NavHullClearance = function () return clearance end
		},
		GAMEMODE = T.FakeGamemode (function ()
			return
			{
				NavMeshReady = function () return ready end,
				RefreshBlockers = function () refreshed = refreshed + 1 end,
				SpawnRooms = function () return rooms end,
				navUncrossable = uncrossable
			}
		end),
		nav_notes = setmetatable (
			{
				Annotator = function ()
					return { BriefPathCost = function (_, bot)
						briefed = bot
						return priced
					end }
				end
			}, { __index = nav_notes }),
		nextbot2 = setmetatable (
			{
				engine =
				{
					CreateBotPlayer = function () return added end,
					Insert = function (ent) inserted [#inserted + 1] = ent end,
					End = function (ent) ended [#ended + 1] = ent end,
					EndGroup = function (ent) ended [#ended + 1] = ent end,
					Stack = function () return { { name = "TacticalMonitor", depth = 1 } } end,
					DispatchVInputs = function (ent, orders) driven [#driven + 1] = { ent = ent, orders = orders } end,
					SetBodyMeasures = function (ent, measures) measured [#measured + 1] = { ent = ent, measures = measures } end
				}
			}, { __index = nextbot2 }),
		nextsoldier = setmetatable (
			{
				-- the soldier's kinds, which gmsv_nextsoldier adds to NextBot2's engine
				engine = { TacticalMonitor = function (config) return config end },
				behavior =
				{
					group_identity =
					{
						Give = function (ent, _, _, me)
							givenGroup, legsActor = ent, me
							return true
						end
					},
					ctfbot =
					{
						Compile = function () return {} end,
						InitialAction = function (_, options)
							treeOptions = options
							return {}
						end
					}
				}
			}, { __index = nextsoldier })
	}, { __index = _G })

setfenv (assert (loadfile (T.ROOT .. "sv_next_soldiers.lua")), environment) ()

-- The orders the binary was last sent.
local function Orders () return driven [#driven].orders end

local function New ()
	added = ValidPlayer ()
	function added:KillSilent () end
	function added:Nick () return "bot" end
	local soldier
	environment.WS.AddNextSoldier (3, "bot")
	soldier = environment.WS.NextSoldierOf (added)
	return soldier
end

local function Route (points, found)
	search.points, search.found = points, found
end

T.test ("no soldier is added where NextSoldier's binary has not added its kinds", function ()
	local kinds = environment.nextsoldier.engine
	for _, unbound in ipairs ({ { refused = "no NextBot2 engine in the registry" }, false }) do
		environment.nextsoldier.engine = unbound or nil
		added = ValidPlayer ()
		T.eq (environment.WS.AddNextSoldier (3, "bot"), nil, "none added")
		T.eq (environment.WS.NextSoldierOf (added),     nil, "nor kept")
	end
	environment.nextsoldier.engine = kinds
end)

T.test ("its walks are swept with its own width, not a narrower box", function ()
	local soldier = New ()
	soldier:WalkClear (Vec (0, 0, 0), Vec (100, 0, 0))
	T.eq (swept.mins.x, -24, "its shoulders, which catch on door frames")
	T.eq (swept.maxs.y, 24,  "its shoulders, the other way")
end)

T.test ("its routes are priced as TF2's bots are, as data NextBot2's search prices natively", function ()
	local TFBot = nextsoldier.locomotion.path_tfbot
	ready, planned = true, nil
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned ~= nil, true, "the route is priced")
	local bot = { entIndex = 7, now = 1, team = 3, route = TFBot.FASTEST_ROUTE, miniBoss = false, roundWon = false }
	local Movement = gameplay.movement
	local limits = { stepHeight = 18, jumpHeight = Movement.CrouchJump (Movement.TF2), deathDropHeight = 300 }
	local priced = TFBot.WalkerModel (limits, bot)
	local model = planned.pricer.model
	for key, value in pairs (priced) do T.eq (model [key], value, "CTFBotPathCost's " .. key) end
	T.eq (model.team,               3,     "its team's spawn rooms are its own")
	T.eq (planned.pricerTwin.model, model, "the same walker's twin, for a price in Lua")
	T.eq (planned.walker,           nil,   "no model in the spec: NextBot2 reads none")
	T.eq (planned.cost,             nil,   "no Lua prices a link")
	T.eq (planned.extra,            nil,   "nor adds to one")
end)

T.test ("its spec carries what its team's searches know, its body's fit and the annotations binding it", function ()
	ready, planned, briefed = true, nil, nil
	local before = refreshed
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned.rooms,       rooms,                               "the spawn rooms")
	T.eq (planned.uncrossable, uncrossable,                         "the links no body crosses")
	T.eq (planned.clearance,   clearance,                           "whether its body fits each area and opening")
	T.eq (planned.annotations, priced,                              "the areas the blockers close to it")
	T.eq (briefed,             soldier.ent,                         "as they bind it")
	T.eq (refreshed,           before + 1,                          "the blockers looked at first")
	T.eq (planned.bound,       environment.Path.SearchBound (5000), "bounded as every NextBot2 search is")
end)

T.test ("the engine searches for the bot player itself, on a follower it keeps", function ()
	ready, planned = true, nil
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (search.bot,       soldier.ent, "no other body stands in for it")
	T.eq (search.path.kind, "Follow",    "a path follower")
	T.eq (search.goal.x,    5000,        "to its goal")
	local first = search.path
	soldier.followedAt = 3
	soldier:Steer (3.1)
	T.eq (search.path, first, "the same follower each search")
end)

T.test ("a search the tick's budget refuses is asked again at its next steer, its route kept", function ()
	ready, planned = true, nil
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	local followed, count = soldier.followPath, search.count
	T.eq (followed ~= nil, true, "a path to follow")
	search.refused = true
	soldier.followedAt = 3
	soldier:Steer (3.1)
	T.eq (soldier.followPath, followed, "the path it has is kept")
	search.refused = false
	soldier:Steer (3.2)
	T.eq (search.count, count + 1, "asked again, not a whole interval later")
end)

T.test ("no route is planned until the mesh is ready", function ()
	ready, planned = false, nil
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned, nil, "a route without its price would walk into what TF2's refuses")
end)

T.test ("the debug layer shows a bot player's engine stack", function ()
	local soldier = New ()
	local found = {}
	hooks.NBDebugNpcs (found)
	local name, frames = found [soldier.ent]:Stack ()
	T.eq (name,            "player",          "its class")
	T.eq (frames [1].name, "TacticalMonitor", "what the engine runs")
end)

T.test ("its orders name the path the engine's follower walks, laid where its body fits", function ()
	ready, planned, driven, measured = true, nil, {}, {}
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	local orders = Orders ()
	T.eq (driven [#driven].ent, soldier.ent, "the bot player's own orders")
	T.eq (orders.path,          search.path, "the path it searched for, the engine's to follow")
	T.eq (orders.target,        nil,         "sent to no point of Lua's")
	T.eq (orders.speed,         300,         "at its run")
	T.eq (orders.now,           1,           "the game's time")
	T.eq (orders.interval,      0.015,       "and a tick's length")
	T.eq (type (orders.pan),    "table",     "how its eyes pan along its way")
	local fit = planned.fit
	T.eq (fit ~= nil,            true, "the path is laid where its body fits")
	T.eq (fit.hullWidth,         48,   "its own hull's width")
	T.eq (fit.standHeight,       82,   "standing")
	T.eq (fit.crouchHeight,      62,   "and crouched")
	T.eq (fit.stepHeight,        18,   "a stair's step")
	T.eq (fit.deathDropHeight,   300,  "the fall it survives")
	T.eq (fit.solidMask,         1,    "what stops a player")
	T.eq (#measured,             1,    "its measures given the binary once")
	T.eq (measured [1].measures, fit,  "the same its path is fitted to")
	soldier.followedAt = 3
	soldier:Look (3.1)
	T.eq (#measured, 1, "not again at its next orders")
end)

T.test ("no path is searched for while its body is measured over the mesh", function ()
	ready, planned, warm = true, nil, false
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned, nil, "what is not measured yet is taken to fit")
	warm = true
	soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned ~= nil, true, "measured, it is")
end)

T.test ("a goal near in a clear line is walked straight at, not along its path", function ()
	ready, planned, driven = true, nil, {}
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (200, 0, 0) }, true)
	local soldier = New ()
	soldier:FollowPath (Vec (200, 0, 0))
	soldier:Look (1)
	local orders = Orders ()
	T.eq (orders.path,     nil, "no path followed")
	T.eq (orders.target.x, 200, "sent to its goal")
end)

T.test ("a path its follower let go of is dropped: nothing is followed until its next plan", function ()
	ready, planned, driven = true, nil, {}
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	T.eq (Orders ().path ~= nil, true, "followed")
	-- the engine's follower invalidates a path at its end and on failing
	search.path.points = nil
	soldier.followedAt = 1.1
	soldier:Look (1.2)
	T.eq (Orders ().path,     nil, "none followed")
	T.eq (Orders ().target,   nil, "and sent nowhere meanwhile")
	T.eq (soldier.followPath, nil, "dropped")
end)

T.test ("not asked to follow for a while, it follows nothing", function ()
	ready, planned, driven = true, nil, {}
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	T.eq (Orders ().path ~= nil, true, "followed")
	soldier:Look (9)
	T.eq (Orders ().path,     nil, "its orders name no path")
	T.eq (soldier.followPath, nil, "and it keeps none")
end)

T.test ("told to stop, it follows nothing at once, before its lapse would", function ()
	ready, planned, driven = true, nil, {}
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	T.eq (Orders ().path ~= nil, true, "followed")
	soldier:StopMoving ()
	T.eq (soldier.goal,       nil, "its goal let go")
	T.eq (soldier.followPath, nil, "and its path")
	soldier:Look (1.1)
	T.eq (Orders ().path,   nil, "its orders name no path, its lapse not yet run")
	T.eq (Orders ().target, nil, "and send it nowhere")
end)

-- A body across its way, 40 ahead of it along +x: what a sweep ahead of it hits.
local function BodyAhead (team)
	local body = {}
	function body:IsPlayer () return true end
	function body:Team () return team end
	local sweep = environment.util.TraceHull
	environment.util.TraceHull = function (trace)
		swept = trace
		if trace.endpos.x > trace.start.x and trace.endpos.x - trace.start.x < 100 then return { Hit = true, Entity = body } end
		return { Hit = false }
	end
	return function () environment.util.TraceHull = sweep end
end

T.test ("an enemy's body across its way is stepped round to its right, then its path taken up again", function ()
	ready, planned, driven = true, nil, {}
	Route ({ Vec (0, 0, 0), Vec (300, 0, 0), Vec (900, 0, 0) })
	local soldier = New ()
	local restore = BodyAhead (2)
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	local orders = Orders ()
	T.eq (orders.path,         nil,  "not along its path, into the body")
	T.eq (orders.target.y < 0, true, "to the right of its way (+x): toward -y")
	T.eq (orders.target.x > 0, true, "and on past it")
	restore ()
	soldier.followedAt = 1.1
	soldier:Look (1.2)
	T.eq (Orders ().target ~= nil, true, "its step aside is finished, not dropped at the next look")
	soldier.followedAt = 3
	soldier:Look (3.1)
	T.eq (Orders ().path ~= nil, true, "then its path again")
	T.eq (Orders ().target,      nil,  "and no point")
end)

T.test ("a teammate across its way is walked through: no step aside", function ()
	ready, planned, driven = true, nil, {}
	Route ({ Vec (0, 0, 0), Vec (300, 0, 0), Vec (900, 0, 0) })
	local soldier = New ()
	local restore = BodyAhead (3)
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	T.eq (Orders ().path ~= nil, true, "its path, as with no one there")
	restore ()
end)

T.test ("no soldier is added where the binary follows no path", function ()
	local engine = environment.nextbot2.engine
	engine.DispatchVInputsPathRefused = "PathFollower::Update is not read"
	added = ValidPlayer ()
	T.eq (environment.WS.AddNextSoldier (3, "bot"), nil, "none added: nothing would walk it")
	engine.DispatchVInputsPathRefused = nil
	local drive = engine.DispatchVInputs
	engine.DispatchVInputs = nil
	T.eq (environment.WS.AddNextSoldier (3, "bot"), nil, "nor where it drives no bot player")
	engine.DispatchVInputs = drive
end)

T.test ("its orders are sent on a timer, to the living", function ()
	ready, planned, driven = true, nil, {}
	local soldier = New ()
	function soldier.ent:Alive () return true end
	local looks = timers.ws_next_soldiers
	T.eq (looks ~= nil,  true, "one timer for them all")
	T.eq (looks [1] > 0, true, "at think intervals, not each tick")
	T.eq (looks [2],     0,    "for as long as the map runs")
	soldier:FollowPath (Vec (5000, 0, 0))
	looks [3] ()
	T.eq (#driven > 0, true, "its orders sent")
	local count = #driven
	function soldier.ent:Alive () return false end
	looks [3] ()
	T.eq (#driven, count, "none to the dead")
end)

-- A command as the engine hands it to StartCommand: the keys its drive made.
local function Command (buttons)
	local cmd = { buttons = buttons, touched = false }
	function cmd:GetButtons () return self.buttons end
	function cmd:SetButtons (set) self.buttons, self.touched = set, true end
	function cmd:ClearButtons () self.buttons, self.touched = 0, true end
	function cmd:ClearMovement () self.touched = true end
	function cmd:SetViewAngles () self.touched = true end
	return cmd
end

T.test ("its keys are its drive's: only a swing of its wrench adds one", function ()
	ready, planned, driven = true, nil, {}
	environment.bit = { bor = function (a, b) return a + b end }
	environment.IN_ATTACK = 1
	local soldier = New ()
	local ply = soldier.ent
	function ply:Alive () return true end
	function ply:EyePos () return Vec (0, 0, 64) end
	local wrench = {}
	function ply:GetWeapon () return wrench end
	function ply:GetActiveWeapon () return wrench end
	local cmd = Command (4)
	hooks.StartCommand (ply, cmd)
	T.eq (cmd.touched, false, "its command is left as its drive made it")
	soldier.tending = { WorldSpaceCenter = function () return Vec (50, 0, 40) end }
	soldier:SwingAt ()
	hooks.StartCommand (ply, cmd)
	T.eq (cmd.buttons, 5, "its attack key beside its drive's keys")
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Look (1)
	T.eq (Orders ().look.x,       50,   "its eyes on the building it swings at")
	T.eq (Orders ().lookPriority, true, "over wherever its way looks")
	local other = Command (4)
	hooks.StartCommand ({}, other)
	T.eq (other.touched, false, "another player's command is none of its")
end)

T.test ("a soldier's head is given its config as it is added", function ()
	local given
	environment.nextbot2.engine.SetupLook = function (_, config) given = config end
	local convar = environment.GetConVar
	environment.GetConVar = function () return { GetFloat = function () return 0.5 end } end
	local soldier = New ()
	T.eq (soldier.head,           true,         "its head is Rust's")
	T.eq (given.interval,         0.015,        "ticked at the server's rate")
	T.eq (given.settle,           0.5,          "the engine's own convars")
	T.eq (given.sources [1].kind, "BodyFacing", "what makes it look")
	environment.nextbot2.engine.SetupLook = nil
	environment.GetConVar = convar
end)

T.test ("the debug layer reads its head's lines, only when it has one", function ()
	local soldier = New ()
	local found = {}
	hooks.NBDebugNpcs (found)
	T.eq (found [soldier.ent].LookLines, nil, "no head, no lines")
	soldier.head, soldier.debug = true, nil
	environment.nextbot2.engine.LookLines = function (_, name, now) return { name .. " " .. now } end
	function soldier.ent:Nick () return "bot" end
	hooks.NBDebugNpcs (found)
	T.eq (found [soldier.ent]:LookLines (7) [1], "bot 7", "its name and the game's time")
end)

T.test ("its route is planned again on a timer, whether or not its goal has moved", function ()
	ready, planned = true, nil
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	local before = search.count
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (search.count - before, 1, "its first")
	soldier.followedAt = 3
	soldier:Steer (1.5)
	T.eq (search.count - before, 1, "not within the least of its interval")
	soldier:Steer (3.1)
	T.eq (search.count - before, 2, "and again, its goal where it was")
end)

T.test ("a straight path the engine found, within one area, is a route however far", function ()
	ready, planned = true, nil
	Route ({ Vec (0, 0, 0), Vec (5000, 0, 0) }, true)
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (soldier.followPath ~= nil, true, "followed")
end)

T.test ("one it did not find is no route", function ()
	ready, planned = true, nil
	Route ({ Vec (0, 0, 0), Vec (5000, 0, 0) }, false)
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (soldier.followPath, nil, "not followed: it runs into whatever lies between")
end)

T.test ("it makes no navigator: nothing of it names one", function ()
	local text = assert (io.open (T.ROOT .. "sv_next_soldiers.lua")):read ("*a")
	for _, name in ipairs ({ "ws_bot_navigator", "BotNavigator", "EngineCost", "Path:Compute" }) do
		T.eq (text:find (name, 1, true), nil, name)
	end
end)

T.test ("nothing of it follows a path in Lua", function ()
	local text = assert (io.open (T.ROOT .. "sv_next_soldiers.lua")):read ("*a")
	for _, name in ipairs ({ "PathDelegate.New", "StandOnRoute", "RoundCorners", "Locomotion", "BotSteering.Lean", "body:Command",
		"SetForwardMove" }) do
			T.eq (text:find (name, 1, true), nil, name)
		end
end)

T.test ("each life it is given its trees afresh, its orders and its group's beside them", function ()
	givenGroup, inserted, ended = nil, {}, {}
	local soldier = New ()
	T.eq (givenGroup, nil, "none before it spawns")
	environment.timer = { Simple = function () end }
	hooks.PlayerSpawn (soldier.ent)
	T.eq (givenGroup, soldier.ent, "its group's, on it")
	T.eq (legsActor,  soldier,     "its legs' actions told the soldier, which answers them")
	soldier.nextPlan = 50
	legsActor:LegsRepath ()
	T.eq (soldier.nextPlan <= 1, true, "stuck, its legs ask its route afresh: planned at its next look")
	legsActor:LegsRelease ()
	T.eq (inserted [1], soldier.ent, "and its orders")
	T.eq (#ended,       2,           "what an earlier life left ended first, both trees")
	ended = {}
	hooks.PlayerDeath (soldier.ent)
	T.eq (#ended, 2, "its death ends both: nothing runs on after it")
	ended = {}
	hooks.PlayerDeath ({})
	T.eq (#ended, 0, "another player's death is none of its")
end)

T.test ("its tree is built to tend its team's buildings: it carries a wrench", function ()
	treeOptions = nil
	local soldier = New ()
	environment.timer = { Simple = function () end }
	hooks.PlayerSpawn (soldier.ent)
	T.eq (treeOptions and treeOptions.tends, true, "built to tend")
end)

T.finish ()
