# rounds

**What it is:** Wetsands' own round and match. It is TF2's `CTeamplayRoundBasedRules` rebuilt as a
feature controller over the pure model `gameplay.rounds`. The model holds the states, the transitions,
round control, the respawn waves and the next-map vote. Around the controller:

- every `team_round_timer` is bound into it;
- a gamerules proxy entity (`tf_gamerules`, `ws_gamerules` or `cs_gamerules`) forwards to it;
- the map's logic entities choose the round's "mode" through `SetMode`: control points, payload,
  koth, arena, CTF, MvM, destruction, hostage, defuse or deathmatch;
- it draws the round's whole presentation on clients: the timer, the win panel, the stalemate panel,
  the announcer and the PD/RD panels.

The SDK plan has already substituted the round on the server: `gamemode/sv_round_manager.lua`
replaces Sandcastle's `round_manager` global and forwards to this controller. Wetsands also forces
`sandcastle_gameplay` off (`shared.lua:17-25`), so Sandcastle's own round never runs under Wetsands.

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). Paths: `gamemode/` is
`/home/user/sandcastle/gamemodes/wetsands/gamemode/` and `features/` its `features/`; Sandcastle's
`gamemode/` is `/home/user/sandcastle/gamemodes/sandcastle/gamemode/`.

**Size:** 3,076 lines in 13 files. With the model it leans on, 5,631.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` 573, `sv_effects.lua` 488, `sv_timers.lua` 474, `sv_gamerules.lua` 315, `sv_players.lua` 107, `sv_snapshot.lua` 64, `sv_commands.lua` 52 | 2,073 |
| cl | `cl.lua` 546, `cl_limits.lua` 114 | 660 |
| sh | `sh.lua` (two event definitions) | 18 |
| pure modules | `text.lua` 276 (both realms), `control_points.lua` 35, `destruction.lua` 14 | 325 |
| resources.lua | none | 0 |
| model (`includes/gameplay/`) | `rounds.lua` 1,873, `rounds/timer.lua` 489, `rounds/limits.lua` 176, `rounds/state.lua` 17 | 2,555 |
| root glue serving it | `sv_round_manager.lua` | 166 |
| entities serving it | `ws_gamerules` 153, Wetsands' `team_round_timer` 124, `cs_gamerules` 44, `tf_gamerules` 7 | 328 |

**LuaJIT locals.** The server parts run in one environment (`WS.FeatureParts`, `sv.lua:254`), but
each part is its own chunk. Their top-level locals sum to 208:

- sv 56, effects 53, timers 38, gamerules 29, players 13, commands 12, snapshot 7.

LuaJIT allows 200 locals per function. Concatenating the server parts into one chunk would therefore
fail to compile, and a destination that merges them must split them again. Other counts:
`gameplay/rounds.lua` 74, `cl.lua` 48, `cl_limits.lua` 36, `text.lua` 22.

## State it holds

**Controller** (`sv.lua`, server). Lifetime: the map; `round` is remade on each match restart.
- `rounds`: the `gameplay.rounds` machine. `round`: `Rounds.New (Settings)`, the round's own fields.
- `proxy`: the gamerules entity.
- Timers:
  - `timers` and `timerList`: every bound `team_round_timer`'s model;
  - `notHudChoice`, `hudTimer`, `previousActiveTimer`;
  - `stalemateTimer`, `timeLimitTimer`;
  - `teamClocks`: koth's.
- `listeners [PHASE_SPAWN | PHASE_ACTIVATE | PHASE_ROUND_END | PHASE_ARENA_START]`: entities' and
  features' round callbacks.
- `holds`: who keeps a timer from expiring (capture, carts).
- `objective` and `objectiveState`: defuse and hostage.
- `tally` (`Limits.Tally`): frags and cash, counted toward `mp_fraglimit` and `mp_creditlimit`.
- `roundTime`, `roundTimer`, `multipleTrains`, `suppressNewMap`, `nextRoundThink`, `nextTimerThink`,
  `mapSetUp`, and the mode (`SetMode`).

**Published to clients** as Global2:
- the round: `ws_rounds_active`, `ws_round_state`, `ws_round_hud_type`, `ws_round_in_setup`,
  `ws_round_overtime`, `ws_round_winner`;
- the match: `ws_match_{winlimit,maxrounds,timelimit,rounds_played,time_end}`;
- the HUD timer: `ws_timer_*`;
- the limits: `ws_round_{fraglimit,cashlimit,frags_*,earned_*}`;
- `ws_gameplay_halted`, and the win panel's fields (the `publish_win` effect).

`WS.Rules = proxy` is set at `sv.lua:220`.

**Model** (`gameplay.rounds`): the state machine (a copy of the `GR_STATE_*` states in `state.lua`),
the round history, the played rounds, the mode class (`Mode`, `DeathmatchMode`), the respawn-wave
times per team, the scramble and restart requests, and the next-map vote's choices.

**Client view** (`cl.lua`): the announcer's armed warnings and serials, the game-over camera, the
announcement queue, and the PD/RD panels' cached scores (`cl_limits.lua`). Lifetime: the client's map.

## Wiring

**Convars** (made with `ConVarOrCreate`):
- in `sv.lua`: `mp_respawnwavetime`, `mp_bonusroundtime` (5-15), `mp_enableroundwaittime`,
  `mp_stalemate_enable`, `mp_deathmatch_enable`, `mp_stalemate_timelimit`, `mp_scrambleteams_auto`
  (and `_windifference`), `mp_winlimit`, `mp_maxrounds`, `mp_timelimit` (set to 30 at `sv.lua:72`),
  `mp_fraglimit`, `mp_creditlimit`, `mp_casual_win_conditions`, `mp_match_end_at_timelimit`,
  `mp_chattime`, `tf_overtime_nag`;
- in `sv_effects.lua`: `mp_maplist_enabled`;
- in `sv_commands.lua`, with change callbacks: `mp_restartround`, `mp_restartgame`,
  `mp_restartgame_immediate`;
- on the client: `cl_hud_round_timer_y`.

`cvars.AddChangeCallback (…, "ws_rounds_limits")` watches winlimit, maxrounds and timelimit
(`sv.lua:182`).

**Commands:** `mp_forcewin` (`sv_commands.lua`).

**Hooks added:**
- `InitPostEntity "ws_rounds"`, plus a `timer.Simple (0)` that runs `SetUpMap`;
- `PostCleanupMap "ws_rounds_proxy"`;
- `RoundWin` → `game_manager.RunActive ("RoundEnd")` (`sv.lua:318-326`);
- `TeamFrag` and `EntityEarnMoney "ws_rounds_limits"`;
- `EntityKeyValue "ws_rounds_new_map"` (`sv_effects.lua`);
- on the client: `CalcView` and `PreDrawViewModel "ws_rounds_game_over"`, `Think "ws_rounds_announcer"`,
  and `WS.HUD:Add` for the round elements and `game.match.announcement`.

**Hooks run** (by `sv_effects.lua`'s `hook` effect and by `sv_timers.lua`): `RoundActive`, `RoundStart`,
`RoundSetup`, `RoundSetupEnd`, `RoundWin`, `RoundBonus`, `RoundOvertime`, `RoundFreeze`,
`RoundSuddenDeath`, `RoundSuddenDeathEnd`, `RoundRestartSeconds`, `MatchWin`, `MatchEnded`,
`RoundStateChanged`, `TeamScoresReset`, `TeamsScrambled`.

**Hooks asked:** `HaveCombatants`, `TeamCombatants` (`sv_players.lua`).

**Listeners.** I counted them across sandcastle, nextsoldier, wartactics, foundation and jaycemod's
own addons, recounted after the addon links were restored:

| Listeners | Hooks |
|---|---|
| 7 | `RoundWin` |
| 4 | `RoundActive` |
| 3 | `RoundActivate`, `MatchWin` |
| 2 | `RoundSetupEnd` |
| 1 each | `RoundOvertime`, `RoundFreeze`, `RoundSuddenDeathEnd`, `TeamsScrambled`, `RoundSpawn` |
| none | `RoundStart`, `RoundBonus`, `RoundBonusEnd`, `RoundSetup`, `MatchEnded`, `RoundStateChanged`, `TeamScoresReset`, `RoundRestartSeconds` |

"None" means no `hook.Add` and no `GM:` method. Three methods share a name with these hooks but are
called another way, not by the hook:
- `GAME:RoundStart`: `game_default.lua:42`, `game_mvm.lua:158`, called through
  `game_manager.RunActive`;
- `ENT:RoundStart`: `tf_logic_arena/init.lua:95`;
- `ENT:RoundStateChanged`: `sc_gamerules.lua:121`, `team_train_watcher/init.lua:139`.

**game_manager:**
- `RunActive ("RoundPrepare" | "RoundStart")` at `PHASE_SPAWN` and `PHASE_ACTIVATE`;
- `RunActive ("RoundEnd")` on `RoundWin`;
- `RunActive ("Standing")`, for `ObjectiveStanding`.

**Events:** the feature defines `game_teamplay_timer_time_added` and `game_round_gore_cleared`
(`sh.lua`). The view listens to those two and to `game_announcement` and `game_points_awarded`.

**Timers and think:**
- `ThinkTimers` runs every 0.05 s and `ThinkRound` every 0.1 s, both from `Controller:Think`.
- `Controller:Think` is driven by `round_manager.Think`: Sandcastle's `Think` hook calls it, and
  Wetsands' substitute forwards the call only once the feature has loaded.
- `EndEarly` is a transaction on `WS.SlowTransactions` (5 s period, 2 passes,
  `ws_objective_unreachable`).

**Entity I/O:**
- dispatched here: `PROXY_INPUTS` (the `tf_gamerules` inputs) and `TIMER_INPUTS` (14 `team_round_timer`
  inputs);
- outputs fired by the effects `output`, `new_round_outputs`, `previous_round_end` and
  `doors_lock`/`doors_unlock` (`tf_logic_competitive`).

## Inbound: who uses it

About fifty readers, summarised here by kind. The full verdicts are in the **Caller map**.

There are two seams:
- **Service**, acting through an interface:
  - `round_manager.*`: Wetsands' substitute (`sv_round_manager.lua`), which forwards to the controller;
  - `WS.Rules` and `TeamplayRoundBasedRules ()`: `GM:Gamerules` (`init.lua:246`) returns the proxy
    entity, which forwards to the controller.
- **Model reach**: calling the controller's own methods through `WS.Feature ("rounds")`, or reading
  the model. Almost every other caller does this. 43 files outside the feature read `gameplay.rounds`
  or its parts, mostly for the `WINREASON`, `PHASE_*` and `STALEMATE` constants.

Entities, listed apart:
- the round's own: Wetsands' `team_round_timer`, `ws_gamerules`, `tf_gamerules`, `cs_gamerules`;
- the map logic: `tf_logic_koth`, `tf_logic_arena`, `tf_logic_mann_vs_machine`,
  `tf_logic_player_destruction`, `tf_logic_robot_destruction`, `tf_logic_competitive`;
- others: `npc_ctfbot`, `edit_scenario`.

## Caller map

Verdicts:
- **goes**: slices 3-6 delete it;
- **home**: after slices 3-6 it reads a Sandcastle service;
- **partly**: some of its calls have a home;
- **no home**.

"TRBR" is `TeamplayRoundBasedRules ()`, which is `sc_gamerules` after slice 5.

| Caller | API it uses | Seam | After slices 3-6 it reads | Verdict |
|---|---|---|---|---|
| `entities/team_round_timer.lua` (Wetsands) | `BindTimer`, `UnbindTimer`, `TimerInput` ×14 | model | Sandcastle's SDK `team_round_timer` (355 lines) whole (slice 4) | goes |
| `entities/ws_gamerules.lua`, `tf_gamerules.lua` | forward every input and query | model | `sc_gamerules` and Sandcastle's `tf_gamerules` (slice 5) | goes |
| `entities/cs_gamerules.lua` | base `ws_gamerules`; `SetWinningTeam`, `SetStalemate`, `STALEMATE.TIMER`; CS:S round-end inputs via `includes.hostage.rules` | model | slice 5 names only `tf_gamerules`; the natural base is `sc_gamerules` | no home |
| `entities/tf_logic_koth` | `SetMode`, `AddRoundListener` SPAWN/ACTIVATE, `CreateTimer`, `TimerInput`, `SetTeamClock`, `TeamClock`, `TimerOf` | model | listeners → `sc_gamerules`' `RoundSpawn`/`RoundActivate` inputs; timers → SDK timers; mode and team clocks: nothing | partly |
| `entities/tf_logic_arena` | `SetMode`, `AddRoundListener` ARENA_START, `ConfigureRound`, `SetCapEnableTime`, `CapEnableTime`, `State`; Global2 `ws_arena` | model | `State` → `round_manager.State`; arena's round shape (no setup, one life, cap unlock) has no Sandcastle game | no home |
| `entities/tf_logic_mann_vs_machine` (Wetsands) | `SetMode` | model | Sandcastle's `game_mvm` | home |
| `entities/tf_logic_player_destruction`, `tf_logic_robot_destruction` | `SetMode (destruction)` | model | no Sandcastle game | no home (×2) |
| `entities/tf_logic_competitive` | loads the feature for ordering | model | the plan's step-2 Wetsands listener for `doors_lock`/`doors_unlock` | home |
| `npc_ctfbot:RoundMode` | `Mode ().NAME` | model | `game_manager.Current ()` (the names differ, so it needs a mapping) | home |
| `edit_scenario` (`init.lua:72,76`) | `WS.Rules`, `WS.State`, Global2 `ws_round_winner` | service | TRBR, `round_manager.State`/`WinningTeam` | home |
| `gamemode/init.lua` | `SetUpMap` (`:241`), `GM:Gamerules` (`:246`), `WS.Rules:OnPlayerDeath` (`:266`) | both | `SetUpMap` and `Gamerules` go; respawn → `logic_sc_respawn`; `WS.RespawnAdjust` (respawn modifiers): nothing | partly |
| `gamemode/sv_round_manager.lua` | everything | service | Sandcastle's own `round_manager` | goes |
| `gamemode/sv_handicap.lua:20` | `SetWaveScale` | model | `logic_sc_respawn` has no wave scale (`GetRespawnTimeScalar` not ported) | no home |
| `gamemode/sv_votes.lua` | `Maplist`, `MatchEndFacts`, `ScramblePending`, `RestartRound`, `ScheduleScramble`; the model's `MapVoteDue`, `MapVoteChoices`, `IdleNextMap` | model | restart → `round_manager.StartRoundNow`; scramble → `logic_sc_teamrules:RequestScramble` (which restarts the match, not the next round); map vote and maplist → Wetsands' own (plan step 2); `MatchEndFacts`, `ScramblePending`: nothing | partly |
| `gamemode/sv_match_control.lua` | `SuddenDeathNow (false/true)`, `RestartRound`, `ForceMatchWin`, `ScheduleScramble`, `ScramblePending` | model | `StartBonusRoundNow`, `StartRoundNow`, `EndMatch { team }`; sudden death for the match and `ScramblePending`: nothing | partly |
| `gamemode/sv_next_soldiers.lua:63` | `RoundMode` | model | `game_manager.Current ()` | home |
| `includes/editors/sv.lua` | `WS.Rules` wave times, admin override, `RespawnsDisabled`, `RestartRound`; rounds' `HudTimer`, `TimerOf`, `TimerInput`, `AddTimerSeconds`, `Mode ().OBJECTIVE`, `SetRoundTime` | both | timers → TRBR `GetActiveRoundTimer` and SDK inputs; waves → `sc_gamerules`; admin override, `RespawnsDisabled`, `SetRoundTime`: nothing | partly |
| `includes/boss_timer/sv.lua` | `TeamClock`, `TimerInput ("pause")` | model | team clocks are koth's alone | no home |
| `includes/graveyard/sv.lua` | `SetWinningTeam`, `SetStalemate`, `AddRoundListener` SPAWN, `WS.Rules:Fire` | both | TRBR, `RoundSpawn` hook | home |
| `includes/mvm/sv.lua` | `AddRoundListener` ×2, `TimerOf`, `TimerInput ("setsetuptime")`, `InSetup` | model | `game_mvm`'s `RoundPrepare`/`RoundStart`, SDK timer, `round_manager.InSetup` | home |
| `includes/builder/sv.lua` | `SetMode (CP)`, `KeepThroughCleanup` ×2, `WS.Rules:Fire` | both | `game_control_points`, `round_manager.Preserve`, TRBR `:Fire` | home |
| `includes/capture/sv*.lua` | `History`, `AddPlayedRound`, `SetFirstRoundPlayed`, `State`, `PointsMayBeCaptured`, `AddRoundListener` ×4, `AddTimerHold` ×2, `SetStalemate`, `SetObjective`, `SetWinningTeam`, `MayWinByPoints`, `InOvertime`, `ProxyInput`, `CapSounds` | model | mostly `sc_gamerules` (its `TimerMayExpire` reads `trigger_capture_area:IsCapturing`); mini-round history (`team_control_point_round` not ported) and `CapSounds`: nothing | partly |
| `includes/payload/sv.lua` | `SetMode`, `SetMultipleTrains`/`HasMultipleTrains`, `Mode`, `HudTimer`, `AddTimerSeconds`, `AddTimerHold` | model | `game_payload`, `CartRules`, `TimerMayExpire` (`team_train_watcher`), `logic_sc_timer_proxy` | home |
| `includes/flag/sv.lua` | `SetMode`, `Mode`, `State`, `InSetup` | model | `game_ctf`, `round_manager` | home |
| `includes/hostage/sv.lua` | `SetMode`, `ConfigureRound`, `State`, `SetWinningTeam`, `AddRoundListener` ARENA_START | model | the CS:S round (fought in `STALEMATE`, `includes.hostage.rules`) has no Sandcastle shape | no home |
| `includes/defuse/sv.lua` | `SetMode`, `ConfigureRound`, `SetObjectiveState` ×4, `SetWinningTeam`, `State`, `AddRoundListener` | model | as hostage | no home |
| `battle_brawlers/sv_field.lua` | `TeamClock`, `TimerOf`, `HudTimer`, `CapEnableTime` | model | `HudTimer`/`TimerOf` → TRBR `GetActiveRoundTimer`; team clocks and cap-enable time: nothing | partly |
| `battle_brawlers/sv_map.lua` | `Mode ().NAME`, `STALEMATE_IS_ROUND`, `InSuddenDeath` | model | `game_manager.Current`, `round_manager.State () == GR_STATE_STALEMATE`; `STALEMATE_IS_ROUND` (a mode field): nothing | partly |
| `battle_brawlers/sv_enlist.lua` | `WS.Rules:RespawnsDisabled`, `GetRespawnWaveMaxLength` | service | `logic_sc_respawn:WaveLength`; `RespawnsDisabled`: nothing | partly |
| `battle_brawlers/sv_hazards.lua` | `WS.FeatureLoaded ("rounds")` | model | the question goes away with the feature | goes |
| `includes/gamemode/sv.lua` | `Mode ().PLAYERS_NEEDED`, `RoundLimits`, `EnsureRules`, `WS.Rules:Halt/CleanUp/BeginGame` | both | halt/begin → `round_manager.Think` inactive and `StartMatch`; `PLAYERS_NEEDED` → a game class field; `RoundLimits`: nothing | partly |
| `includes/gamemode/cl.lua:99` | `ScoresTop (h)` | model (view) | Wetsands' round presentation (see Proposed destination) | home |
| `includes/koth/cl.lua` | `Pregame`, `KothUnlockEnd` | model (view) | koth's HUD goes upstream; the view's helpers stay in Wetsands | no home |
| arena, payload, flag and capture `cl.lua` | load the view for ordering only | — | nothing to read | goes |
| `addons/sandcastle_dev/sv_harness.lua` (jaycemod) | `Snapshot`/`Restore`, `PreroundEnd`, `State`, `Winner`, timers, `Proxy` | model | `round_manager`'s match is a coroutine that no scenario can restore | no home |
| `addons/sandcastle_dev/sv_state.lua` | controller fields for freeze/step | model | `round_manager.State`; freeze needs a hook Sandcastle lacks | partly |
| `addons/sandcastle_dev/sv_util.lua`, probes | `State`, `ProxyInput` | model | `round_manager.State`, TRBR inputs | home |
| `.workbench` checks (`server_hotswap_test`, round probes) | `Controller.rounds` | model | rewritten against `round_manager` | partly |

**Second tier: the published facts.** Many files read these through `sh_core.lua:220-300`.

| Fact | Readers | After slices 3-6 |
|---|---|---|
| `WS.State ()` (Global2 `ws_round_state`) | both realms, about 30 | `round_manager.State ()` (Global2 `SandcastleRoundState`, shared) |
| `WS.Active ()` (`ws_rounds_active`) | both realms | `GAMEMODE:IsGameplay ()`, once the plan's open question on the `sandcastle_gameplay` override is settled |
| `WS.InSetup ()` (`ws_round_in_setup`) | both realms | `round_manager.InSetup ()`, **server only**: client readers lose it |
| `WS.InOvertime ()` (`ws_round_overtime`) | both realms | TRBR `InOvertime`, **server only** (`sc_gamerules` is `TRANSMIT_NEVER`) |
| `WS.GameplayStopped ()` (`ws_gameplay_halted`) | both realms | TRBR `IsGameplayStopped`, **server only** |
| `ws_timer_*` | rounds' and koth's HUD | the SDK timer's NetworkVars (slice 4) |
| `ws_match_*` | the tournament panel, the win panel | nothing publishes them |
| the win panel's fields | `cl.lua` | `teamplay_round_win`'s fields (slice 3 step 1) |

**Count.** 10 callers in the main map have no home after slices 3-6:
`cs_gamerules`, `tf_logic_arena`, `tf_logic_player_destruction`, `tf_logic_robot_destruction`,
`sv_handicap`, `boss_timer`, `hostage`, `defuse`, `koth/cl` and `sv_harness`.

Two second-tier facts also have no home: the client readers of `InSetup`, `InOvertime` and
`GameplayStopped` (counted once), and `ws_match_*`. That makes **12 in all**.

12 rows are partly homed. Their leftovers fall into five gaps:
1. **Team clocks:** koth, boss_timer, aiwar.
2. **Round shapes with no Sandcastle game:** arena, destruction, hostage, defuse, deathmatch.
3. **Respawn tuning:** wave scale, admin override, `RespawnsDisabled`, respawn modifiers.
4. **Match control's extras:** sudden death for the match, a pending scramble, `MatchEndFacts`.
5. **Server-only facts that clients read.**

## Outbound: what it uses

- **Model:** `gameplay.rounds` (with `state`, `timer`, `limits`), `gameplay.standing` (through
  `Standing`), `gameplay.respawn_modifiers` (`WS.RespawnAdjust`).
- **Sandcastle:**
  - `round_manager`'s constants (`GR_STATE_*`);
  - `game_manager` (`RunActive`, `Enabled`);
  - Sandcastle's `includes/tf_hud.lua`, of which Wetsands has a duplicate `includes/tf_hud.lua` (the
    view requires the copy).
- **Features:**
  - `gamemode`: `StartAtLoad` (`sv.lua:482,517`);
  - `world`: `OpenDoors` when halted;
  - `hostage.rules`, through `cs_gamerules`.
- **Glue:** `WS.Events`, `WS.HUD`, `WS.SlowTransactions`, `WS.Deadline`, `WS.SetSpawnStatus`,
  `WS.Announce`, `WS.PlaySoundTo`, `WS.SetPlayerTeam`.
- **GMod:**
  - `game.CleanUpMap` (with `CLEANUP_KEEPS` and `KeepThroughCleanup`);
  - `changelevel`, through `RunConsoleCommand`;
  - the maplist reads;
  - Global2;
  - `ents.Create` (the proxy and the timers).

## Client side

`cl.lua` (546 lines) is the View. It draws:
- the round timer;
- the win and stalemate panels;
- the setup and overtime cues;
- the announcer's countdown lines;
- the game-over camera;
- the "time added" flash;
- the gore-cleared notice.

`cl_limits.lua` (114) draws the PD/RD and fraglimit panels.

`text.lua` (276 lines, shared) holds the words and layouts: `ShowsTeamBar`, `WinPanel`,
`StalematePanel`, `TimerDisplay`, `KothClocksLive`. `includes/gamemode/tournament.lua` reads it too.

The view reads only Global2, never the controller. It is loaded when the server announces the
feature. Other views call into it: `gamemode/cl` calls `ScoresTop`, and `koth/cl` calls `Pregame`
and `KothUnlockEnd`.

## Tests

The `rounds` group in `tests/suites.lua`:

| Test | Lines | Notes |
|---|---|---|
| `rounds_game` | 1,785 | |
| `round_manager` | 458 | |
| `rounds_controller_load` | 334 | loads `sv.lua` |
| `rounds_hooks` | 258 | loads `sv.lua` |
| `rounds_capture_seam` | 233 | |
| `rounds_modes` | 232 | |
| `rounds_snapshot` | 212 | |
| `rounds_sc_teamrules` | 183 | |
| `rounds_rules` | 155 | |
| `rounds_wetsands_games` | 105 | |
| `rounds_sc_respawn` | 76 | |
| `rounds_sc_roundrules` | 74 | |
| `features_rounds_text` | 284 | |
| `features_rounds_destruction` | 51 | |
| `games_gameplay_rounds_limits` | 216 | |
| `games_gameplay_rounds_timer` | 424 | |

`server_hotswap_test` also sets `Controller.rounds`.

`rounds_game` tests the model's states and transitions, which slice 3 deletes. Its cases worth
keeping need rewriting against `round_manager`'s tests: sudden death, winlimit, scramble timing and
the wave arithmetic. `round_manager_test` and the three `rounds_sc_*` tests already test Sandcastle's
side.

## Sandcastle counterpart

**Already there.** The SDK plan audited these, so they are not re-audited here:
- `round_manager`: 511 lines on indev, not the plan's 197. It has `GR_STATE_*`, `EndRound`, `Declare`,
  `AddTeamScore`, `AdjustTime`, `Preserve`, `EndMatch`, `SetWaiting`, `StartMatch(Now)`,
  `StartRound(Now)`, `StartBonusRound(Now)`, `Think`, `SetSetup`/`InSetup`, `State`, `WinningTeam`.
- `sc_gamerules` (346 lines, server only).
- The SDK `team_round_timer` (355 lines).
- `game_manager` and its games: `game_control_points`, `game_ctf`, `game_payload`, `game_mvm`,
  `game_elimination`, `game_teamplay`, `game_default`.
- The `logic_sc_*` entities:
  - `logic_sc_respawn`: waves;
  - `logic_sc_teamrules`: scramble, which restarts the match;
  - `logic_sc_roundrules`: winlimit, maxrounds, waiting for players;
  - `logic_sc_timer_proxy`;
  - `logic_sc_control_point`.

**Missing in Sandcastle**, for this feature's behaviour:
- `mp_forcewin`, `mp_restartround` and `mp_timelimit` handling;
- `tf_logic_koth` and `tf_logic_arena`;
- `WINREASON` constants (only comments, at `round_manager.lua:425,431`);
- `GetRespawnTimeScalar`;
- `team_control_point_round`;
- forced autobalance and auto-scramble;
- all of slice 3 step 1: intermission, TF2 sudden death, switch teams, the win panel's fields, the
  round hooks.

## Proposed destination

No new global: `round_manager` is already the round's service.

| Piece | Kind | Name | Why (from the code) |
|---|---|---|---|
| The state machine, transitions, `Controller:Think`/`ThinkRound`, `Apply`'s state effects, `sv_round_manager.lua`, the `sandcastle_gameplay` override | delete | — | Slice 3 step 3; `round_manager` and `sc_gamerules` are the service |
| Round behaviours Sandcastle lacks: switch teams, score only on a full round, new-round outputs, previous-round-end, the time limit, intermission, TF2 sudden death, the win panel's fields, auto-scramble, forced balance, the round hooks, `mp_forcewin`/`mp_restartround`/`mp_restartgame` | Sandcastle service (`round_manager`) and entity code (`sc_gamerules`, `logic_sc_*`) | `round_manager` | Slice 3 step 1. `mp_forcewin` and the restart convars are not in the plan's list: add them (`sv_commands.lua`, 52 lines). Port only the hooks with listeners (Blocker 1) |
| `sv_timers.lua`, `rounds/timer.lua`, Wetsands' `team_round_timer` | delete; client warnings go to Sandcastle | SDK `team_round_timer` | Slice 4. The timer model's client warnings (`ArmClientWarnings`, `CountdownLines`, `WarningSound`) have no SDK twin, so they move to Sandcastle's timer HUD |
| `ws_gamerules`, `tf_gamerules`, the proxy inputs in `sv_gamerules.lua` | delete | `sc_gamerules`, Sandcastle's `tf_gamerules` | Slice 5 |
| `cs_gamerules` | Wetsands entity code on `sc_gamerules` | `cs_gamerules` | **Contestable**: slice 5 is silent on it. The alternative, folding its inputs into a `game_cstrike` class, leaves the map I/O (`TerroristsWin`, …) with no home |
| Modes → games: CP, payload, CTF, MvM | game class (exists) | `game_control_points`, `game_payload`, `game_ctf`, `game_mvm` | `Mode.PRIORITY` mirrors game `PRIORITY`; the `SetMode` callers become `game_manager` calls |
| Modes: koth, arena, destruction | Sandcastle game class (new, upstream) | `game_koth`, `game_arena`, `game_destruction` | Operator decision 2 (TF2 goes upstream). Koth's team clocks go with `game_koth`, not `round_manager`. **Contestable**: team clocks as a `round_manager` verb would serve boss_timer and aiwar too, at the cost of a koth noun in the service |
| Modes: hostage, defuse; deathmatch with `Limits.Tally` (`mp_fraglimit`, `mp_creditlimit`) | Wetsands game class | `game_cstrike` (exists, 2 lines), `game_deathmatch` | CS:S stays in Wetsands; deathmatch is the plan's tiebreaker game |
| Map rotation and vote: `NextMap`, `MapsMatching`, `MaplistNext`, `MapVoteDue`, `MapVoteChoices`, `IdleNextMap`, `Maplist`, `mp_maplist_enabled`, `changelevel`, with `sv_votes.lua`'s map vote | Wetsands library | `map_rotation` | About 450 lines. Readers: `sv_votes`, the intermission listener, `sandcastle_dev`. Already pure rules (`rounds.lua:278-427`) with no state kept between calls. Not a service: it has two readers |
| Respawn waves (`rounds.lua:1705-1873`), wave scale, admin override, `RespawnsDisabled` | Sandcastle entity code | `logic_sc_respawn` | The plan's step, once `GetRespawnTimeScalar` is ported; handicap's wave scale rides on it |
| Presentation: `cl.lua`, `cl_limits.lua`, the win song, the announcer, the `publish_win` globals, `clear_gore` and its event, the time-added event | Wetsands root glue | `cl_round_hud.lua`, plus `sv_round_cues.lua` for the listeners | Wetsands keeps its presentation (decision 2); these are plan step 2's listeners |
| `text.lua` (276 lines), with the words in `includes/gamemode/tournament.lua` | Wetsands library | `round_text` | Pure; two views read it (rounds' HUD and the tournament panel) |
| `EndEarly`'s fact watch (`ws_objective_unreachable`) | Wetsands root glue | in `sv_round_cues.lua` | It serves the AI war; it ends the match through `round_manager.EndMatch` |
| `sv_snapshot.lua` | delete | — | Nothing to snapshot once the round is `round_manager`'s. The workbench's capture loses rounds (Blocker 5) |
| `control_points.lua`, `destruction.lua` | fold into their game classes | — | Each is a `Mode` subclass |
| `includes/tf_hud.lua` (Wetsands) | delete | Sandcastle's | A duplicate |

## Blockers and risks

1. **Slice 3 step 1 is the blocker.** Nothing can move until `round_manager` carries intermission,
   TF2 sudden death, switch teams and the round hooks. Eight of the hooks run today have no listener
   (no `hook.Add` and no `GM:` method in any repo), so they can be dropped rather than ported:
   `RoundStart`, `RoundBonus`, `RoundBonusEnd`, `RoundSetup`, `MatchEnded`, `RoundStateChanged`,
   `TeamScoresReset`, `RoundRestartSeconds`.
2. **Client-visible facts.** `sc_gamerules` is `TRANSMIT_NEVER`, and `round_manager.InSetup` is a
   server local. Today clients read `WS.InSetup`, `WS.InOvertime`, `WS.GameplayStopped` and
   `ws_match_*`. Something must publish them: Global2 in `round_manager`, or NetworkVars on the timer.
3. **Scramble works differently.** `logic_sc_teamrules:RequestScramble` scrambles and restarts the
   match. Wetsands schedules a scramble for the next round (`ScheduleScramble`, `ScramblePending`).
   `sv_votes` and `sv_match_control` change behaviour unless Sandcastle gets a pending scramble.
4. **Round shapes with no Sandcastle game:** arena, PD/RD, hostage, defuse, deathmatch, and koth's
   team clocks. Each needs its game class before its entity can stop calling `SetMode`.
5. **The workbench.** `sandcastle_dev`'s scenarios snapshot and restore the controller, but
   `round_manager`'s match is a coroutine. Scenarios saved mid-round break until `round_manager` can
   be captured.
6. **Locals.** The server parts have 208 top-level locals between them, so merging them into one
   chunk would not compile.
7. **The plan is stale in two places.** Its reader list names `includes/koth/sv.lua`, which is 4
   lines (the work is `tf_logic_koth`'s). It gives `round_manager` as 197 lines; on indev it is 511.
8. **Tests.** `rounds_game_test` (1,785 lines) tests the model, and slice 3 deletes most of what it
   holds.
