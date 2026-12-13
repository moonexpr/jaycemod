# The AI war's routes on NextBot2: plan

Status: approved 2026-12-13 (§9's decisions taken); it runs after soldier-entities slice 3,
before slice 4. Nothing is built.

> "I want to retire a lot of the manual nextbot and locomotion work in Lua and express it in
> Rust instead so Rust can handle the arithmetic in close collaboration with the engine. I only
> really want Lua to specify world parameters using tools like annotations and cost calculators.
> These are tools which don't require high frequency interop." (the operator, 2026-12-13)

The operator asked (2026-12-13) "is there a plan to address sv_route and sv_blockers using
nextbot2's technology?". Only the blocker side was planned (`nav-annotations-plan.md` phase 3),
and it is not built. This plan covers both.

**The target.** Route searches, path pricing, path following, blockers and doors are judged in
Rust, against the engine: `engine.ComputePath`, the native path cost, and the engine's own
`PathFollower`. Lua sets only world parameters, and only when they change:

- annotations;
- a cost spec made of data, the strategy's model and limits rather than a callback;
- door and blocker facts, published as they change.

No Lua runs per link or per tick. The war hands NextBot2 parameters (annotations, a spec), never
code for it to call, and NextBot2 names nothing of the war.

Paths: `G/` is `addons/sandcastle/gamemodes/wetsands/gamemode/`, `E/` is
`addons/sandcastle/gamemodes/wetsands/entities/`, `NB/` is `addons/nextsoldier/`, `F/` is
`addons/foundation/`, and `A/` is `G/features/aiwar/`.

## 1. What `sv_routes` and `sv_blockers` do today, and for whom

### 1.1 `G/features/npc/sv_routes.lua` (492 lines)

| Piece | What | Read by |
|---|---|---|
| `NavMeshReady` (`:223`) | Builds the `wetsands.navsearch` mesh snapshot as a sliced task: every area, its floor links and ladders, `WS.NavLinkCrossable` asked of every link (kept as `navUncrossable`). Built once a map, and again on `NavLinked` | `A/sv_map.lua:55` (wartactics rooms and incursion), `A/sv_lanes.lua:199` (`NavSearch.Distances`), and everything below |
| `EngineKnown`, `EngineCost` (`:43`, `:94`) | A team's `NavSearch.Told` (closed areas from `ClosedFor`, the noted shut doors passed as `also`, spawn rooms, uncrossable links), and a `NavSearch.Calculator` over it: the `IPathCost` given to `Path:Compute` | `A/sv_obstacles.lua:417` (`SoldierPathCost`, the enlisted NPC's `PathCost`); `A/sv_bot_soldier.lua:283` (`RouteCost`, the bot's engine search, off by default); `G/sv_next_soldiers.lua:132` (`ns_soldier_add` bots) |
| `EnginePathCost`, `ProbedCost` (`:103`, `:116`) | A per-compute cost maker, wrapped per link when a path profile watches | `E/base_nextsoldier_npc.lua:177`, for bosses with a `variant.PATH` (not the war) |
| `NavGraph`, `FillStep` (`:132`, `:22`) | `graph.pathfinder`'s graph in Lua. `Cost` builds a step and calls the strategy's Lua `Cost` | Only a watched request (`pathWatch`, set by nbdebug, `:324`) |
| `RequestRoute` (`:289`) | An asynchronous search, stepped in `SEARCH_SECONDS` slices on the `searches` schedule. It is native `NavSearch.New` over `SearchKnown`, and Lua `rules` are asked once per area and per link where the request has `avoid` or `body` | Bot players (`A/sv_bot_soldier.lua:308`, `MeshSearch`, the default); lanes (`A/sv_lanes.lua:298`); setup gates (`A/sv_obstacles.lua:67`); the shared port's `Soldier:RequestRoute` (`A/sv_soldier.lua:135`), which no live soldier reaches (§1.4) |
| `RouteWaypoints` (`:455`) | Lays points along a route of areas the way `Path::Compute` places them (`nextbot2.world.portal`), plus lane middles and drops | Bots (`A/sv_bot_soldier.lua:322`), lanes (`:316`), gates (`A/sv_obstacles.lua:77`), the shared port (`A/sv_soldier.lua:153`), `G/features/npc/sv_profile.lua:149` |

**HL2 NPCs.** CLAUDE.md says `graph.pathfinder` is "the routes of HL2 NPCs
(`features/npc/sv_routes.lua`)". Nothing outside `A/` calls `RequestRoute`. The Lua
pathfinder runs only for a request nbdebug watches. No HL2 NPC is routed by this file today.
Step 4.3 corrects the line.

### 1.2 `G/features/npc/sv_blockers.lua` (363 lines)

| Piece | What | Read by |
|---|---|---|
| `SpawnRooms`, `SpawnRoomTeam` | The areas in `func_respawnroom`s and the team each belongs to, found again on round and room events | `EngineKnown`/`SearchKnown` (the walker's spawn-room rule); `A/sv_classes.lua:35`; `A/sv_lanes.lua` (five places); `G/features/haunting/sv.lua:36`; `G/features/boss_timer/sv.lua:62` |
| `RefreshBlockers` (`:146`) | At most once a second, when something asks: solid `func_brush`es (hull-swept, cached by position), the war's disabled hazard areas, and every `func_door*` judged by `nextbot2.world.doors` against `trigger_multiple`s and team filters. Door areas get `MarkAsUnblocked`. Builds `navBlocked`, `doorWalls`, `doorStates` and a change log | Every reader below |
| `ClosedFor` (`:307`) | Per team: the engine's `IsBlocked` flag over every area (door areas excepted), plus the doors and brushes that close to that team | `EngineKnown`, `RequestRoute` |
| `BlockerGeneration`, `BlockerChangesSince`, `AreaBlocked`, `DoorWalls` | What changed, for replanning | Bots' plans (`A/sv_bot_soldier.lua:419`, `:545`); lanes (`A/sv_lanes.lua:33-42`, `:274`, `:338`); `E/trigger_capture_area.lua:78` |
| `DoorState`, `DoorWallIn`, `NavBlocks`, `EngineBlocks` | Questions about one door or area | `A/sv_obstacles.lua:264` (setup zone flood), `:317`; `A/sv_report.lua:117`; lanes' `avoid` (`A/sv_lanes.lua:301`) |
| `SetDisabledAreas`, `SpawnOrBlocked` | The war's hazards (`wartactics.hazards`) | `A/sv_hazards.lua:114`, `:133` |

`sv_blockers` reads no `func_nav_*` entity. `func_nav_blocker` counts only through the engine's
`IsBlocked` flag, and on GMod it is unreliable (`docs/navgenplus-obstacles-plan.md` §1, §3).
`func_nav_avoid` and `func_nav_prefer` stay GMod's no-ops (nav-annotations §4c, the operator).
So phase 3's "`sv_blockers`' func_nav_*" leaves nothing to fold. What does fold onto annotations
is `sv_blockers`' own closures.

### 1.3 How each body prices and walks today

- **Enlisted NPCs** (`npc_nextsoldier`, on `base_nextbot2`). `A/sv_enlist.lua:79` sets
  `ent.PathCost = SoldierPathCost (team, ...)`. `E/npc_nextsoldier/locomotion/sv_locomotion.lua:212-221`
  refuses the native spec while `PathCost` is set, and wraps the `Calculator` as the spec's
  `cost` in `PricedInLua` (`NB/lua/entities/base_nextbot2/locomotion/sv_model.lua:371`).
  `Path:Compute` therefore calls a Lua closure for every link, and that closure calls the native
  calculator. This is worse than October's calculator handed straight to `Path:Compute`
  (`docs/ns-performance-baseline.md` §"The soldiers' path cost, natively"), and it was taken on
  by `27fb08f` (sandcastle), "no native path spec while its strategy prices its path". Following
  is the engine's `PathFollower` (`path:Update`). The base's `Loco:Move` and `sv_model`'s rules
  run in Lua on every behaviour update.
- **Bot players** (`player.CreateNextBot2`, `ws_bot_soldier`). `MeshSearch` (the default) runs
  `RequestRoute` with Lua `avoid` (`doors:ShutIn`) and `body` (hull clearance) rules, then
  `RouteWaypoints` in Lua. `PlanRoute` (`A/sv_bot_soldier.lua:417`) then runs `StandOnRoute`
  and `RoundCorners`, which trace in Lua, and makes a `path_delegate`. On each look
  (`LOOK_INTERVAL` 0.2 s, `A/sv_bots.lua:27`), `path_delegate:Update` runs in Lua with traces
  (`CanWalkTo`, `Locomotion:Steer`, `BotSteering.Lean`) and hands `engine.Drive` a point. Keys
  are native every tick. `EngineSearch` (`ns_bots_routes_engine 1`) computes through a hidden
  `ws_bot_navigator` NextBot (`5635c827`).

### 1.4 Who reaches `Soldier:RequestRoute`

`Travel` (`A/nextsoldier/behaviors.lua:972`) gives a soldier whose `PlansRoutes ()` is true the
goal itself. Both bodies answer true (`E/npc_nextsoldier/sv_port.lua:148`,
`A/sv_bot_soldier.lua:211`). So `Travel:FollowRoute`, `Travel:Plan` and the shared
`RequestRoute`/`RouteResult`/`RouteStale` run only under `tests/fake_soldier.lua`, whose
`plansRoutes` defaults to false.

## 2. What NextBot2 already offers

| Facility | What it gives |
|---|---|
| `engine.ComputePath (path, bot, goal, spec)` (`NB/native/src/nb_locomotion/path_compute_bind.rs`, `1687dc4`) | The engine's own search, priced by our `IPathCost` in Rust. It reads area fields directly, takes the rise as the engine computes it, and reads the clearance memo and sprint links raw. Lua runs only on a memo miss. It accepts a CLuaNextBot and a NextBot player (`:407-419`, `PLAYER_INEXTBOT_OFFSET`). It refuses a spec with `cost` or `extra` |
| `nextbot2.locomotion.path_cost.New (spec)` and `PricedInLua` | The same price as a callable, and its Lua twin, held move by move (`tests/nextsoldier_path_cost_test.lua`) |
| `spec.annotations` | `{ closed, factors }` read raw for each link: a closed area is refused, and a step into a factored area is scaled (nav-annotations §4b) |
| `info_annotator`, `nextbot2.world.annotations` | `Drop{ kind, pos, radius, areas?, filter{ classes, entities, players, teams }, life?, name? }`, `Remove`, `RemoveByName`, `BriefBot (who)`. One told per audience and version |
| `must_pass` and `func_nav_prerequisite` | `Loco:Leg` and `NextWaypoint` (base_nextbot2 only) |
| `nextbot2_path_budget_ms`, `Path.NewBudget` | What path computes may spend in one tick together |
| `nav_route`, `retreat_search` | Lua planners over `navmesh_port`, for walkers that are not NextBots: `nextbot_walker`, and the legs' retreat (`NB/lua/nextsoldier/behavior/gib_behaviors.lua:49`) |
| `path_delegate` | TF2's PathFollower as a delegate, in Lua, for a body that is not a NextBot |
| `engine.Drive`, `nb_player/locomotion.rs`, `actors.rs` | A bot player's keys made natively every tick from standing orders. Its `ILocomotion` answers `GetRunSpeed`, and the slots can be taken over |
| foundation's `wetsands` crate, linked by path into `gmsv_nextbot2` | `Walker` (`F/native/src/wetsands/walker.rs`): every `wetsands.path` strategy as one formula over data, built from a strategy's `Model (limits, bot)` table by `walker_from` (`F/native/src/wetsands/bind.rs:192`) |

## 3. What moves, what stays, what is missing

### 3.1 Inventory of the per-link and per-tick Lua

| Lua on a hot path | How often | Becomes | Step |
|---|---|---|---|
| `PricedInLua` around the `Calculator` (enlisted NPCs) | per link | Rust: `engine.ComputePath` with `spec.walker` | 1.2, 1.3 |
| `SoldierPathCost` closure, `EngineCost`, `EngineKnown` cache checks | per compute | configuration: the spec's fields, held while they hold | 1.3 |
| `Doors_:ShutAreas` (`IsValid` and `GetInternalVariable` for each noted door) | per compute | configuration: annotations dropped by `NoteShut`, removed by the 1 Hz refresh | 2.2 |
| `ClosedFor`'s merge into the told | per refresh | configuration: annotations published by diff | 2.1 |
| `RequestRoute` rules `avoid`, `body` (bots) | per area or link reached | Rust: annotations plus the clearance memo in `engine.ComputePath` | 3.1 |
| navsearch stepping loop, `CheckYield` (bots) | per budget of expansions | Rust: the engine's search, one call | 3.1 |
| `RouteWaypoints` (bots) | per route | Rust: the computed path's own segments | 3.1 |
| `StandOnRoute`, `RoundCorners` traces (bots) | per route | Rust: the engine's `PathFollower` | 3.2 |
| `path_delegate:Update`, `CanWalkTo`, `Steer`, `Lean` (bots) | per look, 5 Hz | Rust: `PathFollower::Update` from the bot's Upkeep, with a native `ILocomotion` | 3.2 |
| `NavGraph:Cost`, `FillStep`, strategy `Cost` | per link, watched requests only | retired: debug reports come from `OnPathComputed` | 4.2 |
| `Travel:FollowRoute` and the port's `RequestRoute` | per tick, never reached live | retired (Decision D2) | 4.1 |
| `RefreshBlockers` scan | at most 1 Hz | stays Lua: it is the producer of world facts, now published as annotations | 2.1 |
| Lanes' and gates' `RequestRoute`, `Distances`, the mesh snapshot | per round or setup, in planning time | stays: the war's whole-mesh analyses on navsearch | none |
| `base_nextbot2` `Loco:Move`, `Plan`, and `sv_model`'s `Steering`, `Avoid`, `StepOff` (NPCs) | per behaviour update | Rust, but as NextBot2's own native ground locomotion, a plan of its own (§6). Out of this slice | none |

### 3.2 What NextBot2 lacks, and whose each piece is

| Missing | Whose | Why |
|---|---|---|
| `spec.walker`: a strategy's model priced inside `engine.ComputePath` and `path_cost` | NextBot2's. It names foundation's `Walker`, which is generic (TF2's `CTFBotPathCost` as data), and nothing of the war | Without it, any strategy other than the base rule costs a Lua call per link |
| `spec.rooms` (area id → team, the walker's spawn-room rule) and `spec.uncrossable` (from → to → true) | NextBot2's: a room table and refused links, as data | These are the two parts of the calculator's `Known` that annotations do not carry |
| `annotations` together with a strategy (today refused with `cost`) | NextBot2's | Nav-annotations phase 3 |
| `wetsands.path.Price (model, step)`, the Lua twin of `Walker.price` | foundation's | `PricedInLua` must price the same spec where the binary is absent. It is also the oracle |
| A bot player following the engine's `PathFollower` natively (`ILocomotion` `Approach`, `FaceTowards`, `IsStuck` answered in Rust, feeding drive) | NextBot2's (TF2's `PlayerLocomotion`) | Retires `path_delegate` for bot players |
| Publishing door, brush, hazard and engine-blocked closures as annotations | the war's (`sv_blockers`) | NextBot2 judges no door; the war tells it facts |

**Stays the war's, on navsearch:** the mesh snapshot (`NavMeshReady`), `SpawnRooms`,
`Distances`, wartactics' rooms and incursion (`A/sv_map.lua`), lanes, setup gates and hazards.
These are whole-mesh analyses made in planning time, not searches made per soldier.

## 4. Existing facilities (gmod-reuse)

| Need | Covered by | Use |
|---|---|---|
| Native route search on the live mesh | `engine.ComputePath` | Used and extended (`walker`, `rooms`, `uncrossable`) |
| A strategy's price in Rust | foundation's `Walker` and `walker_from` | Used: linked by path, no copy. A second implementation in `nb_locomotion` would duplicate it |
| Closures that bind some bots | `info_annotator` and annotations | Used: blockers become `no_pass` notes |
| A spec's per-link facts read raw | `spec.sprints`, `spec.annotations` (`path_compute_bind.rs`) | Followed for `rooms` and `uncrossable` |
| A bot player's per-tick move | `engine.Drive`, `nb_player/locomotion.rs`, `actors.rs` | Extended (step 3.2) |
| Path following | the engine's `PathFollower` (`Path ("Follow")`, `path:Update`) | Used for bot players in place of `path_delegate` |
| Group spacing | `nb_locomotion/group.rs` | Looked at in 3.2 for `BotSteering.Lean`. It is used if it answers the same need |
| Route parity checks | `tests/wetsands_path_model_test.lua` (models against costs), `nextsoldier_path_cost_test.lua` (twins) | Extended |
| The path budget | `nextbot2_path_budget_ms`, `Path.NewBudget` | Used for bot computes |

No new module and no new library. The only new mechanism is the native follower in 3.2, and it
is gated by an experiment (§5, step 3.2.0).

## 5. Steps

Each step is one commit, with its tests written first and seen failing, and behaviour preserved
except where a step says otherwise and names the decision. Run the touched groups with
`.workbench/bin/check/check_lua.sh --changed`, plus `nextsoldier`, `war` and `foundation` where
the step names them. Never `all`. Native changes are built by `check_lua.sh` (both passes) and
by `native_linux.py` for the server.

**Live checks** use dev instance 1, ctf_2fort, with
`mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0` and `mp_aiwar_team_size 8` (16 soldiers, 8v8,
never more). Each runs 150 s from the war's start and records:

- ticks a second;
- `aiwar_tick_probe` (the war's ms/s, its spread, the p99 of a tick);
- deaths, spawns and stuck recoveries;
- new `lua_errors`;
- each soldier's stack whole.

Step 0 (no commit) takes that baseline for NPCs (`ns_soldiers_actor npc`) and for bots
(`ns_soldiers_actor bot`) on this slice's base. Pass, at every live check, means:

- ticks a second within 1 of the baseline;
- the war's ms/s no worse than the baseline by more than twice its spread;
- deaths, spawns and recoveries comparable;
- no new `lua_errors`;
- each step's own observable, listed with the step.

### Part 1. The soldiers' paths priced natively (nav-annotations phase 3, revised)

**1.1 foundation: `wetsands.path.Price (model, step)` and a public `Walker` parse.** This step
enables the next ones and removes no Lua by itself.

- `F/lua/foundation/wetsands/path.lua` gains `Price (model, step)`, the Lua twin of
  `Walker.price`, operation for operation.
- `F/native/src/wetsands/bind.rs`'s `walker_from` becomes `pub fn walker_from_table (l: L, index: c_int) -> Result<Walker, String>`.
  It refuses a malformed model, where today it uses defaults.
- The native `wetsands.path` publishes `Price` too, so the twins match
  (`tests/foundation_twin_parity_test.lua`, a `LIBRARIES` line).
- Test, in `tests/wetsands_path_model_test.lua`: for every strategy and limits already there,
  over its `STEPS` steps, `Path.Price (S.Model (l, b), step) == S.Cost (step, l, b)` exactly,
  in both passes. A model missing `jumpScaled` is refused by name.

**1.2 NextBot2: `spec.walker`, `spec.rooms`, `spec.uncrossable`, and annotations alongside a
walker.** In `path_cost.rs`, `path_cost_bind.rs`, `path_compute_bind.rs` and
`sv_model.lua:PricedInLua`:

- `walker` is a strategy's `Model` table, parsed once at `New` or `ComputePath` by
  `walker_from_table`.
- `rooms` is area id → team, read raw.
- `uncrossable` is from id → to id → true, read raw.
- `cost` and `walker` together are refused.

A link's price, in this order, matching `NavSearch.Calculator` operation for operation:

1. `annotations.closed [to]` → IMPASSABLE;
2. `uncrossable [from][to]` → IMPASSABLE;
3. the clearance (`Area`, then `Link` unless it is a ladder) → IMPASSABLE where it does not fit;
4. `walker:price (Step{ traversable = true, room = rooms [to] or 0, attributes, distance = link_length, rise, so_far, area_id = to, penalized = false, ladder })`;
5. then `bound`, `links`, and `annotations.factors [to]` scaling `(price - so_far)`.

Without `walker`, today's base rule is kept unchanged. The Lua twin prices with `Path.Price`.

Tests, in `tests/nextsoldier_path_cost_test.lua` (nextsoldier group, both passes):

- over the existing mesh fixture, `path_cost.New (spec)` and `PricedInLua (spec)` price each
  move as `NavSearch.Calculator (Told{ closed, rooms, uncrossable }, HL2, SOLDIER_LIMITS, bot)`
  does, for the same closed, rooms and uncrossable sets;
- a closed annotation refuses under a walker;
- an avoid factor of 8 multiplies the walker's step and not `so_far`;
- `cost` with `walker` is refused, with a message naming both;
- `engine.ComputePath`'s price is the same Rust function as `path_cost`'s (one `price_link`), so
  the native pass covers it. Its engine half is checked live in 1.4.

**1.3 The war: enlisted NPCs on `engine.ComputePath`.** This removes `PricedInLua` and the
`Calculator` from every NPC link.

- `A/sv_obstacles.lua`: `SoldierPathCost` becomes `Controller:SoldierPathSpec (team, bot)`,
  `() -> { walker, rooms, uncrossable, annotations }` or nil while the mesh is not ready:
  - `walker = HL2Path.Model (HL2Path.SOLDIER_LIMITS, bot ())`;
  - `rooms = npcs:SpawnRooms ()`;
  - `uncrossable = npcs.navUncrossable`;
  - `annotations = { closed = ClosedFor (team) ∪ doors:ShutAreas (team).areas ∪ the annotator's closed for the bot, factors = the annotator's factors }`,
    held while the blocker generation, the door stamp and the annotator's version hold.

  This is phase 3's "the war's told merges the annotations", now on NextBot2's seam.
- `A/sv_enlist.lua:79`: `ent.PathSpec = self:SoldierPathSpec (...)`.
- `E/npc_nextsoldier/locomotion/sv_locomotion.lua`: `NativePathSpec` returns the base's spec
  with `PathSpec ()`'s fields set, and nil (no path yet) while it gives nil, as `NoPath` does
  today. `GetPathGenerator` builds `PricedInLua` of the same spec, so a debugger's recorded
  costs agree.
- `sv_probe.lua`'s path follower takes the same spec.
- Tests, `tests/aiwar_npc_soldier_test.lua` (war group):
  - an enlisted NPC's `NativePathSpec ()` has `walker` equal field by field to
    `HL2Path.Model (SOLDIER_LIMITS, bot)`, and no `cost`;
  - a door noted shut to its team puts the door's areas in `annotations.closed`;
  - text ratchet: no source under `E/npc_nextsoldier/` or `A/` calls `PathCost (`.

**1.4 Live check.**

- A new dev probe, `addons/sandcastle_dev/lua/sandcastle_dev/probes/aiwar_route_parity.lua`,
  computes 20 goals per team on ctf_2fort both ways: `Path:Compute` with the old `Calculator`,
  and `engine.ComputePath` with `SoldierPathSpec`. It returns the area lists. Pass: 40 of 40
  alike. A difference is a defect of 1.2, unless it is traced to the engine's rise against the
  snapshot's, which is then recorded here and decided before 1.3 lands.
- The §5 run for NPCs, plus the nb2 debug path report (`OnPathComputed`) of a watched soldier
  showing strategy `npc_nextsoldier:engine.ComputePath`.

### Part 2. Blockers as annotations

**2.1 `RefreshBlockers` publishes its closures.** This removes the per-refresh merge.

Each set becomes a named `no_pass` note on the annotator, with `areas` given and `pos` at the
blocker's centre:

| Closure | Filter | Name |
|---|---|---|
| A door that blocks team T | `teams = { T }` | `ws_door:<entindex>` |
| A door that blocks any team (`Doors.ANY`) | none | `ws_door:<entindex>` |
| A solid brush | none | `ws_brush:<entindex>` |
| A disabled hazard area | none | `ws_hazard` |
| The engine's `IsBlocked (T)` areas, door areas excepted | `teams = { T }` | `ws_engine:<T>` |

Only sets that changed are removed and dropped again, by comparing them with the last refresh.
An unchanged refresh bumps no version. `ClosedFor` stays, for navsearch's readers (lanes,
gates). `SoldierPathSpec`'s merge drops `ClosedFor`.

Tests, `tests/npc_door_flags_test.lua` with a fake annotator (`nextbot2.world.annotations.New`
with an `areasNear` port):

- a door shut to RED yields one note binding RED with the door's areas;
- opened, the note is removed;
- refreshed again unchanged, the version is the same;
- a brush note has no filter.

**2.2 Doors noted shut become notes; `ShutAreas` leaves the compute.**

- `Doors_:NoteShut` drops `ws_shut:<entindex>` (`teams` = the teams noted).
- The "seen open, or gone" check (`Doors.StaysShut`) moves from `ShutAreas`, which runs per
  compute, to the war's 1 Hz blocker refresh, which removes the note.
- `SoldierPathSpec` stops passing `annotations`. The base's `PathCostSpec` supplies them through
  `ENT:PricedAnnotations ()` (`sv_locomotion.lua:647`, the "not cost" guard now reads "not
  walker-less cost").
- `ShutIn` reads the annotator for the bots until Part 3.
- Tests (war group): noting a door drops one note; the door opening removes it at the next
  refresh; a spec built after the note binds it through `PricedAnnotations`.

**2.3 Live check.** The §5 run for NPCs.

- `nextbot2.world.Annotator ():Notes ()` lists the doors on ctf_2fort during setup.
- They are gone once the gates open.
- `aiwar_route_parity` passes again, the old way now taking the notes' closed sets.

### Part 3. Bot players on NextBot2

**3.1 Bot routes from `engine.ComputePath` on the bot itself.** This removes navsearch stepping,
the Lua rules and `RouteWaypoints` for bots.

- `BotSoldier:RouteSpec ()`:
  - `walker = TFBot.Model (LimitsOf (ply), self:PathBot ())`;
  - `rooms`, `uncrossable`;
  - `clearance = self:Body ()`;
  - `annotations = Annotator ():BriefBot (who)`, where `who` is the player, its team and
    `player = true`;
  - `bound` and `links`, as base_nextbot2's `ComputePath` sets them.
- `RouteSearch` becomes one task in the war's plans:
  1. hold a `Path ("Follow")` on the soldier;
  2. call `engine.ComputePath (path, ply, goal, spec)` within `nextbot2_path_budget_ms`
     (`Path.NewBudget`), and wait a tick when the budget refuses;
  3. take the points from `path:GetAllSegments ()`;
  4. hand them to `PlanRoute`'s `Lay`, so `StandOnRoute`, `RoundCorners` and `path_delegate`
     are unchanged for now.
- Delete `MeshSearch`, `EngineSearch`, `Navigator`, `PrepareRoutes`, `RouteCost`, the convar
  `ns_bots_routes_engine` and `ws_bot_navigator`, if nothing else makes one.
- `G/sv_next_soldiers.lua`'s `Soldier:RouteCost` moves to the same spec.

Behaviour changes in one respect: the points are the engine's placement, not `RouteWaypoints`'
imitation of it. The live A/B below decides it.

Tests (`tests/aiwar_bot_soldier_test.lua`):

- the route search calls a fake `engine.ComputePath` once, with `spec.walker` equal to
  `TFBot.Model (...)`, no `cost`, and `clearance` the body's;
- the fake npc feature's `RequestRoute` raises if it is called;
- the plan lays the segments' positions;
- text ratchet: `A/` names neither `ws_bot_navigator` nor `MeshSearch`.

Live: the §5 run for bots; no `ws_bot_navigator` entity exists; the bots' share of the searches'
slice (`SearchesRunning`) is 0 outside lanes and gates.

**3.2 Bot players follow the engine's `PathFollower` natively** (Decision D3). This removes
`path_delegate`, `StandOnRoute`, `RoundCorners`, `Steer` and `Lean` from every look.

- **3.2.0, an experiment, no commit to the game.**
  `.workbench/experiments/bot-player-pathfollower/` asks: "Does `PathFollower::Update`, called
  on a CLuaNextBotPlayer's INextBot, drive it along the path through its `ILocomotion`'s
  `Approach` and `FaceTowards`, once those slots are answered?" Its README records the answer.
  A no stops 3.2. Bots keep `path_delegate`, and the operator is told what failed.
- **3.2.1, NextBot2's native `PlayerLocomotion`.** `nb_player/locomotion.rs` answers:
  - `Approach (goal)`: sets drive's move target this tick;
  - `FaceTowards`;
  - `Jump`, `ClimbUpToLedge`;
  - `IsStuck` and `ClearStuckStatus`: TF2's stuck rule, in Rust;
  - `GetDesiredSpeed`;
  - `IsAreaTraversable`.

  `engine.Drive (ply, orders)` takes `orders.path`, a `Path` userdata or nil. With one, the
  bot's Upkeep (`main_nextbotplayer`) calls the engine's `PathFollower::Update (bot)` every
  tick before it makes the keys.

  Tests:
  - Rust unit tests: `Approach` sets the move yaw drive turns into keys; stuck after its time
    without headway;
  - LuaJIT: `orders.path` is accepted, and refused when it is not a Path.

  Nothing here names the war.
- **3.2.2, the war's bots use it.** `PlanRoute`'s `Lay` is replaced by
  `SendOrders{ path = path }`. `PathWalker` and `self.walk` go, and `path_delegate` is no longer
  required by `A/`. A route's corners and floor are the follower's. `BotSteering.Lean` and
  `Spread` move onto `nb_locomotion/group.rs` if it gives the same push, and otherwise stay a
  per-look standing order (data), not a steer.

  Tests (war group):
  - text ratchet: `A/` does not name `path_delegate`, `StandOnRoute` or `RoundCorners`;
  - a fake drive receives the path once a route, and nothing per look.

  Live: the §5 run for bots, plus captures in 150 s within the baseline's spread, and the stuck
  recoveries no more than the baseline's plus its spread.

### Part 4. Retire what nothing reads

**4.1 The never-reached route branch** (Decision D2). After slice 3, this is in
`trait_soldier.lua`.

- Delete `Travel:Plan`, `FollowRoute` and the `PlansRoutes ()` test.
- Delete the trait's `RequestRoute`, `RouteResult` and `RouteStale`, and `PlansRoutes` from
  `nextsoldier.behavior.PORT`'s `METHODS`.
- `tests/fake_soldier.lua` and its tests change, and the commit says why.

**4.2 `sv_routes` and `sv_blockers` shrink.**

- Delete `NavGraph`, `FillStep`, the watched-search branch and `ObserveRoute`'s use from
  `RequestRoute`. nbdebug reads `OnPathComputed`.
- Delete `RequestRoute`'s `body` option.
- Delete `EngineKnown`, `EngineCost` and `SearchKnown`'s `crossing` variant once no reader is
  left.
- `EnginePathCost` stays while `E/base_nextsoldier_npc.lua`'s bosses use it (a follow-on, §6).
- `sv_blockers` keeps every reader of §1.2 and the publisher of 2.1.

Tests: `tests/suites_test.lua` and `tests/ws_root_modules_test.lua` stay green, and a text
ratchet confirms that no source names `NavGraph` or `FillStep`.

**4.3 Docs.**

- CLAUDE.md:
  - `graph.pathfinder`'s HL2-NPC line;
  - NextBot2's index: the spec's `walker`, `rooms`, `uncrossable`, and `engine.Drive`'s `path`;
  - the bot player's locomotion.
- `nav-annotations-plan.md`: phase 3 is done as revised here.
- This plan's status.

## 6. Where this slice sits, and what follows it

- **After soldier-entities slice 3, before slice 4** (Decision D1).
  - Slice 3 moves `A/sv_soldier.lua` into `trait_soldier.lua`, which step 4.1 edits. Starting
    after it avoids a merge on that file.
  - Parts 1 and 2 touch `npc_nextsoldier/locomotion/sv_locomotion.lua` (`NativePathSpec`,
    `GetPathGenerator`), `A/sv_enlist.lua`, `A/sv_obstacles.lua` and
    `G/features/npc/sv_blockers.lua`. They do not touch the soldier port's methods.
  - Part 3 shrinks the bot port (`A/sv_bot_soldier.lua`, `A/sv_bot_walk.lua`), which slice 5
    moves out of the controller. Done first, slice 5 moves less.
  - Step 4.1 removes behaviour code slice 4 would otherwise move.
- The soldier port changes only in 4.1: `PlansRoutes`, `RequestRoute`, `RouteResult` and
  `RouteStale` go. `nextbot2.host` and `nextsoldier.host` do not change.
- **Follow-ons, not in this slice:**
  - NextBot2's native ground locomotion: `Loco:Move`, `Plan`, and `sv_model`'s `Steering`,
    `Avoid`, `StepOff` and rappels in Rust. This is the NPCs' per-tick Lua, and NextBot2's for
    every class.
  - The bosses' `EnginePathCost` on a walker spec.
  - Door facts from the doors' own outputs in place of the 1 Hz poll.

## 7. Judgment calls (made here; the operator may revisit)

1. **NextBot2 prices with foundation's `Walker` linked by path**, not a copy in `nb_locomotion`,
   and not a cross-binary C interface to the `Calculator` userdata. `gmsv_nextbot2` already
   links foundation's crate, and a userdata made by another DLL's Rust types is not safe to read.
2. **Phase 3 revised.** Annotations price over the walker inside NextBot2 (1.2), so navsearch's
   told gains no `factors`. Nothing left on navsearch (lanes, gates) needs annotations' factors.
   The lanes' own penalty is the walker's `lane_penalty`.
3. **The spawn-room rule stays the walker's** (`spec.rooms`), not a set of team-filtered
   `no_pass` notes. It is TF2's own locomotion rule, and the round-won exception lives in the
   model.
4. **`rooms`, `uncrossable` and `annotations` are read raw for each link**, as `sprints` is,
   rather than as native userdata the twin owns. This is the existing practice
   (nav-annotations §4b). If 1.4 measures the reads, they become userdata in a later step.
5. **Bot computes run on the main thread, synchronously, under the path budget.** Today they
   run in asynchronous slices of navsearch. A full-mesh `engine.ComputePath` took 0.27 ms
   (`1687dc4`). The live check holds it to the baseline.
6. **`RefreshBlockers` keeps its 1 Hz poll** and publishes by diff. It is not a hot path.
   Event-driven doors are a follow-on.
7. The interim merged told in 1.3 lasts one part. It keeps each step's behaviour exact.

## 8. Risks

- **The engine's rise against the snapshot's rise.** These may differ on a few links, and
  routes would then differ. 1.4's parity probe catches it before any soldier moves.
- **A bot player under the engine's `PathFollower` is unproven.** 3.2.0 is its gate, and bots
  keep `path_delegate` if it fails.
- **Bot routes change.** The engine places points differently from `RouteWaypoints` (3.1), and
  the follower handles corners differently (3.2). The A/B live checks decide.
- **A capture changes many doors at once.** Many notes change, each a version bump and a told
  rebuilt per audience on the next brief. Batch the refresh's drops under one version if the
  check shows a spike.
- **Conflicts with slices 3–5** on `sv_soldier.lua` or the trait, `sv_bot_soldier.lua` and
  `behaviors.lua`. The ordering in §6 avoids them.

## 9. Decisions (the operator's, taken 2026-12-13)

D1, D3 and D4 the operator decided as recommended; D2 is a technical call, taken as
recommended (retire).

- **D1. Placement:** after soldier-entities slice 3 lands, before slice 4. *Recommended: yes.*
- **D2. Retire the "soldier that does not plan its own routes" branch** (`Travel:FollowRoute`,
  the port's `RequestRoute`, `RouteResult`, `RouteStale` and `PlansRoutes`). No live soldier
  reaches it. *Recommended: retire.*
- **D3. Bot players follow the engine's `PathFollower`** through a native `PlayerLocomotion`,
  as TF2's bots do. This replaces `path_delegate`, and the war's bots will walk corners and
  floors the engine's way. *Recommended: yes, gated by 3.2.0 and the A/B check.*
- **D4. Closures bind every NextBot2 bot of the team**, not only the war's soldiers. A shut door
  then also stops an `ns_soldier_add` bot or a path follower of that team, and a solid brush
  stops every bot. *Recommended: yes. They are facts of the world, as TF2's nav mesh blocks are.*
