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
local clearance = {}
local rooms, uncrossable = { [5] = 2 }, { [1] = { [2] = true } }
-- what the annotations binding the bot price its path by, and who was briefed
local priced, briefed = { closed = { [9] = true }, factors = {} }, nil
local refreshed = 0
local function FakePath (kind)
	local path = { kind = kind, points = nil }
	function path:IsValid () return self.points ~= nil end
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
	function ply:GetClass () return "player" end
	return ply
end
local added
local hooks = {}
local givenGroup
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
		concommand = { Add = function () end },
		player = { CreateNextBot2 = function () return added end },
		wartactics = { scenarios = {} },
		WS =
		{
			TEAM_RED = 2,
			TEAM_BLUE = 3,
			SetPlayerTeam = function () end,
			require = function (name)
				if name == "features.flag.soldier" then return { Apply = function () end } end
				return T.require (name)
			end,
			ClipMasks = function () return { brushes = 1 } end,
			NavHullClearance = function () return clearance end,
			Feature = function ()
				return
				{
					NavMeshReady = function () return ready end,
					RefreshBlockers = function () refreshed = refreshed + 1 end,
					SpawnRooms = function () return rooms end,
					navUncrossable = uncrossable
				}
			end
		},
		nextbot2 = setmetatable (
			{
				world = setmetatable (
					{
						Annotator = function ()
							return { BriefPathCost = function (_, bot)
								briefed = bot
								return priced
							end }
						end
					}, { __index = nextbot2.world }),
				engine =
				{
					Insert = function (ent) inserted [#inserted + 1] = ent end,
					End = function (ent) ended [#ended + 1] = ent end,
					EndGroup = function (ent) ended [#ended + 1] = ent end,
					Stack = function () return { { name = "TacticalMonitor", depth = 1 } } end
				}
			}, { __index = nextbot2 }),
		nextsoldier = setmetatable (
			{
				-- the soldier's kinds, which gmsv_nextsoldier adds to NextBot2's engine
				engine = { TacticalMonitor = function (config) return config end },
				behavior =
				{
					group_identity = { Give = function (ent) givenGroup = ent return true end },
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
-- The realm its locomotion steers in (nextbot2.player.actors' Steer traces the server's own):
-- the same world as the soldier's.
util, Vector, MASK_PLAYERSOLID = environment.util, Vec, 1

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
	local TFBot = T.require ("foundation.wetsands.path.tfbot")
	ready, planned = true, nil
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned ~= nil, true, "the route is priced")
	local bot = { entIndex = 7, now = 1, team = 3, route = TFBot.FASTEST_ROUTE, miniBoss = false, roundWon = false }
	local Movement = gameplay.movement
	local limits = { stepHeight = 18, jumpHeight = Movement.CrouchJump (Movement.TF2), deathDropHeight = 300 }
	local priced = TFBot.Model (limits, bot)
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
	local walked, count = soldier.walk, search.count
	search.refused = true
	soldier.followedAt = 3
	soldier:Steer (3.1)
	T.eq (soldier.walk, walked, "the route it has is kept")
	search.refused = false
	soldier:Steer (3.2)
	T.eq (search.count,           count + 1, "asked again, not a whole interval later")
	T.eq (soldier.walk ~= walked, true,      "and its new route is its to walk")
end)

T.test ("no route is planned until the mesh is ready", function ()
	ready, planned = false, nil
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (planned, nil, "a route without its price would walk into what TF2's refuses")
end)

T.test ("a route's drop right below it is stepped off, past the ledge, not stood over", function ()
	ready, planned = true, nil
	local soldier = New ()
	local ledge = 30
	environment.util.TraceHull = function (trace)
		-- the floor ends at the ledge, and the landing lies far below it
		if trace.start.z == trace.endpos.z then return { Hit = false } end
		if trace.start.x + trace.mins.x < ledge then return { Hit = true, HitPos = trace.start } end
		if trace.endpos.z < -100 then return { Hit = true, HitPos = Vec (trace.start.x, trace.start.y, -188) } end
		return { Hit = false }
	end
	-- its route's next point the landing, just beyond it and far below
	Route ({ Vec (0, 0, 0), Vec (20, 0, -188) })
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (soldier.steer.z,               0,    "a point on its own level")
	T.eq (soldier.steer.x - 24 >= ledge, true, "its whole body past the edge")
end)

T.test ("a jamb beside its way veers its steering away", function ()
	ready, planned = true, nil
	local soldier = New ()
	environment.util.TraceHull = function (trace)
		-- going +x, its left is +y: a wall along that side
		return { Hit = trace.start.y > 0 }
	end
	Route ({ Vec (0, 0, 0), Vec (250, 0, 0), Vec (500, 0, 0) })
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (soldier.steer.y < 0, true, "toward the open side")
end)

-- A pillar at x = 100 on the route's line: a floor everywhere, no wall but it.
local function BesidePillar (gap)
	environment.util.TraceHull = function (trace)
		local at = trace.start
		-- the engine reads a box only from Vectors: anything else sweeps a point
		local half = getmetatable (trace.mins) == Meta and 24 or 0
		return { Hit = trace.start.x == trace.endpos.x and trace.start.y == trace.endpos.y
			and math.abs (at.x - 100) < half and math.abs (at.y) < half }
	end
	environment.util.TraceLine = function (trace)
		if trace.start.z ~= trace.endpos.z then return { Hit = not gap } end
		return { Hit = false }
	end
end

T.test ("a route's point its body does not fit on is walked to where it does", function ()
	ready, planned = true, nil
	BesidePillar (false)
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	local point = soldier.route [2]
	T.eq (math.abs (point.x - 100) >= 24 or math.abs (point.y) >= 24, true, "clear of the pillar")
end)

T.test ("nor is a point moved off the floor to fit", function ()
	ready, planned = true, nil
	BesidePillar (true)
	Route ({ Vec (0, 0, 0), Vec (100, 0, 0), Vec (500, 0, 0) })
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (soldier.route [2].x, 100, "no floor anywhere near: left as planned")
	T.eq (soldier.route [2].y, 0,   "left as planned")
end)

T.test ("the debug layer shows a bot player's engine stack", function ()
	local soldier = New ()
	local found = {}
	hooks.NBDebugNpcs (found)
	local name, frames = found [soldier.ent]:Stack ()
	T.eq (name,            "player",          "its class")
	T.eq (frames [1].name, "TacticalMonitor", "what the engine runs")
end)

-- A command as Drive writes it: what the engine's move reads.
local function Command ()
	local cmd = {}
	function cmd:SetViewAngles (angles) self.view = angles end
	function cmd:SetForwardMove (speed) self.forward = speed end
	function cmd:SetSideMove (speed) self.side = speed end
	function cmd:SetButtons (buttons) self.buttons = buttons end
	return cmd
end

-- A soldier told to walk +y, with its eyes along +x.
local function Driven ()
	local soldier = New ()
	local ply = soldier.ent
	function ply:EyeAngles () return { p = 3, y = 0, r = 0 } end
	function ply:EyePos () return Vec (0, 0, 64) end
	function ply:GetVelocity () return { Length2D = function () return 0 end, z = 0 } end
	function ply:OnGround () return true end
	function ply:GetRunSpeed () return 300 end
	function ply:SetEyeAngles () self.eyesSet = true end
	soldier.nextSteer = 100
	soldier.steer = { x = 0, y = 500, z = 0 }
	return soldier
end

T.test ("its feet go their way whatever its eyes look at", function ()
	environment.Angle = function (p, y, r) return { p = p, y = y, r = r } end
	environment.engine = { TickInterval = function () return 0.015 end }
	environment.bit = { bor = function (a, b) return a + b end }
	local soldier = Driven ()
	local cmd = Command ()
	soldier.head = true
	soldier:Drive (cmd)
	T.eq (cmd.view.y,                     0,    "looking where its head was left looking")
	T.eq (math.abs (cmd.forward) < 0.001, true, "not forward: its way is off to the side")
	T.eq (cmd.side < -299,                true, "to its left, a negative side move")
	T.eq (soldier.ent.eyesSet,            nil,  "its eyes are the head's to set")
end)

T.test ("with no head its eyes go where it walks, as they did", function ()
	local soldier = Driven ()
	local cmd = Command ()
	soldier:Drive (cmd)
	T.eq (cmd.view.y,  90,  "along its way")
	T.eq (cmd.forward, 300, "forward")
end)

T.test ("a soldier's head is given its config as it is added", function ()
	local given
	environment.nextbot2.engine.Look = function (_, config) given = config end
	local convar = environment.GetConVar
	environment.GetConVar = function () return { GetFloat = function () return 0.5 end } end
	environment.engine = { TickInterval = function () return 0.015 end }
	local soldier = New ()
	T.eq (soldier.head,           true,         "its head is Rust's")
	T.eq (given.interval,         0.015,        "ticked at the server's rate")
	T.eq (given.settle,           0.5,          "the engine's own convars")
	T.eq (given.sources [1].kind, "BodyFacing", "what makes it look")
	environment.nextbot2.engine.Look = nil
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
	T.eq (soldier.walk ~= nil, true, "walked")
end)

T.test ("one it did not find is no route", function ()
	ready, planned = true, nil
	Route ({ Vec (0, 0, 0), Vec (5000, 0, 0) }, false)
	local soldier = New ()
	soldier:FollowPath (Vec (5000, 0, 0))
	soldier:Steer (1)
	T.eq (soldier.walk, nil, "not walked: it runs into whatever lies between")
end)

T.test ("it makes no navigator: nothing of it names one", function ()
	local text = assert (io.open (T.ROOT .. "sv_next_soldiers.lua")):read ("*a")
	for _, name in ipairs ({ "ws_bot_navigator", "BotNavigator", "EngineCost", "Path:Compute" }) do
		T.eq (text:find (name, 1, true), nil, name)
	end
end)

T.test ("each life it is given its trees afresh, its orders and its group's beside them", function ()
	givenGroup, inserted, ended = nil, {}, {}
	local soldier = New ()
	T.eq (givenGroup, nil, "none before it spawns")
	environment.timer = { Simple = function () end }
	hooks.PlayerSpawn (soldier.ent)
	T.eq (givenGroup,   soldier.ent, "its group's, on it")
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
