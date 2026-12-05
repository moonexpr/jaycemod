# NavGen+ obstacles: physics props on the nav mesh

**Status: phase 1 under way (2026-12-05): `navgenplus.cells` moved out of `holes`, its plans unchanged; the live checks (§3) answered: all three hold.** Two phases: phase 1 judges each settled physics prop's
silhouette against the areas under it and tells the routes, the mesh untouched; phase 2 cuts the
mesh round it, only if phase 1's live check shows routes still failing where an area is open on
paper and blocked in fact.

**Goal (the operator, 2026-12-05):** "silhouette cutting for navgenplus ... cutting would allow
us to change the mesh based on havok physics objects." Both phases, the second gated on the
first.

## 1. What there is today

| Seam | What it gives | Granularity |
|---|---|---|
| `navgenplus.holes` (`Free`, `Largest`, `Plane`, `Rectangles`) | a box sampled every `STEP` by the walker's traces, its free cells cut into the largest rectangles, each on its floor's plane | cells of 8 |
| `navgenplus.mesh.smooth` | areas made, removed, re-cornered and linked from Lua, then `navmesh.Save ()` | area |
| `navgenplus.clearance` | whether a hull fits an area and crosses a link, traced and kept | area, link |
| `nextbot2.world.annotations` | `no_pass`, `avoid_pass` on given `areas` (a drop takes `areas` in place of a radius) | area |
| `CNavArea:IsBlocked` | read by base_nextbot2's route record (`sv_locomotion.lua:206`) | area |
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

What cutting gives that blocking does not is the answer to *whether a walker still fits past the
prop*. Phase 1 answers that with the same geometry and no change to the mesh's ids.

## 3. Phase 1: judged, the mesh untouched

### The modules (NavGen+, on foundation alone)

| Module | Kind | What |
|---|---|---|
| `navgenplus.cells` | planner | `holes`' raster, moved out whole: `New (lo, hi, step)` → a grid; `Mark (fn)`, `Flood (from, admit)`, `Rectangles ()` (the largest first), `Plane`. `holes` reads it; its tests hold the move |
| `navgenplus.silhouette` | planner | `Of (convexes, matrix, floor, band, inflate)` → a convex polygon on the ground (or nil): the convexes' points put in the world, only those within `band` (`STEP_HEIGHT` to the walker's height) above `floor`, their hull taken, grown by `inflate` (the walker's half-width) |
| `navgenplus.obstruction` | planner | `Judge (area, polygons, links, step)` → `OPEN`, `NARROWED` (its narrowest free passage between linked sides) or `SEVERED` (two linked sides no longer joined by free cells), per area; a link side is the edge the area shares with a linked area |
| `navgenplus.mesh.obstacles` | GMod | the props judged: kept by entity, polled on a timer (`mp_nav_obstacle_poll`), judged when one settles (`PhysObj:IsAsleep` or motion off) and cleared when it wakes or goes; `CNavArea:MarkAsBlocked` for `SEVERED`; runs the hook `NavGenPlusObstructed (id, verdict, width)` on each change |
| `navgenplus.convars` | GMod | `OBSTACLES` (on/off), `OBSTACLE_MASS` (lighter props pass: walkers push them), `OBSTACLE_POLL`, `OBSTACLE_STEP` (the raster's spacing, 8) |

Which props count: `prop_physics*` and what the host names (`navgenplus.host`'s new `Obstacle
(ent)` → whether it counts, so a mode keeps its payload cart and held props out), over
`OBSTACLE_MASS`, not held by a player.

### The host

WetSands' `gamemode/sv_nav.lua` answers `Obstacle` and turns `NavGenPlusObstructed` into
annotations, as it passes `NavGenPlusLinked` on as `NavLinked`: `SEVERED` → `no_pass`,
`NARROWED` under the walker's width → `no_pass`, else `avoid_pass` with a factor rising as the
passage narrows; `OPEN` removes the drop by name (`navgenplus:<id>`). NavGen+ reads nothing of
NextBot2 and NextBot2 nothing of NavGen+; the host alone knows both.

### Tests, written first (`check_lua.sh navgenplus`, and `nextsoldier` for the host)

- `navgenplus_cells_test.lua`: `holes`' cases unchanged through `cells`; a grid of one cell; a
  flood that starts on a marked cell reaches nothing.
- `navgenplus_silhouette_test.lua`: a box on the floor → its footprint grown by `inflate`; the
  same box rotated 45° → the rotated square, not its bounding box; a plank lying flat under
  `STEP_HEIGHT` → nil; a shelf wholly above the walker → nil; a box sunk half into the floor →
  the part in the band; no convexes → nil.
- `navgenplus_obstruction_test.lua`: no polygon → `OPEN`; a crate in a corner of a 400 area with
  its links on the far sides → `OPEN`; a crate across a corridor's middle, links at its ends →
  `SEVERED`; the same leaving a gap the walker's width → `NARROWED` with that width; a polygon
  wholly outside the area → `OPEN`; an area with one link → never `SEVERED` (nothing to join).
- `navgenplus_mesh_test.lua`: with fakes, a prop settling over an area runs the hook once and
  blocks it; waking clears both; a prop removed clears both; a prop under `OBSTACLE_MASS` and a
  held one are never judged; a second settle in the same place runs no hook.

### On the live server (the first thing, before any code)

Answered on GMod's Linux server in Docker, 2026-12-05 (`.workbench/experiments/navgenplus-obstacle-api/`):
(1) `MarkAsBlocked ()` and `MarkAsUnblocked ()`, no arguments needed; (2) a block held 65 s; (3) the
convexes come as triangle soups of local-space `{ pos }`s, and a dropped crate sleeps within 2 s.
The questions were:

1. Whether GMod's Lua has `CNavArea:MarkAsBlocked` and an unblock, and what arguments each takes.
2. Whether a block set from Lua stays across the engine's `UpdateBlockedAreas`, or is cleared by
   its own trace over the area.
3. `PhysObj:GetMeshConvexes` (local-space points per convex) and `IsAsleep` on a settled prop.

If (1) or (2) fails, `SEVERED` goes through the annotations alone, and NavGen+ blocks nothing.

### Measured, the gate to phase 2

A bench on `dev_nb2_lake` with props dropped across its corridors and doorways: bots routed to
goals beyond them, counting repaths and stuck recoveries in areas judged `NARROWED` or `OPEN`
with a prop on them. Phase 2 goes ahead only if those count well above the same routes with no
props.

## 4. Phase 2: cut

Only past the gate. What it adds:

- **`navgenplus.cut`** (planner): an area minus its polygons → the rectangles to keep
  (`cells.Rectangles`, each on its floor's plane), their links to each other and to the area's
  neighbours, and the original kept as a record (corners, attributes, links one way and both,
  ladders, place, sprint jumps) for `Restore`.
- **The engine's split and merge.** `SplitEdit` and `MergeEdit` keep an area's links as Lua's
  make-and-remove does not; neither is exposed. NextBot2's binary finds them as `area_layout.rs`
  finds `GetCostSoFar` (through `nav_split`'s and `nav_merge`'s command code) and publishes them
  on GMod's `navmesh`, as it publishes `LaySprintJump`; NavGen+ uses them when present and
  `smooth`'s Lua way when not.
- **Ids remapped in the open.** `NavGenPlusCutting (ids)` before (every holder of a route through
  them invalidates it before the areas go), then `NavGenPlusCut (map)`, old id → new
  ids, after; rooms, incursion, intel, hazards, navsearch's snapshot, the sprint jumps and the
  annotations each answer it, or are refused at load as not answering (a test names each).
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
3. The factor curve for `NARROWED`.
