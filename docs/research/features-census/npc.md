# npc

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`; the sandcastle checkout read is
`/home/user/sandcastle`, the same commit `addons/sandcastle` pins). Paths under
`gamemode/` are `addons/sandcastle/gamemodes/wetsands/gamemode/`; `entities/` is Wetsands'.
Rewritten from the `main`-era draft: what changed is listed at the end.

**What it is:** three jobs under one controller.
1. **The map's nav mesh as Wetsands' route searches see it**, a service in all but name: the spawn
   rooms' teams on nav areas, the blockers (doors, solid brushes, the engine's blocked flag, the AI
   war's disabled hazards) as closed areas per team and as `nav_notes` annotations, a
   `graph.meshsearch` snapshot of the mesh with its uncrossable links, budgeted whole-mesh route
   searches, waypoints along a route, and the bosses' path cost (`sv_blockers.lua`, `sv_routes.lua`,
   `route_ladders.lua`, `search_step.lua`). Read by the AI war, both soldier bodies' path specs,
   `ns_soldier_add`'s bots, the Halloween bosses and the boss timer.
2. **The Halloween NPCs' binding**: the registry of `base_nextsoldier_npc` entities (MONOCULUS,
   the Horsemann, Merasmus, ghosts, skeletons) and their `npc.nextbot` Npcs, per-variant shared
   tables, the bosses' convars and health bar, their game events, cues, bomb heads and Merasmus's
   body effects, the particle files (`sv.lua`, `sh.lua`, `cl.lua`, `boss_events.lua`,
   `spawner.lua`, `resources.lua`).
3. **Leftovers of two finished questions**: path profiling and its bench, and the path watch for
   nbdebug (`sv_profile.lua`, `profile.lua`); a bot player's group-push step aside
   (`bot_steering.lua`).

**Size:** 2,050 lines in 13 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` 181 (state, bind, bosses, hooks), `sv_blockers.lua` 475, `sv_routes.lua` 401, `sv_profile.lua` 185 | 1,242 |
| sh | `sh.lua` (six `.pcf` files; 12 boss game events) | 62 |
| cl | `cl.lua` (boss bar, cues, bomb heads, Merasmus effects) | 168 |
| pure modules | `boss_events.lua` 211, `profile.lua` 178, `spawner.lua` 93, `route_ladders.lua` 41, `bot_steering.lua` 25, `search_step.lua` 13 | 561 |
| resources | `resources.lua`: nine Halloween soundscapes | 17 |

The `games.npc.*` models it wraps (in scope, decision 6): `includes/npc/` `nextbot.lua` 124,
`actor.lua` 121, `combatant.lua` 46, `targeting.lua` 54, `sh_init.lua` 9: 354 lines.

## State it holds

All on the server controller (`sv.lua:17-51`), for the map's life, except where said.

- **Halloween NPCs:** `npcs` (entity → Npc), `variantNames`, `kinds` (KIND → set), `shared`
  (variant → table: the boss timer's and the variants' own), `precached` (variant → true),
  `navChecked`. Per entity from `Bind` (`base_nextsoldier_npc.lua:168`) to `Unbind` (`:191`).
- `ws_boss_health`, a Global2 float (`SetBossHealth`, `sv.lua:144`).
- **Spawn rooms:** `spawnRooms` (area id → team), dropped on `PostCleanupMap`, `RoundActivate`,
  `RoundActive`, `RespawnRoomUpdate` (`sv_blockers.lua:469-475`).
