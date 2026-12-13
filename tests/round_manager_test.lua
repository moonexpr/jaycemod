-- round_manager: what a score and a win tell the games and the gamemode; the
-- bonus round after a round's end (TEAM_WIN, mp_bonusroundtime) and the
-- round's setup, each told to the gamemode as hooks.
local T = dofile ("tests/harness.lua")

local RED = 2
local order, teamScores, hookArgs, fired, ran
local Rounds
local now, globals = 100, {}

ROUND_WAITING, ROUND_PREPARE, ROUND_ACTIVE, ROUND_OVER = 0, 1, 2, 3
CurTime = function () return now end
local function SetGlobal (name, value) globals [name] = value end
SetGlobal2Int, SetGlobal2Float = SetGlobal, SetGlobal
local function GetGlobal (name, default)
	if globals [name] == nil then return default end
	return globals [name]
end
GetGlobal2Int, GetGlobal2Float = GetGlobal, GetGlobal
game_events = { Fire = function (name, fields) fired [#fired + 1] = { name = name, fields = fields } end }
player = { GetAll = function () return {} end }
game = { CleanUpMap = function () end, LoadNextMap = function () end }
function coroutine.wait (seconds)
	local ends = now + seconds
	while now < ends do coroutine.yield () end
end
-- each convar's value, by name, as the server's admin set it
local convars = { mp_bonusroundtime = 10 }
GetConVar = function () end
CreateConVar = function (name)
	return { GetInt = function () return convars [name] end }
end
team =
{
	AddScore = function (t, score)
		order [#order + 1] = "team"
		teamScores [t] = (teamScores [t] or 0) + score
	end,
	NumPlayers = function () return 1 end,
	Joinable = function () return false end,
	GetName = function () return "a team" end,
	GetScore = function () return 0 end,
	SetScore = function () end
}
-- the rules of the game being played (a game's RespawnTeams)
local rules = {}
game_manager =
{
	GetCurrentScenario = function () return { GetRules = function () return rules end } end,
	RunActive = function (name, info)
		order [#order + 1] = "game:" .. name
		hookArgs.game = info
	end,
	Active = function () return {} end,
	-- no game decides the round: what the gamemode declared stands
	Current = function () return nil end,
	-- the tie a map settles with a game of its own, when it has one
	tiebreaker = nil,
	Tiebreaker = function () return game_manager.tiebreaker end,
	SetBonus = function () end,
	-- the clocks, as game_manager hands them out
	Timer = function () return Timer end
}
hook = { Run = function (name, a, b)
	order [#order + 1] = "hook:" .. name
	ran [#ran + 1] = { name = name, a = a, b = b }
	hookArgs.hook = { a, b }
	-- what a gamemode answers (rounds.lua's GM:RoundOutcome)
	if name == "RoundOutcome" then
		hookArgs.winner = a
		Rounds.Declare (a, b)
	end
end }

Timer = dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/game_timer.lua")
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/round_manager.lua")
Rounds = package.loaded.round_manager

local function Fresh ()
	order, teamScores, hookArgs, fired, ran = {}, {}, {}, {}, {}
end

-- As GM:Think does, a second at a time.
local function Run (seconds)
	for _ = 1, seconds do
		now = now + 1
		Timer.Think ()
		Rounds.Think (true)
	end
end

-- A new match, played up to its round.
local function InRound ()
	Fresh ()
	Rounds.Think (false)
	Run (7)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "in the round")
end

T.test ("a round that runs out of time ends with nobody winning", function ()
	InRound ()
	T.defined (Timer.Remaining (Timer.ROUND), "its clock")
	Run (Timer.Remaining (Timer.ROUND) - 1)
	T.eq (hookArgs.winner,              nil,          "not yet")
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "still on")
	Run (1)
	T.eq (hookArgs.winner,              TF_TEAM_UNASSIGNED,   "nobody")
	T.eq (globals.SandcastleRoundState, ROUND_OVER,           "over")
	T.eq (next (teamScores),            nil,                  "no score")
	T.eq (fired [1].name,               "teamplay_round_win", "announced")
	T.eq (fired [1].fields.team,        TF_TEAM_UNASSIGNED,   "as a stalemate")
end)

T.test ("a team's clock running out closes the round for it", function ()
	InRound ()
	Timer.Start (Timer.TeamClock (RED), 3, { outcome = { team = RED } })
	Run (4)
	T.eq (hookArgs.winner,       RED, "RED")
	T.eq (teamScores [RED],      1,   "scored")
	T.eq (#fired,                1,   "announced once")
	T.eq (fired [1].fields.team, RED, "RED's win")
end)

T.test ("a new phase stops every clock of the last one", function ()
	InRound ()
	Timer.Start (Timer.TeamClock (RED), 1000, { outcome = { team = RED } })
	Rounds.EndRound ({ team = RED })
	Run (2)
	T.eq (globals.SandcastleRoundState,          ROUND_OVER, "over")
	T.eq (Timer.Running (Timer.TeamClock (RED)), false,      "the team's clock")
end)

T.test ("a time adjustment moves the clock of the round being played only", function ()
	InRound ()
	local left = Timer.Remaining (Timer.ROUND)
	Rounds.AdjustTime ({ team = RED, delta = 10 })
	T.eq (Timer.Remaining (Timer.ROUND), left + 10, "in the round")
	Rounds.EndRound ({ team = RED })
	Run (2)
	left = Timer.Remaining (Timer.ROUND)
	Rounds.AdjustTime ({ team = RED, delta = 10 })
	T.eq (Timer.Remaining (Timer.ROUND), left, "after it")
end)

T.test ("a score reaches the team, then the games being played, then the gamemode", function ()
	Fresh ()
	local info = { team = RED, score = 1, event = "control_point_capture" }
	Rounds.AddTeamScore (info)
	T.eq (table.concat (order, ","), "team,game:TeamScored,hook:TeamScored", "in order")
	T.eq (teamScores [RED],          1,                                      "added")
	T.eq (hookArgs.game,             info,                                   "the games told what for")
	T.eq (hookArgs.hook [1],         info,                                   "the gamemode told what for")
end)

T.test ("EndRound fires the gamemode's RoundOutcome with the team and the result", function ()
	Fresh ()
	local outcome = { team = RED, reason = 7, forceMapReset = true, switchTeams = false }
	Rounds.EndRound (outcome)
	T.eq (table.concat (order, ","), "hook:RoundOutcome", "the hook")
	T.eq (hookArgs.hook [1],         RED,                 "the winner")
	T.eq (hookArgs.hook [2].reason,  7,                   "the caller's reason")
end)

T.test ("an outcome with no team is a stalemate or a tie", function ()
	Fresh ()
	local outcome = { reason = 7, forceMapReset = true }
	Rounds.EndRound (outcome)
	T.eq (hookArgs.hook [1], TF_TEAM_UNASSIGNED, "nobody won")
	T.eq (hookArgs.hook [2], outcome,            "the outcome as given")
end)

-- The hooks run by name, in order, and each one's first two arguments.
local function Ran (name)
	local found = {}
	for i, call in ipairs (ran) do
		if call.name == name then found [#found + 1] = { at = i, a = call.a, b = call.b } end
	end
	return found
end

-- Where the round state last changed to state, in the order hooks ran.
local function Entered (state)
	local at
	for i, call in ipairs (ran) do
		if call.name == "OnRoundStateChanged" and call.a == state then at = i end
	end
	return at
end

-- A new match whose round is set to be won: its bonus round begins.
local function Won (team, reason)
	InRound ()
	Rounds.EndRound ({ team = team, reason = reason })
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_OVER, "the round over")
end

-- The bonus round (CTeamplayRoundBasedRules::State_Enter_TEAM_WIN,
-- State_Think_TEAM_WIN): the time after a round's end, mp_bonusroundtime
-- long, the winners free to hunt the losers, before the next round prepares.

T.test ("a round's end holds the bonus round for mp_bonusroundtime, then the next round prepares", function ()
	for _, seconds in ipairs ({ 10, 13 }) do
		convars.mp_bonusroundtime = seconds
		Won (RED, 1)
		Run (seconds - 1)
		T.eq (globals.SandcastleRoundState, ROUND_OVER, seconds .. " s: the bonus round still on")
		Run (1)
		T.eq (globals.SandcastleRoundState, ROUND_PREPARE, seconds .. " s: the next round")
	end
	convars.mp_bonusroundtime = 10
end)

T.test ("RoundBonus and RoundBonusEnd run once each, in order, with the winner and its reason", function ()
	Won (RED, 1)
	local bonus = Ran ("RoundBonus")
	T.eq (#bonus,                              1,    "RoundBonus once")
	T.eq (bonus [1].a,                         RED,  "the winner")
	T.eq (bonus [1].b,                         1,    "the caller's reason")
	T.eq (#Ran ("RoundBonusEnd"),              0,    "not over yet")
	T.eq (bonus [1].at > Entered (ROUND_OVER), true, "as the round is over")
	Run (convars.mp_bonusroundtime)
	local ended = Ran ("RoundBonusEnd")
	T.eq (#Ran ("RoundBonus"),                    1,    "RoundBonus still once")
	T.eq (#ended,                                 1,    "RoundBonusEnd once")
	T.eq (ended [1].at < Entered (ROUND_PREPARE), true, "before the next round prepares")
end)

T.test ("a round's clock running out has its bonus round too, nobody its winner (SetWinningTeam to nobody)", function ()
	InRound ()
	Run (Timer.Remaining (Timer.ROUND))
	T.eq (globals.SandcastleRoundState, ROUND_OVER, "over")
	local bonus = Ran ("RoundBonus")
	T.eq (#bonus,      1,                  "RoundBonus once")
	T.eq (bonus [1].a, TF_TEAM_UNASSIGNED, "nobody won")
	Run (convars.mp_bonusroundtime)
	T.eq (#Ran ("RoundBonusEnd"), 1, "RoundBonusEnd once")
end)

T.test ("a restart or a halt in the bonus round ends it once", function ()
	Won (RED)
	Rounds.StartMatchNow ()
	-- the match takes the request at its next step
	Rounds.Think (true)
	T.eq (#Ran ("RoundBonusEnd"), 1, "a restart")
	Run (convars.mp_bonusroundtime)
	T.eq (#Ran ("RoundBonusEnd"), 1, "not again as the match starts over")

	Won (RED)
	Rounds.Think (false)
	T.eq (#Ran ("RoundBonusEnd"), 1, "gameplay turned off")
	Rounds.Think (false)
	T.eq (#Ran ("RoundBonusEnd"), 1, "once")
end)

T.test ("a tie a tiebreaker settles has one bonus round, after the tiebreaker", function ()
	game_manager.tiebreaker = "a_tiebreaker"
	InRound ()
	Run (Timer.Remaining (Timer.ROUND))
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE, "the tie goes to the tiebreaker")
	T.eq (#Ran ("RoundBonus"),          0,             "no bonus round for the tie")
	game_manager.tiebreaker = nil
	Run (6)
	Rounds.EndRound ({ team = RED })
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_OVER, "the tiebreaker won")
	T.eq (#Ran ("RoundBonus"),          1,          "its bonus round")
	T.eq (Ran ("RoundBonus") [1].a,     RED,        "its winner")
end)

-- Setup (CTeamplayRoundBasedRules::SetSetup, which a map's team_round_timer
-- calls as its setup starts and ends): RoundSetup as a round in setup starts,
-- RoundSetupEnd as setup ends.

-- A new match, its round prepared and about to start.
local function Prepared ()
	Fresh ()
	Rounds.Think (false)
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE, "preparing")
end

local function Index (name)
	for i, entry in ipairs (order) do
		if entry == name then return i end
	end
end

T.test ("a round in setup runs RoundSetup after its games' RoundStart, and RoundSetupEnd as setup ends", function ()
	Prepared ()
	-- the map's timer, told RoundSpawn as the round prepares
	Rounds.SetSetup (true)
	T.eq (Rounds.InSetup (),   true, "in setup")
	T.eq (#Ran ("RoundSetup"), 0,    "not before the round starts")
	Run (6)
	T.eq (globals.SandcastleRoundState,                          ROUND_ACTIVE, "the round started")
	T.eq (#Ran ("RoundSetup"),                                   1,            "RoundSetup once")
	T.eq (Index ("hook:RoundSetup") > Index ("game:RoundStart"), true,         "after RoundStart")
	T.eq (#Ran ("RoundSetupEnd"),                                0,            "setup still on")
	Rounds.SetSetup (false)
	Rounds.SetSetup (false)
	T.eq (Rounds.InSetup (),      false, "setup over")
	T.eq (#Ran ("RoundSetupEnd"), 1,     "RoundSetupEnd once")
	T.eq (#Ran ("RoundSetup"),    1,     "RoundSetup still once")
end)

T.test ("a setup turned on while the round is played runs RoundSetup at once", function ()
	InRound ()
	Rounds.SetSetup (true)
	Rounds.SetSetup (true)
	T.eq (#Ran ("RoundSetup"), 1, "RoundSetup once")
	Rounds.SetSetup (false)
	T.eq (#Ran ("RoundSetupEnd"), 1, "RoundSetupEnd once")
end)

T.test ("a round without setup runs neither RoundSetup nor RoundSetupEnd", function ()
	InRound ()
	Rounds.EndRound ({ team = RED })
	Run (1 + convars.mp_bonusroundtime)
	T.eq (#Ran ("RoundSetup"),    0, "no RoundSetup")
	T.eq (#Ran ("RoundSetupEnd"), 0, "no RoundSetupEnd")
end)

-- The round as TF2's gamerules name it (gamerules_roundstate_t), which
-- sc_gamerules answers every map entity with: round_manager's interface,
-- whichever gamemode's round_manager it is.

T.test ("the round's state reads as TF2's: waiting, preround, running, then TEAM_WIN through the bonus round", function ()
	Fresh ()
	Rounds.Think (false)
	T.eq (Rounds.State (), GR_STATE_PREGAME, "waiting for a match")
	Run (1)
	T.eq (Rounds.State (), GR_STATE_PREROUND, "preparing")
	Run (5)
	T.eq (Rounds.State (), GR_STATE_RND_RUNNING, "running")
	Rounds.EndRound ({ team = RED })
	Run (1)
	T.eq (Rounds.State (),       GR_STATE_TEAM_WIN, "the bonus round")
	T.eq (Rounds.WinningTeam (), RED,               "won by RED")
	Run (convars.mp_bonusroundtime)
	T.eq (Rounds.State (),       GR_STATE_PREROUND,  "the next round")
	T.eq (Rounds.WinningTeam (), TF_TEAM_UNASSIGNED, "won by nobody yet")
end)

T.test ("a stalemate's bonus round is TEAM_WIN too, won by nobody (SetWinningTeam to TEAM_UNASSIGNED)", function ()
	InRound ()
	Run (Timer.Remaining (Timer.ROUND))
	T.eq (Rounds.State (),       GR_STATE_TEAM_WIN,  "the bonus round")
	T.eq (Rounds.WinningTeam (), TF_TEAM_UNASSIGNED, "nobody won")
end)

T.test ("only EndRound closes a round from outside", function ()
	T.eq (Rounds.Win,          nil, "the old name is gone")
	T.eq (Rounds.RoundOutcome, nil, "RoundOutcome is EndRound")
	T.eq (Rounds.Restart,      nil, "Restart is StartMatchNow")
end)

-- Starting a match, a round or a bonus round from outside: at once, whether or not the match is
-- waiting for players, its time the preparation before play (ROUND_PREPARE); *Now with none.

T.test ("StartRound replaces the round being played with one prepared setupTime, the scores kept", function ()
	InRound ()
	Rounds.AddTeamScore ({ team = RED, score = 3 })
	Rounds.StartRound (2)
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE, "preparing again")
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE, "for its setup time")
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "then played")
	T.eq (teamScores [RED],             3,            "the scores kept")
	T.eq (#Ran ("RoundBonus"),          0,            "the round replaced was won by no one")
end)

T.test ("StartRoundNow plays at once, even while the match waits for players", function ()
	Fresh ()
	Rounds.Think (false)
	Rounds.SetWaiting (true)
	Rounds.StartRoundNow ()
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "played")
	Rounds.SetWaiting (false)
end)

T.test ("StartMatch clears the scores and prepares its first round prepareTime; StartMatchNow none", function ()
	InRound ()
	local cleared = {}
	local setScore = team.SetScore
	team.SetScore = function (t, score) cleared [t] = score end
	Rounds.StartMatch (3)
	-- the match takes the command at its next step
	Run (1)
	T.eq (cleared [RED],                0,             "the scores cleared")
	T.eq (#Ran ("MatchRestarted"),      1,             "told")
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE, "preparing")
	Run (2)
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE, "for its time")
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "played")
	Rounds.StartMatchNow ()
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "played at once")
	team.SetScore = setScore
end)

T.test ("StartBonusRound plays the map's sudden death, by default, after its preparation", function ()
	local bonuses = {}
	local setBonus = game_manager.SetBonus
	game_manager.SetBonus = function (name) bonuses [#bonuses + 1] = tostring (name) end
	game_manager.tiebreaker = "a_tiebreaker"
	InRound ()
	Rounds.StartBonusRound (nil, 2)
	Run (2)
	T.eq (globals.SandcastleRoundState, ROUND_PREPARE,  "preparing")
	T.eq (bonuses [#bonuses],           "a_tiebreaker", "the map's sudden death")
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "played")
	Rounds.EndRound ({ team = RED })
	Run (1)
	T.eq (bonuses [#bonuses], "nil", "over")
	Rounds.StartBonusRoundNow (Rounds.SUDDEN_DEATH)
	Run (1)
	T.eq (globals.SandcastleRoundState, ROUND_ACTIVE, "played at once")
	game_manager.tiebreaker, game_manager.SetBonus = nil, setBonus
end)

T.test ("a bonus round is refused on a map with none of its type, or a type there is none of", function ()
	game_manager.tiebreaker = nil
	T.eq (pcall (Rounds.StartBonusRoundNow, Rounds.SUDDEN_DEATH), false, "no sudden death here")
	T.eq (pcall (Rounds.StartBonusRoundNow, "no_such_round"),     false, "no such round")
end)

T.test ("EndMatch ends the match after the round being finished, its result told to MatchEnd", function ()
	local loaded = 0
	local load = game.LoadNextMap
	game.LoadNextMap = function () loaded = loaded + 1 end
	InRound ()
	local result = { team = RED }
	Rounds.EndMatch (result)
	Rounds.EndRound ({ team = RED })
	Run (1 + convars.mp_bonusroundtime)
	local ended = Ran ("MatchEnd")
	T.eq (#ended,      1,      "MatchEnd once")
	T.eq (ended [1].a, result, "its result")
	T.eq (loaded,      1,      "the next map")
	game.LoadNextMap = load
end)

T.test ("a Start* refuses a time that is not one, as it is asked", function ()
	T.eq (pcall (Rounds.StartRound, "soon"), false, "StartRound")
	T.eq (pcall (Rounds.StartMatch, -1),     false, "StartMatch")
	T.eq (pcall (Rounds.EndMatch, 3),        false, "EndMatch's result")
end)

T.test ("the match's state is Main's: the module keeps none of it", function ()
	T.eq (rawget (Rounds, "state"),    nil, "no phase")
	T.eq (rawget (Rounds, "winner"),   nil, "no winner")
	T.eq (rawget (Rounds, "declared"), nil, "no declaration")
end)

T.test ("a round prepared spawns every joinable team's players, but a team the game leaves to another", function ()
	local function Player (teamIndex)
		local ply = { spawns = 0 }
		function ply:Team () return teamIndex end
		function ply:Spawn () self.spawns = self.spawns + 1 end
		return ply
	end
	local red, blu, spectator = Player (RED), Player (3), Player (1002)
	local GetAll, Joinable = player.GetAll, team.Joinable
	player.GetAll = function () return { red, blu, spectator } end
	team.Joinable = function (t) return t ~= 1002 end
	rules = { RespawnTeams = { [3] = false } }
	Prepared ()
	player.GetAll, team.Joinable, rules = GetAll, Joinable, {}
	T.eq (red.spawns,       1, "a playing team's")
	T.eq (blu.spawns,       0, "not the team whose dead are the game's (MvM's invaders, the populator's)")
	T.eq (spectator.spawns, 0, "nor a spectator")
end)

T.finish ()
