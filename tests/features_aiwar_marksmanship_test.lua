-- battle_brawlers.marksmanship: how well the AI war's soldiers shoot, by
-- TF2's bot difficulty (tf_bot_difficulty: 0 easy, 1 normal, 2 hard, 3
-- expert), as their attention, never their guns: how long before the first
-- shot at a new enemy (reaction), how quickly their eyes read where it is
-- going (track: the gains of their vision, the engine's CLuaNextBotVision,
-- whose reading of a turn by its gains is held by the binary's own tests,
-- native/src/nb_vision/known.rs) and how their hands pan onto it (pan,
-- nextbot2.body.player_body's Pan).
local T = dofile ("tests/harness.lua")
local M = T.require ("battle_brawlers.marksmanship")
local Body = nextbot2.body.player_body

local TICK = 0.015

T.test ("four levels, TF2's, normal by default", function ()
	T.eq (M.EASY,    0,        "easy")
	T.eq (M.NORMAL,  1,        "normal")
	T.eq (M.HARD,    2,        "hard")
	T.eq (M.EXPERT,  3,        "expert")
	T.eq (M.DEFAULT, M.NORMAL, "normal by default")
end)

T.test ("an unknown level is clamped to the nearest", function ()
	T.eq (M.For (-4),  M.For (M.EASY),   "below easy")
	T.eq (M.For (9),   M.For (M.EXPERT), "above expert")
	T.eq (M.For (1.6), M.For (M.HARD),   "rounded")
end)

-- Whether a level's eyes read at least as quickly as another's on every gain,
-- and more quickly on one: the binary's filter, so read, is less off after a
-- turn.
local function Quicker (track, than)
	local some = false
	for _, gain in ipairs ({ "alpha", "beta", "gamma" }) do
		if track [gain] < than [gain] then return false end
		some = some or track [gain] > than [gain]
	end
	return some
end

-- How long a level's hand takes to pan 40 degrees onto a still enemy, to
-- within a degree and staying there.
local function Acquire (level)
	local hand, pitch, yaw, settledAt = Body.Hand (), 0, 0, nil
	for i = 1, math.floor (3 / TICK) do
		pitch, yaw = Body.Pan (hand, pitch, yaw, 0, 40, 0, 0, TICK, M.For (level).pan)
		if math.abs (yaw - 40) > 1 then settledAt = nil elseif not settledAt then settledAt = i * TICK end
	end
	return settledAt
end

T.test ("every level's hand comes onto a still enemy, its eyes reading its moves", function ()
	for level = M.EASY, M.EXPERT do
		local track = M.For (level).track
		T.eq (Acquire (level) ~= nil,             true, level .. ": its hand comes onto a still enemy")
		T.eq (track.alpha > 0 and track.beta > 0, true, level .. ": its eyes read where and how fast")
		T.eq (M.For (level).reaction >= 0,        true, level .. ": a reaction its vision takes")
	end
end)

T.test ("each level up reacts sooner, reads a change of course sooner and pans onto an enemy sooner", function ()
	for level = M.EASY, M.HARD do
		local this, harder = M.For (level), M.For (level + 1)
		T.eq (this.reaction > harder.reaction,       true, level .. ": slower to react")
		T.eq (Quicker (harder.track, this.track),    true, level .. ": slower to read a change of course")
		T.eq (Acquire (level) > Acquire (level + 1), true, level .. ": later onto an enemy")
	end
end)

T.test ("no level's hand is perfect: each overshoots or trails a little", function ()
	for level = M.EASY, M.EXPERT do
		local pan = M.For (level).pan
		T.eq (pan.damping < 1 or pan.pursuit < 1, true, level .. ": human")
	end
end)

-- A bot's personality (system.personalities) shifts its marksmanship from
-- its difficulty's: Reflexes its reaction, Tracking its eyes and hand,
-- Awareness its sight.
local Personalities = system.personalities

local function Skills (reflexes, tracking, awareness)
	local even = Personalities.SKILL_EVEN
	return { reflexes = reflexes or even, tracking = tracking or even, awareness = awareness or even }
end

local function SameAim (a, b, what)
	T.eq (a.reaction, b.reaction, what .. ": reaction")
	for _, gain in ipairs ({ "alpha", "beta", "gamma" }) do
		T.near (a.track [gain], b.track [gain], 1e-9, what .. ": " .. gain)
	end
	for _, key in ipairs ({ "frequency", "damping", "pursuit" }) do
		T.near (a.pan [key], b.pan [key], 1e-9, what .. ": " .. key)
	end
end

-- The points that shift a skill one whole level.
local function OneLevel ()
	return Personalities.SKILL_EVEN + 1 / Personalities.LevelShift (Personalities.SKILL_EVEN + 1)
end

T.test ("an even personality shoots as its difficulty does", function ()
	for level = M.EASY, M.EXPERT do SameAim (M.MarksmanshipFor (level, Skills ()), M.For (level), level) end
end)

T.test ("a level's worth of Reflexes reacts as the level above, its eyes and hand its own", function ()
	local quick = M.MarksmanshipFor (M.NORMAL, Skills (OneLevel ()))
	T.eq (quick.reaction, M.For (M.HARD).reaction, "reacts as hard")
	local normal = M.For (M.NORMAL)
	SameAim ({ reaction = normal.reaction, track = quick.track, pan = quick.pan }, normal, "its eyes and hand normal's")
end)

T.test ("Reflexes and Tracking move apart: one changes the reaction, the other the eyes and hand", function ()
	local normal = M.For (M.NORMAL)
	local quick = M.MarksmanshipFor (M.NORMAL, Skills (Personalities.SKILL_MAX, Personalities.SKILL_EVEN))
	T.eq (quick.reaction < normal.reaction, true, "Reflexes: sooner")
	T.near (quick.pan.frequency, normal.pan.frequency, 1e-9, "Reflexes: its hand untouched")
	local steady = M.MarksmanshipFor (M.NORMAL, Skills (Personalities.SKILL_EVEN, Personalities.SKILL_MAX))
	T.eq (steady.reaction,                             normal.reaction, "Tracking: its reaction untouched")
	T.eq (Quicker (steady.track, normal.track),        true,            "Tracking: its eyes quicker")
	T.eq (steady.pan.frequency > normal.pan.frequency, true,            "Tracking: its hand quicker")
end)

T.test ("each point of Reflexes reacts no later than the one below, sooner below expert's", function ()
	for level = M.EASY, M.EXPERT do
		for points = 1, Personalities.SKILL_MAX do
			local this = M.MarksmanshipFor (level, Skills (points)).reaction
			local below = M.MarksmanshipFor (level, Skills (points - 1)).reaction
			T.eq (this <= below,              true, level .. "/" .. points .. ": no later")
			T.eq (this >= 0,                  true, level .. "/" .. points .. ": never before it sees")
			T.eq (below == 0 or this < below, true, level .. "/" .. points .. ": sooner while it can be")
		end
	end
end)

T.test ("past the table's ends a skill still counts: worse than easy, better than expert, still human", function ()
	local clumsy = M.MarksmanshipFor (M.EASY, Skills (0, 0))
	T.eq (clumsy.reaction > M.For (M.EASY).reaction,    true, "slower than easy")
	T.eq (Quicker (M.For (M.EASY).track, clumsy.track), true, "eyes slower than easy")
	T.eq (Acquire (M.EASY) ~= nil,                      true, "easy's hand still comes on")
	local ace = M.MarksmanshipFor (M.EXPERT, Skills (nil, Personalities.SKILL_MAX))
	T.eq (Quicker (ace.track, M.For (M.EXPERT).track),      true, "eyes quicker than expert")
	T.eq (ace.pan.damping < 1 or ace.pan.pursuit < 1,       true, "its hand still human")
	T.eq (clumsy.track.alpha > 0 and clumsy.track.beta > 0, true, "its eyes still read where and how fast")
end)

local BASE = { range = 4000, fieldOfView = 90, memory = 5, noticeNear = 256 }

T.test ("an even Awareness sees as the base sight does", function ()
	local sight = M.SightFor (BASE, Personalities.SKILL_EVEN)
	for key, value in pairs (BASE) do T.near (sight [key], value, 1e-9, key) end
end)

T.test ("each point of Awareness sees farther and wider, notices nearer and remembers longer", function ()
	for points = 1, Personalities.SKILL_MAX do
		local this, below = M.SightFor (BASE, points), M.SightFor (BASE, points - 1)
		for key in pairs (BASE) do T.eq (this [key] > below [key], true, points .. ": " .. key) end
	end
	local least, most = M.SightFor (BASE, 0), M.SightFor (BASE, Personalities.SKILL_MAX)
	T.eq (least.fieldOfView > 0 and most.fieldOfView < 180, true, "a field of view it can have")
	T.eq (least.memory > 0,                                 true, "it remembers a little")
end)

T.finish ()
