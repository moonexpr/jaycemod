-- games.gameplay.vote: one vote at a time, called by a player or, for a kick,
-- started by enough reports (games.gameplay.reports). The electorate votes
-- yes or no; the caller's yes is cast for them. A vote passes when enough of
-- the electorate voted (QUORUM_SHARE) and enough of those votes are yes
-- (PASS_SHARE). Refusals use TF2's reasons (GameUI_vote_failed_*).
local T = dofile ("tests/harness.lua")
local Vote = gameplay.vote
local PlayMode = system.play_mode
local Transaction = transaction

local DURATION, COOLDOWN = 20, 120 -- mp_vote_duration's and mp_vote_cooldown's defaults, as the server reads them

local function Facts (over)
	local facts =
	{
		electorate = { "alice", "bob", "carol", "dave", "erin" },
		mode = PlayMode.GAMEPLAY,
		enabled =
		{
			[Vote.KIND_MAP] = true,
			[Vote.KIND_RESET] = true,
			[Vote.KIND_SCRAMBLE] = true,
			[Vote.KIND_SUPPORT] = true,
			[Vote.KIND_DIFFICULTY] = true
		},
		duration = DURATION,
		cooldown = COOLDOWN,
		scramblePending = false,
		immune = {}
	}
	for k, v in pairs (over or {}) do facts [k] = v end
	return facts
end

local function Refused (kind, fn, ...)
	local ok, err = pcall (fn, ...)
	T.eq (ok,                                       false, "refused")
	T.eq (Transaction.IsRefusal (err, Vote.PLAYER), true,  "the player's refusal: " .. tostring (err and err.kind or err))
	T.eq (err.kind, kind)
end

local function Call (book, caller, kind, subject, now, facts)
	return Vote.Call (book,
		{
			caller = caller,
			kind = kind,
			subject = subject or ""
		}, now or 0, facts or Facts ())
end

T.test ("a called vote runs for the vote's duration with the caller's yes cast", function ()
	local book = Vote.New ()
	local vote = Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl", 100)
	T.eq (vote.kind,    Vote.KIND_MAP)
	T.eq (vote.subject, "cp_dustbowl")
	T.eq (vote.ends,    100 + DURATION)
	local yes, no = Vote.Tally (vote)
	T.eq (yes,                 1)
	T.eq (no,                  0)
	T.eq (Vote.Current (book), vote)
end)

T.test ("one vote at a time", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl")
	Refused (Vote.IN_PROGRESS, Call, book, "bob", Vote.KIND_RESET)
end)

T.test ("players cannot call a kick vote", function ()
	Refused (Vote.KICK_BY_REPORTS, Call, Vote.New (), "alice", Vote.KIND_KICK, "bob")
end)

T.test ("a kind the server disabled is refused", function ()
	local facts = Facts ()
	facts.enabled [Vote.KIND_SCRAMBLE] = nil
	Refused (Vote.DISABLED, Call, Vote.New (), "alice", Vote.KIND_SCRAMBLE, "", 0, facts)
end)

T.test ("restart, scramble and team help need the rounds running; map votes do not", function ()
	local sandbox = Facts ({ mode = PlayMode.SANDBOX })
	for _, kind in ipairs ({ Vote.KIND_RESET, Vote.KIND_SCRAMBLE, Vote.KIND_SUPPORT }) do
		Refused (Vote.MODE, Call, Vote.New (), "alice", kind, "", 0, sandbox)
	end
	T.eq (Call (Vote.New (), "alice", Vote.KIND_MAP, "cp_dustbowl", 0, sandbox).kind, Vote.KIND_MAP)
end)

T.test ("a scramble already set is refused", function ()
	Refused (Vote.SCRAMBLE_PENDING, Call, Vote.New (), "alice", Vote.KIND_SCRAMBLE, "", 0, Facts ({ scramblePending = true }))
end)

T.test ("a caller waits the cooldown between their votes; others need not", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl", 0)
	Vote.Finish (book, DURATION)
	Refused (Vote.COOLDOWN, Call, book, "alice", Vote.KIND_RESET, "", DURATION + 1)
	T.eq (Call (book, "bob", Vote.KIND_RESET, "", DURATION + 1).kind, Vote.KIND_RESET)
	Vote.Finish (book, 2 * DURATION + 1)
	T.eq (Call (book, "alice", Vote.KIND_RESET, "", COOLDOWN).kind, Vote.KIND_RESET, "after the cooldown")
end)

