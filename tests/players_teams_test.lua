local T = dofile("tests/harness.lua")
local L = gameplay.teams

local STATE = T.require("games.gameplay.rounds.state")

local UNASSIGNED, SPEC, RED, BLU = L.UNASSIGNED, L.SPECTATOR, L.RED, L.BLUE

-- jointeam (CTFPlayer::HandleCommand_JoinTeam)

-- Humiliation: the losers hold their fire while the winners celebrate.

T.test("the losers of a round or of the match cannot attack; nobody else is held", function()
	T.eq(L.Humiliated(STATE.TEAM_WIN, RED, BLU), true, "a round's losers")
	T.eq(L.Humiliated(STATE.TEAM_WIN, RED, RED), false, "its winners")
	T.eq(L.Humiliated(STATE.GAME_OVER, BLU, RED), true, "the match's losers")
	T.eq(L.Humiliated(STATE.GAME_OVER, BLU, BLU), false, "its winners")
	T.eq(L.Humiliated(STATE.TEAM_WIN, UNASSIGNED, RED), false, "a stalemate humiliates nobody")
	T.eq(L.Humiliated(STATE.TEAM_WIN, RED, UNASSIGNED), false, "nor anyone of no team")
	T.eq(L.Humiliated(STATE.RND_RUNNING, RED, BLU), false, "a round running")
end)

-- TF_COND_CRITBOOSTED_BONUS_TIME: the winners crit the humiliated losers.
T.test("the winners of a round or of the match are crit boosted; nobody else is", function()
	T.eq(L.BonusCrits(STATE.TEAM_WIN, RED, RED), true, "a round's winners")
	T.eq(L.BonusCrits(STATE.TEAM_WIN, RED, BLU), false, "its losers")
	T.eq(L.BonusCrits(STATE.GAME_OVER, BLU, BLU), true, "the match's winners")
	T.eq(L.BonusCrits(STATE.TEAM_WIN, UNASSIGNED, RED), false, "a stalemate crits nobody")
	T.eq(L.BonusCrits(STATE.TEAM_WIN, RED, UNASSIGNED), false, "nor anyone of no team")
	T.eq(L.BonusCrits(STATE.RND_RUNNING, RED, RED), false, "a round running")
end)

-- A fighter alone, in arena or sudden death (a stalemate fought out, no respawns): crits for the
-- last of a team alive, and for one against one or two.
local function Side(roster, alive) return { roster = roster, alive = alive } end

T.test("the last of a team alive in arena or sudden death crits", function()
	T.eq(L.LastStandCrits(STATE.STALEMATE, true, Side(6, 1), Side(6, 4)), true, "the last, in arena")
	T.eq(L.LastStandCrits(STATE.RND_RUNNING, true, Side(6, 1), Side(6, 4)), true, "an arena round running")
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(6, 1), Side(6, 4)), true, "the last, in sudden death")
	T.eq(L.LastStandCrits(STATE.STALEMATE, true, Side(6, 2), Side(6, 4)), false, "two still up")
	T.eq(L.LastStandCrits(STATE.STALEMATE, true, Side(6, 1), Side(6, 1)), true, "both the last")
	T.eq(L.LastStandCrits(STATE.STALEMATE, true, Side(6, 1), Side(6, 0)), false, "nobody left to fight")
end)

T.test("one against one or two crits in arena or sudden death, dead or alive around it", function()
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(1, 1), Side(2, 2)), true, "the one")
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(1, 1), Side(2, 1)), true, "one of the two down")
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(2, 2), Side(1, 1)), false, "not the two")
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(1, 1), Side(1, 1)), true, "one against one: both")
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(1, 1), Side(0, 0)), false, "one against nobody")
	T.eq(L.LastStandCrits(STATE.STALEMATE, false, Side(1, 1), Side(3, 3)), true, "one against three: the last too")
	T.eq(L.LastStandCrits(STATE.RND_RUNNING, true, Side(1, 1), Side(2, 2)), true, "in arena too")
end)

T.test("any other round's play crits nobody standing alone", function()
	T.eq(L.LastStandCrits(STATE.RND_RUNNING, false, Side(6, 1), Side(6, 4)), false, "the last alive")
	T.eq(L.LastStandCrits(STATE.RND_RUNNING, false, Side(1, 1), Side(2, 2)), false, "one against two")
	T.eq(L.LastStandCrits(STATE.RND_RUNNING, false, Side(1, 1), Side(1, 1)), false, "one against one")
end)

