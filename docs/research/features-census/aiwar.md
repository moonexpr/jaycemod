# aiwar

Read on `indev`: jaycemod `102b75d`, sandcastle `d4d85f7`, nextsoldier `b8b022b`, wartactics
`c475c1a`, foundation `f6d204e`. Every repo was read from its own checkout (`/home/user/<repo>`), so
the time jaycemod's `addons/` links were empty did not touch it. Paths are under
`addons/sandcastle/gamemodes/wetsands/gamemode/` unless they start with one of:
- `entities/`: Wetsands' `addons/sandcastle/gamemodes/wetsands/entities/`;
- `addons/`, `tests/`, `docs/` or `.workbench/`.

`F/` is `battle_brawlers/`. "Inferred" marks what I did not read in the code.

**What it is:** the AI war's director. Bot sides fight whatever round the map plays: payload,
control points, KOTH, arena, CTF, MvM, hostage, defuse, deathmatch, freeform. The soldiers are
`player_beachbot` bot players by default, or `npc_nextsoldier` NPCs when `ns_soldiers_actor` says
so. The director:
- decides who fights for which side, in which job and squad, and when the dead come back;
- reads the map into the tactics engine's terms: rooms, classes, intel, lanes, posts, hazards,
  snipers' ground and marks;
- gives the scenario of the round's mode its field snapshot;
- paces every soldier's look and tree on one calendar (`F/sv.lua:1-12`).

On `indev` the feature is the director alone:
- The soldier's behaviours are `entities/soldier/`.
- Each body's half of the soldier port, and its enlistment, belong to the body:
  `entities/nextbots/player_beachbot/` and `entities/entities/npc_nextsoldier/`.
- Everything outside the folder reaches the director through the global service `battle_brawlers`
  (`includes/modules/battle_brawlers.lua`, 69 lines).
- That service is the only file that names the feature (`battle_brawlers.lua:57-59`). Two cases hold
  this: `tests/aiwar_director_test.lua:293-312`.

**Size:** 12,502 lines in 52 files. On `main` it was 15,948 lines in 58 files. The feature has no
`cl.lua`, no `sh.lua` and no `resources.lua`.

