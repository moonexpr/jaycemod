# koth

**What it is:** TF2's King of the Hill: the koth variant of Wetsands' round (`includes.koth.model`'s
`Mode`, extending control points: an owner wins at its clock's zero, every cap plays
`Hud.PointCaptured`) and `CKothLogic`'s rules (two team clocks, the hill locked at the round's
start), both driven by the entity `tf_logic_koth`; plus the KOTH HUD (`CTFHudKothTimeStatus`) and
each clock's spoken countdown. Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`); the
feature is unchanged from `main`.

**Size:** 318 lines in 3 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` (returns `{}`) | 4 |
| cl | `cl.lua` | 157 |
| sh | none | 0 |
| pure modules | `model.lua` | 157 |
| resources.lua | none | 0 |

The working server side is the entity `entities/entities/tf_logic_koth/init.lua` (157 lines).

## State it holds

- The feature's controller holds nothing (`sv.lua:1-4`).
- `model.lua`: the `Mode` class (static) and a `Logic` per `tf_logic_koth` in charge
  (`timerLength`, `unlockPoint`), owned by the entity (`self.koth`, `init.lua:55`); the entity also
  holds `self.clocks` (team to its `team_round_timer`, remade every RoundSpawn, `:71-81`). Lifetime:
  the map; clocks per round.
- The rounds controller holds the team clocks too (`SetTeamClock`, `TeamClock`,
  `ActivateTeamClock`: `includes/rounds/sv_timers.lua:351-367`).
- Client view: per team `serial` and `armed` warnings. Lifetime: the client's map.

## Wiring

Feature (`cl.lua`): `WS.HUD:Add ("game.match.team_clocks", WS.HUD_ORDER.OBJECTIVES)` (`:148`),
`hook.Add ("Think", "ws_koth_announcer")` (`:152`); reads the globals
`ws_koth_clock_<team>_{shown,paused,time_left,end_time,max_length,auto_countdown,serial}`,
`ws_round_overtime`, `ws_round_hud_type`, and `cl_hud_round_timer_y`.

Entity (`tf_logic_koth/init.lua`, for the record): round listeners `PHASE_SPAWN` and
`PHASE_ACTIVATE` (`:61-62`); inputs `RoundSpawn`, `RoundActivate`, `Set/AddRedTimer`,
`Set/AddBlueTimer` (`:109-117`); publishes the `ws_koth_clock_*` globals every 0.1 s (`:133-157`);
`WS.Feature ("koth")` (`:52`, load only, for the HUD), `("rounds")`, `("capture")`.

Elsewhere: `tf_gamerules`' `SetRed/BlueKothClockActive` inputs arrive at Wetsands' gamerules entity
(`entities/ws_gamerules.lua:78-79,105-106`), go through the rounds controller's `ProxyInput`
(`includes/rounds/sv_gamerules.lua:299-310`) to `ActivateTeamClock` (`sv_timers.lua:362`); the
model's `ClockActive` (`model.lua:113`) states the rule. The rounds view hides its timer in koth and
counts the hill's lock under the clocks (`includes/rounds/cl.lua:103-106,206-233,486`,
`text.lua:206-209`).

## Inbound: who uses it

Entities:
- `entities/tf_logic_koth/init.lua:14,50,52,98`: `WS.require ("includes.koth.model")` (`New`,
  `Logic:Clocks`, `Logic:PointLock`, `Mode`, `CLOCK_INPUTS`) and `WS.Feature ("koth")`. The model by
  name; no service.
- `entities/edit_scenario/shared.lua:18,81-85` and `init.lua:52`: the scenario editor (the
  builder's) builds a `tf_logic_koth` with `timer_length` and `unlock_point`.

Features and gamemode files:
- `includes/rounds/*` (above): koth's clocks, HUD type and text, through `games.gameplay.rounds`'
  `HUD_KOTH` (`includes/gameplay/rounds.lua:132`), not through the module.
- `battle_brawlers/scenario/koth.lua:28`, `battle_brawlers/scenario.lua:34`: the mode's name `"koth"`.
- `includes/gamemode/gameplay.lua:33`: the map prefix `koth_`.
- `docs/wetsands-sdk-ports-plan.md:219,226` lists `includes/koth/sv.lua` among the rounds' and
  capture's readers; still stale on `indev`: `sv.lua` reads nothing, the reading is the entity's.

Tooling: `.workbench/experiments/ingame/ingame_tests.py:117` (`lacks_modules`), `ingame/checks/koth.lua`.

## Outbound: what it uses

- `model.lua`: `gameplay.rounds` (`HUD_KOTH`), `includes.rounds.control_points` (`Mode:Extend`,
  `SUCCESS`, `FAILURE`), `gameplay.teams` (`:12-14`).
- `cl.lua` (`:17-20`): `WS.Feature ("rounds")` (`Pregame`, `KothUnlockEnd`),
  `games.gameplay.rounds.timer` (`ArmClientWarnings`, `NextClientWarning`, `Speaks`,
  `WarningSound`), `includes.rounds.text` (`KothClocksLive`), `includes.tf_hud` and `WS.TFHud`
  (`KothPanels`, `KothActiveFrame`, `DrawTimerBackground`, `DrawPie`...), `WS.GameplayStopped`,
  `WS.Active`, `WS.HUD`.
- The entity: the rounds controller (`SetMode`, `AddRoundListener`, `CreateTimer`, `TimerInput`,
  `SetTeamClock`, `TeamClock`, `TimerOf`) and capture (`Points`, `SetPointLocked`,
  `SetPointUnlockTime`).
- Sandcastle managers: none.

## Client side

`cl.lua` draws the two team clocks under the scores in cooler-hud's layout (greyed during the
hill's lock, the active frame on the running one, OVERTIME under both) and speaks each running
clock's warnings. It needs the rounds view (`WS.Feature ("rounds")`) and is needed from
`tf_logic_koth`'s `Initialize` on.

## Tests

- `tests/koth_test.lua` (647): whole koth rounds on the pure models (round, timers, points, master,
  the koth mode) on a fake clock; `T.RealmSource ("koth", "cl")` reads the view's source.
- `tests/feature_parts_test.lua:463`: koth as the loader's example root.
- `tests/aiwar_koth_test.lua` (13 lines changed on `indev`, the doctrine's move to
  `entities/soldier/`), `tests/aiwar_controller_test.lua:22`, `tests/mvm_test.lua:23`,
  `tests/features_rounds_destruction_test.lua:11`, `tests/features_arena_round_test.lua:12`,
  `tests/games_gameplay_rounds_limits_test.lua:70`, `tests/features_aiwar_scenario_test.lua:39`:
  the mode in priorities, limits and the AI war.
- `tests/features_capture_hud_test.lua`, `tests/rounds_modes_test.lua`: koth's HUD type and
  priority without the module.

## Sandcastle counterpart

Partial. `game_control_points` (34 lines) holds points and their standing and attaches
`logic_sc_control_point` in `PatchMap`; the SDK ports `team_round_timer` (with `SetTimeRemaining`,
`PauseTimer`, `ResumeTimer`, `AddTimerSeconds`), `team_control_point_master` and
`trigger_capture_area` exist. Sandcastle's global `tf_hud` already has `KothPanels`,
`KothActiveFrame` and the koth layout (`includes/modules/tf_hud.lua:205-255`). Sandcastle has no
`tf_logic_koth`, no koth inputs on its `tf_gamerules`, no koth win rule and no koth HUD drawing.

Wetsands' `gamemode/includes/tf_hud.lua` (385 lines) is Sandcastle's `includes/modules/tf_hud.lua`
byte for byte but for line 11 (`module (...)` against `module ("tf_hud")`, checked by `diff` on
`indev`). Its readers are five: `cl_tf_hud.lua`, `cl_votes.lua`, `cl_spawn_manager.lua`,
`includes/gamemode/cl.lua` and koth's `cl.lua`.

## Proposed destination

Upstream into Sandcastle. **Nothing global**: koth is one game's rules and its HUD.

1. **Sandcastle game class `game_koth`** (`gamerules/game_koth.lua`, about 60 lines), base
   `game_control_points`: `PRIORITY` 3, the koth win (an owner wins at its clock's zero when the timer
   may expire: `Mode:MayWinByPoints`, `model.lua:87`), the cap sounds (`CapSounds`), no time-limit
   timer, no time-added announcement, `Applies` while a `tf_logic_koth` enables it, `CreatePanel`
   for the HUD (as `game_payload`'s panel draws the cart). Koth's share of `games.gameplay.rounds`
   (`HUD_KOTH`) and of the rounds view (the timer hidden, the lock counted) folds here and into the
   HUD piece.
2. **Entity code: `tf_logic_koth`**, moved to Sandcastle's `entities/` with `Logic` (`Clocks`,
   `PointLock`, `CLOCK_NAME`, `CLOCK_INPUTS`, the defaults), making its clocks as Sandcastle
   `team_round_timer`s and keeping them itself (the rounds controller's `teamClocks` goes) (about
   170 lines).
3. **Entity code: Sandcastle's `tf_gamerules`** gains `Set<Team>KothClockActive` (`ClockActive`'s
   two lines, pause the enemy's clock and resume the team's).
4. **Sandcastle root glue `hud/cl_koth.lua`** (from `cl.lua`, about 150), reading the global
   `tf_hud` and the SDK timers' NetworkVars in place of the `ws_koth_clock_*` globals.
5. **`sv.lua`: delete.** Wetsands' `includes/tf_hud.lua`: delete, its five readers moved to the
   global `tf_hud` (presentation every TF2 HUD in both gamemodes shares; that global already
   passes the test as a utility). Independent of koth's move: it can go first.

## Blockers and risks

- The mode is a `Mode` of Wetsands' round engine; the clocks are the rounds controller's timers
  (`CreateTimer`, `SetTeamClock`, `TimerOf`); the hill's lock is capture's. Koth rides slices 3
  (round), 4 (timer), 5 (gamerules: the clock-active inputs) and 6 (capture) of
  `docs/wetsands-sdk-ports-plan.md`, none built. It cannot go before them. Top blocker.
- Sandcastle's master must gain the clock-aware win (`MayWinByPoints`).
- The view reads the rounds view (`Pregame`, `KothUnlockEnd`), `includes.rounds.text` and
  `games.gameplay.rounds.timer`'s warning rules; those need Sandcastle homes (the client warnings
  belong with `team_round_timer`).
- The builder's `edit_scenario` builds a `tf_logic_koth`: once the builder is upstream, koth must
  be too, or a built koth game makes an entity Sandcastle lacks.
- A rename-only move of `model.lua` would carry `includes.rounds.control_points` and
  `gameplay.rounds` into Sandcastle (`tests/ws_sandcastle_stands_alone_test.lua` forbids it).
- Sandcastle's other "controller" (`controllers.lua`, `GM:AddController`: map entities registering
  with the games) may take `tf_logic_koth` as a "koth" controller, as `team_train_watcher` is the
  cart's. Not the Wetsands feature-controller sense.
