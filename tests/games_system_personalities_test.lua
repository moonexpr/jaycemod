-- games.system.personalities: each bot name's personality, its skills spread
-- over one budget every name shares, so none is the best player, and its
-- temperament, how it plays, where neither end of an axis is better.
local T = dofile ("tests/harness.lua")
local Personalities = system.personalities
local Names = system.names

-- fn refused with an error naming word.
local function Refused (fn, word, what)
	local ok, err = pcall (fn)
	T.eq (ok,                                         false, what .. ": refused")
	T.eq (tostring (err):find (word, 1, true) ~= nil, true,  what .. ": names " .. word)
end

local function SkillSum (profile)
	local sum = 0
	for _, skill in ipairs (Personalities.SKILLS) do sum = sum + profile.skills [skill] end
	return sum
end

local function EvenSkills ()
	local points = {}
	for i = 1, #Personalities.SKILLS do points [i] = Personalities.SKILL_EVEN end
	return points
end

local function CalmTempers ()
	local points = {}
	for i = 1, #Personalities.TEMPERS do points [i] = 0 end
	return points
end

T.test ("six skills, six temperaments, and a budget that is the even spread", function ()
	T.eq (#Personalities.SKILLS, 6, "six skills")
	T.eq (#Personalities.TEMPERS, 6, "six temperaments")
	T.eq (Personalities.SKILL_BUDGET, Personalities.SKILL_EVEN * #Personalities.SKILLS, "the even spread spends it all")
	T.eq (Personalities.SKILL_MAX > Personalities.SKILL_EVEN, true, "a skill can rise above even")
end)

T.test ("every bot name has a personality, and only bot names do", function ()
	for _, name in ipairs (Names.BOT_NAMES) do
		T.eq (Personalities.HasCharacter (name), true, name .. " has a personality")
	end
	local named = {}
	for _, name in ipairs (Names.BOT_NAMES) do named [name] = true end
	for _, name in ipairs (Personalities.CharacterNames ()) do
		T.eq (named [name], true, name .. " is a bot name")
	end
end)

T.test ("every personality spends the whole budget, each skill and temperament in range", function ()
	for _, name in ipairs (Names.BOT_NAMES) do
		local profile = Personalities.ProfileFor (name)
		T.eq (SkillSum (profile), Personalities.SKILL_BUDGET, name .. ": the whole budget")
		for _, skill in ipairs (Personalities.SKILLS) do
			local points = profile.skills [skill]
			T.eq (points >= 0 and points <= Personalities.SKILL_MAX, true, name .. ": " .. skill .. " in range")
		end
		for _, temper in ipairs (Personalities.TEMPERS) do
			local lean = profile.tempers [temper]
			local limit = Personalities.TEMPER_LIMIT
			T.eq (lean >= -limit and lean <= limit, true, name .. ": " .. temper .. " in range")
		end
	end
end)

T.test ("a name with no character, a faction's numbered one, plays the even personality", function ()
	local profile = Personalities.ProfileFor ("RED 7")
	T.eq (profile, Personalities.EVEN_PROFILE, "the even profile")
	for _, skill in ipairs (Personalities.SKILLS) do
		T.eq (profile.skills [skill], Personalities.SKILL_EVEN, skill .. " is even")
	end
	for _, temper in ipairs (Personalities.TEMPERS) do
		T.eq (profile.tempers [temper], 0, temper .. " is calm")
	end
end)

T.test ("a profile is refused when its skills spend more or less than the budget", function ()
	local over = EvenSkills ()
	over [1] = over [1] + 1
	Refused (function () Personalities.NewProfile (over, CalmTempers ()) end, "budget", "one point over")
	local under = EvenSkills ()
	under [1] = under [1] - 1
	Refused (function () Personalities.NewProfile (under, CalmTempers ()) end, "budget", "one point under")
end)

T.test ("a profile is refused with a skill past its most, or below none, though the budget holds", function ()
	local high = EvenSkills ()
	high [1], high [2] = Personalities.SKILL_MAX + 1, high [2] - (Personalities.SKILL_MAX + 1 - Personalities.SKILL_EVEN)
	Refused (function () Personalities.NewProfile (high, CalmTempers ()) end, "reflexes", "a skill past its most")
	local low = EvenSkills ()
	low [1], low [2] = -1, low [2] + Personalities.SKILL_EVEN + 1
	Refused (function () Personalities.NewProfile (low, CalmTempers ()) end, "reflexes", "a skill below none")
end)

T.test ("a profile is refused with a temperament past its limit, or with a value missing", function ()
	local tempers = CalmTempers ()
	tempers [1] = Personalities.TEMPER_LIMIT + 1
	Refused (function () Personalities.NewProfile (EvenSkills (), tempers) end, "aggression", "past the limit")
	local short = EvenSkills ()
	short [#short] = nil
	Refused (function () Personalities.NewProfile (short, CalmTempers ()) end, "teamwork", "a skill missing")
	local fractional = EvenSkills ()
	fractional [1], fractional [2] = 2.5, 1.5
	Refused (function () Personalities.NewProfile (fractional, CalmTempers ()) end, "whole", "half a point")
end)

T.test ("a profile reads its skills and temperaments by name, in the order they are listed", function ()
	local profile = Personalities.NewProfile ({ 4, 3, 2, 1, 1, 1 }, { -2, -1, 0, 1, 2, 0 })
	T.eq (profile.skills.reflexes,    4,  "reflexes first")
	T.eq (profile.skills.teamwork,    1,  "teamwork last")
	T.eq (profile.tempers.aggression, -2, "aggression first")
	T.eq (profile.tempers.targeting,  2,  "targeting fifth")
end)

T.test ("a skill's points shift its level from even, the same step a point either way", function ()
	local step = Personalities.LevelShift (Personalities.SKILL_EVEN + 1)
	T.eq (Personalities.LevelShift (Personalities.SKILL_EVEN),     0,     "even: none")
	T.eq (step > 0,                                                true,  "a point above: up")
	T.eq (Personalities.LevelShift (Personalities.SKILL_EVEN - 1), -step, "a point below: down as far")
	local above = Personalities.SKILL_MAX - Personalities.SKILL_EVEN
	T.eq (Personalities.LevelShift (Personalities.SKILL_MAX), step * above, "linear")
end)

T.test ("no two characters share a whole personality, so each plays as itself", function ()
	local seen = {}
	for _, name in ipairs (Names.BOT_NAMES) do
		local profile = Personalities.ProfileFor (name)
		local parts = {}
		for _, skill in ipairs (Personalities.SKILLS) do parts [#parts + 1] = profile.skills [skill] end
		for _, temper in ipairs (Personalities.TEMPERS) do parts [#parts + 1] = profile.tempers [temper] end
		local key = table.concat (parts, " ")
		T.eq (seen [key], nil, name .. ": a personality of its own")
		seen [key] = name
	end
end)

T.finish ()
