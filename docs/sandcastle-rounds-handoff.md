# Handoff: Sandcastle's round gains bonus rounds and setup times

**Superseded (noted 2026-12-24) by `docs/wetsands-sdk-ports-plan.md` and
`docs/wetsands-features-retirement-plan.md`:** its four tasks are recorded done there, and the
coroutine round it describes has since been deleted. Kept as the record of that work.

For a cloud agent working without the dev server. Read `CLAUDE.md` first: its
layout, layers, Lua style and commit rules all apply.

## The decision

The operator has decided that **Wetsands will play on Sandcastle's round system**
(`round_manager` and `sc_gamerules`), **extended with bonus rounds and setup
times**, instead of the round Wetsands runs on its own today.
`docs/wetsands-sdk-ports-plan.md` is the plan this belongs to. This handoff
covers its slices 1 and 2. It stops before slice 3, which switches Wetsands'
own round off.

## Your task

1. **Audit** (slice 1). Fill in the plan's "What Sandcastle's round lacks"
   table. For each effect, mark it *present* in Sandcastle, *missing* from
   Sandcastle, or *Wetsands' alone* (a Wetsands feature can keep doing it by
   listening to Sandcastle's round). Name the Sandcastle code that does it, or
   would do it. Write the result into the plan doc.
2. **Bonus round in Sandcastle** (part of slice 2): TF2's time after a win,
   `GR_STATE_TEAM_WIN` lasting `mp_bonusroundtime`.
3. **Setup time in Sandcastle** (part of slice 2): the round's setup phase,
   run off the map's `team_round_timer`.
4. **Stop and report** before slice 3. Write a proposal for slice 3 into the
   plan doc: which of Wetsands' round effects become listeners of Sandcastle's
   round, and which code goes. The operator approves slice 3 separately.

## What exists

### Sandcastle (`addons/sandcastle/gamemodes/sandcastle/`): the target

- **`gamemode/includes/modules/round_manager.lua`** (197 lines): the match is
  one coroutine.
  - The states are `ROUND_WAITING`, `ROUND_PREPARE`, `ROUND_ACTIVE` and
    `ROUND_OVER`, published as `SandcastleRoundState`, with
    `OnRoundStateChanged (state)` run on each change.
  - `Prepare` cleans up the map, waits 5 s and runs `RoundPrepare`. `Play`
    runs `RoundStart`, then waits for a winner or the 300 s clock.
  - `Finish` holds `ROUND_OVER` for a fixed `OVER_TIME = 8`, scores the
    winner, fires `teamplay_round_win`, and moves on.
  - A map ends a round with `RoundOutcome`, which runs the `RoundOutcome`
    hook; the gamemode answers with `Declare`.
- **`gamemode/rounds.lua`**: the gamemode's side (`GM:RoundOutcome`).
- **`entities/entities/sc_gamerules.lua`**: answers `TeamplayRoundBasedRules ()`
  for every TF2 entity from `round_manager` (`State_Get`, `InSetup`/`SetSetup`,
  `InOvertime`, `PointsMayBeCaptured`, `SetWinningTeam`, ...). Its outputs
  include `OnRoundWonByRed` and `OnRoundWonByBlue`.
- **`entities/entities/team_round_timer.lua`**: the SDK port. It already
  handles `setup_length` and calls `rules:SetSetup (true/false)`.
- **`gamemode/includes/modules/game_manager.lua`**: the games a map plays.
  Here "bonus" means something else: a **tiebreaker** game
  (`bonus_suddendeath`, `Tiebreaker`, `SetBonus`), played after a tied round.

### Wetsands (`addons/sandcastle/gamemodes/wetsands/`): the reference behaviour

- `gamemode/includes/gameplay/rounds.lua` (1,873 lines) is the round model,
  with its parts in `rounds/`. `gamemode/includes/rounds/` (about 2,800
  lines) is its controller: `sv.lua`, `sv_effects.lua`, `sv_timers.lua`,
  `sv_gamerules.lua`.
- **Bonus round:**
  - It is `TEAM_WIN` for `mp_bonusroundtime` (default 15, range 5–15;
    `MIN_BONUS_ROUND_TIME = 5`), declared in `includes/rounds/sv.lua`.
  - Its hooks are `RoundBonus (winner, reason)` as it starts and
    `RoundBonusEnd` as the state leaves it (`sv_effects.lua`).
  - `bonus_freeze` holds everyone briefly so they read the rules.
  - The AI war's soldiers hunt the losers (`battle_brawlers/sv_relations.lua`
    on `RoundWin`).
