-- nextsoldier.senses.sight: the bodies every bot's vision may look at, kept as they come and go
-- and told to Rust (engine.SightKeep) with their team. What the engine marks no one's target
-- (FL_NOTARGET: a bot player's hidden navigator, a NextBot that plans its routes) is no body
-- to look at, so its mode is never asked its team.
local T = dofile ("tests/harness.lua")

local FLAGS = { FL_NOTARGET = 32 }

local Vec
local Meta = { __sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end }
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Meta) end

-- A body: a player, an NPC or a NextBot, with the flags it has.
local function Body (kind, flags)
	local body = { flags = flags or 0 }
	function body:IsPlayer () return kind == "player" end
	function body:IsNPC () return kind == "npc" end
	function body:IsNextBot () return kind == "nextbot" end
	function body:IsFlagSet (flag) return bit.band (self.flags, flag) ~= 0 end
	function body:EyePos () return Vec (0, 0, 64) end
	function body:WorldSpaceCenter () return Vec (0, 0, 36) end
	return body
end

-- sight loaded again over a world holding nothing yet, its timers run at once, Rust's roster
-- the list kept, each team asked of a host that knows only those given one.
local kept, asked = {}, {}
local function Load ()
	local saved = { timer = timer, IsValid = IsValid, FL_NOTARGET = FL_NOTARGET, engine = nextsoldier.engine,
		host = nextsoldier.host.current }
	timer = { Simple = function (_, fn) fn () end }
	IsValid = function (ent) return ent ~= nil end
	FL_NOTARGET = FLAGS.FL_NOTARGET
	nextsoldier.engine = { SightKeep = function (ent) kept [#kept + 1] = ent end }
	nextsoldier.host.current =
	{
		TeamOf = function (_, ent)
			asked [#asked + 1] = ent
			return 2
		end
	}
	T.WhileLoading (function () T.Include ("nextsoldier/senses/sight.lua") end)
	return function ()
		timer, IsValid, FL_NOTARGET = saved.timer, saved.IsValid, saved.FL_NOTARGET
		nextsoldier.engine, nextsoldier.host.current = saved.engine, saved.host
	end
end

local function Create (ent)
	T.Hooks.OnEntityCreated ["nextsoldier.senses.sight"] (ent)
end

T.test ("a player, an NPC and a NextBot are each kept as they appear, with their team", function ()
	kept, asked = {}, {}
	local restore = Load ()
	local player, npc, bot = Body ("player"), Body ("npc"), Body ("nextbot")
	Create (player)
	Create (npc)
	Create (bot)
	restore ()
	T.eq (#kept,  3, "each kept")
	T.eq (#asked, 3, "each one's team asked")
end)

T.test ("a NextBot marked no one's target is no body to look at", function ()
	kept, asked = {}, {}
	local restore = Load ()
	Create (Body ("nextbot", FLAGS.FL_NOTARGET))
	restore ()
	T.eq (#kept,  0, "not kept")
	T.eq (#asked, 0, "its team never asked")
end)

T.test ("a player is looked at though it is marked no one's target (notarget is the vision's to weigh)", function ()
	kept, asked = {}, {}
	local restore = Load ()
	Create (Body ("player", FLAGS.FL_NOTARGET))
	restore ()
	T.eq (#kept, 1, "kept")
end)

T.finish ()