T.test ("only the electorate votes, once each", function ()
	local book = Vote.New ()
	local vote = Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl")
	Refused (Vote.NOT_VOTER,     Vote.Cast, book, "zed",   true)
	Refused (Vote.ALREADY_VOTED, Vote.Cast, book, "alice", false)
	Vote.Cast (book, "bob", false)
	Refused (Vote.ALREADY_VOTED, Vote.Cast, book, "bob", true)
	local yes, no = Vote.Tally (vote)
	T.eq (yes, 1)
	T.eq (no,  1)
end)

T.test ("casting with no vote running is refused", function ()
	Refused (Vote.NO_VOTE, Vote.Cast, Vote.New (), "alice", true)
end)

T.test ("a vote passes with a quorum and enough yes votes", function ()
	T.defined (Vote.QUORUM_SHARE, "Vote.QUORUM_SHARE")
	T.defined (Vote.PASS_SHARE,   "Vote.PASS_SHARE")
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl")
	Vote.Cast (book, "bob",   true)
	Vote.Cast (book, "carol", true)
	local result = Vote.Finish (book, DURATION)
	T.eq (result.passed,       true)
	T.eq (Vote.Current (book), nil)
end)

T.test ("too few voters fail it for quorum", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl")
	local result = Vote.Finish (book, DURATION)
	T.eq (result.passed, false)
	T.eq (result.why,    Vote.FAILED_QUORUM)
end)

T.test ("too few yes votes fail it", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl")
	Vote.Cast (book, "bob",   false)
	Vote.Cast (book, "carol", false)
	local result = Vote.Finish (book, DURATION)
	T.eq (result.passed, false)
	T.eq (result.why,    Vote.FAILED_YES)
end)

T.test ("a vote is not over before its time, unless everyone has voted", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl", 0, Facts ({ electorate = { "alice", "bob" } }))
	T.eq (Vote.Finish (book, DURATION - 1), nil, "still running")
	Vote.Cast (book, "bob", true)
	T.eq (Vote.Finish (book, 1).passed, true, "everyone voted: over at once")
end)

T.test ("reports start a kick vote, without a caller, the target not voting", function ()
	local book = Vote.New ()
	local vote = Vote.StartKick (book, "bob", "cheating", 0, Facts ())
	T.eq (vote.kind,    Vote.KIND_KICK)
	T.eq (vote.subject, "bob")
	T.eq (vote.reason,  "cheating")
	local yes = Vote.Tally (vote)
	T.eq (yes, 0, "no caller's yes")
	Refused (Vote.NOT_VOTER, Vote.Cast, book, "bob", false)
end)

T.test ("a kick reports start while a vote runs waits for it to end", function ()
	local book = Vote.New ()
	local first = Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl")
	T.eq (Vote.StartKick (book, "bob", "idle", 0, Facts ()), nil, "queued")
	T.eq (Vote.Current (book), first)
	Vote.Finish (book, DURATION)
	local kick = Vote.Next (book, DURATION, Facts ())
	T.eq (kick.kind,    Vote.KIND_KICK)
	T.eq (kick.subject, "bob")
	T.eq (kick.ends,    DURATION + DURATION)
end)

T.test ("an immune player is never put to a kick vote", function ()
	Refused (Vote.IMMUNE, Vote.StartKick, Vote.New (), "dave", "idle", 0, Facts ({ immune = { dave = true } }))
end)

T.test ("a player who leaves no longer counts; a kick's target leaving ends it", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_MAP, "cp_dustbowl", 0, Facts ({ electorate = { "alice", "bob", "carol" } }))
	Vote.Cast (book, "bob", true)
	Vote.Leave (book, "bob")
	local yes = Vote.Tally (Vote.Current (book))
	T.eq (yes, 1, "bob's vote went with him")
	Vote.Finish (book, DURATION)
	Vote.StartKick (book, "carol", "idle", 0, Facts ({ electorate = { "alice", "carol", "dave" } }))
	local ended = Vote.Leave (book, "carol")
	T.eq (ended ~= nil, true, "the kick is over")
	T.eq (ended.passed, true, "the target is gone, as the vote wanted")
	T.eq (Vote.Current (book), nil)
end)

-- A vote of choices (the server's next-map vote, as TF2's nextlevel vote
-- with sv_vote_issue_nextlevel_choicesmode): each voter picks one option;
-- the most picked wins, the first listed of a tie, once CHOICE_QUORUM_SHARE
-- of the electorate picked.
T.defined (Vote.CHOICE_QUORUM_SHARE, "CHOICE_QUORUM_SHARE")
local MAPS = { "pl_badwater", "pl_goldrush", "cp_steel" }

