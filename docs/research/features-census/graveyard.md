# graveyard

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). `G/` is `gamemodes/wetsands/gamemode/`,
`E/` is `gamemodes/wetsands/entities/entities/`, `S/` and `SE/` are Sandcastle's. Unchanged between
`main` and `indev`. No main-era record existed.

**What it is:** `graveyard.nut` played in Lua, the VScript of Halloween's arena map
`arena_lumberyard_event`, which GMod cannot run. An arena round where the dead come back as
ghosts (Halloween ghost mode, a ghost model at 0.3 scale, flying, no collisions, no weapons, no
damage given or taken) who heal their living teammates within 128 units by 10 a second; the last
player alive on a team is announced and crit-boosted (`OFFENSEBUFF`); the round ends when a team
has nobody alive but ghosts, or a stalemate when both do. Random crits are off while the map runs
(`G/includes/graveyard/sv.lua:1-4,32-36`; `model.lua:13-64`).

**Size:** 285 lines in 3 files: sv 198, cl 23, model 64 (pure, 7 top-level locals). No sh or
`resources.lua`.

## State it holds
- `Controller.game` (the model: `setupFinished`, `announced` by team, `decided`), `ghosts`
  (player → true), `lastMen` (team → its last player), `nextHeal` (`sv.lua:23-30`).
- `criticalsBefore`: `tf_weapon_criticals`' value as the feature loaded, restored at `ShutDown`
  (`:33-36`).
- Global2 `ws_graveyard_alive_2` and `_3`: each team's players alive (`:77-78`).

## Wiring
- Loaded by the map: `E/logic_script.lua:7-9` maps `vscripts` `graveyard.nut` to the feature
  `graveyard` (`PORTS`) and forwards `RunScriptCode` to its `Controller:RunScriptCode`
  (`:26,30-31`), which shows `Model.CODE`'s text (the rare-spell notice) to everyone.
