# mvm

**What it is:** Wetsands' stand-in for Mann vs. Machine. It holds:
- an `mvm` round Mode: RED defends, BLU's invaders carry the bomb, one wave a round, and points never win;
- a setup clock that ends by firing the map's `wave_start_relay`;
- spawn-room uber for the defenders;
- the bomb, handed to the invader nearest home.

Wetsands' own `tf_logic_mann_vs_machine`, which shadows Sandcastle's, sets it up. It does not use Sandcastle's populator.
Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`).

**Size:** 208 lines in 2 files, plus the entity (26).

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 134 |
| cl | none | 0 |
| sh | none | 0 |
| pure modules | `model.lua` (below) | 74 |
| resources.lua | none | 0 |

`model.lua` holds:
- the Mode `mvm`, with `PRIORITY` 5, `FLAG_OWNERS_CARRY`, `FLAG_INVADERS` BLU, `FLAG_WAITS_FOR_WAVE`, `MayWinByPoints` false, and `PLAYERS_NEEDED` 6 RED;
- `SETUP_SECONDS` 30, `WAVE_START_OUTPUTS`, `BombCarrier`, `SPAWN_PROTECTION`, `Protected`.

## State it holds

- The controller holds the wave's state (set up or running) and the next think. It lasts for the map, and the wave's state is per round.
- The entity holds nothing beyond `ws_mvm`.

## Wiring

- Convar: `ws_mvm_setup_time`.
- `Think`, every 0.25 s: uber in the defenders' spawn rooms, and the bomb (`flag:Give`) to the invader nearest home.
- Hook `RoundSetupEnd` → `StartWave`, which fires `wave_start_relay`'s outputs.
- Rounds listeners: `PHASE_SPAWN` (the timers' `SetSetupTime`) and `PHASE_ACTIVATE`.
- `SetGlobal2Bool ("ws_mvm")`, set by the entity.
- The entity, `entities/tf_logic_mann_vs_machine/init.lua` (26 lines), sets the Mode, sets `ws_mvm` and loads the feature. It adds no `mvm` controller.

## Inbound: who uses it

- The entity above, through the controller.
- Readers of `ws_mvm`:
  - `features/flag/cl.lua`
  - `features/capture/cl.lua`
  - `features/rounds/cl_limits.lua:85`
  - `features/gamemode/cl.lua:187`
  - `features/gamemode/sv.lua:155`
- Flag's `FlagRules` answer reads the mode's `FLAG_*` fields.
- The AI war's mvm scenario selects by the mode's name.

## Outbound: what it uses

- rounds: `SetMode`, `AddRoundListener`, the timers.
- flag: `Give`, `Flags`.
- `WS.FireOutput`, the conditions (for uber), and the spawn rooms.

## Client side

None of its own. Other features draw their MvM variants from `ws_mvm`: the bomb image and the limits.

## Tests

- Wetsands: `mvm_test` (121), `aiwar_mvm_test` (242).
- Sandcastle's side: `game_mvm_test` (245), `tf_populator_test`, `population_test`, `popfile_test`.

## Sandcastle counterpart

- `game_mvm` (226 lines):
  - `Requires { "mvm" }`;
  - team caps and bot fill;
  - waves through `tf_populator` (`popfile`, `population`, `populator`), each wave firing its own `StartWaveOutput`;
  - bomb delivery → `LoseWave`/`EndRound`, and `WaveDone`;
  - `FlagRules` (`ownersCarry`, `invaders`);
  - bots' `StartCommand`.
- Sandcastle's `tf_logic_mann_vs_machine` (12 lines) adds the `mvm` controller.

| | |
|---|---|
| Only Wetsands does | spawn-room uber; the bomb handed to the nearest invader |
| Only Sandcastle does | real waves from popfiles; team caps and bot fill; losing and winning waves |
| Duplicated | the carrier rules (`FLAG_OWNERS_CARRY`/`FLAG_INVADERS` against `game_mvm`'s `FlagRules`); the wave start output |

A stale comment: `model.lua:142` says "Sandcastle has no population manager". Sandcastle now has one.

## Proposed destination

Upstream, and mostly delete.

1. **Sandcastle game class `game_mvm`** (existing, about +40 lines). It takes:
   - spawn-room uber, as a rule (TF2's own behaviour);
   - the bomb handed to the nearest invader. TF2 gives the bomb to whoever picks it up, so keep this only if the AI war needs it.
2. **Entity code: delete Wetsands' `tf_logic_mann_vs_machine`.** Sandcastle's then adds the `mvm` controller and `game_mvm` applies.
3. **Delete:**
   - `sv.lua`;
   - `model.lua`, the setup stand-in, since the populator runs waves;
   - `ws_mvm`, whose readers ask for `game_manager`'s active game instead.

## Blockers and risks

- **Top blocker: Sandcastle's `game_mvm` never applies under Wetsands today.**
  - Why: `game_default.Applies` requires every kind in `Requires` (`game_default.lua:17-19`), and Wetsands' entity adds no `mvm` controller. Inferred from the code; not run live.
  - Turning it on puts two `FlagRules` answers in play (flag's and `game_mvm`'s).
  - It also sets `game_mvm`'s team caps and bot fill against the AI war's quota.
  - Test on a live MvM map before deleting anything.
- The mode rides Wetsands' round (`PRIORITY`, `MayWinByPoints`, the setup timer), so it waits on slices 3-4.
- Five readers of `ws_mvm` must be repointed.
- The AI war's mvm scenario assumes one wave a round.
