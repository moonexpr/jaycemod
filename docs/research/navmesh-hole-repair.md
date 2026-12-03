# Nav mesh coverage holes beside obstacles: prior art and a repair that fits our API

The question: GMod's nav generator sometimes leaves no area in a walkable strip
(about 48 units) beside a pillar, so the two sides connect only across a 25x25
area on the pillar top (z=128), which a bot's path cost refuses. How do papers
and engines avoid or repair such holes, and which of their ideas work when all we
can do is add or reshape axis-aligned 4-corner areas, link them, and trace?

The current repair is `navgenplus.notches`
(`addons/navgenplus/lua/navgenplus/notches.lua:1-110`). It grows a whole side of a
flat area out 25 units at a time while `clear(lo, hi, z)` holds for the full
side-length strip. It fails here because the pillar blocks part of that strip,
so `clear` refuses the whole strip and the free part is never claimed.

Confidence labels used below:

- **[verified]**: read in a primary source (code or paper text).
- **[secondary]**: from abstracts, citations or third-party docs only.
- **[speculative]**: my inference.

## 0. Why the Source generator misses strips (the mechanism)

GMod's generator is closed source. The closest public code is Source SDK 2013's
`nav_generate.cpp` / `nav_node.cpp` (github.com/ValveSoftware/source-sdk-2013,
`src/game/server/`). GMod's generator is believed to derive from that code; I
could not verify that it matches.

- **[verified]** Sampling works on a lattice. `SampleStep` snaps each node to a
  grid and steps exactly `GenerationStepSize` (25, `nav.h:22`) N/S/E/W. It hull-
  traces from node to node and, when that fails, retries up to `ClimbUpHeight`
  higher, so a node can land on top of an obstacle (`nav_generate.cpp` `SampleStep`).
  Nothing exists between lattice points.
- **[verified]** An area is made of whole lattice cells. `CreateNavAreasFromNodes`
  greedily tries a `nav_area_max_size` square of nodes and shrinks it. `TestArea`
  refuses a cell when a node's corner is `m_isBlocked`, or when nodes are off the
  area's plane by more than 5 units. `CNavNode::CheckCrouch` sets a corner blocked
  when a 16x16 (`HalfHumanWidth`) box in that quadrant cannot stand
  (`nav_node.cpp` `TestForCrouchArea`).
- **[speculative, follows from the above]** A cell needs clear floor across all
  25 units and coplanar nodes at both ends. A 48-unit strip contains a whole
  lattice-aligned cell only for some grid phases (offset mod 25 ≤ 23). The lattice
  point that falls inside the pillar's footprint becomes a pillar-top node, which
  breaks planarity with the strip's nodes. Depending on where the lattice falls,
  the strip can therefore end up with zero areas. This is a sampling-phase
  (aliasing) defect, not a modelling error.
- **[verified]** Valve's own remedy is more seeds: `nav_mark_walkable` plus
  `nav_generate_incremental` (developer.valvesoftware.com/wiki/Nav_Mesh_Editing).
  It does not fit our constraint, because it regenerates rather than edits.
- **[verified]** Source also creates `NAV_MESH_OBSTACLE_TOP` areas on top of
  fences and small walls between two areas (`CreateObstacleTopAreas`). The pillar-
  top area may be one of these, or a plain climbed node. Its origin is unverified.

## 1. Recast/Detour (Mikko Mononen)

**Source:** Mononen, *Recast Navigation*, 2009–, https://github.com/recastnavigation/recastnavigation.
I read `Recast/Include/Recast.h` and `RecastDemo/Source/Sample_SoloMesh.cpp` (main
branch, fetched 2026-12-03).

The pipeline is:

1. Rasterize triangles into a span heightfield.
2. Filter it with `rcFilterLowHangingWalkableObstacles`, `rcFilterLedgeSpans` and
   `rcFilterWalkableLowHeightSpans`.
3. Build the compact heightfield.
4. `rcErodeWalkableArea(radius)`.
5. Build the distance field and regions (watershed, monotone or layers).
6. Trace contours, then build polygons and the detail mesh.

**[verified]**

