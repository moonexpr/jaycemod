-- The bodies' spatial queries: base_nextbot2's ENT:CanReach, GetTravelDistance,
-- GetReachableAreas, GetNearestReachableArea, and base_nextbot_player's the same with the player
-- as me, each priced by the body's own spec for a route it takes (nextbot2.world.travel over the
-- binary's walk). Over a fake of the walk.
local T = dofile ("tests/harness.lua")
local Travel = nextbot2.world.travel
local Move = nextbot2.locomotion.move
local Player = nextbot2.player

-- The walk every query of these tests asks: what it was asked, the cost it answers.
local asked = {}
local function Fake ()
	asked = {}
	return Travel.New (
		{
			Travel = function (start, bot, query, spec)
				asked [#asked + 1] = { bot = bot, query = query, spec = spec }
				if query.goal then return 120 end
				if query.near then return 7, 30, 12 end
				return { [1] = 0, [7] = 30 }
			end,
			AreaNear = function (p) return { id = 1 } end,
			AreaById = function (id) return { id = id } end
		}
	)
end
Travel.Default = function () return Fake () end

local GOAL = { x = 300, y = 0, z = 0 }

-------------------------------------------------------------------------------
-- base_nextbot2

local TRAVEL = T.ADDON_TREES.nextbot2 .. "entities/base_nextbot2/behavior/sv_travel.lua"
local ENT = T.LoadEntity (TRAVEL, setmetatable ({}, { __index = _G }))
ENT.Routes = { [Move.DEFAULT_ROUTE] = true, retreat = true }
function ENT:GetPos () return { x = 0, y = 0, z = 0 } end
function ENT:GetNativePathSpec (bound, links, route) return { route = route } end

local function Bot (fields)
	local bot = setmetatable (fields or {}, { __index = ENT })
	return bot
end

T.test ("a NextBot's queries are priced by its native spec for the route asked", function ()
	local bot = Bot ()
	T.eq (bot:GetTravelDistance (GOAL),    120,                "its cost")
	T.eq (asked [1].spec.route,            Move.DEFAULT_ROUTE, "its default route")
	T.eq (asked [1].bot,                   bot,                "for itself")
	T.eq (bot:CanReach (GOAL, "retreat"),  true,               "reachable")
	T.eq (asked [1].spec.route,            "retreat",          "on the route asked")
	T.eq (bot:GetReachableAreas (100) [7], 30,                 "the areas within a walk")
	local area, cost, away = bot:GetNearestReachableArea (GOAL, 500)
	T.eq (area.id,               7,   "the nearest area")
	T.eq (cost,                  30,  "its cost")
	T.eq (away,                  12,  "how far")
	T.eq (asked [1].query.range, 500, "within the range")
end)

T.test ("a route it does not take is refused", function ()
	T.eq (pcall (ENT.CanReach, Bot (), GOAL, "nowhere"), false, "refused")
end)

T.test ("a NextBot priced in Lua (GetLinkCost) is refused: the walk cannot price its links", function ()
	local bot = Bot ()
	bot.GetNativePathSpec = function () return nil end
	local ok, why = pcall (ENT.GetTravelDistance, bot, GOAL)
	T.eq (ok,                                                  false, "refused")
	T.eq (tostring (why):find ("GetLinkCost", 1, true) ~= nil, true,  "saying why")
end)

-------------------------------------------------------------------------------
-- base_nextbot_player

local class = Player.Get (Player.ROOT_CLASS)

local function InputController ()
	local routes = { [Move.DEFAULT_ROUTE] = true, retreat = true }
	local inputController = setmetatable ({ Routes = routes }, { __index = class })
	inputController.GetPathSpec = function (_, _, route) return { route = route } end
	inputController.GetPricedAnnotations = function () return "annotations" end
	return inputController
end

local ME = { GetPos = function () return { x = 0, y = 0, z = 0 } end }

T.test ("a bot player's queries are priced by its path spec with its annotations", function ()
	local inputController = InputController ()
	T.eq (inputController:GetTravelDistance (ME, GOAL, "retreat"),      120, "its cost")
	T.eq (asked [1].bot,                                                ME, "for the player")
	T.eq (asked [1].spec.route,                                         "retreat", "its route's spec")
	T.eq (asked [1].spec.annotations,                                   "annotations", "with what binds it")
	T.eq (inputController:CanReach (ME, GOAL),                          true, "reachable")
	T.eq (inputController:GetReachableAreas (ME, 100) [1],              0, "its own area")
	T.eq (inputController:GetNearestReachableArea (ME, GOAL).id,        7, "the nearest")
	T.eq (pcall (class.CanReach, inputController, ME, GOAL, "nowhere"), false, "a route it does not take refused")
end)

-------------------------------------------------------------------------------
-- The paths each follows: its locomotion's, then each action's self.path on the engine's stacks

local function Path () return { IsValid = function () return true end } end

local function WithEngine (main, group, run)
	local saved = nextbot2.engine
	nextbot2.engine =
	{
		Stack = function () return main end,
		GroupStack = group and function () return group end
	}
	local ok, why = pcall (run)
	nextbot2.engine = saved
	if not ok then error (why, 0) end
end

T.test ("a NextBot's paths are its locomotion's, then its actions' on both its stacks", function ()
	local walk, chase, muster = Path (), Path (), Path ()
	local bot = Bot ()
	bot.GetPath = function () return walk end
	local main = { { name = "Chase", action = { path = chase } } }
	local legs = { { name = "LegsMuster", action = { path = muster } } }
	WithEngine (main, legs, function ()
		local paths = bot:GetPaths ()
		T.eq (#paths,          3,            "all three")
		T.eq (paths [1].owner, "locomotion", "its locomotion's first")
		T.eq (paths [2].path,  chase,        "its main stack's")
		T.eq (paths [3].owner, "LegsMuster", "then its legs'")
	end)
end)

T.test ("with no engine, a NextBot's paths are its locomotion's alone", function ()
	local walk = Path ()
	local bot = Bot ()
	bot.GetPath = function () return walk end
	WithEngine (nil, nil, function ()
		nextbot2.engine = nil
		T.eq (#bot:GetPaths (), 1, "its own")
	end)
end)

T.test ("a bot player's paths are its kept move's, then its actions'", function ()
	local walk, flank = Path (), Path ()
	local inputController = InputController ()
	inputController.state = { moving = { path = walk } }
	WithEngine ({ { name = "Flank", action = { path = flank } } }, nil, function ()
		local paths = inputController:GetPaths (ME)
		T.eq (#paths,          2,       "both")
		T.eq (paths [1].path,  walk,    "its move's first")
		T.eq (paths [2].owner, "Flank", "then its action's")
	end)
	inputController.state = {}
	WithEngine ({}, nil, function ()
		T.eq (#inputController:GetPaths (ME), 0, "none while it keeps no move")
	end)
end)

T.finish ()
