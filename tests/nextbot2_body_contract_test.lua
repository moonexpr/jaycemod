-- nextbot2.contract: the core contract both bodies answer, base_nextbot2's entity (ENT) and
-- base_nextbot_player's input controller (BOT), whose every method takes the player first (me).
-- Each body defines every name of it, a bot player's method takes the entity's parameters with me
-- first, and both answer alike in the cases set up here, over fakes of the engine, the player and
-- the vision. The move intents are the kept move on both (nextbot2.locomotion.move); the per-update
-- calls are the locomotion component's alone (state.loco's Follow, Chase, Precise). Each lays a
-- move's path in the move's pursuit mode, to the tolerance the move names (how.tolerance).
local T = dofile ("tests/harness.lua")
local Contract = nextbot2.contract
local Port = core.port
local Move = nextbot2.locomotion.move
local Player = nextbot2.player

-- GMod's dispositions.
D_HT, D_LI, D_NU = D_HT or 1, D_LI or 3, D_NU or 4

local Vec
local VecMeta = {}
VecMeta.__index = VecMeta
function Vec (x, y, z) return setmetatable ({ x = x, y = y, z = z or 0 }, VecMeta) end
function VecMeta:Distance (other)
	local dx, dy, dz = self.x - other.x, self.y - other.y, self.z - other.z
	return math.sqrt (dx * dx + dy * dy + dz * dz)
