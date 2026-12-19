# navgenplus-obstacle-api

**Question:** does GMod's Lua give NavGen+'s obstacles what phase 1 assumes
(docs/navgenplus-obstacles-plan.md §3): a nav area blocked and unblocked from
Lua, a block that outlasts the engine's own re-check, and a settled prop's
collision convexes and sleep?

| Script | Runs |
|---|---|
| `probe.lua` | On a map with a nav mesh: which `CNavArea` and `PhysObj` methods exist, an area blocked from Lua, a crate dropped on another area; its state kept in `NAVGENPLUS_PROBE` |
| `probe_after.lua` | Some seconds later: whether the block held, the crate's sleep, mass and convexes; takes both back |
| `probe_cleanup.lua` | A block and a crate through `game.CleanUpMap ()`: the block right after and 5 s on, whether `EntityRemoved` ran; its answer in `NAVGENPLUS_CLEANUP` |
| `probe_mvm.lua` | One run, a timeline of about 175 s: Lua blocks on areas with and without a `func_nav_blocker` over them through time, a wave, a cleanup and a round restart; a blocker's inputs against ours; a blocker bound to one team; an engine block cleared from Lua; Wetsands' door refresh; crates on a blocker's and a `func_nav_prefer`'s areas. Readings in `NAVGENPLUS_MVM.log` |
| `probe_trace.lua` | Run twice (a crate dropped, then sampled once asleep): whether the walker's standing trace, `smooth.lua`'s, meets a settled prop |
| `probe_blocker_route.lua` | Whether the engine's own search routes into a blocker's areas: from beside each blocker to its largest area, a bare NextBot's default `Path:Compute`, the blocker as found, after `BlockNav`, after `UnblockNav`, with a Lua block on the goal (the control) and the blocker back on; computed a second after the bots spawn, its answer in `NAVGENPLUS_BLOCKER_ROUTE` |

Run: `dt gmod/lua -f probe.lua`, wait (`lua_wait` on `NAVGENPLUS_PROBE.ready`), then
`dt gmod/lua -f probe_after.lua`. Each returns JSON. `dt gmod/lua -f probe_cleanup.lua`, then
`lua_wait` on `NAVGENPLUS_CLEANUP.ready` and return `util.TableToJSON (NAVGENPLUS_CLEANUP)`.

Results: `results/` (ignored by git). Status: answered (2026-12-05; nav blockers 2026-12-06), GMod's Linux x64 server
in Docker, `gm_construct` (2031 areas), Wetsands:

- `CNavArea:MarkAsBlocked ()` with no argument blocks an area (`IsBlocked ()` and
  `IsBlocked (-2)` both true); held 65 s through the engine's own re-checks, on an empty
  server; `MarkAsUnblocked ()` clears it.
- `SplitEdit`, `MergeEdit` and `MarkObstacleToAvoid` are not on `CNavArea` in Lua: phase 2
  needs the binary for them, as planned.
- `PhysObj:GetMeshConvexes ()` gives each convex as a triangle soup of `{ pos }`s in the
  object's local space: a `wood_crate001a` is 1 convex, 36 points (12 triangles), its corners
  at about ±20. Points repeat; a silhouette dedupes them or takes them as they are.
- The crate dropped 48 above the floor was asleep within 2 s (`IsAsleep`), mass 30, motion on.
- The first crate spawned right after the map came up was gone 8 s later, likely swept by the
  round's cleanup; one spawned after stayed. Phase 1's registry must hear a prop removed.
- `game.CleanUpMap ()` (what a Wetsands round's start runs, `rounds/sv_effects.lua:177`) leaves a
  Lua block standing: still blocked right after and 5 s on, twice over. A prop it sweeps runs
  `EntityRemoved` at once (its `IsValid` still true until the frame ends). So a block is
  cleared only by whoever set it, on `EntityRemoved`, or it outlives the round.
- The engine's flag has other writers already: Wetsands' `includes/npc_manager/sv_blockers.lua:200`
  runs `MarkAsUnblocked ()` on every area under a `func_door` each refresh, and the map's
  `func_nav_blocker`s set it. A block NavGen+ set there would be wiped within a refresh.
- The walker's standing trace (`smooth.lua`'s `Standable`: the host's solid mask, 33701899, no
  filter) meets a settled `wood_crate001a` (2026-12-06): over its centre the floor trace lands
  on its top, 40.3 above the floor; 24 out from its centre the body trace hits it; 40 and past,
  free. The crate's half-width (20) and the walker's (16) make 36: the trace gives the
  silhouette's inflation itself. A traced raster takes a floor off the area's plane by more
  than a step as covered.

### Nav blockers (2026-12-06, `probe_mvm.lua`)

Asked for MvM maps. **No MvM map TF2 ships has a `func_nav_blocker`**: the entity lumps of all
seven on the server (bigrock, coaltown, decoy, ghost_town, mannhattan, mannworks, rottenburg)
hold none; they use `func_nav_avoid` (12 to 43), `func_nav_prefer` (1 to 21) and, on mannhattan,
12 `func_nav_prerequisite`. Of all 240 maps on the server (LZMA lumps decompressed), two have one:
`koth_sawmill_event` (2) and `pl_patagonia` (1), each `teamToBlock -1`, `StartDisabled 0`, no
name, so no map logic fires them. Run on `mvm_decoy` (866 areas; for the wave) and on
`koth_sawmill_event` (2305 areas, 36 and 44 areas under its blockers; for the blockers).

