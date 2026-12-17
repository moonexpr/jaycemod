-- nextbot2.contract: the core contract both bodies answer, base_nextbot2's entity (ENT) and
-- base_nextbot_player's input controller (BOT), whose every method takes the player first (me).
-- Each body defines every name of it, a bot player's method takes the entity's parameters with me
-- first, and both answer alike in the cases set up here, over fakes of the engine, the player and
-- the vision. The move intents are the kept move on both (nextbot2.locomotion.move); the per-update
-- calls are the locomotion component's alone (state.loco's Follow, Chase, Precise).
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

local CONVAR = { GetBool = function () return true end, GetFloat = function () return 600 end }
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

local function Bot (pos)
	local inputController = setmetatable ({ Routes = { [Move.DEFAULT_ROUTE] = true } }, { __index = class })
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
	T.eq (table.concat (Contract.FIELDS, " "), "Sight",        "the class field both read")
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
-- Enemies, sight and relations

T.test ("with no enemy and nothing in sight, both answer alike", function ()
	for _, body in ipairs (Bodies ()) do
		local who, Ask = body [1], body [2]
		T.eq (Ask ("GetEnemy"),                   nil,   who .. ": no enemy")
		T.eq (Ask ("HasEnemy"),                   false, who .. ": none")
		T.eq (Ask ("CanSeeEntity", Thing (GOAL)), false, who .. ": nothing in sight")
	end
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
	local ok, factions = pcall (nextbot2.senses.sight.Factions, ply)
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
