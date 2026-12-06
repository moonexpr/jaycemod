-- game_manager: the games a gamemode can play, classes registered as
-- player_manager's are, from the files of its gamerules/ folder.
local T = dofile ("tests/harness.lua")

local published
baseclass = { Set = function (name, tab) published [name] = tab end }
GetGlobal2String = function (_, default) return default end

-- The library starts empty, as it does on each map.
local function Fresh ()
	published = {}
	package.loaded.game_manager, game_manager = nil, nil
	dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/game_manager.lua")
	return package.loaded.game_manager
end

local function Game (applies, fields)
	local game = fields or {}
	function game:Applies () return applies end
	return game
end

local function ErrorOf (fn)
	local ok, err = pcall (fn)
	assert (not ok, "expected an error")
	return tostring (err)
end

local function Has (text, part, what)
	T.eq (text:find (part, 1, true) ~= nil, true, what)
end

T.test ("the current scenario's rules are those of every game being played", function ()
	local Games = Fresh ()
	local function Rules (rules) return function () return rules end end
	Games.RegisterClass ("game_ctf",         Game (true, { GetRules = Rules ({ FlagScores = false }) }))
	Games.RegisterClass ("game_elimination", Game (true, { GetRules = Rules ({}) }))
	Games.RegisterClass ("game_koth",        Game (false, { GetRules = Rules ({ HillTime = 1 }) }))
	local rules = Games.GetCurrentScenario ():GetRules ()
	T.eq (rules.FlagScores, false, "a game's")
	T.eq (rules.HillTime,   nil,   "a game not played")
	T.eq (rules.Missing,    nil,   "what no game says")
end)

T.test ("a registered class is found by its name", function ()
	local Games = Fresh ()
	local payload = Game (true)
	Games.RegisterClass ("game_payload", payload)
	T.eq (Games.GetClass ("game_payload"), payload, "its table")
	T.eq (Games.GetClass ("game_koth"),    nil,     "another name")
end)

T.test ("a class is published to baseclass, for DEFINE_BASECLASS", function ()
	local Games = Fresh ()
	local payload = Game (true)
	Games.RegisterClass ("game_payload", payload)
	T.eq (published.game_payload, payload, "published")
end)

T.test ("a class reads what it lacks from its base", function ()
	local Games = Fresh ()
	Games.RegisterClass ("game_default", Game (false, { Label = "base" }))
	local payload = {}
	Games.RegisterClass ("game_payload", payload, "game_default")
	T.eq (payload.Label, "base", "inherited")
end)

T.test ("a class sees its base replaced by a derived gamemode", function ()
	local Games = Fresh ()
	Games.RegisterClass ("game_points", Game (true, { Label = "sandcastle" }))
	local payload = {}
	Games.RegisterClass ("game_payload", payload, "game_points")
	Games.RegisterClass ("game_points", Game (true, { Label = "wetsands" }))
	T.eq (payload.Label, "wetsands", "the replacement")
end)

T.test ("deriving from an unknown class is refused, naming both", function ()
	local Games = Fresh ()
	local err = ErrorOf (function () Games.RegisterClass ("game_payload", Game (true), "game_nope") end)
	Has (err, "game_payload", "the class")
	Has (err, "game_nope",    "the base")
end)

T.test ("a class that cannot say when it is played is refused, by name", function ()
	local Games = Fresh ()
	Has (ErrorOf (function () Games.RegisterClass ("game_payload", {}) end), "game_payload", "names it")
end)