Readings (B: blocked to any team, r/b: to team 2/3, i: blocked with nav blockers ignored):

| Area | Event | decoy | sawmill |
|---|---|---|---|
| A, no blocker over it, ours | 0, 5, 30, 65 s | Brbi | Brbi |
| A | the round's start (its cleanup, 14 s) | none ran | Brbi |
| A | wave started, ended (`wave_start_relay`, `wave_finished_relay`) | Brbi | no wave (not MvM) |
| A | `game.CleanUpMap ()`, at once and 5 s on | Brbi | Brbi |
| A | `RestartRound ()` (no players: no cleanup ran, the round's state unchanged), +5, +15 s | Brbi | Brbi |
| B, under a blocker, ours | 0, 5 s | | Brbi |
| B | the round's start (its cleanup, 14 s) | | ---- |
| C, under a blocker, ours | then the blocker's `BlockNav` | | ---- |
| C, ours | then `UnblockNav`, `Disable` or `Enable` | | Brbi |
| C, nothing of ours | `BlockNav` alone | | ---- (attribute 0x80000000 set) |
| C | the blocker bound to RED (`teamToBlock 2`), `BlockNav` | | ---- |
| C, ours (set at 70 s, left) | `game.CleanUpMap ()` | | ---- (first run) |
| G, the engine's own block (a `func_respawnroomvisualizer` over it) | cleared from Lua, at once and 5 s on | ---- | ---- |
| G | `game.CleanUpMap ()`, at once / 5 s on | ---- / Brbi | ---- / Brbi |
| D, under a `func_door`, ours | Wetsands' `RefreshBlockers` (the npc feature loaded) | no area under its doors | ---- |
| E, under a blocker, a settled crate | 40 s on | | ---- , attributes 0, mass 30, 1 convex, asleep |
| F, under a `func_nav_prefer`, a settled crate | 80 s on | ----, attributes 0, mass 30, 1 convex, asleep | |

At load: 9 areas blocked on decoy, 8 on sawmill, every one with nav blockers ignored too (the
engine's own: 5 of decoy's under `func_respawnroomvisualizer`s); none under a blocker.

What it says:

- **On GMod, a `func_nav_blocker` blocks nothing to `IsBlocked` and clears what is there.** Its `BlockNav`
  sets `NAV_MESH_NAV_BLOCKER` on its areas and leaves `IsBlocked` false for every team, any or
  one, whatever its team; a block already set, ours included, is gone after it. It fires
  `BlockNav` as it spawns, so every cleanup (the round's start, `game.CleanUpMap`) clears every
  block under every blocker. Why is not known.
- **The engine blocks its own again after a cleanup**: an area under a solid brush entity,
  cleared from Lua, stays clear until the entity is made anew (5 s after `CleanUpMap`).
- **Ours stands everywhere else**: through 170 s, a wave, cleanups and a round restart.
- **Wetsands' door refresh clears ours under a door**, as the code says.
- A settled crate blocks no area to the engine, on a blocker's area or a hint's.

### Nav blockers, by route (2026-12-06, `probe_blocker_route.lua`)

The table above reads `IsBlocked` from Lua. Asked since: whether the engine's own search treats
a blocker's areas as blocked. A bare `base_nextbot` stood beside each blocker (on an area under
none), a default `Path ("Follow"):Compute` to the blocker's largest area, the route's last area
read. Run on `koth_sawmill_event` (both blockers) and `pl_patagonia` (its one; 10,704 areas):

| Blocker | Start → goal | as found | `BlockNav` | `UnblockNav` | Lua block on goal | `BlockNav` again |
|---|---|---|---|---|---|---|
| sawmill 1 (36 areas) | 6411 → 5 | reaches (7) | reaches (7) | reaches (7) | stops at 10 (8) | reaches (7) |
| sawmill 2 (44 areas) | 1366 → 4 | reaches (12) | reaches (12) | reaches (12) | stops at 6311 (4) | reaches (12) |
| patagonia (4 areas) | 23354 → 18545 | reaches (7) | reaches (7) | reaches (7) | stops at 18878 (21) | reaches (7) |

(segments in brackets.) With the blocker on, the goal carries `NAV_MESH_NAV_BLOCKER`, reads
unblocked, and the route goes in by the same segments as with it off; the control, a Lua
`MarkAsBlocked` on the goal, is refused (the route ends short). **So a `func_nav_blocker` blocks
no route on GMod, the engine's own search included**, not only `IsBlocked` read from Lua.

Not explained: as found, both maps' goal areas lacked the attribute (a blocker `StartDisabled 0`
fires `BlockNav` as it spawns, and a fresh `game.CleanUpMap` on sawmill set it on both goals,
read a second on). Something between the round's start and the probe cleared it; not asked.
The bot needs a tick before it has a nav area: computed at once, every route fails.

