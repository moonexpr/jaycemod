# Wetsands on Sandcastle's SDK ports: plan

**Superseded (noted 2026-12-24) by `docs/wetsands-features-retirement-plan.md`** ("The round goes up
whole … in place of porting"): Wetsands' bindings this plan ports to are deleted. Kept as the
record of slices 1 and 2 and of what was weighed.

Status: slices 1 and 2 in part. Built: the interim stand-apart, the audit,
Sandcastle's bonus round and setup, and the round substitution (Wetsands'
own `round_manager` in place of Sandcastle's). Slice 3 is proposed below.

## Where things stand

Sandcastle (`gamemodes/sandcastle/`) is gaining ports of TF2's map entities
from source-sdk-2013, written as the SDK writes them:
`team_control_point_master` (158 lines), `team_round_timer` (355),
`trigger_capture_area` (395), with `tf_gamerules` on `sc_gamerules`. Its round
is `round_manager` (197 lines) and `sc_gamerules`, which answers
`TeamplayRoundBasedRules ()` for every TF2 entity, and its games
(`gamerules/game_*.lua`, through `game_manager`) patch each map with the
`logic_sc_*` proxies that join the entities to the round
(`sc_gamerules:Wire` → `game_manager.RunActive ("PatchMap")`).

Wetsands (`gamemodes/wetsands/`, deriving from Sandcastle) still runs a round
of its own, and its own thin bindings of the same entities, which take the
place of Sandcastle's under Wetsands (a derived gamemode's entity shadows its
base's of the same class):

| Binding (Wetsands) | Lines | Feeds |
|---|---|---|
| `team_control_point_master` | 31 | the capture feature (`BindMaster`, `MasterInput`) |
| `trigger_capture_area` | 52 | the capture feature (`BindArea`, `AreaThink`, ...) |
| `team_control_point_round` | | the capture feature (`BindRound`, `RoundPoints`) |
| `team_round_timer` | 71 | the rounds feature (`BindTimer`, `TimerInput`) |
| `tf_gamerules`, `ws_gamerules` | | the rounds feature (`WS.Rules`) |

The two systems do not meet. Wetsands' rounds feature (`includes/rounds/`,
3,060 lines) never touches `round_manager`; it holds its round in
`games.gameplay.rounds` and runs TF2's whole round flow itself. Its capture
feature (`includes/capture/`, 2,024 lines) holds the points in
`games.gameplay.capture` (1,394 lines).

The round proxy errors were the seam showing: Sandcastle's proxies attached
under Wetsands too (`sc_gamerules` is made on every map; Wetsands' own master
and area bindings `game_manager.Enable ("game_control_points")`), and asked
Wetsands' bindings what only the SDK ports answer: `IsActive`,
`GetTimerPaused`, and nine more.

### The interim stand-apart (built)

`wetsands/gamemode/gamerules/game_teamplay.lua` and `game_control_points.lua`
replace Sandcastle's games of those names (`game_manager`'s rule for a
derived gamemode) with the same rules and standing, but a `PatchMap` that adds
nothing: no `logic_sc_control_point`, `logic_sc_timer_proxy`,
`logic_sc_teamspawn`, `logic_sc_roundrules`, `logic_sc_teamrules`,
`logic_sc_respawn`. The Sandcastle-only entities that run under Wetsands
(`game_round_win`, `item_teamflag`, `team_train_watcher`, `func_regenerate`,
`func_respawnroomvisualizer`, `filter_activator_tfteam`) reach Wetsands
through `round_manager` and `ws_gamerules` (below); no `sc_gamerules` is
made under Wetsands. `tests/rounds_wetsands_games_test.lua` holds it.

Each class copies Sandcastle's own fields onto the same base rather than
reading through Sandcastle's table: `baseclass.Set` merges a class set again
under a name into the first table and gives that table the new one's
metatable, so a class reading through Sandcastle's would read through itself
("loop in gettable" in `game_manager.Active`).

## The goal

