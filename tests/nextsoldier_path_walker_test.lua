-- nextsoldier.locomotion.path_walker: a path strategy's model (its WalkerModel(limits, bot))
-- as a pricer of NextBot2's paths. Its Lua twin, Price, gives every model the very double its
-- strategy's Cost gives, step for step, over steps chosen to sit on every boundary the costs
-- test (a rise of exactly a step, a jump, a drop; each room; each attribute; penalised or not).
-- New gives a path spec its two fields: the handle of the walker the binary registered with
-- NextBot2 (nextsoldier.engine.CreatePathWalker) and the twin PricedInLua prices by. A
-- malformed model is refused by the field's name, by the binary and by the twin alike.
local T = dofile ("tests/harness.lua")
local Engine = T.NextSoldierEngine ()
local PathWalker = nextsoldier.locomotion.path_walker
local Path = nextsoldier.locomotion.path_walker
local Ground = nextsoldier.locomotion.path_ground
local Scatter = nextsoldier.locomotion.path_scatter
local TFBot = nextsoldier.locomotion.path_tfbot
local HL2 = nextsoldier.locomotion.path_hl2
local Lanes = wartactics.lanes

local STEPS = 4000

-- A fixed linear congruential sequence: the same steps every run.
local function Sequence (seed)
	local x = seed
	return function (n)
		x = (x * 1103515245 + 12345) % 2147483648
		return x % n
	end
end