- **Setup:**
  - `Controller:SetSetup (on)` in `sv_timers.lua` runs `RoundSetupEnd` when
    setup ends, and `RoundSetup` when setup turns on while the round is
    played. A setup armed in the pre-round starts with the round: `RoundSetup`
    after `RoundStart` (`sv_effects.lua`).
  - The MvM wave and the graveyard listen on `RoundSetupEnd`.
- The other round hooks are named `Round*`: `RoundWin`, `RoundSpawn`,
  `RoundActivate`, `RoundActive`, `RoundOvertime`, `RoundFreeze`,
  `RoundMiniStart`, `RoundRewards`, `RoundRestartSeconds`, `RoundSuddenDeath`
  and `RoundSuddenDeathEnd`. Each one has just been renamed. Keep these names
  wherever Sandcastle takes over running a hook.

## Constraints

- **Sandcastle stands alone.** Nothing in Sandcastle's tree may name `WS`, the
  `gameplay`/`npc`/`system` namespaces, or a `games.*` module
  (`tests/ws_sandcastle_stands_alone_test.lua`). The extension is written in
  Sandcastle, works on the Sandcastle gamemode by itself, and Wetsands reaches
  it as a derived gamemode.
- **Port from the SDK as it is written.** TF2's source is the reference for
  bonus rounds and setup: `CTeamplayRoundBasedRules`, in
  `teamplayroundbased_gamerules.cpp` (`State_Enter_TEAM_WIN`,
  `State_Think_TEAM_WIN`, `SetSetup`, `mp_bonusroundtime`), and
  `team_round_timer.cpp`. If you have no checkout, `github.com/ValveSoftware/source-sdk-2013`
  holds it. Cite the function a piece of code ports in its comment.
- **Map entities name no game or scenario.** They reach the games through
  `game_manager` and the round through `round_manager`.
- **Write the tests first.** Watch each new test fail, then make it pass. Test
  behaviour, not tuning constants. `tests/round_manager_test.lua`,
  `tests/rounds_sc_roundrules_test.lua` and `tests/rounds_wetsands_games_test.lua`
  are the starting points. A new test goes in its group in `tests/suites.lua`.
- **Checks:** run `.workbench/bin/check/check_lua.sh --changed` (or name the
  groups, e.g. `rounds`). Never run `all`. The native pass needs the Rust
  modules; if you can't build them, run the Lua pass only and say so.
- **Style:** run `.workbench/bin/check/lua_format.py PATH...` on every Lua file
  you change. Pass files as separate arguments; under zsh, a `$files`
  variable does not split.
- **The "bonus" name clash.** In Sandcastle, "bonus" already means the
  tiebreaker game. Don't silently rename `SetBonus` or `bonus_suddendeath`.
  Name the new phase clearly (TF2's word is the bonus round, `TEAM_WIN`), and
  put the question of renaming the tiebreaker to the operator in your report.

## Out of scope

- Slice 3 and later: switching Wetsands' round off, `WS.State`/`WS.Rules` on
  `TeamplayRoundBasedRules ()`, deleting bindings, capture.
- The dev server: live checks are the operator's. Say in your report which
  checks you could not run.
- Known failing tests that predate this work:
  - `tests/player_classes_test.lua` and `tests/player_spectator_test.lua`:
    unfinished player-class work.
  - `sv_teams.lua`'s `GetRagdollEntity` under its test.

  Leave them alone and don't count them as yours.

## Repos and commits

- **Repos:** jaycemod, with `addons/sandcastle` as a submodule
  (`moonexpr/sandcastle`). Clone with submodules. Sandcastle's code changes
  are commits in the submodule. The parent repo gets the test and doc
  changes, plus the moved submodule pointer.
- **Branches:** work on a branch in each repo,
  `sandcastle-rounds-bonus-setup`, and open a pull request in each. Don't push
  to `main`.
- **Commit messages:** commit in small logical pieces. Say *why* in the
  message, and mention no plan milestone in the code. No Claude attribution
  anywhere (`CLAUDE.md`).
- **Signing:** if `gpg-loopback` isn't available, commit unsigned and say so
  in the pull request.

## Done when

- The plan doc's audit table is filled in, one row per effect, each with its
  verdict and its code.
- Sandcastle has the bonus round and setup times, held by tests:
  - **The bonus round:** `TEAM_WIN` lasts `mp_bonusroundtime`, and
    `RoundBonus`/`RoundBonusEnd` run once each, in order.
  - **Setup:** a round with a setup timer runs `RoundSetup` after
    `RoundStart` and `RoundSetupEnd` as setup ends; points can't be captured
    during setup; a round without one runs neither.
  - Both work on the Sandcastle gamemode alone, and the stands-alone test
    passes.
- The changed groups pass, apart from the known failures above.
- The plan doc carries the slice 3 proposal and the open question on the
  "bonus" name.
- Both pull requests are open, and your report lists what you couldn't
  check.
