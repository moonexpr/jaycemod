# Native foundation: plan

foundation's base structures and algorithms move into Rust binary modules,
so every system built on them gets faster without changing; NextSoldier's
heavy work, route search first, is rebuilt on those structures so it gains
with them.

Two crates, two DLLs, one binding:

| Crate | DLL | Holds |
|---|---|---|
| `native/foundation` | `gmsv_foundation_win64.dll` | base, generic structures and algorithms (heap, graph, A\* rule, grid, ...): no game nouns |
| `native/wetsands` | `gmsv_wetsands_win64.dll` | systems moved out of `games/` into `foundation.wetsands` because they gain from native backing; built on the foundation crate as a Rust library |

Each is a drop-in, accelerated foundation for a server that loads it: GMod
opening a DLL installs each native module over the global its Lua twin
publishes (`graph.meshsearch`), with no namespace of its own, so callers
keep `local NavSearch = graph.meshsearch` and get the native one. The
server requires the DLLs before foundation's indexes run, and the loader
runs every index in the native `core.namespace`'s Environment; each
index line is a `Twin`, which keeps the native module only whole (every
key of the Lua twin's, or it is refused naming what it lacks). For the
tests, `luaopen_<crate>` returns the tables laid out as the globals
(`.tree.heap`, `.graph.meshsearch`), installing nothing: `T.native` reads
them beside the Lua twins, and the second pass of `run_lua_tests.sh`
(`WS_NATIVE=1`) places them at their globals first, as the server does,
so every test runs against both.

## One implementation a realm

A server runs foundation in Rust and a client in Lua, with nothing in
between: no module is part native, part Lua (the operator's rule, which
replaced "native only where it measures faster"). Every module foundation
publishes has a whole native twin, the Lua one included in what it
replaces: `core.namespace` and the indexes themselves, `transaction` and
`list.schedule`, `generator.state_chart` with games' hfsm built on it,
`cache.*`, the codecs. A module whose operations sit under a crossing's
floor (`list.slots`, `world.pairmap`, `math.scalar`) is native too, at
the cost of a crossing a call; none has shown up live (lanes, the AI
war's behaviour, tracebacks), but they are not benchmarked one by one.

Mechanisms over Lua values stay so natively: `core.class`, `core.port`,
the caches, the state machines, `transaction` and `core.namespace` build
the Lua tables their contracts hand out, with metatables of C functions,
and keep their per-object state in weak-keyed registry tables, one set a
Lua state, so a module opened again goes on where the first left off.
Where a contract is extended in Lua (hfsm's Action and Behavior on
state_chart's State and Root, reach_memo on `cache.base`), every step the
native engine takes is a method looked up on the object, so the
subclass's override runs. Lua 5.1 cannot yield across a C frame: the
native scheduler resumes tasks with `coroutine.resume`, its `Yield` and
`Wait` return `lua_yield`, and transactions reach it through two hooks
(a task's end handed to its transaction, a task parked on one) rather
than Lua glue.

`foundation.wetsands` (the Lua namespace, global `wetsands`) was the one part
of foundation that named game things: TF2's nav mesh rules, the bots' cost
strategies. They left it on 2026-12-13, by the operator's rule ("if its not
pure arithmetic or general modelling, move it out"):

- The path strategies (`wetsands.path` and its parts `ground`, `scatter`,
  `tfbot`, `hl2`) are NextSoldier's Lua, `nextsoldier.locomotion.path_<name>`
  (`StepCost`, the oracle, and `WalkerModel`), and the walker that prices a
  model natively is NextSoldier's binary's (`native/nextsoldier`,
  `nb_locomotion::walker`).
- The route search stays, as `graph.meshsearch`: the search (A\* and Dijkstra over a mesh
  snapshot, the told sets, parts) is general. It takes a **pricer** through a
  seam of foundation's own (`src/meshsearch/pricer.rs`): a `Step` (`so_far`,
  `distance`, `rise`, `mark`, `attributes`, `area_id`, `traversable`,
  `ladder`) and `Price`, a trait in the crate; across binaries a `Pricer`
  (a function, its state, its destructor) registered through the `Pricers`
  table in Lua's registry (`FoundationMeshPricers001`, versioned), which hands
  back a handle. The search calls a handle's pricer link by link, native to
  native, and refuses a Lua function; the Lua twin's pricer is a function of
  the same step, and a handle is callable the same way. Foundation's own
  pricer is `LengthPricer(limits)`. A spawn room reaches a walker as the
  area's `mark`; the lanes' penalised areas are the walker's own.
- NextSoldier's binary, which depends on both, lifts its walker into each
  seam: `CreatePathWalker` (NextBot2's path pricers) and `CreateSearchWalker`
  (foundation's). A registered pricer is released once: with its last holder,
  or as either binary closes.
- Whoever may not read NextSoldier is handed what it needs by the mode: the
  AI war gives `wartactics.lanes` its strategy and the npc feature's route
  requests and bosses their pricers.

With nothing game-specific left under it, `foundation.wetsands` was a leftover
name, and is gone: the search is `graph.meshsearch` (Lua
`foundation/graph/meshsearch.lua`, the crate's `src/meshsearch/`, its userdata
`foundation.graph.meshsearch.native.*`, its pricers' registry key
`FoundationMeshPricers001`), beside `graph.pathfinder`, whose search it
answers as, and `graph.search`, whose walks its `Distances` are. The name says
what it searches: a mesh, areas joined by links each crossed one way, where
`graph.pathfinder` searches any graph port. The crate's `source` module (the
values the Source SDK's headers name, generated at build from
`vendor/source-sdk-2013`) served only NextSoldier's walker, and went with it:
`addons/nextsoldier/native/nextsoldier` (`build.rs`, `build/headers.rs`,
`vendor/`, read as `crate::source::nav::<name>`). `tests/foundation_index_test.lua`
holds both: no code names the old namespace, and foundation's crate reads no
SDK constant.

One thing of Source's shape stays in the search by design: a link is crossed
one of nine ways (`GO_NORTH` .. `GO_ELEVATOR_DOWN`, `TRAVERSE_TYPES`), numbered
as Source's NavTraverseType, each with its way back, two of them a ladder's.
The mesh, its parts and `navgenplus.obstruction`'s link keys are built on that
vocabulary (a key is neighbour * 16 + way), so it is the mesh's own model of
how a floor is crossed, not a value read from the SDK. Handing it in as data
would change the contract of all three, and is not done here.

## What crossing costs

`.workbench/bin/native_boundary_bench.lua`, local LuaJIT 2.1 on arm64, best of 5:

| Case | JIT on | JIT off |
|---|---|---|
| empty call: Lua / native | 0.3 / 7.4 ns | 8.6 / 13.8 ns |
| add two numbers: Lua / native | 0.9 / 14.8 ns | 18.8 / 16.5 ns |
| heap push+pop of 20k: `tree.heap` / native | 122 / 79 ns | 651 / 82 ns |

GMod strips LuaJIT's `ffi`, so a binary module is reached only through
`lua_CFunction` calls, which the JIT does not compile into its traces. A call
costs about 7 to 15 ns. So:

- An operation worth one table lookup (`pairmap:Get`, `ring:Push`) loses
  natively with the JIT on: it stays Lua.
- An operation doing real work (a heap's sift, a tree's rebalance, a grid
  query, a codec) wins even called one at a time, and wins by far with the
  JIT off or thrashing, as it is live (`docs/ns-performance-baseline.md`:
  route search runs at 100 µs an expansion live against 3.5 µs replayed).
- A whole operation (a search, a flood, an encode) wins most: one crossing
  for thousands of steps. Callers move to these.

Rerun the bench on the dev server before moving each structure; the numbers
above are a proxy (arm64, not Rosetta and Wine).

## Rules for native structures

- A native module and its Lua twin keep one contract, so the native one can
  replace the Lua in place. Where speed is the point, the contract takes
  data (numbers, a strategy's `Model(limits, bot)`, told closed sets) rather
  than a call back into Lua per element, and its Lua twin is written to it
  first. A callback contract (a graph port's `Cost`, a cache's hooks) is
  kept where the contract is one, called through the C API.
- Structures hold numbers: a slot, an id, a cost. What a number stands for
  stays in Lua, in arrays by slot (the CLAUDE.md rule for structures
  already says so). Mechanisms over Lua values are the exception above.
- Rust values are full userdata, one metatable a type, freed by `__gc`.
- The Lua implementation stays: it is the oracle the native one is tested
  against, and what the client and plain LuaJIT without the build run.
  The backend is chosen once, where the module is published, never per call.
- Every API function and entry point is `C-unwind`; a function calling one
  that can raise keeps nothing alive that needs a destructor.
- A native callback into Lua (a traversal rule) is asked at most once per
  area or link per operation, and its answer kept natively.

## Order

1. **Route search: done, live on the dev server.** `wetsands.astar` and
   `wetsands.path` (moved from `games/`), `graph.meshsearch` (the
   contract, with its Lua twin), the generic A\* and graph in
   `native/foundation`, the mesh, walker and search in `native/wetsands`;
   `includes/npc_manager/sv_routes.lua` searches through navsearch on a mesh
   snapshot. See "Measured" below.
2. **Traversal state as data** (done). The live rules cost most of a
   native search: now the npc controller keeps, per team, the areas closed
   to it (doors and brushes, and the engine's blocked flag read for every
   area at once, about a millisecond, when the blockers are taken again)
   and, per round, the spawn rooms' areas (`ClosedFor`, `SpawnRooms`), and
   tells them to each search (`told`), which asks Lua only what the
   request adds (`avoid`, `crossable`). `route_told_check.lua` runs the
   same searches both ways on the live mesh: on cp_ambush_event 80 of 80
   alike, 2.71 µs an expansion with the rules against 0.32 µs told
   (the told tables, 524 room areas and 70 closed, read each search). A
   failed search's region gets its closed edge from the closed set
   (`ClosedEdge`), since the search no longer asks about those areas. The
   told tables are held (`navsearch.New` takes a `Told` of the mesh, which
   the controller keeps per closed set: `SearchKnown`), so a search reads
   no table: on cp_ambush_event 80 of 80 alike, 140 to 160 µs a search
   against 330 to 375 µs read from the tables (`route_told_check.lua`).
3. **Floods and distances** (`graph.search`: lanes' pockets, zones, lane
   bands) on the native graph, the filters as closed-area sets. Distances
   done: `navsearch.Distances` walks the mesh snapshot with the walkable
   rise and the told uncrossable links, which the snapshot's build now
   gathers (`WS.NavLinkCrossable` of every link, spread over its slices).
   Lane planning's walks (`PlansAfterDirect`) run on it: on
   cp_ambush_event 15 walks alike to the double, 349 ms by WalkEdges
   (each walk one call, up to 57 ms warm and hundreds cold) against
   4.2 ms. The floods still call back: `FlankGround` 15.7 ms once a lane
   plan, `FloodZone` 13 and 5 ms a team every 10 s on cp_ambush_event
   (where the zone leaks early; a payload map's setup, up to 4000 areas,
   is unmeasured). `FlankGround` floods along the links into each area,
   in the order `GetIncomingConnections` gives, and its callers read the
   flood in order, so its native twin needs the mesh to keep incoming
   links in the engine's order first.
4. **Grid** (`world.grid`: `Near`, `Thin`; `nav_gaps`, `explore`) and
   `nodegraph`'s nearest pairs.
5. **Tree and caches** (`tree.avl`, `cache.*` on `list.slots`/`list.chain`),
   each after the bench says it pays.
6. **Codecs** (`file.buffer`, `Crc32`, `encoding.keyvalues`).

All of it is done, and every module installs whole. Each has its Lua twin
written to the contract first, ties included (the nodegraph searches used
`table.sort`, which is unstable: they now break ties by index, and the
analysis sorts by name).

## Measured

| What | Lua | Native |
|---|---|---|
| Recorded pl_upward searches replayed offline (47, all exact) | 2.25 µs an expansion | 0.31 µs |
| Live, dev server, cp_gorge_event, 40 searches alike, JIT on | 40.1 µs | 0.29 µs |
| Live, with the controller's rules as Lua callbacks | | 0.96 µs (0.30 µs a rule call, two an area) |
| Live, cp_ambush_event, 80 searches: rules asked, against told as data | | 2.71 µs, against 0.32 µs |
| Mesh snapshot, 1880 areas | 14.9 ms | 8.5 ms |
| Five live route requests answered | | 30 ms, 3 ticks (stepped 16 expansions a look at the clock) |

Live native searches recorded on the server replay offline exactly through
both implementations (`record_routes.lua`, `route_replay.lua [--native]`).

### foundation, on the dev server

`native_bench.lua` on instance 1 (Rosetta and Wine, JIT on and off), every
module with a case, 2026-10-29 on cp_ambush_event with the AI war running:
ns an operation unless marked, or the time of one call where one call does
the whole job. The raw run is `.workbench/artifacts/native_bench_server.txt`.

| Module | Case | Lua (on / off) | Native (on / off) |
|---|---|---|---|
| `cache.lru` | put 20k into 1000, get 20k | 648 / 666 | 659 / 680 |
| `configstore` | parse 20k texts over 50 keys | 93 / 308 | 427 / 433 |
| `core.class` | 20k instances of a subclass | 0.7 / 34 | 61 / 59 |
| `encoding.keyvalues` | read 2000 pairs in 200 blocks (one call) | 1.1 ms / 2.6 ms | 647 µs / 792 µs |
| `file.buffer` | write 20k int32 and varints, read back | 111 / 279 | 52 / 53 |
| `generator.state_machine` | 20k transitions round three states | 455 / 517 | 536 / 553 |
| `list.chain` | push back, move front, unlink | 10 / 157 | 52 / 58 |
| `list.queue` | push back, pop front | 4.9 / 55 | 66 / 65 |
| `list.ring` | push into 64 | 8.9 / 68 | 75 / 82 |
| `list.schedule` | 1000 tasks yielding 10 times (a resume) | 566 / 486 | 943 / 934 |
| `list.select` | TopK 10 of 2000 (one call) | 449 µs / 301 µs | 265 µs / 275 µs |
| `list.select` | Order 2000 (one call) | 1.1 ms / 1.3 ms | 833 µs / 926 µs |
| `list.slots` | alloc then free | 25 / 110 | 46 / 46 |
| `list.window` | add 20k in time order, sum each | 27 / 121 | 42 / 45 |
| `math.geometry` | Distance of two points | 0.7 / 56 | 183 / 177 |
| `math.geometry` | Normalize (a new point) | 1.1 / 148 | 190 / 180 |
| `math.matrix` | 8x8 multiply (one call) | 737 µs / 61 µs | 20 µs / 14 µs |
| `math.matrix` | 32x32 inverse (one call) | 2.8 ms / 1.8 ms | 170 µs / 198 µs |
| `math.polyline` | DistanceOf on 200 points | 3.9 µs / 29 µs | 891 / 843 |
| `math.polyline` | PointAt on 200 points | 156 / 1.0 µs | 217 / 230 |
| `math.polynomial` | Evaluate a cubic | 12 / 63 | 190 / 188 |
| `math.polynomial` | Roots of a cubic | 408 / 860 | 398 / 394 |
| `math.scalar` | Clamp | 2.5 / 25 | 30 / 31 |
| `math.stats` | Percentile of 1000 (one call) | 224 µs / 235 µs | 40 µs / 47 µs |
| `math.stats` | Mean of 1000 (one call) | 8.5 µs / 26 µs | 29 µs / 39 µs |
| `math.weighted` | PickWeighted of 10 | 86 / 469 | 986 / 862 |
| `nodegraph` | PickNodes of 6000 at 96 (one call) | 12.7 ms / 14.1 ms | 2.6 ms / 2.6 ms |
| `nodegraph` | Candidates of 1500 within 512 (one call) | 25.9 ms / 34.4 ms | 3.4 ms / 3.5 ms |
| `nodegraph` | Bridges of 1500 within 720 (one call) | 18.0 ms / 24.4 ms | 1.8 ms / 1.7 ms |
| `transaction` | 20k transactions run to a commit | 304 / 390 | 542 / 564 |
| `tree.avl` | insert 20k keys | (see below) / 1.9 µs | 201 / 207 |
| `tree.avl` | insert 20k, get each | (see below) / 1.2 µs | 175 / 177 |
| `tree.avl` | insert 20k, 20k floors | (see below) / 1.2 µs | 176 / 179 |
| `tree.avl` | insert 20k, walk in order | (see below) / 970 | 125 / 116 |
| `tree.avl` | insert 20k, remove each | (see below) / 1.7 µs | 171 / 176 |
| `tree.heap` | push and pop 20k (numbers) | 334 / 527 | 128 / 134 |
| `tree.heap` | search-like: 3 pushes a pop, 6k | 217 / 354 | 108 / 116 |
| `world.grid` | Thin 5000 points (one call) | 1.4 ms / 1.8 ms | 1.3 ms / 2.1 ms |
| `world.grid` | Put 5000, Near each | 1.4 µs / 2.6 µs | 3.2 µs / 3.3 µs |
| `world.lease` | take, holder, release | 26 / 86 | 168 / 178 |
| `world.pairmap` | set then get | 43 / 176 | 135 / 143 |
| `world.sets` | named set Has | 7.8 / 48 | 102 / 117 |

Natively faster: the modules doing bulk work in one call or a hot loop
(`nodegraph` 5 to 10×, `math.matrix` 9 to 17×, `math.stats.Percentile`
5.6×, `math.polyline.DistanceOf` 4×, `tree.avl` 6 to 9× against the
JIT-off twin, `tree.heap` 2 to 2.6×, `file.buffer` 2×, `encoding.keyvalues`
1.7×, `list.select` 1.3 to 1.7×). The node graph build yields between steps
to spend at most 4 ms of a tick, but each of its cases is one call: in Lua
each stalls a tick for 13 to 26 ms, natively each fits the budget.

Natively slower, by the crossing a call: everything the JIT compiles into
a few instructions (`geometry`, `scalar`, `polynomial.Evaluate`, the list
structures, `world.*`, `core.class`, `math.weighted`), and the ones that
call back into Lua or resume coroutines across the boundary
(`list.schedule` 1.7×, `transaction` 1.8×, `generator.state_machine`
1.2×, `configstore.Parse` 4.6×, which builds its answer as a Lua string).
`math.geometry` costs about 180 ns a call natively, nine times a bare
crossing, because each point is read field by field through the C API.
They are native anyway (one implementation a realm, above); none of them
is on a path the profile shows hot (`docs/ns-performance-baseline.md`).

Two columns are not the game's. `tree.avl`'s Lua twin with the JIT on
measured 89 to 238 µs an operation on the server against 2.6 µs locally:
the bench flushes the JIT between modes and the twin is recompiled from
scratch under Rosetta; the JIT-off column (the twin at its slowest honest
speed) is the one to compare. `cache.lru`'s Lua twin, compiled beside the
installed natives, extends the native `cache.base`, so its Lua column is
the subclass over the native base, not Lua alone.

## Threads and caches

No worker threads (the operator's decision, 2026-10-29): work too slow for
a tick runs as transactions on the slow lane (`WS.SlowTransactions`, a
deadline each, `foundation.transaction`), yielding between steps, not on
a thread. What follows is why threads were not taken before.

Caching pays now; threads do not yet. At the baseline's busiest (113,230
expansions in 180 s), the native search costs about 0.6 ms of CPU a
second where the Lua one cost about 60: route search stops being a tick
cost, so moving it to a worker thread would save little, while it would
need every rule as data, a result queue polled each tick, and the guard
that the Lua state is touched only from its own thread. What pays is
step 2: the rules as native data, which cuts a live search about 4×
again, and is the precondition for a thread should a later load ask for
one. Threads fit better whole-mesh jobs a frame cannot hold (lane
planning's floods over every area, the node graph build), once they
are native.

## Detouring the engine's functions

A binary module can also hook the engine's own functions: find one in
`server.dll`, patch its entry to jump to ours, and keep a trampoline to
the original (https://gmodwiki.com/Binary_Modules_Detouring_Functions,
garrysmod_common's `Detouring::Hook`; in Rust the `retour` crate's
`RawDetour`, which builds on stable). It is a different lever from
everything above: the twins make Lua's own work faster, a detour replaces
or skips engine work.

What the dev server says (instance 1, cp_spookeyridge, the AI war with
16 DrGBase soldiers, `wsprofile` sampling every millisecond for 30 s):
the server runs at 74 FPS on about 28 % of a core, and Lua (compiled,
interpreted, the GC and the JIT together) is about 4 % of a core; the
rest of the samples are time outside the VM, which LuaJIT's profiler
charges to the next Lua entry (`hook.Call`), so they read as one line of
ULib's hook.lua. Most of the server's work is the engine's (physics,
NPC and NextBot movement, traces), not Lua's.

So a detour is worth its cost only aimed at an engine hot path we can
replace with something faster, and nothing yet names one: the Windows
`server.dll` exports almost nothing (a 1 KB export table, no symbols) and
runs translated under Rosetta, so its time cannot yet be attributed to
functions. Its RTTI type descriptors are present (`.?AVCNavArea@@`),
which locate a class's vtable more robustly than a byte signature,
though either breaks when GMod updates the binary. Before any detour:

1. an engine-side profile that names the function (symbols from the
   Linux `server_srv.so` of the same build, matched to the Windows code by
   its RTTI or strings);
2. the drop-in rule kept: a target not found leaves the engine as it was,
   and the Lua and engine paths stay the oracle;
3. the patch made and undone in `gmod13_open`/`gmod13_close`, since a
   changelevel reopens the module.

The nearer use of the same knowledge is reading, not patching: the
traversal state (the engine's blocked areas, the doors) read natively
from the engine's `CNavArea`s, laid out as the vendored `nav_area.h`
says, instead of asked of Lua per area.

## Binding

The crates resolve Lua's C API by name from whatever process opened them
(`lua_shared.dll` in GMod, the `luajit` running the tests), in about 150
lines (`native/foundation/src/lua.rs`). gmod-rs (WilliamVenner/gmod-rs) was
considered and not taken: it needs a nightly toolchain, and it finds
`lua_shared` by GMod's paths only, so a module could not open in the plain
LuaJIT the oracle tests run in. Its guard that the Lua state is touched
only from the thread that opened it is worth taking once worker threads
come.

The API grows as modules need it (`lua_pcall`, `lua_yield`,
`lua_settable`, `lua_iscfunction`, `luaL_where` for refusals blamed where
the Lua twin's `error(message, level)` blames them).
