# NavGen+ obstacles: physics props on the nav mesh

**Status: phase 1 under way (2026-12-06): `navgenplus.cells` moved out of `holes`, its plans
unchanged; the live checks (§3) answered, nav blockers included; §3 revised four times after review: the silhouette clipped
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
| `CNavArea:IsBlocked` | read by base_nextbot2's route record (`sv_locomotion.lua:206`) and Wetsands' `ClosedFor` (`features/npc/sv_blockers.lua:307`). **Written by four, none owning it**: the engine's own hull test (an area under a solid brush entity, set again each time the entity is made), the map's `func_nav_blocker`s (on GMod they block no route, the engine's own search included, and *clear* the flag on their areas each time they spawn, §3), Wetsands' `RefreshBlockers` (`MarkAsUnblocked` on every area under a `func_door`, each refresh, `:200`), and NavGen+ if it writes it | area, per team |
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
components its side's free cells touch, none when its side is covered. A link is named by its
neighbour and how it is crossed (the engine's `NavTraverseType`: an edge's direction, a ladder
up or down, a jump), so two links between the same two areas, the floor and a ladder, are two.
`JudgeFloor` gives, per area, `links` (link → components), `ComponentAt (x, y)` → the component of the cell
under a position, and `width` (the narrowest centre-space bottleneck between two joined
links: a cell's width is the shorter of its free runs along its row and its column, counted in
cells, the area's edge ending a run as a prop does, so a straight gap of any number of cells,
odd or even, is that many wide; capped at twice its distance to the nearest covered cell, so a
neck between two corners is read within two steps of it, a bound measured on random necks and
held by a test, not proven; the width is the widest path's narrowest cell, review of #36) for
the steering price. A link's key is a whole number, `Link (neighbour, how)`, so no string reaches
navsearch's native twin.

A position in a covered cell has no component of its own: a bot touching a crate stands on the
inflated silhouette's edge, and one standing on top of a crate is inside it. So:

- **a start with no component** leaves its area by any link (it is where it is, and the walker
  steers off the prop; refusing it every link traps it);
- **a goal with no component** takes the component nearest it within the area, by cell
  distance; in an area with none (wholly covered), it is refused.

One rule then covers every case the first two drafts split apart, the severed corridor, the
plugged doorway, the one-link room, the pocket and the partition: **a route enters and leaves
an area by links of one component; in its start's area it leaves by its start's component;
in its goal's area it enters by its goal's.** A bot standing in a severed corridor's west half
still walks out west; a goal behind a crate in a room's only doorway is refused; a route through
an area two passages share takes the passage its entry is on. (The first draft's "uncrossable
both ways" trapped the first and admitted the second; review, 2026-12-06.)

What crosses a seam is plain data: `told.parts` is area id → `{ links = { [link] = { component,
... } } }`, and the caller resolves a search's start's and goal's components with `At` before it
searches (`told.from`, `told.to`: a component, or `ANY` for a start with none; navsearch takes
them as `New`'s `ends`, since a held `Told` serves many searches). No function crosses into a
native twin. A link's key names it from the judged area's side: a link out of an area is
`Link (to, how)`, and the way in from another area is named by the way back, `Link (from, the
reverse of how)`, whether or not the mesh lays that way (a drop in is named by the side it lands
on), so the two directions of a two-way link share one key and one side. `Link` is navsearch's
(`wetsands.navsearch.Link`); `navgenplus.obstruction.Link` is the same function.

Where the rule is applied:

- **navsearch** (`wetsands.navsearch`, `graph.pathfinder`'s A*, the project's own, Lua and
  native): exact. Each face, said:
  - The mesh lays each link with how it is crossed (`Link (from, to, distance, rise, how)`,
    `Ladder (from, to, length, how)`), so the floor and a ladder between two areas are two links
    (the mesh refused the second before). Two links from one state to another are priced each,
    the cheaper taken; the Lua twin's neighbour list and the native's are one per state, in link
    order, so both push the same entries in the same order.
  - `New` (a search) runs on (area, component) states where `told.parts` names an area and on
    areas elsewhere; a judged area's state is reached by a link of that component and leaves by
    one; its start and goal states are `ends.from` and `ends.to`, refused where their area is not
    judged and required where it is (`ANY` refused for a goal). A start on `ANY` in the goal's
    area has arrived. A judged area adds a state a component, nothing else.
  - `Route ()` returns areas as it does today: a state is left by a link, so two states of one
    area never follow each other, and the route's areas are its states' areas in order. The
    search answers by area (`parent`, `closest`, `CostSoFar`, `Route (last)`): an area's state is
    the goal's for the goal's area once reached, else its cheapest reached, of two as cheap the
    lower component.
  - `Distances` ignores `parts`, and says so in its header: the rooms and the incursion read it
    once, at a round's start, before any prop has settled, and a distance over the open mesh is
    what they want of the map's shape.
  - `Told` holds `parts` with the rest of what a team knows, checked against the mesh's links
    once: a key no link of the area's bears out, out or in, is refused, as `uncrossable`'s are;
    so is a judged area that leaves a link of its own, out or in, unnamed, and a component that
    is not a whole number from 1.
  - `Calculator` (the cost a Lua-priced `Path:Compute` takes) refuses a `Told` with parts for
    now (step 3): the rule below needs `fromArea`'s parent and how it was reached, and the check
    on the finished route is its caller's. Step 4 writes the rule once for NextBot2's cost; the
    calculator takes it then, or keeps refusing, so a Wetsands NPC never routes past a prop
    unjudged.
- **NextBot2** (`engine.ComputePath`): not its own search. It hands the engine's
  `Path::Compute` (`NavAreaBuildPath`) an `IPathCost` of ours (`path_compute.rs`), and the
  engine keeps one parent an area, so (area, component) states cannot be searched in it. The
  cost is asked `(area, fromArea)`; the rule is put to it with more facts: the compute's spec
  carries `told.from` and `told.to` (it is built per compute, `sv_locomotion.lua:259`), and the
  cost reads `fromArea`'s own parent in the search and how it was reached (`CNavArea`'s
  `m_parent` and `m_parentHow`, found as `area_layout.rs` finds `m_costSoFar`; unverified until
  the binary finds them), so the link X was entered by is known even where two areas share two
  links. A step from X into B is refused when the link X was entered by and the link X → B share
  no component of X (X the start's area: `told.from`), or when B is the goal's area and X → B is
  not of `told.to`.
  - **Refusing a step is not enough to be sound.** The engine re-parents an area whenever a
    cheaper way to it turns up, and reads the route from the parents as they stand at the end.
    B can be reached through X while X's parent is P (legal), X be re-parented later to a
    cheaper P′ (the step X → B now illegal), and B keep X: the route comes out P′ → X → B,
    across the parted area. A* promises no re-parenting after expansion only when no step costs
    less than its distance, and `prefer_pass` divides a step's cost by its factor
    (`annotations.lua:7`). So the finished route is checked: each judged area on it is walked,
    its entry and exit links against the rule. A route that breaks it is searched again with
    the offending step refused outright for that compute (at most `RECHECKS`, 3; past them,
    refused). **Sound only with that check.** The refusal is itself a cost: the refused step
    may be legal by another entry the search would have found, so a recheck can refuse a
    reachable goal. The bench counts the pairs that reach a recheck, and those a recheck refuses
    that navsearch routes.
  - **Incomplete**: an area reached first by an entry whose component does not lead on keeps
    that parent, and a legal route by its other entry is not tried, so a reachable goal may be
    refused or reached the long way. The gate counts exactly that.

### Blocks, owned (`BlockCovered`)

The engine's flag has other writers (§1): Wetsands' door refresh clears it under every door,
and the round's `game.CleanUpMap` leaves a Lua block standing (§3's live checks). With routes by
component, NavGen+ needs no area blocked: a wholly covered area has no link with a component,
so no route enters it. Still:

- NavGen+ keeps, per area, the set of props over it and the judgement their union gives; a
  change of the set (a settle, a wake, an `EntityRemoved`, which `CleanUpMap` runs for each prop
  it sweeps) judges the area again, and only a changed judgement is told;
- what a judgement does to routes is the host's (`navgenplus.host`'s new `AreaObstructed
  (id, judgement)`). A host without the component seam (a mode on GMod's own NextBots) may mark the
  engine's flag for a wholly covered area only. That flag is one bit with no owner, and on a
  map with `func_nav_blocker`s it is wiped under them at every cleanup (§3). So the default
  host keeps its own set of the areas it blocked, clears only those, and blocks none under a
  `func_nav_blocker` (an area with `NAV_MESH_NAV_BLOCKER`, 0x80000000, or under one's box): a
  `BlockNav` the map's I/O fires mid-round would clear the block while the prop still stands, and
  nothing tells us. A crate there gets no flag under the default host, a gap it says at load. It
  sets nothing again after a cleanup: off a blocker a block outlives one (measured), under one
  none is made, and a cleanup sweeps the props with `EntityRemoved` first, which takes ours back.
  Wetsands never writes the flag.

### The modules (NavGen+, on foundation alone)

| Module | Kind | What |
|---|---|---|
| `navgenplus.cells` | planner | done: `New (lo, cols, rows, step, sample)` → a grid (`sample (x, y, c, r)` → the floor's height or nil); `Get`, `CellCentre`, `Each`, `Count`, `FloodFrom (starts)`, `LargestRectangle`, `FitPlane (c0, r0, c1, r1)` (a full rectangle only), `CoverRectangles (spike)` |
| `navgenplus.convex_silhouette` | planner | done: `Of (convexes, matrix, floor, slab, half)` → a list of convex polygons on the ground, one a convex that reaches the slab (empty for none): clipped to `slab` (`{ low, high }` above `floor`), hulled per convex, inflated by `half` as the square's Minkowski sum |
| `navgenplus.obstruction` | planner | done: `CoverCells (grid, polygons)` → the raster; `JudgeFloor (area, free, links)` → `{ components, links (link → components), width, ComponentAt (x, y) → component or nil, NearestComponent (x, y) → component or nil }`: `free` the area's raster (from the silhouette's polygons; the bench's traced raster is judged the same way, §5.1), its components, the link sides; `ToldParts (judgements)` → `told.parts`, plain data |
| `navgenplus.mesh.obstacles` | GMod | the props over each area, kept by entity, polled on a timer (`mp_nav_obstacle_poll`), judged when one settles (`PhysObj:IsAsleep` or motion off) and again when it wakes or goes (`EntityRemoved`); tells the host's `AreaObstructed` and runs `NavGenPlusObstructed (id, judgement)` on each change |
| `navgenplus.convars` | GMod | `OBSTACLES` (on/off), `OBSTACLE_MASS` (lighter props pass: walkers push them), `OBSTACLE_POLL`, `OBSTACLE_STEP` (the raster's spacing, 8) |

Which props count: `prop_physics*` and what the host names (`navgenplus.host`'s new `IsObstacle
(ent)` → whether it counts, so a mode keeps its payload cart and held props out), over
`OBSTACLE_MASS`, not held by a player.

### The host, and the seams it needs

WetSands' `gamemode/sv_nav.lua` answers `IsObstacle` and `AreaObstructed`, keeps the judgements, and
hands each search `told.parts` (plain data, §3) beside `closed`, with `told.from` and `told.to`
resolved from the search's start and goal by `At` and `Nearest`:

- **navsearch** (foundation): its faces as §3 says. Lua twin and native held by the same tests,
  `foundation_twin_parity_test.lua` updated.
- **NextBot2** (nextsoldier): annotations' told gains `parts`, `from` and `to`; the native spec
  carries them; both path-cost binds (`path_cost_bind.rs:590`, `path_compute_bind.rs:358`)
  refuse a step by §3's rule, reading `fromArea`'s parent and how it was reached; the finished
  route is checked and searched again as §3 says. If the binary finds no offset for the parent,
  the rule falls back to the start's and the goal's areas alone, plus the check on the
  finished route (still sound, by the check; blind to transit while searching), and says so at
  load.
- `width` becomes `avoid_pass` on the area, its factor rising as the width falls (§5).
  A judgement with every link of one component and a width past the walker's own is dropped
  by name (`navgenplus:<id>`).
- **With the map's own nav entities.** A map's `func_nav_avoid` and `func_nav_prefer` enter no
  cost of ours: NextBot2's and navsearch's costs read no `func_nav_cost` multiplier
  (`wetsands/path/tfbot.lua:9`, `nav-annotations-plan.md` §1; the native costs read none), so
  on an MvM map the obstacle's `avoid_pass` meets only annotations. Their factors multiply on an
  area (`annotations.lua:206`): the obstacle's `avoid_pass` on an area a drop prefers by as much
  cancels to 1, and the narrowing no longer steers. That is a preference lost, not soundness: the
  components refuse what is impassable, whatever the factors. A closed area drops its factors
  (`:212`), so `no_pass` wins over both.
- **`func_nav_prerequisite`** (mannhattan's 12, NextBot2's own entity: a `must_pass` over its
  volume's areas, its centre a waypoint, `sv_locomotion.lua:445`). A leg to the waypoint is a
  compute whose goal is that point, so `told.to` is the component nearest it within its area
  (the goal rule above). Where that area is wholly covered, the leg's goal is the nearest free
  cell in any area of the volume instead, since a bot passes it within its radius. Where every
  area of the volume is wholly covered, no route goes through it: the prerequisite is counted
  visited, and the host is told once by name; a bot does not stand forever before a crate.
- Wetsands writes no engine flag: a wholly covered area has no link with a component, so no
  route enters it, and `sv_blockers` is left as it is.

NavGen+ reads nothing of NextBot2 and NextBot2 nothing of NavGen+; the host alone knows both.

### The order of the work, across repositories

PR #34 holds this plan and `navgenplus.cells`; it is merged before the modules start, so each
step below is a PR of its own, one module and its tests, and each lands with, in jaycemod, the
pin bump that takes it. PR #35 (foundation's pin, to a commit that exists) merges first or with
#34: step 3 needs a foundation pin that can be checked out.

1. `navgenplus.obstruction` (jaycemod): pure Lua on `cells`, a raster in, components, link →
   components, `width`, `ComponentAt`, `NearestComponent`, `ToldParts` out; fed hand-made rasters, no GMod, no
   silhouette. Everything else reads it, so it goes first and alone.
2. `navgenplus.convex_silhouette` (jaycemod): clip, hull per convex, the square's Minkowski sum; one
   fixture built from the real `wood_crate001a` convex the trace probe read (36 points), so a
   test stands on the engine's data and not only on boxes.
3. navsearch's (area, component) states (foundation: Lua twin, native twin, the same tests in
   both passes, twin parity), then jaycemod's pin bump. Done: the mesh's links carry how they
   are crossed, which `sv_routes.lua`'s snapshot and the live-check probe lay side by side.
4. NextBot2 (nextsoldier): `parts`, `from`, `to` in annotations and the spec, both binds, the
   parent and `m_parentHow` read, the check on the finished route; the fallback when the
   offsets are not found, stated at load and tested. Then, live: the binary's reading of
   `m_parent` and `m_parentHow` for each area of a finished route against Lua's
   `CNavArea:GetParent ()` and `GetParentHow ()` read after the same compute, on a map whose
   areas share two links (a pair beside a ladder or a drop); one disagreement and the offsets are
   not taken.
   Done, by another road: the rule reads the parent through the area's own Lua methods
   (`GetParent`, `GetParentHow`), in the Lua twin (`sv_model.lua`'s `PricedInLua`, the default
   cost on every build) and in the native `path_cost` alike, only for a move out of a judged
   area or into the judged goal's, so no offset is read and none is unverified.
   `engine.ComputePath`, whose search hands no area as a Lua value, refuses a spec with parts,
   and `ComputePath` (`sv_locomotion.lua`) gives such a compute to the cost instead: the
   win64-only fast path is given up wherever parts are told. Reading `m_parent` as a field is
   left until a bench says the Lua price costs too much; the server.dll whose bytes it would be
   found in is not in this container. The finished route is checked (`RouteBreak`) and searched
   again (`Checked`, `RECHECKS`); the known incompleteness is held by
   `tests/nextsoldier_path_parts_test.lua` (a cheaper ladder whose foot leads nowhere), and a
   prefer_pass re-parenting a judged area under a simulated `NavAreaBuildPath` (its own search,
   one parent an area, closed areas reopened) is caught by the check and searched again.
5. `navgenplus.mesh.obstacles` and the host (jaycemod and sandcastle), then the live check on
   the dev server with `dev.reload` and a saved scenario, returned as data.
   Done, with these departures. The judging is a pure planner, `navgenplus.obstacles` (an area
   as plain data, its link sides from its ways out and in, the floor under each point of a prop
   from the area's plane, a tracker of props over areas that tells a judgement only when it
   changes: its cells, components, links or width),
   under a thin `navgenplus.mesh.obstacles` on GMod. `IsObstacle` and `AreaObstructed` are
   optional host methods: a host without them gets the class rule and `BlockCovered`, the default host's owned
   flag, so a host written before this step still installs. "Wholly covered" means no free
   floor at all, not every link covered: an area whose one link a prop covers is still floor a
   route may end on, and is not blocked. A key two ways share (a jump each way) is judged by
   both sides (`obstruction.JudgeFloor` takes a list). The width becomes `avoid_pass` by
   `PassFactor` in `sv_nav_obstacles.lua`, 1.05 to 8 as the centre-space width falls from the
   walker's own to none: a first answer to §5's open item 5, not a measured one.
   `func_nav_prerequisite` (a covered waypoint's nearest free cell, a covered volume counted
   visited) is not done: it is NextBot2's waypoint logic, not the host's, and is left for a
   step of its own. Live, on GMod's Linux server (`gm_construct`): a `wood_crate001a` dropped
   on a 100 by 125 area was judged within a second of settling (one component, width 16, an
   `avoid_pass` of 4.5 named `navgenplus:592`, the parts on the annotator, the hook told once),
   and its removal cleared all of it. The map's own couch beside a ladder's foot read as
   covering the ladder: the grid dropped a cell whose centre lay past an extent that is no whole
   number of steps, so a side on the far edge met no cell. Fixed (the grid rounded to the
   extent, every centre in it) and pinned by a test.
6. The bench and the gate, as an experiment with its scripts and README.
   Done: `.workbench/experiments/navgenplus-obstacle-gate/`, whose README holds the counts. On
   gm_construct, ctf_2fort and cp_dustbowl (not `dev_nb2_lake`, not compiled on the Linux
   server), seeds 1 and 2, 40 props a run dropped by a seeded draw on narrow areas: 1 pair
   wrong of 1198 counted in the gate's draw (0.08 %), and 0 of 598 in a stratum drawn beside
   the areas the props cut, where the one parent an area is put to the test. The one wrong
   pair is the incompleteness itself: an area of two components entered cheaper by the one
   the route cannot leave by. The traced raster (§5.1) is traced against physics props only:
   with the world in it, the map's walls read as disagreements and left out two thirds of
   ctf_2fort's pairs. The first runs found three gaps in step 4's rule, each the engine's
   rule short of navsearch's definitions, fixed in both twins with a test first: an ANY start
   left by any link (it was sealed in an area a prop wholly covers); no entry into a judged
   area by a covered link (it claimed the area as its parent and left it no way on); and
   `Path::Compute`'s trivial path, crossed `NUM_TRAVERSE_TYPES`, a break that stands (it
   raised). Not measured: the stuck recoveries of bots walking the routes, and the win64
   natives' times.
   After the gate, the review of step 5 folded in, none of it touching the bench's counts (the
   bench builds its own parts and dropped no prop without a mesh):
   - **Every move is named.** A key an area's judgement does not name reads as covered, so a
     way in the judging missed was a way no route could take. gm_construct's ladder is listed
     by its foot (2229) and not by the area at its head (2269), and the engine climbs it all
     the same; the climb up into 2269 went unnamed. The ladders are now indexed by both their
     ends, whichever lists them (`mesh.obstacles`' `Ladders`, made once and made again when
     the links' hook runs, which NavGen+ now runs for a ladder built too). A probe over every
     move into every area (`naming.lua`): 0 unnamed of 12355 on gm_construct, 4271 on
     ctf_2fort, 10245 on cp_dustbowl. Sprint jumps are side connections, named like any.
   - **A prop with no mesh** (`GetMeshConvexes` empty: a sphere's physics) is not judged and
     does not stop the poll; it was taken for settled and judged as nothing. Its floor is read
     under its box's centre (`WorldSpaceCenter`), not its model's origin.
   - **The annotator is handed its parts once a tick**, however many areas were judged in it
     (`sv_nav_obstacles.lua`'s `FlushChanged`, deferred by the host's `runLater`), not once an area.
   - **The start takes the nearest component**, as the host's `component` does for the goal
     (WetSands: the one under the position, else the nearest), ANY only where the area is
     wholly covered. A bot pressed against a prop is on the free floor beside it.
   - **The width is good to about two steps**: a cell's width is capped at twice its distance
     to the nearest covered cell, so a neck between corners closer than two steps reads
     narrower than it is. `avoid_pass` priced in neither search on the bench, so the gate
     measures the parts' rule alone; how much `avoid_pass` moves routes is not measured.
   - **Denser, at the reviewer's asking**: 150 props asked a run (131 placed on gm_construct,
     which has no more narrow areas), seeds 1 and 2, the three maps: 4 wrong of 1192 in the
     gate's draw (0.34 %), 0 of 599 in the cut stratum, the worst run 3 of 200 (1.5 %), no
     route through the props. Rising with density, as expected, and under the line. Both
     seeds were run again on the silhouette's fixes (seed 1 86c809c7, seed 2 9f8ee460); the
     first runs had 1 of 1199, 4 of 1194 and 2 of 596 in the cut stratum.
   - **`avoid_pass` kept tame until it is measured**: `PassFactor (passWidth, walkerWidth, cellStep)` is at most
     `TAME_FACTOR` (1.5) while the passage is a judging cell (`mp_nav_obstacle_step`) wide or
     wider, and rises toward 8 only below one cell. The live crate's 48-unit gap had been 4.5.
   - **What the gate did not run**: the production chain (the annotator's told, `BriefBot`,
     `PathParts`, `PathCostSpec`, the host, the native cost): the bench built the spec by
     hand on a stock `base_nextbot`. Starts and goals were area centres. Both are in the
     README's "not measured".
7. Phase 2, only if the gate says so (§4).
   The gate recommends shelving it (above, and at the densest the maps allow, the
   experiment's README); whether it is shelved is John's call. §4 stays the plan if a denser
   map, the production chain on the win64 server, or the stuck recoveries show otherwise.

2 and 3 need nothing of each other and follow 1 in either order; 4 needs 1's shape; 5 needs 1
to 4; 6 needs 5.

### Tests, written first (`check_lua.sh navgenplus`; `foundation` for navsearch; `nextsoldier` for the told; `ws` for the host)

- `navgenplus_cells_test.lua`: done (18 cases), `holes`' plans unchanged through it.
- `navgenplus_convex_silhouette_test.lua`: a 40 box on the floor → its footprint grown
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
  components; a polygon wholly outside the area → one component; a position in a covered cell
  → `At` nil, `Nearest` the component nearest it; a wholly covered area → `Nearest` nil; a link
  whose side touches two components → both; two links between the same two areas (an edge and
  a ladder) → each its own components; `ToldParts` → plain data (no function in it).
- `wetsands_navsearch_test.lua`, both passes: a route across a severed corridor refused; one
  starting in its west half to the west found, to the east refused; a goal behind the plugged
  doorway refused, one on its open side found; across a parted area, the passage its entry is
  on taken; a start with no component (`ANY`) leaves by any link; two links between the same
  two areas, one of them severed, routed by the other; `Distances` unchanged by `parts`; a
  `parts` naming a link the mesh lacks refused by `Told`; with no `parts`, every route as today.
- `nextbot2_world_annotations_test.lua` and the native pass: the same cases through the cost; a
  case where the engine's one parent an area refuses a legal route, named as the known
  incompleteness, its answer held so a change to it is seen; a preferred area that re-parents
  a judged one after a step out of it was priced, the finished route caught by the check and
  searched again, on a real layout: mannhattan's areas under a `func_nav_prefer` beside a
  doorway, the prefer given as a `prefer_pass` drop (the map's entity steers no cost of ours, so
  a drop is the only way the re-parenting arises today), a crate across the doorway; the
  obstacle's `avoid_pass` and a `prefer_pass` on one area, their product; a prerequisite whose
  centre area is covered (the nearest free cell of its volume), and one whose volume is (counted
  visited, told once); the check giving up past `RECHECKS`; the fallback without the
  parent's offset, still refusing a route across a parted area by the check.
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
`koth_sawmill_event` (two, every team, active from the start, unnamed) and `pl_patagonia` (one,
the same), and on `mvm_decoy` for a wave:

- On GMod a `func_nav_blocker` blocks no team: its `BlockNav` sets `NAV_MESH_NAV_BLOCKER` on its
  areas, `IsBlocked` stays false for any team and each one, and a block already there, ours
  included, is cleared. Bound to RED alone, the same. It fires `BlockNav` as it spawns, so the
  round's start and every `CleanUpMap` clear every block under every blocker. `UnblockNav`,
  `Disable` and `Enable` leave ours. Why is unknown. The engine's own search agrees
  (`probe_blocker_route.lua`, on `koth_sawmill_event` and `pl_patagonia`): a default
  `Path:Compute` from beside each of the three blockers to its largest area goes in by the same
  segments with the blocker on, off and on again, and stops short of the same area under a Lua
  `MarkAsBlocked` (the control).
- So "a block is cleared by its owner or never" (point 2 above) holds only off a blocker's areas: there, a
  block lasted 170 s through a wave, cleanups and a round restart. Under a blocker it lasts until
  the next cleanup; under a door in Wetsands, until the next refresh (measured: cleared).
- The engine's own blocks (an area under a `func_respawnroomvisualizer`) stay cleared from Lua
  until a cleanup makes the entity anew, then come back within 5 s.
- The per-team question has no answer on GMod: no blocker blocks a team. `MarkAsBlocked ()` with
  no argument blocks both (team 2 and 3 read blocked).
- A settled crate blocks no area to the engine, under a blocker or a `func_nav_prefer`.

None of it touches Wetsands' design (it writes no flag; that `sv_blockers` gets nothing from a
map's blockers is Wetsands' own, apart from this plan). The default host's rule changed (§3,
blocks owned): none under a blocker, and none set again after a cleanup.

Asked since (2026-12-06, `probe_trace.lua`): the walker's standing trace (`smooth.lua:89`, the
host's solid mask, no filter) does meet a settled crate. Over its centre the floor trace lands
on its top, 40 above; 24 out the body hits it; 40 out it is free. Half-widths 20 and 16 make 36,
so the trace draws the inflated silhouette itself (§5.1).

### Measured, the gate to phase 2

What the gate decides: whether the engine's borrowed search, with phase 1's rule and check, gets
enough routes wrong to need a remedy, and which. A prop that has not settled, a light one, or the
raster's quantisation are no remedy's to mend (a cut is made from the same raster, and navsearch
reads it too), so they are counted apart, to tune phase 1.

A bench on `dev_nb2_lake`, its props placed by a saved scenario (`scenario_save`) so runs
repeat, props dropped across corridors, doorways and merged areas:

- **Pairs sampled across the map**: 200 (start area, goal area) pairs drawn with a seeded
  random source from the areas in one connected piece of the mesh, kept when navsearch's control
  route (no `parts`) passes through or ends in a judged area, so a pair the props cut off
  entirely, with no route by `parts` to keep it by, is counted; not chosen by hand past the props.
- **Both searches, twice**: each pair routed by navsearch (exact) and by `engine.ComputePath`
  (sound by its check, incomplete), with `parts` and again with none (the control run).
- **Wrong**: with `parts`, the engine refuses a pair navsearch routes, or its route costs more
  than 1.25 times navsearch's; and the same pair is not already so in the control run (the two
  searches' own differences are not phase 1's).
- **Counted only where the rasters agree**: a pair whose route touches a judged area where the
  silhouette's components and the traces' differ (§5.1) is left out of the count and listed:
  there navsearch, the reference, reads a wrong raster too.

A remedy is chosen if more than **2 %** of the pairs counted are wrong (and at least 5). Else
phase 2 is shelved, and the counts are kept in the experiment's README as the reason.

**Which remedy.** Two mend the engine's incompleteness, and the evidence picks:

- **Route NextBots by navsearch**, the way bot players already walk routes planned outside the
  engine (`nextbot2.locomotion.nav_route` on `graph.pathfinder`, followed by `path_delegate`),
  and have the binary build the engine's `Path` from navsearch's route. No id
  is remapped, no area is destroyed under a route, the mesh stays as the round found it. It
  needs the binary to fill a `Path`'s segments from a list of areas (a live question, asked
  first: whether a `Path` filled so is followed as one `Path::Compute` made) and navsearch's
  search to cost no more than the engine's at the bench's pairs (its time a search, measured).
- **Cut the mesh** (§4): chosen only if the `Path` cannot be filled from outside, or navsearch's
  searches cost too much for every NextBot's repaths, and only if GMod's `Path` survives an area
  destroyed under it (§4's question; a crash rules the cut out, and the navsearch route is then
  the remedy whatever its cost).

The bench's README states the gate's result, the counts, the time a search of each, and which
remedy the evidence picks.

Counted apart: the silhouette against the traces (§5.1), per judged area, the cells they
disagree on and whether the components differ; and, each with its cause (the prop not asleep,
under `OBSTACLE_MASS`, a stuck within a cell of a passage judged open, other), the stuck
recoveries of bots walking the engine's routes, which say whether `OBSTACLE_STEP` and the mass
floor are right, not whether to remedy.

## 4. Phase 2: cut

Only past the gate, and only if it picks the cut over routing by navsearch (§3). Its target is
what the engine's search cannot do with phase 1's states: an area cut along its components
becomes areas the engine's one parent each serves exactly. Its two questions are asked live
before its plan is written in detail: which ids a `SplitEdit` leaves, and whether GMod's `Path`
survives an area destroyed under it (a crash ends the cut). What it adds:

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
   `navgenplus.convex_silhouette` makes the judgement (pure Lua, tested on geometry), and the bench
   samples **the whole judged area**, every cell, by the walker's traces (a floor off the
   area's plane by more than a step counted covered). Its filter admits the world and the
   area's judged props and nothing else: players, bots and NPCs, closed doors (`func_door*`,
   `prop_door_rotating`), breakables (`func_breakable*`, `prop_physics` with health not judged)
   and vehicles are passed through, since a closed door across a link side would otherwise give
   that link no component. Counted per judged area: the cells the two disagree on, and whether
   they give the area different components. A disagreement on components is a silhouette bug,
   or the centre-space assumption failing (5.2); it is reported with the area, and the gate
   leaves the area out of its count (§3).
2. **Centre-space is assumed** by the silhouette. It holds for generated meshes and for NavGen+'s
   own repairs, which trace the walker's hull; a hand-edited mesh laid flush to its walls makes a
   passage of one cell beside a wall false. The traced check samples the whole area and
   measures the walls, so the bench finds where it fails.
3. Whether a thrown or rolling prop that never sleeps (a barrel on a slope) is judged by a
   timeout in place, or never.
4. Whether props the war's soldiers can break (`prop_physics` with health) are `avoid_pass` at
   most: a soldier shoots through.
5. The factor curve for `width`, by centre-space width.
6. A prop on a ladder's top or bottom area, or across a sprint jump's take-off, and whether its
   judgement reaches those links (they have no shared edge: the nearest-point side of §3).
