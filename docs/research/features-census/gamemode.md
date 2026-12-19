# gamemode

**What it is:** Wetsands' own mode switch, which sits above the round. It has two modes:
- **Sandbox mode**: no rounds, the spawn doors open, the map played like Sandbox;
- **Gameplay mode**: the rounds run.

It also runs the transition between them: a countdown that cleans the map, announces the match, holds
a first pre-round and then begins. Around the switch it holds:
- the wait for players before a game may begin (`mp_waitingforplayers`, the round mode's
  `PLAYERS_NEEDED`);
- TF2's ready-up while the game waits: teams ready as a whole, as in tournament mode, or each MvM
  defender on its own;
- the tournament panel (`CHudTournament`) that shows the wait and the ready-up;
- the "new game" description told as a game starts.

The rules live in the pure model `system.gamemode` (`includes/system/gamemode.lua`). The feature's
controller feeds the model the time, plays the cues it returns, and drives the rounds controller
(`WS.Rules:Halt/CleanUp/BeginGame`). Requests arrive from:
- the Begin Game and Stop Game buttons, and the console (`sh_gameplay.lua`);
- the AI war (`battle_brawlers/sv_war.lua:279`).

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). `gamemode/` is
`/home/user/sandcastle/gamemodes/wetsands/gamemode/`.

**Size:** 1,088 lines in 5 files. With its model, 1,448.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 456 |
| cl | `cl.lua` | 201 |
| sh | none | 0 |
| pure modules | `tournament.lua` 312 (panel layout and words; requires `includes.rounds.text`), `gameplay.lua` 67 (`Describe`: the mode and objectives told as a game starts), `ready.lua` 52 (`Kind`, `Met`, `Enabled`, `MayToggle`) | 431 |
| resources.lua | none | 0 |
| model | `includes/system/gamemode.lua` (`system.gamemode`) | 360 |
| root glue serving it | `sh_gameplay.lua` (the requests, the gameplay events, the `sv_gameplay_*` settings) | 122 |

**Locals:** `sv.lua` 34, `cl.lua` 22, `tournament.lua` 41. All are far below LuaJIT's limit.

## State it holds

**Controller** (`sv.lua`, server). Lifetime: the map.
- `mode`: `Gamemode.New (WS.Active (), true)`, the model's `Mode`. It holds Sandbox, Gameplay,
  `WAITING` or the transition, with the countdown's end and the cues not yet played.
- `transitionSounds`: the sounds the countdown is playing.
- `teamReady`: team → ready, the tournament kind of ready-up.
- Each player's own ready flag, held on the player as NW2 `ws_ready` (the MvM kind).

**Persisted:** `sv_gameplay_enabled` keeps the settled mode across map changes (the model's
`SETTING`). `sv_gameplay_disable_sandbox` forbids Sandbox mode altogether; the model's refusal for it
reads "Wetsands is always in Gameplay mode" (`gamemode.lua:84`).

**Published to clients** as Global2:
- `ws_gamemode_transition_end`;
- `ws_gamemode_waiting_have` and `ws_gamemode_waiting_need`;
- `ws_ready_team_<team>`.

**Client view** (`cl.lua`): only what the panel draws from those globals.

## Wiring

**Convars:** `mp_waitingforplayers` (`sv.lua:36`), plus the `sv_gameplay_*` settings in
`sh_gameplay.lua`.

**Commands:** `player_ready_toggle`.

**Timers:** `ws_gamemode_transition` (every 0.1 s: `Mode:Advance`, the cues) and `ws_gamemode_waiting`
(every 1 s: counts the players and calls `Mode:Players`).

**Hooks run:**
- `GameStarting` and `GameStopped`: builder listens;
- `MatchStart`: builder listens;
- `GameBegin`: `sv_handicap` listens;
- `RoundPlayersReady` (`sv.lua:294`): its one listener is `GM:RoundPlayersReady`, `sh_aiwar.lua:199`;
- `MatchTimerHurried`: the feature listens itself, as `"ws_announcer"`.