- **Why it does not miss strips [verified + inference].** Rasterization is
  *conservative* and driven by the geometry: every input triangle writes a span
  into every cell column it overlaps (`Recast.h`, the `rcFilterLedgeSpans` doc
  mentions "the overestimation of conservative voxelization"). There are no seeds
  and no reachability flood during sampling. The floor beside a pillar produces
  spans in every cell it covers; the pillar adds solid spans only in its own
  columns. Cells are small (Mononen recommends cell size of about agent radius/2 to
  /3 [secondary, Recast mailing list via search]). Free space is then removed only
  by an explicit rule: erosion marks "any spans that are closer to a boundary or
  obstruction than the specified radius" unwalkable (`Recast.h:1090-1092`). So a
  strip disappears if and only if it is narrower than about 2× agent radius. That
  is a correct answer, not an aliasing accident.
- **Partitioning [verified, `Sample_SoloMesh.cpp:519-550`]:**
  - Watershed gives the nicest tessellation. It "creates holes and overlaps" in
    corner cases: holes "when a small obstacle is close to a large open area", and
    overlaps in narrow spiral corridors.
  - Monotone is "guaranteed to partition the heightfield into regions without
    holes or overlaps" but makes long thin polygons.
  - Layers are non-overlapping and leave holes to the triangulator.

  These holes are region-level artefacts, not missing walkable cells.
- **Recast is not immune [verified, van Toll et al. 2016, §6.4].** "Recast and
  NEOGEN captured connectivity quite well for most environments, except in the
  mazes where each accidental gap causes parts to become disconnected." Recast
  also "accidentally connected layers vertically in the Tower environment".
- **Applicability:** We cannot voxelize the map. What transfers is the principle:
  sample free space densely at walker resolution, conservatively, *without
  requiring reachability from a seed*, then subtract the agent's radius explicitly.
  We can reproduce that locally with traces (§5).

## 2. Academic generation, evaluation and repair