- **Blockers:** `navBlocked`, `closedFor`, `engineClosedFor`, `doorAreas`, `doorStates`,
  `doorWalls`, `brushAreas` (weak), `solidBrushes` (map ids, joined: `BrushKey`, `:223`),
  `navDisabled` (set by the AI war), `blockerGeneration`, `blockerLog` (last 64),
  `blockerSignature`, `navNotes` (the notes it dropped on `nav_notes`' annotator). Taken again at
  most once a second, when asked (`RefreshBlockers`, `sv_blockers.lua:229`).
- **Mesh snapshot:** `neighbors`, `centers`, `ladders`, `navMesh` (a `graph.meshsearch` Mesh),
  `navUncrossable`, `navMeshGeneration`, `navMeshBuilding`; dropped on `NavLinked`. `searchKnown`
  (weak) and the file-local `knownByTeam` (`sv_routes.lua:25`) hold `Told`s.
- `searches`: a `list.schedule` of route searches and the snapshot's build (`sv.lua:28`).
- **Profiling:** `pathProfile`, `pathWatch` (entity index → watch, set by nbdebug). `reachStats` is
  read by `.workbench/experiments/routes/record_routes.lua:175,297` and set nowhere: stale.
- **Client:** `bombHeads` (player → { ends, hat }), `ent.wsEffects` on Merasmus.

## Wiring

- Server hooks (`tests/npc_controller_load_test.lua:19-30` pins them): `NavLinked ws_npc_blockers`,
  `NBDebugNpcs ws_npc`, `Think ws_npc_spawners` (runs `ThinkSearches`), `EntityTakeDamage
  ws_npc_filter_damage`, `PostCleanupMap`/`RoundActivate`/`RoundActive`/`RespawnRoomUpdate
  ws_npc_spawn_rooms`. `RespawnRoomUpdate` is fired by Sandcastle's `func_respawnroom.lua:32,43` and
  `sv_teams_spawn.lua:38`; `RoundActivate` only by Wetsands' rounds (`rounds/sv_effects.lua:290`).
- Fired: `NPCPathComputed` (`sv_profile.lua:97`, for nbdebug).
- Calls out on brush changes: `WS.BridgeNavGaps ()` (`sv_blockers.lua:255`), which NavGen+ runs as
  `Bridge` and before which Wetsands forgets the native clearance verdicts (`sv_nav.lua:83`).
- Concommands: `ws_path_profile`, `ws_path_bench` (`sv_profile.lua:150,167`, `NEXTSOLDIER`
  permission). Timer: `timer.Simple` closing a profile window (`:159`).
- Convars: each boss's TF2 convars, created as cheats on first ask (`BossConvars`, `sv.lua:135`).
- Game events (`sh.lua:21-62`): `game_pumpkin_lord_summoned/_killed`,
  `game_eyeball_boss_summoned/_killed/_escape_imminent/_escaped`, `game_merasmus_summoned/_killed/
  _escape_warning/_escaped`, `game_merasmus_killer`, `game_halloween_bomb_head`; heard on clients
  (`cl.lua:54-58,109`).
- Client: `WS.HUD:Add ("game.notices.boss_health")` (`cl.lua:31`), `PostPlayerDraw ws_bomb_heads`.
- Resources: nine soundscapes (`resources.lua`); `game.AddParticles` of six files in both realms
  (`sh.lua:15`); `PrecacheParticleSystem` per variant on first bind (`sv.lua:85`).
- Annotations: one `no_pass` note per closure on `nav_notes.Annotator ()` (`sv_blockers.lua:188-219`).

## Inbound: who uses it

Entities:
- `base_nextsoldier_npc.lua`: `Bind` (168), `EnginePathCost` (180), `Unbind` (191), `Shared` (281),
  `PathProfile`, `PathWatch`, `ObserveCompute`, `MeasureCompute` (402-405), `Spawn` (430).
- `base_nextsoldier_combat.lua`: `All` (72), `SetBossHealth` (102), through `self.npcs`.
- `halloween_base_boss.lua:32`: `BossConvars`. `merasmus.lua:25` (client): `UpdateMerasmus`.
- `tf_projectile_spellspawnzombie.lua:70`: `Spawn`. `tf_zombie_spawner/init.lua:42`:
  `includes.npc_manager.spawner` (the model, not the controller).
- `entities/nextbots/player_beachbot/sv_port.lua:256-270,294,362,470`: `NavMeshReady`,
  `RefreshBlockers`, `SpawnRooms`, the field `navUncrossable`, `BlockerGeneration`;
  `init.lua:62`: `includes.npc_manager.bot_steering` (on first use, `BOT.WarModels`).
- Implicit: `ent_projectile_rocket.lua:34-36`, `teleport_vortex.lua:38`,
  `tf_projectile_spellspawnzombie.lua:25-27` rely on clients having run `npc/sh.lua` for their
  particle files (from their comments; not checked live).

Gamemode and features (all reach into the controller; no service stands between):
- AI war (another agent's): `sv_lanes.lua` (`BlockerGeneration`, `BlockerChangesSince`,
  `AreaBlocked`, `SpawnRoomTeam`, `DoorWalls`, `RequestRoute`, `DoorWallIn`, `RouteWaypoints`, the
  fields `navMesh`, `navUncrossable`), `sv_obstacles.lua` (`RequestRoute`, `RouteWaypoints`,
  `EngineBlocks`, `NavBlocks`, `DoorWallIn`, `DoorState`, `NavMeshReady`, `RefreshBlockers`,
  `SpawnRooms`, `navUncrossable`), `sv_hazards.lua` (`SetDisabledAreas`, `SpawnOrBlocked`),
  `sv_map.lua:51` (`navMesh`, `navUncrossable`), `sv_classes.lua:35` (`SpawnRooms`),
  `sv_report.lua:111,152` (`DoorState`, `SearchesRunning`). It also answers `NBDebugNpcs`
  (`sv_commands.lua:210`).
- `sv_next_soldiers.lua:173-197`: `NavMeshReady`, `RefreshBlockers`, `SpawnRooms`,
  `navUncrossable`; `:18,246`: `bot_steering.Spread`.
- `includes/haunting/sv.lua:12,36,52`: `SpawnRoomTeam`, `Spawn`; the variants `headless_hatman`,
  `eyeball_boss`, `merasmus`: `includes.npc_manager.boss_events` by `require`.
- `includes/boss_timer/sv.lua:25,62,77-79,126,164`: `SpawnRoomTeam`, `All`, `Shared`,
  `BossConvars`, `Spawn`. `includes/spells/sv.lua:268`: `Spawn`.
- `includes/nbdebug/sv.lua:117,163`: `WatchPaths`.
- Tools: `addons/sandcastle_dev/lua/sandcastle_dev/probes/aiwar_route_parity.lua:82-88`
  (`NavMeshReady`, `ClosedFor`, `SpawnRooms`, `navMesh`, `navUncrossable`); `.workbench/experiments/`
  `routes/` (three files), `long-ticks/brushes.lua`, `follower-gaps/tour.lua`,
  `bot-player-pathfollower/follow.lua`, `navgenplus-obstacle-api/probe_mvm.lua`,
  `ingame/ingame/checks/{bosses,skeletons,halloween_entities}.lua`.

Readers of the `games.npc.*` models (by `grep`):
- `npc.nextbot`: the soldier folder (`entities/soldier/{carnage,objective,retreat,situation,sniper,
  travel}.lua`, as `N`, almost only `ANSWER_*`), `npc_nextsoldier/behavior/sv_intention.lua:125`
  (`Npc.New`), `player_beachbot/init.lua:117` (`Npc.New`, `ANSWER_*`), the haunting variants,
  `addons/wartactics/lua/wartactics/monitors.lua:37` (`ANSWER_*`), and this feature. `Group` has no
  reader but `tests/games_npc_nextbot_test.lua`.
- `npc.actor`: `base_nextsoldier_npc` (`METHODS`), `base_nextsoldier_combat` (`ENGINE`), the haunting
  variants, and three gameplay models for its `DMG_*` constants only (`players/attributes.lua:15`,
  `hazards/croc.lua:15`, `combat/weapon_slot_filter.lua:10`).
- `npc.combatant`: `base_nextsoldier_combat`, `haunting/zombie.lua`. `npc.targeting`:
  `base_nextsoldier_combat`, `tf_projectile_jar.lua:52`, `haunting/{zombie,eyeball_boss}.lua`.

## Outbound: what it uses

- Features: `includes.nbdebug.model` (`sv_profile.lua:79`, lazily).
- games: `npc.nextbot` (`Npc.New`, `Cull`, `Particles`), `gameplay.spawn.RoomTeam` (lazily), the
  variants by name (`WS.require (variantName)`), `includes.tf_hud` (client).
- foundation: `list.schedule`, `graph.pathfinder`, `graph.meshsearch` (`Mesh`, `Told`,
  `Calculator`, `New`, `GO_*`), `math.box`, `math.stats` (profile).
- NextSoldier addon: `nav_notes` (`Annotator ():Drop`, `note:Remove`), `nextbot2.world`
  (`BrushSweep`), `nextbot2.world.doors` (`IsFloor`, `IsClosed`, `TouchOpens`, `Opens`,
  `BlockedTeam`, `IsWall`, `Blocks`, `Changed`, `ANY`), `nextbot2.world.portal`,
  `nextbot2.behavior.action.EngineBehaviorFor`, `nextbot2.engine` (`GroupPush`).
- WS: `WS.Events`, `WS.HUD`, `WS.TFHud`, `WS.TeamNumber`, `WS.TEAM_*`, `WS.SpawnState`,
  `WS.KeyValues`, `WS.NavLinkCrossable`, `WS.BridgeNavGaps` (both `sv_nav.lua`), `WS.Can`.
- Sandcastle: `func_respawnroom` (`PointIsWithin`, `team`) through `ents`; nothing called directly.

## Client side

`sh.lua` runs on both realms: the six particle files and the 12 boss events. `cl.lua` is the view:
the boss bar from `ws_boss_health` (Sandcastle's `tf_hud.BossMeter` laid out, Wetsands drawing the
bar, `cl.lua:17-33`), each boss event's sound and chat line (`boss_events.Cue`), the bomb head at a
player's head bone, Merasmus's three body effects. Clients load it when the server first loads the
feature (any NPC's bind, a spell's spawn, the boss timer, haunting), told by `system_feature_load`.
Nothing of the nav-mesh job reaches a client.

## Tests

- `npc_controller_load_test.lua`: loads `sv.lua` against fakes, pins its hooks and concommands.
- `npc_routes_test.lua`: `sv_routes.lua` over a fake mesh and fake `graph.meshsearch`.
- `npc_door_flags_test.lua`: `sv_blockers.lua` in a crafted env, the engine flag under doors.
- `local_before_use_test.lua` (a lint case naming `sv_routes.lua`); `aiwar_director_test.lua:63-73`
  lists `includes/npc/` among the files where `.npc` means the bound Npc.
- Pure modules by `T.require ("includes.npc.*")`: `boss_events_test`, `headless_hatman_test`,
  `eyeball_boss_test`, `merasmus_test`; `npc_spawner_test`, `zombie_test`; `npc_profile_test`;
  `features_npc_route_ladders_test`, `features_npc_search_step_test`,
  `features_npc_bot_steering_test`; `harness.lua:533` hands `bot_steering` to the bot class's tests.
- `games_npc_nextbot_test.lua`, `targeting_test.lua`, `fake_actor.lua`, `fake_combatant.lua` for the
  `games.npc.*` models; `games_system_features_test.lua` uses `npc` as a sample name.

## Sandcastle counterpart

- Boss bar: `tf_hud.BossMeter` (`includes/modules/tf_hud.lua`) and the frame
  (`hud/cl_tf_hud.lua`); the bar itself is drawn by Wetsands. TF2 keeps the value on an entity,
  `monster_resource` (`CMonsterResource::SetBossHealthPercentage`), which neither gamemode has.
- Spawn rooms: `func_respawnroom` (`PointIsWithin`, `active`, `team`); nothing maps rooms to areas.
- Halloween NPCs: none. No NPC base, no foundation, no NextBot2 reader
  (`tests/ws_sandcastle_stands_alone_test.lua`; `nb_example` is on GMod's `base_nextbot`).
- Nav blockers, snapshot, searches: none. NextSoldier's addon has the pieces they stand on
  (`nextbot2.world.doors`, `nav_notes`, `graph.meshsearch` pricers), not the service.

## Proposed destination

Six pieces.

1. **The nav mesh as routes see it** → **Wetsands service global**, `nav_routes` (name
   contestable), server only, in `gamemode/includes/modules/`, as `battle_brawlers` is.
   - Pieces merged: `sv_blockers.lua` 475, `sv_routes.lua` 401, `route_ladders.lua` 41,
     `search_step.lua` 13 (a constant: fold it in), the snapshot's and blockers' state from
     `sv.lua:28-50`, and the `NavLinked` and spawn-room hooks. About 930 lines.
   - **Why a service:** it holds no game's rules; it is an interface many systems act through onto
     one shared resource, the map's nav mesh as blocked, exactly the navmesh/`nav_notes` shape. Its
     readers are eleven files in five systems (the AI war's six, the war bot's port,
     `ns_soldier_add`'s bots, the bosses' base, haunting and the boss timer), plus the workbench's
     probe.
   - **Verbs:** spawn rooms (`SpawnRooms`, `SpawnRoomTeam`); blockers (`RefreshBlockers`,
     `ClosedFor`, `BlockerGeneration`, `BlockerChangesSince`, `AreaBlocked`, `NavBlocks`,
     `EngineBlocks`, `DoorState`, `DoorWalls`, `DoorWallIn`, `SetDisabledAreas`,
     `SpawnOrBlocked`); the snapshot (`MeshReady`, and new accessors `Mesh ()`, `Uncrossable ()`
     in place of the fields read today); searches (`RequestRoute`, `SearchesRunning`,
     `RouteWaypoints`); the bosses' cost (`EnginePathCost`).
   - **Shape:** one global over two files (the blockers and the routes), because one file would be
     about 930 lines; together about 63 file-level locals, far from LuaJIT's 200, and no function
     near 60 upvalues. Not more files: the two halves share the generation counters and `ClosedFor`.
   - **Contestable (a):** NextSoldier's addon, beside `nav_notes`, whose producer of map closures
     it already is (`sv_blockers.lua:146-151`: "a closure is a fact of the map"). Gain: Halloween
     bosses moved to Sandcastle with NextSoldier could reach it without Wetsands. Cost: its WS reads
     (`WS.TEAM_*`, `WS.SpawnState`, `gameplay.spawn.RoomTeam`, `WS.KeyValues`,
     `WS.NavLinkCrossable`, `WS.BridgeNavGaps`) become `nextbot2.host` methods, and spawn rooms are
     TF2's noun in a game-neutral addon.
   - **Contestable (b):** `RequestRoute` and `RouteWaypoints` (about 190 lines) have only the AI war
     as reader (`sv_lanes`, `sv_obstacles`) and could be the war's library. Cost: the scheduler and
     the snapshot stay in the service either way, so the split saves the service little and the war
     gains a dependency on its internals.
2. **The Halloween NPC binding** → **entity code** of `base_nextsoldier_npc` (Wetsands, until the
   bosses move: below).
   - Into its own file: `Bind`/`Unbind`/`NpcsOf`/`PrecacheParticles`/`CheckNavMesh` (about 60 lines
     of `sv.lua`), the `kinds` and `shared` registries as tables on the base class, and the
     `EntityTakeDamage` filter as its own `OnTakeDamage` (it only answers for its own entities,
     `sv.lua:173-179`). `All (kind)` (readers `base_nextsoldier_combat`, the boss timer) becomes the
     base's class function.
   - `BossConvars` and `SetBossHealth` → `halloween_base_boss` and `base_nextsoldier_combat`, their
     only callers. `Spawn` (four lines) → **delete**: its five callers call `ents.Create` and
     `Configure` themselves or through the base's class function.
   - Why: every caller is an entity of this base or spawns one; the registry is the base's own
     instances. Contestable: a library `halloween_npcs` (the `main` draft's choice). Cost of the
     library: callers keep a handle on a table that only mirrors what the base knows.
3. **`games.npc.*`**, folded where its readers are:
   - `npc.nextbot`'s re-exported names (`CONTINUE`…`ANSWER_*`, `Action`, timers) → **delete**: the
     readers take them from `nextbot2.behavior.action`, which exports the same names (CLAUDE.md
     index), and `generator.state_chart`.
   - `Npc` (`New`, `Start`, `Update`, `Event`, `Query`, `Stack`, about 30 lines) → **NextSoldier
     addon**, beside `nextbot2.behavior.action.EngineBehaviorFor`: all three makers of one (the
     Halloween binding, `npc_nextsoldier`, `player_beachbot`) wrap an engine behaviour made by it,
     and it reads only `generator.state_chart`. `Cull`, `Particles`, `FilterDamage` → the binding
     (piece 2). `Group` → **delete** (no reader but its test). Contestable: keep `Npc` in Wetsands as
     a library the two soldier bodies and the binding share; cost: a Wetsands module the bosses
     must take with them if they go upstream.
   - `npc.actor`, `npc.combatant`, `npc.targeting` (221 lines) → **one Wetsands library**,
     `npc_ports`: the actor and combatant ports the NPC bases implement and the variants and their
     fakes are written against, and the targeting rules they share. Readers: the two bases,
     `tf_projectile_jar`, the haunting variants, the tests' fakes. The `DMG_*` constants three
     gameplay models read go to `gameplay.combat` (the damage system's). Contestable: each port in
     its implementer's file; cost: pure variant tests `include` an entity file.
4. **Boss presentation and events** (`boss_events.lua` 211, `sh.lua` 62, `cl.lua` 168,
   `resources.lua` 17) → **entity code** of the bosses.
   - Events, cues and soundscapes → `halloween_base_boss`'s shared and client halves, with
     `boss_events` kept as the pure model the variants fire through (haunting's record puts the
     shared boss template there too).
   - `UpdateMerasmus` and `MERASMUS_EFFECTS` → `merasmus.lua`'s client half; the bomb head → the
     same (Merasmus gives it).
   - Particles → each entity adds its own `.pcf` in both realms (the rocket, the vortex, the
     skeleton spell already add theirs on the server).
   - The boss bar → **Sandcastle** when the bosses go: TF2's `monster_resource` entity holding the
     percentage, drawn by `hud/cl_tf_hud.lua` beside the frame it already draws. Until then the
     Global2 and the drawing stay with `base_nextsoldier_combat` and Wetsands' HUD.
5. **Path profiling, bench and watch** (`sv_profile.lua` 185, `profile.lua` 178, the profile and
   watch branch of `base_nextsoldier_npc`'s `FollowPath` compute, `:395-406`) → **delete**. The
   watch serves only nbdebug's PATH layer for the bosses, whose debug view the operator dropped
   (`docs/nb2-debug-retire-ws-nb-plan.md`, "Known gaps"). The profile asked whether path search
   should leave Lua (`profile.lua:1-11`); the searches are now priced natively (`sv_routes.lua:43-58`
   over `graph.meshsearch`'s native twin): answered, by inference from the code, not a recorded
   verdict. Contestable: keep the commands as a `addons/sandcastle_dev` probe; cost: upkeep of a
   probe nobody runs.
6. **`bot_steering.lua`** (25 lines, `Spread` alone on `indev`) → **NextSoldier addon**, a function
   beside `nextbot2.engine.GroupPush`, its one input (e.g. on `nextbot2.player`'s `Locomotion`).
   Readers: `sv_next_soldiers.lua:246`, `player_beachbot/sv_port.lua:415`. Alternative: inline in
   both; cost: two copies of `PUSH_LEAD`/`PUSH_LEAST`.

## Blockers and risks

- **Sandcastle stands on no foundation and no NextBot2** (`tests/ws_sandcastle_stands_alone_test.lua`).
  Every Halloween NPC is a `base_nextsoldier_npc` on NextBot2 and `graph.meshsearch`, so pieces 2-4
  go upstream only if Sandcastle takes the NextSoldier and foundation addons, or the bosses stay
  Wetsands' entities. The operator's call; `haunting.md` reaches the same gate.
- **Fields read directly.** Five files read `navMesh` or `navUncrossable` off the controller
  (`sv_lanes.lua:200`, `sv_map.lua:52`, `sv_obstacles.lua:468`, `player_beachbot/sv_port.lua:270`,
  `sv_next_soldiers.lua:197`, and the probe). A rename-only move leaks the table layout into the
  service; the accessors must come first.
- **Round hooks.** The spawn rooms are forgotten on `RoundActivate` and `RoundActive`, which only
  Wetsands' rounds fire; the SDK ports plan's audit says Sandcastle's round runs no
  `RoundSpawn`/`RoundActivate` hooks. Slices 3-6 must keep firing them or the service must listen to
  `round_manager`.
- **`WS.BridgeNavGaps` from a blocker refresh** (`sv_blockers.lua:255`): 0.4 s then 3 s unbudgeted
  on a map that really switches a brush (`docs/indev-review.md`, "the long ticks"). Moving the
  service keeps the stall; it does not add one.
- **Hidden client coupling**: three entities rely on `npc/sh.lua` having run on clients for their
  particle files (piece 4). On a map that loads no NPC a client may lack the rocket's trail files
  (inferred from the comments; not checked live).
- **Dies with nbdebug:** `NBDebugNpcs` (answered by `npc/sv.lua`, `aiwar/sv_commands.lua:210`,
  `sv_next_soldiers.lua:376`) and `NPCPathComputed`.
- **AI war coupling:** the war is this service's heaviest reader (six files) and must
  move to the service's verbs in the same change, or through a shim on `WS.Feature ("npc")`.
- `reachStats` is read by an experiment and set nowhere: stale.

## What changed from the `main`-era draft

- Path search is `graph.meshsearch` (was `wetsands.navsearch`); annotations go through the
  `nav_notes` global the NextSoldier addon now publishes (`nextsoldier/lua/includes/modules/
  nav_notes.lua`), not `nextbot2.world`'s `Annotator`. The operator's "future `nav_notes`" exists.
- `bot_steering` lost `Lean` (deleted with the Lua follower); `sv_blockers` keys brushes by map id.
- Under the new global-table test the nav-mesh job is a service global (the draft put it in
  NextBot2 as two libraries, "none becomes a new global"); the Halloween binding becomes the base
  entity's code (the draft: a Sandcastle library); the `games.npc.*` models get destinations.
