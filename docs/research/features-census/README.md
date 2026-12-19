# Census of Wetsands' features, before the feature model is retired

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`, nextsoldier `b8b022b`,
wartactics `c475c1a`, foundation `f6d204e`).

One record per feature (`<feature>.md`), and `loader.md` for the loader
itself. The plan that acts on it is written after the census, not here.

## The operator's decisions so far

*After the census:* Wetsands is only NextBot2, the AI war (Battle Brawlers) and foundation; every
other row below whose Kind is W is Sandcastle's, which may stand on foundation's Lua twins
(`docs/wetsands-features-retirement-plan.md`, decision 0). Where a record below blocks a move on
"Sandcastle has no foundation", that block is lifted; NextBot2's is not.

1. **Destinations per feature.** No blanket default home.
2. **Upstream:** TF2's game modes and the Halloween family go into Sandcastle,
   merged into its existing games (`game_payload`, `game_ctf`, `game_mvm`,
   `game_control_points`) where they exist. Wetsands keeps the AI war and its
   own presentation. *Corrected after the census:* Sandcastle holds the CS:S
   modes as well, with their sides and map entities, and the HL2 and Black
   Mesa games (`game_team_class` and its classes), and its hostages are GMod
   NextBots that Wetsands replaces with `npc_civilian`
   (`docs/wetsands-features-retirement-plan.md`, decisions 2 and 3). The defuse
   and hostage records' "Proposed destination" were read under the earlier
   rule; their parts hold, their home is Sandcastle.
3. **Order:** leaf features first; rounds and capture move with
   `docs/wetsands-sdk-ports-plan.md`'s slices 3-6.
4. **The principle** (the operator's words): "we're no longer using a module()
   forward design generally, we only want generic and widely used technology
   on the global table. modules themselves are moreso self-contained libraries
   though these need to also be limited so promote reuse and adaptability. I
   don't want 20+ modules doing one operation."

## The global-table test (the operator's, settled)

- **Global:** widely used *and* a service or a utility. A service is an
  interface many systems act through onto a shared resource, as GMod's own
  `navmesh`, `timer` and `killicon` are; the operator's example is
  `nav_notes` (on `indev`: `addons/nextsoldier/lua/includes/modules/nav_notes.lua`, "a global
  library as action_registry is"), dropping and removing nav annotations, called by the AI war,
  NextBot2's locomotion and debug, the bot players and `info_annotator`. On `indev` Wetsands'
  own precedent is `battle_brawlers` (see loader.md). A utility is stateless helpers. A game noun does not disqualify a
  service: `round_manager` and `team_manager` are services.
- **Not global:** a system's internal model of its own rules or state (a game's
  state machine, a controller's tables, a mode's scoring).
- **Library:** self-contained, few, grouped by cohesion (code that changes and
  is used together), reached by `GAMEMODE:Include`, not a global.
- **Everything else:** a game class, an entity's own code, a trait, a
  player_class, or root glue.

## What the principle reaches beyond the features

- The `games.*` namespaces (`gameplay`, `npc`, `system`) publish 41 deferred
  globals. Readers per module (files, tests included): from 1
  (`gameplay.tactics`) to 92 (`gameplay.teams`); 40 of 41 have more than one
  reader. By the test above most are game nouns and come off the global table.
- foundation publishes about 50 modules, several of one or two functions
  (`math.weighted` 1, `math.interval` 2, `math.stats` 2). Foundation is generic
  and stays global; whether its granularity answers to "20+ modules doing one
  operation" is the operator's call.

## Results

One line a feature; the record holds the pieces, callers and contested choices. **Kind** is
where the bulk lands: S = Sandcastle, W = Wetsands. "Blocked by" names the first thing that
must exist before the feature's loader entry can go.

| Feature | Lines | Kind | Destination | Blocked by |
|---|---|---|---|---|
| nodegraph | 561 | delete | switched off, nothing reaches it | nothing |
| system | 17 | W root glue | `con_spew` completion into `logging.lua` | nothing (a command and a convar share the name: check live) |
| combat | 102 | split | `TeamOf` deleted; `InRespawnRoom` to the soldier entity; `Explode` a Sandcastle `util.TFBlastDamage` | no test covers it: tests first |
| tag | 190 | entity | into the Horsemann entity | its one reader is in haunting |
| wheel | 56 | entity | the model into `wheel_of_doom`, the dancer's constants into `merasmus_dancer` | conditions and attributes are Wetsands' (for the upstream step) |
| hazards | 25 | S library + entities | the shared base a library `hazards`, each variant its entity's | combat's `TeamOf`/`Explode` |
| attributes | 94 | S extension | a Player extension | the speed bonus lives in Wetsands' movement |
| nbdebug | 2,516 | delete + aiwar | its copy of NextBot2's debug layer deleted; the war's overlay to the war | `docs/nb2-debug-retire-ws-nb-plan.md`'s Wetsands steps, none done |
| npc | 2,050 | split | route searches a W service global (`nav_routes`, name open); the Halloween binding to the boss and soldier entities; `games.npc.*` split; profiling deleted | Sandcastle has no foundation or NextBot2 |
| builder | 540 | S library + game class | `game_builder`; the piece entities their own code. Not a service: its 27 readers are its own family | it calls rounds, capture and payload's controllers |
| editors | 209 | delete | a facade: each command onto what it changes (`round_manager`, the timer, the gamerules entity, `game_payload`) | slices 3-5 |
| spells | 2,227 | S library | one library `spells` (15 files merged, 98 locals) | Sandcastle has no TF2 conditions system |
| holiday | 506 | S service + game class | the service global `holiday` (`IsActive`, `AllowsHaunting`, the spell switches) and `game_halloween` | its clients' particles and sounds load through the feature loader |
| boss_timer | 329 | S game class | into `game_halloween` | reads capture, the round's clocks and setup: slices 3, 4, 6 |
| haunting | 4,183 | entities + game class | each boss's rules its own entity's (one library would be 203 locals); the controller to `game_halloween` | the bosses stand on `npc.nextbot`, the npc registry and conditions |
| graveyard | 285 | S game class | `game_graveyard` on `game_arena`, deciding by `RoundWinner` | Wetsands' round never asks `RoundWinner`: slice 3 |
| arena | 166 | S game class | `game_arena` on `game_elimination`, its entity and HUD | slices 3-6 |
| koth | 318 | S game class | `game_koth` on `game_control_points` | slices 3-6, and 4 and 5 |
| payload | 738 | S game class | mostly a duplicate (its HUD 268 of 291 lines Sandcastle's): four behaviours into `game_payload`, the rest deleted | half its cart events call capture |
| flag | 592 | S game class | `game_ctf` and a HUD file; the soldier mixin a trait or `entities/soldier/` | its time-limit win is a Wetsands round mode |
| mvm | 208 | S game class | two behaviours into `game_mvm`, the rest deleted | `game_mvm` never applies under Wetsands |
| capture | 2,024 | S ports + service | the SDK ports grown; `tf_objective_resource` the service (or a thin `control_points` global); the model global and bindings deleted | slices 3-6 |
| rounds | 3,076 | S managers | the flow into `round_manager`, `sc_gamerules`, the timer port; the modes game classes; a W library `map_rotation` and `round_text` | slice 3 step 1: 12 callers have no home even after slices 3-6, 12 more only in part |
| gamemode | 1,088 | S + W | the switch to `sandcastle_gameplay`; the wait to `round_manager.SetWaiting`; ready-up to `game_mvm` | Wetsands forces `sandcastle_gameplay` off; `round_manager` has no halted state |
| world | 265 | S library | `map_doors`, driven by `round_manager` | Sandcastle cannot record a map's output connections |
| defuse | 633 | S game class (corrected, see below) | on `game_elimination` | Wetsands' round (no stalemate, freeze time or timer-expiry win in Sandcastle's) |
| hostage | 1,364 | S game class (corrected, see below) | on `game_elimination`; `groups` to the war, `rules` to `cs_gamerules`, `models` to `npc_civilian` | as defuse |
| aiwar | 12,502 | W libraries + service | `battle_brawlers` stays; libraries `aiwar`, `aiwar_scenarios`, `aiwar_rules`, `bot_persona`, `kill_feed` | it reads six features' controllers; the BeachBot plan rewrites it to step 14 |

New globals proposed, all services: `holiday`, `nav_routes` (name open), and capture's
`tf_objective_resource` (an entity, or a `control_points` global). Everything else lands in an
entity, a game class, a library or root glue.

## What the census found

- **"Leaves first" has few leaves.** Five features can go with nothing else built (nodegraph,
  system, combat, and tag and wheel into their entities). Every other one waits on the SDK ports
  plan's slices 3-5, the nb2 debug retirement, the BeachBot plan, or something Sandcastle lacks.
- **Upstream is a second move, not the same one.** What stops most Halloween and TF2 pieces is
  Sandcastle, not the loader: it has no TF2 conditions, no foundation or NextBot2 (CLAUDE.md:
  Sandcastle has "No foundation and no feature loader"; the bosses stand on NextBot2), and under
  Wetsands no game's `PatchMap` runs (`ws_gamerules` replaces `sc_gamerules`). A feature can be
  dissolved into Wetsands' own entities, game classes and libraries now, in Sandcastle's
  vocabulary, and moved up when Sandcastle can hold it.
- **A game class is the wrong home for content that runs beside every game.** During a bonus round
  `game_manager.Active` returns that round's game alone, so `game_halloween` and `game_graveyard`
  would stop, and the AI war runs over whatever the map plays. Holiday content is a service
  plus entities first, a game class only for what is a game.
- **Prerequisites the plan needs before any library lands:** `GAMEMODE:Include` searches
  Wetsands' `includes/` (loader.md); `dev.reload` reloads an Include library; a replacement for
  the loader's client announcement and `resources.lua`; the twelve `.workbench/experiments` that
  call `WS.Feature ("aiwar")`, which no test scans.
- **The SDK ports plan is stale:** `round_manager` is 511 lines on `indev` (it says 197); the door
  handling (`world`) is missing from its round audit; 8 hooks rounds runs have no listener
  anywhere and can be dropped; scenarios saved mid-round snapshot the rounds controller and break
  once `round_manager`'s coroutine replaces it.

## Defects found on the way (read, not run)

- `entities/entities/merasmus_dancer.lua:15` requires `includes.wheel.model`, which moved to
  `includes/gameplay/wheel.lua` in sandcastle `78a02d0`: the Wheel's dance effect should fail as
  its dancer initialises.
- Wetsands' interim `gamerules/game_control_points.lua` copies Sandcastle's `Standing`, which calls
  `master:GetControlPoints ()`; Wetsands' `team_control_point_master` (on `base_point`) has no such
  method. `includes/rounds/sv_gamerules.lua:80,113` reaches it from `EndEarly`, when the war reports
  the objective unreachable: on a control point map that should error.
- `includes/builder/sv.lua:245` writes `battle_brawlers.FindDirector ().baseCache`, outside the
  director's `FIELDS`: the one service on `indev` is already reached round.

### In `util.TFBlastDamage` (once the combat controller's `Explode`), against TF2 and GMod's API

Read against the Source SDK's `tf_gamerules.cpp` and the GMod wiki; none run in the game. Recorded,
not fixed (the operator's word).

- **Distance:** TF2 takes the nearer of a victim's centre and origin for players only, and for
  anything else the distance to where the trace ends (`CTFRadiusDamageInfo::ApplyToEntity`). The
  `Explosion` model takes the nearer of the two for every victim.
- **Trace:** TF2's blast passes through players, projectiles and the victim's friendly buildings.
  Ours passes through players only, and by a filter function, which the wiki calls "super slow".
- **Radius check:** TF2 drops a victim whose collision box's nearest point (`CalcNearestPoint`) is
  beyond the radius. Ours asks `Entity:NearestPoint`, which the wiki says is where a ray from the
  position to the box's origin meets the box: never nearer than the true nearest point, so it can
  drop a long prop whose end is inside the radius. It also says SOLID_NONE affects it.
  `ents.FindInSphere` already tests each oriented bounding box against the sphere, which is TF2's
  check, so the second test only takes victims away.
- **Force:** TF2 makes a blast force when none is set (`CalculateExplosiveDamageForce`, scaled by
  falloff). Ours sets none. The wiki says a damage force moves only VPHYSICS entities (players and
  NPCs get one worked out from the inflictor), so our blasts should not push props or ragdolls.
- **Shared damage info:** the wiki says `DamageInfo ()` returns one shared object (issue 2771). Each
  victim's is filled in again, but the fields we never set (force, weapon, ammo type, the reported
  position, custom damage) may keep whatever the last user of the object left in them. Unverified
  in game.
