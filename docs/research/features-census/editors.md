# editors

**What it is:** The verbs behind Wetsands' admin editors (`edit_gamerules`, `edit_roundtimer`, the
hidden `ws_gameplay_settings`) and the match-control console commands: read and change team scores,
respawn wave times, the win-condition convars, the round (reset, round time), the payload cart
(speed, back or on a checkpoint) and the HUD's round timer (time left, pause, add team time, take
time away), each change told to everyone as an admin notice once the admin has left the fields alone
(`sv.lua:1-19`). A facade: it holds no rules of its own; each verb is a call on the rounds
controller, `WS.Rules`, the payload controller, a train watcher or `team`. Read on `indev` (jaycemod
`102b75d`, sandcastle `d4d85f7`); unchanged from `main`. No `main`-era draft existed.

**Size:** 209 lines in 1 file.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 209 |
| cl | none | 0 |
| sh | none | 0 |
| pure modules | none | 0 |
| resources.lua | none | 0 |

Beside it, the editor family (counted): `entities/ws_editor.lua` (103, the editors' base on
Sandcastle's `base_edit`), `edit_gamerules.lua` (47), `edit_roundtimer.lua` (61),
`ws_gameplay_settings.lua` (96); `gamemode/sh_editors.lua` (49, `WS.EditorAction`: a right-click
entry on an editor), `sh_editors_cart.lua` (43), `sh_editors_point.lua` (65, capture's entries, not
this feature's); `gamemode/sv_match_control.lua` (144, the Match Control commands). About 610 lines.

## State it holds

- `scoredFrom` (`sv.lua:29`): team to its score before the changes being settled; cleared when the
  notice fires. Lifetime: the map.
- Timers `ws_admin_notice_<key>` and `ws_admin_notice_score_<team>` (`:18`, `:34`): the settle
  delay (`SETTLE = 3` s) before a notice.
- Nothing else: every value it shows is read live from its owner.

## Wiring

- `timer.Create` for the settled notices (above); `WS.Notify (notices)` with
  `includes.admin_notices`' builders (`PointsAwarded`, `RespawnTimesModified`, `MapRespawnWaves`,
  `RespawnsDisabled`, `TimerPaused`); `WS.Events.Fire ("game_points_awarded")` (`:39`, a
  `WS.Events` event defined in `sh_announcer.lua:64`, heard by `features/rounds/cl.lua:175`).
- No hooks, net, convars or commands of its own. The commands that call it are
  `sv_match_control.lua`'s (`mp_cart_advance`, `mp_cart_retract`, `mp_round_timer_add`,
  `mp_round_timer_pause`, `mp_respawn_maptimes`, `:118-144`), gated by `system.permissions.TAMPER`
  and `mp_tampering_enabled` (`sh_permissions.lua:9`).
- When it loads: on every map. `sh_gameplay.lua:62-67` keeps one `ws_gameplay_settings` on every map
  (`InitPostEntity`, `PostCleanupMap`), and `ws_editor:Initialize` asks `WS.Feature ("editors")`
  (`ws_editor.lua:73`). The per-map laziness the loader offers does nothing here.

## Inbound: who uses it