T.test ("a name registered again replaces the class", function ()
	local Games = Fresh ()
	local derived = Game (true)
	Games.RegisterClass ("game_payload", Game (true))
	Games.RegisterClass ("game_payload", derived)
	T.eq (Games.GetClass ("game_payload"), derived, "the later one")
	T.eq (#Games.Active (),                1,       "one class under the name")
end)

T.test ("only the classes this map plays are active, in name order", function ()
	local Games = Fresh ()
	Games.RegisterClass ("game_koth",    Game (true))
	Games.RegisterClass ("game_payload", Game (false))
	Games.RegisterClass ("game_ctf",     Game (true))
	local active = Games.Active ()
	T.eq (#active,    2,           "two apply")
	T.eq (active [1], "game_ctf",  "ctf first")
	T.eq (active [2], "game_koth", "koth next")
end)

T.test ("RunClass calls the method on the class and returns its values", function ()
	local Games = Fresh ()
	Games.RegisterClass ("game_payload", Game (true, { Double = function (self, n) return n * 2, self end }))
	local doubled, class = Games.RunClass ("game_payload", "Double", 4)
	T.eq (doubled, 8,                               "its value")
	T.eq (class,   Games.GetClass ("game_payload"), "called on the class")
end)

T.test ("RunClass refuses a class or method that is not there", function ()
	local Games = Fresh ()
	Games.RegisterClass ("game_payload", Game (true))
	Has (ErrorOf (function () Games.RunClass ("game_koth", "Standing") end),    "game_koth", "the class")
	Has (ErrorOf (function () Games.RunClass ("game_payload", "Standing") end), "Standing",  "the method")
end)

T.test ("RunActive runs a method on each class this map plays, and only those", function ()
	local Games = Fresh ()
	local function Adds (key)
		return { Standing = function (_, objective) objective [key] = true end }
	end
	Games.RegisterClass ("game_ctf",     Game (true, Adds ("captures")))
	Games.RegisterClass ("game_points",  Game (true, Adds ("points")))
	Games.RegisterClass ("game_payload", Game (false, Adds ("carts")))
	local objective = {}
	Games.RunActive ("Standing", objective)
	T.eq (objective.captures, true, "ctf's part")
	T.eq (objective.points,   true, "the points' part")
	T.eq (objective.carts,    nil,  "not the one this map does not play")
end)

-- An entity as the grenade tracking sees it: its class, and whether it is still there.
local function Entity (class)
	local ent = { valid = true }
	function ent:GetClass () return class end
	function ent:IsValid () return self.valid end
	return ent
end

local function Tracked (Games)
	local found = {}
	for grenade in Games.Grenades () do found [#found + 1] = grenade end
	return found
end

T.test ("HL2's, CS:S's and Black Mesa's grenades and mines are known as grenades from the start", function ()
	local Games = Fresh ()
	local KNOWN =
	{
		"npc_grenade_frag", "grenade_ar2", "npc_satchel", "npc_tripmine",
		"hegrenade_projectile", "flashbang_projectile", "smokegrenade_projectile",
		"npc_grenade_frag_mesa", "bmesa_mp5_grenade", "bmesa_satchel", "bmesa_tripmine"
	}
	for _, class in ipairs (KNOWN) do T.eq (Games.IsGrenade (class), true, class) end
	T.eq (Games.IsGrenade ("prop_physics"), false, "a prop")
	T.eq (Games.IsGrenade ("rpg_missile"),  false, "a rocket")
end)

T.test ("a class registered as a grenade is one", function ()
	local Games = Fresh ()
	Games.RegisterGrenade ("ent_projectile_pipe")
	T.eq (Games.IsGrenade ("ent_projectile_pipe"), true, "registered")
end)

T.test ("the live grenades are those tracked, and only grenades", function ()
	local Games = Fresh ()
	local frag, prop = Entity ("npc_grenade_frag"), Entity ("prop_physics")
	Games.Track (frag)
	Games.Track (prop)
	local found = Tracked (Games)
	T.eq (#found,    1,    "one")
	T.eq (found [1], frag, "the grenade")
end)

T.test ("a grenade removed, or no longer valid, is not live", function ()
	local Games = Fresh ()
	local frag, mine = Entity ("npc_grenade_frag"), Entity ("npc_tripmine")
	Games.Track (frag)
	Games.Track (mine)
	Games.Forget (frag)
	T.eq (#Tracked (Games), 1, "the removed one forgotten")
	mine.valid = false
	T.eq (#Tracked (Games), 0, "the invalid one skipped")
end)

T.finish ()