Wetsands plays on Sandcastle's round and Sandcastle's ports: its bindings go,
the SDK entities hold their own state, and Wetsands' features read them as
any TF2 code reads its gamerules and entities (`TeamplayRoundBasedRules ()`,
the master's `GetControlPoints`, a timer's `GetTimeRemaining`), reaching the
round through `round_manager` and the games through `game_manager`
(CLAUDE.md: map entities "reach the games through game_manager ... and
round_manager"). The interim gamerules files are deleted at the end.

## Why the order is the round first

The SDK `team_round_timer` thinks off `TeamplayRoundBasedRules ()`
(`SetupThink (rules)`, `RoundThink (rules)`: `IsInPreMatch`,
`RoundHasBeenWon`, `TimerMayExpire`, `SetOvertime`), which is `sc_gamerules`
answering from `round_manager`. A timer moved alone would run against a round
Wetsands does not play. The timer, the gamerules proxy and the master all
move with the round flow, and capture after it.

## What Sandcastle's round lacks

Wetsands' rounds feature's effects (`includes/rounds/sv_effects.lua`), each a
thing its round flow does, audited against Sandcastle's round
(`round_manager`, `sc_gamerules`, the `logic_sc_*` systems). **Present**:
Sandcastle does it. **Missing**: Sandcastle's round would have to gain it
before Wetsands' flow could go. **Wetsands' alone**: a Wetsands feature can
keep doing it by listening to the round.

| Effect | Verdict | Sandcastle's code, or where it would go |
|---|---|---|
| `balance_teams` | missing (forced) | `logic_sc_teamrules` refuses an unbalancing join (`WouldChangeUnbalanceTeams`); `mp_autoteambalance`'s forced switches are not ported |
| `switch_teams` | missing | `RoundOutcome`'s `switchTeams` reaches `round_manager` and nothing reads it; would be `Prepare`'s |
| `scramble_due` | missing | `mp_scrambleteams_auto` not ported (`logic_sc_teamrules`) |
| `scramble_teams` | present | `logic_sc_teamrules` `Scramble`, on `sc_roundrules` `OnRestart` |
| `respawn_all` | present | `round_manager` `Prepare` spawns every joinable player |
| `respawn_team` | present | `logic_sc_respawn` (`CheckRespawnWaves`) |
| `freeze`, `unfreeze` | missing | no intermission: the match's end loads the next map as its last bonus round ends (`Finish`, `game.LoadNextMap`) |
| `bonus_freeze` | Wetsands' alone | not TEAM_WIN's: it opens Wetsands' *tiebreakers* (sudden death, deathmatch: `BonusFreeze` in `gameplay.rounds`). Sandcastle's tiebreaker is a `game_manager` game, whose `RoundPrepare` would freeze |
| `arena_round_start`, `arena_setup`, `arena_setup_end` | Wetsands' alone | the arena feature, listening to the round |
| `sudden_death`, `sudden_death_over` | missing (as TF2's) | Sandcastle's tie goes to a `bonus_suddendeath` game (`game_manager.Tiebreaker`); TF2's `GR_STATE_STALEMATE` (`mp_stalemate_enable`), its survivors' overheal and respawn, are not in `round_manager` |
| `deathmatch` | Wetsands' alone | `mp_deathmatch_enable`; would be a `game_manager` tiebreaker game |
| `overtime` | present | `sc_gamerules:SetOvertime` (from `team_round_timer`, told to `team_train_watcher`) |
| `skip_setup` | Wetsands' alone | the deathmatch's |
| `stalemate_timer`, `stalemate_winner` | missing | with `GR_STATE_STALEMATE` (above); the master's `SetWinnerAndForceCaps` |
| `time_limit_timer`, `remove_time_limit_timer` | missing | `mp_timelimit` is not run (`CreateTimeLimitTimer`, `CheckTimeLimit`); `logic_sc_roundrules` holds `mp_winlimit`, `mp_maxrounds` only |
| `intermission` | missing | no `GR_STATE_GAME_OVER`, no `mp_chattime`, no `MatchEnded` hook |
| `changelevel`, `next_map` | present (plain) | `game.LoadNextMap`, GMod's rotation; Wetsands' maplist, `nextlevel` and map vote are Wetsands' alone |
| `hide_timers`, `restore_timers`, `activate_timers` | present (SDK) | `team_round_timer`'s `ShowInHUD`, `sc_gamerules:GetActiveRoundTimer`; Wetsands' HUD timer choice is its own |
| `win_song` | missing | Sandcastle prints the winner (`GM:RoundWinAnnounce` on `teamplay_round_win`); no `PlayWinSong` |
| `publish_win` | partly | `teamplay_round_win` carries the team, not the reason, full round or rounds remaining (the win panel) |
| `score` | present, differs | `Finish` scores every team win; TF2 scores only a full round (`bRewardTeam`: `forceMapReset`, or the time limit) |
| `reset_scores` | partly | `Restart` clears the teams' scores, not the players' frags and deaths |
| `doors_lock`, `doors_unlock` | Wetsands' alone | `tf_logic_competitive`'s outputs |
| `cleanup` | present | `Prepare`: `game.CleanUpMap (false, preserved)` (`round_manager.Preserve`) |
| `clear_gore` | Wetsands' alone | the clients' ragdolls and decals |
| `round_spawn`, `round_activate` | present (inputs) | `sc_gamerules:SetupOnRoundStart` (`RoundSpawn`, `RoundActivate` to every entity); the `RoundSpawn`/`RoundActivate` hooks are not run |
| `new_round_outputs` | missing | `logic_auto`'s `OnMultiNewRound`: a cleanup recreates every `logic_auto`, which fires `OnMultiNewMap` again in Sandcastle |
| `previous_round_end` | missing | `PreviousRoundEnd` (a mini-round's `OnEnd`) |
| bonus round (`RoundBonus`, `RoundBonusEnd`) | present (built) | `round_manager` `Finish`: `ROUND_OVER` for `mp_bonusroundtime`, `GR_STATE_TEAM_WIN` |
| setup (`RoundSetup`, `RoundSetupEnd`) | present (built) | `round_manager.SetSetup`, from `team_round_timer` through `sc_gamerules` |

## The round substitution (built)

The operator chose, in place of slice 3 as first written, that Sandcastle
offers its round as an implicit interface, with `round_manager` as its
implementation, and that Wetsands substitutes its own.

- **The interface** is `round_manager`'s functions, what Sandcastle's code
  calls: `RoundOutcome`, `Declare`, `AddTeamScore`, `AdjustTime`,
  `Preserve`, `EndMatch`, `SetWaiting`, `Waiting`, `Restart`, `Think`,
  `SetSetup`, `InSetup`, `State`, `WinningTeam`. `State` answers in TF2's
  `gamerules_roundstate_t` (`GR_STATE_*`, now defined by `round_manager`),
  so a round with more states than Sandcastle's four (sudden death, game
  over) reaches the map's entities whole. `sc_gamerules` reads the state,
  the winner and setup from it, not from `GM:GetRoundState`.
- **Wetsands' `round_manager`** is `wetsands/gamemode/sv_round_manager.lua`:
  a new table put in place of the global (not Sandcastle's changed, so no
  function of Sandcastle's round is reached by a name it leaves out), each
  function carried out by the rounds controller. `Think` thinks the
  controller (its own Think hook is gone); `Declare` is what Wetsands'
  `GM:RoundOutcome` did (that override is gone: Sandcastle's calls
  `Declare`). `EndMatch` and `SetWaiting` refuse: Wetsands' match ends by
  its own limits and waits for players by its own count, and their only
  caller, `logic_sc_roundrules`, is not made under Wetsands.
- **What it changes under Wetsands**: Sandcastle's entities that run there
  (`game_round_win`, `item_teamflag`, `team_train_watcher`,
  `func_respawnroomvisualizer`, `func_regenerate`, `filter_activator_tfteam`)
  now see Wetsands' real round state, through `round_manager` and
  `ws_gamerules` (Wetsands' gamerules in place of sc_gamerules, below), where
  before they saw `GR_STATE_PREGAME` and gameplay stopped for good.

The cost, plainly: two round engines remain, and the substitution makes
that comfortable. Sandcastle's bonus round and setup run only on Sandcastle;
Wetsands keeps its own of both.

## Slice 3, proposed (step 1 built, unchecked in game)

**Step 1 is built** (2026-12-18), checked by the LuaJIT suites alone: no
server could run, and no new test was written (test creation is paused).
Sandcastle's `round_manager` now has: `switch_teams` (`Prepare`, the teams'
scores swapped with them); the score only on a full round or past the time
limit; a mini-round (`forceMapReset` false) prepared without the cleanup,
`PreviousRoundEnd` told; `OnMultiNewRound` in place of `OnMultiNewMap` after a
cleanup (`rounds.lua`, `GM:RoundSpawn`, which Wetsands overrides empty since its
controller fires them); the time limit (`mp_timelimit`, checked as each round's
bonus round ends: TF2's `mp_match_end_at_timelimit` 0); intermission
(`ROUND_GAME_OVER`, `GR_STATE_GAME_OVER`, everyone frozen for `mp_chattime`,
`MatchEnded`); TF2's sudden death (`ROUND_STALEMATE`, `GR_STATE_STALEMATE`,
`mp_stalemate_enable`, `mp_stalemate_timelimit`, the last team standing, after
a map's tiebreaker game); the win panel's `winreason`, `full_round` and
`was_sudden_death` on `teamplay_round_win`; the players' frags and deaths in a
restart (`TeamScoresReset`); and the hooks `RoundSpawn`, `RoundActivate`,
`RoundActive`, `RoundStart`, `RoundWin`, `RoundOvertime` (`sc_gamerules`),
`RoundFreeze`, `RoundSuddenDeath`, `RoundSuddenDeathEnd`, `RoundRestartSeconds`
(`logic_sc_roundrules`), `MatchEnded`. `logic_sc_teamrules` has
`mp_scrambleteams_auto` and the round-start balance (`mp_autoteambalance`).
`GM:RoundInPlay ()` and `round_manager.InPlay ()` answer running or sudden death,
for respawns, carts and flags.

Left out, each a decision for later: the time-limit HUD timer
(`time_limit_timer`); the master's `SetWinnerAndForceCaps` for sudden death
in a mini-round (`stalemate_winner`); Wetsands' survivor overheal
(`RoundSuddenDeathEnd` passes the winner, not its reward); the balance's
mid-round switches of the dead (`mp_autoteambalance_delay`); an auto scramble
does not restart the match, so `logic_sc_roundrules`' counts carry on.


With the substitution in place, slice 3 becomes shrinking Wetsands'
`round_manager` until it is Sandcastle's. In order:

1. **Into Sandcastle's round**, each a test first, played on Sandcastle
   alone: `switch_teams`; the score only on a full round (`bRewardTeam`);
   `new_round_outputs` and `previous_round_end`; the time limit
   (`time_limit_timer`, `CheckTimeLimit`); intermission
   (`GR_STATE_GAME_OVER`, `mp_chattime`, `freeze`/`unfreeze`, `MatchEnded`);
   TF2's sudden death (`GR_STATE_STALEMATE`, `stalemate_timer`,
   `stalemate_winner`, `sudden_death_over`), beside `game_manager`'s
   tiebreaker; the win panel's fields on `teamplay_round_win`;
   `mp_scrambleteams_auto` and forced balance; the players' scores in
   `Restart`. Sandcastle's round then runs the hooks Wetsands' features
   listen on, by their names: `RoundStart`, `RoundActive`, `RoundWin`,
   `RoundSpawn`, `RoundActivate`, `RoundOvertime`, `RoundFreeze`,
   `RoundSuddenDeath`, `RoundSuddenDeathEnd`, `RoundRestartSeconds`,
   `MatchEnded`.
2. **Wetsands' alone, as listeners** of the round's hooks (in
   `includes/rounds/`, its state machine no longer deciding them):
   `win_song` and the announcer, `publish_win`'s globals for its HUD,
   `clear_gore`, `doors_lock`/`doors_unlock`, the arena's three, the
   deathmatch and `skip_setup` (as a `game_manager` tiebreaker game, with
   `bonus_freeze` its opening), the maplist, `nextlevel` and the map vote.
3. **What goes**, once 1 and 2 hold: `sv_round_manager.lua` and the
   `sandcastle_gameplay` override in Wetsands' `shared.lua`; the model's
   states and transitions (`games.gameplay.rounds`, its `ENTER`/`THINK`
   tables) and `Controller:Think`, `ThinkRound`, `Apply`'s state effects;
   `WS.State` and `WS.Rules` (read `TeamplayRoundBasedRules ()`); Wetsands'
   `game_teamplay` interim file. The respawn waves go to `logic_sc_respawn`
   once it ports `GetRespawnTimeScalar`.

## Open questions

- **"Bonus" means three things.** `game_manager`'s bonus is Sandcastle's
  tiebreaker game (`SetBonus`, `bonus_suddendeath`); TF2's bonus round is
  `GR_STATE_TEAM_WIN` (`mp_bonusroundtime`, the `RoundBonus` hooks); and the
  SDK has a third, `GR_STATE_BONUS` (`ShouldGoToBonusRound`, which TF2
  hard-codes to false), which Wetsands' state list also carries. Renaming
  `game_manager`'s to "tiebreaker" (`SetTiebreaker`, `tiebreaker_suddendeath`)
  would leave "bonus" to TF2's meaning. Not done: the operator's call.
- **`sandcastle_gameplay` under Wetsands** is forced off. It made
  `sc_gamerules:IsGameplayStopped ()` true there, so every
  `func_respawnroomvisualizer` stood open to everyone; settled now that
  `ws_gamerules` answers in its place, with Wetsands' own halt. The
  override was there to keep Sandcastle's round from running; with the
  substitution it no longer has to, but it also turns off Sandcastle's
  gameplay rules for players (loadouts, death think), so removing it is its
  own change.
- **A stalemate is now `GR_STATE_TEAM_WIN`**, as the SDK's `SetWinningTeam`
  to nobody is; Sandcastle answered `GR_STATE_RESTART` before. Through a
  stalemate's bonus round the map's timer now pauses and the spawn room
  visualizers open, as in TF2.

## Who reads what moves

The rounds feature, its timer and `WS.Rules` (12 files besides it):
`init.lua`, `includes/mvm/sv.lua`, `includes/gamemode/sv.lua`,
`includes/editors/sv.lua`, `includes/graveyard/sv.lua`,
`battle_brawlers/sv_field.lua`, `battle_brawlers/sv_enlist.lua`,
`includes/koth/sv.lua`, `includes/builder/sv.lua`,
`entities/ws_gamerules.lua`, `entities/edit_scenario/init.lua`,
`entities/team_round_timer.lua`.

The capture feature and model (20 files besides them):
`sv_teams_spawn.lua`, `sh_editors_point.lua`, `includes/payload/{cl,sv}.lua`,
`battle_brawlers/sv_field.lua`, `battle_brawlers/sv_room_hints.lua`,
`includes/koth/sv.lua`, `includes/defuse/sv.lua`,
`includes/boss_timer/sv.lua`, `includes/builder/sv.lua`,
`player_class/player_spectator.lua`, `entities/ent_gameplay_point/init.lua`,
`entities/headless_hatman.lua`, the bindings, `includes/gameplay/sh_init.lua`.

Clients: the HUD reads the rounds feature's published timer and the capture
feature's points (`includes/rounds/cl.lua`, `cl_objectives.lua`); the SDK
ports network their own state (`team_round_timer`'s NetworkVars), which the
HUD would read instead.

## Slices

Each slice: LuaJIT tests first (`check_lua.sh` for its groups), then the
manual integrated checks of the test plan below on the dev server, against a
baseline recorded on `main`. Commit and push as each passes.

1. **Audit.** Each effect above against Sandcastle's round: present, missing,
   or Wetsands' alone (a feature that listens to Sandcastle's round). A table
   added here; the operator decides which of the missing go into Sandcastle.
2. **Sandcastle's round gains what it lacks**, in Sandcastle, played on the
   Sandcastle gamemode first (Sandcastle must stand alone).
3. **Wetsands' round on `round_manager`.** Wetsands' rounds feature becomes a
   listener of Sandcastle's round (its presentation, its own effects), its
   state machine off. `WS.State` and `WS.Rules` answer from
   `TeamplayRoundBasedRules ()`, then their readers move to it and they go.
   Wetsands' `game_teamplay` interim file goes; `logic_sc_roundrules`,
   `logic_sc_teamrules`, `logic_sc_respawn` and `logic_sc_teamspawn` run under
   Wetsands. `sv_teams_spawn.lua`'s input hook goes for `logic_sc_teamspawn`.
4. **The timer.** Wetsands' `team_round_timer` binding goes; the rounds
   feature's timer model and `BindTimer`/`TimerOf`/`PublishHudTimer` go; the
   HUD reads the SDK timer's NetworkVars.
5. **The gamerules.** Wetsands' `tf_gamerules` and `ws_gamerules` go;
   `tf_gamerules` is Sandcastle's, on `sc_gamerules`.
6. **Capture.** Wetsands' master, area and round bindings go; the capture
   model's readers (the table above) read the SDK entities; the capture
   feature keeps what is Wetsands' own (the editors' points, the AI war's
   field) or goes. Wetsands' `game_control_points` interim file goes, and
   with it the stand-apart.

## Test plan

### What the first plan got wrong

The slice check was: a scenario saved before the change, played through on
pl_upward, koth_viaduct and cp_dustbowl, "with no Lua errors and the round's
events as before". Judged against the bonus round, setup and the
substitution:

- **"As before" had no record of before.** Nothing captured the events on
  `main`, so nothing could differ from them. A baseline has to be recorded
  first, on the same maps, with the same steps.
- **No Lua errors is not a pass.** The likeliest faults here are silent: a
  hook run twice (both rounds firing `RoundBonus`), or never (the controller
  no longer thought). A check has to count hooks and read states as data.
- **It never played Sandcastle.** All three maps ran Wetsands, where
  Sandcastle's new bonus round and setup do not run at all. The code this
  work added was left to the LuaJIT tests alone.
- **Scenarios do not hold Sandcastle's round.** `dev.capture`'s rounds
  section is the Wetsands controller's; `round_manager`'s match is a
  coroutine no scenario restores. Sandcastle's checks start from a restart.
- **Playing rounds out is slow and proves little.** A round waits on
  players, timers and the AI war. The convars and console commands are
  permissive enough to put the round where a check needs it in a second.
- **It named no negative case.** A map without setup has to run neither
  setup hook; a stalemate has to have its bonus round; Wetsands has to fire
  each hook once.

### The permissive setters, and their blind spot

Every manual check below puts the round in place with a setter:
`mp_bonusroundtime` (held by the convar to 5–15), `sandcastle_gameplay`,
`round_manager.*` through `lua_run`, a timer's `SetTimeRemaining` or its
inputs, and on Wetsands the harness (`dev_force_win`, `dev_timer_set`,
`dev_suppress_wins`, `dev_step`). They skip the map's own I/O, which is half
of what can break. So each feature is checked at least once by the map's own
path, an entity's input (`game_round_win`'s `RoundWin`, a timer's
`SetSetupTime`), not by the setter alone. Those checks are marked **(map
path)**.

### The recorder

One `lua_run`, after each map load, records the round's hooks with the time
they ran and their arguments:

    RoundProbe = { log = {} }
    for _, name in ipairs ({ "OnRoundStateChanged", "RoundStateChanged", "RoundStart", "RoundSetup",
            "RoundSetupEnd", "RoundBonus", "RoundBonusEnd", "RoundWin", "MatchEnded" }) do
        hook.Add (name, "round_probe", function (...) table.insert (RoundProbe.log, { name, CurTime (), ... }) end)
    end

and one reads the round as data:

    local rules = TeamplayRoundBasedRules ()
    return { log = RoundProbe.log, state = round_manager.State (), winner = round_manager.WinningTeam (),
        setup = round_manager.InSetup (), rules = rules and rules:State_Get (),
        capture = rules and rules:PointsMayBeCaptured () }

A check passes on the counts, order and states it names, with `lua_errors`
(since the map loaded) empty. `game_events` gives `teamplay_round_win`.

### Baseline (on `main`)

On Wetsands, on each of pl_upward, koth_viaduct and cp_dustbowl, with
`mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0`: the recorder, one round
won (`dev_force_win red`), its bonus round out, the next round to running.
Save the recorder's log and `game_events` as the baseline. Then the branch,
the same steps, and the two compared: the same hooks, once each, in the
same order.

### Sandcastle alone (`gamemode sandcastle`, `sandcastle_gameplay 1`)

| # | Map | Steps | Pass |
|---|---|---|---|
| S1 | koth_viaduct | `mp_bonusroundtime 7`; `round_manager.EndRound ({ team = TEAM_RED, reason = 1 })`; read each second | `RoundBonus (2, 1)` once; state 5 (TEAM_WIN), winner 2 for 7 s; then `RoundBonusEnd` once, before `OnRoundStateChanged (1)`; state 3 |
| S2 | koth_viaduct | as S1 with `mp_bonusroundtime 15`, then `mp_bonusroundtime 2` | 15 s; the convar holds at 5 |
| S3 | koth_viaduct | `round_manager.EndRound ({ reason = 0 })` (no team) | `RoundBonus (0, 0)`; state 5, winner 0; the HUD timer paused; the spawn room visualizers open |
| S4 | koth_viaduct | in a bonus round, `round_manager.StartMatchNow ()`; again, `sandcastle_gameplay 0` | `RoundBonusEnd` once each; state 1 (pre-game) |
| S5 | koth_viaduct **(map path)** | `game_round_win`: `Fire ("SetTeam", "2")`, `Fire ("RoundWin")` | as S1, its reason the entity's `win_reason` |
| S6 | pl_upward **(map path)** | load the map; play to running; read; the setup cut to 5 s by the HUD timer's `Fire ("SetSetupTime", "5")` (it shortens a setup under way, starts none); read after 6 s | at running: `RoundSetup` once, after `OnRoundStateChanged (2)`, setup true, capture false; after: `RoundSetupEnd` once, setup false, capture true, the setup gates open |
| S7 | cp_dustbowl **(map path)** | a stage won, the next stage's setup | `RoundSetup` and `RoundSetupEnd` once each a stage |
| S8 | koth_viaduct | a whole round, no setup | neither setup hook; capture true once the point unlocks |
| S9 | koth_viaduct | while running, `round_manager.SetSetup (true)`, then `(false)` | `RoundSetup` at once, `RoundSetupEnd` once |

### Wetsands (`gamemode wetsands`, the dev server's)

| # | Steps | Pass |
|---|---|---|
| W1 | `return debug.getinfo (round_manager.Think, "S").short_src, round_manager == package.loaded.round_manager` | Wetsands' `sv_round_manager.lua`, and true: its round is in place, loaded after Sandcastle's |
| W2 | from a map load, read each few seconds; `return hook.GetTable ().Think.ws_rounds` | pre-game, pre-round, running, as the baseline; `ws_rounds` nil: `round_manager.Think` thinks the controller |
| W3 | the baseline's steps | the recorder's log the baseline's: `RoundBonus`, `RoundSetup` and the rest once each, never twice |
| W4 **(map path)** | `game_round_win` fired (as S5) | the round goes to TEAM_WIN through `GameRoundWin` (`dev_harness_trace`); with `dev_suppress_wins 1` it is dropped and traced |
| W5 | `return TeamplayRoundBasedRules () == WS.Rules, #ents.FindByClass ("sc_gamerules")`; then in each state of W2 and W3, and after `dev_force_win stalemate`, `round_manager.State ()` and `WS.Rules:State_Get ()` | true and 0: Wetsands' rules are the ones Sandcastle's entities reach, and no `sc_gamerules` is made; the two states agree. On `main` the first is false and the count 1 |
| W6 | `round_manager.EndMatch ()`, `round_manager.SetWaiting (true)` | each refuses with its message |
| W7 | `dev_pause`, `dev_step 66`, `dev_resume`; `dev_check_roundtrip`; `dev_quicksave`, a win, `dev_quickload` | the round steps and holds as on `main`: the controller's think moved from a hook to `GM:Think` |
| W8 | pl_upward: a cart pushed, then left to retract | the HUD timer's time moves as on `main` (`RoundTimeAdjusted`, the payload feature) |
| W9 | a round won under the AI war | the winners hunt the losers through the bonus round; MvM's wave and the graveyard start on `RoundSetupEnd`, as on `main` |
| W10 | in a bonus round, a player of each team in a resupply locker (`func_regenerate`) | only the winners resupplied (CRegenerateZone::Touch). On `main` both teams are |
| W11 | pl_upward, running: a BLU player at RED's spawn doors and forcefield (`filter_activator_tfteam`, `func_respawnroomvisualizer`); again in the bonus round; again with the game halted (Sandbox mode) | running: kept out; bonus round: the winners let through, the forcefields open; halted: open to everyone. On `main` open to everyone throughout |

### Automated tests deferred

Not written by the operator's call ("no test for now"), in the order they
would pay back:

1. **Wetsands' `round_manager` against Sandcastle's**: every function
   Sandcastle's defines, defined by Wetsands'; each carried to the
   controller. The one structural risk the substitution has: a function
   added to Sandcastle's interface is a nil call under Wetsands.
2. **`sc_gamerules`, `team_round_timer` and `rounds.lua` with the real
   `round_manager`**: the timer's setup driving `RoundSetup`/`RoundSetupEnd`,
   capture refused in setup, a stalemate's TEAM_WIN pausing the timer, the
   reason reaching `RoundBonus` through `GM:RoundOutcome`. What S5–S7 check
   by hand.
3. **`round_manager_test`'s isolation**: its tests share the module's state,
   so one failing mid-bonus round fails the next (seen while writing them).
   Each test should start from a restart.

### Wetsands' gamerules in place of sc_gamerules (built)

Found while revising the plan. Sandcastle's `InitPostEntity` hook
(`rounds.lua`'s `EnsureGamerules`) found no `sc_gamerules` under Wetsands
(Wetsands' are `ws_gamerules`/`tf_gamerules`, which `TeamplayRoundBasedRules`
did not return) and made one, which read Sandcastle's idle round: gameplay
stopped, PREGAME, forever. Sandcastle's entities Wetsands does not shadow
asked it: `func_regenerate`, `filter_activator_tfteam` and
`func_respawnroomvisualizer`. Before they moved to Sandcastle (8ed1f33) they
asked Wetsands (`WS.GameplayStopped`, `WS.State`); since, under Wetsands,
spawn doors and forcefields stood open to everyone and the lockers served
both teams in a bonus round.

Now the gamemode says which gamerules are in play: `GM:Gamerules ()`, which
`TeamplayRoundBasedRules ()` returns. Sandcastle's answers with the
`sc_gamerules` in play (`ENT.Current`); Wetsands' with `WS.Rules`, and its
`GM:EnsureGamerules` makes none (the rounds controller makes its own).
`ws_gamerules` answers what those three entities ask: `State_Get`,
`GetWinningTeam`, `InStalemate` (TF2's: `State_Get () == STALEMATE`) and
`IsGameplayStopped` (`WS.GameplayStopped ()`, the rounds halted). W5, W10
and W11 check it. No new automated test, by the operator's call.

## Risks

- Behaviour the rounds feature has that Sandcastle's lacks, lost in slice 3:
  the audit (slice 1) is there to make each loss a decision.
- The AI war reads the round and the points throughout (`sv_field.lua`,
  `sv_enlist.lua`, wartactics' scenarios); its scenarios on each map are part
  of each slice's check.
- The dev server's `server.cfg` forces gameplay and the AI war each map
  (memory: dev-server-cfg), so a slice's check runs under it.
