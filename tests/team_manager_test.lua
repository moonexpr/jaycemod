-- Sandcastle's team_manager: the team rules both gamemodes play by.
local T = dofile ("tests/harness.lua")
local M = team_manager

local UNASSIGNED, RED, BLU = M.UNASSIGNED, M.RED, M.BLUE
-- TF2's spectators (Wetsands') and GMod's (Sandcastle's), and its unassigned.
local SPEC, GMOD_UNASSIGNED, GMOD_SPEC = 1, 1001, 1002
-- A team that does not play (TF2's Halloween bosses).
local HALLOWEEN = 5

T.test ("the playing teams are Sandcastle's RED and BLU, TF2's numbers", function ()
	T.eq (RED,               2,   "RED")
	T.eq (BLU,               3,   "BLU")
	T.eq (UNASSIGNED,        0,   "unassigned")
	T.eq (M.FIRST_GAME_TEAM, RED, "the first team that plays")
end)

T.test ("RED's opponent is BLU and BLU's is RED; a team that does not play has none", function ()
	T.eq (M.EnemyOf (RED),        BLU, "RED fights BLU")
	T.eq (M.EnemyOf (BLU),        RED, "BLU fights RED")
	T.eq (M.EnemyOf (UNASSIGNED), nil, "the unassigned")
	T.eq (M.EnemyOf (SPEC),       nil, "spectators")
	T.eq (M.EnemyOf (HALLOWEEN),  nil, "the Halloween team")
end)

-- mp_friendlyfire (CTFGameRules::FPlayerCanTakeDamage)

T.test ("without friendly fire teammates cannot hurt each other; anyone else can", function ()
	T.eq (M.FriendlySpared (false, RED, RED, false),               true,  "a teammate")
	T.eq (M.FriendlySpared (false, RED, BLU, false),               false, "an enemy")
	T.eq (M.FriendlySpared (false, RED, RED, true),                false, "oneself")
	T.eq (M.FriendlySpared (false, UNASSIGNED, UNASSIGNED, false), false, "the world and the teamless")
	T.eq (M.FriendlySpared (true, RED, RED, false),                false, "friendly fire on")
end)

-- mp_scrambleteams_auto (CTFGameRules::ShouldScrambleTeams, HandleScrambleTeams)

T.test ("teams are due a scramble once one leads by mp_scrambleteams_auto_windifference", function ()
	T.eq (M.ScrambleDue ({ [RED] = 3, [BLU] = 1 }, 2), true,  "RED leads by 2")
	T.eq (M.ScrambleDue ({ [RED] = 1, [BLU] = 4 }, 2), true,  "BLU leads by 3")
	T.eq (M.ScrambleDue ({ [RED] = 2, [BLU] = 1 }, 2), false, "a lead of 1")
	T.eq (M.ScrambleDue ({ [RED] = 5, [BLU] = 0 }, 0), false, "0 never scrambles")
end)

T.test ("a scramble deals the players out by score, best first, alternating sides", function ()
	local teams = M.Scramble (
		{
			{ id = 1, score = 5 },
			{ id = 2, score = 20 },
			{ id = 3, score = 10 },
			{ id = 4, score = 10 }
		},
		BLU
	)
	T.eq (teams [2], BLU, "the best to the first side")
	T.eq (teams [3], RED, "the next to the other")
	T.eq (teams [4], BLU, "a tie goes by id")
	T.eq (teams [1], RED, "the last")
end)

-- GetAutoTeam

T.test ("auto team joins the smaller team", function ()
	T.eq (M.AutoTeam (3, 1), BLU, "red heavier")
	T.eq (M.AutoTeam (1, 3), RED, "blue heavier")
end)

T.test ("auto team on a tie joins BLU so a lone player can push", function ()
	T.eq (M.AutoTeam (0, 0), BLU, "empty")
	T.eq (M.AutoTeam (4, 4), BLU, "even")
end)

-- WouldChangeUnbalanceTeams

T.test ("joining your own team never unbalances", function ()
	T.eq (M.WouldUnbalance ({ [RED] = 5, [BLU] = 0 }, RED, RED, 1), false)
end)

T.test ("joining the bigger team past the limit is refused", function ()
	T.eq (M.WouldUnbalance ({ [RED] = 1, [BLU] = 0 }, RED, UNASSIGNED, 1), true,  "2 vs 0")
	T.eq (M.WouldUnbalance ({ [RED] = 0, [BLU] = 0 }, RED, UNASSIGNED, 1), false, "1 vs 0")
end)

T.test ("leaving a team counts against it", function ()
	-- a BLU player going RED with 1 RED, 2 BLU: 2 vs 1, within limit 1
	T.eq (M.WouldUnbalance ({ [RED] = 1, [BLU] = 2 }, RED, BLU, 1), false, "within")
	-- a BLU player going RED with 2 RED, 2 BLU: 3 vs 1
	T.eq (M.WouldUnbalance ({ [RED] = 2, [BLU] = 2 }, RED, BLU, 1), true, "over")
end)

T.test ("spectating is always allowed, in either game's numbers, and limit 0 disables the check", function ()
	T.eq (M.WouldUnbalance ({ [RED] = 5, [BLU] = 0 }, SPEC, RED, 1),       false, "TF2's spectators")
	T.eq (M.WouldUnbalance ({ [RED] = 5, [BLU] = 0 }, GMOD_SPEC, RED, 1),  false, "GMod's spectators")
	T.eq (M.WouldUnbalance ({ [RED] = 5, [BLU] = 0 }, RED, UNASSIGNED, 0), false, "limit 0")
end)

-- AreTeamsUnbalanced

T.test ("teams within the limit are balanced", function ()
	T.eq (M.Unbalanced ({ [RED] = 3, [BLU] = 2 }, 1), nil)
end)

T.test ("unbalanced teams name the heavy and light team", function ()
	local heavy, light = M.Unbalanced ({ [RED] = 1, [BLU] = 4 }, 1)
	T.eq (heavy, BLU, "heavy")
	T.eq (light, RED, "light")
end)

T.test ("limit 0 turns balancing off", function ()
	T.eq (M.Unbalanced ({ [RED] = 0, [BLU] = 6 }, 0), nil)
end)

-- Both rules loop over every game team, so they hold for any number of teams.
local THIRD, NOT_PLAYING = 4, 7 -- a game team TF2 lacks, and a team that is not in counts

T.test ("joining is checked against every other team", function ()
	local counts = { [RED] = 1, [BLU] = 1, [THIRD] = 0 }
	T.eq (M.WouldUnbalance (counts, RED, UNASSIGNED, 1),         true,  "2 vs 0 against the third team")
	T.eq (M.WouldUnbalance (counts, THIRD, UNASSIGNED, 1),       false, "1 vs 1")
	T.eq (M.WouldUnbalance (counts, NOT_PLAYING, UNASSIGNED, 1), false, "not a game team")
end)

T.test ("the heaviest and lightest of several teams are compared", function ()
	local heavy, light = M.Unbalanced ({ [RED] = 2, [BLU] = 4, [THIRD] = 1 }, 1)
	T.eq (heavy, BLU,   "heavy")
	T.eq (light, THIRD, "light")
end)

-- BalanceTeams

T.test ("switches required is half the difference, rounded down", function ()
	T.eq (M.SwitchesRequired (5, 1), 2, "5-1")
	T.eq (M.SwitchesRequired (4, 1), 1, "4-1")
end)

T.test ("balance score prefers recent joiners and spares recently switched players", function ()
	T.eq (M.BalanceScore (100, 40, nil), -60,    "connected 60s ago")
	T.eq (M.BalanceScore (100, 40, 50),  -10060, "switched 50s ago")
	T.eq (M.BalanceScore (1000, 40, 50), -960,   "switched long ago")
end)

T.test ("balance picks the highest scores first", function ()
	local candidates =
	{
		{ id = "old", score = -500, alive = false },
		{ id = "new", score = -10, alive = false },
		{ id = "mid", score = -100, alive = false }
	}
	local picked = M.PickBalanceSwitches (candidates, 2, false)
	T.eq (#picked,    2,     "count")
	T.eq (picked [1], "new", "first")
	T.eq (picked [2], "mid", "second")
end)

T.test ("balance breaks a tie in score toward the earlier candidate", function ()
	local candidates = {}
	for i = 1, 12 do candidates [i] = { id = i, score = 0, alive = false } end
	local picked = M.PickBalanceSwitches (candidates, 3, false)
	T.eq (#picked,    3, "count")
	T.eq (picked [1], 1, "first")
	T.eq (picked [2], 2, "second")
	T.eq (picked [3], 3, "third")
end)

T.test ("mid-round balance only moves dead players, among the best n+2", function ()
	local candidates =
	{
		{ id = "a", score = -1, alive = true },
		{ id = "b", score = -2, alive = true },
		{ id = "c", score = -3, alive = true },
		{ id = "d", score = -4, alive = false }
	}
	T.eq (#M.PickBalanceSwitches (candidates, 1, true), 0, "d is outside the best 3")
	candidates [3].alive = false
	local picked = M.PickBalanceSwitches (candidates, 1, true)
	T.eq (picked [1], "c", "dead candidate within range")
end)

T.test ("balance leaves the candidates as they were given", function ()
	local candidates = { { id = "a", score = -9, alive = false }, { id = "b", score = -1, alive = false } }
	M.PickBalanceSwitches (candidates, 1, false)
	T.eq (candidates [1].id, "a", "first kept")
	T.eq (candidates [2].id, "b", "second kept")
end)

-- The team menu as data (CTFTeamMenu)

-- TF2's configuration: BLU left, RED right (Teammenu.res).
local function Teams (blu, red)
	return
	{
		{ index = BLU, name = "BLU", color = "blue", count = blu, command = "blue" },
		{ index = RED, name = "RED", color = "red", count = red, command = "red" }
	}
end

local EXTRAS =
{
	auto = { name = "Auto-assign", command = "auto" },
	spectate = { index = SPEC, name = "Spectate", command = "spectate", count = 0 }
}

T.test ("team choices keep the given order, names, colours, commands and counts", function ()
	local menu = M.TeamMenu (Teams (4, 5), UNASSIGNED, 1, EXTRAS)
	T.eq (#menu.teams, 2, "two teams")
	local blu, red = menu.teams [1], menu.teams [2]
	T.eq (blu.index,   BLU,    "left")
	T.eq (blu.label,   "BLU",  "label")
	T.eq (blu.color,   "blue", "color")
	T.eq (blu.command, "blue", "command")
	T.eq (blu.count,   4,      "count")
	T.eq (red.index,   RED,    "right")
	T.eq (red.count,   5,      "red count")
end)

T.test ("hotkeys follow Teammenu.res: auto 1, spectate 2, then the teams", function ()
	local menu = M.TeamMenu (Teams (0, 0), UNASSIGNED, 1, EXTRAS)
	T.eq (menu.auto.hotkey,      1, "auto")
	T.eq (menu.spectate.hotkey,  2, "spectate")
	T.eq (menu.teams [1].hotkey, 3, "BLU")
	T.eq (menu.teams [2].hotkey, 4, "RED")
	T.eq (#menu.choices,         4, "every choice")
	for i, c in ipairs (menu.choices) do T.eq (c.hotkey, i, "choices in hotkey order") end
end)

T.test ("without auto-assign or spectate the teams take the first hotkeys", function ()
	local menu = M.TeamMenu (Teams (0, 0), UNASSIGNED, 1, {})
	T.eq (menu.auto,             nil, "no auto")
	T.eq (menu.spectate,         nil, "no spectate")
	T.eq (menu.teams [1].hotkey, 1,   "first team")
	T.eq (#menu.choices,         2,   "teams only")
end)

T.test ("auto-assign and spectate are offered with their commands", function ()
	local menu = M.TeamMenu (Teams (0, 0), UNASSIGNED, 1, EXTRAS)
	T.eq (menu.auto.command,     "auto",        "auto command")
	T.eq (menu.auto.label,       "Auto-assign", "auto label")
	T.eq (menu.auto.enabled,     true,          "auto enabled")
	T.eq (menu.spectate.command, "spectate",    "spectate command")
	T.eq (menu.spectate.index,   SPEC,          "spectate team")
	T.eq (menu.spectate.enabled, true,          "spectate enabled")
end)

-- CTFTeamMenu::Update: Cancel only once the player has a team, which is
-- one the menu offers.

T.test ("an unassigned player cannot cancel, in either game's numbers", function ()
	T.eq (M.TeamMenu (Teams (0, 0), UNASSIGNED, 1, EXTRAS).cancel,      false, "TF2's unassigned")
	T.eq (M.TeamMenu (Teams (0, 0), GMOD_UNASSIGNED, 1, EXTRAS).cancel, false, "GMod's unassigned")
end)

T.test ("a player with a team, spectators included, can cancel", function ()
	local gmodExtras = { spectate = { index = GMOD_SPEC, name = "Spectate", command = "spectate", count = 0 } }
	T.eq (M.TeamMenu (Teams (1, 0), BLU, 1, EXTRAS).cancel,           true, "BLU")
	T.eq (M.TeamMenu (Teams (0, 0), SPEC, 1, EXTRAS).cancel,          true, "TF2's spectator")
	T.eq (M.TeamMenu (Teams (0, 0), GMOD_SPEC, 1, gmodExtras).cancel, true, "GMod's spectator")
end)

T.test ("the player's own team is marked", function ()
	local menu = M.TeamMenu (Teams (1, 0), BLU, 1, EXTRAS)
	T.eq (menu.teams [1].current,                                      true,  "BLU")
	T.eq (menu.teams [2].current,                                      false, "RED")
	T.eq (menu.spectate.current,                                       false, "spectate")
	T.eq (M.TeamMenu (Teams (0, 0), SPEC, 1, EXTRAS).spectate.current, true,  "spectator")
end)

-- CTFTeamMenu::OnTick: a team is disabled when it is the heavy team or joining it would unbalance

T.test ("a team joining would unbalance is disabled with a reason", function ()
	local menu = M.TeamMenu (Teams (0, 1), UNASSIGNED, 1, EXTRAS)
	local blu, red = menu.teams [1], menu.teams [2]
	T.eq (red.enabled, false,          "RED 2 vs 0")
	T.eq (red.reason,  "Team is full", "reason")
	T.eq (blu.enabled, true,           "BLU 1 vs 1")
	T.eq (blu.reason,  nil,            "no reason")
end)

T.test ("leaving your team counts against it in the menu", function ()
	-- a BLU player: RED 2 vs BLU 1 is within limit 1
	local menu = M.TeamMenu (Teams (2, 1), BLU, 1, EXTRAS)
	T.eq (menu.teams [2].enabled, true)
end)

T.test ("the heavy team is disabled even for its own players", function ()
	local menu = M.TeamMenu (Teams (1, 3), RED, 1, EXTRAS)
	T.eq (menu.teams [2].enabled, false, "RED is heavy")
	T.eq (menu.teams [1].enabled, true,  "BLU")
end)

T.test ("limit 0 disables no team", function ()
	local menu = M.TeamMenu (Teams (0, 9), UNASSIGNED, 0, EXTRAS)
	T.eq (menu.teams [2].enabled, true)
end)

T.test ("any number of teams is laid out and checked", function ()
	local A, B, C = 2, 3, 4 -- any game's team numbers
	local teams =
	{
		{ index = A, name = "A", color = "a", count = 2, command = "a" },
		{ index = B, name = "B", color = "b", count = 1, command = "b" },
		{ index = C, name = "C", color = "c", count = 0, command = "c" }
	}
	local menu = M.TeamMenu (teams, UNASSIGNED, 1, {})
	T.eq (#menu.teams,            3,     "three teams")
	T.eq (menu.teams [1].enabled, false, "A: 3 vs 0")
	T.eq (menu.teams [2].enabled, false, "B: 2 vs 0")
	T.eq (menu.teams [3].enabled, true,  "C: 1 vs 1")
end)

-- mp_forceautoteam and mp_allowspectators

T.test ("mp_forceautoteam leaves only auto-assign (and spectating) in the menu", function ()
	local extras = { auto = EXTRAS.auto, spectate = EXTRAS.spectate, forceAuto = true }
	local menu = M.TeamMenu (Teams (0, 0), UNASSIGNED, 1, extras)
	T.eq (menu.auto.enabled,     true, "auto-assign")
	T.eq (menu.spectate.enabled, true, "spectate")
	for _, c in ipairs (menu.teams) do
		T.eq (c.enabled, false,                     c.label .. " disabled")
		T.eq (c.reason,  "Teams are auto-assigned", c.label .. " says why")
	end
end)

T.test ("mp_allowspectators 0 disables spectating in the menu", function ()
	local extras = { auto = EXTRAS.auto, spectate = EXTRAS.spectate, noSpectators = true }
	local menu = M.TeamMenu (Teams (0, 0), UNASSIGNED, 1, extras)
	T.eq (menu.spectate.enabled,  false,               "spectate disabled")
	T.eq (menu.spectate.reason,   "Spectating is off", "and says why")
	T.eq (menu.teams [1].enabled, true,                "the teams stay open")
end)

T.test ("with caps, a team is full at its cap, and the first team in order with room is the pick", function ()
	local caps = { [RED] = 2, [BLU] = 3 }
	T.eq (M.Full ({ [RED] = 2, [BLU] = 0 }, caps, RED, 0),         true,  "RED at its cap")
	T.eq (M.Full ({ [RED] = 2, [BLU] = 0 }, caps, RED, RED),       false, "one's own team is never full")
	T.eq (M.Full ({ [RED] = 1, [BLU] = 3 }, caps, RED, BLU),       false, "room on RED")
	T.eq (M.Full ({ [RED] = 1, [BLU] = 3 }, caps, 1002, 0),        false, "a team with no cap")
	T.eq (M.Capped ({ [RED] = 1, [BLU] = 0 }, caps, { RED, BLU }), RED,   "the first with room")
	T.eq (M.Capped ({ [RED] = 2, [BLU] = 0 }, caps, { RED, BLU }), BLU,   "then the next")
	T.eq (M.Capped ({ [RED] = 2, [BLU] = 3 }, caps, { RED, BLU }), nil,   "none when all are full")
end)

T.test ("the team menu with caps disables a full team and ignores the unbalance limit", function ()
	local teams =
	{
		{ index = BLU, name = "BLU", count = 20, command = "jointeam blue" },
		{ index = RED, name = "RED", count = 6, command = "jointeam red" }
	}
	local menu = M.TeamMenu (teams, 0, 1, { caps = { [RED] = 6, [BLU] = 26 } })
	T.eq (menu.teams [1].enabled, true,           "BLU has room, 20 to 6 or not")
	T.eq (menu.teams [2].enabled, false,          "RED is at its cap")
	T.eq (menu.teams [2].reason,  "Team is full", "and says so")
end)

-- Universes: what RED and BLU are on a map, and the player classes each side may pick.

local MODULE = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/team_manager.lua"

-- The manager with no universe registered, as a map's load makes it: the module let go first, since
-- its file run again in place keeps what was registered.
local function EmptyManager ()
	package.loaded.team_manager, team_manager = nil, nil
	dofile (MODULE)
	return team_manager
end

local function Side (spawns, owns)
	return { spawns = spawns, owns = owns, player_class = "player_sandcastle" }
end

local function Aperture ()
	return
	{
		sides =
		{
			[RED] = Side ({ "info_player_subject" }, { "npc_subject" }),
			[BLU] = Side ({ "info_player_core" }, { "npc_turret" })
		}
	}
end

-- Runs fn while the games being played name a universe in their rules (nil: none does).
local function WhilePlaying (universe, fn)
	local real = game_manager.GetCurrentScenario
	game_manager.GetCurrentScenario = function ()
		return { GetRules = function () return { universe = universe } end }
	end
	local ok, err = pcall (fn)
	game_manager.GetCurrentScenario = real
	if not ok then error (err, 0) end
end

local function RefusalOf (fn, ...)
	local ok, err = pcall (fn, ...)
	T.eq (ok, false, "refused")
	return tostring (err)
end

local function Says (message, part, what)
	T.eq (message:find (part, 1, true) ~= nil, true, what .. " (got: " .. message .. ")")
end

T.test ("a universe registered is kept by its name, with its sides and what each owns", function ()
	local Manager = EmptyManager ()
	local universe = Manager.RegisterUniverse ("aperture", Aperture ())
	T.eq (Manager.GetUniverse ("aperture"),   universe,              "found by its name")
	T.eq (universe.name,                      "aperture",            "named")
	T.eq (universe.sides [RED].spawns [1],    "info_player_subject", "RED's spawns")
	T.eq (universe.sides [BLU].player_class,  "player_sandcastle",   "BLU's player class")
	T.eq (universe.owner.npc_subject,         RED,                   "RED's NPC")
	T.eq (universe.owner.npc_turret,          BLU,                   "BLU's NPC")
	T.eq (Manager.GetUniverse ("black_mesa"), nil,                   "one never registered")
	T.eq (Manager.RegisterClass,              nil,                   "the old name is gone")
	T.eq (Manager.GetClass,                   nil,                   "the old lookup is gone")
	T.eq (Manager.Current,                    nil,                   "the old current is gone")
end)

T.test ("a universe of the wrong shape is refused by its name", function ()
	local Manager = EmptyManager ()
	local noSides = RefusalOf (Manager.RegisterUniverse, "aperture", {})
	Says (noSides, 'universe "aperture"', "no sides: names the universe")
	Says (noSides, "has no sides",        "no sides: says why")

	local third = Aperture ()
	third.sides [HALLOWEEN] = Side ({}, {})
	local badSide = RefusalOf (Manager.RegisterUniverse, "aperture", third)
	Says (badSide, 'universe "aperture"', "a third side: names the universe")
	Says (badSide, "is not RED or BLUE",  "a third side: says why")

	local classless = Aperture ()
	classless.sides [BLU].player_class = nil
	local noClass = RefusalOf (Manager.RegisterUniverse, "aperture", classless)
	Says (noClass, 'universe "aperture"',             "no player class: names the universe")
	Says (noClass, "side BLUE names no player_class", "no player class: names the side")

	local shared = Aperture ()
	shared.sides [BLU].owns = { "npc_subject" }
	local both = RefusalOf (Manager.RegisterUniverse, "aperture", shared)
	Says (both, 'universe "aperture"',                "an NPC of both sides: names the universe")
	Says (both, "npc_subject is owned by both sides", "an NPC of both sides: names it")
	T.eq (Manager.GetUniverse ("aperture"), nil, "none of them was registered")
end)

T.test ("each team's spawn classes are every universe's, in universe name order, each once", function ()
	local Manager = EmptyManager ()
	local portal = { sides = { [RED] = Side ({ "info_player_subject", "info_player_chell" }), [BLU] = Side ({}) } }
	Manager.RegisterUniverse ("portal",   portal)
	Manager.RegisterUniverse ("aperture", Aperture ())
	local red = Manager.SpawnClasses (RED)
	T.eq (#red,                        2,                     "RED's, the repeat once")
	T.eq (red [1],                     "info_player_subject", "aperture's first")
	T.eq (red [2],                     "info_player_chell",   "then portal's")
	T.eq (#Manager.SpawnClasses (BLU), 1,                     "a side with no spawns adds none")
end)

T.test ("the current universe is the one the games being played name", function ()
	local Manager = EmptyManager ()
	local universe = Manager.RegisterUniverse ("aperture", Aperture ())
	WhilePlaying ("aperture", function ()
		T.eq (Manager.CurrentUniverse (),            universe,             "the one named")
		T.eq (Manager.SideOf (RED),                  universe.sides [RED], "RED's side of it")
		T.eq (Manager.SideOf (BLU),                  universe.sides [BLU], "BLU's side of it")
		T.eq (Manager.SideOf (SPEC),                 nil,                  "spectators have no side")
		T.eq (Manager.OwnerByClass ("npc_turret"),   BLU,                  "an NPC's team")
		T.eq (Manager.OwnerByClass ("npc_headcrab"), nil,                  "an NPC of neither side")
	end)
	WhilePlaying (nil, function ()
		T.eq (Manager.CurrentUniverse (),          nil, "no game names one")
		T.eq (Manager.SideOf (RED),                nil, "so no side")
		T.eq (Manager.OwnerByClass ("npc_turret"), nil, "and no owner")
	end)
	WhilePlaying ("black_mesa", function ()
		T.eq (Manager.CurrentUniverse (), nil, "one named but never registered")
	end)
end)

-- A roster: the player classes a universe's side may pick, set by the gamemode whose classes they are.

T.test ("a side's roster is kept by universe and team, and read back in order", function ()
	local Manager = EmptyManager ()
	Manager.RegisterUniverse ("aperture", Aperture ())
	Manager.SetRoster ("aperture", RED, { "player_subject", "player_chell" })
	Manager.SetRoster ("aperture", BLU, { "player_core" })
	local red = Manager.GetRoster ("aperture", RED)
	T.eq (#red,                                    2,                "RED's two")
	T.eq (red [1],                                 "player_subject", "in order")
	T.eq (red [2],                                 "player_chell",   "in order")
	T.eq (Manager.GetRoster ("aperture", BLU) [1], "player_core",    "BLU's own")
	T.eq (Manager.GetRoster ("black_mesa", RED),   nil,              "a universe never registered has none")
	Manager.SetRoster ("aperture", RED, { "player_chell" })
	T.eq (#Manager.GetRoster ("aperture", RED),    1,              "set again, it is replaced")
	T.eq (Manager.GetRoster ("aperture", RED) [1], "player_chell", "by the new one")
end)

T.test ("a roster is refused for a universe not registered, a team that does not play, or a bad list", function ()
	local Manager = EmptyManager ()
	Manager.RegisterUniverse ("aperture", Aperture ())
	local unknown = RefusalOf (Manager.SetRoster, "black_mesa", RED, { "player_subject" })
	Says (unknown, 'universe "black_mesa"', "names the universe")
	Says (unknown, "is not registered", "says why")
	Says (RefusalOf (Manager.SetRoster, "aperture", SPEC, { "player_subject" }), "is not RED or BLUE", "spectators")
	Says (RefusalOf (Manager.SetRoster, "aperture", nil, { "player_subject" }), "is not RED or BLUE", "no team")
	local LIST = "is not a list of player class names"
	Says (RefusalOf (Manager.SetRoster, "aperture", RED, nil),                          LIST, "no list")
	Says (RefusalOf (Manager.SetRoster, "aperture", RED, "player_subject"),             LIST, "a name alone")
	Says (RefusalOf (Manager.SetRoster, "aperture", RED, {}),                           LIST, "an empty list")
	Says (RefusalOf (Manager.SetRoster, "aperture", RED, { "player_subject", 7 }),      LIST, "a number in it")
	Says (RefusalOf (Manager.SetRoster, "aperture", RED, { first = "player_subject" }), LIST, "names by key")
	local keyed = { "player_subject", extra = "player_chell" }
	Says (RefusalOf (Manager.SetRoster, "aperture", RED, keyed), LIST, "a key beside the list")
	local twice = RefusalOf (Manager.SetRoster, "aperture", RED, { "player_subject", "player_chell", "player_subject" })
	Says (twice, 'universe "aperture"',        "a repeat: names the universe")
	Says (twice, "names player_subject twice", "a repeat: names the class")
	T.eq (Manager.GetRoster ("aperture", RED), nil, "none of them was kept")
end)

T.test ("a team's roster is its side's of the current universe, or none", function ()
	local Manager = EmptyManager ()
	Manager.RegisterUniverse ("aperture", Aperture ())
	Manager.RegisterUniverse ("portal",   Aperture ())
	Manager.SetRoster ("aperture", RED, { "player_subject", "player_chell" })
	WhilePlaying (nil, function ()
		T.eq (Manager.RosterOf (RED), nil, "no universe is current")
	end)
	WhilePlaying ("portal", function ()
		T.eq (Manager.RosterOf (RED), nil, "the current universe has no roster")
	end)
	WhilePlaying ("aperture", function ()
		local red = Manager.RosterOf (RED)
		T.eq (#red,                    2,                "RED's of the current universe")
		T.eq (red [1],                 "player_subject", "in order")
		T.eq (red [2],                 "player_chell",   "in order")
		T.eq (Manager.RosterOf (BLU),  nil,              "a side with none set")
		T.eq (Manager.RosterOf (SPEC), nil,              "a team that does not play")
	end)
end)

T.test ("a universe registered again keeps its rosters", function ()
	local Manager = EmptyManager ()
	Manager.RegisterUniverse ("aperture", Aperture ())
	Manager.SetRoster ("aperture", RED, { "player_subject" })
	local again = Manager.RegisterUniverse ("aperture", Aperture ())
	T.eq (Manager.GetUniverse ("aperture"),        again,            "the new registration stands")
	T.eq (Manager.GetRoster ("aperture", RED) [1], "player_subject", "its roster kept")
	WhilePlaying ("aperture", function ()
		T.eq (Manager.RosterOf (RED) [1], "player_subject", "and offered")
	end)
end)

-- A live reload (luadev, the workbench) runs the file again over the module that is there: the other
-- files' universes and rosters are not registered again, so they must still be there.
T.test ("the manager's file run again in place keeps its universes and their rosters", function ()
	local Manager = EmptyManager ()
	local universe = Manager.RegisterUniverse ("aperture", Aperture ())
	Manager.SetRoster ("aperture", RED, { "player_subject", "player_chell" })
	dofile (MODULE)
	T.eq (team_manager,                            Manager,               "the same module")
	T.eq (Manager.GetUniverse ("aperture"),        universe,              "its universe kept")
	T.eq (#Manager.GetRoster ("aperture", RED),    2,                     "its roster kept")
	T.eq (Manager.GetRoster ("aperture", RED) [1], "player_subject",      "in order")
	T.eq (Manager.RosterClasses () [2],            "player_chell",        "and among every roster's classes")
	T.eq (Manager.SpawnClasses (RED) [1],          "info_player_subject", "its spawns still every team's")
	WhilePlaying ("aperture", function ()
		T.eq (Manager.RosterOf (RED) [1], "player_subject", "and offered while it is played")
	end)
	Manager.SetRoster ("aperture", BLU, { "player_core" })
	T.eq (Manager.GetRoster ("aperture", BLU) [1], "player_core", "a roster set after the rerun is kept beside them")
end)

T.test ("a roster is the manager's own: neither the list given nor a list read changes it", function ()
	local Manager = EmptyManager ()
	Manager.RegisterUniverse ("aperture", Aperture ())
	local given = { "player_subject", "player_chell" }
	Manager.SetRoster ("aperture", RED, given)
	given [1], given [3] = "player_wheatley", "player_cave"
	local read = Manager.GetRoster ("aperture", RED)
	T.eq (#read,    2,                "the caller's later names are not in it")
	T.eq (read [1], "player_subject", "nor its changes")
	read [1], read [3] = "player_wheatley", "player_cave"
	T.eq (Manager.GetRoster ("aperture", RED) [1], "player_subject", "a list read is a copy")
	T.eq (#Manager.GetRoster ("aperture", RED),    2,                "of its own length")
	WhilePlaying ("aperture", function ()
		local offered = Manager.RosterOf (RED)
		offered [1] = "player_wheatley"
		T.eq (Manager.RosterOf (RED) [1], "player_subject", "the current roster read is a copy too")
	end)
end)

T.test ("the classes of every roster, in universe name order, RED's then BLU's, each once", function ()
	local Manager = EmptyManager ()
	T.eq (#Manager.RosterClasses (), 0, "none before a roster is set")
	Manager.RegisterUniverse ("portal",   Aperture ())
	Manager.RegisterUniverse ("aperture", Aperture ())
	Manager.SetRoster ("portal",   BLU, { "player_chell", "player_core" })
	Manager.SetRoster ("aperture", BLU, { "player_core", "player_subject" })
	Manager.SetRoster ("aperture", RED, { "player_subject", "player_cave" })
	local all = Manager.RosterClasses ()
	T.eq (table.concat (all, " "), "player_subject player_cave player_core player_chell", "each once, in order")
end)

T.finish ()
