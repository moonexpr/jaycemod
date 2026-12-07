# navgenplus-obstacle-gate

**Question:** does the engine's borrowed search (`Path:Compute`, `NavAreaBuildPath`: one parent
an area), under phase 1's rule and check, get enough routes wrong across props NavGen+ judges
to need phase 2's remedy, and which remedy? (`docs/navgenplus-obstacles-plan.md` §3, "Measured,
the gate to phase 2".)

**Answer: no.** 1 pair wrong of 1199 counted in the plan's draw (0.08 %, against the gate's
"more than 2 % and at least 5"), and 0 of 598 in a stratum drawn where the engine's one parent
an area is put to the test. Phase 2 is shelved. Status: answered.

| Script | Does |
|---|---|
| `bench.lua` | One run on the live server: drops props by a seeded draw, waits for NavGen+'s judgements, draws the pairs, routes each four ways, counts; writes `data/navgenplus_gate/<map>_<seed>.json` |
| `summary.lua` | The last run's counts and its counted wrong pairs (`dt gmod/lua -f summary.lua`) |
| `aggregate.py` | Every run in `results/` as one table |
| `naming.lua` | Whether every move into an area (a side or a ladder, either way) crosses a key its judgement names; and the ladder index's time (`dt gmod/lua -f naming.lua`) |

## How to run

On the dev server (the Linux one: no NextBot2 binary, so the engine's cost is the Lua twin,
`PricedInLua`), a fresh map for each run, since the props a run drops stay:

    change_map MAP (after "mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0"), wait ~25 s (the round's cleanup)
    lua_run: NAVGENPLUS_GATE_ARGS = { seed = 1, props = 40, pairs = 200, cutPairs = 100, unblock = true }
    dt gmod/lua -f bench.lua          -- "started"; ~40 s, NAVGENPLUS_GATE.status leaves "running"
    dt gmod/lua -f summary.lua
    docker cp sandcastle-srcds:/srv/root/garrysmod/data/navgenplus_gate/. results/
    python3 -I aggregate.py

A run repeats: gm_construct seed 1, run twice, gave the same draws, judgements, cuts and counts.

## What a run does

1. `unblock`: every area the map blocks is unblocked (cp_dustbowl's setup gates block the
   stage behind them; the engine's cost honours a block and navsearch's snapshot reads none, so
   without it 115 of dustbowl's 199 pairs were refused in the control run and told nothing).
2. `props` physics props, `wood_crate001a`, `furniturecouch001a` or `trashdumpster01a`, along or
   across a drawn area (a little askew), on the largest connected piece's narrow areas (flat,
   dry, the short side 40 to 128, the long at least 60, two sides or more); waited until asleep,
   then three of NavGen+'s polls.
3. Each judged area's silhouette raster against a traced one (§5.1): the walker's hull at each
   cell, on the floor's plane, against physics props only (the world's walls are the mesh's own
   edges, which the silhouette does not model; traced with them, two thirds of ctf_2fort's
   pairs read as a disagreement). A pair touching a disagreeing area is left out.
4. **The gate's draw** (the plan's): pairs from the piece, kept where navsearch's control route
   (no parts) touches a judged area. **The cut stratum**, apart from the gate: pairs starting
   beside a cut area (one the props part, empty, or close a link of), kept where the control
   route crosses one.
