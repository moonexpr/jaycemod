-- Votes on the server: Sandcastle's sv_votes.lua (the SDK's callvote, vote and listissues console
-- commands, each a claim the vote controller checks; the kick reports start, players leaving and the level
-- changing passed on to it), the issues Sandcastle registers with the controller and Wetsands'
-- (sv_vote_issues.lua), and what players hear: sand_vote_start, sand_vote_cast, sand_vote_pass,
-- sand_vote_fail, sand_vote_refused and sand_vote_issues. Run in fake_votes' world.
local T = dofile ("tests/harness.lua")
local Votes = assert (loadfile ("tests/fake_votes.lua")) (T)
-- What players read is phrases (Sandcastle's includes/phrases.lua), read here as Describe writes them.
local Said = T.GAMEMODE:Include ("phrases").Describe
local Player, Five, Last, Got = Votes.Player, Votes.Five, Votes.Last, Votes.Got
local RED, BLUE = Votes.RED, Votes.BLUE

local DURATION, DELAY, RESET = 20, 2, 5 -- mp_vote_duration's, sv_vote_command_delay's, the controller's reset

local World = Votes.World

T.test ("a new player is offered the maps a vote may name: the cycle's and the maplist's, once each, sorted", function ()
	local alice = Player ("Alice")
	local s = World ({ alice })
	s.ready (alice)
	local offers = Last (alice, "sand_vote_issues").issues
	T.eq (offers [1].name,  "NextLevel")
	T.eq (offers [1].style, "maps")
	local maps = {}
	for i, choice in ipairs (offers [1].choices) do maps [i] = choice.details end
	T.eq (table.concat (maps, ","), "cp_dustbowl,cp_steel,koth_viaduct,pl_badwater,pl_goldrush,pl_upward",
		"the cycle's comments and blanks left out, pl_badwater in both once")
end)

T.test ("a map vote may name a maplist map not in the cycle, never one in neither", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.CallVote (alice, "NextLevel", "pl_upward")
	T.eq (Got (bob, "sand_vote_start"), true, "a maplist map")
	local carol = Player ("Carol")
	local t = World ({ carol })
	t.CallVote (carol, "NextLevel", "gm_nowhere")
	T.eq (Said (Last (carol, "sand_vote_refused").text), "sandcastle.vote.nextlevel.unknown_map")
end)

T.test ("a call starts the vote for everyone, the caller's yes counted", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s = World ({ alice, bob, carol, dave, erin })
	s.CallVote (alice, "NextLevel", "cp_dustbowl")
	local start = Last (bob, "sand_vote_start")
	T.eq (start.issue,                    "NextLevel")
	T.eq (Said (start.question),          "sandcastle.vote.nextlevel.display(cp_dustbowl)")
	T.eq (start.caller,                   "Alice")
	T.eq (start.ends,                     s.now + DURATION)
	T.eq (s.controller:GetVoteOption1 (), 1)
	T.eq (start.mine,                           true,  "bob may vote")
	T.eq (Last (alice, "sand_vote_start").mine, false, "alice voted when she called it")
	T.eq (Last (alice, "sand_vote_start").cast, 1,     "her yes")
end)

T.test ("a voter hears their own cast land, the others' kept from them", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s = World ({ alice, bob, carol })
	s.CallVote (alice, "NextLevel", "cp_dustbowl")
	s.Vote (bob, 2)
	T.eq (Last (bob, "sand_vote_cast").option, 2)
	T.eq (Got (carol, "sand_vote_cast"),       false)
end)

T.test ("a player joining mid-vote sees it", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local players = { alice, bob }
	local s = World (players)
	s.CallVote (alice, "NextLevel", "cp_dustbowl")
	players [3] = carol
	s.ready (carol)
	T.eq (Said (Last (carol, "sand_vote_start").question), "sandcastle.vote.nextlevel.display(cp_dustbowl)")
	T.eq (Last (carol, "sand_vote_start").mine, false, "not one of its voters")
end)

T.test ("an issue the server disabled is refused with the server's reason", function ()
	local alice = Player ("Alice")
	local s = World ({ alice }, { convars = { mp_vote_scramble_enabled = 0 } })
	s.CallVote (alice, "ScrambleTeams")
	T.eq (Said (Last (alice, "sand_vote_refused").text), "sandcastle.vote.refused.issue_disabled")
end)

T.test ("an issue there is none of is refused", function ()
	local alice = Player ("Alice")
	local s = World ({ alice })
	s.CallVote (alice, "ExtendLevel")
	T.eq (Said (Last (alice, "sand_vote_refused").text), "sandcastle.vote.refused.no_issue")
end)

T.test ("callvote alone lists the issues in the console", function ()
	local alice = Player ("Alice")
	local s = World ({ alice })
	s.concommands.callvote (alice, "callvote", {})
	T.eq (table.concat (alice.console, " "), "NextLevel RestartGame ScrambleTeams")
end)

T.test ("a vote that passes when its time is up runs its command: the next map", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s = World ({ alice, bob, carol, dave, erin })
	s.CallVote (alice, "NextLevel", "pl_badwater")
	s.Vote (bob,   1)
	s.Vote (carol, 1)
	s.Advance (DURATION + DELAY)
	T.eq (Said (Last (dave, "sand_vote_pass").text), "sandcastle.vote.nextlevel.passed(pl_badwater)")
	T.eq (s.commands [1],                            "nextlevel pl_badwater")
end)

T.test ("everyone voting ends it at once; restart and scramble run through the rounds", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.CallVote (alice, "RestartGame")
	s.Vote (bob, 1)
	s.Advance (RESET)
	T.eq (s.restarts, 1)
	s.CallVote (bob, "ScrambleTeams")
	s.Vote (alice, 1)
	s.Advance (DELAY)
	T.eq (s.scrambles, 1)
end)

-- The caller's yes is cast as the vote starts: a vote whose only voter is the caller (one human
-- among bots) is over as it starts, and no card is shown for it.
T.test ("a vote everyone has voted in as it starts ends at once, with no running vote sent", function ()
	local alice = Player ("Alice")
	local s = World ({ alice, Player ("Bot01", { bot = true }) })
	s.CallVote (alice, "NextLevel", "pl_badwater")
	T.eq (Got (alice, "sand_vote_start"),             false, "no running vote sent")
	T.eq (Said (Last (alice, "sand_vote_pass").text), "sandcastle.vote.nextlevel.passed(pl_badwater)", "passed at once")
	s.Advance (DELAY)
	T.eq (s.commands [1], "nextlevel pl_badwater", "its effect")
end)