| Work | Citation | Technique | Applicability to us |
|---|---|---|---|
| Space-filling volumes (SFV) | Tozour, P. 2002. "Building a near-optimal navigation mesh." *AI Game Programming Wisdom*, Charles River, 171–185 (as cited by van Toll et al. 2016) **[secondary; I did not read the chapter, and the SFV attribution to it is from Hale's papers, unverified]** | Axis-aligned seed squares grow outward until they hit geometry; regions are merged where convex. | This is our current `notches` approach, with the same failure: a whole edge stops at the first collision. |
| PASFV / VASFV / DASFV | Hale, D. H. 2011. *A Growth-Based Approach to the Automatic Generation of Navigation Meshes*. PhD diss., UNC Charlotte, advisor G. M. Youngblood, https://ninercommons.charlotte.edu/record/870 ; Hale & Youngblood 2009, "Full 3D spatial decomposition for the generation of navigation meshes," AIIDE 5, 143–147, https://ojs.aaai.org/index.php/AIIDE/article/view/12376 **[secondary: abstracts only; AAAI and Charlotte blocked fetches]** | Seeded growth that adapts to non-axis-aligned geometry. Per the abstract, existing growth methods "tend to provide a poor representation of the walkable space"; PASFV beats SFV in "character navigation ability, number of regions, and coverage". My understanding is that a colliding edge is split or bent instead of the whole region stopping, and that unclaimed space is re-seeded. **I could not confirm the per-edge or re-seeding details from the text (dissertation pp. 42–48).** | High in spirit: *partial-edge growth* plus *re-seeding leftover space* is exactly the missing step. Non-axis-aligned edges do not apply to us, because Source areas are rectangles. |
| DEACCON | Hale, Youngblood & Dixit 2008. "Automatically-generated convex region decomposition for real-time spatial agent navigation in virtual worlds." AIIDE 4, 173–178, doi:10.1609/aiide.v4i1.18693 **[secondary]** | Starts from quads over a 2D world representation and refines them into higher-order convex polygons. Claims fuller coverage than SFV and Hertel-Mehlhorn. | Low: the output is not axis-aligned. |
| Multi-layered nav meshes / ECM | van Toll, Cook & Geraerts 2011. "Navigation meshes for realistic multi-layered environments." IROS, 3526–3532, https://webspace.science.uu.nl/~gerae101/pdf/navmesh.pdf ; Geraerts 2010. "Planning short paths with clearance using Explicit Corridors." ICRA, 1997–2004, https://webspace.science.uu.nl/~gerae101/pdf/ecm.pdf **[secondary for algorithm details]** | Exact methods: the medial axis of the free space per 2D layer, annotated with nearest-obstacle points. Layers are stitched at connections. | Low for construction, because it needs exact free-space polygons we do not have. The idea that carries over is that the clearance of a passage is a property of the free space, not of samples. |
| NEOGEN | Oliva & Pelechano 2013. "NEOGEN: Near optimal generator of navigation meshes for 3D multi-layered environments." *Computers & Graphics* 37(5):403–412 **[secondary]** | Voxelizes on the GPU into layers, then does a near-optimal convex partition of each layer's polygon with holes. van Toll et al. 2016 found it "generally yielded better coverage due to its extra processing step per layer" **[verified quote]**. | Low as a whole. The two-step idea of extracting free space first and partitioning it second is the pattern §5 follows. |
| Local Clearance Triangulations | Kallmann 2010. "Navigation queries from triangular meshes." MIG, LNCS 6459, doi:10.1007/978-3-642-16958-8_22 ; Kallmann 2014. "Dynamic and robust Local Clearance Triangulations." *ACM TOG* 33(5) **[secondary]** | A constrained Delaunay triangulation refined so that clearance through each corridor can be read locally. The 2014 paper repairs the LCT property locally after dynamic changes. | Medium conceptually: it is precedent for *local* repair after a change without a rebuild. It is triangle-based, though, so its mechanics do not transfer. |
| Comparative study (metrics) | van Toll, Triesscheijn, Kallmann, Oliva, Pelechano, Pettré & Geraerts 2016. "A comparative study of navigation meshes." MIG, 91–100, https://webspace.science.uu.nl/~gerae101/pdf/comparative_study_of_navigation_meshes.pdf ; journal extension: "Comparing navigation meshes: theoretical analysis and practical metrics," *Computers & Graphics* 91:52–82, 2020 **[verified, read the 2016 text]** | Coverage metrics measure area covered, incorrectly covered and overlapping. Connectivity metrics are the number of connected components versus the free space's, and the number of boundary loops versus the true number of obstacle boundaries. | High for **detection and validation**. A hole beside a pillar shows as an extra boundary loop: the pillar's loop merges with the room's, or the pillar becomes an island. In our mesh, with height-restricted links, it shows as an extra component. |

**What is well established:** seeded growth (SFV) is known to under-cover. Hale's
work is the published response, through better growth plus coverage measurement.
Voxel methods cover densely but can still disconnect at accidental gaps.
Coverage and connectivity are measured as above.

**Not found:** any paper that specifically repairs a *finished* rectangular,
Source-style nav mesh in place. Everything in §5 is adapted rather than lifted.

## 3. Geometry-processing ideas that transfer

- **Largest and maximal empty rectangles.** Naamad, Lee & Hsu 1984. "On the
  maximum empty rectangle problem." *Discrete Applied Math.* 8(3):267–277,
  doi:10.1016/0166-218X(84)90124-0. There are O(n²) maximal empty axis-aligned
  rectangles among n points, enumerable in time proportional to their number
  **[secondary, via citations]**. On a raster, the standard "largest rectangle in
  a binary matrix" stack method is O(cells) **[well known; no single primary
  cited]**. *Use:* inside the hole, pick the largest free rectangle, emit it, and
  repeat. This is greedy and not optimal, but it is simple and yields few, large
  areas.
- **Minimum partition of a rectilinear polygon (with holes) into rectangles.** The
  minimum number of rectangles equals n minus the maximum number of non-crossing
  "good diagonals". The diagonals' crossing graph is bipartite, so a maximum
  matching or independent set (König) solves it in polynomial time even with
  holes. Sources: Eppstein 2009/2010, "Graph-theoretic solutions to computational
  geometry problems," arXiv:0908.3916 (survey); originally Lipski et al. 1979 and
  Ohtsuki 1982 **[secondary for the originals]**. *Use:* the optimal count, but it
  is overkill for holes of a few dozen fine cells.