5. Each pair routed by navsearch (exact: an area a state per component) and by the engine
   (`Path:Compute` under `PricedInLua` with `Checked`, a `base_nextbot` probe stood in the
   start's area), with the parts and without.
6. **Wrong**: with parts, the engine refuses what navsearch routes or its route is over 1.25
   times as long (both measured over the areas' centres), and the pair is not so already in
   the control run.

## Results (seeds 1 and 2, 40 props, 200 + 100 pairs a run)

| Map | Seed | Props | Judged | Cut | Disagree | Gate wrong / counted | Cut wrong / counted | Control wrong | Rechecked | navsearch ms | engine ms |
|---|---|---|---|---|---|---|---|---|---|---|---|
| cp_dustbowl | 1 | 40 | 107 | 50 | 1 | 0 / 199 | 0 / 98 | 0 | 0 | 8.6 | 7.4 |
| cp_dustbowl | 2 | 40 | 108 | 59 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 9.9 | 4.0 |
| ctf_2fort | 1 | 40 | 89 | 36 | 0 | 1 / 200 | 0 / 100 | 0 | 0 | 6.4 | 2.8 |
| ctf_2fort | 2 | 40 | 100 | 52 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 3.3 | 1.5 |
| gm_construct | 1 | 40 | 83 | 35 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 3.6 | 1.8 |
| gm_construct | 2 | 40 | 76 | 33 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 3.1 | 1.6 |
| **all** | | | | | | **1 / 1199** (0.08 %) | **0 / 598** (0.00 %) | | | | |

**What computed each route**, on GMod's 64-bit Linux server in Docker: navsearch is
foundation's Lua twin (`wetsands.navsearch`, no binary); the engine is GMod's own C++
`Path:Compute` (`NavAreaBuildPath`), calling NextBot2's cost in Lua (`PricedInLua`, which the
base takes where `nextbot2.locomotion.path_cost` is nil, as it is without the binary) with the
parts' rule and `Checked`'s recheck of the finished route. No fakes stand in for either. The
win64 binaries (the native cost, `path_cost_bind.rs`; navsearch's native twin) ran no pair:
they hold the same rule by the same tests (`tests/nextsoldier_path_parts_test.lua`, both
passes), but their routes on these maps are not measured. Neither search priced `avoid_pass`
(the width's factor, `sv_nav_obstacles.lua`): the gate measures the parts' rule alone.

Rechecked: pairs whose finished route the check (`RouteBreak`) found broken and searched again;
none, so no prefer_pass or cheaper entry re-parented a judged area under a route on these maps.
Times are the mean of a search with parts: navsearch's Lua twin, and the engine's C++ search
calling the Lua cost. The win64 natives were not measured (no Windows server here).

**The one wrong pair** (ctf_2fort seed 1, 793 to 1175, the engine's route 1.41 times
navsearch's) is the incompleteness the gate is for: area 3298 has two components, entered by
component 1 from 3296 (the cheap way) and by component 2 from 3939; the way on to 1118 is
component 2's. The engine parents 3298 from 3296, cannot leave it toward 1118, and the dearer
parent 3939 never takes over; it goes round.

## Three bugs in step 4's rule, found here and fixed (moonexpr/nextsoldier 4f6d813)

The first runs counted pairs wrong that were not the incompleteness but the rule disagreeing
with navsearch's own definitions. Each was fixed in both twins with a test seen failing first
(`tests/nextsoldier_path_parts_test.lua`); the table above is after the fixes.

- **An ANY start was sealed in.** A bot on an area a prop wholly covers starts on no component
  (ANY); navsearch lets it leave by any link, the engine's rule only by a link with a component,
  so it left by none. gm_construct seed 1's cut stratum: 7 wrong of 71 before.
- **The trivial path raised.** Sealed in, `Path::Compute` reached nothing past the start and
  built its trivial path, a straight line to the goal's area crossed `NUM_TRAVERSE_TYPES`;
  `RouteBreak` took that for a link and raised (the bench stopped; a soldier's compute would
  have too). It is now a break that stands, and the path is invalidated: the parts cannot vouch
  for a line through the props.
- **A covered entry claimed an area.** The rule refused leaving a judged area by another
  component, but not entering one by a covered link. The cheap covered entry became the area's
  parent and left it no way on; the dearer entry by its free floor never re-parented it (ctf_2fort
  364, entered from 604 under a crate). ctf_2fort seed 1's cut stratum: 2 wrong of 100 before.

That is the strongest objection to this result: the bench found bugs, they were fixed, and then
it was run again until it read clean. Each fix brought the engine's rule to what navsearch, the
reference, already did, and none was tuned to the bench's pairs; but the counts before the
fixes are stated above so the reader can weigh it.

## Departures from the plan, and what was not measured

- **Maps:** gm_construct, ctf_2fort and cp_dustbowl, not `dev_nb2_lake` (not compiled on this
  server). Props by a seeded draw on narrow areas, not placed across corridors and doorways by
  a saved scenario: the draw repeats, and the cut stratum stands in for "props across a
  passage".
- **Density:** 40 props a map, 76 to 108 areas judged, 33 to 59 cut. A map strewn far more
  thickly (a fight's debris, barricades) is not measured; the incompleteness needs an area of two
  components a route must cross by its dearer side, which grows with density.
- **Not measured:** the stuck recoveries of bots walking the engine's routes (§3, "counted
  apart"), which tune `OBSTACLE_STEP` and the mass floor; the win64 natives' times; the
  engine's search on Windows.
- **`avoid_pass`:** how much the width's factor moves routes, in either search, is not
  measured (both ran without it).
- **Naming** (after the gate, `naming.lua`): a key a judgement does not name reads as covered,
  so every move into every area was checked to cross a named key. gm_construct's ladder is
  listed by its foot only; its climb up went unnamed until the ladders were indexed by both
  ends. After: 0 unnamed of 12355 moves on gm_construct, 4271 on ctf_2fort, 10245 on
  cp_dustbowl. The index, made again in the links' hook (with the map's own judged props
  judged again): 15, 6 and 17 ms; kept, it costs nothing. The gate's runs predate the fix. No
  route of theirs, either search, with or without parts, crosses the ladder (2229 to 2269);
  one pair (gm_construct seed 2, 2269 to 99) starts at its head and walks off on the floor,
  the same route all four ways.
- One prop was still awake on ctf_2fort seed 1 when the judgements were read; it is judged by
  NavGen+ only once asleep, so it was not part of that run.
