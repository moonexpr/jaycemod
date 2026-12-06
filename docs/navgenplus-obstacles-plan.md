# NavGen+ obstacles: physics props on the nav mesh

**Status: phase 1 under way (2026-12-06): `navgenplus.cells` moved out of `holes`, its plans
unchanged; the live checks (§3) answered, nav blockers included; §3 revised twice after review: the silhouette clipped
to a slab, per-convex hulls, one centre-space inflation, and routes by component (a route enters
and leaves an area by links of one component, starts by its start's and ends by its goal's).
The raster by silhouette, traces as its check (the operator, 2026-12-06, §5.1).** Two
phases: phase 1 judges each settled physics prop against the areas under it and tells the routes
which of each area's links still join, the mesh untouched; phase 2 cuts the mesh round it, only
if phase 1's measured gate (§3) shows routes the engine's search still gets wrong.

**Goal (the operator, 2026-12-05):** "silhouette cutting for navgenplus ... cutting would allow
us to change the mesh based on havok physics objects." Both phases, the second gated on the
first.

## 1. What there is today

| Seam | What it gives | Granularity |
|---|---|---|
| `navgenplus.cells` (`New`, `Flood`, `Largest`, `Plane`, `Rectangles`) | a box sampled at each cell's centre, flooded from starts, its cells cut into the largest rectangles, each on its floor's plane; `holes` cuts its fills from one | cells of `step` |
| `navgenplus.mesh.smooth` | areas made, removed, re-cornered and linked from Lua, then `navmesh.Save ()` | area |
| `navgenplus.clearance` | whether a hull fits an area and crosses a link, traced and kept | area, link |
| `wetsands.navsearch` | `told.closed` (id → true) and `told.uncrossable` (from → to → true), checked against the mesh's links (`navsearch.lua:134`, `:216`, `:243`) | area, link |
| `nextbot2.world.annotations` | `no_pass`, `avoid_pass` on given `areas`; one told, `{ version, closed, factors, must }` (`annotations.lua:195`): **no link seam** | area |
| NextBot2's native path cost | `closed [to]` and `factors [to]`, read in `path_cost_bind.rs:590` and `path_compute_bind.rs:358`; its `IPathCost` is given `area` and `fromArea`, so a link verdict is expressible but not read | area |
| `CNavArea:IsBlocked` | read by base_nextbot2's route record (`sv_locomotion.lua:206`) and Wetsands' `ClosedFor` (`features/npc/sv_blockers.lua:307`). **Written by four, none owning it**: the engine's own hull test (an area under a solid brush entity, set again each time the entity is made), the map's `func_nav_blocker`s (on GMod they block nothing and *clear* the flag on their areas each time they spawn, §3), Wetsands' `RefreshBlockers` (`MarkAsUnblocked` on every area under a `func_door`, each refresh, `:200`), and NavGen+ if it writes it | area, per team |
| Engine, unexposed | `CNavArea::SplitEdit`, `MergeEdit` (`nav_area.h:465`), `MarkObstacleToAvoid` (`:312`) | area |

Nothing reads a physics prop. base_nextbot2 steers round what it meets (`Avoid`,
`DetourBeside`), so a prop is felt only once a walker reaches it: a crate across a corridor's
one gap is found by getting stuck at it.

## 2. Why not cut first

- **The path holds raw areas.** `Path::Segment` (`NextBotPath.h:72`) keeps `CNavArea *area`, and
  nothing in `Path` hears an area removed. Removing one under a bot following a route is a
  use-after-free, unless GMod's build differs from the SDK's headers (unverified).
- **Area ids are the key of everything above the mesh.** `wartactics.rooms`, `classes`,
  `incursion` and `intel` are built from the mesh's shape at a round's start; `wartactics.hazards`
  saves by area id; navsearch's sealed `Mesh ()` and `Told`, the sprint jumps (pairs of ids),
  and annotations' `areas` all hold ids. A cut mid-round leaves each describing a mesh that is
  gone.
