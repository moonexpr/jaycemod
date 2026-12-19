# The AI war's routes on NextBot2: plan

Status: approved 2026-12-13 (§9's decisions taken), condensed into two checkpoints (§5) to
land the same day; it runs after soldier-entities slice 3, before slice 4. Checkpoint 1 is built
and checked live; checkpoint 2 is built (items 1 to 3), its live check next.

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

## As revised by the review of foundation#4 (2026-12-13)

The sections below say `spec.walker` and `wetsands.path.Price`, as first built; the search they
call `wetsands.navsearch` is `graph.meshsearch` since (named so throughout), and foundation's
`source` constants are NextSoldier's (`docs/native-foundation-plan.md`). The operator's
review of foundation#4 changed how the walker reaches the search: NextBot2 knows no walker
type, and foundation gains nothing for it (foundation#4 is dropped; `addons/foundation` is at
its main).

- **NextBot2 prices by a registered pricer.** `nextbot2_api` gains `nb_locomotion::path_pricer`:
  a binary registers a `PathPricer` (a function, the state it owns, its destructor, whether it
  reads attributes) through the `PathPricers` table and gets a handle back, the Lua value a spec
  carries as `spec.pricer`. `price_link` calls the pricer where it called the walker, once a
  link, native to native, with a `PathStep` (traversable, room, attributes, distance, rise,
  so_far, area id, ladder); the order around it is unchanged. The table is its own
  (`NextBot2PathPricers001` in the registry, version 1), beside `NextBot2Interface001` and
  versioned the same way: the engine's interface exists only on a server the engine binds, and
  a path's cost is published on every build (the LuaJIT tests, Linux).
- **NextSoldier's binary registers the walker.** `nextsoldier.engine.CreatePathWalker (model)`
  reads a strategy's `Model` once (`native/nextsoldier`'s `nb_locomotion::path_walker`: a
  malformed model refused by the field's name), builds foundation's `Walker` through its public
  fields, and registers it. NextBot2 owns it from then and frees it once: when Lua collects the
  handle, or when either binary closes. A handle whose pricer has been released refuses every
  link.
- **The Lua twin is NextSoldier's.** `nextsoldier.locomotion.path_walker`: `Price (model, step)`
  (what `wetsands.path.Price` was) and `New (model)` → the handle and the twin, a spec's `pricer`
  and `pricerTwin`. `PricedInLua` prices by `spec.pricerTwin` (`Price (step)`, `attributes`) and
  names nothing of NextSoldier.
- **Callers.** `SoldierPathSpec`, `BotSoldier:RouteSpec ()` and `ns_soldier_add`'s bots build
  their spec's two fields with `PathWalker.New`; `aiwar_route_parity` reads them through
  `GetNativePathSpec`.

Still open from the same review ("if it is not pure arithmetic or general modelling, move it out"
of foundation): the strategies themselves (`wetsands.path` and its parts, `Walker.price`) are
game rules and are to leave foundation for NextSoldier. `wartactics.lanes` reads
`wetsands.path` and its `hl2` part and may not read NextSoldier, so the move waits on the
operator's choice of where the lanes' strategy gets its price.

Paths: `G/` is `addons/sandcastle/gamemodes/wetsands/gamemode/`, `E/` is
`addons/sandcastle/gamemodes/wetsands/entities/`, `NB/` is `addons/nextsoldier/`, `F/` is
`addons/foundation/`, and `A/` is `G/battle_brawlers/`.

## 1. What `sv_routes` and `sv_blockers` do today, and for whom

### 1.1 `G/includes/npc_manager/sv_routes.lua` (492 lines)

| Piece | What | Read by |
|---|---|---|
| `NavMeshReady` (`:223`) | Builds the `graph.meshsearch` mesh snapshot as a sliced task: every area, its floor links and ladders, `WS.NavLinkCrossable` asked of every link (kept as `navUncrossable`). Built once a map, and again on `NavLinked` | `A/sv_map.lua:55` (wartactics rooms and incursion), `A/sv_lanes.lua:199` (`NavSearch.Distances`), and everything below |
| `EngineKnown`, `EngineCost` (`:43`, `:94`) | A team's `NavSearch.Told` (closed areas from `ClosedFor`, the noted shut doors passed as `also`, spawn rooms, uncrossable links), and a `NavSearch.Calculator` over it: the `IPathCost` given to `Path:Compute` | `A/sv_obstacles.lua:417` (`SoldierPathCost`, the enlisted NPC's `PathCost`); `A/sv_bot_soldier.lua:283` (`RouteCost`, the bot's engine search, off by default); `G/sv_next_soldiers.lua:132` (`ns_soldier_add` bots) |
| `EnginePathCost`, `ProbedCost` (`:103`, `:116`) | A per-compute cost maker, wrapped per link when a path profile watches | `E/base_nextsoldier_npc.lua:177`, for bosses with a `variant.PATH` (not the war) |
| `NavGraph`, `FillStep` (`:132`, `:22`) | `graph.pathfinder`'s graph in Lua. `Cost` builds a step and calls the strategy's Lua `Cost` | Only a watched request (`pathWatch`, set by nbdebug, `:324`) |
| `RequestRoute` (`:289`) | An asynchronous search, stepped in `SEARCH_SECONDS` slices on the `searches` schedule. It is native `NavSearch.New` over `SearchKnown`, and Lua `rules` are asked once per area and per link where the request has `avoid` or `body` | Bot players (`A/sv_bot_soldier.lua:308`, `MeshSearch`, the default); lanes (`A/sv_lanes.lua:298`); setup gates (`A/sv_obstacles.lua:67`); the shared port's `Soldier:RequestRoute` (`A/sv_soldier.lua:135`), which no live soldier reaches (§1.4) |
| `RouteWaypoints` (`:455`) | Lays points along a route of areas the way `Path::Compute` places them (`nextbot2.world.portal`), plus lane middles and drops | Bots (`A/sv_bot_soldier.lua:322`), lanes (`:316`), gates (`A/sv_obstacles.lua:77`), the shared port (`A/sv_soldier.lua:153`), `G/includes/npc_manager/sv_profile.lua:149` |

**HL2 NPCs.** CLAUDE.md says `graph.pathfinder` is "the routes of HL2 NPCs
(`includes/npc_manager/sv_routes.lua`)". Nothing outside `A/` calls `RequestRoute`. The Lua
pathfinder runs only for a request nbdebug watches. No HL2 NPC is routed by this file today.
Step 4.3 corrects the line.

### 1.2 `G/includes/npc_manager/sv_blockers.lua` (363 lines)

| Piece | What | Read by |
|---|---|---|
| `SpawnRooms`, `SpawnRoomTeam` | The areas in `func_respawnroom`s and the team each belongs to, found again on round and room events | `EngineKnown`/`SearchKnown` (the walker's spawn-room rule); `A/sv_classes.lua:35`; `A/sv_lanes.lua` (five places); `G/includes/haunting/sv.lua:36`; `G/includes/boss_timer/sv.lua:62` |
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
- **Bot players** (`player.CreateNextBot2`, `player_beachbot`). `MeshSearch` (the default) runs
  `RequestRoute` with Lua `avoid` (`doors:ShutIn`) and `body` (hull clearance) rules, then
  `RouteWaypoints` in Lua. `PlanRoute` (`A/sv_bot_soldier.lua:417`) then runs `StandOnRoute`
  and `RoundCorners`, which trace in Lua, and makes a `path_delegate`. On each look
  (`LOOK_INTERVAL` 0.2 s, `A/sv_bots.lua:27`), `path_delegate:Update` runs in Lua with traces
  (`CanWalkTo`, `Locomotion:Steer`, `BotSteering.Lean`) and hands `engine.Drive` a point. Keys
  are native every tick. `EngineSearch` (`ns_bots_routes_engine 1`) computes through a hidden
  `ws_bot_navigator` NextBot (`5635c827`).

### 1.4 Who reaches `Soldier:RequestRoute`

`Travel` (`SO/travel.lua`, then `A/nextsoldier/behaviors.lua:972`) gives a soldier whose `PlansRoutes ()` is true the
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
| `info_annotator`, `nav_notes` | `Drop{ kind, pos, radius, areas?, filter{ classes, entities, players, teams }, life?, name? }`, `Remove`, `RemoveByName`, `BriefBot (who)`. One told per audience and version |
| `must_pass` and `func_nav_prerequisite` | `Loco:Leg` and `NextWaypoint` (base_nextbot2 only) |
| `nextbot2_path_budget_ms`, `Path.NewBudget` | What path computes may spend in one tick together |
| `nav_route`, `retreat_search` | Lua planners over `navmesh_port`, for walkers that are not NextBots: `nextbot_walker`, and the legs' retreat (`NB/lua/nextsoldier/behavior/gib_behaviors.lua:49`) |
| `path_delegate` | TF2's PathFollower as a delegate, in Lua, for a body that is not a NextBot |
| `engine.Drive`, `nb_player/locomotion.rs`, `actors.rs` | A bot player's keys made natively every tick from standing orders. Its `ILocomotion` answers `GetRunSpeed`, and the slots can be taken over |
| foundation's `wetsands` crate, linked by path into `gmsv_nextbot2` | `Walker` (`F/native/src/meshsearch/walker.rs`): every `wetsands.path` strategy as one formula over data, built from a strategy's `Model (limits, bot)` table by `walker_from` (`F/native/src/meshsearch/bind.rs:192`) |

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

## 5. Two checkpoints

(§3, §6 and §7 cite the first draft's step numbers: 1.x, 2.x and 4.1 are checkpoint 1; 3.1,
4.2 and 4.3 are checkpoint 2; 3.2 is the D3 follow-on.)

The operator (2026-12-13): condense the plan into two checkpoints, to land the same day. Each
checkpoint is a few commits, each with its tests written first and seen failing, then one live
check. Run `.workbench/bin/check/check_lua.sh` for the groups touched (`nextsoldier`, `war`,
`foundation`, `features`, `ws`, `tooling` as they apply; never `all`), and `cargo test` and
`cargo clippy -- -D warnings` in each crate changed.

**A live check** uses dev instance 1 on ctf_2fort at 8v8 (`mp_aiwar_team_size 8`, 16 soldiers,
never more), runs 150 s, and records:
- ticks a second;
- `aiwar_tick_probe`'s war ms/s and its p99 tick;
- deaths, spawns and stuck recoveries;
- new `lua_errors`;
- each soldier's stack whole.

It passes when:
- ticks are within 1 of the baseline (slice 3's live check: NPCs 66.2, bots 66.9);
- the war's ms/s is no worse than the baseline by more than twice its spread;
- deaths, spawns and recoveries are comparable;
- there are no new `lua_errors`;
- the checkpoint's own observables hold.

### Checkpoint 1. NPCs priced natively, blockers as annotations

Built so far: 1.1 to 1.3 (foundation 0f92bb7, nextsoldier 95ea248, sandcastle db2e95d).
The parity probe of the live check is built too (`aiwar_route_parity`, `86e912f3`), and items 2
and 3.

As built, item 2:
- `RefreshBlockers` stays asked-for, at most once a second, as before: an enlisted soldier's spec
  maker asks it (and the doors' `ForgetOpened`) before each compute, in place of `ClosedFor`. No
  timer was added, so with nothing asking, the notes stand as last published.
- `nextbot2.world.doors`' `BlockedTeam` answers a team for no door today, only `ANY`: a
  `ws_door` note binds every bot until it does. The team-bound closures are `ws_engine:<T>` and
  the war's `ws_shut:<entindex>`.
- `ws_hazard` and `ws_engine:<T>` cover areas of the whole mesh, their `pos` the origin.
- `ws_shut` is dropped again, binding both teams, when a second team notes the same door shut.

As built, item 3:
- §1.4 was wrong in one place: a live soldier did reach the trait's `RequestRoute`. `Travel:Unstick`
  called `Travel:Plan` with each step aside, which started a search of the war's whose result no
  body read (`TakeRoute` ran only under `FollowRoute`). That call is gone with the rest, so a step
  aside costs no search; nothing a soldier does changes.
- Gone with the branch, as only it read them: `Travel:TakeRoute`, `Advance`, `SetRoute`,
  `StuckTarget`, the state's `route` and `routeIndex`, `LOOKAHEAD`, `REPATH_INTERVAL`,
  `REPATH_DISTANCE`, `CHASE_RANGE`, `CHASE_BACKOFF`, the ports' `ticket` and `result`, and the war
  report's "Route:" line (the debug overlay's `route` is sent empty).

1. **Prices in Rust** (built).
   - `wetsands.path.Price (model, step)` is the Lua twin of the native `Walker.price`, and a
     malformed model is refused by name.
   - NextBot2's spec takes `walker` (a strategy's `Model` as data), `rooms`, `uncrossable`, and
     annotations beside a walker, and refuses `cost` together with `walker`.
   - A link's price runs in this order, as navsearch's `Calculator`: closed annotation,
     uncrossable link, clearance, the walker's step, then bound, links and the annotation's
     factor.
   - Enlisted NPCs set `ent.PathSpec = Controller:SoldierPathSpec (team, bot)`, and their
     `GetNativePathSpec` gives `engine.ComputePath` that spec. `PricedInLua` and the `Calculator`
     leave every NPC link.
2. **Blockers publish themselves as annotations.**
   - The war's 1 Hz `RefreshBlockers` calls `ApplyNavAnnotations` (the operator's name for
     it: parameters put into effect), which drops a named `no_pass` note for each closure
     that changed, and removes it when the closure clears:
     - doors: `ws_door:<entindex>`, with the teams they block (none for `Doors.ANY`);
     - solid brushes: `ws_brush:<entindex>`;
     - disabled hazard areas: `ws_hazard`;
     - the engine's `IsBlocked (T)` areas: `ws_engine:<T>`.
   - Each note binds every NextBot2 bot of its team (D4).
   - Doors the war notes shut drop `ws_shut:<entindex>`. Their "seen open" check moves from the
     per-compute `ShutAreas` to the 1 Hz refresh.
   - `SoldierPathSpec` stops merging closures. The base's `GetPricedAnnotations` hands them to
     the search, and `ClosedFor` stays only for navsearch's whole-mesh readers (lanes, gates).
   - Tests (`npc_door_flags_test`, war group, over a fake annotator):
     - a door shut to RED yields one note binding RED;
     - opened, the note is removed;
     - a refresh with nothing changed bumps no version;
     - a brush note binds every team;
     - a spec built after a note binds it.
3. **The dead route branch goes** (D2). `Travel:Plan`, `FollowRoute`, the trait's
   `RequestRoute`, `RouteResult`, `RouteStale`, and `PlansRoutes` in the port's `METHODS` are
   deleted, and `tests/fake_soldier.lua` follows.
4. **Live check, NPCs.**
   - `aiwar_route_parity` (a dev probe) runs 20 goals per team with both pricings, the old
     `Calculator` through `Path:Compute` against `engine.ComputePath` with the spec. Pass:
     40 of 40 alike. A difference traced to the engine's rise against the snapshot's is
     recorded and decided.
   - The watched soldier's `OnPathComputed` names `npc_nextsoldier:engine.ComputePath`.
   - During setup, `Annotator ():Notes ()` lists the doors, which are gone once the gates
     open.
   - The §5 run passes.

**Checkpoint 1 built and checked live, 2026-12-13.** Probe 86e912f3; annotations sandcastle
14ae1e2; the dead branch sandcastle 2f86682, nextsoldier 4938e44.
- ctf_2fort, 16 NPCs, 150 s: 66.7 ticks a second, the war 27.8 ± 1.0 ms/s (p99 a tick
  4.81 ms) against 26.9 ± 1.0; 4 deaths, 11 recoveries (the earlier runs' rate: 7 in 120 s);
  all 16 enlisted with a walker spec and no `cost`, every stack whole, no `lua_errors`.
- `aiwar_route_parity`: 40 compared, 40 alike, none missing.
- cp_dustbowl, setup: `ws_door:*` notes for the gates and spawn doors, `ws_brush:*`,
  `ws_engine:2` and `:3`; the three stage gates' notes gone as setup ended (82 s). ctf_2fort
  has no gates: only `ws_engine:*` there.
- As built, against the first draft: live soldiers did reach `RequestRoute`, through
  `Travel:Unstick`, its result never read, so that call went too (and the war report's
  "Route:" line); the blocker refresh stays asked-for, not a timer; `ws_door` binds every
  bot, as `BlockedTeam` answers only `ANY` today; the seen-open check is
  `Doors_:ForgetOpened`, at 1 Hz.

### Checkpoint 2. Bot players on NextBot2's search, and the Lua route graph retired

1. **Bot routes from `engine.ComputePath` on the bot itself.**
   - `BotSoldier:RouteSpec ()` gives `walker = TFBot.Model (LimitsOf (ply), PathBot ())`,
     `rooms`, `uncrossable`, `clearance = Body ()`, `bound` and `links`. The annotations
     binding the bot come through the base.
   - The route task holds a `Path ("Follow")` on the soldier and computes it under
     `nextbot2_path_budget_ms`, waiting a tick when refused. It lays the segments' points
     through `PlanRoute`'s `Lay`, so `path_delegate` still follows them until D3's
     experiment.
   - `MeshSearch`, `EngineSearch`, `Navigator`, `PrepareRoutes`, `RouteCost`,
     `ns_bots_routes_engine` and `ws_bot_navigator` are deleted.
   - Tests (`aiwar_bot_soldier_test`):
     - a fake `engine.ComputePath` is called once, with the walker and the body's clearance,
       and no `cost`;
     - the npc feature's `RequestRoute` is never called;
     - the segments' points are laid;
     - a ratchet that `A/` names neither `ws_bot_navigator` nor `MeshSearch`.
2. **`sv_routes` and `sv_blockers` shrink to their whole-mesh readers.**
   - Delete `NavGraph`, `FillStep`, the watched-search branch, `RequestRoute`'s `body` option,
     `EngineKnown`, `EngineCost` and `SearchKnown`'s crossing variant.
   - Keep the mesh snapshot, which wartactics' rooms and incursion, lanes, gates and spawn
     rooms read, and `EnginePathCost` while the bosses use it.
   - Add a ratchet that no source names `NavGraph` or `FillStep`.
3. **Docs.**
   - CLAUDE.md: the `graph.pathfinder` line no longer says HL2 NPCs; NextBot2's spec fields;
     the bot player's locomotion.
   - `nav-annotations-plan.md`: phase 3 is done as revised here.
   - This plan's status.
4. **Live check, NPCs and then bots.**
   - The §5 run for each.
   - No `ws_bot_navigator` exists.
   - The bots' share of the searches' slice (`SearchesRunning`) is 0 outside lanes and gates.

**Checkpoint 2 built (items 1 to 3), 2026-12-13.** As built, against the list above:
- **Where the search lives.** NextBot2 gained the pieces a bot player's search needs, each
  generic: `Path.SharedBudget ()` and `Path.ComputeBudgeted (path, bot, goal, spec)`
  (`nextbot2_path_budget_ms` moved from base_nextbot2's locomotion to `Path`, so NPCs and bot
  players spend one budget), `base_nextbot_player`'s `ComputePath (me, path, goal, spec)` and
  `GetPricedAnnotations (me)` ("through the base"), and `info_annotator`'s `BriefPathCost (bot)`.
  The war calls its bot's input controller; a watched search is reported as `OnPathComputed`.
- **`RouteSpec (goal)`** takes the goal, for the search's `bound`.
- **No Lua search behind it.** Without the binary's `engine.ComputePath`,
  `Path.ComputeBudgeted` refuses by name. The mesh search a bot fell back on is the one retired.
- **`ns_soldier_add`'s bots** (`sv_next_soldiers.lua`) used the navigator and `EngineCost` too,
  so they moved with the war's: the same spec, `Path.ComputeBudgeted` from their steer.
- **`SearchKnown`'s crossing variant stays.** The lanes' `RequestRoute` still passes
  `crossable = WS.NavLinkCrossable`, which that variant tells the search as data; without it
  the lanes would ask Lua a link. Only the bots' use of it went.
- **`EngineKnown` and `EngineCost` are gone as the controller's methods**, but `EnginePathCost`
  (kept for the bosses) needs what they made: it holds a team's `Told` itself, a local of
  `sv_routes.lua`. `aiwar_route_parity` makes its old calculator itself for the same reason.
- **`sv_blockers` lost nothing**: every method of it still has a whole-mesh reader, or the
  bots' `BlockerGeneration`.
- With the watched search went `ObserveRoute`, `PublishRoute` and `search_step`'s `watched`
  and `body` cases.

**Checkpoint 2 built and checked live, 2026-12-13** (bot routes: nextsoldier 8cc03a1,
sandcastle 5a44cdc; the route graph: sandcastle 22eefc3; docs: nextsoldier d567dcf), on the
branch with the review's names and vfs merged in.
- NPCs, ctf_2fort 8v8, 150 s: 66.5 ticks a second, the war 30.9 ± 1.0 ms/s (p99 a tick
  5.63 ms), 0 deaths, all 16 enlisted, no `lua_errors`; `aiwar_route_parity` 40 of 40 again.
  The war's figure is above the pass line (26.9 + 2 × 1.0); NPC runs today ranged 24.7 to
  30.9 on fights that differed, so it is recorded, not explained.
- Bots, 8v8: 66.7 ticks a second, 16 enlisted, all 16 moved, 9 deaths and 11 spawns, 6
  recoveries, no `ws_bot_navigator`, `SearchesRunning` 0, no `lua_errors`. The war 260.6 ±
  6.2 ms/s in one 150 s run and 181.0 ± 6.8 in the next (120 s, methods wrapped); the code
  before it, same server, 214.6 ± 8.1 plus 11.0 of route searches (`Think/ws_npc_spawners`,
  now 1.8). Fights differ too much run to run for a verdict on cost: neither a gain nor a
  loss is shown. One tick of 155 ms in `Think/ws_aiwar_bots` in the second run (69 before):
  to watch.
- As built: `SearchKnown`'s crossing variant stays (lanes pass `crossable`);
  `EngineKnown`/`EngineCost` survive only inside `EnginePathCost` for the bosses;
  `ns_soldier_add` bots moved to the same search; the path budget is `Path`'s, shared by NPCs
  and bots; bot routes need the binary's `engine.ComputePath`.

**Live after the review of foundation#4, 2026-12-13** (the walker registered with NextBot2 from
the nextsoldier binary: nextsoldier f05be33, sandcastle 6cacc75; foundation back at its main).
ctf_2fort 8v8 on the new binaries: `nextsoldier.engine.CreatePathWalker` a function; 16 NPCs,
each spec with a `pricer` and no `cost`; 66.5 ticks a second, the war 26.6 ± 1.1 ms/s (p99 a
tick 5.09 ms); `aiwar_route_parity` 40 of 40; then 16 bots for 120 s, 12 deaths, no
`lua_errors`; a map change after, no crash.

**Live after the walker left foundation, 2026-12-13** (foundation e63a747, nextsoldier 4988b1e,
sandcastle 0f45582, wartactics 176eeb4), ctf_2fort 8v8, both binaries rebuilt: no
`wetsands.path`; `CreatePathWalker` and `CreateSearchWalker` functions; navsearch native. 16
NPCs, 150 s: 66.3 ticks a second, the war 29.5 ± 1.5 ms/s (p99 a tick 5.52 ms), 3 deaths, 6
recoveries, parity 40 of 40, lanes planned for both teams (five each), no `lua_errors`; one
tick of 449 ms in the window, unexplained. 16 bots, 120 s: 22 deaths, worst tick 185 ms, two
over 100 ms, no `lua_errors`. A map change after, no crash. Not checked: a boss's paths, the
setup gates' routes.

### After the two checkpoints: bot players on the engine's `PathFollower` (D3)

This is gated, and starts with an experiment. `.workbench/experiments/bot-player-pathfollower/`
asks whether `PathFollower::Update`, called on a CLuaNextBotPlayer, drives it through its
`ILocomotion`'s `Approach` and `FaceTowards`.

If yes:
1. NextBot2's native `PlayerLocomotion` (`nb_player/locomotion.rs`) answers `Approach`,
   `FaceTowards`, `Jump`, `ClimbUpToLedge`, TF2's stuck rule, `GetDesiredSpeed` and
   `IsAreaTraversable`.
2. `engine.Drive` takes `orders.path`, and the war's bots send their path once a route.
3. `path_delegate`, `StandOnRoute`, `RoundCorners`, `Steer` and `Lean` leave every look.

The bots switch only if an 8v8 A/B shows captures and stuck recoveries within the baseline's
spread. If the experiment answers no, the bots keep `path_delegate`, and the operator is told
what failed.

**The experiment's answer (2026-12-14): yes, with conditions.** Its README has the numbers; in
short, on ctf_2fort, one bot a run, 32 runs, no crash, assertion or Lua error:

- `PathFollower::Update` takes a bot player's INextBot (GMod's own `Path:Update` passes it one),
  and run from the bot's Upkeep with its `ILocomotion` answered in Rust it calls `Approach` and
  `FaceTowards` once an update each. The bot walked 2600 units down the base's stairs in 11.8 s,
  the same as `path_delegate`, three times of three, with no Lua in the tick.
