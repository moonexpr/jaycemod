# world

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`, nextsoldier `b8b022b`). Paths under
`gamemode/` are `addons/sandcastle/gamemodes/wetsands/gamemode/`; Sandcastle's under
`addons/sandcastle/gamemodes/sandcastle/`. No `main`-era draft existed.

**What it is:** the map's doors as the round needs them. It opens doors by kind (`SPAWN`: a team's
way out of its spawn; `ROUND`: one a round opens later, an arena's point unlocking; `SETUP` gates are
left to the timers' own `OnSetupFinished`), first by firing the map's own connections that open them
(`tf_logic_arena`'s `OnArenaRoundStart`, `OnCapEnabled`), then by hand the spawn doors guarded by a
team's trigger (`func_door*` overlapped by a `trigger_multiple` whose filter is a
`filter_activator_tfteam`), holding those triggers off and the doors open (told again every 2 s)
until `CloseDoors` shuts them and puts the triggers back as the map has since left them
(`includes/world/sv.lua:1-8,80-120`; `doors.lua:1-18`). The name is wider than the content: "the
map's own state ... For now, its doors" (`sv.lua:1-2`).

**Size:** 265 lines in 2 files, server only.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` (the controller: finding guarded doors and openers, firing, holding, hooks) | 154 |
| pure module | `doors.lua` (`KIND`, `HALTED`, `OpenerClasses`, `Plan`, `Hold` and its `MapInput`/`ToEnable`) | 111 |

## State it holds

`held` (door → true, the doors held open), `heldTriggers` (trigger → true), `triggerHold` (a
`Doors.Hold`: which triggers come back on), `switchingTriggers` (our own Enable/Disable under way),
`nextHold` (`sv.lua:18-25`). Cleared at `PreCleanupMap` and by `CloseDoors`.

## Wiring

