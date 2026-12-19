# capture

**What it is:** TF2's control points under Wetsands' round: the controller binding the map's
`team_control_point_master`, `team_control_point_round`, `team_control_point`s,
`trigger_capture_area`s and `tf_logic_cp_timer`s to the pure model `gameplay.capture` (PointSet,
areas, master with mini-rounds, point timers), publishing every point's state to clients as
`SetGlobal2` `ws_point_*` values, and drawing TF2's control point HUD (CHudControlPointIcons, the
capture panel with its cannot-cap reason, the unlock countdown). It is the objective port the
rounds controller asks for wins and mini-rounds. Read on `indev` (jaycemod `102b75d`, sandcastle
`d4d85f7`).

**Size:** 2,024 lines in 10 files (feature), plus the model `gameplay.capture` (1,394 lines, 4 files)
and four Wetsands entity bindings (345 lines) and an interim game (18).

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` 132, `sv_points.lua` 467, `sv_master.lua` 215, `sv_areas.lua` 323, `sv_hud.lua` 141, `sv_snapshot.lua` 75 | 1,353 |
| cl | `cl.lua` | 478 |
| sh | `sh.lua` (the two `WS.Events`) | 31 |
| pure modules | `hud.lua` (the HUD's layout, client) | 152 |
| resources.lua | soundscapes `Announcer.ControlPointContested`, `_Neutral` | 10 |

Model, `includes/gameplay/capture*.lua` (deferred at `includes/gameplay/sh_init.lua:20`): `capture.lua`
641 (PointSet), `capture/area.lua` 301, `capture/master.lua` 362, `capture/point_timer.lua` 90.
Entities (Wetsands', shadowing Sandcastle's SDK ports): `team_control_point_master.lua` 83,
`team_control_point_round.lua` 78, `trigger_capture_area.lua` 116, `tf_logic_cp_timer.lua` 68;
`gamerules/game_control_points.lua` 18. Top-level locals per file are 68 at most (`cl.lua`), well
under LuaJIT's 200.

## State it holds

Controller (`sv.lua:65-83`), lifetime the map, rebuilt by `Rebuild` and `PostCleanupMap`:
- `set`: the `PointSet` (owners, locks, unlock times, capping teams, progress, cappers, blocks,
  ranks, the cap layout), the model's.
- `masterEnt`, `master` (the model's master: mini-rounds, `PlayingMiniRounds`, rounds played,
  score per round), `roundEnts` (each `team_control_point_round` and its model).
- `areas` (each `trigger_capture_area` and its `area` model: who is inside, block credit, rate).
- `pointTimers`/`cpTimers` (`tf_logic_cp_timer`s and their models), `pointTimerEvents`.
- `hudHidden` (points hidden from the HUD: payload's `SetHudHidden`), `loops` (looping sounds),
  `nextUnlock`, `nextMasterThink`, `nextPublish` (think gates), `rounds` (the rounds controller).

Client (`cl.lua`): the countdown voice's last spoken second, panel fades. Lifetime the client's map.

## Wiring

- Convars: `tf_caplinear`, `mp_capstyle`, `mp_blockstyle`, `mp_capdeteriorate_time`;
  `cvars.AddChangeCallback ("tf_caplinear", …)`.
- Hooks: `Think` `ws_capture` (unlock every 0.1 s, master 0.2 s, publish 0.1 s); `PostCleanupMap`;
  `AcceptInput` `ws_capture_point` (a `team_control_point`'s `SetOwner`, `SetLocked`,
  `SetUnlockTime`, `HideModel`, `ShowModel`, `RoundActivate`: the engine entity is inert, so the
  inputs are caught here).
- Rounds controller: listeners on `PHASE_SPAWN`, `PHASE_ACTIVATE`, `PHASE_ROUND_END`
  (`LISTEN_CAPTURE`); `AddTimerHold ("capture", …, true)`; `SetObjective` (the objective port below).
- Fires: `hook.Run` `ControlPointCaptured (point, team)`, `ControlPointCaptureStart`,
  `ControlPointBlocker`, `ControlPointCaptureInterrupt`, `ControlPointCappers`, `RoundMiniStart`;
  `WS.Events.Fire` `game_teamplay_point_captured {cp, cpname, team, cappers}` and
  `game_teamplay_capture_blocked {cp, cpname, team, blocker}` (`sh.lua`); `WS.FireOutput` /
  `TriggerOutput` for the point's, area's, round's and master's map outputs.
- Publishes: `SetGlobal2` `ws_point_<rank>_{owner, locked, unlock_time, capping, progress, cappers,
  required, blocked, red_can_cap, blue_can_cap, in_round, hidden, name, timer_end, icon}`,
  `ws_point_count`, `ws_point_layout`, `ws_mini_round_{stage, count, name}`; NW2 on players
  `ws_capture_point`, `ws_capture_reason`, `ws_capture_anchor`.
- Net: none of its own beyond the two events.
- Commands: none; the admin capture is `CapturePoint`, reached from `sh_editors_point.lua`.
- Timers: none (`Think` gates).
- Sounds: the capture/contested/neutral announcer lines through `WS.BroadcastSoundscape(ToOthers)`.

Its API, on the controller:
- Queries: `Set`, `Owner`, `Index`, `Rank`, `Points`, `IsInRound`, `TeamMayCapture`, `IsCapturing`,
  `CappingTeam`, `CurrentRound`, `UpcomingRound`, `RoundPoints`, `FinalPointInMap`,
  `CheckWinConditions`, `HudPoints`, `AreaEntities`, `AREA_THINK_TIME`.
- Changes: `Rebuild`, `ForceOwner`, `SetPointLocked`, `SetPointUnlockTime`, `SetHudHidden`,
  `SetPointTimer`, `CapturePoint` (admin).
- Entity bindings: `BindMaster`/`UnbindMaster`/`MasterInput`, `BindRound`/`UnbindRound`/`RoundInput`,
  `BindPointTimer`/`UnbindPointTimer`/`PointTimerThink`/`PointTimerInput`,
  `BindArea`/`UnbindArea`/`SetAreaWatcher`/`AreaBlocked`/`AreaCapturing`/`AreaThink`/`AreaInput`.
- Objective port (to rounds): `PlayingMiniRounds`, `NumPlayable`, `PlayAllRounds`,
  `RoundsRemaining`, `ScorePerRound`, `SuddenDeathWin`.
- Workbench: `Snapshot`/`Restore` (`sv_snapshot.lua`).

## Inbound: who uses it

Entities (all reach the controller by `WS.Feature ("capture")`, no service):
- Wetsands' `team_control_point_master.lua`: `game_manager.Enable ("game_control_points")`,
  `BindMaster`, every input through `MasterInput`. It defines no `GetControlPoints`.
- `team_control_point_round.lua` (`BindRound`, `RoundInput`), `trigger_capture_area.lua`
  (`BindArea`, `AreaInput`, `AreaThink`, `door_name`), `tf_logic_cp_timer.lua`
  (`BindPointTimer`, `PointTimerThink`, `PointTimerInput`).
- `ent_gameplay_point/init.lua:63-68`: `Owner`, `AreaCapturing`.
- `headless_hatman.lua:23-30`: `Points`, `IsInRound`, `Owner`, `TeamMayCapture` (its
  `ControlPoints ()`).
- `tf_logic_koth/init.lua:54,88-90`: `Points`, `SetPointLocked`, `SetPointUnlockTime`.
- `func_bomb_target/init.lua`: makes a `team_control_point` and two `trigger_capture_area`s, then
  the defuse controller calls `Rebuild` (see defuse).

Features, root and tools: see the caller map below.

## Caller map

"Through" says whether the caller goes through the controller (`WS.Feature`/`LoadedFeature`, a
hook) or reaches into `gameplay.capture`'s model (`Set ()`, constants). After slice 6 of
`docs/wetsands-sdk-ports-plan.md` the capture bindings go and readers read the SDK entities; the
last column is what each would read then (proposed, not built).

| Caller | API | Through | After slice 6 |
|---|---|---|---|
| `includes/boss_timer/sv.lua:43-52,128` | `Points`, `IsInRound`, `Owner`, `TeamMayCapture` (a copy of the hatman's `ControlPoints`), `ForceOwner` | controller | master's points; `point:GetOwner ()`, `sc_gamerules:TeamMayCapturePoint`; `point:Input ("SetOwner")` |
| `includes/builder/sv.lua:199,232` | `Rebuild`; `rounds:SetMode (ControlPoints.Mode)` | controller, rounds' module | nothing to rebuild (entities self-register); `game_manager.Enable ("game_control_points")` |
| `battle_brawlers/sv_field.lua:65` | `HudPoints`, `AreaEntities` | controller (`LoadedFeature`) | the objective resource's points; `ents.FindByClass ("trigger_capture_area")` or the area's `GetControlPoint` |
| `battle_brawlers/sv_room_hints.lua:40-42` | `FeatureLoaded`, `Owner` | controller | `point:GetOwner ()` |
| `includes/payload/sv.lua:34` | `Owner`, `SetHudHidden`, `FinalPointInMap`, `ForceOwner`, `Set ():DefaultOwner` | controller and the model (`Set ()`) | point NetworkVars; the resource's hidden flag; the master's final point; `SetOwner` input; the point's default-owner keyvalue |
| `includes/payload/cl.lua:16` | load only (for the HUD) | controller | nothing |
| `includes/defuse/sv.lua:52` | `Rebuild`, `HudPoints`, hook `ControlPointCaptured` | controller, hook | entity outputs or `ControlPointOwnerChanged` |
| `includes/rounds/sv.lua:476` | `SetMode (ControlPoints.Mode)` when a master exists; the objective port | controller | `game_control_points` and the master (slice 3/5) |
| `includes/rounds/control_points.lua` (35) | the Mode, `CapSounds` | rounds' own module | `game_control_points` |
| `includes/rounds/cl.lua:104` | `ws_point_*` (the koth lock) | globals | the resource's NetworkVars |
| `player_class/player_spectator.lua:182-185` | `Owner` | controller | `point:GetOwner ()` |
| `sv_classes.lua:69-72` | `WS.FeatureLoader:Loaded`, `HudPoints` | controller | the resource |
| `sv_teams_spawn.lua:58-82,106,150,160` | `Owner`, `Rank`, `round:Points ()`, hooks `RoundMiniStart`, `ControlPointCaptured` | controller and the model (`round:Points`) | the master's rounds, `ControlPointOwnerChanged`, a mini-round hook Sandcastle lacks |
| `sh_editors_point.lua:35,50,60` | `ForceOwner`, `CapturePoint`, `SetPointLocked` | controller | point inputs `SetOwner`, `SetLocked` |
| `cl_objectives.lua:7` | `WS.Feature ("capture").Draw` (overrides `game_control_points:CreatePanel`) | controller | `game_control_points:CreatePanel` itself |
| `sv_respawn_modifiers.lua:46,52` | hooks `ControlPointCappers`, `ControlPointBlocker` | hook | hooks Sandcastle's area must gain |
| `sv_player_analytics.lua:87` | hook `ControlPointCaptured` | hook | `ControlPointOwnerChanged` |
| `battle_brawlers/sv_gestures.lua:77` | hook `ControlPointCaptured` | hook | `ControlPointOwnerChanged` |
| `entities/headless_hatman.lua:23-30` | as boss_timer | controller | as boss_timer |
| `entities/ent_gameplay_point/init.lua:63-68` | `Owner`, `AreaCapturing` | controller | `point:GetOwner ()`, the area's capping state |
| `entities/tf_logic_koth/init.lua:54,88-90` | `Points`, `SetPointLocked`, `SetPointUnlockTime` | controller | point inputs (`SetUnlockTime`, which `logic_sc_control_point` lacks) |
| `sandcastle_dev/sv_state.lua:103,576-577,689-690` | `CONTROLLERS` entry, `Snapshot`/`Restore` | controller | the entities' own save state |
| `.workbench/experiments/.../engineer_defense.lua:130`, `.workbench/server_lua/hotswap.lua` | probe; reload list | controller | the entities |

## Outbound: what it uses

- `gameplay.capture` (all of it), `gameplay.teams`.
- The rounds controller: `AddRoundListener`, `AddTimerHold`, `SetObjective`, `SetWinningTeam`,
  `SetStalemate`, `History`, `AddPlayedRound`, `SetFirstRoundPlayed`, `State`,
  `PointsMayBeCaptured`, `MayWinByPoints`, `InOvertime`, `ProxyInput` (the wave time), `CapSounds`.
- Root: `WS.Proxy`, `WS.ProxyBodies`, `WS.PlayersInside`, `WS.MembersInside`
  (`sv_world.lua:221,281`: counts AI soldiers in an area), `WS.BroadcastSoundscape(ToOthers)`,
  `WS.KeyValues`, `WS.FindByName`, `WS.Logger`, `WS.Events`, `WS.FireOutput`.
- Client: `WS.require ("battle_brawlers.kill_feed")` and `WS.KillFeedObjective` (cap and block rows),
  `WS.TFHud`, `WS.Localize`, `WS.HUD`.
- Sandcastle: `game_manager.Enable` (from the master binding).

## Client side

`cl.lua` draws CHudControlPointIcons (the cap layout's rows, locks, progress, cappers, timer rings),
the capture panel (what the local player is capping, or the reason they cannot) drawn in the world
above the area's anchor (3D2D), and plays the unlock countdown (5..1, `Announcer.AM_CapEnabledRandom`).
It reads only the `ws_point_*` globals and the player's NW2. It is drawn through `cl_objectives.lua`,
which overrides Sandcastle's `game_control_points`, `game_ctf` and `game_payload` `CreatePanel`s to
call `WS.Feature (capture|flag|payload).Draw` under `WS.HUD` elements. It requires the AI war's
`kill_feed` (an odd upward reach for a TF2 HUD).

## Tests

- Model: `tests/capture_points_test.lua` (774), `games_gameplay_capture_area_test` (374),
  `games_gameplay_capture_master_test` (487), `games_gameplay_capture_point_timer_test` (153).
- Controller: `capture_controller_load_test` (101, loads `sv.lua`), `features_capture_rebuild_test`
  (58, `sv_points`), `rounds_capture_seam_test` (233, the objective port),
  `objective_snapshots_test` (201).
- View: `features_capture_hud_test` (181).
- Through others: `koth_test`, `server_hotswap_test`, `ws_events_adapter_test`,
  `client_shipping_test`, `ws_replicated_test`.

## Sandcastle counterpart

Partial, and duplicated in part.
- `game_control_points` (34 lines): points and standing (`master:GetControlPoints ()`,
  `game_control_points.lua:18`), `PatchMap` attaching `logic_sc_control_point`; no `CreatePanel`.
- SDK ports: `team_control_point_master` (179: no mini-rounds, no cap layout, no koth clocks),
  `logic_sc_control_point` (321: the proxy for the inert engine `team_control_point`; no
  objective resource, no `SetUnlockTime`), `trigger_capture_area` (440: no HUD state, no block
  credit, no `IsInRound`, no `door_name`), `sc_gamerules` (`TeamMayCapturePoint`,
  `PointsMayBeCaptured`, `TimerMayExpire`).
- Hooks Sandcastle fires: `ControlPointOwner`, `ControlPointSetOwner`, `ControlPointCaptureStart`,
  `ControlPointCaptureInterrupted`, `ControlPointCaptureEnd`, `ControlPointOwnerChanged (point,
  team, old)`.

Wetsands does and Sandcastle does not: mini-rounds (`team_control_point_round`, the master's
`PlayingMiniRounds`/`PlayAllRounds`), `tf_logic_cp_timer`, the cap layout, `SetUnlockTime`/unlock
countdown, block credit and `ControlPointBlocker`/`ControlPointCappers`, soldiers counted as
cappers (`WS.MembersInside`), `trigger_timer_door`'s `door_name`, every point's state networked,
the whole CP HUD, the two game events, snapshots.

Sandcastle does and Wetsands does not: points as real entities with outputs (`logic_sc_control_point`),
the `sc_gamerules` seam for capture rules, `ControlPointOwnerChanged` with the old owner, the
standing from the master.

Duplicated outright: the capture rules themselves (rate by cappers, `mp_capstyle`, deterioration,
blocking) exist twice, in `gameplay.capture.area` and Sandcastle's `trigger_capture_area`; the
master's win check twice; Wetsands' `game_control_points.lua` copies Sandcastle's fields.

## Proposed destination

Upstream into Sandcastle's SDK entities, with slices 3-6 of the SDK plan. Nothing of the model stays
global.

1. **Entity code (Sandcastle), the ports grown.** Name: the existing ports. `team_control_point_master`
   gains mini-rounds, the cap layout, `PlayAllRounds`, score per round (from `capture/master.lua`,
   362); `trigger_capture_area` gains block credit, NPC cappers via a hook (`CaptureAreaCappers`,
   so Wetsands can count soldiers without Sandcastle knowing `WS`), `IsInRound`, `door_name` (from
   `capture/area.lua`, 301); `logic_sc_control_point` gains `SetUnlockTime`, `HideModel`/`ShowModel`.
   Reason: the controller exists only because the ports lack these (`sv_points.lua`'s `AcceptInput`
   catch is for the inert engine point).
2. **Entity code (Sandcastle), new ports.** `team_control_point_round` (from
   `team_control_point_round.lua` + `sv_master.lua`'s round half, about 150) and `tf_logic_cp_timer`
   (from `tf_logic_cp_timer.lua` + `point_timer.lua`, about 120). Reason: Sandcastle has neither,
   and the plan's slice 6 cannot delete Wetsands' bindings until it does.
3. **Entity code (Sandcastle), `tf_objective_resource`: the service.** TF2's
   `CBaseTeamObjectiveResource`, one networked entity holding each point's owner, lock, progress,
   cappers, hidden flag, icon and the layout, replacing the `ws_point_*` globals (`sv_hud.lua`, 141,
   folds in). Serves: "who holds which point, and what does the HUD show"; verbs: the NetworkVars
   and `GetPoint (i)`; callers: the HUD, the AI war's field, spectator, spawn rules, rounds' koth
   lock (about a dozen, the caller map). Contestable: a thin global `control_points` (`Points`,
   `Owner`, `MayCapture`) would serve server callers in fewer lines but networks nothing and passes
   the global test only as a service with ~12 callers; reading the master directly needs no new
   thing but leaves the HUD's state on globals. The entity is TF2's own answer and keeps Sandcastle
   self-standing.
4. **Sandcastle game class `game_control_points`**, existing, gains `CreatePanel` and the cap sounds
   (`includes/rounds/control_points.lua`'s 35 lines). Reason: `cl_objectives.lua` already
   overrides its `CreatePanel`; the mode is that game.
5. **Sandcastle root glue `hud/cl_points.lua`** (from `cl.lua` 478 + `hud.lua` 152, about 600),
   reading the resource and the global `tf_hud`; the kill-feed rows leave for a hook the AI war's
   kill feed answers. Contestable: one `cl_objectives`-style file per game (points, flags, cart)
   versus one HUD library; per game matches `hud/cl_payload.lua`.
6. **Wetsands root glue** (`sv_capture_adapters.lua`, about 60): hook adapters
   (`ControlPointOwnerChanged` → `ControlPointCaptured` for analytics, gestures, spawn rules, until
   they are renamed), the soldier-capper hook answer (`WS.MembersInside`), the editors' point
   commands as entity inputs. The two `game_teamplay_*` events: keep as Wetsands' events fired from
   the adapter, or delete if nothing outside the kill feed reads them (inferred: only the kill feed
   and tests).
7. **Delete:** the feature (`sv*.lua`, `sh.lua` once the events move), `gameplay.capture` as a
   global (its rules fold into the entity code of 1 and 2; its tests move with them), Wetsands'
   four bindings, the interim `gamerules/game_control_points.lua`, boss_timer's copy of
   `ControlPoints`, `sandcastle_dev`'s capture snapshot.

## Blockers and risks

- **Top blocker: slices 3-6.** Capture is the rounds controller's objective port (`SetObjective`,
  mini-rounds, `SetWinningTeam`); it cannot move until rounds is `round_manager` (slice 3), timers
  (4), gamerules (5). Slice 6 is this move.
- **Likely bug now (inferred, not run live):** Wetsands' interim `game_control_points` copies
  Sandcastle's `Standing`, which calls `master:GetControlPoints ()` (Sandcastle
  `game_control_points.lua:18`); Wetsands' master binding has no such method, and
  `game_manager.RunClass` has no `pcall` (`game_manager.lua:98-104`). Rounds' `ObjectiveStanding`
  → `EndEarly` (`includes/rounds/sv_gamerules.lua:78-113`) would then error on a CP map.
- **Hook names differ:** Sandcastle fires `ControlPointOwnerChanged`; Wetsands' listeners wait for
  `ControlPointCaptured`, `ControlPointCappers`, `ControlPointBlocker`, which Sandcastle's ports
  never fire. Analytics, respawn modifiers, gestures and spawn rules go quiet on the switch unless
  adapted.
- **`trigger_timer_door` (inferred):** Sandcastle's 6-line `trigger_timer_door` (base
  `trigger_capture_area`) says "the capture controller does both", but Sandcastle's area has no
  `door_name`, so on Sandcastle alone the gate never opens; under Wetsands the base resolves to
  Wetsands' binding, which opens it.
- Soldiers as cappers: `WS.MembersInside` counts AI soldiers; Sandcastle's area counts players. A
  hook seam is needed or the AI war loses captures.
- Payload, defuse and koth read capture; each moves after or with it.
- `docs/wetsands-sdk-ports-plan.md:223-229` lists `includes/koth/sv.lua` as a reader; it is stale
  (koth's reading is its entity's).
- The workbench's snapshot of capture (`sv_state.lua`) needs entity save state instead.
