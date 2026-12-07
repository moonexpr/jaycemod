# navgenplus-obstacle-gate

**Question:** does the engine's borrowed search (`Path:Compute`, `NavAreaBuildPath`: one parent
an area), under phase 1's rule and check, get enough routes wrong across props NavGen+ judges
to need phase 2's remedy, and which remedy? (`docs/navgenplus-obstacles-plan.md` §3, "Measured,
the gate to phase 2".)

**Answer: no, for what this measures.** At 40 props a map, 1 pair wrong of 1198 counted in
the plan's draw (0.08 %, against the gate's "more than 2 % and at least 5"), and 0 of 598 in a
stratum drawn where the engine's one parent an area is put to the test. At the densest this
bench places (150 asked, one a narrow area: 131 to 150), 4 of 1192 (0.34 %) and 0 of 599; the
worst run 3 of 200 (cp_dustbowl seed 1, 1.5 %). No run routed through the props (unsound 0).
The gate recommends shelving phase 2; whether it is shelved is John's call. "Departures from
the plan, and what was not measured", below, bounds the answer. Status: answered, pending
that call.

| Script | Does |
|---|---|
| `bench.lua` | One run on the live server: drops props by a seeded draw, waits for NavGen+'s judgements, draws the pairs, routes each four ways, counts; writes `data/navgenplus_gate/<map>_<seed>_<props>.json` |
| `run_seed.sh` | Every map at 40 and 150 props for one seed, a fresh map a run, then the results copied out (`./run_seed.sh SEED [MAP...]`) |
| `summary.lua` | The last run's counts and its counted wrong pairs (`dt gmod/lua -f summary.lua`) |
| `aggregate.py` | Every run in `results/` as one table, and the cells' table of the runs that counted them |
| `naming.lua` | Whether every move into an area (a side or a ladder, either way) crosses a key its judgement names; and the ladder index's time (`dt gmod/lua -f naming.lua`) |

## How to run

On the dev server (the Linux one: no NextBot2 binary, so the engine's cost is the Lua twin,
`PricedInLua`), a fresh map for each run, since the props a run drops stay:

    change_map MAP (after "mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0"), wait ~25 s (the round's cleanup)
    lua_run: NAVGENPLUS_GATE_ARGS = { seed = 1, props = 40, pairs = 200, cutPairs = 100, unblock = true }
    dt gmod/lua -f bench.lua          -- "started"; ~40 s (150 props: ~70 s) until NAVGENPLUS_GATE.status is "done"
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
   pairs read as a disagreement). A pair touching a disagreeing area is left out. The cells are
   counted too: shape, stale and untracked ("The silhouette cell by cell", below).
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

## Results (seeds 1 and 2, 200 + 100 pairs a run)

Every row is on the code that judges the props now: seed 1's on 86c809c7, seed 2's on
9f8ee460 (86c809c7 and SameRouting, which changes what a host is told, not a judgement). The
first runs, on the code before d013f47a, differ by at most one area cut or disagreeing a run:
their 40-prop rows were these but for gm_construct seed 1 (35 cut, none disagreeing, 0 / 200);
at 150 their cut stratum had 2 wrong, cp_dustbowl seed 1's 1 / 98 and seed 2's 1 / 99, now
0 / 100 and 0 / 99. No wrong count rose.

