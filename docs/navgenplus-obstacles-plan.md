# NavGen+ obstacles: physics props on the nav mesh

**Status: phase 1 under way (2026-12-05): `navgenplus.cells` moved out of `holes`, its plans
unchanged; the live checks (§3) answered; §3 revised after review (the silhouette clipped to a
slab, per-convex hulls, centre-space widths, verdicts on links, blocks owned).** Two phases:
phase 1 judges each settled physics prop's silhouette against the areas under it and tells the
routes which links it closes, the mesh untouched; phase 2 cuts the mesh round it, only if phase
1's measured gate (§3) shows routes still failing past props.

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
| `CNavArea:IsBlocked` | read by base_nextbot2's route record (`sv_locomotion.lua:206`) and Wetsands' `ClosedFor` (`features/npc/sv_blockers.lua:307`). **Written by three**: the engine (`func_nav_blocker`), Wetsands' `RefreshBlockers` (`MarkAsUnblocked` on every area under a `func_door`, each refresh, `:200`), and NavGen+ if it writes it | area, per team |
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

What cutting gives that judging does not is exactness where one area holds two passages a prop
has parted (`PARTITIONED`, below) and where a goal lies in a pocket a prop has walled off. Phase
1 answers every other case with the same geometry and no change to the mesh's ids, and counts
those two.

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

### The verdict, on links

An area's **link sides** are the cells along the edge it shares with each linked area (a link
with no shared edge, a drop or a jump, takes the cells nearest the neighbour's closest point).
The free cells are split into components (`cells.Flood`). Then, for an area with two links or
more:

- a link is **uncrossable** when its side's free cells reach no component touching another
  link's side: a doorway plugged, or the area's floor beside it walled off into a pocket. It is
  uncrossable both ways (into the area from the neighbour, and out of it to the neighbour);
- the links that remain are grouped by shared components; **`PARTITIONED`** when two groups or
  more each hold two links or more: the area carries two passages a prop has parted. A path
  cost given `(area, fromArea)` prices entering the area by where it came from, and cannot
  refuse leaving it by where it goes, so no per-link verdict says this. It is reported, and
  counted by the gate;
- **`NARROWED`** with a width: the widest path's bottleneck between the joined sides, in
  centre-space (the distance from free cells to covered ones, its maximin along the path, twice
  over). Any width is passable; the width prices steering, not fitting.
- **`OPEN`** otherwise.

An area with one link is never uncrossable (nothing passes through it); a prop walling off its
far end is the goal-pocket case of §5.

All the props over one area are judged together, their polygons on one raster: two crates each
leaving a gap may close it between them. A prop spanning two areas is judged in each.

### Blocks, owned

The engine's flag has other writers (§1): Wetsands' door refresh clears it under every door,
and the round's `game.CleanUpMap` leaves a Lua block standing (§3's live checks). So NavGen+
never writes a flag it cannot account for:

- it keeps, per area, the set of props over it and the verdict their union gives; a change of
  the set (a settle, a wake, an `EntityRemoved`, which `CleanUpMap` runs for each prop it
  sweeps) judges the area again, and only a changed verdict is told;