- **New areas start blank.** Hiding spots, spot encounters and potentially-visible areas are the
  analysis's, which a cut area lacks.
- **Merge pulls the other way.** `navgenplus.merge` makes areas up to 400 a side: a whole-area
  block then closes more floor, and a cut splits more.

What cutting gives that judging does not is a mesh the engine's own search is exact on. Phase 1
gets exactness in the search NextBot2 owns outright (navsearch) and a sound but incomplete
answer in the one it borrows (the engine's `Path::Compute`, §3); phase 2 is for that gap alone,
if the gate finds it matters.

## 3. Phase 1: judged, the mesh untouched

### The geometry, in centre-space

A nav area's extent is already **centre-space** against the world: the generator lays areas
where the walker's centre stands, so walls are already inset by its half-width. A prop's
silhouette must be put in the same space, and only once: inflated by the walker's half-width,
after which any free cell is a place the walker's centre can stand, and any connected run of
free cells is a passage it fits through, however narrow. Source's hulls are axis-aligned boxes
that never yaw, so the exact inflation is the Minkowski sum with an axis-aligned square of
half-width `w`: the hull of the polygon's vertices each moved by (±w, ±w). No circle, no
second narrowing by the walker's width.

The silhouette is taken **per convex** and **per area**:

1. Each convex of `PhysObj:GetMeshConvexes ()` (a triangle soup of local `{ pos }`s, §3's live
   checks) is put in the world by the prop's matrix.
2. It is clipped to the slab the walker's body occupies over that area's floor at the prop:
   `z` from `floor + STEP_HEIGHT` (18: below it the walker steps over) to `floor + height`
   (the host's hull, its crouch hull in a `NAV_MESH_CROUCH` area). The clipped solid's
   vertices are the convex's points inside the slab and the points where its edges cross the
   slab's two planes. A 96-tall locker has no vertex in the slab and still fills it: its
   vertical edges cross both planes.
3. Those points, projected on the ground, are hulled (2D) and inflated as above.
4. The convexes' polygons are **not** hulled together: each is rasterised on its own, and the
   area's cells are free where no polygon covers the centre. A U-shaped prop, or an arch whose
   top convex lies above the slab, keeps its gap.

The raster samples cell centres (`OBSTACLE_STEP`, 8), so a centre-space passage narrower than a
cell may be lost or kept by where it falls on the grid; the verdict is as good as the step.

### The verdict: components, and routes by them

The free cells are split into components (`cells.Flood`). An area's **link sides** are the
cells along the edge it shares with each linked area (a link with no shared edge, a drop or a
jump, takes the cells nearest the neighbour's closest point); each link maps to the
components its side's free cells touch, none when its side is covered. A start or a goal in the
area maps to the component of the cell under it (the nearest free cell within a step, or none).
`Judge` gives, per area, `links` (link → components) and the cells, so a position can be mapped
later; and `width` (the narrowest centre-space bottleneck between two joined links, the maximin
of the free cells' distance to covered ones along a path, twice over) for the steering price.

One rule then covers every case the first two drafts split apart, the severed corridor, the
plugged doorway, the one-link room, the pocket and the partition: **a route enters and leaves
an area by links of one component; in its start's area it leaves by its start's component;
in its goal's area it enters by its goal's.** A bot standing in a severed corridor's west half
still walks out west; a goal behind a crate in a room's only doorway is refused; a route through
an area two passages share takes the passage its entry is on. (The first draft's "uncrossable
both ways" trapped the first and admitted the second; review, 2026-12-06.)

Where the rule is applied:

- **navsearch** (`wetsands.navsearch`, `graph.pathfinder`'s A*, the project's own, Lua and
  native): exact. The search runs on (area, component) states where an area is judged and on
  areas elsewhere; a judged area's state is reached by a link of that component and leaves by
  one; the start and goal states are their positions' components. A judged area adds a state a
  component, nothing else.
- **NextBot2** (`engine.ComputePath`): not its own search. It hands the engine's
  `Path::Compute` (`NavAreaBuildPath`) an `IPathCost` of ours (`path_compute.rs`), and the
  engine keeps one parent an area, so (area, component) states cannot be searched in it. The
  cost is asked `(area, fromArea)`; the rule is put to it with two more facts: the compute's
  spec carries the start's and the goal's components (it is built per compute,
  `sv_locomotion.lua:259`), and the cost reads `fromArea`'s own parent in the search (`CNavArea`'s
  `m_parent`, found as `area_layout.rs` finds `m_costSoFar`; unverified until the binary finds it).
  A step from X into B is refused when the link X was entered by and the link X → B share no
  component of X (X the start's area: its start's component), or when B is the goal's area and
  X → B is not of the goal's component. This is **sound** (it never routes across a parted
  area) and **incomplete**: an area reached first by an entry whose component does not lead on
  keeps that parent, and a legal route by its other entry is not tried, so a reachable goal may
  be refused or reached the long way. The gate counts exactly that.

### Blocks, owned

The engine's flag has other writers (§1): Wetsands' door refresh clears it under every door,
and the round's `game.CleanUpMap` leaves a Lua block standing (§3's live checks). With routes by
component, NavGen+ needs no area blocked: a wholly covered area has no link with a component,
so no route enters it. Still:

- NavGen+ keeps, per area, the set of props over it and the judgement their union gives; a
  change of the set (a settle, a wake, an `EntityRemoved`, which `CleanUpMap` runs for each prop
  it sweeps) judges the area again, and only a changed judgement is told;
- what a judgement does to routes is the host's (`navgenplus.host`'s new `Obstructed (id,
  judgement)`). A host without the component seam (a mode on GMod's own NextBots) may mark the
  engine's flag for a wholly covered area only. That flag is one bit with no owner, and on a
  map with `func_nav_blocker`s it is wiped under them at every cleanup (§3). So the default
  host keeps its own set of the areas it blocked, sets each again after every cleanup
  (`PostCleanupMap`), clears only those, and blocks none under a `func_nav_blocker` (an area
  with `NAV_MESH_NAV_BLOCKER`, 0x80000000, or under one's box): a crate there gets no flag under
  the default host, a gap it says at load. Wetsands never writes the flag.

### The modules (NavGen+, on foundation alone)

| Module | Kind | What |
|---|---|---|
| `navgenplus.cells` | planner | done: `New (lo, cols, rows, step, sample)` → a grid (`sample (x, y, c, r)` → the floor's height or nil); `Get`, `Centre`, `Each`, `Count`, `Flood (starts)`, `Largest`, `Plane (c0, r0, c1, r1)` (a full rectangle only), `Rectangles (spike)` |
| `navgenplus.silhouette` | planner | `Of (convexes, matrix, floor, slab, half)` → a list of convex polygons on the ground, one a convex that reaches the slab (empty for none): clipped to `slab` (`{ low, high }` above `floor`), hulled per convex, inflated by `half` as the square's Minkowski sum |
| `navgenplus.obstruction` | planner | `Judge (area, free, links)` → `{ components, links (link → components), width, At (x, y) → component }`: `free` the area's raster (from the silhouette's polygons; the bench's traced raster is judged the same way, §5.1), its components, the link sides |
| `navgenplus.mesh.obstacles` | GMod | the props over each area, kept by entity, polled on a timer (`mp_nav_obstacle_poll`), judged when one settles (`PhysObj:IsAsleep` or motion off) and again when it wakes or goes (`EntityRemoved`); tells the host's `Obstructed` and runs `NavGenPlusObstructed (id, judgement)` on each change |
| `navgenplus.convars` | GMod | `OBSTACLES` (on/off), `OBSTACLE_MASS` (lighter props pass: walkers push them), `OBSTACLE_POLL`, `OBSTACLE_STEP` (the raster's spacing, 8) |

Which props count: `prop_physics*` and what the host names (`navgenplus.host`'s new `Obstacle
(ent)` → whether it counts, so a mode keeps its payload cart and held props out), over
`OBSTACLE_MASS`, not held by a player.

### The host, and the seams it needs

WetSands' `gamemode/sv_nav.lua` answers `Obstacle` and `Obstructed`, and hands each search the
judged areas as one value, `told.parts` (area id → its judgement: link → components, and
`At (x, y)`), beside `closed`:

- **navsearch** (foundation): its mesh's areas split into (area, component) states where
  `told.parts` names them (§3's rule); `New`'s start and goal mapped by `At`. Lua twin and
  native held by the same tests.
- **NextBot2** (nextsoldier): annotations' told gains `parts`; the native spec carries it with
  the start's and goal's components; both path-cost binds (`path_cost_bind.rs:590`,
  `path_compute_bind.rs:358`) refuse a step by §3's rule, reading `fromArea`'s parent. The
  parent's offset is found by the binary or the rule falls back to the start's and the goal's
  components alone (still sound for those areas, blind to transit), and says so at load.
- `width` becomes `avoid_pass` on the area, its factor rising as the width falls (§5).
  A judgement with every link of one component and a width past the walker's own is dropped
  by name (`navgenplus:<id>`).
- Wetsands writes no engine flag: a wholly covered area has no link with a component, so no
  route enters it, and `sv_blockers` is left as it is.

NavGen+ reads nothing of NextBot2 and NextBot2 nothing of NavGen+; the host alone knows both.

### The order of the work, across repositories

Each step lands with its tests and, in jaycemod, the pin bump that takes it:

1. NavGen+ (jaycemod): `obstruction`, then `silhouette`; the traced raster with the bench (§5.1).
2. foundation: navsearch's (area, component) states, Lua and native.
3. nextsoldier: `told.parts` in annotations, the spec and both binds; the parent's offset.
4. NavGen+ and sandcastle: `mesh.obstacles`, the host's `Obstacle` and `Obstructed`.
5. The bench and the gate.

1 and 2 need nothing of each other; 3 needs 1's judgement's shape; 4 needs 1 to 3.

### Tests, written first (`check_lua.sh navgenplus`; `foundation` for navsearch; `nextsoldier` for the told; `ws` for the host)

- `navgenplus_cells_test.lua`: done (18 cases), `holes`' plans unchanged through it.
- `navgenplus_silhouette_test.lua`: a 40 box on the floor → its footprint grown
  by `half`; the same box yawed 45° → the yawed square's Minkowski sum, not its bounding box; a
  96-tall locker → its footprint (no vertex in the slab); a plank lying flat under
  `STEP_HEIGHT` → none; a shelf wholly above the walker → none; a box sunk half into the floor
  → the part in the slab; a U of three convexes → three polygons, its gap open once
  rasterised; an arch's top convex above the slab → its two legs alone; no convexes → none.
- `navgenplus_obstruction_test.lua`: no prop → every link one component; a crate in a corner of
  a 400 area, its links on the far sides → one component; a crate across a corridor's middle →
  its two links in two components, and a position each side mapped to its own; a gap one cell
  wide → one component, `width` that cell's; a doorway plugged in a three-link area → that link
  in none; a crate 20 inside a one-link room's doorway → the link's component and the room's
  far side's differ; an area merged from three, a prop parting two links from two → two
  components of two links; two props each leaving a gap, together closing it → two
  components; a polygon wholly outside the area → one component.
- `wetsands_navsearch_test.lua`, both passes: a route across a severed corridor refused; one
  starting in its west half to the west found, to the east refused; a goal behind the plugged
  doorway refused, one on its open side found; across a parted area, the passage its entry is
  on taken; with no `parts`, every route as today.
- `nextbot2_world_annotations_test.lua` and the native pass: the same cases through the cost; a
  case where the engine's one parent an area refuses a legal route, named as the known
  incompleteness, its answer held so a change to it is seen.
- `navgenplus_mesh_test.lua` (fakes): a prop settling over an area tells the host once; a
  second settle in the same place tells nothing; waking, and `EntityRemoved`, clear it; two
  props over one area, one removed → judged again on the other; for the default host, an area
  blocked before NavGen+, and one a `func_nav_blocker` overlaps, left blocked when its props
  go; a prop under `OBSTACLE_MASS` and a held one never judged.

### On the live server

Answered on GMod's Linux server in Docker, 2026-12-05, `gm_construct`, Wetsands
(`.workbench/experiments/navgenplus-obstacle-api/`, `probe.lua`, `probe_after.lua`,
`probe_cleanup.lua`):

1. `MarkAsBlocked ()` and `MarkAsUnblocked ()`, no arguments needed.
2. A block held 65 s through the engine's own re-checks, **on an empty server with no
   `func_nav_blocker`**: the engine's re-check had nothing to clear it with. It also survives `game.CleanUpMap ()` (what a round's start runs):
   still blocked right after and 5 s on, twice. `CleanUpMap` runs `EntityRemoved` for each prop
   it sweeps, at once. On a map with no `func_nav_blocker`, a block is cleared by its owner or
   never; under a blocker, see below.
3. The convexes come as triangle soups of local-space `{ pos }`s (a `wood_crate001a`: one
   convex, 36 points); a dropped crate sleeps within 2 s.

Asked since (2026-12-06, `probe_mvm.lua`, the experiment's README has the table): a block on a
map with `func_nav_blocker`s. No MvM map TF2 ships has one (all seven on the server checked; they
use `func_nav_avoid`, `func_nav_prefer` and `func_nav_prerequisite`); of 240 maps, two do, run on
`koth_sawmill_event` (two, every team, active from the start, unnamed), and on `mvm_decoy` for
a wave:

- On GMod a `func_nav_blocker` blocks no team: its `BlockNav` sets `NAV_MESH_NAV_BLOCKER` on its
  areas, `IsBlocked` stays false for any team and each one, and a block already there, ours
  included, is cleared. Bound to RED alone, the same. It fires `BlockNav` as it spawns, so the
  round's start and every `CleanUpMap` clear every block under every blocker. `UnblockNav`,
  `Disable` and `Enable` leave ours. Why is unknown.
- So "a block is cleared by its owner or never" (point 2 above) holds only off a blocker's areas: there, a
  block lasted 170 s through a wave, cleanups and a round restart. Under a blocker it lasts until
  the next cleanup; under a door in Wetsands, until the next refresh (measured: cleared).
- The engine's own blocks (an area under a `func_respawnroomvisualizer`) stay cleared from Lua
  until a cleanup makes the entity anew, then come back within 5 s.
- The per-team question has no answer on GMod: no blocker blocks a team. `MarkAsBlocked ()` with
  no argument blocks both (team 2 and 3 read blocked).
- A settled crate blocks no area to the engine, under a blocker or a `func_nav_prefer`.

None of it touches Wetsands' design (it writes no flag). The default host's rule changed
(§3, blocks owned): its blocks are set again after each cleanup, and none under a blocker.

Asked since (2026-12-06, `probe_trace.lua`): the walker's standing trace (`smooth.lua:89`, the
host's solid mask, no filter) does meet a settled crate. Over its centre the floor trace lands
on its top, 40 above; 24 out the body hits it; 40 out it is free. Half-widths 20 and 16 make 36,
so the trace draws the inflated silhouette itself (§5.1).

### Measured, the gate to phase 2

Phase 2 mends one thing: routes the engine's search gets wrong for want of (area, component)
states, which navsearch gets right. It mends no stuck caused by a prop that has not settled, a
light one, or the raster's quantisation: a cut is made from the same raster. So the gate counts
that one thing, and the rest are counted apart, to tune phase 1.

A bench on `dev_nb2_lake`, its props placed by a saved scenario (`scenario_save`) so runs
repeat: 200 (start, goal) pairs past props dropped across corridors, doorways and merged areas.
Each pair is routed by both searches over the same judgements: navsearch (exact) and
`engine.ComputePath` (sound, incomplete). A pair is **wrong** when the engine refuses a pair
navsearch routes, or its route costs more than 1.25 times navsearch's.

Phase 2 goes ahead if more than **2 %** of pairs are wrong (5 of 200). Else it is shelved, and
the counts are kept in the experiment's README as the reason.

Counted apart: the silhouette against the traces (§5.1), per judged area, the cells they
disagree on and whether the components differ. Also counted apart, each with its cause (the prop not asleep, under `OBSTACLE_MASS`, a stuck within
a cell of a passage judged open, other): the stuck recoveries of bots walking the engine's
routes, which say whether `OBSTACLE_STEP` and the mass floor are right, not whether to cut.

## 4. Phase 2: cut

Only past the gate. Its target is what the engine's search cannot do with phase 1's states: an
area cut along its components becomes areas the engine's one parent each serves exactly. What it
adds:

- **`navgenplus.cut`** (planner): an area minus its covered cells → the rectangles to keep, a
  component at a time (`cells.Rectangles`, each on its floor's plane), their links to each other
  and to the area's neighbours, and the original kept as a record (corners, attributes, links
  one way and both, ladders, place, sprint jumps) for `Restore`.
- **The engine's split and merge.** `SplitEdit` and `MergeEdit` keep an area's links as Lua's
  make-and-remove does not; neither is exposed (confirmed live). NextBot2's binary finds them as
  `area_layout.rs` finds `GetCostSoFar` (through `nav_split`'s and `nav_merge`'s command code)
  and publishes them on GMod's `navmesh`, as it publishes `LaySprintJump`; NavGen+ uses them
  when present and `smooth`'s Lua way when not.
- **Ids remapped in the open.** `NavGenPlusCutting (ids)` before (every holder of a route through
  them invalidates it before the areas go), then `NavGenPlusCut (map)`, old id → new
  ids, after; rooms, incursion, intel, hazards, navsearch's snapshot, the sprint jumps, the
  annotations and phase 1's own per-area judgements each answer it, or are refused at load as
  not answering (a test names each).
- **Never saved.** `navmesh.Save` refused while a cut stands: `smooth`, `ladders` and `ramps`
  restore first or wait.
- **Restore** on waking: the record put back, merged where the engine's `MergeEdit` allows,
  remade where not.

Its tests are written with phase 2's plan in detail, after the gate; its own questions are the
ids a `SplitEdit` leaves (whether the original survives as one half) and whether GMod's `Path`
survives an area destroyed under it.

## 5. Open

1. **The raster: by silhouette, traces as its check (decided by the operator, 2026-12-06).**
   `holes` already samples free floor with the walker's own hull (`smooth.lua:89`: its floor
   traced down, then its body above a step, the host's mask, no filter). That trace meets a
   settled prop (§3, asked 2026-12-06), so one trace a cell could give `obstruction` its raster
   outright. It was weighed against the silhouette and kept as the silhouette's check:
   `navgenplus.silhouette` makes the judgement (pure Lua, tested on geometry), and the bench
   samples the same cells by the walker's traces over the prop's bounding box grown by the
   walker's half-width (a floor off the area's plane by more than a step counted covered,
   bodies other than the judged props filtered out). Counted per judged area: the cells the two
   disagree on, and whether they give the area different components. A disagreement on
   components is a silhouette bug, or the centre-space assumption failing (5.2), and is
   reported with the area; it is not part of phase 2's gate.
2. **Centre-space is assumed** by the silhouette. It holds for generated meshes and for NavGen+'s
   own repairs, which trace the walker's hull; a hand-edited mesh laid flush to its walls makes a
   passage of one cell beside a wall false. The traced check measures the walls, so the bench
   finds where it fails.
3. Whether a thrown or rolling prop that never sleeps (a barrel on a slope) is judged by a
   timeout in place, or never.
4. Whether props the war's soldiers can break (`prop_physics` with health) are `avoid_pass` at
   most: a soldier shoots through.
5. The factor curve for `width`, by centre-space width.
6. A prop on a ladder's top or bottom area, or across a sprint jump's take-off, and whether its
   judgement reaches those links (they have no shared edge: the nearest-point side of §3).
