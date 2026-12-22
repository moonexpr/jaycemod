# Sandcastle's game utilities: the seam a game reshapes play through

Unchecked: written 2026-12-22 against the code, not run in the game.

## What Sandcastle is for

The operator, 2026-12-22: "I want Sandcastle to act as a gameplay successor to Sandbox by allowing
players to enjoy a game from Team Fortress 2, Counter-Strike: Source, or even Left 4 Dead 2 in
future updates. Project Wetsands is our own game which uses the components of Sandcastle to
express its own gamemode. Core seams are: developing gameplay rules and logic for each gamemode
tenent with clear seams and utilities available to express games from payload to mann vs
machines, clear utilities for reshaping gameplay requirements for each game (E.g., restarting the
round, adding a point, adding time, sending an announcer line, spawning player bots). The only
thing Wetsands adds is battle_brawlers at this point." And: "We are retiring the features
controller so Sandcastle can complete its mission of standing as a Sandbox successor."

"Sandcastle is kind of a Super Smash Bros of the Source Engine, many worlds coming together to
experience the gameplay housed in one universe." The games supply the cast and the stages; the
scenarios are the peers that share the house and its utilities.

Sandcastle commutes between Sandbox and Gameplay mode (`sandcastle_gameplay`; the operator went
back on leaving it in one). "One major feature Sandcastle will introduce is the ability to
reconfigure gameplay elements in Sandbox mode and immediately playtest them in gameplay mode."
Wetsands stays always in Gameplay mode (`GM:IsAlwaysGameplay`), by the operator's choice.

## The surface

Two globals, both the server's, both there before this note: `round_manager` (the round) and
`game_manager` (the games). A game (`gamerules/game_*.lua`), a map entity and an editor reshape
play through these and nothing else: none reaches into a gameplay-unit part
(`gameplay_system.Rounds`) for what is listed here.

| To | Call | Notes |
|---|---|---|
| Restart the round, scores kept | `round_manager.StartRoundNow ()`, `StartRound (setupTime)` | as `mp_restartround` |
| Restart the match, scores cleared | `round_manager.StartMatchNow ()`, `StartMatch (prepareTime)` | as `mp_restartgame` |
| End the round | `round_manager.EndRound { team, reason, forceMapReset, switchTeams }` | the gamemode's `RoundOutcome` decides, answering `Declare` |
| End the match | `round_manager.EndMatch { team }` | |
| Sudden death | `round_manager.StartBonusRoundNow ([roundType])` | |
| Add a point | `round_manager.AddTeamScore { team, score }` | told to the games played, then the `TeamScored` hook |
| Add or take time | `round_manager.AddTime (seconds[, creditedTeam])` | new; the HUD's clock; TF2's AddTeamTime, announced; below zero sets the clock, unannounced; true, or false and why |
| Set or read the clock | `round_manager.SetTimeLeft (seconds)`, `TimeLeft ()` | new |
| Send an announcer line | `round_manager.Announce (line[, audience])` | new; a soundscript, to a team or everyone, by the round host |
| Spawn a player bot | `game_manager.CreateBot { name, team }` | new; the gamemode's kind of bot (`GM:CreateBotPlayer`, GMod's own in Sandcastle); nil on a full server |
| Ask the round | `round_manager.State ()`, `InPlay ()`, `InSetup ()`, `WinningTeam ()`, `Waiting ()` | |
| Ask the game its rules | `game_manager.GetCurrentScenario ():GetRules ()` | every key optional |

The editors (`gameplay_system.Editors`) and Mann vs. Machine's invader bots (`game_mvm`) go
through it as of this note.

## What it lacks, held against the goal

1. A seam for each tenant. A tenant is a gameplay scenario, not the game it came from (the
   operator: "tenant boundaries are between gameplay scenarios, not universes. so payload sits
   next to mvm and bomb defusal"): payload, capture the flag, control points, king of the hill,
   arena, Mann vs. Machine, bomb defusal, hostage rescue, tag, each a peer. Today a scenario is
   spread over a `game_*.lua` class, a rounds mode, a gameplay-unit part, client glue and its
   map entities, with no one place that is the scenario; and all of them ride one round state
   machine (`round_rules`) as modes, which a scenario of another shape (Left 4 Dead 2's campaign
   under a director) will not fit as a mode.
2. Bots that do anything. `CreateBot` makes the player; what drives it is its game's. Wetsands'
   bot (`nextbot2.engine.CreateBotPlayer`, `player_beachbot`) is not yet the answer to
   `GM:CreateBotPlayer`, and Sandcastle may name no addon's library.
3. Announcer lines by meaning. `Announce` takes a soundscript's name; TF2's lines are picked by
   event and team inside the parts (`hostage/announcer`, the rounds' effects), each its own way.
4. The rest of a game's requirements with no utility yet: respawn waves, the win conditions
   (`mp_winlimit`...), spawning a pickup or an objective, text on the HUD. The editors part holds
   the first two.
5. Sandbox to Gameplay and back. The match start (`gameplay_system.MatchStart`) treats
   `sandcastle_gameplay` as a request for the other mode, never exercised. For "reconfigure in
   Sandbox, playtest in Gameplay" every part must build its state from the map's entities as
   Gameplay begins and let go of it as Sandbox returns; today parts start once and never stop
   (`Start ()`, or the first read), and the builder's pieces (`ent_gameplay_*`) are the only
   gameplay elements made to be placed by hand.
6. Wetsands. About 48,000 of its 63,753 lines of Lua are not Battle Brawlers (classes, bosses,
   spells, economy, votes, the HUD, 117 entity files), against "the only thing Wetsands adds is
   battle_brawlers". They move up by tenant, each against this surface.