- Loaded on first call (`WS.Feature ("world")`) by the rounds controller.
- Hooks (`sv.lua:132-151`): `Think ws_world_doors` (re-open held doors), `PreCleanupMap` (forget),
  `PostCleanupMap` (in Sandbox mode, `WS.GameplayStopped ()`: re-cache map I/O and open the halted
  kinds), `AcceptInput` (the map's own Enable/Disable of a held trigger, recorded in the hold).
- No events, no client part.

## Inbound: who uses it

Only the rounds feature (searched across the gamemode, the linked addons, the workbench, tests):
- `includes/rounds/sv_effects.lua:259`: `CloseDoors` on the `state` effect entering `PREROUND`.
- `sv_effects.lua:366` (the round win effect, a team won), `:382` (`sudden_death`), `:418` (the
  match's end): `OpenDoors (now, { KIND.SPAWN })`, "so its side can hunt the humiliated losers down".
- `includes/rounds/sv.lua:489` (map setup while halted) and `sv_gamerules.lua:156` (`Halt`):
  `OpenDoors (now, HALTED)`.
- `rounds/sv.lua:33`, `sv_effects.lua:14`: `includes.world.doors`' `HALTED` and `KIND`.
- No entity calls it.

## Outbound: what it uses

- `WS.MapIO` (`world.io` over `sv_world.lua`'s port: `Each`, `FindByName`, `Recache`) and
  `WS.KeyValues (ent).outputs` (`sv_world.lua:149`, the map's recorded output connections).
- `WS.GameplayStopped ()` (`sh_core.lua:281`).
- `nextbot2.world.doors.Opens` (`doors.lua:20,77`): whether an output names a door (Source's `*`
  wildcard). A NextBot2 module, so **this game rule reads the NextSoldier addon**.
- foundation: `core.enum`, `math.box.Overlaps`.

## Client side

None.

## Tests

- `features_world_doors_test.lua` (the model: kinds, plan, trigger hold),
  `features_world_controller_test.lua` (the controller over a fake world: a cleanup in Sandbox mode
  opens them again), `rounds_controller_load_test.lua:125-132` (map setup while halted opens SPAWN
  and ROUND, not SETUP). Group `rounds` (`tests/suites.lua:85,93`).

## Sandcastle counterpart

None for doors. Sandcastle's round (`includes/modules/round_manager.lua`, 511 lines; `rounds.lua`)
opens no door on a win, a sudden death or a halt. What it has near it: `filter_activator_tfteam`
(lets the winners through in the bonus round, the plan's check W11), `func_respawnroomvisualizer`,
`func_respawnroom`, `trigger_timer_door` (MvM's gate, its own door). It has no recorder of a map's
output connections (`GM:EntityKeyValue`, `shared.lua:262`, keeps only the physgun and tools keys),
which `Plan` needs, and no `tf_logic_arena`.

The SDK ports plan (`docs/wetsands-sdk-ports-plan.md`) audits each rounds effect against Sandcastle
(lines 85-125) and lists `doors_lock`/`doors_unlock` (`tf_logic_competitive`'s outputs) but **not
this**: the win's, sudden death's and match end's door opening, the halted opening and the
pre-round close are in no row. A gap in the plan, to be added before its slices 3-6.

## Proposed destination

The doors move with the rounds (operator: rounds move with the SDK ports plan's slices 3-6).

1. **Door rules** (`doors.lua` 111 and `sv.lua` 154, about 250 lines once merged) → **Sandcastle
   plain library** `map_doors` (`includes/map_doors.lua`, returned table, taken with
   `GAMEMODE:Include ("map_doors")`; name contestable), driven by `round_manager`'s own hooks
   (`includes/modules/round_manager.lua:215-468`): `RoundBonus` (a winner), `MatchEnd` and the
   tiebreaker's start open `SPAWN`; a `Halt` (Sandbox mode) and its `PostCleanupMap` open `SPAWN`
   and `ROUND`; `OnRoundStateChanged` into the next round's preparation closes (Sandcastle runs no
   `RoundPrepare` hook; which state that is was not traced). Verbs: `Open (kinds)`,
   `Close ()`, `KIND`, `HALTED`. Readers: `round_manager` (or `rounds.lua`) alone, so not a global.
   Reason: it is TF2's own map behaviour (`CTeamplayRoundBasedRules` opening spawn doors for the
   humiliation), on Sandcastle's entities (`filter_activator_tfteam`), and any TF2 map played on
   Sandcastle wants it. It needs, brought with it or written there:
   - a map output recorder (Wetsands' `WS.KeyValues`/`world.io`) in Sandcastle, or the opener's
     outputs read another way; `tf_logic_arena`'s outputs only matter once arena moves;
   - `Opens`' 15 lines copied from `nextbot2.world.doors` (Sandcastle cannot read NextBot2).
   - Contestable: **game class** code of `game_teamplay` (the base of TF2's games), since only the
     team games open spawn doors; cost: Sandbox-mode opening (no game in play) has no game to run it.
   - Contestable: **Wetsands rounds listener** (keep it Wetsands', on Sandcastle's round hooks, as
     the plan's step 2 keeps `doors_lock`); cost: the behaviour is TF2's, not Wetsands', and
     Sandcastle's TF2 maps would keep their spawn doors shut through the humiliation.
2. **The feature** (`includes/world/`, the `WS.Feature ("world")` calls) → **delete** once 1 holds.

## Blockers and risks

- **Rounds first.** Its only caller is the rounds controller; it cannot move before the SDK ports
  plan's slices 3-6 move the round, and the plan does not list it yet.
- **Sandcastle has no map output recorder** (`WS.KeyValues`, `world.io`): `Plan` reads every opener's
  outputs. The recorder is the bigger piece to bring up.
- **Reads `nextbot2.world.doors`**, which Sandcastle may not (`ws_sandcastle_stands_alone_test`).
- The hold reacts to the map's own trigger switching in the bonus time (`pl_goldrush`'s stage
  handover, `doors.lua:14-18`); its tests are the only guard and must move with it.
- `WS.GameplayStopped ()` becomes Sandcastle's own halted state (`round_manager`'s `HALT`).