| Map | Seed | Props placed | Judged | Cut | Disagree | Gate wrong / counted | Cut wrong / counted | Control wrong | Unsound | Broken left | Excluded | Unplaced | Rechecked | navsearch ms | engine ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| cp_dustbowl | 1 | 40 | 107 | 50 | 1 | 0 / 199 | 0 / 98 | 0 | 0 | 0 | 1 | 0 | 0 | 10.8 | 4.5 |
| cp_dustbowl | 2 | 40 | 108 | 59 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 0 | 0 | 0 | 0 | 8.8 | 3.9 |
| ctf_2fort | 1 | 40 | 89 | 36 | 0 | 1 / 200 | 0 / 100 | 0 | 0 | 1 | 0 | 0 | 0 | 5.3 | 2.1 |
| ctf_2fort | 2 | 40 | 100 | 52 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 1 | 0 | 0 | 0 | 3.0 | 1.4 |
| gm_construct | 1 | 40 | 83 | 36 | 1 | 0 / 199 | 0 / 100 | 0 | 0 | 0 | 1 | 0 | 0 | 3.5 | 1.7 |
| gm_construct | 2 | 40 | 76 | 33 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 2 | 0 | 0 | 0 | 2.9 | 1.6 |
| cp_dustbowl | 1 | 150 | 375 | 204 | 1 | 3 / 200 | 0 / 100 | 0 | 0 | 2 | 0 | 0 | 0 | 11.7 | 5.1 |
| cp_dustbowl | 2 | 150 | 371 | 200 | 1 | 0 / 198 | 0 / 99 | 0 | 0 | 0 | 2 | 0 | 0 | 8.9 | 4.0 |
| ctf_2fort | 1 | 150 | 283 | 151 | 0 | 0 / 200 | 0 / 100 | 0 | 0 | 7 | 0 | 0 | 0 | 3.2 | 1.6 |
| ctf_2fort | 2 | 150 | 290 | 167 | 1 | 0 / 199 | 0 / 100 | 0 | 0 | 7 | 1 | 0 | 0 | 4.2 | 2.0 |
| gm_construct | 1 | 131 | 236 | 111 | 1 | 0 / 196 | 0 / 100 | 0 | 0 | 2 | 1 | 3 | 0 | 3.8 | 2.0 |
| gm_construct | 2 | 131 | 241 | 113 | 1 | 1 / 199 | 0 / 100 | 0 | 0 | 1 | 0 | 1 | 0 | 4.8 | 2.3 |
| **all, 40 props asked** | | | | | | **1 / 1198** (0.08 %) | **0 / 598** (0.00 %) | | **0** | | | | | | |
| **all, 150 props asked** | | | | | | **4 / 1192** (0.34 %) | **0 / 599** (0.00 %) | | **0** | | | | | | |

**Unsound** (the dangerous direction: the engine routes a pair navsearch refuses, a route
through the props) is 0 on every run. **Broken left** counts pairs whose finished route the
check still found broken after its rechecks, answered as no path. Every one so far is the
engine's trivial path (two areas, a straight line from start to goal: `Path::Compute` reached
nothing past the start) on a pair navsearch with parts refuses too, its start or goal sealed by
the props. So the engine and navsearch agree on them. Before the standing break (4f6d813) each
would have been an unsound route. **Excluded**: pairs touching an area whose silhouette and
traced rasters disagree. **Unplaced**: draws whose probe could not stand in the start's area.

**What computed each route**, on GMod's 64-bit Linux server in Docker: navsearch is
foundation's Lua twin (`wetsands.navsearch`, no binary); the engine is GMod's own C++
`Path:Compute` (`NavAreaBuildPath`), calling NextBot2's cost in Lua (`PricedInLua`, which the
base takes where `nextbot2.locomotion.path_cost` is nil, as it is without the binary) with the
parts' rule and `Checked`'s recheck of the finished route. No fakes stand in for the searches,
but the production chain around them did not run (below). The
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

**At 150 props** the wrong pairs rise, about fourfold for three to four times the judged areas,
and stay far under the gate's line overall. The worst run (cp_dustbowl seed 1) came within half
a point of 2 % but had 3 wrong pairs, not the 5 the line also needs. Of the four wrong pairs, two
are the engine refusing a pair navsearch routes (gm_construct seed 2 605 to 1052; cp_dustbowl seed 1
96 to 7133), and two are routes 1.31 times navsearch's (cp_dustbowl seed 1, 566 to 6436 and
5725 to 4208). The first runs had two more in the cut stratum (cp_dustbowl seed 1 7339 to 3573, a
refusal, and one in seed 2), gone on the new code. One was read on the live server: gm_construct seed 2's refusal crosses area
1354, whose component 1 joins 18 and 102 (the only way on toward 1052) and whose component 2
joins 2217 and 943. That shape matches the one-parent incompleteness: the area is parented by
component 2 and cannot be left toward 102. It was not traced to the costs. The other five were
not read.

## The silhouette cell by cell (seeds 1 and 2, 2026-12-07)