- Rounds: `rounds:AddRoundListener (PHASE_SPAWN, LISTEN_LOGIC, ...)` (`:151-156`) starts the
  script over and fires `SetRedTeamRespawnWaveTime 0`, `SetBlueTeamRespawnWaveTime 0` on
  `WS.Rules` (the map's `tf_gamerules`).
- Hooks, all `ws_graveyard`: `ShutDown` (`:36`), `RoundSetupEnd` (`:159`), `PlayerSpawn` (`:166`,
  a tick later), `PlayerDeath` (`:172`), `PlayerDisconnected` (`:178`), `EntityTakeDamage`
  (`:183`), `PlayerCanPickupWeapon` (`:187`), `Think` (`:191`, heals once a second).
- `timer.Simple (0, ...)` for checks and spawns. No net, no events, no convars of its own; it sets
  `tf_weapon_criticals`.
- Client: `WS.HUD:Add ("game.objective.graveyard", WS.HUD_ORDER.OBJECTIVES, ...)` (`cl.lua:17`),
  font `Sandcastle.Graveyard.Counter`.

## Inbound: who uses it
- `E/logic_script.lua`, as the map's script port (`RunScriptCode`). Nothing else.
- Tests (group `features`): `features_graveyard_test.lua` (112 lines, 12 tests, the model),
  `features_graveyard_controller_test.lua` (77, 4: loads `sv.lua` with fakes).

## Outbound: what it uses
- **rounds:** the feature (`SetWinningTeam` with `WINREASON.OPPONENTS_DEAD`, `SetStalemate` with
  `STALEMATE.TIMER`, `AddRoundListener`; `sv.lua:68-71,151`), `gameplay.rounds` constants,
  `RoundSetupEnd`, `WS.GameplayStopped`.
- **Conditions:** `gameplay.players.COND.OFFENSEBUFF`, `HALLOWEEN_GHOST_MODE`;
  `WS.AddCondition`, `WS.RemoveCondition`, `WS.InCondition` (`:62,91,104,138-139`).
- **Wetsands helpers:** `WS.BroadcastText`, `WS.BroadcastSoundscape`, `WS.PlaySoundTo`,
  `WS.EnemyOf`, `WS.TEAM_*`, `WS.Rules:Fire` (the respawn waves), `WS.TeamColor`, `WS.TeamPlay`,
  `WS.HUD`.
- **games.\*:** `gameplay.teams` (`RED`, `BLUE`, `EnemyOf`) in the model.
- GMod: `tf_weapon_criticals`, `team.GetPlayers`, `SetGlobal2Int`.

## Client side
`cl.lua`: each team's count alive, in TF2 Build, at the foot of the screen
(`arenaplayercounter.res`), while teams play.

## Sandcastle counterpart
`game_elimination` (`S/gamerules/game_elimination.lua`, 35 lines, `PRIORITY` 0): the last team
standing wins, from `RoundWinner`, which `round_manager` asks (`S/includes/modules/round_manager.lua:319`);
its `GetRules` turns respawn waves off. The graveyard is that game with ghosts: the dead do
respawn (at once, as ghosts) and do not count as alive. Sandcastle has no `logic_script`, no
conditions, no ghost mode.

## Proposed destination
1. **Model and controller → a Sandcastle game class `game_graveyard`**
   (`S/gamerules/game_graveyard.lua`, deriving from `game_arena` as `arena.md` proposes it, or
   `game_elimination` without it), `Applies` where the
   map's `logic_script` runs `graveyard.nut`, a `PRIORITY` above its base's (`game_arena`'s 4). What it maps:
   - `RoundWinner` from the model's `Check` (living = alive and not a ghost), in place of the
     rounds feature's `SetWinningTeam`/`SetStalemate`; the stalemate as Sandcastle's own.
   - `GetRules`: respawn waves on, at 0 seconds (today's `WS.Rules:Fire` of the wave times).
   - `RoundStart` resets the model; the setup's end (`FinishSetup`) from `round_manager`'s state.
   - Its hooks (`PlayerSpawn`, `PlayerDeath`, `EntityTakeDamage`, `PlayerCanPickupWeapon`,
     `Think`) as the game's methods `game_manager.RunActive` calls, or hooks it adds while
     active.
   - The counter: the class's client panel (`UpdatePanels`), replacing `cl.lua` and `WS.HUD`.
   - `tf_weapon_criticals` off while it applies, as today, restored when it stops.
   - The model's 64 lines stay a pure part of the file; its tests load the file by path.
   About 270 lines, under 30 locals.
   - **Contestable:** a Wetsands game class (`gamerules/game_graveyard.lua` in Wetsands'
     tree), if conditions do not reach Sandcastle. Cost: a TF2 Halloween mode left below the
     line the operator drew for TF2 modes.
2. **`logic_script`'s `PORTS`** names a game, not a feature: the script names the map's game;
   `game_graveyard:Applies` asks for a `logic_script` whose `vscripts` is `graveyard.nut`, and
   `RunScriptCode` reaches the active game (`game_manager.RunActive ("RunScriptCode", code)`).
   `logic_script` moves with it or stays Wetsands' as the arena record decides.
3. **Not a global.**

## Blockers and risks
- **`RoundWinner` is only asked once SDK ports slice 3 lands.** Wetsands' rounds feature runs
  `game_manager`'s `RoundStart`, `RoundPrepare` and `RoundEnd` but never asks `RoundWinner`, so
  under Wetsands today a game class cannot end a round by it. Until then the game would still
  call the rounds feature's `SetWinningTeam`, which Sandcastle may not name.
- **Conditions** (`OFFENSEBUFF`, `HALLOWEEN_GHOST_MODE`) and **the Wetsands helpers** above
  (broadcast text and soundscapes, `PlaySoundTo`, `EnemyOf`) have no Sandcastle counterpart.
- **`WS.Rules:Fire`** of the respawn wave times reaches the map's `tf_gamerules`: a game rule
  (`GetRules`) in Sandcastle, once respawn waves read it.
- **`RoundSetupEnd`** is Wetsands' hook; Sandcastle's setup end is `round_manager`'s state.
- **The arena** (another agent's record, `arena.md`): `arena_lumberyard_event` is an arena map,
  and `arena.md` proposes a Sandcastle `game_arena`. `game_graveyard` then derives from
  `game_arena` rather than `game_elimination`, its ghosts overriding who counts as alive.
- **`tf_weapon_criticals`** is set when the file loads and restored at `ShutDown`; as a class,
  set it where the game starts applying and restore it where it stops, or a map change mid-round
  leaves crits off.
- **Behaviour to check live:** `game_manager.Active ()` gives only the bonus round's game while one
  runs (`S/includes/modules/game_manager.lua:61-65`), so a graveyard game stops healing and
  checking there; today it does not.