- It moves only once more than those two are answered: `IsOnGround`, `GetRunSpeed`,
  `GetDesiredSpeed`, `GetStepHeight`, `GetMaxJumpHeight`, `GetDeathDropHeight`. The plain
  `ILocomotion` answers `GetFeet` (the player's origin) and runs its stuck monitor.
- It fails where the mesh misleads a walker, which is what the Lua steering is for. Out of
  BLU's spawn the path crosses the doorway inside a door frame, and the native bot never got
  through (three of three; answered from Lua it scraped through 2.4 s late); on the way to mid
  the path's one drop is at a point whose floor goes on, and no engine leg ever fell
  (`path_delegate`: 16.2 s). `PathFollower::Avoid` did not help at the frame, with
  `GetGroundNormal` answered or not.
- The engine's search stops at the area under a shut door unless the war's blockers have
  cleared its mark, as they do while the war runs.

So step 1 above is not enough for the switch, and the order changes:

1. As above, plus `IsOnGround`, the three heights, `GetGroundNormal` (a slot answering a
   reference, which the actors' table has no shape for) and a rule for `OnStuck`.
2. Before the bots switch: the jamb and the side drop solved natively, by laying the path's
   points where a body fits (the path's `ComputeAreaCrossing`, on NavGen+'s crossing lines and
   the clearance the spec already prices by) or by `sv_model`'s `Steer` and `StepOff` in Rust
   after the follower's goal. The second is §6's follow-on, NextBot2's native ground
   locomotion; D3 waits on one of them.
3. Then steps 2 and 3 above and the A/B.

Until then the bots keep `path_delegate`. The spike stays as `engine.ExperimentFollowPath`,
which nothing calls.

**As built (2026-12-14).** The product step, behind a switch that is off; the bots keep
`path_delegate` until the 8v8 A/B says otherwise. All of it is NextBot2's (`addons/nextsoldier`,
generic: it names nothing of the war), win64 only at first; linux64 too since 2026-12-16
(`path_follow_linux64.rs`).

1. **NextBot2's `PlayerLocomotion`** (`native/src/nb_player/locomotion.rs`, after the SDK's
   `NextBotPlayerLocomotion.cpp`). It answers `Approach`, `DriveTo`, `FaceTowards`, `Jump`,
   `JumpAcrossGap`, `ClimbUpToLedge`, `IsClimbingOrJumping`, `IsClimbingUpToLedge`,
   `IsJumpingAcrossGap`, `IsOnGround`, `GetGroundNormal`, `GetStepHeight`, `GetMaxJumpHeight`,
   `GetDeathDropHeight`, `GetRunSpeed`, `GetWalkSpeed`, `GetDesiredSpeed`, `IsRunning`,
   `IsAbleToClimb`, `IsAbleToJumpAcrossGaps`; its body (`posture.rs`) `GetHullWidth`,
   `GetHullHeight`, `GetStandHullHeight`, `GetCrouchHullHeight`, `GetSolidMask`. The values are
   its `Measures` (`measures.rs`), parsed once at `engine.SetBodyMeasures (ply, measures)`, which Lua
   reads from the player (`base_nextbot_player`'s `GetBodyMeasures`). What it is told becomes the
   keys its drive already makes (a target, a look, a hop): the SDK presses its keys relative to
   the view, which is what the drive does.
   - Left to the engine's plain `ILocomotion`, as the SDK's `PlayerLocomotion` inherits them:
     the stuck monitor (`Approach` is passed on, so `IsStuck`, `GetStuckDuration`,
     `ClearStuckStatus` and `OnStuck` are the engine's, by TF2's rule), `GetFeet`,
     `IsAreaTraversable`, `IsPotentiallyTraversable`, `HasPotentialGap`, `IsGap`,
     `IsEntityTraversable`, `GetTraversableSlopeLimit`, `SetDesiredSpeed`. The drive's own
     rule answers a stall with a crouch jump, as before.
   - Not ported: ladders (`IsUsingLadder` is the plain one's: no), the gap jump's velocity set
     outright, `IsClimbPossible`'s wait for a stuck bot.
   - The slots asked, counted over the three routes with the locomotion audited (every slot an
     actor may take): those above, and of the plain one's `GetTraversableSlopeLimit`,
     `IsEntityTraversable`, `IsStuck`, `IsUsingLadder`, `SetDesiredSpeed`, `Update`. None is
     left answering nothing.
2. **The two failures were one**, and neither was the follower's. The engine lays a path's
   points by the mesh alone (`Path::ComputeAreaCrossing`: the point of the opening nearest where
   the path comes from; a drop's top where a hull pushed out from there first finds no floor),
   and ctf_2fort's mesh joins areas along more than a body can cross:
   - The door: areas 104 and 20 are joined across the doorway along 300 units of which 110 are
     the door; the crossing was at y -1375, the doorway's edge at -1385, and a bot player here
     is 48 wide (not the 26 of the base `IBody`, which the experiment's follower felt ahead
     with). With the right hull and mask answered the engine's own `Avoid` got through, 1.2 s
     late (9.4 s).
   - The drop: the edge of area 42 is open below only around x -30 to 0; the engine's top was
     at x -100, found "clear" by a hull that began inside the wall beyond the edge.
   - Solved at the path, natively, once a path: `engine.ComputePath`'s `spec.fit` (a bot
     player's measures) lays the computed path where that body fits before anything follows it
     (`nb_locomotion/path_fit.rs`, plain values; `path_segments.rs`, the path's own memory held
     to the SDK's layout before anything is written; `path_fit_bind.rs`, the engine's traces):
     a level leg the hull cannot be swept along is moved sideways by the least that clears it
     (the door's two points to y -1415), and a drop whose top has floor under it is moved along
     its opening to where the hull falls (to x -32). No steering was ported: `sv_model`'s
     `Steer`, `StepOff` and `Avoid` have no native twin and need none here.
3. **`engine.Drive` takes `orders.path`**: the engine's `PathFollower::Update` is run on the
   bot each tick of its upkeep, before its keys are made. The path is Lua's object, kept in
   Lua's registry by the bot's entity index while it is followed, taken onto Lua's stack for
   the length of each call and run only if it is still the one kept (`nb_player/follow.rs`,
   `follow_bind.rs`). `engine.DriveReport (ply)` says what was followed and asked. The
   experiment's entries are gone.
4. **The switches**, both off by default: `ns_bots_follow_engine` (the war's bots:
   `player_beachbot`'s route is then the engine's path, fitted, sent as its orders' path; its
   path delegate, `StandOnRoute`, `RoundCorners`, `Steer` and `Lean` are not run for it, and a
   look only asks whether its path still holds) and `nb2_walker_follow_engine`
   (`nextbot_walker`, for the experiment's routes). The Lua follower is not deleted: the A/B
   decides.

Measured (the experiment's README): the three routes, three of three each, within 0.1 s of
`path_delegate`; no `OnStuck`; no Lua call into `path_delegate`, `sv_model` or `nav_route` over
a route; no crash on a map change mid-route, a bot removed mid-route, a path recomputed,
replaced or dropped mid-route. Not measured here: the war at 8v8 with the switch on (the A/B),
ladders, a `CLIMB_UP` segment (no route here has one), linux64.

**The switch on by default (2026-12-15).** `.workbench/experiments/follower-gaps/` looked for
where the engine's follower fell short of Lua's: on 64 routes walked alone (the war's own bots,
pinned) and in 8v8 wars. Its README has every number.

- **On a route walked alone, nowhere.** The engine's follower finished as many routes and was a
  tenth faster over those both finished (864 s against 960 s over 53 routes, twice each). No leg
  needed `sv_model`'s `Steer`, `StepOff` or `Avoid`, a feeler or an aim ahead: none was ported.
- **In the war, two gaps, both closed natively** (nextsoldier `10b8aac`, sandcastle `bd876a7`):
  1. *A climb onto nothing.* The mesh holds two slivers 19 units over the floor of RED's upper
     spawn doorway; the engine's path climbs onto one, and its follower takes a `CLIMB_UP` for
     reached only once the bot's feet are a step above its foot, so it stood each bot at the
     threshold (13 of the engine's 17 stuck spells, 11 of its 19 recoveries). The fit now
     levels it first (`path_fit.rs`' `level`): a climb whose top has floor within a step of its
     foot is laid as a walk and written back as a segment on the ground.
  2. *A path walked to its end read as a stall.* The follower lets a path go at its end as on
     failing; the port told the trees `OnStuck` and planned again either way (189 and 254 times
     a leg against Lua's 10 and 12). The drive now judges the end in the tick the follower lets
     go (`follow.rs`' `judge_outcome`) and `engine.PathOutcome (ply)` says "arrived" or
     "failed"; the port holds an arrived route as one walked and calls only a failed one a
     stall.
- **After**, 8v8, two legs each: recoveries 1 and 1 with the engine's follower against 2 and 5
  with Lua's; stuck spells 2 (20 s) and 0 against 2 (16 s) and 3 (26 s); walks stalled 0 and 0
  against 19 and 16; no death by a hazard and 16 enlisted with either; ticks alike.
- So `ns_bots_follow_engine` and `nb2_walker_follow_engine` are 1 by default.
- **The Lua follower is not deleted, and step 3 above is blocked on it.** The binary follows
  paths on win64 only (`engine.DrivePathRefused`: `PathFollower::Update`'s slot is read from
  MSVC's `Path:Update`, and a path's layout is unchecked on linux64), so on a linux64 server,
  and for a bot whose keys are made in Lua, `FollowsEngine` is false and `path_delegate`,
  `StandOnRoute`, `RoundCorners`, `Steer` and `Lean` are what walks it. Beside the war's bots
  they are read by `sv_next_soldiers.lua` (`ns_soldier_add`'s bot players, which have no
  switch) and by `nextbot_walker` unbound; `nav_route` by the walker and `retreat_search`.
  What deleting needs first: the follower's slot and the path's layout read on linux64 and
  checked on a Linux server, and `sv_next_soldiers.lua`'s soldiers on `orders.path`.
- **The three readers, 2026-12-16** (`docs/indev-review.md`'s entry of that day). One is gone:
  `sv_next_soldiers.lua`'s bots are on `orders.path` (an enemy's body across their way stepped
  round at a look, which the engine's `Avoid` does not do head-on). Two stay. linux64 compiles
  with `native_linux.py` but `Path:Update` and the path's layout are still unread there: no
  Linux server ran on the machine the work was done on, so the refusal stands. And an unbound
  bot player is a real case (no binary: a 32-bit server, which `[native.linux32]` builds
  foundation alone for; a binding refused), for the walker and the war's bots alike, so the
  engine's follower can never cover every server. Step 3 is therefore not a clean-up but a
  decision: delete the Lua follower and with it bot players on servers without the binary, or
  keep both.
- **Decided and done, 2026-12-16:** bot players need the binary. A server without it refuses them
  (`nextbot2.player.Refused`), and the Lua follower, its switches and the unbound branches are
  deleted (`docs/indev-review.md`, "bot players need the binary"). `retreat_search` keeps its Lua
  search, its goal being unknown when it is asked.
- **linux64 follows paths, 2026-12-16** (nextsoldier `892bddb`): `Path:Update`'s slot and the
  path's layout are read from `server.so`, and the war was fought on a live Linux server.
- **Left:** the stair of nav area 399 (RED's side, near 995 2264 165) strands bots with either
  follower, Lua's more often; the engine's own stuck monitor fired in no leg, so a wedged bot
  has the drive's crouch jump and the observer; other maps, ladders and a real `CLIMB_UP` are
  unmeasured.

## 6. Where this slice sits, and what follows it

- **After soldier-entities slice 3, before slice 4** (Decision D1).
  - Slice 3 moves `A/sv_soldier.lua` into `trait_soldier.lua`, which step 4.1 edits. Starting
    after it avoids a merge on that file.
  - Parts 1 and 2 touch `npc_nextsoldier/locomotion/sv_locomotion.lua` (`GetNativePathSpec`,
    `GetPathGenerator`), `A/sv_enlist.lua`, `A/sv_obstacles.lua` and
    `G/includes/npc_manager/sv_blockers.lua`. They do not touch the soldier port's methods.
  - Part 3 shrinks the bot port (`A/sv_bot_soldier.lua`, `A/sv_bot_walk.lua`), which slice 5
    moves out of the controller. Done first, slice 5 moves less.
  - **As built (2026-12-13): slice 5b went first.** The bot port is the bot class's now, word for
    word: `E/nextbots/player_beachbot/sv_port.lua` (was `A/sv_bot_soldier.lua`: `PlanRoute`,
    `RouteSpec`, `RouteSearch`, `Steer`, `PathWalker`, the plans) and `sv_walk.lua` (was
    `A/sv_bot_walk.lua`: `WalkClear`, `CanWalkTo`, `Hop`), with `sv_legs.lua` and `sv_threats.lua`
    beside them. Those two are the files D3 edits: `path_delegate`, `StandOnRoute`, `RoundCorners`
    and the plans leave `sv_port.lua`. The paths in §1 and §5 above are as measured before the
    move. A reload of any file of the folder now reaches live bots' ports in place, which is what
    D3's A/B runs want.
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
  keep `path_delegate` if it fails. *Answered 2026-12-14: it walks, and fails at a door jamb
  and a side drop of the mesh's (§5's D3 section).*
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
  floors the engine's way. *Recommended: yes, gated by 3.2.0 and the A/B check.* *3.2.0's
  answer: yes, with conditions (§5): not before the mesh's jambs and side drops are solved
  natively.*
- **D4. Closures bind every NextBot2 bot of the team**, not only the war's soldiers. A shut door
  then also stops an `ns_soldier_add` bot or a path follower of that team, and a solid brush
  stops every bot. *Recommended: yes. They are facts of the world, as TF2's nav mesh blocks are.*

## 10. The walker out of foundation (2026-12-13)

The path strategies and the walker that prices them left foundation for NextSoldier, and the
whole-mesh search (`graph.meshsearch`: the lanes, the gates, the bosses' calculator) is priced
through a seam of foundation's own, as NextBot2's path cost is through `PathPricer`
(`docs/native-foundation-plan.md` says how). For the routes: a path spec's `pricer` is unchanged
(`nextsoldier.locomotion.path_walker.New`); a route request to the npc feature carries `pricer`
(`path_walker.NewPricer` of the war's model: `Map.SoldierPricer`) and `team` where it carried
`strategy`, `limits` and `bot`; a Told's `rooms` are its `marks`; a lane's penalised areas are its
walker's model's, read when the pricer is made, a leg at a time.
