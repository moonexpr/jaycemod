-- nextbot2.body.attention: what a head attends to, in both twins (the Lua one in the first
-- pass, the binary's in the second). Track, Forget and Focus are its primitives; Valve's
-- IAttention verbs stand on them: AttendTo, Disregard, IsAwareOf, AwareFor, by SIGNIFICANCE.
-- It ranks, and hands the head's one arbiter (the binary's nb_body::look) a point with one of
-- look's own priorities: LookRequest.
local T = dofile ("tests/harness.lua")
local Attention = nextbot2.body.attention
local SIGNIFICANCE = Attention.SIGNIFICANCE

local FRIEND, STRANGER, THREAT = 1, 2, 3
local LOW, HIGH = 0, 3
local FOREVER = 1e9

local function Refused (fn, ...)
	local ok, err = pcall (fn, ...)
	T.eq (ok, false, "refused")

	return tostring (err)
end

local function Says (message, words, what)
	T.eq (message:find (words, 1, true) ~= nil, true, (what or words) .. ", not: " .. message)
end

T.test ("Track, Forget and Focus: a request is looked at where it is, for its lifetime", function ()
	local attention = Attention.New ()
	T.eq (attention:Focus (0), nil, "nothing asked")
	attention:Track (0, FRIEND, 100, 20, 3, LOW, 3)
	local key, x, y, z = attention:Focus (0)
	T.eq (key, FRIEND) T.eq (x, 100) T.eq (y, 20) T.eq (z, 3)
	T.eq (attention:Focus (2.9), FRIEND, "held for its lifetime")
	T.eq (attention:Focus (3),   nil,    "lapsed")
end)

T.test ("Track, Forget and Focus: an equal waits its turn, something more pressing does not", function ()
	local attention = Attention.New ()
	attention:Track (0, FRIEND, 100, 0, 0, LOW, 3)
	T.eq (attention:Focus (0), FRIEND)
	attention:Track (1, STRANGER, 0, 0, 0, LOW, 10)
	T.eq (attention:Focus (2), FRIEND, "an equal waits")
	attention:Track (2, THREAT, 0, 0, 0, HIGH, 0.5)
	T.eq (attention:Focus (2),   THREAT, "more pressing, at once")
	T.eq (attention:Focus (2.5), FRIEND, "back once the threat lapses")
	attention:Forget (FRIEND)
	T.eq (attention:Focus (2.6), STRANGER, "forgotten at once")
end)