**Hooks asked:** `GameplayBotsReady` (answered by `battle_brawlers/sv_bot_quota.lua`) and
`TeamCombatants` (answered by aiwar's `sv_war`).

**Hooks added:** `ShowSpare2 "ws_gamemode_ready"` (F4 toggles ready), and `MatchTimerHurried
"ws_announcer"`.

**Events:** `game_gameplay_chat`, `game_gameplay_transition_cancelled`, `game_gameplay_called_off`.
`sh_gameplay.lua` defines them.

**Client:** a HUD element `game.match.tournament`, shown only while `WS.Active ()`.

## Inbound: who uses it

| Caller | API | Seam |
|---|---|---|
| `sh_gameplay.lua:43` (the Begin/Stop buttons) | `WS.Feature ("gamemode"):Request (want, SOURCE_BUTTON, ply)` | controller reach |
| `sh_gameplay.lua:57` (the console) | `Request (GAMEPLAY, SOURCE_CONSOLE)` | controller reach |
| `battle_brawlers/sv_war.lua:279` | `Request (GAMEPLAY, SOURCE_AI_WAR, nil, Story ())`; also reads `system.gamemode`'s constants (`:8`) | controller reach |
| `includes/rounds/sv.lua:482,517` | `StartAtLoad ()` once the map is set up, including a game begun on a map without rounds (the model's `loadRounds`) | controller reach |
| `includes/rounds/cl.lua`, `text.lua` | read `ws_gamemode_*` (the transition's end, the wait) to place the round timer and the team bar | published facts |
| `includes/builder/sv.lua` | listens to `GameStarting`, `GameStopped`, `MatchStart` | hooks |
| `gamemode/sv_handicap.lua` | listens to `GameBegin` | hooks |
| `gamemode/sh_aiwar.lua:199` | `GM:RoundPlayersReady` | hooks |
| `battle_brawlers/sv_bot_quota.lua` | answers `GameplayBotsReady` | hooks |

There are no entity callers. On the jaycemod side, the tests listed below read `system.gamemode`, as
does the in-game check `.workbench/experiments/ingame/ingame/checks/gameplay_start.lua`.
`addons/sandcastle_dev`, nextsoldier and wartactics do not read the feature or its model; I checked
this again after the addon links were restored.

## Outbound: what it uses

- **Rounds:**
  - the controller: `Mode ().PLAYERS_NEEDED`, `RoundLimits`, `EnsureRules`;
  - the proxy: `WS.Rules:Halt`, `CleanUp`, `BeginGame`;
  - `Rounds.PlayersNeeded`;
  - on the client, `WS.Feature ("rounds"):ScoresTop (h)` (`cl.lua:99`);
  - `tournament.lua` requires `includes.rounds.text` (`ShowsTeamBar (WS.State ())`).
- **Glue:** `WS.Active`, `WS.State`, `WS.GameplayStopped`, `WS.ExpectedPlayersIn`, `WS.AutoTeam`,
  `WS.SetPlayerTeam`, `WS.Announce`, `WS.PlaySoundTo`, `WS.Events`, `WS.HUD`.
- **MvM:** `GetGlobal2Bool ("ws_mvm")` picks the kind of ready-up.
- **Model:** `system.gamemode` (`generator.state_machine` underneath), `gameplay.teams` (through
  `ready.lua`).

## Client side

`cl.lua` (201 lines) draws TF2's tournament panel: the countdown to the game, the wait ("waiting for
players, n of m"), and each team's or defender's ready state, with the round scores from the rounds
view (`ScoresTop`). `tournament.lua` holds its layout and words (312 lines, pure, tested).
`gameplay.lua` writes the new-game description that the server tells.

## Tests

| Test | Lines | Notes |
|---|---|---|
| `games_system_gamemode_test` | 530 | the model |
| `gamemode_round_players_ready_test` | 305 | loads `includes/gamemode/sv.lua` |
| `gamemode_tournament_test` | 221 | |
| `gamemode_ready_test` | 75 | |
| `gameplay_test` | 35 | |

`aiwar_controller_test` and `nav_generate_test` read `system.gamemode`'s constants.

## Sandcastle counterpart

- **The switch.** `sandcastle_gameplay` (`sandcastle/gamemode/shared.lua:78`, archived and
  replicated) and `GM:IsGameplay ()` (`:80`) are the same switch, Sandbox or gameplay. But Sandcastle
  has no countdown, no cues and no request sources, and Wetsands forces the convar off
  (`wetsands/gamemode/shared.lua:17-25`), so the two never meet.
- **Waiting for players.** Sandcastle's `logic_sc_roundrules` waits by time
  (`mp_waitingforplayers_time`, `_cancel`, `_restart`: "the first round waits, the map played freely",
  `logic_sc_roundrules.lua:5-11`), and `round_manager` has `SetWaiting`/`Waiting`. Wetsands waits by
  count: the round mode's `PLAYERS_NEEDED`, humans and NPCs on teams. Wetsands' `round_manager`
  substitute raises an error on `SetWaiting`.
- **Ready-up and the tournament panel:** no counterpart. `game_mvm` has no ready-up.

## Proposed destination

The feature splits along the operator's line: the switch is Sandcastle's, and the presentation and
the AI war's say are Wetsands'.

| Piece | Kind | Name | Why (from the code) |
|---|---|---|---|
| The settled mode: Sandbox or Gameplay, persisted, refusals (`NO_ROUNDS`, `ALREADY_*`, `SANDBOX_DISABLED`) | Sandcastle root glue beside `GM:IsGameplay` | `sandcastle_gameplay` (existing convar) | It is the same switch. `sv_gameplay_enabled` duplicates `sandcastle_gameplay`. This depends on the SDK plan's open question: Wetsands must stop forcing the convar off |
| The countdown transition (`LOAD_COUNTDOWN` 180, `HURRIED_COUNTDOWN` 30) with its staged cues (`CUE_CLEANUP`, `CUE_ANNOUNCE`, `CUE_PREROUND`, `CUE_BEGIN`, the spoken count) | Sandcastle root glue: the "begin game" sequence, calling `round_manager.StartMatch` at its end and `round_manager.Think` inactive while halted (inferred: no Sandcastle verb halts the round today) | part of Sandcastle's gameplay switch | The cues are round-flow steps (clean up, pre-round, begin) on `round_manager`'s verbs. **Contestable**: keeping the transition in Wetsands as root glue (`sv_gameplay_transition.lua`) costs nothing upstream, but leaves Sandcastle's switch an instant one and Wetsands reaching past it |
| Request sources and the AI war's say (`SOURCE_AI_WAR`, `GameplayBotsReady`, `RoundPlayersReady`, the hurried countdown once bots spawn) | Wetsands root glue | `sh_gameplay.lua` (exists, 122 lines) | The AI war is Wetsands'. The hooks it answers stay hooks on Sandcastle's sequence |
| Waiting for players by count (`mp_waitingforplayers`, `PLAYERS_NEEDED`, `ws_gamemode_waiting_*`) | Sandcastle service verb plus a game class field | `round_manager.SetWaiting`/`Waiting`; `PLAYERS_NEEDED` on each game class | `round_manager` already has the verb. The count, like TF2's `CheckWaitingForPlayers` in tournament play, belongs to the game: Sandcastle's time-based wait and Wetsands' count-based wait are two policies of one wait |
| Ready-up rules (`ready.lua`: `Kind`, `Met`, `Enabled`, `MayToggle`), `player_ready_toggle`, F4 | Sandcastle: MvM's kind in `game_mvm`, the team kind in `round_manager`'s wait | `game_mvm`; `round_manager` | TF2's (`CTFGameRules::IsTeamReady`, `IsPlayerReady`). Decision 2 sends TF2 rules upstream. **Contestable**: the team kind as a `round_manager` verb puts tournament play in the service. The alternative, a `game_tournament` class, costs a game that is active beside the map's own game |
| The tournament panel (`cl.lua`, `tournament.lua`) and `gameplay.lua`'s description | Wetsands root glue plus the `round_text` library (shared with rounds' HUD; see rounds.md) | `cl_round_hud.lua`, `round_text` | Presentation stays in Wetsands. The panel already reads only globals and `includes.rounds.text` |
| `system.gamemode` (360) | fold into the pieces above, then delete | — | Its states are the switch, the transition and the wait, which go to the three homes above. A games.* model is folded into its owner (decision 6) |

No new global. The switch is a Sandcastle convar and `GM:IsGameplay`, and the wait is
`round_manager`'s.

## Blockers and risks

1. **`sandcastle_gameplay` stays forced off** until the SDK plan settles its open question. Until
   then nothing of the switch can move upstream, and `WS.Active ()` cannot become
   `GAMEMODE:IsGameplay ()`.
2. **Halt has no Sandcastle verb.** `WS.Rules:Halt`/`CleanUp`/`BeginGame` drive the rounds
   controller (`includes/rounds/sv_gamerules.lua`). `round_manager` would need a halted state (rounds
   not run, doors open: the `world` feature's `OpenDoors`), or else Sandbox mode means
   `sandcastle_gameplay 0`, which today also takes teams away (inferred from `IsGameplay`'s use; not
   traced).
3. **Its fate is tied to rounds.** The feature moves with slice 3: it calls `StartAtLoad` from rounds
   and reads rounds' `Mode ().PLAYERS_NEEDED`, `RoundLimits` and `EnsureRules`.
4. **The wait's two policies** (time in Sandcastle, count in Wetsands) must become one verb with a
   policy, or MvM and tournament maps wait differently on each gamemode.
5. **Client facts.** `ws_gamemode_*` and `ws_ready_team_*` are Global2 today. A Sandcastle home must
   publish them too.