Asked after the gate, from the idea in L4D2's nav voxelizer (rasterising the world by hull
traces; none of its code read into the repository): how exactly does the convex silhouette
cover what a walker's hull meets? Step 3 counts every judged area's cells three ways:

- **Shape**: the silhouette judged afresh from the props NavGen+ holds, against the walker's
  hull traced at each cell centre on the floor's plane, against those props alone. Both sample
  the same centres with the same box, so a difference is geometry, not the 8-unit raster.
  **Over**: covered by the silhouette alone (a route refused that fits). **Under**: by the
  traces alone (a route promised through a prop).
- **Stale**: the judgement NavGen+ kept against the fresh one.
- **Untracked**: cells only a prop NavGen+ does not hold yet covers (one still awake).

The first count found two faults in NavGen+, both fixed (d013f47a, 86c809c7):

- **Under, 15 to 17 cells, cp_dustbowl at 150** (areas 204 and 249): two `furniturecouch001a`s
  whose seat tops out 18.42 and 18.57 over the floor under the couch's centre, half a unit over
  the walker's step, on a floor falling 0.7 across the couch. The slab was measured from that
  one height. Measuring it over the floor under each point (d013f47a) was not enough: the
  walker's hull stands flat on its own centre's floor and reaches 16 over the slope, so a cell
  just downhill of the seat meets it although no seat point is over the step. The slab is now
  widened both ways by the half-width times the floor's steepest rise (86c809c7), which on a
  planar area leaves no such cell free, and over-covers only surfaces within that margin (0.3
  there) of step or head height. Over-cover before the margin and after, seed 1: cp_dustbowl 2
  to 3 at 40 props, 9 to 10 at 150; ctf_2fort 4 to 4, 5 to 5; gm_construct 1 to 4, 2 to 6; 23
  to 32 in all. A stair made a ramp (`navgenplus.stairs`, near a 0.67 grade) widens it by about
  10.7, its slab starting 7.3 over the floor: worked out, not measured, and the walker's flat hull
  on that grade reaches as far over the slope, so the traces meet what the slab covers there.
- **Stale, up to 186 cells a run**: the tracker kept the first of two judgements that route
  alike and threw the newer raster away (gm_construct's area 2229 kept a table's 65 cells after
  two couches settled over it: 239), so the host's `ComponentAt`, which places a start or goal
  under a prop, read the old raster. `SameJudgement` compares the cells freed too (d013f47a),
  so a changed raster is stored and told; WetSands' host keeps a judgement that only
  `SameRouting` matches without telling its bots, since every judgement told is a version each
  bot repaths on, and a prop settling a unit over would otherwise repath them all.