Entities (through `ws_editor`'s fields, each `read (editors)`/`write (editors, v)`, and its actions):
- `ws_editor.lua:73,88,96`: holds the controller as `self.editors`, mirrors `read`s twice a second,
  hands edits to `write`.
- `ws_gameplay_settings.lua:29-77`: `WinCondition`/`SetWinCondition`, `TimeLeft`/`SetTimeLeft`,
  `Paused`/`SetPaused`, `RespawnTime`/`SetRespawnTime` (each team, both), `RespawnsDisabled`/
  `SetRespawnsDisabled`, `Score`/`SetScore`.
- `edit_gamerules.lua:24-44`: `CartSpeed`/`SetCartSpeed`, actions `ResetRound`, `UseMapRespawnTimes`.
- `edit_roundtimer.lua:42-58`: actions `AddTeamTime`, `RemoveTime`, `SetRoundTime`.

Gamemode files:
- `sh_editors.lua:44`: every editor action's `run (WS.Feature ("editors"), ent, value)`.
- `sh_editors_cart.lua:32,40`: `RetractCart`, `AdvanceCart` (a cart's right-click).
- `sv_match_control.lua:105-144`: `AdvanceCart`, `RetractCart`, `SetTimeLeft`/`TimeLeft`,
  `SetPaused`/`Paused`, `UseMapRespawnTimes`.

All callers reach the controller by name; it is itself a facade onto the rounds' model, so they act
through it rather than into a model. No other feature calls it.

## Outbound: what it uses

- Features: `rounds` (`HudTimer`, `TimerOf`, `TimerInput`, `AddTimerSeconds`, `Mode ().OBJECTIVE`,
  `SetRoundTime`: `:140-198`), `payload` (`CartSpeedScale`, `SetCartSpeedScale`, `:123-135`), each
  loaded only where its entity exists (`team_round_timer`, `team_train_watcher`).
- WS root: `WS.Rules` (`TeamRespawnWaveTime`, `SetAdminRespawnWaveTime`, `RespawnsDisabled`,
  `SetRespawnsDisabled`, `RestartRound`), `WS.Active`, `WS.State`, `WS.STATE`, `WS.Notify`,
  `WS.Events`, `WS.TeamName`, `WS.TEAM_RED/BLUE`, `WS.require ("includes.admin_notices")`.
- Entities: `team_train_watcher`'s `RetractToCheckpoint`, `AdvanceToNextCheckpoint` (`:111-117`).
- GMod: `team.GetScore`/`SetScore`, `GetConVar` (`mp_winlimit`, `mp_maxrounds`, `mp_timelimit`).
- games models: none directly (`system.permissions` is read by the editor family, not the feature).

## Client side

None. The editors' fields are NetworkVars with `Edit` tables (`ws_editor.lua:28-49`), shown by
Sandbox's "Edit Properties"; the actions are Sandbox `properties` (`sh_editors.lua`), shared.

## Tests

- `tests/gameplay_settings_test.lua` (146): loads `features/editors/sv.lua` by path in a fake env
  (`:104`) for the win conditions; checks the settings and editor entities' fields call the
  controller's verbs (`:126-143`).
- `tests/editor_actions_test.lua` (`sh_editors.lua`), `tests/editor_point_test.lua`
  (`sh_editors_point.lua`), `tests/match_control_test.lua` (its fake `WS.Feature` answers only
  `rounds`: the tamper commands' editors calls are untested), `tests/ws_admin_notices_test.lua`.
- No test drives the timer, respawn or cart verbs.

## Sandcastle counterpart

Sandcastle has the Sandbox editors' base `base_edit` and `edit_sun`, `edit_fog`, `edit_sky`, but no
round editors and no admin verbs. What each verb changes already has a Sandcastle owner, or will once
the SDK ports plan's slices land:
- the round: `round_manager` (`AdjustTime`, the round's restart; it runs `RoundTimeAdjusted`,
  `TeamScored`);
- respawn wave times: `sc_gamerules` (`AddTeamRespawnWaveTime`, `sc_gamerules.lua:267`); no admin
  override or "respawns disabled" yet;
- the timer: `team_round_timer` (`SetTimeRemaining`, `PauseTimer`, `ResumeTimer`,
  `AddTimerSeconds (seconds, team)`, `team_round_timer.lua:179-230`);
- the cart: `team_train_watcher` and `game_payload`.
Sandcastle has no privilege system (its admin checks are `ply:IsAdmin ()`, `commands.lua`), where
Wetsands gates the editors by `system.permissions.TAMPER` (56 reads of `WS.Can`/`system.permissions`).

## Proposed destination

The verbs are not a model and not a service of their own: they are a door onto services that exist
or are coming (`round_manager`, the gamerules entity, the timer and cart entities). Split it so each
verb lands on its resource's owner, and the editor family goes upstream as Sandbox tooling.

1. **Delete the feature**; its verbs land on their owners (Sandcastle, entity code and the existing
   service `round_manager`): the timer verbs on `team_round_timer` (slice 4), the respawn verbs and
   their admin override on the gamerules entity (slice 5: `SetAdminRespawnWaveTime`,
   `RespawnsDisabled` join `sc_gamerules`), reset and round time on `round_manager` (slice 3), cart
   speed on `game_payload`, scores on `team.SetScore`, win conditions on their convars. "Which timer
   is the HUD's" (`HudTimer`) becomes the gamerules' or `round_manager`'s answer.
2. **Sandcastle entity code: the editor family.** `ws_editor` (as Sandcastle's base of round editors
   on `base_edit`), `edit_gamerules`, `edit_roundtimer`, `ws_gameplay_settings`; each field's
   `read`/`write` calls the owner directly. The privilege check (`CanEditVariables`,
   `ws_editor.lua:51`) becomes a gamemode method Sandcastle answers with `IsAdmin` and Wetsands
   overrides with `system.permissions.TAMPER`.
3. **Sandcastle root glue `sh_editors.lua`** (`EditorAction`, 49 lines, renamed off `WS`) and
   `sh_editors_cart.lua` (the cart's entries); `sh_gameplay.lua`'s `KeepSettings` (one settings entity
   a map) with them.
4. **Wetsands root glue: the admin notices.** The settle-then-notify policy (`SETTLE`, `scoredFrom`,
   `game_points_awarded`) is Wetsands presentation (`includes/admin_notices.lua` also carries the AI
   war's notices): it listens to the owners' hooks (`RoundTimeAdjusted`, `TeamScored`, and ones the
   owners lack today: a timer paused, a respawn time set by an admin, a score set by hand).
5. **`sv_match_control.lua`** stays root glue (Sandcastle's for the round and match commands, once
   they call `round_manager`), its tamper commands calling the same owners as piece 2.
   Contestable alternative to pieces 1 and 5: **a Sandcastle library `match_control`**
   (`includes/match_control.lua`, about 300 lines) merging `editors/sv.lua`'s verbs with
   `sv_match_control.lua`'s (sudden death, restart, force win, scramble), read by the editor family,
   the actions and the commands. It keeps every admin verb in one place, and it could move before the
   slices as a Wetsands library (once `libraries.lua` searches a derived gamemode's `includes/`,
   `loader.md`); the cost is a library whose every function forwards to another owner, which the
   principle ("not many modules each doing one operation") argues against once the owners hold the
   verbs. Not a global either way: three reader families, one purpose.

## Blockers and risks

- **Not a leaf.** Every verb rides a Wetsands system that the SDK ports plan retires: `WS.Rules`
  and the rounds controller (slice 3), the rounds' timer model (slice 4), `ws_gamerules` (slice 5),
  and the payload feature. It moves after them, not before. Top blocker.
- **Privileges**: the editor family's gate is Wetsands' `system.permissions` and
  `mp_tampering_enabled`; Sandcastle has none, so upstream needs the gamemode method of piece 2.
- **Notices need hooks the owners lack** (a pause, an admin respawn time, a hand-set score):
  each a new hook in Sandcastle, or the notices stay as calls in Wetsands' own glue.
- **Loaded on every map** through `ws_gameplay_settings`: a change to it reaches every map at once.
- `tests/gameplay_settings_test.lua:104` loads `features/editors/sv.lua` by path; it is rewritten
  with piece 1.
- The tamper commands' editors calls have no test (`match_control_test`'s fake refuses "editors").