T.test("nobody stands alone outside a round being fought", function()
	for _, state in ipairs({ STATE.PREROUND, STATE.TEAM_WIN, STATE.GAME_OVER, STATE.BETWEEN_RNDS }) do
		T.eq(L.LastStandCrits(state, true, Side(6, 1), Side(6, 4)), false, "arena")
		T.eq(L.LastStandCrits(state, true, Side(1, 1), Side(2, 2)), false, "one against two")
	end
end)

-- mp_forceautoteam, mp_allowspectators (HandleCommand_JoinTeam)

T.test("a join under mp_forceautoteam is auto-assigned; spectating needs mp_allowspectators", function()
	T.eq(L.ResolveJoin(RED, false, true), RED, "a free choice")
	T.eq(L.ResolveJoin(RED, true, true), L.AUTO, "forced to auto-assign")
	T.eq(L.ResolveJoin(BLU, true, true), L.AUTO, "BLU too")
	T.eq(L.ResolveJoin(L.AUTO, true, true), L.AUTO, "auto stays auto")
	T.eq(L.ResolveJoin(SPEC, true, true), SPEC, "spectating is no team pick")
	local refused, why = L.ResolveJoin(SPEC, false, false)
	T.eq(refused, nil, "no spectating with mp_allowspectators 0")
	T.eq(why, "Spectating is off on this server.", "and why")
end)

T.test("jointeam names resolve case-insensitively", function()
	T.eq(L.ParseJoinTeam("red"), RED, "red")
	T.eq(L.ParseJoinTeam("BLUE"), BLU, "BLUE")
	T.eq(L.ParseJoinTeam("Spectator"), SPEC, "Spectator")
	T.eq(L.ParseJoinTeam("spectate"), SPEC, "spectate")
	T.eq(L.ParseJoinTeam("spectatearena"), SPEC, "spectatearena")
	T.eq(L.ParseJoinTeam("auto"), L.AUTO, "auto")
	T.eq(L.ParseJoinTeam("unassigned"), UNASSIGNED, "unassigned")
end)

T.test("jointeam accepts blu as Blue", function()
	T.eq(L.ParseJoinTeam("blu"), BLU)
end)

T.test("jointeam with an unknown name falls to RED as TF2's does", function()
	T.eq(L.ParseJoinTeam("purple"), RED)
end)

-- CFilterTFTeam::PassesFilterImpl, with CBaseFilter::PassesFilter's negation

T.test("team filter passes its own team", function()
	T.eq(L.FilterPasses(RED, false, RED, STATE.RND_RUNNING, UNASSIGNED), true, "match")
	T.eq(L.FilterPasses(RED, false, BLU, STATE.RND_RUNNING, UNASSIGNED), false, "other")
	T.eq(L.FilterPasses(RED, true, BLU, STATE.RND_RUNNING, UNASSIGNED), true, "negated other")
end)

T.test("winners pass every team filter during team win, negated or not", function()
	T.eq(L.FilterPasses(RED, false, BLU, STATE.TEAM_WIN, BLU), true, "plain")
	T.eq(L.FilterPasses(RED, true, BLU, STATE.TEAM_WIN, BLU), true, "negated")
	T.eq(L.FilterPasses(BLU, true, BLU, STATE.TEAM_WIN, BLU), true, "own negated")
end)

T.test("losers keep the normal filter during team win", function()
	T.eq(L.FilterPasses(BLU, false, RED, STATE.TEAM_WIN, BLU), false)
end)

-- CFuncRespawnRoomVisualizer::ShouldCollide / ShouldTransmit

T.test("a visualizer blocks only the enemies of its team", function()
	T.eq(L.VisualizerBlocks(RED, BLU), true, "blu at red door")
	T.eq(L.VisualizerBlocks(RED, RED), false, "red at red door")
	T.eq(L.VisualizerBlocks(RED, UNASSIGNED), false, "unassigned")
	T.eq(L.VisualizerBlocks(UNASSIGNED, BLU), false, "no team")
end)

T.test("a visualizer on a non-playing team blocks every player", function()
	T.eq(L.VisualizerBlocks(L.HALLOWEEN, RED), true)
end)

T.test("a visualizer shows to enemies while its room is active and nobody has won", function()
	T.eq(L.VisualizerVisible(RED, true, false, BLU), true, "enemy")
	T.eq(L.VisualizerVisible(RED, true, false, RED), false, "friend")
	T.eq(L.VisualizerVisible(RED, false, false, BLU), false, "room inactive")
	T.eq(L.VisualizerVisible(RED, true, true, BLU), false, "team win")
	T.eq(L.VisualizerVisible(RED, true, false, SPEC), false, "spectator")
end)

