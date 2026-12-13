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

T.finish ()
