# arena

**What it is:** TF2's arena mode: the arena variant of Wetsands' round (`includes.arena.round`'s
`Mode`, extending control points: no respawns, the round fought in STALEMATE, a cap-enable delay)
and `CArenaLogic`'s rules, both driven by the entity `tf_logic_arena`; plus the client's spoken
countdown to the point unlocking (`CHudArenaCapPointCountdown`). Read on `indev` (jaycemod
`102b75d`, sandcastle `d4d85f7`); the feature is unchanged from `main`.

**Size:** 166 lines in 4 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` (returns `{}`) | 4 |
| cl | `cl.lua` | 45 |
| sh | none | 0 |
| pure modules | `round.lua` (shipped to clients: `cl.lua:6` requires it) | 107 |
| resources.lua | `resources.lua` (two announcer soundscapes) | 10 |

The working server side is the entity `entities/entities/tf_logic_arena/init.lua` (113 lines), not
the feature.

## State it holds

- The feature's controller holds nothing (`sv.lua:1-4`).
- `round.lua`: the `Mode` class (static) and a `Logic` per `tf_logic_arena` in charge
  (`capEnableDelay`, `fired`), owned by the entity (`self.logic`). Lifetime: the map.
- The entity makes the convars `mp_arena_preround_time`, `mp_arena_round_time`,
  `mp_arena_override_cap_enable_time` (`init.lua:43-47`, once a server) and publishes
  `ws_round_arena` (`:70`) and `ws_arena_cap_enable_time` (`:99`).
- Client view: `enableAt`, `armed` (second to whether its line is still to play), `zeroArmed`.
  Lifetime: the client's map.

## Wiring

Feature (`cl.lua`): `hook.Add ("Think", "ws_arena_announcer")` (`:43`); reads the global
`ws_arena_cap_enable_time` and `WS.State ()`; `resources.lua` preloads the two soundscapes through
the loader.

Entity (`tf_logic_arena/init.lua`, for the record): the convars above; outputs `OnArenaRoundStart`
(`:100`), `OnCapEnabled` (`:110`); `rounds:AddRoundListener (PHASE_ARENA_START, LISTEN_LOGIC)`
(`:74`); `rounds:SetMode` (`:69`), `ConfigureRound` (`:86`), `SetCapEnableTime` (`:98`),
`CapEnableTime`, `State`; `WS.BroadcastSoundscape`; `WS.Feature ("arena")` (`:64`, load only).
Think at 0.1 s.

The rounds feature does arena work of its own: effects `arena_round_start`, `arena_setup`,
`arena_setup_end` (`includes/rounds/sv_effects.lua:293-300`, the global `ws_arena_setup_end`),
`PHASE_ARENA_START` (`includes/gameplay/rounds.lua:143`, a games model), the arena win text and the
"POINT UNLOCKS" label (`includes/rounds/text.lua:61-85,184-195`), and the rounds view reads
`ws_round_arena` and `ws_arena_cap_enable_time` (`includes/rounds/cl.lua:223,385`).

## Inbound: who uses it

Entities:
- `entities/tf_logic_arena/init.lua:14,62,64,96`: `WS.require ("includes.arena.round")` (`New`,
  `Logic:CapEnableDelay`, `Logic:Think`, `Mode`, `PREROUND_MIN/MAX`, `ROUND_START_LINE`) and
  `WS.Feature ("arena")`. The model is reached by name; no service.

Readers of the entity's global `ws_round_arena` (the mode as a fact, not the module):
- `sh_permissions.lua:28`: the play mode's `arena` fact (`includes/system/play_mode.lua:10-22`,
  `ARENA`).
- `sv_teams_conditions.lua:197-200`: TF2's last-stand crits in arena (`WS.TeamRules.LastStandCrits`).
- `includes/rounds/cl.lua:385`, `sv_world.lua:101-102` (`tf_logic_arena` among the entities whose
  outputs the world fires).

The mode's name only:
- `battle_brawlers/scenario/arena.lua:28,57` (`MODE`, `DOCTRINE.NAME`), `battle_brawlers/scenario.lua:35`,
  `battle_brawlers/model.lua:351`; the AI war's arena scenario reads `field.capEnableAt`.
- `includes/gamemode/gameplay.lua:43`: the map prefix `arena_`.
- `includes/rounds/destruction.lua`: priority against arena's 4.

Tooling: `.workbench/experiments/ingame/ingame/checks/arena.lua:39` (`t:Feature ("arena")`).

## Outbound: what it uses

- `includes.rounds.control_points` (`Mode:Extend`) and `games.gameplay.rounds.state`
  (`State.STALEMATE`) (`round.lua:14-15`): Wetsands' round engine.
- `cl.lua`: `WS.Feature ("rounds")` (load only, `:5`), `WS.State`, `WS.STATE`, the round module's
  `COUNTDOWN_LINES` and `CAP_ENABLED_LINE`.
- Sandcastle managers: none. foundation: none.

## Client side

`cl.lua` speaks the last five seconds before the point opens and the cap-enabled line, armed afresh
for each new cap-enable time. Because it requires `includes.arena.round`, the client also loads
`includes.rounds.control_points` and `games.gameplay.rounds.state` for two constants. Needed from
the moment `tf_logic_arena` initialises (the entity loads the feature; the server tells clients).

## Tests

- `tests/features_arena_round_test.lua` (444): the arena mode and logic as whole rounds on the pure
  models (`T.require ("includes.arena.round")`, the koth model beside it).
- `tests/aiwar_arena_test.lua`, `tests/aiwar_controller_test.lua:1372`: the AI war's arena scenario
  on the mode (`aiwar_arena_test` changed by 4 lines on `indev`, the doctrine's new home).
- `tests/features_rounds_destruction_test.lua:12`, `tests/features_hostage_round_test.lua:122`,
  `tests/games_gameplay_rounds_limits_test.lua:71`, `tests/features_aiwar_scenario_test.lua:39`:
  the mode in priority and limit checks.
- `tests/vfs_test.lua:181`: `G/includes/arena/` as a mount path only.
- No test drives `cl.lua` or the entity.

## Sandcastle counterpart

Partial. `game_elimination` (`gamerules/game_elimination.lua`, 35 lines) is last team standing
with `RespawnWaves = false` while it is the current game, its comment naming TF2's arena (`:27-33`).
Sandcastle has no `tf_logic_arena`, no cap-enable delay, no arena convars and no
`GR_STATE_STALEMATE` in `round_manager` (`docs/wetsands-sdk-ports-plan.md:102,106,168`). About a
fifth overlaps (the elimination win and no respawns).

## Proposed destination

Upstream into Sandcastle. **Nothing global**: arena is one game's rules; its readers are its entity,
its view and facts other systems already read from a replicated global.

1. **Sandcastle game class `game_arena`** (`gamerules/game_arena.lua`, about 60 lines), base
   `game_elimination`: `PRIORITY` 4, no time-limit timer, the round as stalemate, no auto scramble,
   two players needed (`MIN_PLAYERS`), setup and round seconds from the convars (`Mode:SetupSeconds`,
   `StalemateSeconds`), `Applies` while a `tf_logic_arena` enables it, the point lock answered through
   `GetRules`. With it, arena's share of the games model `gameplay.rounds` (`PHASE_ARENA_START`) and
   of the rounds feature (the three effects, the win text, the label) folds into this class and the
   HUD piece. Contestable: folding these into `game_elimination` saves a class but makes every map's
   base game carry arena's convars and cap delay.
2. **Entity code: `tf_logic_arena`**, moved to Sandcastle's `entities/` with `round.lua`'s `Logic`
   (`CapEnableDelay`, `Think`), its constants and the convars it already owns (about 150 lines).
   Its `resources.lua` lines become the entity's precache.
3. **Sandcastle root glue `hud/cl_arena.lua`** (from `cl.lua`, 45, with `COUNTDOWN_LINES` and
   `CAP_ENABLED_LINE` beside it, so the client no longer loads the round engine for two constants),
   drawn while `game_arena` is current, beside `hud/cl_payload.lua`.
4. **Wetsands, unchanged in kind:** the play mode's `arena` fact and the last-stand crits keep
   reading a replicated fact; they read `game_manager.Current () == "game_arena"` (or the global the
   entity still publishes) in place of the Wetsands-only `ws_round_arena`.
5. **`sv.lua`: delete.**

## Blockers and risks

- The mode is a `Mode` of Wetsands' round engine (`includes.rounds.control_points`,
  `games.gameplay.rounds`), whose state machine runs arena's STALEMATE round, its setup and
  `PHASE_ARENA_START`. Sandcastle's round lacks `GR_STATE_STALEMATE` and the arena effects; the plan
  files them under slice 3 ("the arena's three", `docs/wetsands-sdk-ports-plan.md:180`, proposed, not
  built). Arena cannot go up before slice 3. Top blocker.
- The cap-enable time lives on the rounds controller (`SetCapEnableTime`, `CapEnableTime`) and
  gates captures in capture: slice 6.
- The rounds view and text carry arena's presentation: the arena's share of
  `includes/rounds/cl.lua` and `text.lua` moves with the HUD piece.
- The AI war's arena scenario chooses by the mode's name and reads `field.capEnableAt`; it stays
  Wetsands' and must read the game class's name instead.
- Two Wetsands systems key on `ws_round_arena` (permissions' play mode, last-stand crits): a move
  that drops the global breaks them silently.
- A rename-only move of `round.lua` into Sandcastle would drag `includes.rounds.control_points` and
  `games.gameplay.rounds` with it, which `tests/ws_sandcastle_stands_alone_test.lua` forbids.