T.test ("a vote of choices offers its options, with no choice cast for anyone", function ()
	local book = Vote.New ()
	local vote = Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 100, Facts ())
	T.eq (Vote.Current (book),                    vote,           "running")
	T.eq (vote.ends,                              100 + DURATION, "for the vote's duration")
	T.eq (#vote.options,                          3,              "its options")
	T.eq (table.concat (Vote.Counts (vote), " "), "0 0 0",        "nobody has chosen")
end)

T.test ("a voter picks an option by its number, once", function ()
	local book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	Vote.Cast (book, "alice", 2)
	T.eq (table.concat (Vote.Counts (Vote.Current (book)), " "), "0 1 0", "the second")
	Refused (Vote.ALREADY_VOTED, Vote.Cast, book, "alice", 3)
	Refused (Vote.NOT_A_CHOICE,  Vote.Cast, book, "bob",   4)
	Refused (Vote.NOT_A_CHOICE,  Vote.Cast, book, "bob",   true)
end)

T.test ("a yes-or-no vote takes no option", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_RESET)
	Refused (Vote.NOT_A_CHOICE, Vote.Cast, book, "bob", 1)
end)

T.test ("the most picked option wins, the first listed of a tie", function ()
	local book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	Vote.Cast (book, "alice", 3)
	Vote.Cast (book, "bob",   2)
	Vote.Cast (book, "carol", 3)
	local ended = Vote.Finish (book, DURATION)
	T.eq (ended.passed, true, "passed")
	T.eq (ended.choice, 3,    "the most picked")
	book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	Vote.Cast (book, "alice", 3)
	Vote.Cast (book, "bob",   2)
	T.eq (Vote.Finish (book, DURATION).choice, 2, "a tie: the first listed")
end)

-- Nobody picking leaves the choice to chance, so an idle server moves on
-- instead of reloading its map.
T.test ("a vote of choices needs only a few voters; with none it picks at random", function ()
	local book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	local drawn
	local ended = Vote.Finish (book, DURATION, false, function (n) drawn = n return 2 end)
	T.eq (drawn,        #MAPS, "drawn from every option")
	T.eq (ended.passed, true,  "nobody chose: still a map")
	T.eq (ended.choice, 2,     "the one drawn")
	book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, { electorate = {}, duration = DURATION })
	T.eq (Vote.Finish (book, 0, false, function () return 3 end), nil, "an empty server waits out the vote too")
	T.eq (Vote.Finish (book, DURATION, false, function () return 3 end).choice, 3, "then draws")
	book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	Vote.Cast (book, "alice", 1)
	T.eq (Vote.Finish (book, DURATION).passed, true, "one of five is enough")
end)

T.test ("a vote of choices waits for the running vote, then starts", function ()
	local book = Vote.New ()
	Call (book, "alice", Vote.KIND_RESET)
	T.eq (Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ()), nil, "queued")
	Vote.Finish (book, DURATION)
	local vote = Vote.Next (book, DURATION, Facts ())
	T.eq (vote.kind, Vote.KIND_NEXTMAP,   "started next")
	T.eq (vote.ends, DURATION + DURATION, "for its own duration")
end)

T.test ("a vote may be closed before its time, counting what was cast", function ()
	local book = Vote.New ()
	Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	Vote.Cast (book, "alice", 2)
	T.eq (Vote.Finish (book, 1), nil, "still running")
	local ended = Vote.Finish (book, 1, true)
	T.eq (ended.choice,        2,   "closed now")
	T.eq (Vote.Current (book), nil, "over")
end)

T.test ("a voter's ballot says what they cast, so their card can show it", function ()
	local book = Vote.New ()
	local vote = Call (book, "alice", Vote.KIND_RESET)
	Vote.Cast (book, "bob", false)
	T.eq (Vote.Ballot (vote, "alice"), Vote.BALLOT_YES,  "the caller's yes")
	T.eq (Vote.Ballot (vote, "bob"),   Vote.BALLOT_NO,   "a no")
	T.eq (Vote.Ballot (vote, "carol"), Vote.BALLOT_NONE, "not cast yet")
	book = Vote.New ()
	vote = Vote.StartChoices (book, Vote.KIND_NEXTMAP, MAPS, 0, Facts ())
	Vote.Cast (book, "alice", 3)
	T.eq (Vote.Ballot (vote, "alice"), 3,                "the option picked")
	T.eq (Vote.Ballot (vote, "bob"),   Vote.BALLOT_NONE, "not picked yet")
end)

