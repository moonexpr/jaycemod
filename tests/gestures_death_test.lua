-- The gesture of death: a player's death scream, and a crit's canned death (Sandcastle's base gamemode).
local T = dofile ("tests/harness.lua")

-- Loaded as shared.lua loads it, in neither realm: the rules, on the classes it registers.
local registered = {}
local chunk      = assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/gamemode/gestures/death.lua"))
local gesture    = { Register = function (name, class) registered [name] = class end }
setfenv (chunk, setmetatable ({ gesture = gesture }, { __index = _G }))
chunk ()
local Death = registered.player_death

T.test ("the tuning is defined", function ()
	T.defined (Death.LEVEL,      "LEVEL")
	T.defined (Death.BODY_LIFE,  "BODY_LIFE")
	T.defined (Death.MAX_BODIES, "MAX_BODIES")
end)

T.test ("a crit's death is one of the player model's deaths, drawn by the caller; any other is none", function ()
	local drawn = {}
	for index = 1, #Death.DEATHS do
		drawn [index] = Death.Canned (true, function (low, high)
			T.eq (low == 1 and high == #Death.DEATHS, true, "draws from the list")

			return index
		end)
	end
	T.eq (table.concat (drawn, " "),                      table.concat (Death.DEATHS, " "), "each death drawable")
	T.eq (Death.Canned (false, function () return 1 end), nil,                              "not a crit")
end)

T.test ("a death's line is one of its voice's, drawn by the caller; a body with no voice of the gesture's says none", function ()
	local voice = { death = { "first.wav", "second.wav" } }
	T.eq (Death.DeathLine (voice, function (low, high) return high end),      "second.wav", "drawn from its deaths")
	T.eq (Death.DeathLine (nil, function () error ("drew for no voice") end), nil,          "voiced elsewhere: none")
end)

T.test ("a body is canned only when it leaves one", function ()
	T.eq (Death.LeavesBody (false, false), true,  "a plain death")
	T.eq (Death.LeavesBody (true, false),  false, "dissolving")
	T.eq (Death.LeavesBody (false, true),  false, "no ragdoll asked")
end)

T.test ("a blast or a hard impact bursts the body, unless the damage says never to gib", function ()
	T.eq (Death.Manner (true, false, false),  Death.BLAST,  "a blast")
	T.eq (Death.Manner (false, true, false),  Death.IMPACT, "a hard impact: crushed, a fall, a vehicle")
	T.eq (Death.Manner (true, true, false),   Death.BLAST,  "a blast that also crushes is a blast")
	T.eq (Death.Manner (false, false, false), nil,          "any other death leaves the body whole")
	T.eq (Death.Manner (true, false, true),   nil,          "never gib")
	T.eq (Death.Manner (false, true, true),   nil,          "never gib")
	T.eq (Death.BLAST ~= Death.IMPACT,        true,         "the manners tell apart: they are the effect's flags")
end)

T.test ("a burst body is not canned and leaves none", function ()
	T.eq (Death.Canned (true, function () return 1 end, Death.BLAST), nil,              "a crit's blast bursts")
	T.eq (Death.Canned (true, function () return 1 end, nil),         Death.DEATHS [1], "a crit otherwise canned")
	T.eq (Death.LeavesBody (false, false, Death.IMPACT),              false,            "burst: no body")
	T.eq (Death.LeavesBody (false, false, nil),                       true,             "whole")
end)

T.test ("a canned body's cycle runs 0..1 over its length and holds at the end", function ()
	T.eq (Death.Cycle (0, 2), 0,   "start")
	T.eq (Death.Cycle (1, 2), 0.5, "half")
	T.eq (Death.Cycle (3, 2), 1,   "held")
end)

T.finish ()
