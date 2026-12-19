# hostage

**What it is:** CS:S hostage rescue (`cs_` maps) on Wetsands' round, in TF2 colours. RED guards the hostages; BLU leads them to `func_hostage_rescue`. The round is fought as arena's is, with nobody respawning.

Each hostage is an `npc_civilian`, a kind of the AI war's soldier, spawned by a `hostage_entity`. The feature also:
- follows and leads the hostages;
- arms the first hostage with a pistol, which the round makes BLU's;
- speaks the announcer's and the hostages' lines;
- curates hotfixes to the stock CS:S maps' nav meshes;
- draws a HUD;
- hands the AI war a snapshot.

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`).

**Size:** 1,364 lines in 15 files, plus the entities: `hostage_entity` 66, `cs_logic_hostage` 58, `func_hostage_rescue` 13, `npc_civilian` 180, `cs_gamerules` 44.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 513 |
| cl | `cl.lua` | 88 |
| sh | none | 0 |
| pure modules | `announcer` 75, `groups` 108, `hotfixes` 78, `hud` 48, `model` 141, `models` 22, `pistol` 83, `round` 45, `rules` 29, `voice` 70, `zone` 56 | 755 |
| resources.lua | `resources.lua` | 8 |

The pure modules, one line each:

| Module | What it holds | Its readers outside sv |
|---|---|---|
| `announcer` | the announcer's lines | none |
| `groups` | hostage groups for the war | only `aiwar/scenario/hostage.lua` |
| `hotfixes` | per-map nav link cuts and area removals | none |
| `hud` | the HUD's layout | `cl.lua` |
| `model` | the rescue round | none |
| `models` | civilian model picks | `npc_civilian.lua:55` |
| `pistol` | the armed hostage | none |
| `round` | the Mode | none |
| `rules` | the rescue rules | only `cs_gamerules.lua:14` |
| `voice` | the hostages' voice lines | none |
| `zone` | the rescue zone | none |

The top-level locals in `sv.lua` number 31, far under LuaJIT's limit.

## State it holds

The controller holds, for the map and renewed each round (`PHASE_ARENA_START`):
- the rescue model (each hostage's id, leader, rescued and killed);
- the observers (`hostage_entity`s) and their bodies;
- the armed hostage;
- the rescue zone;
- the voice cooldowns;
- whether hotfixes were applied, which is kept per map.

## Wiring

Convar: `mp_hostage_roundtime` (`:57`).

Hooks:

| Hook | Line | What it does |
|---|---|---|
| `InitPostEntity` | `:145` | applies the hotfixes |
| `AIWarFighters` | `:246` | the armed hostage fights for BLU |
| `PlayerCanPickupWeapon` | `:255` | keeps the hostage's pistol |
| `Think` | `:502` | runs the controller each tick |

Rounds: `SetMode (Round.Mode)` (`:90`), and a listener on `AddRoundListener (PHASE_ARENA_START, LISTEN_LOGIC)` (`:511`).

Globals: `ws_hostage` and `ws_round_arena` (`:91`, `:500`), and the `ws_hostage_*` HUD values (`Publish`, `:402`).

The AI war's field reads its `Snapshot` (`:349`).

## Inbound: who uses it

Entities:
- `hostage_entity`, `cs_logic_hostage` and `func_hostage_rescue` each load it with `WS.Feature ("hostage")`. The controller finds the entities by class.
- `npc_civilian.lua:55` requires `includes.hostage.models`.
- `cs_gamerules.lua:14` requires `includes.hostage.rules`.

Features:
- `battle_brawlers/sv_field.lua:184`: `Snapshot`.
- `battle_brawlers/scenario/hostage.lua`: `includes.hostage.groups`.
- `battle_brawlers/sv_fighters.lua:56`: reached through the `AIWarFighters` hook.

Models: `includes/gameplay/rounds.lua:45-47` names the hostage win reasons.

Tooling:
- the probes `sandcastle_dev/probes/stuck_census.lua` and `stuck_report.lua`;
- `.workbench/experiments/hostage-survey/hostage_status.lua`.

## Outbound: what it uses

- `games.gameplay.rounds.state`.
- The rounds controller.
- The AI war: its fighters hook. `npc_civilian` is a soldier body.
- GMod's `navmesh`, for the hotfixes.
- `WS.BroadcastSoundscape`.
- `includes.factions`, through `npc_civilian`.

## Client side

`cl.lua` and `hud.lua` draw how many hostages there are, how many are rescued and how many are dead, plus the round's state, from `ws_hostage_*`.

## Tests

- Twelve `features_hostage_*` tests: announcer, groups, hotfixes, hud, logic, model, models, pistol, round, rules, voice, zone.
- `aiwar_hostage_test`.
- The mode also appears in `features_aiwar_scenario_test` and `rounds_wetsands_games_test`.

## Sandcastle counterpart

None: Sandcastle has no CS:S game and no CS:S entity. `game_elimination` and `RespawnWaves = false` are the nearest, as for defuse.

## Proposed destination

*Corrected after the census:* the CS:S modes go up to Sandcastle (`docs/wetsands-features-retirement-plan.md`, decisions 2 and 3), so read each "Wetsands" home below as Sandcastle's, except what is the AI war's. Nothing of this is global.

1. **Wetsands game class `game_hostage`** (`gamerules/game_hostage.lua`, about 300 lines), on base `game_elimination`. It folds together:
   - `round.lua`, `model.lua`, `zone.lua` and `pistol.lua`;
   - `sv.lua`'s round logic;
   - `Applies` while a `hostage_entity` registers as a controller.

   Reason: these are the rules of one game.
2. **Entity code:**
   - `rules.lua` (29 lines) moves into `cs_gamerules`, its only reader;
   - `models.lua` (22 lines) moves into `npc_civilian`, its only reader;
   - `hostage_entity`, `cs_logic_hostage` and `func_hostage_rescue` stay.
3. **The AI war's own code:**
   - `groups.lua` (108 lines) moves to `battle_brawlers/scenario/`, since it is read only by the war's hostage scenario;
   - the `AIWarFighters` answer moves with it.
4. **Hotfixes** (`hotfixes.lua`, 78 lines, plus `ApplyHotfixes`). *Contestable.*
   - My proposal: Wetsands root glue, `sv_nav_hotfixes.lua`, beside `sv_nav.lua`. The data is per map and not about hostages.
   - Alternative: NavGen+'s repairs, which would need a way to take per-map curated data, a feature NavGen+ lacks.
   - Alternative: keep it inside `game_hostage`, which ties a map's mesh fix to one game.
5. **Presentation:** Wetsands root glue. `announcer.lua` and `voice.lua` (145 lines) go into `game_hostage` as its lines. `cl.lua` and `hud.lua` join defuse's in one CS:S HUD file (`cl_cstrike_hud.lua`; see defuse).
6. **Delete:** the controller, `ws_round_arena` and `ws_hostage`, whose readers replace them with the active game.

## Blockers and risks

- **Top blocker: Wetsands' round.** As for defuse: the mode plays the round as arena's (`PHASE_ARENA_START`, stalemate as the round, the timer's win), which Sandcastle's `round_manager` does not. It needs slice 3 to grow those, or a decision to keep CS:S on Wetsands' round.
- **The hostages are AI-war soldiers** (`npc_civilian`). The mode cannot run without NextSoldier and the war's fighter hook, so `game_hostage` stays Wetsands', and is right to.
- The hotfixes run on `InitPostEntity` on every CS:S map that loads the feature. If they move out of the game, they must still run before the nav mesh is first used.
- `sv.lua` (513 lines) mixes rules, voice and observing bodies. Folding it into one game class needs splitting into parts to stay readable. LuaJIT's limits are not at risk (31 top-level locals).