local function Pick (next, list) return list [next (#list) + 1] end

local LIMITS =
{
	HL2.LIMITS,
	HL2.SOLDIER_LIMITS,
	{ stepHeight = 18, jumpHeight = 66, deathDropHeight = 400 }
}

local function Rises (limits)
	return { 0, 5.25, limits.stepHeight - 0.5, limits.stepHeight, limits.stepHeight + 0.25,
		limits.jumpHeight - 0.5, limits.jumpHeight, -limits.deathDropHeight, -limits.deathDropHeight - 0.5, -37.75 }
end

local function Bot (next)
	return
	{
		entIndex = next (64) + 1,
		now = next (100000) / 7,
		team = Pick (next, { 2, 3, nil }),
		route = Pick (next, { TFBot.DEFAULT_ROUTE, TFBot.FASTEST_ROUTE, nil }),
		miniBoss = next (4) == 0,
		roundWon = next (3) == 0,
		winningTeam = Pick (next, { 2, 3, nil }),
		penalized = { [7] = true, [11] = true }
	}
end

local function Step (next, limits)
	local distance = Pick (next, { 0, 1, 37.5, 100, 251.125 }) + next (1000) / 8
	return
	{
		hasFrom = true,
		traversable = next (8) ~= 0,
		ladderLength = nil,
		length = distance,
		centerDistance = distance,
		heightChange = Pick (next, Rises (limits)),
		fromCostSoFar = next (100000) / 3,
		areaId = Pick (next, { 7, 11, 12, 1999, next (5000) + 1 }),
		spawnRoomTeam = Pick (next, { 0, 0, 2, 3 }),
		attributes = Pick (next, { 0, 1, 2, 3, 0x80 })
	}
end

local STRATEGIES =
{
	{ "ground", Ground },
	{ "scatter", Scatter },
	{ "tfbot", TFBot },
	{ "hl2", HL2 },
	{ "lanes", Lanes.PenalizedStrategy (HL2) }
}

-- The step a walker prices, as the strategy's step gives it (the lanes' areas are its model's).
local function WalkerStep (step)
	return
	{
		traversable = step.traversable,
		room = step.spawnRoomTeam,
		attributes = step.attributes,
		distance = step.centerDistance,
		rise = step.heightChange,
		soFar = step.fromCostSoFar,
		areaId = step.areaId,
		ladder = false
	}
end

for i, entry in ipairs (STRATEGIES) do
	local name, strategy = entry [1], entry [2]
	T.test ("Price gives " .. name .. "'s model the double its Cost gives, step for step", function ()
		local next = Sequence (i * 104729)
		local mismatches, impassable, first = 0, 0, nil
		for _ = 1, STEPS do
			local limits, bot = Pick (next, LIMITS), Bot (next)
			local step = Step (next, limits)
			local lua = strategy.StepCost (step, limits, bot)
			local priced = PathWalker.Price (strategy.WalkerModel (limits, bot), WalkerStep (step))
			if lua == Path.IMPASSABLE then impassable = impassable + 1 end
			if lua ~= priced then
				mismatches = mismatches + 1
				first = first
					or string.format ("area %d rise %s: Cost %.17g, Price %.17g", step.areaId, step.heightChange, lua, priced)
			end
		end
		T.eq (first,                                 nil,  name .. ": first mismatch")
		T.eq (mismatches,                            0,    name .. ": mismatches")
		T.eq (impassable > 0 and impassable < STEPS, true, name .. ": the steps reach both answers")
	end)
end

T.test ("Price refuses a ladder to a walker that climbs none", function ()
	local step =
	{
		traversable = true,
		room = 0,
		attributes = 0,
		distance = 100,
		rise = 0,
		soFar = 50,
		areaId = 7,
		ladder = true
	}
	local bot = { entIndex = 1, now = 0 }
	T.eq (PathWalker.Price (HL2.WalkerModel (HL2.LIMITS, bot), step),         Path.IMPASSABLE, "an engine NPC")
	T.eq (PathWalker.Price (HL2.WalkerModel (HL2.SOLDIER_LIMITS, bot), step), 150,             "a soldier")
end)

local STEP =
{
	traversable = true,
	room = 0,
	attributes = 0,
	distance = 100,
	rise = 0,
	soFar = 50,
	areaId = 7,
	ladder = false
}

-- Each malformed model, and the field its refusal names.
local MALFORMED =
{
	{ "jumpScaled", { stepHeight = 18, jumpHeight = 56, deathDropHeight = 100 } },
	{ "jumpAdded", { stepHeight = 18, jumpHeight = 56, deathDropHeight = 100, jumpScaled = 2, jumpAdded = 1 } },
	{ "stepHeight", { jumpHeight = 56, deathDropHeight = 100, jumpScaled = 2 } },
	{ "deathDropHeight", { stepHeight = 18, jumpHeight = 56, deathDropHeight = "far", jumpScaled = 2 } },
	{ "lanePenalty", { stepHeight = 18, jumpHeight = 56, deathDropHeight = 100, jumpScaled = 2, lanePenalty = "4" } },
	{ "team", { stepHeight = 18, jumpHeight = 56, deathDropHeight = 100, jumpScaled = 2, rooms = true, team = "red" } },
	{ "entIndex", { stepHeight = 18, jumpHeight = 56, deathDropHeight = 100, jumpScaled = 2, scatter = true, now = 1 } },
	{ "penalized", { stepHeight = 18, jumpHeight = 56, deathDropHeight = 100, jumpScaled = 2, penalized = 7 } }
}

T.test ("the binary refuses a malformed model by the field's name, and anything but a table", function ()
	T.eq (type (Engine.CreatePathWalker), "function", "nextsoldier.engine.CreatePathWalker")
	T.eq (Engine.CreatePathWalkerRefused, nil,        "NextBot2's path pricers were found")
	for _, case in ipairs (MALFORMED) do
		local ok, why = pcall (Engine.CreatePathWalker, case [2])
		T.eq (ok,                                                       false, case [1])
		T.eq (tostring (why):find (case [1], 1, true) ~= nil,           true,  case [1] .. ": " .. tostring (why))
		T.eq (tostring (why):find ("CreatePathWalker", 1, true) ~= nil, true,  "names the constructor")
	end
	local ok, why = pcall (Engine.CreatePathWalker, 3)
	T.eq (ok,                                              false, "a number")
	T.eq (tostring (why):find ("a table", 1, true) ~= nil, true,  tostring (why))
end)

T.test ("the twin refuses each malformed model the binary refuses, by the same name", function ()
	for _, case in ipairs (MALFORMED) do
		local makers =
		{
			Price = function (model) return PathWalker.Price (model, STEP) end,
			New = PathWalker.New,
			NewPricer = PathWalker.NewPricer
		}
		for what, make in pairs (makers) do
			local ok, why = pcall (make, case [2])
			T.eq (ok,                                             false, what .. ": " .. case [1])
			T.eq (tostring (why):find (case [1], 1, true) ~= nil, true,  what .. ": " .. tostring (why))
		end
	end
	local ok, why = pcall (PathWalker.New, 3)
	T.eq (ok,                                              false, "a number")
	T.eq (tostring (why):find ("a table", 1, true) ~= nil, true,  tostring (why))
end)

local SOLDIER = { entIndex = 3, now = 25, team = 2, route = TFBot.DEFAULT_ROUTE, miniBoss = false }

T.test ("New gives a spec's two fields: the binary's handle and the twin that prices as Price does", function ()
	local saved = nextsoldier.engine
	nextsoldier.engine = Engine
	local model = HL2.WalkerModel (HL2.SOLDIER_LIMITS, SOLDIER)
	local handle, twin = PathWalker.New (model)
	nextsoldier.engine = saved
	T.eq (type (handle),   "userdata", "the handle")
	T.eq (twin.attributes, true,       "HL2's rule reads an area's attributes")
	T.eq (twin.Price (STEP), PathWalker.Price (model, STEP))
	T.eq (twin.Price (STEP) > STEP.soFar, true, "priced")
	local up = setmetatable ({ rise = HL2.SOLDIER_LIMITS.stepHeight }, { __index = STEP })
	T.eq (twin.Price (up), PathWalker.Price (model, up), "a jump up")
	local _, ground = PathWalker.New (Ground.WalkerModel (HL2.SOLDIER_LIMITS, SOLDIER))
	T.eq (ground.attributes, false, "the ground's reads none")
end)

T.test ("with no binary, New gives the twin alone", function ()
	local saved = nextsoldier.engine
	nextsoldier.engine = nil
	local model = HL2.WalkerModel (HL2.SOLDIER_LIMITS, SOLDIER)
	local handle, twin = PathWalker.New (model)
	nextsoldier.engine = saved
	T.eq (handle, nil, "no handle")
	T.eq (twin.Price (STEP), PathWalker.Price (model, STEP))
end)

T.test ("a binary that could not find NextBot2's path pricers refuses New with its reason", function ()
	local saved = nextsoldier.engine
	nextsoldier.engine = { CreatePathWalkerRefused = "no NextBot2 path pricers in the registry" }
	local ok, why = pcall (PathWalker.New, HL2.WalkerModel (HL2.SOLDIER_LIMITS, SOLDIER))
	nextsoldier.engine = saved
	T.eq (ok, false)
	T.eq (tostring (why):find ("no NextBot2 path pricers", 1, true) ~= nil, true, tostring (why))
end)

-- A search's step, as graph.meshsearch hands it to a pricer: the area's mark where a walker
-- reads its spawn room.
local SEARCH_STEP = { traversable = true, mark = 0, attributes = 0, distance = 100, rise = 0, soFar = 50, areaId = 7, ladder = false }

T.test ("with no binary, NewPricer gives a function pricing as Price does, an area's mark its room", function ()
	local saved = nextsoldier.engine
	nextsoldier.engine = nil
	local model = HL2.WalkerModel (HL2.SOLDIER_LIMITS, SOLDIER)
	local pricer = PathWalker.NewPricer (model)
	nextsoldier.engine = saved
	T.eq (type (pricer),        "function",                     "the twin, called as a pricer")
	T.eq (pricer (SEARCH_STEP), PathWalker.Price (model, STEP), "a step")
	local theirs = setmetatable ({ mark = 3 }, { __index = SEARCH_STEP })
	T.eq (pricer (theirs), Path.IMPASSABLE, "the enemy's room, by the area's mark")
	local ours = setmetatable ({ mark = 2 }, { __index = SEARCH_STEP })
	T.eq (pricer (ours), PathWalker.Price (model, STEP), "its own")
end)

T.test ("a pricer of a lane's model costs more into the areas the model penalises", function ()
	local saved = nextsoldier.engine
	nextsoldier.engine = nil
	local bot = { entIndex = 3, now = 25, team = 2, route = TFBot.FASTEST_ROUTE, penalized = { [7] = true } }
	local plain = PathWalker.NewPricer (HL2.WalkerModel (HL2.SOLDIER_LIMITS, bot)) (SEARCH_STEP)
	local pricer = PathWalker.NewPricer (Lanes.PenalizedStrategy (HL2).WalkerModel (HL2.SOLDIER_LIMITS, bot))
	nextsoldier.engine = saved
	T.eq (pricer (SEARCH_STEP), 50 + (plain - 50) * Lanes.LANE_PENALTY, "into a lane's area")
	local off = setmetatable ({ areaId = 8 }, { __index = SEARCH_STEP })
	T.eq (pricer (off), plain, "off every lane")
end)

T.test ("a binary that found foundation's pricers gives NewPricer its handle", function ()
	local saved = nextsoldier.engine
	local made, handle = {}, newproxy () -- the binary's handle, a userdata
	nextsoldier.engine =
	{
		CreateSearchWalker = function (model)
			made [#made + 1] = model
			return handle
		end
	}
	local model = HL2.WalkerModel (HL2.SOLDIER_LIMITS, SOLDIER)
	local pricer = PathWalker.NewPricer (model)
	nextsoldier.engine = saved
	T.eq (pricer,   handle, "what the binary registered")
	T.eq (made [1], model,  "of the model")
end)

T.finish ()