T.test ("a failed vote says why and changes nothing", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s = World ({ alice, bob, carol, dave, erin })
	s.CallVote (alice, "NextLevel", "pl_badwater")
	s.Advance (DURATION + DELAY)
	T.eq (Said (Last (bob, "sand_vote_fail").text), "sandcastle.vote.failed.quorum")
	T.eq (#s.commands,                              0)
end)

T.test ("reports start a kick vote that kicks when it passes", function ()
	local alice, bob, carol, dave, erin = Five ()
	local s = World ({ alice, bob, carol, dave, erin })
	s.controller:StartKick (bob, "cheating")
	T.eq (Last (alice, "sand_vote_start").issue, "Kick")
	T.eq (Last (bob, "sand_vote_start").mine, false, "the target does not vote")
	for _, ply in ipairs ({ alice, carol, dave, erin }) do s.Vote (ply, 1) end
	s.Advance (DELAY)
	T.eq (s.kicked [1].ply, bob)
end)

T.test ("an admin reported enough is not put to a vote", function ()
	local alice, admin = Player ("Alice"), Player ("Admin", { held = { [Votes.PLAYERS] = true } })
	local s = World ({ alice, admin })
	s.controller:StartKick (admin, "idle")
	T.eq (Got (alice, "sand_vote_start"), false)
end)

T.test ("a kick's target leaving ends the vote", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s = World ({ alice, bob, carol })
	s.controller:StartKick (bob, "idle")
	s.hooks.PlayerDisconnected (bob)
	T.eq (Got (alice, "sand_vote_pass"), true)
	s.Advance (DELAY)
	T.eq (#s.kicked, 0, "nobody left to kick")
end)

T.test ("a cast with no vote running is refused, not an error", function ()
	local alice = Player ("Alice")
	local s = World ({ alice })
	s.Vote (alice, 1)
	T.eq (Said (Last (alice, "sand_vote_refused").text), "sandcastle.vote.cast.no_vote")
end)

T.test ("a player's commands are held to a rate", function ()
	local alice = Player ("Alice")
	local s = World ({ alice })
	for _ = 1, 10 do s.Vote (alice, 1) end
	local refused = 0
	for _, got in ipairs (alice.got) do
		if got.name == "sand_vote_refused" then refused = refused + 1 end
	end
	T.eq (refused < 10, true, "the rest dropped")
end)

-- The next-map vote (mp_vote_nextmap_enabled): once the match is one round from its end or over,
-- the server calls a vote of three maps from the maplist, two of this map's mode and one of
-- another's; the most picked becomes nextlevel.
local function NextMapVote (ply)
	local start = Last (ply, "sand_vote_start")
	if not start or #start.options == 0 then return nil end
	if Last (ply, "sand_vote_pass") or Last (ply, "sand_vote_fail") then return nil end
	return start
end

T.test ("nothing is called while the match has rounds to go", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.Advance (5)
	T.eq (NextMapVote (alice), nil, "no vote")
end)

T.test ("one round from the match's end, the vote offers two maps of this mode and one of another", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.match.maxrounds, s.match.roundsPlayed = 3, 2
	s.Advance (1)
	local start = NextMapVote (alice)
	T.eq (start ~= nil,   true, "called")
	T.eq (#start.options, 3,    "three maps")
	local payload = 0
	for _, map in ipairs (start.options) do
		T.eq (map ~= s.map, true, "not this map")
		if map:sub (1, 3) == "pl_" then payload = payload + 1 end
	end
	T.eq (payload,    2,    "two of this map's mode")
	T.eq (start.mine, true, "everyone may pick")
end)

T.test ("the match over calls it too, and only once a map", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.match.over = true
	s.Advance (1)
	T.eq (NextMapVote (alice) ~= nil, true, "called")
	s.Advance (DURATION + RESET + 1)
	local starts = 0
	for _, got in ipairs (alice.got) do
		if got.name == "sand_vote_start" then starts = starts + 1 end
	end
	T.eq (starts, 1, "not called again")
end)

T.test ("no vote when it is off, or the next map is already set", function ()
	local alice = Player ("Alice")
	local off = World ({ alice }, { nextmapEnabled = false })
	off.match.over = true
	off.Advance (1)
	T.eq (NextMapVote (alice), nil, "switched off")
	local bob = Player ("Bob")
	local set = World ({ bob }, { nextlevel = "cp_dustbowl" })
	set.match.over = true
	set.Advance (1)
	T.eq (NextMapVote (bob), nil, "a map vote already chose")
end)

T.test ("the most picked map becomes the next level", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s = World ({ alice, bob, carol })
	s.match.over = true
	s.Advance (1)
	local options = NextMapVote (alice).options
	s.Vote (alice, 3)
	T.eq (table.concat (s.controller:GetOptionCounts (), " ", 1, 3), "0 0 1", "the picks so far")
	s.Vote (bob, 3)
	s.Advance (DURATION + DELAY)
	T.eq (Last (carol, "sand_vote_pass") ~= nil, true,                        "passed")
	T.eq (s.commands [#s.commands],              "nextlevel " .. options [3], "the next level")
	T.eq (s.controller:VotedNextLevel (),        options [3],                 "known at once")
end)

T.test ("nobody picking, or nobody on the server, draws one of the maps", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.match.over = true
	s.Advance (1)
	local options = NextMapVote (alice).options
	s.Advance (DURATION + DELAY)
	T.eq (Last (alice, "sand_vote_pass") ~= nil, true,        "a map all the same")
	T.eq (s.controller:VotedNextLevel (),        options [1], "the one drawn")
	local empty = World ({})
	empty.match.over = true
	empty.Advance (DURATION + DELAY + 1)
	local drawn = empty.controller:VotedNextLevel ()
	T.eq (drawn ~= nil and drawn ~= empty.map, true, "an empty server moves on")
end)

-- An empty server at the match's end goes to a map without a nav mesh, so it builds one while
-- idle, unless players picked or an admin set the next map.
local NO_NAV = { cp_steel = true, koth_viaduct = true, pl_badwater = true, pl_upward = true } -- pl_goldrush has none

T.test ("an empty server at the match's end goes to a map without a nav mesh", function ()
	local s = World ({}, { navs = NO_NAV })
	s.match.over = true
	s.Advance (1)
	s.hooks.Internal_MapChange ()
	T.eq (s.controller:VotedNextLevel (), "pl_goldrush",           "the map with none")
	T.eq (s.commands [#s.commands],       "nextlevel pl_goldrush", "set as nextlevel")
end)

T.test ("players who drew a map by not voting, then left, still send an empty server to a map without one", function ()
	local alice = Player ("Alice")
	local players = { alice }
	local s = World (players, { navs = NO_NAV })
	s.match.maxrounds, s.match.roundsPlayed = 3, 2
	s.Advance (DURATION + DELAY + 1)
	T.eq (s.controller:VotedNextLevel () ~= nil, true, "drawn while they were on")
	table.remove (players)
	s.hooks.Internal_MapChange ()
	T.eq (s.controller:VotedNextLevel (), "pl_goldrush", "the map with none once empty")
end)

T.test ("a map players picked, or an admin's nextlevel, stands on an empty server", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local players = { alice, bob }
	local s = World (players, { navs = NO_NAV })
	s.match.over = true
	s.Advance (1)
	local options = NextMapVote (alice).options
	s.Vote (alice, 2)
	players [1], players [2] = nil, nil
	s.hooks.Internal_MapChange ()
	T.eq (s.controller:VotedNextLevel (), options [2], "their pick")
	local set = World ({}, { navs = NO_NAV, nextlevel = "cp_steel" })
	set.match.over = true
	set.Advance (1)
	set.hooks.Internal_MapChange ()
	T.eq (set.controller:VotedNextLevel (), nil, "the admin's nextlevel left alone")
end)

T.test ("a vote still running when the level changes is counted first", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.match.over = true
	s.Advance (1)
	local options = NextMapVote (alice).options
	s.Vote (alice, 2)
	s.hooks.Internal_MapChange ()
	T.eq (s.controller:VotedNextLevel (),      options [2], "known before the change")
	T.eq (Last (bob, "sand_vote_pass") ~= nil, true,        "over")
end)

T.test ("a third option on a yes-or-no vote is refused", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob })
	s.CallVote (alice, "RestartGame")
	s.Vote (bob, 3)
	T.eq (Said (Last (bob, "sand_vote_refused").text), "sandcastle.vote.cast.not_a_choice")
end)

-- Wetsands' issues: Help Other Team and Soldier Difficulty ---------------------------------------

T.test ("Wetsands' issues are offered beside Sandcastle's", function ()
	local alice = Player ("Alice")
	local s = World ({ alice }, { wetsands = true })
	local names = {}
	for i, offer in ipairs (s.ListIssues (alice)) do names [i] = offer.name end
	T.eq (table.concat (names, " "), "NextLevel RestartGame ScrambleTeams Difficulty Support")
end)

T.test ("a passed support vote helps the caller's other team, and only the caller's team votes", function ()
	local alice, bob = Player ("Alice", { team = RED }), Player ("Bob", { team = RED })
	local carol = Player ("Carol", { team = BLUE })
	local s = World ({ alice, bob, carol }, { wetsands = true })
	s.CallVote (alice, "Support")
	T.eq (Said (Last (bob, "sand_vote_start").question), "sand.vote.support.display(team:" .. BLUE .. ")", "about BLU")
	T.eq (Got (carol, "sand_vote_start"),                false, "BLU does not see it")
	T.eq (s.controller:GetOnlyTeamToVote (), RED)
	s.Vote (carol, 1)
	T.eq (Said (Last (carol, "sand_vote_refused").text), "sandcastle.vote.cast.not_voter")
	s.Vote (bob, 1)
	s.Advance (DELAY)
	T.eq (table.concat (s.handicaps, ","), tostring (BLUE), "BLU helped")
end)

T.test ("a team already helped cannot be helped again, nor by a player on no team", function ()
	local alice, bob = Player ("Alice", { team = RED }), Player ("Bob", { team = 1 })
	local s = World ({ alice, bob }, { wetsands = true })
	s.supported = BLUE
	s.CallVote (alice, "Support")
	T.eq (Said (Last (alice, "sand_vote_refused").text), "sand.vote.support.already_helped")
	s.CallVote (bob, "Support")
	T.eq (Said (Last (bob, "sand_vote_refused").text), "sand.vote.support.not_on_team")
end)

T.test ("a passed difficulty vote sets the soldiers' level", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = World ({ alice, bob }, { wetsands = true })
	s.CallVote (alice, "Difficulty", "expert")
	s.Vote (bob, 1)
	s.Advance (DELAY)
	T.eq (s.convars.tf_bot_difficulty, 3, "expert")
end)

T.test ("a difficulty vote for no level, or the level set, is refused to its caller", function ()
	local alice = Player ("Alice")
	local s = World ({ alice }, { wetsands = true })
	s.CallVote (alice, "Difficulty", "impossible")
	T.eq (Said (Last (alice, "sand_vote_refused").text), "sand.vote.difficulty.unknown_level")
	s.CallVote (alice, "Difficulty", "normal")
	T.eq (Said (Last (alice, "sand_vote_refused").text), "sand.vote.difficulty.already_set(sand.vote.difficulty.level.normal)")
	T.eq (s.convars.tf_bot_difficulty, 1, "unchanged")
end)

T.test ("the difficulty offer names each level, the one set not to be chosen", function ()
	local alice = Player ("Alice")
	local s = World ({ alice }, { wetsands = true })
	local offer
	for _, o in ipairs (s.ListIssues (alice)) do
		if o.name == "Difficulty" then offer = o end
	end
	T.eq (Said (offer.prompt), "sand.vote.difficulty.prompt(sand.vote.difficulty.level.normal)")
	local enabled = {}
	for i, choice in ipairs (offer.choices) do enabled [i] = choice.details .. "=" .. tostring (choice.enabled) end
	T.eq (table.concat (enabled, " "), "easy=true normal=false hard=true expert=true")
end)

-- Every phrase the vote, players menu and scoreboard Lua names has its line: Sandcastle's in sandcastle.properties, Wetsands' in
-- wetsands.properties, GMod's own in GMod's (garrysmod/resource/localization/en/, not in the repo).
local LOCALIZATION = "addons/sandcastle/resource/localization/en/"
local PHRASE_FILES = { LOCALIZATION .. "sandcastle.properties", LOCALIZATION .. "wetsands.properties" }
local GMOD_PHRASES = { ["menubar.server"] = true, ["spawnmenu.search"] = true }
local SANDCASTLE_GAMEMODE = "addons/sandcastle/gamemodes/sandcastle/"
local PHRASE_USERS =
{
	SANDCASTLE_GAMEMODE .. "entities/entities/vote_controller/init.lua",
	SANDCASTLE_GAMEMODE .. "entities/entities/vote_controller/issues.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/sv_votes.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/cl_votes.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/cl_menu_server.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/includes/vote_hud.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/includes/players_menu.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/includes/reports.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/sv_players_menu.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/cl_players_menu.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/cl_scoreboard.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/includes/scoreboard.lua",
	SANDCASTLE_GAMEMODE .. "gamemode/includes/kill_feed.lua",
	"addons/sandcastle/gamemodes/wetsands/gamemode/sv_vote_issues.lua",
	"addons/sandcastle/gamemodes/wetsands/gamemode/sv_players_menu.lua",
	"addons/sandcastle/gamemodes/wetsands/gamemode/cl_players_menu.lua",
	"addons/sandcastle/gamemodes/wetsands/gamemode/cl_scoreboard.lua"
}

local function ReadAll (path)
	local f = assert (io.open (path))
	local text = f:read ("*a")
	f:close ()
	return text
end

T.test ("every phrase the vote, players menu and scoreboard Lua names has a line in a .properties file", function ()
	local known = {}
	for _, path in ipairs (PHRASE_FILES) do
		local text = ReadAll (path)
		T.eq (text:sub (1, 1), "\n", path .. " begins with an empty line, as GMod reads them")
		for key in text:gmatch ("\n([%w_.]+)=") do known [key] = true end
	end
	local missing = {}
	for _, path in ipairs (PHRASE_USERS) do
		local text = ReadAll (path)
		-- ours by their prefix, anywhere; GMod's where a label names one ("#key", or as a Phrase)
		for key in text:gmatch ("\"#?(sand[%w_]*%.[%w_.]+)\"") do
			if not known [key] then missing [#missing + 1] = path .. ": " .. key end
		end
		for key in text:gmatch ("\"#([%w_]+%.[%w_.]+)\"") do
			if not key:match ("^sand") and not GMOD_PHRASES [key] then missing [#missing + 1] = path .. ": " .. key end
		end
		for key in text:gmatch ("Phrase %(\"([%w_]+%.[%w_.]+)\"") do
			if not key:match ("^sand") and not GMOD_PHRASES [key] then missing [#missing + 1] = path .. ": " .. key end
		end
	end
	T.eq (table.concat (missing, "\n"), "", "phrases with no line")
end)

T.finish ()