| Realm | Files | Lines |
|---|---|---|
| `sv.lua` (the composition root, the director's table) | 1 | 232 |
| `sv_*` parts | 25 | 6,912 |
| Pure modules, top level: `model` 966, `slots` 281, `arms` 241, `inspect` 238, `marksmanship` 125, `kill_feed` 123, `spawns` 123, `sniper` 100, `marks` 89, `profiles` 84, `scenario` 63, `health` 53, `camps` 47, `sightlines` 47, `vinput_commands` 47, `looks` 45 | 16 | 2,672 |
| `scenario/`, 10 variants: `control_points` 577, `hostage` 471, `ctf` 438, `mvm` 391, `defuse` 268, `koth` 190, `arena` 171, `freeform` 92, `payload` 67, `deathmatch` 21 | 10 | 2,686 |

Of the pure modules, clients run only five: `model`, `slots`, `profiles`, `kill_feed` and
`marksmanship` (1,579 lines). Clients are sent the rest anyway (see Client side).

The war's code outside the folder:

| What | Files | Lines |
|---|---|---|
| `battle_brawlers` (service global, server only) | 1 | 69 |
| `entities/soldier/` (the war's actions, server only) | 8 | 2,563 |
| `entities/nextbots/player_beachbot/` (the bot body: its port, walk, legs, threats, enlistment) | 5 | 942 |
| `entities/entities/npc_nextsoldier/` (the NPC body, its port and enlistment) | 8 | 1,066 |
| `includes/trait_soldier.lua` (what both bodies share) | 1 | 586 |
| `sh_aiwar.lua` (convars, commands, slot events, panel), `cl_aiwar_slots.lua` (the slot list) | 2 | 674 |

## State it holds

All of it sits on one table, the director. `F/sv.lua:17-78` declares about 60 fields, and the 25
parts add 195 methods (`function Controller:`). The parts run in one environment
(`WS.FeatureParts`, `F/sv.lua:175`), each handed `Controller` and `Map`.

- **War lifetime** (from `Start` to `End`, `F/sv_war.lua`):
  - `war`: a `battle_brawlers.model` `War`, holding the members, fire teams, roles, factions, waves
    and the field.
  - `scenario` and `scenarioEntry`.
  - `scenarios` and `behaviors`: the compiled registries.
  - `soldiers`: entity → `true`. The entry itself is the body's, read through `Enlistment`.
  - `bots`, `heroes`, `gadgets`, `monsters`, `bench`, `paused`, `tuner`, `probes`, `botSerial`,
    `nextQuota` and `refusedFor`.
- **Round lifetime:**
  - Reset in `PostCleanupMap` (`F/sv.lua:213-226`): `doorFlags`, `gates`, `zones`, `postCache`,
    `baseCache`, `sniperZones` and `sniperSearches`; it also calls `doors:Forget ()` and
    `War:ResetWaves`.
  - Also round-scoped: `winner`, `losers`, `swapFactions`, `lanePlans`, `laneSets`, `roomExits`
    and `cartEntities`.
- **Map lifetime:**
  - `rooms`, `classes`, `roomHints`, `intel` per team, `waypointCache`, `musters`, `seats` and
    `tracks`.
  - They are found once a map, on the slow lane (`WS.SlowTransactions`).
  - Three are kept between loads in the map's data (`WS.MapData`, `F/sv.lua:99-131`): `nav_hazards`,
    `musters` and `rooms`.
- **Kept across a live reload:**
  - `plans`: a `list.schedule` on `SysTime`.
  - `calendar`: a `list.calendar` with the systems `looks`, `trees`, `slots`, `marks`, `debug`,
    `field` and `snipers` (`F/sv.lua:135-155`).
  - `jobs`.
  - Six part objects, each re-classed by its module's `Adopt` (`F/sv.lua:172-209`): `looks`,
    `carts`, `doors`, `slotList`, `hazardWatch` and `markBoard`.
- **Persisted:** the slot plan, in `data/ws_aiwar_slots.json` (`F/sv.lua:84-95`).
- **Per soldier:**
  - A `true` in `soldiers`.
  - The entry `{ soldier = port, intention, speaker }`, which the body makes:
    `BOT:CreateEnlistment` (`entities/nextbots/player_beachbot/init.lua:110`) or
    `ENT:CreateEnlistment` (`npc_nextsoldier/behavior/sv_intention.lua`).
  - A `trees` job (`F/sv_field.lua:411`), and for a bot a `looks` job (`F/sv_bots.lua:48`).
- **Entities it makes:**
  - `info_player_teamspawn`, on maps that have no team spawns (`F/sv_map.lua`, `PlaceSpawnBases`).
  - `logic_collision_pair`, between soldiers.
  - Bot players, through `nextbot2.player.Create` (`F/sv_bot_quota.lua`).
  - NPC soldiers, through the draft and the waves (`F/sv_enlist.lua`).

## Wiring

**Hooks the director listens to**, by file:
- `sv.lua`: `PostCleanupMap`.
- `sv_war.lua`: `ServerIdle`, `ServerActive`, `RoundFreeze`, `RoundSuddenDeathEnd`,
  `TeamCombatants`, `HaveCombatants`.
- `sv_enlist.lua`: `Tick` (`ws_aiwar_move`), `OnEntityCreated` (behind a `timer.Simple (0)`),
  `EntityRemoved`, `EntityTakeDamage`, `RoundActivate`.
- `sv_bots.lua`: `NextBot2DebugBots`, `NavLinked`, `Think` (which runs the calendar and the plans),
  `PlayerDeath`, `OnNPCKilled`, `EntityRemoved`, `PlayerDisconnected`.
- `sv_bot_quota.lua`: `GameplayBotsReady`.
- `sv_relations.lua`: `NSPlayerContact`, `RoundWin`, `MatchWin`.
- `sv_gestures.lua`: `OnNPCKilled`, `PlayerDeath`, `ControlPointCaptured`, `FlagCaptured`, and a
  `Think` for celebrations.
- `sv_responserules.lua`: `CartConcept`, `NSPlayerContact`, `NSPlayerContactLost`, `OnNPCKilled`,
  `PlayerDeath`, and two `Think`s (greetings, idle chatter).
- `sv_intel.lua`: `Think`, `OnNPCKilled`, `PlayerDeath`, `EntityRemoved`.
- `sv_hazards.lua`: `PlayerDeath`, `OnNPCKilled`, `ShutDown`, `Internal_MapChange`.
- `sv_marks.lua`: `PlayerDeath`, `OnNPCKilled`.
- `sv_commands.lua`: `NBDebugNpcs`.

**Who fires the hooks it hears:**
- Wetsands' rounds feature fires `RoundFreeze`, `RoundActivate`, `RoundSuddenDeathEnd`, `RoundWin`
  and `MatchWin`.
- The rounds feature and `includes/gamemode` fire `TeamCombatants`, `HaveCombatants` and
  `GameplayBotsReady` (`includes/rounds/sv_players.lua:30,55`, `includes/gamemode/sv.lua:134,405`).
- The capture feature fires `ControlPointCaptured`, and the flag feature fires `FlagCaptured`.
- Sandcastle's `team_train_watcher` fires `CartConcept`
  (`addons/sandcastle/gamemodes/sandcastle/entities/entities/team_train_watcher/init.lua:677`).
- NextBot2's debug layer fires `NextBot2DebugBots` (`addons/nextsoldier/lua/nextbot2/debug/sv.lua:78`).

**Hooks it fires:**
- `AIWarFighters` (`F/sv_fighters.lua:57`). The hostage feature hears it (`includes/hostage/sv.lua:246`).
- `AIWarStarting` and `AIWarRefused` (`F/sv_war.lua:237,256`). The builder feature hears both
  (`includes/builder/sv.lua:241,248`).

**GM method:** `GM:RoundPlayersReady` in `sh_aiwar.lua:199-202`. It finds the director with
`battle_brawlers.FindDirector ()` and calls `CompileRegistries`.

**Console commands:**
- Registered in `F/sv_commands.lua`:
  - `ws_aiwar_report`, `ws_aiwar_debug`, `ws_aiwar_trace`, `nb_scenarios_reload`.
  - Rooms: `ns_rooms_print`, `ns_rooms_find`, `ns_classes_print`, `ns_sniper_spots_print`.
  - Tactics: `ns_tactics_list`, `ns_tactics_tune`, `ns_tactics_reset`.
  - Squads and jobs: `ns_squads_print`, `ns_squads_form`, `ns_squads_join`, `ns_squads_leave`,
    `ns_squads_dissolve`, `ns_jobs_assign`, `ns_jobs_release`.
  - Lanes: `ns_lanes_print`, `ns_lanes_probe`, `ns_lanes_replan`, `ns_battlelines_print`.
  - Bots: `ns_bots_goto`, `ns_bots_release`.
- Registered in `F/sv_hazards.lua:281,294`: `ns_hazards_print`, `ns_hazards_clear`.
- Registered in root glue `sh_aiwar.lua`: `mp_aiwar_start`, `mp_aiwar_end` and
  `mp_aiwar_slots_{size,remove,leader,member,unpin,print}`. Each reaches the director through
  `battle_brawlers.LoadDirector ()`.

**Convars:**
- Created by the feature:
  - `tf_bot_quota`, `tf_bot_quota_mode`, `tf_bot_join_after_player`, `ns_soldiers_actor`
    (`F/sv_bot_quota.lua:11-17`).
  - `mp_allow_sniper_ai_on_ctf` (`F/sv_enlist.lua:22`).
- Created by `sh_aiwar.lua`: `mp_aiwar_team_size`, `ns_soldiers_paused`, `ns_squads_auto_enabled`,
  `ns_squads_max`, `ns_squads_min`, `ws_aiwar_debug_full`, `mp_aiwar_autostart`.
- `ws_aiwar_sitting_enabled` is created by `npc_nextsoldier/sv_port.lua:63`. The director adds a
  change callback to it (`F/sv_enlist.lua:439`).
- Read by the director, created elsewhere: `tf_bot_difficulty`, `sv_gravity`, `nextbot2_path_links`.

**Events** (`WS.Events`):
- `game_aiwar_slots`:
  - fired by `F/sv_slots.lua:229,236`;
  - defined in `sh_aiwar.lua:62`;
  - heard by `cl_aiwar_slots.lua`.
- `game_aiwar_slots_request`: defined and heard in `sh_aiwar.lua:89,191`.
- `game_aiwar_debug` is fired by `F/sv_report.lua:409`, and `game_aiwar_rooms` by
  `F/sv_rooms.lua:441`. Both are **defined and heard in nbdebug** (`includes/nbdebug/sh.lua:116,161`,
  `cl.lua:199`, `cl_rooms.lua:29`).

**Global2 values:**

| Key | Set by | Read by |
|---|---|---|
| `ws.aiwar` | `F/sv_war.lua:12` | `sh_aiwar.lua:44`: `WS.AiWarActive`, to which `WS.Match` subscribes (`:49`) |
| `ws.aiwar.combine` (`model.SIDES_KEY`) | `F/sv_war.lua:328` | `cl_kill_feed.lua` |
| `ws_objective_unreachable` | `F/sv_hazards.lua:49` | `includes/rounds/sv_gamerules.lua` |
| `ns_marks` | `F/sv_marks.lua:24` | **none**. Checked again in all five repositories, the workbench and the tests, as on `main` |

**Timers and recurring work:**
- One timer, `ns_lanes_probe_doors` (`F/sv_probe.lua:16`).
- Everything else is a calendar job:
  - `field.think`, `field.relations`, `field.watch` (`F/sv_field.lua:455-457`);
  - `debug.overlay` (`F/sv_report.lua:420`) and `debug.rooms` (`F/sv_rooms.lua:489`);
  - `snipers` (`F/sv_snipers.lua:310`);
  - the `slots` sync (`F/sv_slots.lua:38`) and the `marks` report (`F/sv_marks.lua:43`);
  - per soldier, `trees`, and for each bot, `looks`.

**Other output:** on `Start`, `WS.Feature ("gamemode"):Request (GAMEPLAY, SOURCE_AI_WAR, ...)`
(`F/sv_war.lua:279`).

## Inbound: who uses it

**Through the service, `battle_brawlers`.** Its `PORT` is 19 `METHODS` and 5 `FIELDS` (`behaviors`,
`carts`, `doors`, `plans`, `war`). The soldier's side reads the director by those names only
(`tests/aiwar_director_test.lua:277-291`). Gamemode callers:
- `sh_aiwar.lua`:
  - `LoadDirector` for the start, end and slot commands and the slot list's `slotList:Watch`
    (`:111,130,192`);
  - `LoadDirector` for `PlaceSpawnBases` (`:210`) and autostart (`:224`);
  - `FindDirector ():CompileRegistries ()` (`:200`).
- `sh_toggles.lua:87`: `FindDirector ():End ()`.
- `sv_handicap.lua:22-24`: `IsRunning`, then `.war:SetCapabilities`, a model reached through a port
  field.
- `sv_voices.lua:23`: `FindDirector ():FactionName (team)`, behind `WS.Match:IsRunning`.
- `includes/builder/sv.lua:245`: `FindDirector ().baseCache = nil`. This **writes a private field**
  through the service; `baseCache` is in no `FIELDS` list.

**Modules required by name** (`battle_brawlers.<m>`), which bypass the service:
- `includes/settings.lua:11-12`: `model`, `slots`.
- `cl_aiwar_slots.lua`: `slots`.
- `cl_kill_feed.lua`: `kill_feed`, `model`, `profiles`.
- `sv_kill_credit.lua`: `kill_feed`.
- `includes/capture/cl.lua:18`: `kill_feed`.
- `sh_votes.lua:19` and `sh_nextsoldier_host.lua:5`: `marksmanship`.
- `sh_aiwar.lua:8-9`: `model`, `slots`.

**Entities:**
- `entities/nextbots/player_beachbot/`:
  - `init.lua` calls `IsRunning` and `FindDirector`, then `EnlistBot`, `ReportFallen`,
    `DischargeSoldier`, `MeasureReadyDistance` and `IsPaused`.
  - `BOT.WarModels` (`init.lua:51-66`) requires `arms`, `vinput_commands`, `sniper` and
    `marksmanship` on first use.
  - `sv_port.lua` uses the port: `TeamOf`, `doors:ForgetOpened`, `plans`, `IsSoldier`, `war`.
  - `sv_port.lua` also reaches the npc feature's controller directly (`:256,294,362,470`).
- `entities/entities/npc_nextsoldier/`:
  - `init.lua`: `IsRunning`, `FindDirector`, `battle_brawlers.profiles`.
  - `shared.lua`: `profiles`.
  - `body/sv_body.lua` and `behavior/sv_intention.lua`: `arms`.
  - `sv_port.lua`: the port.
- `entities/entities/npc_civilian.lua`: `arms`.
- `entities/soldier/`, the actions:
  - `doctrine.lua:39`, `intention.lua:65` and `carnage.lua` require `battle_brawlers.model`;
    `retreat.lua:9` requires `health`; `sniper.lua:21` requires `sniper`.
  - The actions call the port through `me.director`. Counted by name: `AddGadget` 3, `Enlistment` 3,
    `IsSoldier` 3; `CountGadgets`, `DischargeSoldier`, `FindSeats`, `PlayGesture`, `ReportFallen` and
    `TeamOf` 2 each; the rest of the port once each.
- `includes/trait_soldier.lua`, which both bodies mix in:
  - it reads `includes.nbdebug.model`;
  - the director's root reads its `ARRIVED` (`F/sv.lua:180`);
  - `F/sv_map.lua` takes the trait's map helpers (`tests/aiwar_director_test.lua:241-262`).

**The war's models, read the other way:** `F/` requires `entities.soldier.doctrine` (12 files) and
`entities.soldier.intention` (`sv_report.lua`). The soldier folder requires the war's `model`,
`health` and `sniper`. That is a cycle between modules, not at load time: the parts require
`doctrine` as they load, and `doctrine` requires only `model`.

**Other features:**
- nbdebug:
  - defines and draws the war's two debug events;
  - loads `includes.nbdebug.aiwar_overlay` (`includes/nbdebug/cl.lua:11`).
- In the other direction, the director:
  - requires `includes.nbdebug.model` (`sv_commands`, `sv_obstacles`, `sv_posts`);
  - calls `WS.Feature ("nbdebug"):ToggleLayer`.
- hostage:
  - hears `AIWarFighters` (`includes/hostage/sv.lua:246`);
  - its `groups.lua` is written for `F/scenario/hostage.lua`, which requires
    `includes.hostage.groups` and `.model`.
- builder: the two hooks, and the `baseCache` write above.

**Tooling:**
- The dev workbench goes through the service: `addons/sandcastle_dev/lua/sandcastle_dev/sv_state.lua`
  and 9 probes.
  - Fields read: `war` (25 reads), `soldiers`, `bots`, `paused`, `bench`, `hazardWatch`, `laneSets`,
    `doors`, `rooms`.
  - Methods called: `Start`, `End`, `Enlist`, `EnlistBot`, `DischargeSoldier`, `Enlistment`,
    `SetPaused`, `SetSlotCount`, `SlotPlan`, `Mark`, `Unmark`, `RoomForSquad`, `FindRoomsNow`,
    `FormSquadOf`, `AssignJob`, `ChangeRole`, `SetRole`.
- `probes/tactical_behavior_check.lua` also requires `battle_brawlers.marks` by name.
- `.workbench/bin/rooms/rooms_dump.lua` calls `LoadDirector`.
- **Twelve files under `.workbench/experiments/` call `WS.Feature ("aiwar")` directly**:
  - `aiwar-bench/aiwar_bench.py` and `aiwar_fight_watch.py`;
  - `dev-3house/` (2 files), `dustbowl-stage2`, `hostage-survey`, `ns-bench`, `stranding-ab`;
  - `ingame/.../{aiwar_arena,bot_nav_bench,builder}.lua`;
  - `routes/capture_routes.lua`.

  The director test scans the gamemode, the workbench, `.workbench/bin` and `.workbench/server_lua`,
  but not `experiments/` (`aiwar_director_test.lua:308`).

## Outbound: what it uses

**Other features.** The director reaches them through `Map.LoadedFeature`, which returns a feature
only if the map already loaded it (`F/sv_map.lua:146-151`), or through `WS.Feature`:

| Feature | What the director uses |
|---|---|
| rounds | `Mode ().NAME`, which picks the scenario (`F/sv_map.lua:155-159`); `Mode ().STALEMATE_IS_ROUND`, `InSuddenDeath`, `TeamClock`, `TimerOf`, `HudTimer` and `CapEnableTime` (`F/sv_field.lua:99-116,274`) |
| capture | `HudPoints` and `AreaEntities` (`F/sv_field.lua:65-77`); `Owner` (`F/sv_room_hints.lua:40-42`) |
| flag | `Flags`, `Zones`, `tally:Captures`, `CapLimit` (`F/sv_field.lua:151-176`) |
| hostage | `Snapshot` (`F/sv_field.lua:184-186`); the modules `includes.hostage.groups` and `.model` |
| payload | the module `includes.payload.model`, for `AUDIENCE_PUSHERS` (`F/sv_responserules.lua`) |
| npc | 19 members, in `F/sv_classes`, `sv_hazards`, `sv_lanes`, `sv_map`, `sv_obstacles` and `sv_report`. Two are raw fields: `navMesh` and `navUncrossable`. The rest are methods: `RequestRoute`, `RouteWaypoints`, `SpawnRooms`, `SpawnRoomTeam`, `SpawnOrBlocked`, `DoorState`, `DoorWalls`, `DoorWallIn`, `AreaBlocked`, `BlockerGeneration`, `BlockerChangesSince`, `RefreshBlockers`, `EngineBlocks`, `NavBlocks`, `NavMeshReady`, `SearchesRunning`, `SetDisabledAreas` |
| nbdebug | `includes.nbdebug.model`; `:ToggleLayer` |
| gamemode | `:Request` |

The director **no longer reads** `includes.npc_manager.bot_steering` or `npc.nextbot`. The soldier folder
reads `npc.nextbot` (6 files), and so do the bodies.

**The `WS` table:**
- Map and nav: `MapData`, `MapFile`, `SpawnPoints`, `SpawnState`, `ClipMasks`, `NavLinkCrossable`,
  `NavMeshUsable`, `KeyValues`.
- Teams: `TeamOf`, `SetTeamMember`, `SetPlayerTeam`, `TeamName`, `TeamNumber`, `LastTeamNumber`,
  `EnemyOf`, `TEAM_RED`, `TEAM_BLUE`, `TEAM_UNASSIGNED`.
- Round state: `Rules`, `State`, `STATE`, `Active`, `InSetup`, `InOvertime`, `IsAliveInGame`.
- Scheduling and events: `SlowTransactions`, `Deadline`, `Events`.
- Admin and messages: `Can`, `CompleteOptions`, `BroadcastText`, `Notify`.
- Soldiers and server: `BulletSteps`, `SoldiersEnabled`, `ServerIdle`, `ChangeToNextMap`,
  `Combatant`, `PlayerModels`, `SoldierKind`.
- The loader: `require`, `FeatureParts`, `FeatureLoader`, `FeatureLoaded`.

**`games.*`:**
- `gameplay.teams` (23 of the feature's files), `gameplay.capabilities` (`model.lua:19`),
  `gameplay.kill_icons` (`kill_feed.lua`).
- `gameplay.spawn` (including `SideClass`), `gameplay.rounds` (`sv_relations`),
  `games.gameplay.rounds.state` (`model.lua:13`), `games.gameplay.combat.bullet_steps`.
- `system.personalities` (`marksmanship.lua`), `system.names.Pick` (`sv_bot_quota.lua`),
  `system.permissions`, `system.gamemode`.
- `includes.factions`, `includes.admin_notices`.

**foundation:**
- `list.calendar`, `list.schedule`, `list.select`.
- `world.lease`, `world.grid.Thin`.
- `graph.search`, `graph.meshsearch` (on `main` it was `wetsands.navsearch`).
- `cache.memo`.
- `math.geometry`, `math.polyline`, `math.scalar`, `math.box`.

**Addons:**
- **wartactics**, 22 modules:
  - `squad`, `fireteam`, `lanes`, `posts`, `zone`, `explore`, `hunt`, `mission`;
  - `rooms`, `classes`, `incursion`, `ambush`, `intel`, `room_hints`, `hazards`, `sniper_spots`;
  - `scenario`, `scenarios`, `tuning`, `bot_quota`.

  `bridge` and `monitors` are now read by `entities/soldier/intention.lua`, not by the director.
- **NextSoldier:**
  - `body.gestures`, `body.responserules`;
  - `locomotion.path_hl2`, `path_tfbot`, `path_walker`;
  - `squad.behaviors` (snipe).
- **NextBot2:**
  - `behavior.action` (`Registered`), `engine`, `vision`, `world.doors`;
  - `player`: `Create`, `InputController`, `NO_SLOT`.
- **The global `nav_notes`**, NextSoldier's `lua/includes/modules/nav_notes.lua`: the war drops a
  note through `nav_notes.Annotator ():Drop` (`F/sv_obstacles.lua:370`).
- GMod's `navmesh` and `player_manager.GetPlayerClass`.

**Sandcastle managers:** none. The director reads no `game_manager`, `round_manager` or
`team_manager`.

## Client side

The feature has no client part, so the loader never announces it to clients. What clients run of the
war lives in root glue:
- `sh_aiwar.lua`: the convars, the slot events, `WS.AiWarActive`, the ragdoll fade
  (`CreateClientsideRagdoll`), and the Utilities > Sandcastle > AI War panel.
- `cl_aiwar_slots.lua`: the panel's slot list.
- `cl_kill_feed.lua`: the soldiers' names and colours in the death notices. It reads the sides from
  `ws.aiwar.combine`.
- nbdebug's `cl.lua` and `cl_rooms.lua`: the war's overlay and its rooms.

Which pure modules clients run, and who requires them:
- `model` and `slots`: `sh_aiwar` and `includes/settings`.
- `profiles` and `kill_feed`: `cl_kill_feed` and `capture/cl`.
- `marksmanship`: `sh_votes` and `sh_nextsoldier_host`.

**Files sent but never run.** `init.lua:20-36` sends clients every non-`sv` file under `features/`.
For the war that includes `arms`, `camps`, `health`, `inspect`, `looks`, `marks`, `sightlines`,
`sniper`, `spawns`, `vinput_commands` and the 11 scenario files: about 4,000 lines that no client
runs. `tests/client_shipping_test.lua` lets `inspect` and `scenario/*` name the soldier folder,
which clients are not sent.

**What the server loads on every map:**
- Six of the war's pure models load on every map, war or no war: `arms`, `kill_feed`,
  `marksmanship`, `model`, `profiles`, `slots` (`docs/indev-review.md:642-645`). The entities' and
  the glue's top-level requires load them.
- The director's parts load only when `LoadDirector` is first called: on a start, an autostart, or a
  slot request.
- On a map with no team spawns, `PlaceSpawnBases` calls it too (`sh_aiwar.lua:208-214`), so such a
  map loads the whole director.

## Tests

75 of the 533 files in `tests/` name the war: `battle_brawlers`, `battle_brawlers`, the soldier folder,
`player_beachbot` or `trait_soldier`. The `war` group in `tests/suites.lua:64-75` maps to itself
`F/`, `entities/soldier/`, `player_beachbot/`, `npc_nextsoldier/`, `sh_aiwar.lua`,
`cl_aiwar_slots.lua`, `trait_soldier.lua` and `battle_brawlers.lua`.

- **40 files require a module by name** (`T.require ("battle_brawlers.<m>")`). They are coupled to
  the module's name only. Among them:
  - `features_aiwar_model_test` (870 lines);
  - the `aiwar_<mode>_test` files;
  - `features_aiwar_{arms,camps,health,inspect,kill_feed,looks,marks,marksmanship,profiles,sightlines,slots,sniper}_test`;
  - `aiwar_soldier_behaviors_test` (2,120 lines, over the soldier folder).
- **22 files hard-code `battle_brawlers/` paths.**
  - `aiwar_controller_test` (1,962 lines) runs `F/sv.lua` with `FeatureParts = T.FeatureParts` and
    a fake `FeatureLoader` (`:36,221-232,395`).
  - `aiwar_soldier_contract_test` uses `T.FeatureParts`.
  - The others: `aiwar_director_test`, `aiwar_bot_class_test`, `aiwar_npc_soldier_test`,
    `aiwar_soldier_folder_test`, `client_shipping_test`, `games_system_features_test`, `vfs_test`,
    `ws_mounts_test`, `dev_reload_*` and `features_aiwar_{bases,bench,probe,room_for_squad}_test`.
- **`aiwar_director_test` holds the shape this census builds on.**
  - `:307-312`: only the library names the feature.
  - `:293-305`: the director is loaded "through the feature loader". This case changes when the
    loader goes.
- **Mounts:** `sh_mounts.lua:15-16` mounts `A` as `G/battle_brawlers/` and `SO` as `E/soldier/`.

## Sandcastle counterpart

Nothing in Sandcastle runs bots with minds or fights a war. The two meet only at seams.

- **The cart.** Sandcastle's `team_train_watcher` fires `CartConcept`, and Wetsands does not
  shadow it. The war's cart reads (`F/sv_field.lua:219-229`: `IsActive`, `Train`, `PathNodes`,
  `TrainDistanceAlongTrack`, `NextCheckpointDistance`) are its methods
  (`team_train_watcher/init.lua:751-787`).
- **MvM bots.**
  - `game_mvm` makes inert robots with `player.CreateNextBot` and leaves their mind to the
    gamemode: `GAME.SetBotThinking` and the `PopulationBotCommand` hook
    (`game_mvm.lua:13,94,101,139`).
  - The war's `scenario/mvm.lua` and its own `tf_bot_quota` answer the same question apart from it.
- **Teams.**
  - `team_manager.EnemyOf` (`team_manager.lua:25`) duplicates `gameplay.teams.EnemyOf`.
  - `team_manager`'s team classes say what the war's `model.FACTIONS` says, in other words.
    Wetsands' `team_class/hl2.lua`, played by `game_hl2`, puts the rebels on RED and the Combine on
    BLU. `FACTIONS` makes BLU the Combine's home and RED the Resistance's, and swaps them when the
    defenders win.
- **Rounds.**
  - Under Wetsands, `round_manager` is now Wetsands' own (`sv_round_manager.lua`; the "round
    substitution" in `docs/wetsands-sdk-ports-plan.md`), carried out by the rounds controller.
  - The war listens to that controller's hooks, not to `round_manager`'s.
  - The SDK plan's slice 3 would have Sandcastle's round run `RoundWin`, `RoundFreeze`,
    `RoundSuddenDeathEnd`, `RoundActivate` and `MatchEnded` under these names (plan `:172-176`).
- **Games.**
  - The scenario registry is keyed by the rounds **Mode NAME** (`F/scenario.lua:11-23`).
  - Sandcastle's games are classes: `game_payload`, `game_ctf`, `game_mvm`, `game_control_points`,
    `game_elimination`, `game_teamplay`.
  - Wetsands' own games are `game_team_class` and its `game_hl2`, `game_cstrike` and
    `game_blackmesa`.
  - The war's variants map almost one to one onto Sandcastle's games, but each variant is AI
    strategy over a mode, not the mode's rules.
- **"Controller".** The parts still call the director `Controller`, as `indev` decided
  (`docs/indev-review.md:752`, decision K). The ports now say `director`. Sandcastle's
  `GM:AddController` sense is untouched.

## Proposed destination

The director is an overlay on whatever game the map applies, so it cannot be a game class. One piece
of it already passes the global-table test: `battle_brawlers`. The rest is the war's internal model. It
goes to libraries, to entity code, or to an addon.

| # | Piece | Kind | Name | Merged from | ~Lines | Readers |
|---|---|---|---|---|---|---|
| 1 | The door to the war | **Wetsands service global** (stays) | `battle_brawlers` | `includes/modules/battle_brawlers.lua` | 70 | see note 1 below |
| 2 | The running war, server side | **Wetsands library**, server only, root plus parts | `aiwar` (`includes/aiwar.lua`, `includes/aiwar/*.lua`) | `sv.lua` and the 25 parts. `spawns` goes into the map part; `marks` and `camps` into the marks part; `inspect` into the report part; `sightlines` into the bots part, which `sv_snipers` reads it from; `sniper`'s `Goal` and `Odds` into the snipers part; `looks` into the bots part until R3 deletes it | 7,750 | `battle_brawlers` alone (plus the dev reload and the tests) |
| 3 | How the soldiers play each mode | **Wetsands library**, server only, root plus one part per variant | `aiwar_scenarios` | `scenario` 63 (its `Register` lines become the root) and `scenario/*` 2,686 | 2,750 | library 2 (`sv_field`, `sv_war`); tests |
| 4 | Who fights: factions, kinds, roles, stances, waves, phases, slots, profiles | **Wetsands library**, shared | `aiwar_rules` | `model` 966, `slots` 281, `profiles` 84 | 1,330 | `sh_aiwar`, `cl_aiwar_slots`, `includes/settings`, `cl_kill_feed`, library 9, libraries 2 and 3, the actions (`doctrine`, `intention`, `carnage`), `npc_nextsoldier` (`shared`, `init`) |
| 5 | Who a bot is, and how well it plays | **Wetsands library**, shared | `bot_persona` | `marksmanship` 125, `games.system.names` 93, `games.system.personalities` 474. The last two come off the global table | 690 | `player_beachbot` (`ProfileFor`, `MarksmanshipFor`, `SightFor`), `sh_votes` (the levels), `sh_nextsoldier_host` (`For`), library 2 (`names.Pick`, `For`) |
| 6 | When a retreating soldier goes for a health kit | **entity code** | the retreat action: `entities/soldier/retreat.lua`, which moves to `player_beachbot/actions/` at the beachbot plan's step 5 | `health` 53 | 220 | the action itself |
| 7 | The sniper's rules | **entity code**, split by reader | `Trespasser`, `Immediate` and the constants go into the sniper action. `AimLift`, `CLOSE_RANGE` and `HEAD_ABOVE_EYE` go into `player_beachbot` until R2 retires them. `Goal` and `Odds` go into piece 2 | `sniper` 100 | n/a | the sniper action, `player_beachbot`, library 2 |
| 8 | The VInput commands a look sends | **entity code** now, then **delete** | `player_beachbot/` | `vinput_commands` 47 | 47 | `player_beachbot/init.lua:57` alone. The beachbot plan's R1, R2 and N4 retire it (`docs/beachbot-components-plan.md:93`) |
| 9 | Kill feed rows | **Wetsands library**, shared (not the war's) | `kill_feed` | `kill_feed` 123 and `games.gameplay.kill_icons` 94, which comes off the global table | 220 | `cl_kill_feed`, `sv_kill_credit`, `includes/kill_icons_sheet`, and capture's client wherever its game or presentation lands |
| 10 | Weapon profiles, and the pick by range | **addon: NextSoldier**, merged into `nextsoldier.body.weapons` (contestable) | `nextsoldier.body.weapons` | `arms` 241 | 400 | `player_beachbot` (11 names); `npc_nextsoldier` (`Loadout`, `Choose`, `Classes`, `Ranges`, `Damage`, `Interval`, `Melee`); `npc_civilian`; library 2 (`IDLE_DISTANCE`) |
| 11 | The switch, convars, commands, slot events, panel and slot list | **Wetsands root glue** (stays) | `sh_aiwar.lua`, `cl_aiwar_slots.lua` | n/a | 674 | n/a |
| 12 | Plumbing | **delete** | n/a | `Map.LoadedFeature` (`F/sv_map.lua:146-151`); `WS.FeatureParts`; the `ns_marks` Global2 value, which nothing reads | n/a | n/a |

Two neighbouring `games.*` folds that the war owns:
- **`games.gameplay.tactics`** (56 lines) folds into the wartactics addon. Its only reader is
  `wartactics.fireteam` (`addons/wartactics/lua/wartactics/fireteam.lua:25`), the engine it
  describes. It merges into that module, and the `gameplay.tactics` global goes.
- **`games.gameplay.capabilities`** (37 lines) folds into a Wetsands library.
  - Its readers are the war's model and `games.gameplay.handicap` (50 lines). Root
    `sv_handicap.lua` feeds the handicap to the war.
  - The two would merge into one library, `handicap`, of about 90 lines, read by `sv_handicap` and
    library 4.
  - Contestable: the handicap is not the war's. The census of root glue decides it.

### Why each piece goes where it does

1. **`battle_brawlers` is a service.**
   - **What it serves:** the running war, one object per map.
   - **Its verbs:** `RegisterDirector`, `LoadDirector`, `FindDirector`, `IsRunning`, plus the
     port's 19 methods and 5 fields.
   - **Its callers in code:** `sh_aiwar`, `sh_toggles`, `sv_handicap`, `sv_voices`, builder,
     `player_beachbot` (3 files), `npc_nextsoldier` (2 files), and `entities/soldier/` through
     `me.director`.
   - **Its callers in tooling:** the workbench's `sv_state` and 9 probes, `rooms_dump`, and the
     follower-gaps and long-ticks experiments.
   - It holds no rule (`battle_brawlers.lua:8-10`). It is widely used and it is a service, so it
     passes the test.
   - **The one change it needs:** `LoadDirector` stops calling `WS.Feature ("aiwar")` and loads
     library 2 itself. It includes the library's root and keeps it in its own table, as it keeps
     `registeredDirector` today. No caller outside the war changes its call.
2. **`aiwar` is a library.**
   - It is one thing, the war's run, and today it is one environment over one table.
   - The six modules merged into it each have readers only inside it:
     - `looks`: the root and `sv_fighters`;
     - `sightlines`: `sv_bots` and `sv_snipers`;
     - `inspect`: `sv_report`;
     - `marks` and `camps`: `sv_marks`;
     - `spawns`: `sv_map`.
   - The parts must stay separate files. The tactical-world parts alone declare 297 top-level
     locals, and `sv_map` declares 54 (counted by script). As one chunk they would exceed LuaJIT's
     200 locals per function.
   - **Contestable: who loads it.** Loaded by `battle_brawlers`, it needs no change in Sandcastle and
     keeps the war's one door. Reached by `GAMEMODE:Include ("aiwar")`, it needs `libraries.lua` to
     search the derived gamemode (`loader.md`) and opens a second way in.
   - **Contestable: a GMod half of wartactics.** About 3,070 lines of the director are the GMod side
     of wartactics' pure models: `sv_rooms`, `sv_classes`, `sv_intel`, `sv_room_hints`,
     `sv_lanes`, `sv_posts`, `sv_hazards`, `sv_snipers`, `sv_marks`, `sv_obstacles` and
     `sv_probe`. `docs/wartactics-engine-plan.md` §6a' queues them for wartactics.
     - The cost is a host port for everything those parts read: the npc controller's 19 members,
       `WS.MapData`, `WS.SlowTransactions`, and the director's `war`, `soldiers` and `scenario`.
     - Do it only after §6a splits the shared root. Before that, moving them moves the coupling
       instead of cutting it.
3. **`aiwar_scenarios` is a library.**
   - The variants require library 4, `entities.soldier.doctrine` and `includes.hostage.*`.
     Sandcastle must not reach into Wetsands (`tests/ws_sandcastle_stands_alone_test.lua`), so the
     variants stay Wetsands'.
   - The 11 files declare 244 top-level locals, over the 200 limit, so the library stays a root
     plus parts.
   - The root keeps `scenario.lua`'s `Register` lines into `wartactics.scenarios.Shared`, which run
     at load.
   - **Contestable:** each variant could hang off a Wetsands game class as `GAME.AiScenario`, on a
     derived `game_payload` and the like. That loses three things:
     - the freeform scenario;
     - the priority registry that addons register into;
     - the variants' reuse of one another: `koth` and `arena` build on `control_points`, and
       `defuse`, `hostage` and `mvm` on `ctf`.
4. **`aiwar_rules` is a library.**
   - Its three files are read together on the client: `sh_aiwar`, `includes/settings` and
     `cl_kill_feed`.
   - `slots` names the model's factions and sizes; `profiles` holds the kinds `FACTIONS` lists.
   - Together they declare 74 top-level locals.
   - **Contestable:** `profiles` could be the NPC body's own code. The beachbot plan keeps it in the
     war because "the NPC body reads it" (`docs/beachbot-components-plan.md:195`). `cl_kill_feed`
     and `sv_enlist` read it too.
   - The beachbot plan's step 2 removes `SOLDIER_CLASS`, `War:Draft`, `DraftedCount` and
     `Reinforcements` from `model`.
5. **`bot_persona` is a library.**
   - A bot's name, its character (skills and tempers) and its aim under `tf_bot_difficulty` change
     together and are read together. `marksmanship` reads `personalities` (`SKILL_EVEN`,
     `LevelShift`), and `personalities` reads `names`.
   - It is shared because `sh_votes` and `sh_nextsoldier_host` run on clients. For the same reason
     it cannot be `player_beachbot`'s code: bot classes run on the server only.
   - It has 22 top-level locals in 690 lines.
   - **Contestable:** the beachbot plan keeps `marksmanship` as "the director's"
     (`docs/beachbot-components-plan.md:105`). By its readers, the director is the smallest of five.
6. **`health` goes into the retreat action**, its only reader (`entities/soldier/retreat.lua:9`).
7. **`sniper` is split.**
   - Its three readers sit in three places and use disjoint names (read by script):
     - `sv_snipers`: `Goal`, `Odds`;
     - the sniper action: `Trespasser`, `Immediate`, `ATTACK_LINGER`, `MELEE_RANGE`, `SCOPE_LEVEL`;
     - `player_beachbot/init.lua`: `AimLift`, `CLOSE_RANGE`, `HEAD_ABOVE_EYE`.
   - The split removes a 100-line module.
   - **Alternative:** keep the module whole inside the sniper action and let the director require
     that file. That breaks the ratchet "the war names only `doctrine` and `intention`"
     (`tests/aiwar_soldier_folder_test.lua`).
8. **`vinput_commands`.** On `indev` it moved to the class's use (on `main` it was
   `drive_orders`), and its one reader is the class.
9. **`kill_feed`.**
   - It needs the war only to list the soldier kinds. It is Wetsands' presentation, and all three
     readers of `gameplay.kill_icons` are kill-feed code.
   - **Contestable:** it could fold into `sh_kill_credit.lua` as root glue instead, but capture's
     client reads its constants.
10. **`arms`.**
    - It names no war noun: it holds the HL2, Black Mesa and CS:S weapon numbers and picks a weapon
      by range. NextSoldier's `body.weapons` is "the soldiers' own guns" and already lives beside
      it.
    - Merged there, it becomes part of an addon's published namespace, so a global. The operator
      has not ruled on whether addons keep their namespaces. Every reader is a soldier body.
    - **Alternative:** a Wetsands library `arms`. That needs `GAMEMODE:Include` to reach Wetsands.
    - The beachbot plan keeps `arms` as "the director's". By its readers, the director uses one
      constant.
12. **The deleted plumbing.**
    - `LoadedFeature` goes once rounds, capture, flag and hostage have seams of the SDK's or of a
      service's (Blockers 1).
    - `FeatureParts` goes with the loader: library 2's root includes its parts by hand.
    - The `Adopt` re-classing stays if `dev.reload` reruns library 2's root (Blockers 7).

Not proposed here, because both are the npc agent's:
- the npc feature's route and blocker service, whose heaviest reader is the director;
- `npc.nextbot`, which the actions and the bodies read.

## Blockers and risks

1. **The director reads six features' controllers by method.**
   - rounds (7 members), capture (3), flag (4), hostage (1, plus 2 modules), payload's model, and
     npc (19, two of them raw fields).
   - Rounds and capture ride the SDK plan's slices 3-6, which name `F/sv_field.lua`,
     `sv_enlist.lua` and `sv_room_hints.lua` (`docs/wetsands-sdk-ports-plan.md:218,225`).
   - The other four need a seam first.
   - `player_beachbot/sv_port.lua` also reads the npc controller.
2. **The scenario key.**
   - It is the rounds Mode `NAME`, reached through `LoadedFeature ("rounds")`
     (`F/sv_map.lua:155-159`).
   - After slice 3 there is no rounds feature to ask.
   - By the operator's decision 2, koth and arena merge into Sandcastle's existing games, where
     neither has a class of its own.
   - So the key has to come from the active game's rules
     (`game_manager.GetCurrentScenario ():GetRules ()`), not from a class name. Each variant needs
     a rule key that the merged games set.
3. **Hook names.**
   - Five hooks the war hears are Wetsands rounds' own: `RoundWin`, `MatchWin`, `RoundFreeze`,
     `RoundActivate`, `RoundSuddenDeathEnd`. Slice 3 item 1 keeps these names in Sandcastle's
     round.
   - Three more come from rounds and `includes/gamemode` and need a home: `TeamCombatants`,
     `HaveCombatants`, `GameplayBotsReady`.
4. **The beachbot plan moves the same code, and nothing past its step 0 is built.**
   - Step 2 takes the NPC out of the war: the draft, `ns_soldiers_actor`, the NPC's port,
     `ws_aiwar_trace`.
   - Step 5 moves `entities/soldier/` into `player_beachbot/actions/`.
   - Steps 12-14 retire Wetsands' port and `trait_soldier.lua`.
   - R1 to R3 and step 17 retire `vinput_commands`, the `looks` job and the `plans` scheduler.
   - Migrate library 2 after the plan's step 14. Before then, two plans would rewrite `sv_enlist`,
     `sv_bots`, `sv_field` and the trait at once.
5. **`ws_aiwar_sitting_enabled` is created in the NPC's port file** (`npc_nextsoldier/sv_port.lua:63`),
   which the beachbot plan's step 2 deletes.
   - After that, the director's callback (`F/sv_enlist.lua:439`) and `trait_soldier.lua:186` would
     name a convar nothing creates.
   - Its `CreateConVar` needs a new home. By its neighbours, that would be `sh_aiwar` (inferred).
6. **Reach-ins past the port.**
   - builder writes `baseCache` (`includes/builder/sv.lua:245`).
   - `sv_handicap` drives `war:SetCapabilities` through the `war` field.
   - The workbench reads about 10 fields and the `War` model's own methods.
   - The 12 experiment scripts call `WS.Feature ("aiwar")`. They break the day the loader goes, and
     no test sees them.
   - `probes/tactical_behavior_check.lua` requires `battle_brawlers.marks`, which piece 2 absorbs.
7. **Live reload.**
   - `dev.reload` reloads the feature in place. `Adopt` keeps the six part objects and the calendar
     (`F/sv.lua:139-209`).
   - A library that `battle_brawlers` includes has no reload rule yet (`loader.md`). The project's
     live-test rule (`.claude/rules/live-server.md`) needs one before library 2 lands.
   - `battle_brawlers` itself already has the `library` kind.
8. **`GAMEMODE:Include` searches only Sandcastle**
   (`addons/sandcastle/gamemodes/sandcastle/gamemode/includes/libraries.lua:12`).
   - That blocks libraries 3, 4, 5 and 9 as written.
   - It does not block library 2, if `battle_brawlers` loads it.
9. **nbdebug owns the war's view.**
   - It defines `game_aiwar_debug` and `game_aiwar_rooms`, and it loads
     `includes.nbdebug.aiwar_overlay`.
   - The director requires `includes.nbdebug.model` in three parts.
   - nbdebug's destination has to be decided together with this one.
   - NextBot2's debug layer now has a gamemode slot, `GAME1` (`nextbot2.debug.model.Claim`), which
     the war's overlay could claim instead. That option is inferred and not traced.
10. **Tests.**
    - 40 files require `battle_brawlers.*`, and 22 hard-code the folder.
    - `aiwar_controller_test` fakes `FeatureParts` and `FeatureLoader`.
    - `aiwar_director_test:293-305` asserts the feature loader.
    - The `war` group in `tests/suites.lua`, the `A` mount in `sh_mounts.lua`, `vfs_test` and
      `ws_mounts_test` all name the folder.
11. **MvM's two bot owners.**
    - Once MvM moves upstream, `game_mvm`'s inert robots and the war's `tf_bot_quota` bots would
      meet on one MvM map.
    - `tf_bot_quota` could become a Sandcastle-level bot quota that serves both. That is
      contestable: it has two callers today.
12. **Clients download about 4,000 lines they never run** (see Client side). This ends by itself
    once only libraries 4, 5 and 9 are shared.
13. **Stale names, in comments only.**
    - Comments in wartactics (`fireteam.lua:2`, `tuning.lua:45`) and NextSoldier
      (`body/responserules.lua:20-37`, `base_nextbot2/locomotion/sv_model.lua:21`) cite
      `battle_brawlers.ns_behaviors`, which no longer exists.
    - wartactics' `squad`, `lanes` and `explore` describe their members as "battle_brawlers.model's".
      That is a data contract with library 4, stated only in comments.
