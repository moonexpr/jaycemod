# defuse

**What it is:** CS:S bomb defusal (`de_` maps) on Wetsands' round, with TF2 colours: RED carries and
plants a bomb, BLU defends and defuses. It is built entirely from TF2 machinery:
- the bomb is an `item_teamflag`;
- each bomb site (`func_bomb_target`) makes a `team_control_point` and two `trigger_capture_area`s, one to plant and one to defuse;
- a plant or a defuse is a capture;
- the round is fought in STALEMATE, as arena's is, with nobody respawning;
- the HUD shows the bomb and its sites.

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`).

**Size:** 633 lines in 5 files, plus the entities `func_bomb_target/init.lua` (84) and `cs_defuse_logic/init.lua` (60).

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 281 |
| cl | `cl.lua` | 160 |
| sh | none | 0 |
| pure modules | `model.lua` 82, `round.lua` 53, `hud.lua` 57 (described below) | 192 |
| resources.lua | none | 0 |

- `model.lua`: an immutable bomb round. Its states are carried, planted, defused and exploded; it also answers `EliminationWins`.
- `round.lua`: the Mode `defuse`, with `PRIORITY` 4, `RULES_CLASS` `cs_gamerules`, `ROUND_STATE` STALEMATE, `STALEMATE_IS_ROUND`, a freeze of 5 s, `StalemateTimerWin` → BLU with `TARGET_SAVED`, and the elimination rules.
- `hud.lua`: the client layout.

## State it holds

Controller (`sv.lua:50-60`), kept for the map and renewed each round:
- the controllers it calls: `rounds`, `flag`, `capture`;
- the bomb (a `model.lua` value, replaced at each change);
- the bomb's flag entity and its planted prop;
- the sites list;
- the beep and explosion times.

Settings come from the map's `cs_defuse_logic` (round time, C4 timer, plant and defuse times, bomb radius), or from CS:S's defaults when the map has none.

## Wiring

Set at load:
- `rounds:SetMode (Round.Mode)` (`:62`);
- `SetGlobal2Bool` `ws_round_arena` and `ws_defuse` (`:63-64`).

Hooks:
- `ControlPointCaptured` (`:218`): a capture of a site's point is a plant (RED) or a defuse (BLU);
- `Think` (`:266`): beeps, the explosion (`util.BlastDamage`), and publishing.

Rounds:
- `ConfigureRound`;
- `SetObjectiveState ({ bomb })` at each change;
- `SetWinningTeam`;
- `AddRoundListener (PHASE_SPAWN, LISTEN_LOGIC)` (`:275`).

Capture: `Rebuild` once the sites make their points; `HudPoints` for each site's capping progress.

Hooks it fires: `hook.Run` `BombPlanted` (`:179`), `BombDefused` (`:188`), `BombExploded` (`:205`). None of the three has a listener in any tree. This was rechecked on `indev` with the symlinks restored. `func_bomb_target`'s `ENT:BombPlanted` is a method the controller calls directly (`:174`), not a listener.

Globals it publishes: `ws_defuse_state`, `ws_defuse_sites`, `ws_defuse_site_<i>_{name, owner, capping, progress}`, `ws_defuse_planted`, `ws_defuse_explode_at`.

## Inbound: who uses it

Entities:
- `func_bomb_target/init.lua:14`: `WS.Feature ("defuse")`, then `MakeObjective`, `OpenPlantArea`, `BombPlanted`, `Arming`. The controller calls these entity methods.
- `cs_defuse_logic`: the controller reads its keyvalues.

Features:
- `battle_brawlers/scenario/defuse.lua`: the mode's name, and the bomb through flag's and capture's fields.

Models:
- `includes/gameplay/rounds.lua:49`: the defuse win reasons. These are named in the round model, not read from the feature.

## Outbound: what it uses

- `games.gameplay.rounds.state`.
- The rounds controller.
- flag: the bomb as an `item_teamflag`, and `Give`.
- capture: `Rebuild`, `HudPoints`, and the `ControlPointCaptured` hook.
- Root: `WS.StunPlayer`, `WS.PlayerRules` (the arming stun), `WS.TEAM_*`.
- Client: `includes.flag.model` (`cl.lua:13`, the panel helpers), `WS.HUD`, `WS.TFHud`.

## Client side

`cl.lua` and `hud.lua` draw the bomb's state, each site's progress and the C4 countdown, from the `ws_defuse_*` globals. They reuse flag's panel helpers.

## Tests

- `features_defuse_model_test` (78)
- `features_defuse_round_test` (122)
- `features_defuse_hud_test` (75)
- `features_defuse_logic_test`
- `aiwar_defuse_test`
- The mode also appears in `features_aiwar_scenario_test`, `rounds_wetsands_games_test` and `aiwar_controller_test`.

## Sandcastle counterpart

Sandcastle has no CS:S game and no CS:S entity: no `func_bomb_target`, no `cs_defuse_logic`, no `cs_gamerules`.

What is near:
- `game_elimination` (35 lines): last team standing, and `RespawnWaves = false` (TF2's arena) while it decides the round.
- `round_manager` names `GR_STATE_STALEMATE` (`round_manager.lua:55`) but never enters it. Inferred from a grep on `indev` that finds no other use.

Nothing is duplicated outright.

## Proposed destination

*Corrected after the census:* the CS:S modes go up to Sandcastle (`docs/wetsands-features-retirement-plan.md`, decisions 2 and 3), so read each "Wetsands" home below as Sandcastle's, except what is the AI war's. Nothing of this is global.

1. **Wetsands game class `game_defuse`** (`gamerules/game_defuse.lua`, about 200 lines), on base `game_elimination`. Reason: a de_ round is elimination with an objective. It folds together:
   - `round.lua`'s rules: the freeze, the timer's win to BLU, elimination overridden once the bomb is planted;
   - `model.lua`, the bomb's states, as the game's internal model;
   - `sv.lua`'s plant, defuse and explode logic;
   - `Applies` while a `func_bomb_target` registers, via `GM:AddController { type = "bomb_target" }`.
2. **Entity code** (Wetsands' `entities/`):
   - `func_bomb_target`: it keeps the sites, and its plant and defuse could answer its own areas' outputs instead of a hook;
   - `cs_defuse_logic`: unchanged.
3. **Wetsands root glue, `cl_cstrike_hud.lua`:** one CS:S HUD file holding defuse's `cl.lua` and `hud.lua` and hostage's. Drawn by `game_defuse:CreatePanel`.
   *Contestable:* the alternative is one file per game, as Sandcastle's `hud/cl_payload.lua` is. Two small files are as good; one file groups by cohesion (CS:S presentation).
4. **Delete:**
   - the hooks `BombPlanted`, `BombDefused` and `BombExploded` (no listeners);
   - `ws_round_arena` and `ws_defuse`, which readers replace with the active game;
   - the controller.

## Blockers and risks

- **Top blocker: Wetsands' round.** The Mode is a `gameplay.rounds` Mode: STALEMATE as the round, `StalemateTimerWin`, `EliminationWins`, `SetObjectiveState`. Sandcastle's `round_manager` names the stalemate state but never plays in it, and has no freeze, no "timer expiry wins for a team", and no elimination overridden by an objective.
  - Either slice 3 gives `round_manager` those, through `game_manager` hooks (`RoundWinner`, `GetRules`),
  - or the operator decides that CS:S stays on Wetsands' round. That is a product question.
- **It rests on capture.** A plant is a capture of a point that `func_bomb_target` makes, and `logic_sc_control_point` would have to take over that point after slice 6. Defuse moves after capture.
- It rests on flag: the bomb is an `item_teamflag`, carried by RED through `FlagRules`.
- The AI war's defuse scenario reads the bomb through flag and capture.
