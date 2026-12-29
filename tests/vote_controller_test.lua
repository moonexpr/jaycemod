-- vote_controller (Sandcastle's entities/vote_controller, CVoteController): one vote at a time on
-- its registered issues, called by a player (TryCreateVote) or started by the server (StartKick
-- from reports, StartChoices for the next map). The valid voters are the connected humans, never a
-- bot; the caller's yes is cast for them, and a vote closes once everyone has voted, or at its
-- time. It passes when enough of its voters voted (QUORUM_SHARE) and enough of those votes are
-- yes (PASS_SHARE); a passed vote's command runs sv_vote_command_delay later. Refusals use TF2's
-- reasons (GameUI_vote_failed_*). Run in fake_votes' world.
local T = dofile ("tests/harness.lua")
local Votes = assert (loadfile ("tests/fake_votes.lua")) (T)
-- What players read is phrases (Sandcastle's includes/phrases.lua), read here as Describe writes them.
local Said = T.GAMEMODE:Include ("phrases").Describe
local Player, Five, Last = Votes.Player, Votes.Five, Votes.Last

local DURATION, COOLDOWN, DELAY = 20, 120, 2 -- mp_vote_duration's, mp_vote_cooldown's, sv_vote_command_delay's

local function World (players, opts)
	local s = Votes.World (players, opts)
	return s, s.controller
end

T.test ("a called vote runs for the vote's duration with the caller's yes cast", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s, vc = World ({ alice, bob, carol, dave, erin })
	T.eq (vc:TryCreateVote (alice, "nextlevel", "cp_dustbowl"), true, "issue names are case-free")
	local vote = vc:GetVote ()
	T.eq (vote.issue.name, "NextLevel")
	T.eq (vote.subject,    "cp_dustbowl")
	T.eq (vote.ends,       s.now + DURATION)
	T.eq (vc:GetActiveIssueIndex (), select (2, vc:FindIssue ("NextLevel")), "the active issue, networked")
	T.eq (vc:GetVoteOption1 (),      1,                                      "the caller's yes")
	T.eq (vc:GetVoteOption2 (),    0)
	T.eq (vc:GetPotentialVotes (), 5)
end)

T.test ("the voters are the humans: bots never vote", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local bot = Player ("Bot01", { bot = true })
	local _, vc = World ({ alice, bob, bot })
	vc:TryCreateVote (alice, "RestartGame")
	T.eq (vc:GetPotentialVotes (), 2)
	T.eq (vc:TryCastVote (bot, 1) ~= vc.CAST_OK, true, "a bot's cast is refused")
end)

T.test ("one vote at a time", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local _, vc = World ({ alice, bob, carol })
	vc:TryCreateVote (alice, "NextLevel", "cp_dustbowl")
	local ok, why = vc:TryCreateVote (bob, "RestartGame")
	T.eq (ok,  false)
	T.eq (why, vc.IN_PROGRESS)
end)

T.test ("players cannot call a kick vote", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local _, vc = World ({ alice, bob })
	local ok, why = vc:TryCreateVote (alice, "Kick", "Bob")
	T.eq (ok,         false)
	T.eq (Said (why), "sandcastle.vote.kick.report_instead")
end)

T.test ("an issue the server disabled is refused, and every vote while voting is off", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s, vc = World ({ alice, bob })
	s.convars.mp_vote_reset_enabled = 0
	T.eq (select (2, vc:TryCreateVote (alice, "RestartGame")), vc.ISSUE_DISABLED)
	s.convars.sv_allow_votes = 0
	T.eq (select (2, vc:TryCreateVote (alice, "NextLevel", "cp_dustbowl")), vc.VOTING_DISABLED)
end)

T.test ("restart and scramble need a game running; map votes do not", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local _, vc = World ({ alice, bob }, { active = false })
	T.eq (select (2, vc:TryCreateVote (alice, "RestartGame")),   vc.NEEDS_ROUNDS)
	T.eq (select (2, vc:TryCreateVote (alice, "ScrambleTeams")), vc.NEEDS_ROUNDS)
	T.eq (vc:TryCreateVote (alice, "NextLevel", "cp_dustbowl"),  true)
end)

T.test ("a scramble already set is refused", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s, vc = World ({ alice, bob })
	s.scramblePending = true
	T.eq (Said (select (2, vc:TryCreateVote (alice, "ScrambleTeams"))), "sandcastle.vote.scrambleteams.pending")
end)

T.test ("a caller waits the cooldown between their votes; others need not", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s, vc = World ({ alice, bob, carol })
	vc:TryCreateVote (alice, "NextLevel", "cp_dustbowl")
	s.Advance (DURATION + 5 + 1)
	local ok, why = vc:TryCreateVote (alice, "RestartGame")
	T.eq (ok,         false)
	T.eq (Said (why), vc.COOLDOWN .. "(" .. (COOLDOWN - (DURATION + 6)) .. ")")
	T.eq (vc:TryCreateVote (bob, "RestartGame"), true, "bob calls his own")
end)

T.test ("each voter votes once, and only on the vote's options", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local _, vc = World ({ alice, bob, carol })
	vc:TryCreateVote (alice, "NextLevel", "cp_dustbowl")
	T.eq (vc:TryCastVote (alice, 1), vc.CAST_FAIL_DUPLICATE,    "the caller voted yes already")
	T.eq (vc:TryCastVote (alice, 2), vc.CAST_FAIL_NO_CHANGES,   "and may not change it")
	T.eq (vc:TryCastVote (bob, 3),   vc.CAST_FAIL_SYSTEM_ERROR, "a yes-or-no vote has two options")
	T.eq (vc:TryCastVote (bob, 2), vc.CAST_OK)
	T.eq (vc:GetVoteOption2 (),    1)
end)

T.test ("casting with no vote running is refused", function ()
	local alice = Player ("Alice")
	local _, vc = World ({ alice })
	T.eq (vc:TryCastVote (alice, 1), vc.CAST_FAIL_NO_ACTIVE_ISSUE)
end)

T.test ("a vote passes with a quorum and enough yes votes, its command run after the delay", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s, vc = World ({ alice, bob, carol, dave, erin })
	vc:TryCreateVote (alice, "NextLevel", "pl_badwater")
	vc:TryCastVote (bob,   1)
	vc:TryCastVote (carol, 2)
	s.Advance (DURATION)
	T.eq (Said (Last (dave, "sand_vote_pass").text), "sandcastle.vote.nextlevel.passed(pl_badwater)")
	T.eq (#s.commands, 0, "not yet")
	s.Advance (DELAY)
	T.eq (s.commands [1], "nextlevel pl_badwater")
end)

T.test ("too few voters fail it for quorum", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s, vc = World ({ alice, bob, carol, dave, erin })
	vc:TryCreateVote (alice, "NextLevel", "pl_badwater")
	vc:TryCastVote (bob, 1)
	s.Advance (DURATION + DELAY)
	T.eq (Last (carol, "sand_vote_fail").text, vc.FAILED_QUORUM)
	T.eq (#s.commands,                         0)
end)

T.test ("too few yes votes fail it", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s, vc = World ({ alice, bob, carol, dave, erin })
	vc:TryCreateVote (alice, "NextLevel", "pl_badwater")
	vc:TryCastVote (bob,   2)
	vc:TryCastVote (carol, 2)
	s.Advance (DURATION + DELAY)
	T.eq (Last (dave, "sand_vote_fail").text, vc.FAILED_YES)
end)

T.test ("a vote is not over before its time, unless everyone has voted", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s, vc = World ({ alice, bob, carol })
	vc:TryCreateVote (alice, "RestartGame")
	vc:TryCastVote (bob, 1)
	s.Advance (DURATION - 1)
	T.eq (vc:GetVote ().result, nil, "still running")
	vc:TryCastVote (carol, 1)
	T.eq (vc:GetVote ().result.passed, true, "everyone voted: over")
end)

-- The caller's yes is cast as the vote starts: a vote whose only voter is the caller (one human
-- among bots) is over as it starts, and nobody sees it run.
T.test ("a vote everyone has voted in as it starts ends at once, with no running vote sent", function ()
	local alice = Player ("Alice")
	local bots = { Player ("Bot01", { bot = true }), Player ("Bot02", { bot = true }) }
	local s, vc = World ({ alice, bots [1], bots [2] })
	vc:TryCreateVote (alice, "NextLevel", "pl_badwater")
	T.eq (Votes.Got (alice, "sand_vote_start"),       false,                                           "no card")
	T.eq (Said (Last (alice, "sand_vote_pass").text), "sandcastle.vote.nextlevel.passed(pl_badwater)", "passed at once")
	s.Advance (DELAY)
	T.eq (s.commands [1], "nextlevel pl_badwater", "its effect")
end)

T.test ("a new vote may be called once the last one's result has shown", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s, vc = World ({ alice, bob })
	vc:TryCreateVote (alice, "RestartGame")
	vc:TryCastVote (bob, 1)
	T.eq (select (2, vc:TryCreateVote (bob, "ScrambleTeams")), vc.IN_PROGRESS, "the result still showing")
	s.Advance (5)
	T.eq (vc:IsVoteActive (),                      false)
	T.eq (vc:TryCreateVote (bob, "ScrambleTeams"), true)
end)

T.test ("reports start a kick vote, without a caller, the target not voting", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s, vc = World ({ alice, bob, carol, dave, erin })
	T.eq (vc:StartKick (bob, "cheating"), true)
	local vote = vc:GetVote ()
	T.eq (vote.issue.name, "Kick")
	T.eq (vote.caller,     nil)
	T.eq (vc:GetPotentialVotes (), 4, "bob does not vote")
	T.eq (vc:GetVoteOption1 (),    0, "nobody's yes cast for them")
	T.eq (vc:TryCastVote (bob, 2) ~= vc.CAST_OK,           true)
	T.eq (Said (Last (alice, "sand_vote_start").question), "sandcastle.vote.kick.display(Bob, sandcastle.vote.kick.reason.cheating)")
	for _, ply in ipairs ({ alice, carol, dave, erin }) do vc:TryCastVote (ply, 1) end
	s.Advance (DELAY)
	T.eq (s.kicked [1].ply, bob)
end)

T.test ("a kick reports start while a vote runs waits for it to end", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s, vc = World ({ alice, bob, carol })
	vc:TryCreateVote (alice, "NextLevel", "cp_dustbowl")
	vc:StartKick (bob, "idle")
	T.eq (vc:GetVote ().issue.name, "NextLevel")
	s.Advance (DURATION + 5)
	T.eq (vc:GetVote ().issue.name, "Kick", "the kick follows")
end)

T.test ("an immune player is never put to a kick vote", function ()
	local alice, admin = Player ("Alice"), Player ("Admin", { held = { [Votes.PLAYERS] = true } })
	local _, vc = World ({ alice, admin })
	local ok, why = vc:StartKick (admin, "idle")
	T.eq (ok,            false)
	T.eq (why,           vc.IMMUNE)
	T.eq (vc:GetVote (), nil)
end)

T.test ("a player who leaves no longer counts; a kick's target leaving ends it, kicking nobody", function ()
	local alice, bob, carol, dave = Player ("Alice"), Player ("Bob"), Player ("Carol"), Player ("Dave")
	local s, vc = World ({ alice, bob, carol, dave })
	vc:TryCreateVote (alice, "RestartGame")
	vc:TryCastVote (bob, 1)
	vc:PlayerLeft (bob)
	T.eq (vc:GetPotentialVotes (), 3)
	T.eq (vc:GetVoteOption1 (), 1, "bob's yes left with him")
	vc:CancelCurrentVote ()
	vc:StartKick (carol, "idle")
	vc:PlayerLeft (carol)
	T.eq (vc:GetVote ().result.passed, true, "over, as it wanted")
	s.Advance (DELAY)
	T.eq (#s.kicked, 0, "nobody left to kick")
end)

-- Votes of choices -------------------------------------------------------------------------------

local OPTIONS = { "cp_steel", "pl_goldrush", "koth_viaduct" }

local function Choices (vc)
	vc:StartChoices (vc:FindIssue ("NextLevel"), OPTIONS)
	return vc:GetVote ()
end

T.test ("a vote of choices offers its options, with no choice cast for anyone", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local _, vc = World ({ alice, bob })
	local vote = Choices (vc)
	T.eq (#vote.options,                                               3)
	T.eq (vc:GetVoteOption1 (),                                        0)
	T.eq (table.concat (Last (alice, "sand_vote_start").options, " "), table.concat (OPTIONS, " "))
	T.eq (Said (Last (alice, "sand_vote_start").question),             "sandcastle.vote.nextlevel.display_choices")
end)

T.test ("a voter picks an option by its number, once", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local _, vc = World ({ alice, bob })
	Choices (vc)
	T.eq (vc:TryCastVote (alice, 3), vc.CAST_OK)
	T.eq (vc:GetVoteOption3 (),      1)
	T.eq (vc:TryCastVote (alice, 1), vc.CAST_FAIL_NO_CHANGES)
	T.eq (vc:TryCastVote (bob, 4), vc.CAST_FAIL_SYSTEM_ERROR, "no fourth option")
end)

T.test ("the most picked option wins, the first listed of a tie", function ()
	local alice, bob, carol, dave = Player ("Alice"), Player ("Bob"), Player ("Carol"), Player ("Dave")
	local s, vc = World ({ alice, bob, carol, dave })
	Choices (vc)
	vc:TryCastVote (alice, 3)
	vc:TryCastVote (bob,   2)
	vc:TryCastVote (carol, 3)
	s.Advance (DURATION + DELAY)
	T.eq (s.commands [#s.commands], "nextlevel koth_viaduct")
	local tie, tvc = World ({ alice, bob })
	Choices (tvc)
	tvc:TryCastVote (alice, 3)
	tvc:TryCastVote (bob,   2)
	tie.Advance (DELAY)
	T.eq (tie.commands [#tie.commands], "nextlevel pl_goldrush", "the first listed of the tie")
end)

T.test ("a vote of choices needs only a few voters; with none it draws one", function ()
	local s, vc = World ({})
	Choices (vc)
	s.Advance (DURATION + DELAY)
	T.eq (s.commands [1], "nextlevel cp_steel", "drawn")
	T.eq (vc:GetVote () == nil or vc:GetVote ().drawn, true)
end)

T.test ("a vote of choices waits for the running vote, then starts", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s, vc = World ({ alice, bob })
	vc:TryCreateVote (alice, "RestartGame")
	Choices (vc)
	T.eq (vc:GetVote ().issue.name, "RestartGame")
	s.Advance (DURATION + 5)
	T.eq (vc:GetVote ().options ~= nil, true, "the choices now")
end)

T.test ("the level changing counts a vote of choices at once and runs its command", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s, vc = World ({ alice, bob })
	Choices (vc)
	vc:TryCastVote (alice, 2)
	vc:OnLevelChange ()
	T.eq (s.commands [#s.commands], "nextlevel pl_goldrush")
	T.eq (vc:VotedNextLevel (), "pl_goldrush", "known before the change")
end)

-- The issues a player is offered (the Server tab) ------------------------------------------------

T.test ("the offers are the issues players call, each saying why it cannot be called now", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s, vc = World ({ alice, bob }, { active = false })
	local names, why = {}, {}
	for _, offer in ipairs (vc:ListIssues (alice)) do
		names [#names + 1] = offer.name
		why [offer.name] = offer.why
	end
	T.eq (table.concat (names, " "), "NextLevel RestartGame ScrambleTeams", "never the kick")
	T.eq (why.NextLevel,   "")
	T.eq (why.RestartGame, vc.NEEDS_ROUNDS)
	s.active = true
	vc:TryCreateVote (alice, "RestartGame")
	T.eq (vc:ListIssues (bob) [1].why, vc.IN_PROGRESS)
end)

T.finish ()