- **Monotone sweep decomposition** (Recast's monotone partitioning is a raster
  form of it). Sweep rows and merge runs whose spans match the run above. It never
  leaves holes or overlaps **[verified, Recast comment]**. It is the simplest
  hole-free option.
- **Mesh hole filling.** Liepa 2003. "Filling holes in meshes." SGP,
  doi:10.2312/SGP/SGP03/200-206: identify the boundary loop, triangulate, refine,
  fair. *Use:* only the first step transfers. A hole is found as a **boundary
  loop**: walk the edges no other area shares, which the van Toll "# boundaries"
  metric also counts. Triangulation and fairing do not apply, because we need flat
  rectangles that match the measured floor, not a smooth guess.

## 4. Which approaches fit our constraint

We cannot regenerate. We can create, reshape, connect and disconnect areas,
remove areas, and run hull and line traces.

| Approach | Fit | Why |
|---|---|---|
| Recast-style full voxelization | No | It amounts to a regeneration, and we have no triangle access. |
| Exact methods (ECM, LCT, NEOGEN partition) | No | They need exact free-space polygons. |
| Whole-side growth (SFV, current `notches`) | Partial | It fails whenever an obstacle blocks part of the side: today's bug. |
| **Partial-edge growth (PASFV spirit)** | Yes | It is the smallest change. A side grows a *new* area over just the clear sub-interval of its edge, instead of the area itself growing. |
| **Local dense raster plus rectangle decomposition (Recast's principle, applied locally)** | **Yes, the best general fit** | Traces stand in for voxels at walker resolution in a bounded box around the hole. Erosion becomes a hull test, and monotone or greedy-largest rectangles become new areas. |
| Connectivity and boundary metrics (van Toll et al.) | Yes, as the trigger and the acceptance test | They find holes without an author and prove a repair helped. |

## 5. Recommended repair (sketch)

The approach is local coverage completion: detect the hole by connectivity, fill
it from a fine raster of traces, decompose it into rectangles, link and verify.
**[speculative design built from the sources above; not taken from any one paper]**

1. **Find candidates (detection).** Look for flat areas A and B on one floor
   (|Δz| ≤ 18) whose 2D gap is small (say ≤ 100 units) but whose bot-cost route is
   absent or much longer than the gap. This is the hole's signature: "connected
   only through a refused area". Cheaper and more local: walk every flat area's
   sides at fine spacing (4–8 units, not 25). Probe a hull-half-width out and a
   ground trace down. Floor within ±4 of the area's z that no area covers is
   uncovered floor, and the probe's interval along the side is a candidate.
2. **Rasterize the hole locally.** Take the bounding box of the candidate (grown
   one step to reach the neighbours) and lay a grid of cells (8 units is a
   reasonable default; it must be ≤ HalfHumanWidth). For each cell:
   - Run a ground trace for the floor z.
   - Mark the cell *walkable* if the floor is within the step of the source floor
     and a standing hull of 16×16 (the generator's own corner box) fits there.
     This is the equivalent of Recast's erosion and replaces `rcErodeWalkableArea`.
   - Mark it *covered* if an existing area at that floor contains it.

   Free = walkable ∧ ¬covered. Flood the free cells *from the uncovered probe
   points only*, so you never fill floor the bot cannot reach.
3. **Decompose into rectangles.** Run a monotone row-sweep merge (hole-free by
   construction), or repeatedly take the largest empty rectangle (fewer, squarer
   areas). Drop rectangles narrower than a walker (< 32 units) unless they touch
   existing areas on both ends (a corridor). Optionally snap rectangle edges
   outward to existing areas' edges, within a cell, so that edges coincide exactly.
4. **Verify each rectangle with the existing `clear(lo, hi, z)`** (one hull trace
   over the whole box at z). This keeps today's guarantee that a walker stands all
   over every area. If a rectangle fails, split it along its longer axis and
   retry, or drop it. This is the PASFV move of shrinking the region locally
   instead of rejecting the whole edge.
5. **Create and link.** Create each rectangle with flat corners at the measured z.
   Connect both ways to every area on the same floor whose edge it touches with
   positive overlap (`notches.Touches` already does this test).
6. **Accept or roll back (validation).** Recompute connectivity restricted to
   links the bot's cost allows. Accept the repair if A and B now connect within a
   bounded detour, and if the boundary-loop count around the pillar went *down*
   (or the pillar became its own loop). Otherwise remove the new areas.

**Minimal variant** (if the full raster is too much): keep `notches`, but when
`clear` refuses a side strip, do not stop. Scan the strip along the side at fine
spacing for the maximal *sub-intervals* that are clear at depth 25. Create a
**new** area for each sub-interval wider than a walker, keeping the old area
unchanged and linking the new one to it. Then let the new area grow its own far
side as usual. This is SFV turned into re-seeding leftover space, and it alone
should cover the 48-unit strip beside the pillar. It does not handle L-shaped or
diagonal holes, which the raster version does.

## 6. The problem stated formally

**[speculative]**: this framing is ours. It agrees with van Toll et al.'s metrics but is not
taken from them.

- **Free space** `C`: the points on a level where the agent's hull stands, roughly the floor
  shrunk by the hull radius `r`, with headroom. We know `C` only through an oracle, the hull
  trace.
- **Mesh** `M`: rectangles `R_i`, each with a planar height, and the link graph `G`. Areas the
  path cost refuses are removed from `G`.
- **What `M` owes `C`**, from weakest to strictest:
  1. **Coverage:** the area of `C` outside every `R_i` is small.
  2. **Connectivity:** the components of `G` match the components of `C`.
  3. **Stretch:** `d_G(a, b) <= t * d_C(a, b)`, so that `G` is a t-spanner of `C`'s geodesic
     metric.

**case_corners breaks property 3, not property 2.** Areas 143 and 775 are about 50 units
apart through `C`, and still connected in `G`, but only the long way round the serpentine. A
detector that counts components or boundary loops passes this mesh. Catching it takes the
stretch test.

**Why the strip is missed.** A strip of width `w` holds a usable sample for certain only if
`w - 2r >= s`, where `s` is the step of 25. Below that, whether it holds one depends on where
the grid falls: for a uniform phase it is missed with probability `1 - (w - 2r) / s`. Section
0's cell-and-planarity rule makes this stricter still.

**Repair as a pipeline:**
1. Find candidate pairs on one level whose gap is at most `g_max` (`world.grid`).
2. Flag a pair when `d_G` exceeds `t` times the gap and a hull sweep across the gap is clear
   (`graph.search.Distances`).
3. Sample the gap at step `h <= w - 2r`.
4. Split the uncovered cells into rectangles.
5. Fit each rectangle's plane by least squares, and split it where the fit errs by more than
   `SPIKE`.
6. Link each new rectangle both ways.

For step 4, split the cells (partition, solvable by matching), not cover them (NP-hard).

**Width, which is not settled.** The README's "48 clear" does not say which hull it measured.
The plain bench's body is ±24, that is 48 wide. If the strip is 48 wide, then for that body
`w - 2r = 0`: the route exists only with zero tolerance, and no repair can make a strip the
body does not fit. Measure the width live before building on it.

## Unverified or weak points

- Hale's PASFV mechanics: edge splitting and the re-seeding policy are inferred
  from abstracts. Read dissertation §PASFV (pp. 42–48) before citing details.
- The DEACCON and SFV/Tozour attribution and details come from abstracts and
  citations only.
- GMod's nav generator is assumed to match SDK 2013's. Unconfirmed.
- The "48-unit strip, lattice phase" explanation is a derivation from SDK code. It
  has not been checked against this map; `nav_show_node_grid` or the node dump
  would confirm it.
- The thresholds in §5 (8-unit cell, ±4 floor, 100-unit gap) are starting
  guesses, not taken from a source.
