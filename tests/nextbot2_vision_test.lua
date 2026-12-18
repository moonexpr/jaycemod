-- nextbot2.vision, after NextBot's IVision: everything a bot perceives, gunfire heard included
-- (HeardLookAt), the vision itself (Vision) and the factions every vision reads (Factions). The
-- bodies every bot's vision may look at are kept as they come and go and told to Rust
-- (engine.AddVisibleBody) with their team. What the engine marks no one's target (FL_NOTARGET: a
-- hidden helper body, a NextBot that only stands in for another) is no body to look at, so its
-- mode is never asked its team.
local T = dofile ("tests/harness.lua")

local FLAGS = { FL_NOTARGET = 32 }

T.test ("nextbot2.vision publishes the vision, the factions and hearing, and no senses collection is left", function ()
	for _, name in ipairs ({ "Vision", "Factions", "HeardLookAt" }) do
		T.eq (type (nextbot2.vision [name]), "function", name)
	end
	T.eq (nextbot2.vision.HEARING_RANGE,     3000, "how far a shot is heard")
	T.eq (nextbot2.vision.HEARING_AIM_REACH, 1000, "how far along an ally's aim it looks")
	T.eq (rawget (nextbot2, "senses"),       nil,  "no senses")
	T.eq (nextbot2.vision.sight,             nil,  "no part sight: it is the module itself")
end)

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

-- vision loaded again over a world holding nothing yet, its timers run at once, Rust's roster
-- the list kept, each team asked of a host that knows only those given one, the factions
-- each is in as the one book every vision reads (engine.SetFactions) holds them.
local kept, asked, book = {}, {}, {}
local function Load ()
	local saved = { timer = timer, IsValid = IsValid, FL_NOTARGET = FL_NOTARGET, engine = nextbot2.engine,
		host = nextbot2.host.current }
	timer = { Simple = function (_, fn) fn () end }
	IsValid = function (ent) return ent ~= nil end
	FL_NOTARGET = FLAGS.FL_NOTARGET
	nextbot2.engine =
	{
		AddVisibleBody = function (ent) kept [#kept + 1] = ent end,
		SetFactions = function (ent, factions) book [ent] = factions end
	}
	nextbot2.host.current =
	{
		TeamOf = function (_, ent)
			asked [#asked + 1] = ent
			return 2
		end,
		PlayerFactions = function () return { "red" } end
	}
	T.WhileLoading (function () T.Include ("nextbot2/vision.lua") end)
	return function ()
		timer, IsValid, FL_NOTARGET = saved.timer, saved.IsValid, saved.FL_NOTARGET
		nextbot2.engine, nextbot2.host.current = saved.engine, saved.host
	end
end

local function Create (ent)
	T.Hooks.OnEntityCreated ["nextbot2.vision"] (ent)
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

T.test ("the factions each body is in are put in the book: a player's its mode's, another's its own", function ()
	kept, asked, book = {}, {}, {}
	local restore = Load ()
	local player, npc, plain = Body ("player"), Body ("npc"), Body ("npc")
	function npc:GetFactions () return { "combine" } end
	Create (player)
	Create (npc)
	Create (plain)
	restore ()
	T.eq (book [player] and book [player] [1], "red",     "the player's, as its mode says")
	T.eq (book [npc] and book [npc] [1],       "combine", "the NPC's own")
	T.eq (book [plain],                        nil,       "one with no factions is in none")
end)

T.test ("a bot on base_nextbot2 writes its own factions (its vision's Join), so they are not put in for it", function ()
	kept, asked, book = {}, {}, {}
	local restore = Load ()
	local bot = Body ("nextbot")
	function bot:GetFactions () return { "combine" } end
	nextbot2.bots [bot] = true
	Create (bot)
	nextbot2.bots [bot] = nil
	restore ()
	T.eq (book [bot], nil, "left to its vision")
end)

T.test ("a vision is made of every key its host's sight gives, so Rust refuses one it does not know", function ()
	local restore = Load ()
	local made
	nextbot2.engine.SetupVision = function (bot, host) made = host return "vision" end
	local Vision = nextbot2.vision
	local ok = pcall (Vision.Vision, "bot", { range = 100, defaultDisposition = 1, colour = 2 })
	restore ()
	T.eq (ok,                      true, "made")
	T.eq (made.range,              100,  "range")
	T.eq (made.defaultDisposition, 1,    "a disposition")
	T.eq (made.colour,             2,    "and one it does not know, for Rust to refuse")
	T.eq (made.opinion,            nil,  "no opinion: the vision never calls into Lua")
	T.eq (made.world,              nil,  "no world: the bodies are the engine's roster")
end)

T.finish ()