T.test ("SIGNIFICANCE is Valve's four levels, in their order", function ()
	T.eq (SIGNIFICANCE.BORING,       0)
	T.eq (SIGNIFICANCE.INTERESTING,  1)
	T.eq (SIGNIFICANCE.COMPELLING,   2)
	T.eq (SIGNIFICANCE.IRRESISTIBLE, 3)
	T.eq (#SIGNIFICANCE:Names (),        4,            "and no others")
	T.eq (SIGNIFICANCE [2],              "COMPELLING", "a level's name")
	T.eq (SIGNIFICANCE ("IRRESISTIBLE"), 3,            "a name parsed")
	T.eq (SIGNIFICANCE ("MANDATORY"),    nil,          "look's own priority is no significance")
end)

T.test ("AttendTo: it is aware of what it attends to, from then on, until it is disregarded", function ()
	local attention = Attention.New ()
	T.eq (attention:IsAwareOf (0, FRIEND), false, "nothing attended to")
	T.eq (attention:AwareFor (0, FRIEND), nil)
	attention:AttendTo (2, FRIEND, 100, 0, 0, SIGNIFICANCE.INTERESTING, "seen")
	T.eq (attention:IsAwareOf (2, FRIEND), true)
	T.eq (attention:IsAwareOf (2, STRANGER), false, "another key")
	T.eq (attention:AwareFor (2, FRIEND),   0)
	T.eq (attention:AwareFor (5.5, FRIEND), 3.5)
	T.eq (attention:IsAwareOf (FOREVER, FRIEND), true, "no lifetime: until disregarded")
	attention:Disregard (FRIEND)
	T.eq (attention:IsAwareOf (6, FRIEND), false, "disregarded")
	T.eq (attention:AwareFor (6, FRIEND), nil)
end)

T.test ("AttendTo: attending again moves its point and keeps how long it has been aware", function ()
	local attention = Attention.New ()
	attention:AttendTo (1, FRIEND, 100, 0,  0, SIGNIFICANCE.INTERESTING, "seen")
	attention:AttendTo (4, FRIEND, 200, 50, 8, SIGNIFICANCE.INTERESTING, "seen")
	T.eq (attention:AwareFor (5, FRIEND), 4, "aware since the first")
	local key, x, y, z = attention:Focus (5)
	T.eq (key, FRIEND) T.eq (x, 200) T.eq (y, 50) T.eq (z, 8)
end)

T.test ("AttendTo: the head goes to the most significant, and back when that is disregarded", function ()
	local attention = Attention.New ()
	attention:AttendTo (0, FRIEND, 100, 0, 0, SIGNIFICANCE.BORING, "passing")
	T.eq (attention:Focus (0), FRIEND)
	attention:AttendTo (1, STRANGER, 0, 100, 0, SIGNIFICANCE.BORING, "passing")
	T.eq (attention:Focus (1), FRIEND, "an equal waits its turn")
	attention:AttendTo (2, THREAT, 0, 0, 100, SIGNIFICANCE.IRRESISTIBLE, "shot at")
	T.eq (attention:Focus (2), THREAT, "the more significant at once")
	attention:Disregard (THREAT)
	T.eq (attention:Focus (3), FRIEND, "the focus it had, still attended to")
	attention:Disregard (FRIEND)
	T.eq (attention:Focus (4), STRANGER)
	attention:Disregard (STRANGER)
	T.eq (attention:Focus (5), nil)
end)

T.test ("AttendTo and Track are one awareness: a tracked key is known until it lapses", function ()
	local attention = Attention.New ()
	attention:Track (1, FRIEND, 0, 0, 0, LOW, 3)
	T.eq (attention:IsAwareOf (2, FRIEND), true)
	T.eq (attention:AwareFor (3, FRIEND),  2)
	T.eq (attention:IsAwareOf (4, FRIEND), false, "its lifetime over, looked at since or not")
	T.eq (attention:AwareFor (4, FRIEND), nil)

	attention:AttendTo (5, STRANGER, 0, 0, 0, SIGNIFICANCE.COMPELLING, "heard")
	attention:Forget (STRANGER)
	T.eq (attention:IsAwareOf (5, STRANGER), false, "Forget lets go of what was attended to")

	attention:AttendTo (6, THREAT, 0, 0, 0, SIGNIFICANCE.COMPELLING, "heard")
	attention:Track (7, THREAT, 0, 0, 0, LOW, 1)
	T.eq (attention:IsAwareOf (8, THREAT), false, "tracked again, it takes Track's lifetime")
end)

T.test ("awareness that lapsed starts again, whatever was asked of the head in between", function ()
	for _, asked in ipairs ({ "nothing", "Focus", "LookRequest" }) do
		local attention = Attention.New ()
		attention:Track (0, FRIEND, 0, 0, 0, LOW, 1)
		if asked ~= "nothing" then attention [asked] (attention, 3) end
		attention:AttendTo (5, FRIEND, 0, 0, 0, SIGNIFICANCE.BORING, "back")
		T.eq (attention:AwareFor (6, FRIEND), 1, "attended to again after a lapse, " .. asked .. " asked between")
		attention:Track (7, STRANGER, 0, 0, 0, LOW, 1)
		if asked ~= "nothing" then attention [asked] (attention, 8) end
		attention:Track (9, STRANGER, 0, 0, 0, LOW, 5)
		T.eq (attention:AwareFor (11, STRANGER), 2, "tracked again after a lapse, " .. asked .. " asked between")
	end
end)

T.test ("a focus that lapsed and is asked again waits its turn, as one asked for the first time", function ()
	for _, asked in ipairs ({ "nothing", "Focus" }) do
		local attention = Attention.New ()
		attention:Track (0, FRIEND, 0, 0, 0, LOW, 1)
		T.eq (attention:Focus (0), FRIEND)
		attention:Track (0, STRANGER, 0, 0, 0, LOW, 10)
		if asked ~= "nothing" then attention [asked] (attention, 3) end
		attention:Track (5, FRIEND, 0, 0, 0, LOW, 1)
		T.eq (attention:Focus (5), STRANGER, "the stranger waited longest, " .. asked .. " asked between")
	end
end)

T.test ("LookRequest: a reason comes back byte for byte, text or not", function ()
	local attention = Attention.New ()
	local reason = "a\255b\0c"
	attention:AttendTo (0, FRIEND, 0, 0, 0, SIGNIFICANCE.BORING, reason)
	local handed = select (5, attention:LookRequest (0))
	T.eq (#handed, 5, "no byte added or lost")
	T.eq (handed, reason)
	attention:AttendTo (0, FRIEND, 0, 0, 0, SIGNIFICANCE.BORING, "")
	T.eq (select (5, attention:LookRequest (0)), "", "an empty reason is still one")
end)

T.test ("LookRequest: the focus as look takes it,a point with one of look's priorities and the reason", function ()
	local attention = Attention.New ()
	T.eq (attention:LookRequest (0), nil, "nothing to look at")
	local priorities =
	{
		{ SIGNIFICANCE.BORING, "BORING" },
		{ SIGNIFICANCE.INTERESTING, "INTERESTING" },
		{ SIGNIFICANCE.COMPELLING, "IMPORTANT" },
		{ SIGNIFICANCE.IRRESISTIBLE, "CRITICAL" }
	}
	for now, pair in ipairs (priorities) do
		attention:AttendTo (now, FRIEND, 10 * now, 20, 30, pair [1], "level " .. now)
		local x, y, z, priority, reason = attention:LookRequest (now)
		T.eq (x, 10 * now) T.eq (y, 20) T.eq (z, 30)
		T.eq (priority, pair [2], "look's priority for significance " .. pair [1])
		T.eq (reason, "level " .. now)
	end
end)

T.test ("LookRequest: it ranks as Focus does, and holds the focus Focus holds", function ()
	local attention = Attention.New ()
	attention:AttendTo (0, FRIEND, 1, 0, 0, SIGNIFICANCE.INTERESTING,  "friend")
	attention:AttendTo (0, THREAT, 2, 0, 0, SIGNIFICANCE.IRRESISTIBLE, "threat")
	local x, _, _, priority, reason = attention:LookRequest (0)
	T.eq (x, 2) T.eq (priority, "CRITICAL") T.eq (reason, "threat")
	T.eq (attention:Focus (0), THREAT, "one ranking")
	attention:Disregard (THREAT)
	x, _, _, priority, reason = attention:LookRequest (1)
	T.eq (x, 1) T.eq (priority, "INTERESTING") T.eq (reason, "friend")
end)

T.test ("LookRequest: a tracked request has no reason, its priority held to look's range", function ()
	local attention = Attention.New ()
	attention:Track (0, FRIEND, 1, 2, 3, 7, 1)
	local x, y, z, priority, reason = attention:LookRequest (0)
	T.eq (x, 1) T.eq (y, 2) T.eq (z, 3)
	T.eq (priority, "CRITICAL", "above IRRESISTIBLE: the most attention hands look")
	T.eq (reason, nil)
	attention:Track (0, FRIEND, 1, 2, 3, -4, 1)
	T.eq (select (4, attention:LookRequest (0)), "BORING", "below BORING")

	attention:AttendTo (0, FRIEND, 1, 2, 3, SIGNIFICANCE.COMPELLING)
	T.eq (select (5, attention:LookRequest (0)), nil, "a reason is optional")
	attention:AttendTo (0, FRIEND, 1, 2, 3, SIGNIFICANCE.COMPELLING, "heard")
	attention:Track (0, FRIEND, 1, 2, 3, 2, 1)
	T.eq (select (5, attention:LookRequest (0)), nil, "tracked again, the reason is Track's: none")
end)

T.test ("the verbs refuse what is no key, time, point, significance or reason", function ()
	local attention = Attention.New ()
	local level = SIGNIFICANCE.INTERESTING
	Says (Refused (attention.AttendTo, attention, "now", FRIEND, 0, 0, 0, level, "why"), "now is a number")
	Says (Refused (attention.AttendTo, attention, 0, -1, 0, 0, 0, level, "why"), "a key is a whole number from 0")
	Says (Refused (attention.AttendTo, attention, 0, 1.5, 0, 0, 0, level, "why"), "a key is a whole number from 0")
	Says (Refused (attention.AttendTo, attention, 0, FRIEND, 0, nil, 0, level, "why"), "y is a number")
	Says (Refused (attention.AttendTo, attention, 0, FRIEND, 0, 0, 0, 4, "why"), "a significance is one of SIGNIFICANCE")
	Says (Refused (attention.AttendTo, attention, 0, FRIEND, 0, 0, 0, 0.5, "why"), "a significance is one of SIGNIFICANCE")
	Says (Refused (attention.AttendTo, attention, 0, FRIEND, 0, 0, 0, "BORING", "why"), "a significance is a number")
	Says (Refused (attention.AttendTo, attention, 0, FRIEND, 0, 0, 0, level, 12), "a reason is a string")
	T.eq (attention:IsAwareOf (0, FRIEND), false, "a refused request is none")
	Says (Refused (attention.Disregard, attention, "friend"),    "a key is a number")
	Says (Refused (attention.IsAwareOf, attention, nil, FRIEND), "now is a number")
	Says (Refused (attention.IsAwareOf, attention, 0, -1),       "a key is a whole number from 0")
	Says (Refused (attention.AwareFor, attention, 0, {}),        "a key is a number")
	Says (Refused (attention.LookRequest, attention),            "now is a number")
end)

T.finish ()