- what a verdict does to routes is the host's (`navgenplus.host`'s new `Obstructed (id,
  verdict)`). The default host (a mode without NextBot2's seam) marks the engine's flag only
  where every link is uncrossable, remembers whether the area was blocked before it, and
  unblocks only what it blocked, once its set is empty;
- a `MarkAsBlocked` is never made on an area a host says another owns.

### The modules (NavGen+, on foundation alone)

| Module | Kind | What |
|---|---|---|
| `navgenplus.cells` | planner | done: `New (lo, cols, rows, step, sample)` → a grid (`sample (x, y, c, r)` → the floor's height or nil); `Get`, `Centre`, `Each`, `Count`, `Flood (starts)`, `Largest`, `Plane (c0, r0, c1, r1)` (a full rectangle only), `Rectangles (spike)` |
| `navgenplus.silhouette` | planner | `Of (convexes, matrix, floor, slab, half)` → a list of convex polygons on the ground, one a convex that reaches the slab (empty for none): clipped to `slab` (`{ low, high }` above `floor`), hulled per convex, inflated by `half` as the square's Minkowski sum |
| `navgenplus.obstruction` | planner | `Judge (area, polygons, links, step)` → `{ verdict, uncrossable = { link ids }, width, groups }`: the raster of the area's extent, free where no polygon covers a centre, its components, the link sides' verdicts above |
| `navgenplus.mesh.obstacles` | GMod | the props over each area, kept by entity, polled on a timer (`mp_nav_obstacle_poll`), judged when one settles (`PhysObj:IsAsleep` or motion off) and again when it wakes or goes (`EntityRemoved`); tells the host's `Obstructed` and runs `NavGenPlusObstructed (id, verdict)` on each change |
| `navgenplus.convars` | GMod | `OBSTACLES` (on/off), `OBSTACLE_MASS` (lighter props pass: walkers push them), `OBSTACLE_POLL`, `OBSTACLE_STEP` (the raster's spacing, 8) |

Which props count: `prop_physics*` and what the host names (`navgenplus.host`'s new `Obstacle
(ent)` → whether it counts, so a mode keeps its payload cart and held props out), over
`OBSTACLE_MASS`, not held by a player.

### The host, and the seam NextBot2 lacks

WetSands' `gamemode/sv_nav.lua` answers `Obstacle` and `Obstructed`:

- uncrossable links go to every route search as `told.uncrossable`: navsearch reads it today;
  NextBot2's annotations and native path cost gain it (the told's `uncrossable`, from → to →
  true, read in `path_cost_bind.rs` and `path_compute_bind.rs` beside `closed`, refusing a
  step into `to` from `from`), Lua twin and native held by the same tests;
- an area whose every link is uncrossable joins `sv_blockers`' own closed set, as the AI war's
  disabled areas do (`SetDisabledAreas`), so the door refresh cannot clear it and `ClosedFor`
  tells it; the engine's flag is left alone;
- `NARROWED` becomes `avoid_pass` on the area, its factor rising as the width falls (§5);
  `OPEN` removes the drop by name (`navgenplus:<id>`); `PARTITIONED` is counted, and priced as
  `NARROWED` at its narrowest group.

NavGen+ reads nothing of NextBot2 and NextBot2 nothing of NavGen+; the host alone knows both.

### Tests, written first (`check_lua.sh navgenplus`, `nextsoldier` for the told, `ws` and `features` for the host: `sv_nav.lua` and `features/npc/sv_blockers.lua`)

- `navgenplus_cells_test.lua`: done (17 cases), `holes`' plans unchanged through it.
- `navgenplus_silhouette_test.lua`: a 40 box on the floor → its footprint grown by `half`;
  the same box yawed 45° → the yawed square's Minkowski sum, not its bounding box; a 96-tall
  locker → its footprint (no vertex in the slab); a plank lying flat under `STEP_HEIGHT` →
  none; a shelf wholly above the walker → none; a box sunk half into the floor → the part in
  the slab; a U of three convexes → three polygons, its gap open once rasterised; an arch's top
  convex above the slab → its two legs alone; no convexes → none.
- `navgenplus_obstruction_test.lua`: no polygon → `OPEN`; a crate in a corner of a 400 area,
  its links on the far sides → `OPEN`; a crate across a corridor's middle, links at its ends →
  both links uncrossable; the same leaving a gap one cell wide → `NARROWED`, its width that
  cell's; a doorway plugged in a three-link area → that link alone uncrossable, the other two
  `OPEN`; a dead-end doorway (its side walled off into a pocket) → uncrossable; an area merged
  from three, a prop parting two links from two → `PARTITIONED`; two props each leaving a gap,
  together closing it → uncrossable; a polygon wholly outside the area → `OPEN`; a one-link
  area → never uncrossable.
- `navgenplus_mesh_test.lua` (fakes): a prop settling over an area tells the host once; a
  second settle in the same place tells nothing; waking, and `EntityRemoved`, clear it; two
  props over one area, one removed → judged again on the other; an area blocked before
  NavGen+ is left blocked when its props go; a prop under `OBSTACLE_MASS` and a held one are
  never judged.
- `nextbot2_world_annotations_test.lua` and the native pass: a told's `uncrossable` refuses the step
  from `from` into `to` and no other; a link not in the mesh is refused.

### On the live server

Answered on GMod's Linux server in Docker, 2026-12-05, `gm_construct`, Wetsands
(`.workbench/experiments/navgenplus-obstacle-api/`):

1. `MarkAsBlocked ()` and `MarkAsUnblocked ()`, no arguments needed.
2. A block held 65 s through the engine's own re-checks, **on an empty server with no
   `func_nav_blocker`**: the engine's re-check had nothing to clear it with, so this says
   little of a busy map. It also survives `game.CleanUpMap ()` (what a round's start runs):
   still blocked right after and 5 s on, twice. `CleanUpMap` runs `EntityRemoved` for each prop
   it sweeps, at once. A block is therefore cleared by its owner or never.
3. The convexes come as triangle soups of local-space `{ pos }`s (a `wood_crate001a`: one
   convex, 36 points); a dropped crate sleeps within 2 s.

Not yet asked: a block on a map with `func_nav_blocker`s, under a round's play. The host's
design above does not rest on it (Wetsands never writes the flag), the default host does.

### Measured, the gate to phase 2

A bench on `dev_nb2_lake`, its props placed by a saved scenario (`scenario_save`) so runs
repeat: bots routed to goals beyond props dropped across corridors, doorways and merged areas,
200 trips with the props and 200 on the same routes without. Counted per trip: stuck
recoveries, repaths, whether the route crossed an area judged `PARTITIONED`, whether its goal
lay in a pocket.

Phase 2 goes ahead if either holds:

- stuck recoveries per 100 trips past props exceed **twice the no-prop baseline plus one**
  (the one keeps a baseline of zero from passing any count);
- more than **5 %** of trips cross a `PARTITIONED` area or end in a pocket.

Else phase 2 is shelved, and the counts are kept in the experiment's README as the reason.

## 4. Phase 2: cut

Only past the gate. Its target is what phase 1 cannot say: a `PARTITIONED` area cut along the
prop becomes areas whose links carry the verdict exactly, and a pocket becomes an area of its
own a goal can be refused in. What it adds:

- **`navgenplus.cut`** (planner): an area minus its polygons → the rectangles to keep
  (`cells.Rectangles`, each on its floor's plane), their links to each other and to the area's
  neighbours, and the original kept as a record (corners, attributes, links one way and both,
  ladders, place, sprint jumps) for `Restore`.
- **The engine's split and merge.** `SplitEdit` and `MergeEdit` keep an area's links as Lua's
  make-and-remove does not; neither is exposed (confirmed live). NextBot2's binary finds them as
  `area_layout.rs` finds `GetCostSoFar` (through `nav_split`'s and `nav_merge`'s command code)
  and publishes them on GMod's `navmesh`, as it publishes `LaySprintJump`; NavGen+ uses them
  when present and `smooth`'s Lua way when not.
- **Ids remapped in the open.** `NavGenPlusCutting (ids)` before (every holder of a route through
  them invalidates it before the areas go), then `NavGenPlusCut (map)`, old id → new
  ids, after; rooms, incursion, intel, hazards, navsearch's snapshot, the sprint jumps, the
  annotations and phase 1's own per-area sets each answer it, or are refused at load as not
  answering (a test names each).
- **Never saved.** `navmesh.Save` refused while a cut stands: `smooth`, `ladders` and `ramps`
  restore first or wait.
- **Restore** on waking: the record put back, merged where the engine's `MergeEdit` allows,
  remade where not.

Its tests are written with phase 2's plan in detail, after the gate; its own questions are the
ids a `SplitEdit` leaves (whether the original survives as one half) and whether GMod's `Path`
survives an area destroyed under it.

## 5. Open

1. Whether a thrown or rolling prop that never sleeps (a barrel on a slope) is judged by a
   timeout in place, or never.
2. Whether props the war's soldiers can break (`prop_physics` with health) are `avoid_pass` at
   most: a soldier shoots through.
3. The factor curve for `NARROWED`, by centre-space width.
4. **The goal pocket.** A goal behind a prop in an area reached by another link is still routed
   to by that area, and the walker meets the prop inside it; marking the area closed instead
   would refuse goals on its open side. Phase 1 counts it (the gate); only a cut says it.
5. A prop on a ladder's top or bottom area, or across a sprint jump's take-off, and whether its
   verdict reaches those links (they have no shared edge: the nearest-point side of §3).
