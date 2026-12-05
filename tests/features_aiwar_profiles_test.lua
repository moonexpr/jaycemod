local T = dofile ("tests/harness.lua")
local Profiles = T.require ("features.aiwar.profiles")

T.test ("the Combine and Resistance profiles use their player-model categories", function ()
	T.eq (Profiles.ModelCategory ("combine"), "Combine",    "Combine")
	T.eq (Profiles.ModelCategory ("rebel"),   "Resistence", "Resistence")
end)

T.test ("hostage and defuse sides use their Counter-Strike model categories", function ()
	for _, mode in ipairs ({ "hostage", "defuse" }) do
		T.eq (Profiles.ModelCategory ("combine", mode, true), "Terrorist",          mode .. " RED")
		T.eq (Profiles.ModelCategory ("rebel", mode, false),  "Counter-Terrorists", mode .. " BLU")
	end
end)

T.test ("profiles without a player-model category keep their model", function ()
	T.eq (Profiles.ModelCategory ("vortigaunt"), nil, "vortigaunt")
end)

-- A bot player plays a combat class (player_combatant_<role>), which dresses it and sets its health
-- by team; the war's kit dresses it only where its class does not.
T.test ("a bot's class that dresses its team wears it; the war's kit dresses the rest", function ()
	local RED, BLUE = 2, 3
	local role = { TeamModels = { [RED] = { "models/player/alyx.mdl" } } }
	T.eq (Profiles.ClassDresses (role, RED),  true,  "a role on a team it dresses")
	T.eq (Profiles.ClassDresses (role, BLUE), false, "not on one it does not")
	T.eq (Profiles.ClassDresses ({}, RED),    false, "a class with no models")
end)

-- A bot's own profile tables, as base_nextbot2's SetupProfile leaves them: its class's defaults
-- read through.
local function Bot ()
	return
	{
		NextBotDefaults = setmetatable ({}, { __index = { SpawnHealth = 100, Factions = {} } }),
		LocomotionDefaults = setmetatable ({}, { __index = { WalkSpeed = 90, RunSpeed = 220 } }),
		BodyDefaults = setmetatable ({}, { __index = { Model = "models/player/kleiner.mdl", Weapons = {} } })
	}
end

T.test ("a kind's profile goes into the bot's own profile tables, where NextSoldier reads it", function ()
	local bot = Bot ()
	Profiles.Apply (bot, "vortigaunt")
	T.eq (bot.BodyDefaults.Model,             "models/vortigaunt.mdl", "its model")
	T.eq (bot.NextBotDefaults.SpawnHealth,    150,                     "its health")
	T.eq (bot.LocomotionDefaults.RunSpeed,    210,                     "its run")
	T.eq (bot.LocomotionDefaults.WalkSpeed,   80,                      "its walk")
	T.eq (#bot.NextBotDefaults.Factions,      2,                       "its factions")
	T.eq (bot.BodyDefaults.CollisionBounds.z, 72,                      "its hull")
	T.eq (bot.Model,                          nil,                     "nothing left on the bot itself")
	T.eq (bot.SpawnHealth,                    nil,                     "nothing left on the bot itself")
end)

T.test ("a soldier of a model category wears one of the models given", function ()
	local bot = Bot ()
	Profiles.Apply (bot, "combine", { "models/player/combine_a.mdl", "models/player/combine_b.mdl" }, function () return 2 end)
	T.eq (bot.BodyDefaults.Model,        "models/player/combine_b.mdl", "the one drawn")
	T.eq (#bot.BodyDefaults.Weapons > 0, true,                          "its weapons")
end)

T.test ("an unknown kind is refused, naming it", function ()
	local ok, err = pcall (Profiles.Apply, Bot (), "headcrab")
	T.eq (ok,                                               false, "refused")
	T.eq (tostring (err):find ("headcrab", 1, true) ~= nil, true,  "named")
end)

T.finish ()
