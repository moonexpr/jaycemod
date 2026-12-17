local T = dofile ("tests/harness.lua")

-- ShouldAttack and ShouldPickUp as an action answers them: the engine asks them through its
-- IContextualQuery slots (gmsv_nextbot2's should_attack and should_pick_up) and hands the hook
-- the entity known and where it was last known, or the item; the Lua twin (generator.state_chart's
-- Behavior) asks the same hooks with what its caller passes. An answer is Action.ANSWER_YES or
-- ANSWER_NO; nil or ANSWER_UNDEFINED leaves the question to the next action out.
local Action = nextbot2.behavior.action
local Behavior = nextbot2.behavior
local StateChart = generator.state_chart
local YES, NO, UNDEFINED = Action.ANSWER_YES, Action.ANSWER_NO, Action.ANSWER_UNDEFINED

-- What an action was asked, and the answers it gives: an inner one held by an outer one.
local asked = {}
local answers = { inner = {}, outer = {} }

local function Answering (name, which)
	local class = Action.Extend (name)
	function class:ShouldAttack (me, them, pos)
		asked [#asked + 1] = { which, "ShouldAttack", them, pos }
		return answers [which].ShouldAttack
	end
	function class:ShouldPickUp (me, item)
		asked [#asked + 1] = { which, "ShouldPickUp", item }
		return answers [which].ShouldPickUp
	end
	return class
end

local Inner = Answering ("QueriesTestInner", "inner")
local Outer = Answering ("QueriesTestOuter", "outer")
function Outer:InitialContainedAction () return Inner:New () end

-- A bot running Outer over Inner, its answers as given, nothing asked yet.
local function Running (inner, outer)
	answers.inner, answers.outer = inner, outer
	local me = {}
	local machine = StateChart.Behavior:New (Outer:New ())
	machine:Update (me, 0.1)
	asked = {}
	return function (name, ...) return machine:Query (me, name, ...) end
end

local ENEMY, POS, ITEM = { name = "enemy" }, { x = 1, y = 2, z = 3 }, { name = "item" }

-- Whether the `at`th question asked was `expected`'s: which action, the query and its arguments.
local function Asked (at, expected, what)
	local question = asked [at] or {}
	for i = 1, 4 do T.eq (question [i], expected [i], (what or "asked") .. " " .. at .. "." .. i) end
end

T.test ("both are queries a bot asks, yes or no", function ()
	for _, list in ipairs ({ Behavior.QUERIES, Behavior.YES_NO_QUERIES }) do
		local names = {}
		for _, name in ipairs (list) do names [name] = true end
		T.eq (names.ShouldAttack, true, "ShouldAttack")
		T.eq (names.ShouldPickUp, true, "ShouldPickUp")
	end
end)

T.test ("the answers are the engine's QueryResultType", function ()
	-- gmsv_nextbot2's query_result passes 0 and 1 on and takes anything else as no opinion
	T.eq (NO,        0, "no")
	T.eq (YES,       1, "yes")
	T.eq (UNDEFINED, 2, "no opinion")
end)

T.test ("ShouldAttack is answered innermost first, with the entity and where it was last known", function ()
	local Ask = Running ({ ShouldAttack = YES }, { ShouldAttack = NO })
	T.eq (Ask ("ShouldAttack", ENEMY, POS), YES)
	T.eq (#asked, 1, "the outer one is not asked")
	Asked (1, { "inner", "ShouldAttack", ENEMY, POS })
end)

T.test ("no opinion, nil or undefined, leaves ShouldAttack to the next action out", function ()
	for _, none in ipairs ({ false, UNDEFINED }) do
		local Ask = Running ({ ShouldAttack = none or nil }, { ShouldAttack = NO })
		T.eq (Ask ("ShouldAttack", ENEMY, POS), NO, tostring (none))
		Asked (2, { "outer", "ShouldAttack", ENEMY, POS }, "the outer one told the same")
	end
end)

T.test ("ShouldPickUp is answered with the item, no as well as yes", function ()
	local Ask = Running ({}, { ShouldPickUp = NO })
	T.eq (Ask ("ShouldPickUp", ITEM), NO)
	Asked (1, { "inner", "ShouldPickUp", ITEM })
	Asked (2, { "outer", "ShouldPickUp", ITEM })
end)

T.test ("with no action answering, the question stays undefined", function ()
	local Ask = Running ({}, {})
	T.eq (Ask ("ShouldPickUp", ITEM), UNDEFINED)
	T.eq (Ask ("ShouldAttack", nil, POS), UNDEFINED, "an entity gone is nil")
end)

T.finish ()