Seed 1 on 86c809c7, seed 2 on 9f8ee460 (the gate's rows above are these runs):

| Map | Seed | Props placed | Cells | Both free | Both covered | Over (silhouette alone) | Under (traces alone) | Stale (kept vs fresh) | Untracked (awake) |
|---|---|---|---|---|---|---|---|---|---|
| cp_dustbowl | 1 | 40 | 30268 | 25587 | 4678 | 3 (0.01 %) | 0 (0.00 %) | 0 | 0 |
| cp_dustbowl | 2 | 40 | 35486 | 30691 | 4795 | 0 (0.00 %) | 0 (0.00 %) | 0 | 0 |
| ctf_2fort | 1 | 40 | 36736 | 32463 | 4269 | 4 (0.01 %) | 0 (0.00 %) | 0 | 49 |
| ctf_2fort | 2 | 40 | 32105 | 27727 | 4374 | 4 (0.01 %) | 0 (0.00 %) | 0 | 0 |
| gm_construct | 1 | 40 | 76981 | 72289 | 4688 | 4 (0.01 %) | 0 (0.00 %) | 0 | 0 |
| gm_construct | 2 | 40 | 123603 | 118666 | 4936 | 1 (0.00 %) | 0 (0.00 %) | 0 | 0 |
| cp_dustbowl | 1 | 150 | 93173 | 77282 | 15881 | 10 (0.01 %) | 0 (0.00 %) | 0 | 0 |
| cp_dustbowl | 2 | 150 | 94068 | 77832 | 16233 | 3 (0.00 %) | 0 (0.00 %) | 0 | 13 |
| ctf_2fort | 1 | 150 | 94758 | 79128 | 15625 | 5 (0.01 %) | 0 (0.00 %) | 0 | 49 |
| ctf_2fort | 2 | 150 | 90834 | 74967 | 15857 | 10 (0.01 %) | 0 (0.00 %) | 0 | 69 |
| gm_construct | 1 | 131 | 302010 | 287191 | 14813 | 6 (0.00 %) | 0 (0.00 %) | 0 | 0 |
| gm_construct | 2 | 131 | 308488 | 293382 | 15100 | 6 (0.00 %) | 0 (0.00 %) | 0 | 0 |

**Under 0 of 1,318,480 cells, over 56** (seed 1 32, seed 2 24), single cells at a prop's edge or
within the slope's margin. Seed 2 ran on 9f8ee460. **Untracked** is NavGen+'s rule, not an
error: a prop is judged once asleep (ctf_2fort's one couch still awake; at 150 props seed 2 left
a few awake on cp_dustbowl and ctf_2fort). Not measured: slopes steeper than these maps' areas,
where the margin grows (half times the rise: 3.2 at a 0.2 grade); a floor that is no plane (an
area's four corners off one, where the bilinear floor's rise is bounded by its edges'), or a
prop overhanging its area's extent, where the floor is held flat: both may leave free a sliver
as wide as the slope times the overhang.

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
- **Density:** 40 props a map, then as many of 150 as the map has narrow areas for (one prop an
  area: gm_construct has 131 narrow areas, so 131; ctf_2fort and cp_dustbowl 150). A fight's
  debris piled several to an area, or props on the wide areas, is not measured. The incompleteness needs an area of two components that a route must cross
  by its dearer side, and that grows with density.
- **The production chain never ran.** `bench.lua` builds the cost's spec by hand (`parts`,
  `from`, `to`, `refused`) and probes with a stock `base_nextbot`. None of these ran: the
  annotator's told, `BriefBot`, `ENT:PathParts`, `PathCostSpec`, `sv_locomotion`'s
  `Checked`, WetSands' `sv_nav_obstacles` host, or the native cost (`path_cost_bind.rs`). They
  are held by their tests' fakes only. No NextBot2 bot has computed, let alone walked, a route
  past a judged prop. That needs the win64 server with the binary.
- **Starts and goals are area centres.** A bot starts and ends anywhere in an area. The path
  for a start or goal under a prop (the host's component: the one under it, else the nearest)
  is not exercised by the gate.
- **Not measured:** the stuck recoveries of bots walking the engine's routes (§3, "counted
  apart"), which tune `OBSTACLE_STEP` and the mass floor; the win64 natives' times; the
  engine's search on Windows.
- **`avoid_pass`:** how much the width's factor moves routes, in either search, is not
  measured (both ran without it). Unmeasured, it is kept tame (sandcastle): at most 1.5 while
  the passage is a judging cell wide or wider, rising toward 8 only below one cell, where the
  walker barely fits. Live on gm_construct, a crate's 48-unit gap had been priced 4.5.
- **Naming** (after the gate, `naming.lua`): a key a judgement does not name reads as covered,
  so every move into every area was checked to cross a named key. gm_construct's ladder is
  listed by its foot only; its climb up went unnamed until the ladders were indexed by both
  ends. After: 0 unnamed of 12355 moves on gm_construct, 4271 on ctf_2fort, 10245 on
  cp_dustbowl. Each mesh was the smoothed one (`mesh.smooth`'s mark matched the nav file
  loaded), so NavGen+'s own links were among the moves: on ctf_2fort and cp_dustbowl smoothing
  had grown 17 and 37 areas to the walls and laid 41 and 65 in holes (two passes each); on
  gm_construct it ran before this server's log begins. The index, made again in the links' hook (with the map's own judged props
  judged again): 15, 6 and 17 ms; kept, it costs nothing. The gate's runs predate the fix. No
  route of theirs, either search, with or without parts, crosses the ladder (2229 to 2269);
  one pair (gm_construct seed 2, 2269 to 99) starts at its head and walks off on the floor,
  the same route all four ways.
- One prop was still awake on ctf_2fort seed 1 when the judgements were read; it is judged by
  NavGen+ only once asleep, so it was not part of that run.