-- CRegenerateZone::Touch

T.test("a resupply zone serves its own team", function()
	T.eq(L.RegenerateAllowed(RED, RED, STATE.RND_RUNNING, UNASSIGNED), true, "own")
	T.eq(L.RegenerateAllowed(RED, BLU, STATE.RND_RUNNING, UNASSIGNED), false, "enemy")
	T.eq(L.RegenerateAllowed(UNASSIGNED, BLU, STATE.RND_RUNNING, UNASSIGNED), true, "any team")
end)

T.test("during team win every zone serves the winners and none the losers", function()
	T.eq(L.RegenerateAllowed(RED, BLU, STATE.TEAM_WIN, BLU), true, "winner at enemy locker")
	T.eq(L.RegenerateAllowed(RED, RED, STATE.TEAM_WIN, BLU), false, "loser at own locker")
end)

T.test("no resupply in stalemate", function()
	T.eq(L.RegenerateAllowed(RED, RED, STATE.STALEMATE, UNASSIGNED), false)
end)

-- game_teamplay_broadcast_audio: who hears a sound the server broadcast

T.test("a sound for a team is heard by that team only; UNASSIGNED means everyone", function()
	T.eq(L.HearsBroadcast(RED, false, RED), true, "RED hears RED's")
	T.eq(L.HearsBroadcast(RED, false, BLU), false, "BLU does not")
	T.eq(L.HearsBroadcast(RED, false, SPEC), false, "spectators do not")
	T.eq(L.HearsBroadcast(SPEC, false, SPEC), true, "spectators hear the spectators' (which round won)")
	T.eq(L.HearsBroadcast(SPEC, false, RED), false, "RED does not")
	T.eq(L.HearsBroadcast(RED, false, UNASSIGNED), false, "nor the unassigned")
	T.eq(L.HearsBroadcast(UNASSIGNED, false, BLU), true, "everyone: BLU")
	T.eq(L.HearsBroadcast(UNASSIGNED, false, SPEC), true, "everyone: spectators")
end)

T.test("a sound for the others is heard by everyone not on the team, spectators included", function()
	T.eq(L.HearsBroadcast(RED, true, RED), false, "not RED")
	T.eq(L.HearsBroadcast(RED, true, BLU), true, "BLU")
	T.eq(L.HearsBroadcast(RED, true, SPEC), true, "spectators")
	T.eq(L.HearsBroadcast(RED, true, UNASSIGNED), true, "the unassigned")
end)

-- Team play: watching and picking a team happen only in a live game.

T.test("teams are played in Gameplay mode once the rounds have left INIT, in any state after", function()
	for name, state in pairs(STATE) do
		T.eq(L.TeamPlay(true, false, state), state ~= STATE.INIT, name)
	end
end)

T.test("there is no team play without rounds, or in Sandbox mode", function()
	T.eq(L.TeamPlay(false, false, STATE.PREGAME), false, "no tf_gamerules")
	T.eq(L.TeamPlay(true, true, STATE.RND_RUNNING), false, "Sandbox mode halts the rounds")
end)

-- Picking a team is wider than team play: before the round starts, in
-- Sandbox mode, the wait for players and the countdown, as in TF2's
-- tournament ready-up, where the teams form before anyone readies.
T.test("a team is picked on any map with rounds past INIT, Sandbox mode too", function()
	for name, state in pairs(STATE) do
		T.eq(L.MayPickTeam(true, state), state ~= STATE.INIT, name)
	end
	T.eq(L.MayPickTeam(false, STATE.PREGAME), false, "no tf_gamerules")
end)

-- The rules any team game plays by are Sandcastle's (team_manager); this
-- module hands them on beside TF2's own, so Wetsands reads one vocabulary.

T.test("the general team rules are Sandcastle's team_manager's, and its teams the same numbers", function()
	for _, name in ipairs({
		"EnemyOf", "AutoTeam", "WouldUnbalance", "Unbalanced", "SwitchesRequired", "BalanceScore",
		"PickBalanceSwitches", "ScrambleDue", "Scramble", "FriendlySpared", "TeamMenu",
	}) do
		T.eq(L[name], team_manager[name], name)
	end
	T.eq(L.RED, team_manager.RED, "RED")
	T.eq(L.BLUE, team_manager.BLUE, "BLU")
	T.eq(L.UNASSIGNED, team_manager.UNASSIGNED, "unassigned")
	T.eq(L.FIRST_GAME_TEAM, team_manager.FIRST_GAME_TEAM, "the first game team")
end)

T.finish()