end
function VecMeta:Length2DSqr () return self.x * self.x + self.y * self.y end
function VecMeta.__add (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end

-- An entity of the game: a body somewhere.
local function Thing (pos)
	return { GetPos = function () return pos end, IsPlayer = function () return false end }
end

isentity = isentity or function (value) return type (value) == "table" and value.GetPos ~= nil end

-- Every name the contract holds, by what it is about.
local NAMES =
{
	-- the move intents
	"FollowPath", "ChasePath", "PrecisePath", "GetMove", "StopMoving", "IsMoving", "HasArrivedAt",
	"DistanceTo", "FaceTowards",
	-- enemies and sight
	"GetEnemy", "HasEnemy", "CanSeeEntity",
	-- relations
	"JoinFaction", "LeaveFaction", "GetFactions", "GetDisposition",
	-- the spatial queries
	"CanReach", "GetTravelDistance", "GetReachableAreas", "GetNearestReachableArea", "GetTravelSpec", "GetPaths"
}

local function Sorted (list)
	local copy = {}
	for i, value in ipairs (list) do copy [i] = value end
	table.sort (copy)
	return table.concat (copy, " ")
end

-------------------------------------------------------------------------------
-- base_nextbot2, its server files loaded as GMod registers it, over fakes of what they read as
-- they load

nextbot2.host.Install (
	{
		Movement = function () return 18, 56 end,
		PathClearance = function () return nil end,
		PathDebug = function () return nil end,
		Marksmanship = function () return { track = 1 } end,
		SolidMask = function () return 0 end,
		TeamOf = function () return 0 end
	}
)

local CONVAR =
{
	GetBool = function () return true end,
	GetFloat = function () return 600 end,
	GetInt = function () return 0 end
}
local metas = {}
local ENV = setmetatable (
	{
		AddCSLuaFile = function () end,
		Vector = Vec,
		vector_origin = Vec (0, 0, 0),
		NULL = {},
		IsValid = function (value) return value ~= nil end,
		isentity = isentity,
		FindMetaTable = function (name)
			metas [name] = metas [name] or {}
			return metas [name]
		end,
		CreateConVar = function () return CONVAR end,
		GetConVar = function () return CONVAR end,
		FCVAR_ARCHIVE = 128,
		cvars = { AddChangeCallback = function () end },
		GAMEMODE = {},
		D_HT = D_HT, D_LI = D_LI, D_NU = D_NU,
		ACT_CLIMB_UP = 1, ACT_CLIMB_DOWN = 2, ACT_ZOMBIE_CLIMB_UP = 3, ACT_MP_JUMP_FLOAT_PRIMARY = 4
	}, { __index = _G })
local ENT = T.LoadEntity (T.ADDON_TREES.nextbot2 .. "entities/base_nextbot2/init.lua", ENV)

-- A vision answering as a bot player's relations do (the native vision's rule, its own relations
-- apart): liking whoever shares a faction, else its default.
local function FakeVision ()
	local vision = { factions = {} }
	function vision:Join (faction) self.factions [#self.factions + 1] = faction end
	function vision:Leave (faction)
		for i, held in ipairs (self.factions) do
			if held == faction then table.remove (self.factions, i) return end
		end
	end
	function vision:Factions () return self.factions end
	function vision:Disposition (other)
		for _, mine in ipairs (self.factions) do
			for _, theirs in ipairs (other.factions or {}) do
				if mine == theirs then return D_LI, 0 end
			end
		end
		return D_NU, 0
	end
	function vision:Enemy () return nil end
	function vision:Visible () return false end
	return vision
end

-- An NPC on base_nextbot2 at pos: its locomotion keeps a move, its engine locomotion is faked.
local function Npc (pos)
	local npc = setmetatable ({}, { __index = ENT })
	local told = {}
	npc.told = told
	npc.state = { loco = { mover = Move.Mover (function (...) told [#told + 1] = { ... } end, ENT.Routes) } }
	npc.vision = FakeVision ()
	npc.velocity = Vec (0, 0, 0)
	npc.loco =
	{
		GetVelocity = function () return npc.velocity end,
		FaceTowards = function (_, at) npc.faced = at end
	}
	function npc:GetPos () return pos end
	return npc
end

-------------------------------------------------------------------------------
-- base_nextbot_player, over fakes of the player

local class = Player.Get (Player.ROOT_CLASS)

local function FakePlayer (pos)
	local ply = { pos = pos, velocity = Vec (0, 0, 0) }
	function ply:GetPos () return self.pos end
	function ply:GetVelocity () return self.velocity end
	function ply:GetCollisionBounds () return Vec (-16, -16, 0), Vec (16, 16, 72) end
	function ply:IsPlayer () return true end
	return ply
end

local function Bot (pos, of)
	local inputController = setmetatable ({ Routes = { [Move.DEFAULT_ROUTE] = true } }, { __index = of or class })
	inputController.state =
	{
		body = {},
		vision = {},
		mover = Move.Mover (function () end, inputController.Routes)
	}
	return inputController, FakePlayer (pos)
end

-------------------------------------------------------------------------------

T.test ("the core contract is a port over the names both bodies answer", function ()
	T.eq (Port.Is (Contract.CORE),             true,           "a port")
	T.eq (Sorted (Contract.CORE:Methods ()),   Sorted (NAMES), "every name, and none besides")
	T.eq (table.concat (Contract.FIELDS, " "), "Vision",       "the class field both read")
end)

T.test ("base_nextbot2 and base_nextbot_player each answer every name of it", function ()
	local ok, why = pcall (Contract.CORE.Check, Contract.CORE, ENT)
	T.eq (ok, true, "the entity: " .. tostring (why))
	ok, why = pcall (Contract.CORE.Check, Contract.CORE, class)
	T.eq (ok, true, "the bot player: " .. tostring (why))
end)

-- A function's parameters, by name.
local function Parameters (fn)
	local names = {}
	for i = 1, debug.getinfo (fn, "u").nparams do names [i] = debug.getlocal (fn, i) end
	return names
end

T.test ("a bot player's method takes the entity's parameters, the player first", function ()
	for _, name in ipairs (NAMES) do
		local npc, bot = Parameters (ENT [name]), Parameters (class [name])
		T.eq (bot [1],                     "self",                      name .. ": the input controller")
		T.eq (bot [2],                     "me",                        name .. ": then the player")
		T.eq (table.concat (bot, ", ", 3), table.concat (npc, ", ", 2), name .. ": then the entity's")
	end
end)

T.test ("both declare the contract's fields, nil until a class sets them", function ()
	local function Declares (path, prefix, field)
		local source = assert (io.open (path)):read ("*a")
		return source:find ("\n" .. prefix .. "%." .. field .. "%s*=%s*nil") ~= nil
	end
	for _, field in ipairs (Contract.FIELDS) do
		T.eq (Declares (T.ADDON_TREES.nextbot2 .. "entities/base_nextbot2/vision/sv_vision.lua", "ENT", field), true,
			"the entity's " .. field)
		T.eq (Declares (T.ADDON_TREES.nextbot2 .. "nextbots/base_nextbot_player.lua", "BOT", field), true,
			"the bot player's " .. field)
		T.eq (ENT [field],   nil, "the entity's " .. field .. " unset")
		T.eq (class [field], nil, "the bot player's " .. field .. " unset")
	end
end)

-------------------------------------------------------------------------------
-- The move intents: one kept move, each body's locomotion stepping it

local GOAL = Vec (300, 0, 0)

-- Each body as an intent's caller sees it: (intent, ...) -> what the intent answers.
local function Bodies ()
	local npc = Npc (Vec (0, 0, 0))
	local inputController, ply = Bot (Vec (0, 0, 0))
	return
	{
		{ "the entity", function (name, ...) return npc [name] (npc, ...) end, npc },
		{ "the bot player", function (name, ...) return inputController [name] (inputController, ply, ...) end, ply }
	}
end

T.test ("FollowPath, ChasePath and PrecisePath keep one move on both bodies", function ()
	for _, body in ipairs (Bodies ()) do
		local who, Ask = body [1], body [2]
		T.eq (Ask ("GetMove"), nil, who .. ": no move at first")
		local move = Ask ("FollowPath", GOAL, { tolerance = 12 })
		T.eq (move.kind,                                    Move.FOLLOW, who .. ": a follow")
		T.eq (move.goal,                                    GOAL,        who .. ": to its goal")
		T.eq (move.tolerance,                               12,          who .. ": within its tolerance")
		T.eq (Ask ("FollowPath", GOAL, { tolerance = 12 }), move,        who .. ": asked again, the move under way")
		T.eq (Ask ("GetMove"),                              move,        who .. ": kept")
		local target = Thing (Vec (50, 0, 0))
		T.eq (Ask ("ChasePath", target).kind, Move.CHASE,   who .. ": a chase replaces it")
		T.eq (Ask ("PrecisePath", GOAL).kind, Move.PRECISE, who .. ": a precise move")
		Ask ("StopMoving")
		T.eq (Ask ("GetMove"),                                        nil,   who .. ": stopped")
		T.eq (pcall (Ask, "FollowPath", GOAL, { route = "nowhere" }), false, who .. ": a route it does not take refused")
	end
end)

T.test ("an entity's intents ask nothing of its locomotion's per-update calls", function ()
	local npc = Npc (Vec (0, 0, 0))
	npc.state.loco.Follow = function () error ("a per-update call", 2) end
	npc.state.loco.Chase = npc.state.loco.Follow
	npc.state.loco.Precise = npc.state.loco.Follow
	T.eq (type (npc:FollowPath (GOAL)),        "table", "a follow kept")
	T.eq (type (npc:ChasePath (Thing (GOAL))), "table", "a chase kept")
	T.eq (type (npc:PrecisePath (GOAL)),       "table", "a precise move kept")
end)

T.test ("a NextBot whose locomotion keeps no move is refused by name", function ()
	local npc = Npc (Vec (0, 0, 0))
	npc.state.loco = {}
	local ok, why = pcall (npc.FollowPath, npc, GOAL)
	T.eq (ok,                                                    false, "refused")
	T.eq (tostring (why):find ("keeps no move", 1, true) ~= nil, true,  "saying why")
end)

T.test ("both bodies are moving only while they cross the ground", function ()
	for _, body in ipairs (Bodies ()) do
		local who, Ask, holder = body [1], body [2], body [3]
		T.eq (Ask ("IsMoving"), false, who .. ": still")
		holder.velocity = Vec (0, 0, -300)
		T.eq (Ask ("IsMoving"), false, who .. ": falling straight down")
		holder.velocity = Vec (40, 0, 0)
		T.eq (Ask ("IsMoving"), true, who .. ": walking")
	end
end)

T.test ("both measure their distance to a point or a body alike", function ()
	for _, body in ipairs (Bodies ()) do
		local who, Ask = body [1], body [2]
		T.eq (Ask ("DistanceTo", Vec (30, 40, 0)),        50, who .. ": to a point")
		T.eq (Ask ("DistanceTo", Thing (Vec (0, 0, 70))), 70, who .. ": to a body, where it stands")
	end
end)

T.test ("both turn toward a body where it stands, or toward a point", function ()
	local npc = Npc (Vec (0, 0, 0))
	local inputController, ply = Bot (Vec (0, 0, 0))
	local at = Vec (10, 20, 0)
	npc:FaceTowards (Thing (at))
	inputController:FaceTowards (ply, Thing (at))
	T.eq (npc.faced,                       at, "the entity's locomotion turned")
	T.eq (inputController.state.body.face, at, "the bot player's body turned")
	inputController:FaceTowards (ply, GOAL)
	T.eq (inputController.state.body.face, GOAL, "toward a point")
end)

T.test ("both arrive by one rule: the native locomotion's is the move's", function ()
	local Model = dofile (T.ADDON_TREES.nextbot2 .. "entities/base_nextbot2/locomotion/sv_model.lua")
	T.eq (Model.Arrived, Move.Arrived, "one rule")
	local inputController, ply = Bot (Vec (0, 0, 0))
	T.eq (inputController:HasArrivedAt (ply, Vec (40, 0, 0), 48),  true,  "within reach across the ground")
	T.eq (inputController:HasArrivedAt (ply, Vec (60, 0, 0), 48),  false, "beyond it")
	T.eq (inputController:HasArrivedAt (ply, Vec (0, 0, -71), 48), true,  "its goal under it, within its height")
	T.eq (inputController:HasArrivedAt (ply, Vec (0, 0, -73), 48), false, "a deck under it, past its height")
	local npc = Npc (Vec (0, 0, 0))
	npc.state.loco.Arrived = function (_, goal, within) return goal == GOAL and within == 48 end
	T.eq (npc:HasArrivedAt (GOAL, 48), true, "the entity asks its locomotion")
end)

-------------------------------------------------------------------------------
-- How near a kept move counts, and a precise goal: each body lays its move's path in the move's
-- pursuit mode (nextbot2.extensions.pursuit), to the move's own tolerance where it names one
-- (how.tolerance), and lists it among its paths (GetPaths). NextBot2's Path
-- (nextbot2/extensions/path.lua) runs whole over a fake of GMod's PathFollower, and the entity's
-- locomotion is its own (sv_locomotion.lua's Loco); the engine's search (the binary's
-- nextbot2.engine.ComputePath) is faked, and finds a way.

local Pursuit = nextbot2.extensions.pursuit

-- GMod's PathFollower, as far as a path is laid and followed: how it was calibrated, valid once
-- a search has found a way along it, no segments, never moving its bot.
local function FakeFollower (kind)
	local follower = { kind = kind, valid = false }
	function follower:SetGoalTolerance (tolerance) self.tolerance = tolerance end
	function follower:SetMinLookAheadDistance (lookahead) self.lookahead = lookahead end
	function follower:IsValid () return self.valid end
	function follower:Invalidate () self.valid = false end
	function follower:GetAge () return 0 end
	function follower:GetAllSegments () return {} end
	function follower:GetPositionOnPath () return Vec (0, 0, 0) end
	function follower:Update () end
	return follower
end

-- NextBot2's Path, its file run over the fake follower, its budget's convar the entity's fake.
local function LoadPath ()
	local env = setmetatable ({ Path = FakeFollower }, { __index = ENV })
	setfenv (assert (loadfile (T.ADDON_TREES.nextbot2 .. "nextbot2/extensions/path.lua")), env) ()
	return env.Path
end

-- The entity's locomotion (sv_locomotion.lua's Loco), its file run as the entity's init includes it.
local Loco = T.NextBotLoader (setmetatable ({ ENT = {} }, { __index = ENV }))
	.Include ("entities/base_nextbot2/locomotion/sv_locomotion.lua")

-- GMod's engine locomotion (CLuaLocomotion), as an entity's reads it while it lays and follows a
-- path: standing, stuck while the world says so (world.stuck), until told to clear it.
local function FakeEntityEngine (world)
	local profile = ENT.LocomotionDefaults
	return
	{
		GetVelocity = function () return Vec (0, 0, 0) end,
		GetStepHeight = function () return 18 end,
		GetJumpHeight = function () return profile.MaxJumpHeight end,
		GetDeathDropHeight = function () return profile.DeathDropHeight end,
		IsStuck = function () return world.stuck end,
		ClearStuck = function () world.stuck = false end
	}
end

-- Each body made to lay its moves, as { who, Ask (intent, ...), Tick (), told }: its locomotion's
-- tick (the entity's Loco:Step, the bot player's UpdateMove) lays the move it was asked, and told
-- lists what its behaviours heard of it, { event, move, reason }s.
local function MakeLayingBodies (world)
	local npc = Npc (Vec (0, 0, 0))
	-- a class that takes no sprint jumps and passes beside no tops, so its search's spec reads
	-- nothing more of the mesh
	npc.LocomotionDefaults = setmetatable ({ SprintJumps = false, PassBeside = false },
		{ __index = ENT.LocomotionDefaults })
	npc.loco = FakeEntityEngine (world)
	function npc:EntIndex () return 1 end
	function npc:GetCollisionBounds () return Vec (-16, -16, 0), Vec (16, 16, 72) end
	function npc:GetAnnotations () return nil end
	function npc:AttendAs () end
	function npc:DebugStep () end
	npc.state.jumps = {}
	npc.state.battery = { Draw = function () end }
	npc.state.loco = Loco.New (npc)
	-- the entity's behaviours hear its move settle through the engine's Event
	world.heard [npc] = npc.told
	local inputController, ply = Bot (Vec (0, 0, 0))
	local botTold = {}
	inputController.state.mover = Move.Mover (function (...) botTold [#botTold + 1] = { ... } end, inputController.Routes)
	inputController.NewPath = function () return Path ("follow") end
	inputController.GetBodyMeasures = function () return {} end
	inputController.GetPricedAnnotations = function () return nil end
	inputController.state.life = {}
	inputController.state.loco = {}
	return
	{
		{
			"the entity",
			function (name, ...) return npc [name] (npc, ...) end,
			function () npc.state.loco:Step (0) end,
			npc.told
		},
		{
			"the bot player",
			function (name, ...) return inputController [name] (inputController, ply, ...) end,
			function () inputController:UpdateMove (ply) end,
			botTold
		}
	}
end

-- The path a body keeps for its move: the one its paths list as its locomotion's.
local function FindKeptPath (Ask)
	for _, entry in ipairs (Ask ("GetPaths")) do
		if entry.owner == "locomotion" then return entry.path end
	end
end

-- fn (bodies, world) run with NextBot2's Path over the fake follower, the navmesh finding each goal
-- and a bot player's services installed. The world says what the engine answers, and a case may
-- change it: whether its search finds a way (found), whether an entity's engine locomotion is
-- stuck (stuck), and how the engine's follower let a bot player's path go (outcome, nil: never).
-- All put back after. (GMod's Vector, CurTime, SysTime, engine.TickCount and engine.TickInterval
-- are what both read as they lay a path.)
local function RunWithLaying (fn)
	local world = { found = true, stuck = false, outcome = nil, heard = {} }
	local saved =
	{
		Path = Path,
		binary = nextbot2.engine,
		navmesh = navmesh,
		engine = engine,
		CurTime = CurTime,
		SysTime = SysTime,
		Vector = Vector,
		current = Player.current
	}
	Path = LoadPath ()
	nextbot2.engine =
	{
		ComputePath = function (follower)
			follower.valid = world.found
			return world.found
		end,
		Event = function (bot, ...)
			local heard = world.heard [bot]
			if heard then heard [#heard + 1] = { ... } end
		end
	}
	navmesh = { GetNearestNavArea = function () return {} end, GetSprintLinks = function () return {} end }
	engine = setmetatable (
		{
			TickCount = function () return 1 end,
			TickInterval = function () return 1 / 66 end
		}, { __index = engine })
	CurTime, SysTime, Vector = function () return 0 end, function () return 0 end, Vec
	Player.current =
	{
		Engine =
		{
			SetBodyMeasures = function () end,
			DispatchVInputs = function () end,
			StopDispatchingVInputs = function () end,
			PathOutcome = function () return world.outcome end
		},
		Now = function () return 0 end
	}
	local ok, why = pcall (fn, MakeLayingBodies (world), world)
	Path, nextbot2.engine, navmesh, engine = saved.Path, saved.binary, saved.navmesh, saved.engine
	CurTime, SysTime, Vector, Player.current = saved.CurTime, saved.SysTime, saved.Vector, saved.current
	if not ok then error (why, 0) end
end

T.test ("both lay a move's path to the tolerance it names, in its own mode", function ()
	RunWithLaying (function (bodies)
		for _, kind in ipairs ({ "FollowPath", "PrecisePath" }) do
			local mode = Pursuit.Mode (kind == "FollowPath" and "follow" or "precise")
			for _, body in ipairs (bodies) do
				local who, Ask, Tick = body [1], body [2], body [3]
				Ask (kind, GOAL, { tolerance = 7 })
				Tick ()
				local kept = FindKeptPath (Ask)
				T.eq (kept and kept.tolerance, 7,              who .. ", " .. kind .. ": the move's tolerance")
				T.eq (kept and kept.lookahead, mode.lookahead, who .. ", " .. kind .. ": its mode's lookahead")
				Ask ("StopMoving")
			end
		end
	end)
end)

T.test ("both lay a precise goal's path to the precise mode, and a follow after it to the follow mode", function ()
	RunWithLaying (function (bodies)
		local precise, follow = Pursuit.Mode ("precise"), Pursuit.Mode ("follow")
		T.eq (precise.tolerance ~= follow.tolerance, true, "the modes' tolerances tell them apart")
		T.eq (precise.lookahead ~= follow.lookahead, true, "and their lookaheads")
		for _, body in ipairs (bodies) do
			local who, Ask, Tick = body [1], body [2], body [3]
			Ask ("PrecisePath", GOAL)
			Tick ()
			local kept = FindKeptPath (Ask)
			T.eq (kept and kept.tolerance, precise.tolerance, who .. ": the precise mode's tolerance")
			T.eq (kept and kept.lookahead, precise.lookahead, who .. ": its lookahead")
			Ask ("FollowPath", GOAL)
			Tick ()
			kept = FindKeptPath (Ask)
			T.eq (kept and kept.tolerance, follow.tolerance, who .. ": then the follow mode's tolerance")
			T.eq (kept and kept.lookahead, follow.lookahead, who .. ": and its lookahead")
		end
	end)
end)

-------------------------------------------------------------------------------
-- Why a kept move failed: each body tells its behaviours the reason the engine gives
-- (nextbot2.locomotion.move's FAIL_*), no way there or stuck on the way

-- The reasons its behaviours heard a move fail for, in order.
local function FailureReasons (told)
	local reasons = {}
	for _, heard in ipairs (told) do
		if heard [1] == Move.FAILURE then reasons [#reasons + 1] = heard [3] end
	end
	return table.concat (reasons, " ")
end

T.test ("both report a goal the engine's search finds no way to as FAIL_NO_PATH_EXISTS", function ()
	RunWithLaying (function (bodies, world)
		world.found = false
		for _, body in ipairs (bodies) do
			local who, Ask, Tick, told = body [1], body [2], body [3], body [4]
			local move = Ask ("FollowPath", GOAL)
			Tick ()
			T.eq (FailureReasons (told),     tostring (Move.FAIL_NO_PATH_EXISTS), who .. ": no way there")
			T.eq (told [1] and told [1] [2], move,                                who .. ": told with its move")
			T.eq (Ask ("GetMove"),           nil,                                 who .. ": the move let go")
		end
	end)
end)

T.test ("both report a move the engine says is stuck as FAIL_STUCK", function ()
	RunWithLaying (function (bodies, world)
		for _, body in ipairs (bodies) do
			local who, Ask, Tick, told = body [1], body [2], body [3], body [4]
			local move = Ask ("FollowPath", GOAL)
			Tick ()
			T.eq (#told, 0, who .. ": under way, nothing told")
			-- the entity's engine locomotion stuck (IsStuck); the engine's follower letting a bot
			-- player's path go short of its end
			world.stuck, world.outcome = true, "failed"
			Tick ()
			world.stuck, world.outcome = false, nil
			T.eq (FailureReasons (told),     tostring (Move.FAIL_STUCK), who .. ": stuck on the way")
			T.eq (told [1] and told [1] [2], move,                       who .. ": told with its move")
			T.eq (Ask ("GetMove"),           nil,                        who .. ": the move let go")
		end
	end)
end)

T.test ("the contract's reasons are the two the bodies report, and no other", function ()
	T.eq (Move.FAIL_NO_PATH_EXISTS, 0,   "no way there")
	T.eq (Move.FAIL_STUCK,          1,   "stuck on the way")
	T.eq (Move.FAIL_FELL_OFF,       nil, "fallen off, which neither body reports, is no reason")
	local reasons = {}
	for key in pairs (Move) do
		if key:match ("^FAIL_") then reasons [#reasons + 1] = key end
	end
	T.eq (Sorted (reasons), "FAIL_NO_PATH_EXISTS FAIL_STUCK", "every FAIL_ the module exports")
end)

-- What nothing called on a bot player: GMod's CLuaBehaviour calls BehaveStart and BehaveUpdate on
-- an entity, never on a bot player's input controller, and no search prices a bot player's links
-- by GetLinkCost (its path's cost is its spec, GetPathSpec).
T.test ("a bot player has no GetLinkCost, BehaveStart or BehaveUpdate", function ()
	local source = assert (io.open (T.ADDON_TREES.nextbot2 .. "nextbots/base_nextbot_player.lua")):read ("*a")
	for _, name in ipairs ({ "GetLinkCost", "BehaveStart", "BehaveUpdate" }) do
		T.eq (class [name],                                          nil,   name .. ": not on the class")
		T.eq (source:find ("function BOT:" .. name, 1, true) ~= nil, false, name .. ": not defined")
	end
end)

-------------------------------------------------------------------------------
-- Enemies, sight and relations

T.test ("with no enemy and nothing in sight, both answer alike", function ()
	for _, body in ipairs (Bodies ()) do
		local who, Ask = body [1], body [2]
		T.eq (Ask ("GetEnemy"),                   nil,   who .. ": no enemy")
		T.eq (Ask ("HasEnemy"),                   false, who .. ": none")
		T.eq (Ask ("CanSeeEntity", Thing (GOAL)), false, who .. ": nothing in sight")
	end
end)

-- A bot player's vision is its class's choice (B2): one declaring its sight is given one at spawn
-- through nextbot2.vision.Vision, here a fake recording what it was asked; one declaring none
-- is given none. GMod's IsValid, and the engine's Event and Now its Reset reads, are faked too.
local function WithSpawning (fn)
	local Vision = nextbot2.vision
	local saved = { Vision = Vision.Vision, current = Player.current, IsValid = IsValid }
	local made = {}
	Vision.Vision = function (bot, settings)
		local vision = FakeVision ()
		vision.resets = 0
		function vision:Reset () self.resets = self.resets + 1 end
		made [#made + 1] = { bot = bot, settings = settings, vision = vision }
		return vision
	end
	Player.current =
	{
		Engine = { Event = function () end, StopDispatchingVInputs = function () end },
		Now = function () return 0 end
	}
	IsValid = function (value) return value ~= nil and value.gone ~= true end
	local ok, why = pcall (fn, made)
	Vision.Vision, Player.current, IsValid = saved.Vision, saved.current, saved.IsValid
	if not ok then error (why, 0) end
end

local SEEING = setmetatable ({ Vision = { range = 500, fieldOfView = 120 } }, { __index = class })

T.test ("a bot player whose class declares no sight is given no vision, and pays nothing", function ()
	WithSpawning (function (made)
		for _, of in ipairs ({ class, Player.Get ("nextbot_walker") }) do
			local inputController, ply = Bot (Vec (0, 0, 0), of)
			inputController:OnSpawn (ply)
			T.eq (#made,                                            0,     "no vision made")
			T.eq (rawget (inputController, "vision"),               nil,   "none kept")
			T.eq (inputController:GetEnemy (ply),                   nil,   "no enemy")
			T.eq (inputController:HasEnemy (ply),                   false, "none")
			T.eq (inputController:CanSeeEntity (ply, Thing (GOAL)), false, "nothing in sight")
		end
	end)
end)

T.test ("a bot player whose class declares its sight is given a vision at spawn, by its settings", function ()
	WithSpawning (function (made)
		local inputController, ply = Bot (Vec (0, 0, 0), SEEING)
		inputController:JoinFaction (ply, "combine")
		inputController:OnSpawn (ply)
		T.eq (#made,                                        1,               "one vision made")
		T.eq (made [1].bot,                                 ply,             "for the player")
		T.eq (inputController.vision,                       made [1].vision, "kept on its input controller")
		T.eq (made [1].settings.range,                      500,             "the class's range")
		T.eq (made [1].settings.fieldOfView,                120,             "the class's field of view")
		T.eq (made [1].settings.hostility,                  "relations",     "hostile by its relations")
		T.eq (made [1].settings.allyDisposition,            D_LI,            "liking an ally")
		T.eq (made [1].settings.defaultDisposition,         D_NU,            "neutral by default")
		T.eq (table.concat (made [1].vision.factions, " "), "combine",       "in the factions it joined")
	end)
end)

T.test ("a bot player's vision is made once, and forgets what it knew each life after", function ()
	WithSpawning (function (made)
		local inputController, ply = Bot (Vec (0, 0, 0), SEEING)
		inputController:OnSpawn (ply)
		inputController:OnSpawn (ply)
		T.eq (#made,                  1, "made once")
		T.eq (made [1].vision.resets, 1, "reset on the second life")
	end)
end)

T.test ("with a vision, a bot player's enemy and sight are its vision's", function ()
	WithSpawning (function (made)
		local inputController, ply = Bot (Vec (0, 0, 0), SEEING)
		inputController:OnSpawn (ply)
		local vision, enemy, other = made [1].vision, Thing (GOAL), Thing (GOAL)
		function vision:Enemy () return enemy end
		function vision:Visible (ent) return ent == enemy end
		T.eq (inputController:GetEnemy (ply),            enemy, "its vision's enemy")
		T.eq (inputController:HasEnemy (ply),            true,  "has one")
		T.eq (inputController:CanSeeEntity (ply, enemy), true,  "sees it")
		T.eq (inputController:CanSeeEntity (ply, other), false, "not another")
		enemy.gone = true
		T.eq (inputController:GetEnemy (ply), nil,   "an enemy gone is none")
		T.eq (inputController:HasEnemy (ply), false, "and it has none")
	end)
end)

T.test ("with a vision, the factions a bot player joins and leaves are its vision's too", function ()
	WithSpawning (function (made)
		local inputController, ply = Bot (Vec (0, 0, 0), SEEING)
		inputController:OnSpawn (ply)
		local vision = made [1].vision
		inputController:JoinFaction (ply, "medics")
		T.eq (table.concat (vision.factions, " "), "medics", "joined")
		inputController:LeaveFaction (ply, "medics")
		T.eq (#vision.factions, 0, "left")
	end)
end)

T.test ("both join and leave factions, and like whoever shares one", function ()
	for _, body in ipairs (Bodies ()) do
		local who, Ask = body [1], body [2]
		local friend, stranger = Thing (GOAL), Thing (GOAL)
		friend.factions = { "combine" }
		friend.GetFactions = function (self) return self.factions end
		stranger.factions = { "rebels" }
		stranger.GetFactions = function (self) return self.factions end
		T.eq (#Ask ("GetFactions"),           0,    who .. ": in none")
		T.eq (Ask ("GetDisposition", friend), D_NU, who .. ": neutral by default")
		Ask ("JoinFaction", "combine")
		Ask ("JoinFaction", "metrocops")
		T.eq (table.concat (Ask ("GetFactions"), " "), "combine metrocops", who .. ": in both")
		T.eq (Ask ("GetDisposition", friend),          D_LI,                who .. ": liking whoever shares one")
		T.eq (Ask ("GetDisposition", stranger),        D_NU,                who .. ": neutral toward another")
		Ask ("LeaveFaction", "combine")
		T.eq (table.concat (Ask ("GetFactions"), " "), "metrocops", who .. ": left one")
		T.eq (Ask ("GetDisposition", friend),          D_NU,        who .. ": and no longer liking")
	end
end)

T.test ("a bot player's factions are its mode's for a player, and those it joined", function ()
	local host = nextbot2.host.current
	host.PlayerFactions = function (_, ply) return { "red" } end
	local ok, why = pcall (function ()
		local inputController, ply = Bot (Vec (0, 0, 0))
		inputController:JoinFaction (ply, "medics")
		inputController:JoinFaction (ply, "red")
		T.eq (table.concat (inputController:GetFactions (ply), " "), "red medics", "its mode's first, each once")
	end)
	host.PlayerFactions = nil
	if not ok then error (why, 0) end
end)

T.test ("every vision reads the factions a bot player is in from the bot player", function ()
	local inputController, ply = Bot (Vec (0, 0, 0))
	inputController:JoinFaction (ply, "medics")
	local of = Player.InputController
	Player.InputController = function (p) if p == ply then return inputController end return of (p) end
	local ok, factions = pcall (nextbot2.vision.Factions, ply)
	Player.InputController = of
	T.eq (ok,                                  true,     "answered: " .. tostring (factions))
	T.eq (ok and table.concat (factions, " "), "medics", "its own")
end)

-- The per-update form answered a step ("reached", "moving"...), so a caller compared it; the kept
-- move answers the move, a table, which nothing compares. Every Lua file the game loads (the
-- addons, the server's own) is read, so a caller in a tree no one thought of is found too.
T.test ("no caller anywhere still compares a body's move intent's answer as a step", function ()
	local list = assert (io.popen ("find -L addons .workbench/server_lua -name '*.lua' 2>/dev/null | sort"))
	local found = {}
	for path in list:lines () do
		local file = io.open (path, "r")
		if file then
			local number = 0
			for line in file:lines () do
				number = number + 1
				for _, intent in ipairs ({ "FollowPath", "ChasePath", "PrecisePath" }) do
					if line:match (":" .. intent .. "%s*%b()%s*[=~]=") then
						found [#found + 1] = path .. ":" .. number
					end
				end
			end
			file:close ()
		end
	end
	list:close ()
	T.eq (table.concat (found, " "), "", "callers of the per-update form (use state.loco's Follow, Chase, Precise)")
end)

T.finish ()
