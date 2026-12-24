-- gameplay.class_roster: TF2's bots pick their class from a preset roster as they spawn
-- (CTFBot::GetPresetClassToSpawn, tf_bot.cpp): the first role of the roster their teammates do
-- not already fill, the roster offense's unless the team has nothing to capture and something to
-- defend.
local T = dofile ("tests/harness.lua")
local Roster = gameplay.class_roster

local RED, BLUE = 2, 3
local function All () return true end

local function Point (fields)
	local point = { inRound = true, hidden = false, locked = false, owner = 0, mayCapture = { [RED] = true, [BLUE] = true } }
	for key, value in pairs (fields) do point [key] = value end
	return point
end

T.test ("a team with nobody spawns as its roster's first role", function ()
	T.eq (Roster.Next (Roster.OFFENSE, {}, All), Roster.OFFENSE [1], "offense")
	T.eq (Roster.Next (Roster.DEFENSE, {}, All), Roster.DEFENSE [1], "defense")
end)

T.test ("each role taken moves the next spawn down the roster, in its order", function ()
	local playing = {}
	for i, role in ipairs (Roster.OFFENSE) do
		T.eq (Roster.Next (Roster.OFFENSE, playing, All), role, "place " .. i)
		playing [role] = (playing [role] or 0) + 1
	end
	T.eq (Roster.Next (Roster.OFFENSE, playing, All), nil, "a full roster asks for nothing")
end)

T.test ("a role the team already has more of than the roster asks is no reason to pick it", function ()
	local first = Roster.OFFENSE [1]
	local playing = { [first] = 5 }
	T.eq (Roster.Next (Roster.OFFENSE, playing, All) ~= first, true, "five of the first: the next")
end)

T.test ("a role the team does not offer is passed over", function ()
	local first = Roster.OFFENSE [1]
	local function NotFirst (role) return role ~= first end
	T.eq (Roster.Next (Roster.OFFENSE, {}, NotFirst), Roster.OFFENSE [2], "the second")
end)

T.test ("TF2's rosters: twelve places, nine roles between them", function ()
	for name, roster in pairs ({ OFFENSE = Roster.OFFENSE, DEFENSE = Roster.DEFENSE }) do
		T.eq (#roster, 12, name)
		local roles = {}
		for _, role in ipairs (roster) do roles [role] = true end
		for _, role in ipairs ({ "scout", "soldier", "pyro", "demoman", "heavy", "engineer", "medic", "sniper", "spy" }) do
			T.eq (roles [role], true, name .. " has " .. role)
		end
	end
end)

T.test ("a team attacks with a point to capture, or with nothing to defend", function ()
	T.eq (Roster.For ({}, RED, BLUE),                         Roster.OFFENSE, "no points: offense")
	T.eq (Roster.For ({ Point { owner = BLUE } }, RED, BLUE), Roster.OFFENSE, "the enemy's point to take")
	T.eq (Roster.For ({ Point { owner = RED }, Point { owner = BLUE } }, RED, BLUE), Roster.OFFENSE,
		"one to defend, one to take: offense")
end)

T.test ("a team with only points to defend spawns by the defense roster", function ()
	local dustbowl = { Point { owner = RED }, Point { owner = RED, locked = true } }
	T.eq (Roster.For (dustbowl, RED, BLUE), Roster.DEFENSE, "the defenders")
	T.eq (Roster.For (dustbowl, BLUE, RED), Roster.OFFENSE, "the attackers")
end)

T.test ("a point locked, out of the round, hidden, or barred to a team counts for nothing", function ()
	for _, fields in ipairs ({ { locked = true }, { inRound = false }, { hidden = true } }) do
		fields.owner = BLUE
		T.eq (Roster.For ({ Point { owner = RED }, Point (fields) }, RED, BLUE), Roster.DEFENSE, "not one to take")
	end
	local barred = Point { owner = BLUE, mayCapture = { [RED] = false, [BLUE] = true } }
	T.eq (Roster.For ({ Point { owner = RED }, barred }, RED, BLUE), Roster.DEFENSE, "RED may not capture it")
	local safe = Point { owner = RED, mayCapture = { [RED] = true, [BLUE] = false } }
	T.eq (Roster.For ({ safe }, RED, BLUE), Roster.OFFENSE, "a point the enemy may not take needs no defense")
end)

-- The rosters are written in TF2's nine roles; a team's classes need not be. A class says which
-- role it fills: mixed's nine by their names, a universe's class by its Role, or none.
T.test ("a class's role is the Role it names, else the one in a mixed class's name, else none", function ()
	T.eq (Roster.RoleOf ("player_combatant_medic", {}),                  "medic",  "mixed's Medic, by its name")
	T.eq (Roster.RoleOf ("player_hl2_rebel_medic", { Role = "medic" }),  "medic",  "a universe's class, by its Role")
	T.eq (Roster.RoleOf ("player_combatant_medic", { Role = "sniper" }), "sniper", "a Role named outweighs the name")
	T.eq (Roster.RoleOf ("player_blackmesa_scientist", {}),              nil,      "a class naming none has none")
	T.eq (Roster.RoleOf ("player_combatant", {}),                        nil,      "the combatants' base is no role")
	T.eq (Roster.RoleOf ("player_combatant_hl2_medic", {}),              nil,      "nor a longer name a mixed role")
	T.eq (Roster.RoleOf ("", {}),                                        nil,      "no class picked, no role")
end)

T.test ("the class filling each role, among those a team offers: the first offered of a role", function ()
	local classes =
	{
		player_hl2_rebel = { Role = "soldier" },
		player_hl2_rebel_medic = { Role = "medic" },
		player_hl2_alyx = {},
		player_hl2_barney = { Role = "soldier" },
		player_combatant_spy = {}
	}
	local offered = { "player_hl2_rebel", "player_hl2_rebel_medic", "player_hl2_alyx", "player_hl2_barney", "player_combatant_spy" }
	local byRole = Roster.ByRole (offered, function (name) return classes [name] end)
	T.eq (byRole.soldier, "player_hl2_rebel",       "the first of two soldiers")
	T.eq (byRole.medic,   "player_hl2_rebel_medic", "the medic")
	T.eq (byRole.spy,     "player_combatant_spy",   "a mixed class by its name")
	T.eq (byRole.scout,   nil,                      "a role no class fills")
	local count = 0
	for _ in pairs (byRole) do count = count + 1 end
	T.eq (count,                                                3,   "and nothing for a class of no role")
	T.eq (next (Roster.ByRole ({}, function () return {} end)), nil, "a team offering none fills none")
end)

T.test ("LeastPlayed is the first class offered that the fewest teammates play", function ()
	local offered = { "rifleman", "rusher", "marksman" }
	T.eq (Roster.LeastPlayed (offered, {}), "rifleman", "no one playing: the first offered")
	T.eq (Roster.LeastPlayed (offered, { rifleman = 2, rusher = 1, marksman = 1 }), "rusher", "a tie goes to the earlier")
	T.eq (Roster.LeastPlayed (offered, { rifleman = 2, rusher = 2, marksman = 1 }), "marksman", "the one fewest play")
	T.eq (Roster.LeastPlayed (offered, { rifleman = 1, rusher = 1, medic = 0 }), "marksman", "never one not offered")
	T.eq (Roster.LeastPlayed ({}, { rifleman = 1 }), nil, "a team offering none has none")
end)

T.finish ()