-- The running vote as one player hears it (game_vote_state), for Heard.
local function Heard (running, ends, cast)
	return
	{
		running = running,
		question = "Restart the round?",
		ends = ends or 20,
		cast = cast or Vote.BALLOT_NONE
	}
end

T.test ("a vote starting is heard, and so is a new vote after it", function ()
	T.eq (Vote.Heard (Heard (false), Heard (true)),        Vote.HEARD_STARTED, "none ran before")
	T.eq (Vote.Heard (Heard (true, 20), Heard (true, 45)), Vote.HEARD_STARTED, "another vote, at once")
	T.eq (Vote.Heard (Heard (false), Heard (true, 20, Vote.BALLOT_YES)), Vote.HEARD_STARTED,
		"the caller hears it start, not their own yes")
end)

T.test ("a player's own cast is heard once, as it lands", function ()
	T.eq (Vote.Heard (Heard (true), Heard (true, 20, Vote.BALLOT_NO)), Vote.HEARD_CAST, "their no")
	T.eq (Vote.Heard (Heard (true), Heard (true, 20, 3)), Vote.HEARD_CAST, "their pick")
	T.eq (Vote.Heard (Heard (true, 20, Vote.BALLOT_NO), Heard (true, 20, Vote.BALLOT_NO)), nil, "someone else's cast")
end)

T.test ("nothing to hear while no vote runs, or as one ends", function ()
	T.eq (Vote.Heard (Heard (false), Heard (false)), nil)
	T.eq (Vote.Heard (Heard (true), Heard (false)), nil, "its result is heard instead")
end)

-- Help Other Team (decision Q6) ------------------------------------------------------

local Teams = gameplay.teams
local TEAMS =
{
	alice = Teams.RED,
	bob = Teams.RED,
	carol = Teams.BLUE,
	dave = Teams.BLUE,
	erin = Teams.SPECTATOR
}

local function SupportFacts (over)
	local facts = Facts (
		{
			teams = TEAMS,
			supported = Teams.UNASSIGNED
		}
	)
	for k, v in pairs (over or {}) do facts [k] = v end
	return facts
end

T.test ("a support vote helps the other team, and only the caller's team votes", function ()
	local book = Vote.New ()
	local vote = Call (book, "alice", Vote.KIND_SUPPORT, "", 0, SupportFacts ())
	T.eq (vote.subject,        Teams.BLUE, "the team helped is the other one")
	T.eq (vote.electorateSize, 2,          "alice and bob")
	T.eq (vote.voters.carol,   nil,        "the helped team does not vote")
	T.eq (vote.voters.erin,    nil,        "nor do spectators")
end)

T.test ("a team already helped cannot be helped again", function ()
	Refused (Vote.ALREADY_SUPPORTED, Call, Vote.New (), "alice", Vote.KIND_SUPPORT, "", 0, SupportFacts ({ supported = Teams.BLUE }))
end)

T.test ("a caller on no game team cannot call a support vote", function ()
	Refused (Vote.NOT_ON_TEAM, Call, Vote.New (), "erin", Vote.KIND_SUPPORT, "", 0, SupportFacts ())
end)

-- Soldier Difficulty ---------------------------------------------------------------

T.test ("a difficulty vote names one of the levels", function ()
	local vote = Call (Vote.New (), "alice", Vote.KIND_DIFFICULTY, "hard", 0, Facts ({ difficulty = "normal" }))
	T.eq (vote.subject,                  "hard",                              "the level")
	T.eq (Vote.DifficultyLevel ("hard"), Vote.DifficultyLevel ("normal") + 1, "levels are in order")
	Refused (Vote.NOT_A_CHOICE, Call, Vote.New (), "alice", Vote.KIND_DIFFICULTY, "impossible", 0, Facts ({ difficulty = "normal" }))
end)

T.test ("the levels are the soldiers' marksmanship levels, in order", function ()
	local Marksmanship = T.require ("battle_brawlers.marksmanship")
	T.eq (Vote.DifficultyLevel ("easy"),   Marksmanship.EASY,   "easy")
	T.eq (Vote.DifficultyLevel ("normal"), Marksmanship.NORMAL, "normal")
	T.eq (Vote.DifficultyLevel ("hard"),   Marksmanship.HARD,   "hard")
	T.eq (Vote.DifficultyLevel ("expert"), Marksmanship.EXPERT, "expert")
end)

T.test ("a difficulty vote for the level already set is refused", function ()
	Refused (Vote.SAME_DIFFICULTY, Call, Vote.New (), "alice", Vote.KIND_DIFFICULTY, "normal", 0, Facts ({ difficulty = "normal" }))
end)

T.finish ()
