# `player_beachbot` owns its behaviours, vision and components: plan

Status: revised 2026-12-18 for the operator's answers (§7): the war drops `npc_nextsoldier`, the
war's actions move into the class and the soldier port is retired; R1 to R3 come before the
locomotion step. For the operator's review. Nothing here is built but step 0, which is under way.

> "player_beachbot is missing behaviors, vision, and other components though. these are worth
> migrating over" (the operator, 2026-12-18)

Paths are under `addons/sandcastle/gamemodes/wetsands/` unless they start with `tests/`, `docs/`,
`addons/`, `cfg/` (`addons/sandcastle/cfg/`) or `.workbench/`. `C/` is
`entities/nextbots/player_beachbot/`, `A/` is `gamemode/features/aiwar/`, `NS/` is
`addons/nextsoldier/`, `WT/` is `addons/wartactics/lua/wartactics/`, `DEV/` is
`addons/sandcastle_dev/lua/sandcastle_dev/`. The action names are those of the rename
(`BeachBotMonitor`, `BBotStrategyMonitor`, `BeachBotChase`...; `Travel` and `Objective` unchanged).

## 1. Intent

**What:** the AI war fields one body, the bot player *player_beachbot*, and its class folder reads
as NextBot2's convention does (`NS/examples/nextbot2_troublebot/lua/nextbots/player_troublebot/`:
`init.lua` + `vision.lua`, actions that take the player as `me` and reach the class through
`nextbot2.player.InputController (me)`): the class holds its actions, declares its sight, names its
tree, prices its paths and makes its keys through `base_nextbot_player`'s hooks, under the base's
names. What the base or the binary already does is deleted from Wetsands; what the war's feature
does *to* a bot from outside moves into the class.

**Why:** the programme's two rules: code leaves the feature controllers, and Lua configures while
Rust decides. With one body, the soldier port that let one action run on an NPC and a player has
nothing left to join.

**Constraints:** rules live in the class's folder, no side "rules" modules and no thin wrappers
over the feature; the base's names (`GetEnemy`, `GetPathSpec`, `FollowPath`), never a second name;
no new behaviour fields on the bodies; ==no new tests== (existing ones adapted; tests of removed code
deleted); no milestone labels in code; Rust `unsafe` allowed for R1 to R3 (§7 Q3), each block with a
`// SAFETY:` comment in a module of its own (`NS/CLAUDE.md`); each step ships to `indev` with the
war playing at 8v8.

**Components** (the operator's reading, §7 Q2): the class configures the engine's own locomotion,
body and vision. It does not override them with Lua component tables (`GetComponentClass`).

## 2. History that binds the plan

| Question | Answer | Source |
|---|---|---|
| Why did the war field `npc_nextsoldier` as well as bot players? | Bot players pass every map trigger and filter written for players; the NPCs were kept as the other actor, never both at once, and set aside once bots became the default | 229d76d7, 63940732, dbf8444c, 80d6c09b |
| What is the soldier port for? | One action running on an NPC and a player: NextSoldier's `nextsoldier.behavior.PORT` (`METHODS`, 42 names), its comment saying part of it "is still the AI war's... to move out with the orders"; Wetsands' halves: the NPC's (`npc_nextsoldier/sv_port.lua`), the bot's (`C/sv_port.lua`), the shared half (`gamemode/includes/trait_soldier.lua`) | a1006fac, 315480d5, 25d50be4, c1082dbd |
| Why do `npc_ctfbot` and `npc_civilian` derive from `npc_nextsoldier`? | For its body: climbs, vaults, hops, voice, deaths, steering (`SteerSelf`). Neither enlists: `npc_ctfbot` runs NextSoldier's native `ctfbot` kinds (spawned only by `DEV/probes/ctfbot_check.lua`, `ctfbot_demo.lua`); `npc_civilian` is `cs_logic_hostage`'s `BODY_CLASS` | 335701c9, `npc_civilian.lua:1-16` |
| Why is `BOT.Vision` false on the war's bot? | The port makes its vision each life, keys differing per bot and life (marksmanship, a sniper's range, `hostility = "teams"`) | `C/sv_port.lua:122`, 27a8efbc, 82317824 |
| What decides a war bot's enemy? | The binary's vision, with the threat its orders keep (`ThreatToKeep`) pinned before each look | `docs/nextsoldier-vision-config-plan.md` |
| Who presses its keys? | The binary, each tick, from the standing VInput commands a look sends every 0.2 s; the engine's `PathFollower` walks its path | 143d70b9, c6b172c7 |
| Who runs its look and its tree? | The director's calendar, war-wide, under one budget a tick (`A/sv_bots.lua` `ScheduleLook`/`LookJob`, `A/sv_field.lua` `ScheduleTree`/`TreeJob`) | `docs/aiwar-soldier-entities-plan.md` §4.4.5 (10) |
| Where do the behaviours live? | `entities/soldier/`, "neither body owns them" (2026-12-13). ==Overturned by §7 Q1==: one body owns them | same, §5 |

The 2026-12-13 decision and `tests/aiwar_soldier_folder_test.lua` rested on two bodies; with one,
the plan moves the folder and adapts that test. Nothing else found contradicts the steps.

## 3. Inventory

"Base" is `player_nextsoldier` / `base_nextbot_player` at NextSoldier `indev`, and the binary.

| Concern | Today, and where | What the base already gives | Gap |
|---|---|---|---|
| **The NPC body** | `npc_nextsoldier/` (1057 lines): its war half (`Profile`/`OnProfile`, `CreateEnlistment`/`EndEnlistment` in `behavior/sv_intention.lua`, `sv_port.lua`, `OnDeath`'s report, vision's `Tell`) and its body (`body/`, `locomotion/`, the rest of `vision/`). The war drafts it (`A/sv_enlist.lua` `Draft`, `Reinforce`, `DismissDrafted`, `Consider`; `ns_soldiers_actor`) | n/a | Removed from the war (step 1); its body stays the base of `npc_civilian` and `npc_ctfbot` until §7 Q4 |
| **Actions** | `entities/soldier/` (8 files, 2563 lines), modules `entities.soldier.<file>`, mount `SO/`; read by `C/init.lua`, 18 files of `A/`, `DEV/sv_reload.lua` | `GetRootAction`, `GetInitialAction`, `GetResponder` | Move into `C/actions/` (step 2) |
| **Their `me`** | Wetsands' soldier port: `trait_soldier.lua`'s `Soldier` (30 methods, gadgets) + `C/sv_port.lua`'s `BotSoldier`; the actions call 41 of its methods (~260 calls), the director 18 through `entry.soldier` (~38), `WT/monitors.lua` 6 | The player itself (`Health`, `GetMaxHealth`, `Alive`, `GetPos`); the base's `GetEnemy`, `HasEnemy`, `FollowPath` | Each method a home (step 9), then `me` is the player (step 10) |
| **Behaviour** | No root (`GetRootAction` nil, inherited). `C/init.lua` `CreateEnlistment` makes the port, the tree (`entities.soldier.intention`), calls `engine.EndGroup`, `group_identity.Give` for the legs; `EngineBehaviorFor` does `engine.Insert (me, tree, port)`. Paced by `TreeJob` | `GetRootAction`, `GetResponder`, `BOT.Behavior`, `state.debug` | The base inserts once, at `Initialize` (N3) |
| **Vision, enemy** | `BOT.Vision = false`; `C/sv_port.lua:43-57,119-143` builds it per enlistment; `C/init.lua` `LookAround` pins, looks, `TellSight`; `A/sv_bots.lua` `ForgetFighter` reaches `entry.soldier.vision` | `BOT.Vision` → `self.vision` each life; `GetEnemy`, `HasEnemy`, `CanSeeEntity`; `TellSight`, `OnHurt` | One table a class, no per-life keys (N1); Lua looks on the calendar (R3) |
| **Body: look, keys** | `C/init.lua`: `LookAround`, `ArmFor`, `AimLiftAt`, `FeelAhead`, `SendVInputCommands`, `StartCommand`. `A/vinput_commands.lua` | `DispatchVInputs`, `GetBodyMeasures`, `StartCommand`, `VInputCmd`, `GetLookTarget` | The look's gathering (area attributes, two hull traces, a sniper's head trace) is Lua the binary could do (R1, R2) |
| **Locomotion, paths** | `C/sv_port.lua:189-471`: `RouteSpec`, `RouteSearch`, `PlanRoute` (the director's `plans` scheduler), `Steer`, `Holds`, `MeshGoal`, `PathOutcome`, `FollowedPath`; reads `WS.Feature ("npc")` | The kept move (`FollowPath`, `UpdateMove`, `GetPathSpec`, `BOT.Routes`, `GetDesiredSpeed`, `OnMoveToSuccess`/`Failure`) | A kept move dispatches path, speed and pan only (N4) |
| **The legs** | NextSoldier's `group_identity`/`gib_behaviors` on NextSoldier's port (`player_nextsoldier`'s `CreateSoldierPort`, `me:Legs*`), with `C/sv_walk.lua`, `sv_legs.lua`, `sv_threats.lua` and `C/sv_port.lua`'s walker over it | the same | Stays NextSoldier's port (§8.1); the walker overrides go in step 13 |
| **Factions** | Sight by teams | `GetFactions`, `GetDisposition`, `DefaultRelationship` | Set `DefaultRelationship = D_HT` (step 4) |
| **Battery** | None; the port's `URGENCY` says never exhausted | A battery a life, off until enabled | None |
| **Debug subject** | `player_nextsoldier`'s `DebugSubject`, offered by `A/sv_bots.lua`'s `NextBot2DebugBots` | `nextbot2.debug.subjects`' own | Its `Vision ()` answers nil (N2) |
| **Enlistment, kit, life** | `C/init.lua` `CreateEnlistment`, `EndEnlistment`, `EquipKit`, `OnSpawn`, `OnHurt`, `OnDied` | `Enlisted`, `Discharged`, `Enlistment`, `EquipKit`, `Reset`, `OnHurt` | None |

## 4. Target shape

```text
entities/nextbots/player_beachbot/
  init.lua        the class: Base, its profile, its life, its enlistment, its kit, its calls to the director
  vision.lua      BOT.Vision, this life's sight, the sight methods the base lacks
  body.lua        what a look sends, gestures, poses, gadgets
  behavior.lua    GetRootAction, GetResponder, GetActor: the war's tree and its legs
  locomotion.lua  GetPathSpec, GetDesiredSpeed, the off-mesh goal, spots, seats
  sv_walk.lua, sv_legs.lua, sv_threats.lua   the legs' port's war parts, as now
  actions/        doctrine, situation, travel, objective, retreat, carnage, sniper, intention
                  (modules entities.nextbots.player_beachbot.actions.<file>)
```

Each file of the class is `include`d by a line of `init.lua` and fills `BOT`. `actions/` holds
modules, loaded by `WS.require` as `entities/soldier/` is today; no loader scans it.

**Gone by the end:** `npc_nextsoldier`'s war half; `ns_soldiers_actor`; `entities/soldier/`;
`gamemode/includes/trait_soldier.lua`; `C/sv_port.lua`; `A/vinput_commands.lua`; the
`NextBot2DebugBots` hook; the calendar's `looks` job (R3); the director's `plans` scheduler.

**The actions' `me` is the player.** An action asks the player what the player knows
(`me:Health ()`, `me:GetPos ()`), the base by its names, and the class by
`nextbot2.player.InputController (me):Method (me, ...)`, as *player_troublebot*'s do. Positions stay
`math.geometry` points: it reads a `Vector`'s `x, y, z` as a point's, and the class converts at its
own seam.

**Stays the director's, and why:** the roster and orders; the calendar pacing trees (one budget
across the war); `MeasureReadyDistance`; gunfire heard (`HearShot`). `features.aiwar.arms`,
`sniper` and `marksmanship` stay where they are while the director reads them too.

## 5. What has no base support yet

Lua in NextBot2 or NextSoldier (`NS/`), each its own step before the Wetsands step that needs it:

- **N1. This life's sight.** `base_nextbot_player` asks the class for the keys its vision is set up
  with each life (default: `self.Vision`); `Reset` sets the vision up again when they differ.
- **N2. A bot player's vision in the debug layer.** `nextbot2.debug.subjects`' subject for a bot
  player answers `Vision ()` with its input controller's `vision`.
- **N3. A life's intention.** `Reset` begins the behaviour again, as TF2's `INextBot::Reset` resets
  its `IIntention`: it ends the main tree and the responder's, then inserts `GetRootAction (me)` and
  `GetResponder (me)` where each answers one, each tree's actions handed `GetActor (me, root)` (the
  player by default; `player_nextsoldier` answers its port for its legs). A class calls the same
  method when what its hooks answer changes (enlisted, discharged). Every bot player class gets a
  fresh root each life.
- **N4. A kept move's commands.** Before `UpdateMove` dispatches, the class is handed the commands
  and returns them with its own added (aim, fire, weapon, crouch, hop); a class may dispatch again
  between (its look) along the kept move's path without the move losing track of it.

Rust in the binary (`NS/native/`), `unsafe` given (§7 Q3), each a binary rebuilt for win64
(`check_lua.sh`) and linux64 (`.workbench/bin/native_linux.py`), ==loaded only on a server restart:
ask before restarting the shared dev server==:

- **R1. The VInputs read their own ground and way:** the area's crouch and jump attributes, what is
  ahead at knee and head height along the heading, a door ahead. Retires `FeelAhead`, `crouchArea`,
  `jumpArea`, `heading` from the look. Needs step 0's one command type and step 6's `body.lua`.
- **R2. A sniper's aim at the head**, configured (`aimAt`), traced by the binary while the line is
  clear. Retires `AimLiftAt`. Needs steps 4 and 6.
- **R3. The vision looks on its own cadence** under a war-wide budget a tick, and queues its sight
  events to the bot's intention. Retires the calendar's `looks` job; the look left in Lua is arming
  and orders. Needs N1 (the per-life keys it looks by), step 10 (sight events reach a tree whose
  `me` is the player) and N3 (the base owns the tree the events go to).

## 6. Steps

Every step: format with `.workbench/bin/check/lua_format.py`, run the named groups, then the live
check. **Live check (all steps):** dev server on a CTF or payload map held with `mp_timelimit 0;
mp_winlimit 0; mp_maxrounds 0`, the quota at 8v8, `mp_aiwar_start`; load with
`dev.reload ({ files = { ... } })` (a step that renames modules or rebuilds the binary says what it
does instead); then, as data: no new `lua_errors` since the load;
`python3 .workbench/experiments/ingame/ingame_one.py aiwar_bots` passes; a `lua_run` over
`nextbot2.player.NextBots ()` returns, for every bot alive 30 s, a stack that names
`BeachBotMonitor`, a position more than 300 units from its spawn, and for at least one bot a team
an enemy (`GetEnemy`) and a shot fired. **The bench** (steps 7, 8, 10 to 13): the saved-fight bench
(`.workbench/experiments/aiwar-bench/`), the war's ms/s inside the run-to-run range
`docs/indev-review.md` records (bots 181 to 261).

### Step 0. NextSoldier pinned at its `indev` head

14 commits past ac3093c. What Wetsands and the superproject follow:

- **Class names.** `nextsoldier_bot` → `player_nextsoldier`, `nextbot_walker` → `player_walker`:
  `C/init.lua:68` (`BOT.Base`), the four `include ("nextbots/nextsoldier_bot/...")` lines
  (`C/sv_port.lua:103`, `sv_walk.lua:10`, `sv_legs.lua:17`, `sv_threats.lua:6`), their comments and
  `gamemode/includes/trait_soldier.lua:11`.
- **The user command.** `nextbot2.player.usercmd` is the global `VInputCmd`
  (`lua/nextbot2/player/vinputcmd.lua`); `SetUserCmd`, `ComposeUserCmd`, `OnUserCmd` are
  `SetVInputCmd`, `ComposeVInputCmd`, `OnVInputCmd`. Wetsands' code uses none; the tests do.
- **Tests adapted** (names and paths only): `tests/nextsoldier_player_usercmd_test.lua` (renamed
  for `vinputcmd`, with its line in `tests/suites.lua`), `nextsoldier_player_test.lua`,
  `nextsoldier_player_commands_test.lua`, `nextbot2_player_nextbot_walker_test.lua`,
  `nextbot2_player_move_test.lua`, `nextbot2_player_folders_test.lua`,
  `nextbot2_body_contract_test.lua:614`, `nextsoldier_bot_player_test.lua`,
  `dev_reload_nextbot_test.lua`, `aiwar_bot_class_test.lua:195`, `aiwar_npc_soldier_test.lua:306`,
  `foundation_layers_test.lua:212-222`.
- **The binary.** `native/src/nb_player/vinputs.rs` and `vinputs_bind.rs` changed (one command
  type, mouse counts, `engine.VInputCmd`): additive, the commands `SendVInputCommands` sends are
  unchanged. `gmsv_nextbot2` is rebuilt (`check_lua.sh` for win64, `.workbench/bin/native_linux.py`
  for linux64). ==A new binary loads only on a server restart: ask before restarting the shared
  dev server.==
- **Docs.** `CLAUDE.md`'s generated index (`.workbench/bin/check/nextsoldier_index.py`), and its
  two stale names (`nextbot_walker/`, `ws_bot_soldier/`).

Deleted: nothing. Check: `check_lua.sh nextsoldier war tooling`; `nextsoldier_index.py --check`;
the live check. Risk: low; the binary and the Lua must move together, so the restart is the step.

Accepted when: the groups pass in both passes; no file outside `docs/` and
`.workbench/experiments/` names `nextsoldier_bot`, `nextbot_walker` or `player.usercmd`; the live
check passes on the new binary.

### Step 1. The war fields only bot players

The NPC leaves the war; its body stays, war-free, under `npc_civilian` and `npc_ctfbot` (§7 Q4).

- **The choice of actor:** `A/sv_bot_quota.lua`'s `ns_soldiers_actor` convar, its callback and
  `Controller:Actors`; `WT/bot_quota.lua`'s `NPC`, `BOT`, `Actors`; `cfg/sandcastle_defaults.cfg:128`.
- **The draft:** in `A/sv_enlist.lua`, `Enlist`'s and `Enlistment`'s NPC branches,
  `DischargeSoldier`'s `not ent:IsPlayer ()` lines, `Draft`, `Reinforce`, `WaveLength`,
  `DismissDrafted`, `Consider` and its two callers (`sv_enlist.lua:473`, keeping `NoteMonster`;
  `A/sv_war.lua:276`), and `A/sv_field.lua:381`'s `Reinforce` call; what only these read in
  `A/model.lua` (`SOLDIER_CLASS`, `War:Draft`, `DraftedCount`, `Reinforcements`), in
  `A/sv_relations.lua` (an NPC's `RelateToFactions`, `PassTeammates`), the NPC-only kits
  (`WarKit`), and `A/profiles.lua` with its reads in `cl_kill_feed.lua` and `sh_aiwar.lua`
  (`WS.SoldierKind` keeps answering a player's class). `A/sv_obstacles.lua`'s `SoldierPathSpec`
  stays: `A/sv_probe.lua` gives it to `npc_pathfollower`.
- **`npc_nextsoldier`'s war half:** `sv_port.lua`; `behavior/sv_intention.lua`'s bridge to the
  directed intention and its `CreateEnlistment`/`EndEnlistment` (what `npc_civilian` and
  `npc_ctfbot` reach of it unenlisted is the base's already); `vision/sv_vision.lua`'s `Tell`s;
  `init.lua`'s `Profile`, `OnProfile`, the trait's `CreateEntity` line and `OnDeath`'s report to the
  director; `shared.lua`'s profile precache. Its folder then reads nothing of `features.aiwar`,
  `war_director`, `entities.soldier` or `trait_soldier`; `body/sv_body.lua`'s `ArmFor`/`WarKit`
  lose their `features.aiwar.arms` reads or go if only the war called them.
- **The trait:** `trait_soldier.lua`'s `Trait.CreateEntity`, its `Entry` and the NPC-only parts
  (`HOP_MAXS`'s box); its port half stays until step 10.
- **Clients:** the `npc_nextsoldier` scans in `cl_conditions.lua:38`, `cl_medic_effects.lua:33`.
- **Tools:** `DEV/probes/aiwar_route_parity.lua` (NPC against bot routes) and its index line; the
  NPC mentions in `DEV/sv_reload.lua`; the `ns_soldiers_actor` convar and the `npc` leg in
  `.workbench/experiments/aiwar-bench/aiwar_ab_bench.py` (+ `test_aiwar_ab_bench.py`'s case),
  `follower-gaps/run.py`, `long-ticks/compare.py`, `long-ticks/run.py`, `ns-bench/ns_bench_run.py`,
  `stranding-ab/stranding_ab.py`.
- **Docs:** `CLAUDE.md`'s rows naming the NPC's `CreateEnlistment` and "both its bodies".

Tests deleted (they test only removed code): `tests/aiwar_npc_soldier_test.lua`,
`aiwar_soldier_contract_test.lua`, `dev_route_parity_test.lua`, the case "the actors parse from
ns_soldiers_actor's words" in `wartactics_bot_quota_test.lua`; their lines in `tests/suites.lua`.
Tests adapted: `aiwar_soldier_trait_test.lua` (no `CreateEntity`), `aiwar_director_test.lua`,
`aiwar_controller_test.lua`, `aiwar_soldier_folder_test.lua`, `ws_soldier_profiles_test.lua`,
`nbdebug_contract_test.lua`, `addons_nextsoldier_test.lua`, `client_shipping_test.lua`.
`aiwar_soldier_lag_compensation_test.lua` and `aiwar_soldier_noise_test.lua` stay (the body stays).

Check: `check_lua.sh war features ws addons tooling`. Live: the live check, then
`DEV/probes/ctfbot_check.lua` passes, and on a map with `cs_logic_hostage` a `lua_run` returns each
`npc_civilian` within 200 units of the player it was told to follow (`SetLeader`) after 10 s.
Risk: medium: the war's spawning loses half its paths; a missed NPC branch fails only when reached.

Accepted when: `git -C addons/sandcastle grep -nE 'ns_soldiers_actor|SOLDIER_CLASS|:Draft \(|Reinforce \('`
finds nothing; `npc_nextsoldier/` names no `war_director`, `features.aiwar`, `entities.soldier`,
`trait_soldier`; `A/` branches on `IsPlayer ()` for no soldier; the live checks pass.

### Step 2. The actions move into the class

- `git mv entities/soldier/*.lua C/actions/`; module names `entities.nextbots.player_beachbot.actions.<file>`
  (`WS.require` maps them to paths as it does today) in each file's own `require`s and every reader:
  `C/init.lua`, `A/health.lua`, `inspect.lua`, `model.lua`, `sniper.lua`, `sv.lua`, `sv_commands.lua`,
  `sv_enlist.lua`, `sv_missions.lua`, `sv_obstacles.lua`, `sv_report.lua`, the eight
  `A/scenario/*.lua`, the comment in `gamemode/shared_loader.lua:48`.
- `gamemode/sh_mounts.lua`: `SO` → `BB`, `E/nextbots/player_beachbot/`.
- `DEV/sv_reload.lua`: `SOLDIER_FILE` and `SOLDIER_MODULES` follow the folder, and a file under a
  class's `actions/` is classed `soldier` before `NEXTBOT_DIRS` claims it; `dev.reload` of any file of
  it reloads every module of the folder this map has loaded.
- `CLAUDE.md`'s `entities/soldier/` row becomes `C/actions/`'s.

Tests adapted (names and paths): `aiwar_soldier_folder_test.lua` (one body names the actions:
the class), `dev_reload_soldier_test.lua`, `ws_mounts_test.lua`, `client_shipping_test.lua`, and
the tests requiring the modules: `aiwar_bot_class`, `aiwar_carnage`, `aiwar_controller`,
`aiwar_director`, `aiwar_explore_job`, `aiwar_koth`, `aiwar_points`, `aiwar_sniper`,
`aiwar_soldier_behaviors`, `features_aiwar_inspect`, `features_aiwar_scenario`,
`nextsoldier_responserules`, `wartactics_monitors`, `wartactics_tuning`, `ws_nextsoldier_reads`,
`fake_points.lua`. Check: `check_lua.sh war features ws tooling`. Live: loaded by the MCP's
`change_map` with `after="mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0"`, not `dev.reload`: the
modules' names change, and a reload would leave the old names' tables loaded beside the new.
Risk: low; a missed reader fails at load.

Accepted when: no file outside `docs/` names `entities.soldier` or `entities/soldier`;
`action_registry.Check ()` returns clean live; `dev.reload ({ files = { "<C>/actions/objective.lua" } })`
answers kind `soldier` and reloads every loaded module of the folder.

### Step 3. NextSoldier: N1 and N2

Files: `NS/lua/nextbots/base_nextbot_player.lua` (`Reset` and the hook),
`NS/lua/nextbot2/debug/subjects.lua`, their reference pages; then the pin. Tests touched:
`tests/nextsoldier_bot_player_test.lua`'s case "it opts into a vision" and
`tests/nextbot2_debug_subjects_test.lua`'s bot player case, each changed to hold the new answer.
Check: `check_lua.sh nextsoldier`. Risk: low.

Accepted when: a class answering different keys in two lives is given a vision set up by each
(the adapted case); `player_walker`, which declares no sight, still has none.

### Step 4. Vision: `vision.lua`

- `C/vision.lua`: `BOT.Vision` (range 4000, 90 degrees, notice 256, memory 5, `cullByPVS`,
  `hostility = "teams"`); the N1 hook answering this life's keys from `MarksmanshipFor` and
  `SightFor` (difficulty, the name's personality) and a sniper's range; `BOT:Look (me)` (pin
  `ThreatToKeep`, `vision:Look ()`, `TellSight`); `BOT:ForgetEntity (me, ent)`;
  `BOT.NextBotDefaults = { DefaultRelationship = D_HT }`.
- `C/sv_port.lua`: `New` takes the class's `self.vision`; `Enemy` is `GetEnemy`. Deleted:
  `SIGHT_RANGE`, `BASE_SIGHT`, `SniperSight`, the `Vision.Vision` call, `BotSoldier.VISION`.
  `C/init.lua`: `BOT.Vision = false` deleted; `LookAround` calls `self:Look (me)`.
- `A/sv_bots.lua`: `ForgetFighter` calls `InputController (ply):ForgetEntity (ply, ent)`.

Tests adapted: `aiwar_bot_class_test.lua`, `aiwar_bot_threats_test.lua`, `aiwar_bot_legs_test.lua`,
`nbdebug_contract_test.lua`. Check: `check_lua.sh war features`. Risk: medium: `Reset` runs in
`OnSpawn`, *before* the war enlists the bot and decides it snipes: the hook is asked again as it is
enlisted, or a sniper's first life sees 4000. First file added to `C/`: check it reloads with the
class.

Accepted when: no `nextbot2.vision.Vision` call is left in `C/`; live,
`InputController (ply).vision` is the port's `vision` for every bot, a sniper's range reads 6000
in its first life, and a `tf_bot_difficulty` change reaches a bot's reaction at its next life.

### Step 5. The debug subject is the base's

Deleted: the `NextBot2DebugBots` hook in `A/sv_bots.lua`; the class no longer offers
`DebugSubject`. Tests adapted: `nbdebug_contract_test.lua`, `aiwar_bot_class_test.lua`. Check:
`check_lua.sh war features`. Risk: low.

Accepted when: live, `nb2_debug` on a war bot shows its stack, its vision's cone and sightings
and its path with the hook gone.

### Step 6. Body: `body.lua`

A move, no behaviour changed. `LookAround`'s gathering, `ArmFor`, `AimLiftAt`, `FeelAhead`,
`SendVInputCommands` go from `C/init.lua` to `C/body.lua`; `A/vinput_commands.lua`'s `Of` and
`Heading` become its local functions. `StartCommand` becomes a call through to the base's with the
director's pause. Deleted: `A/vinput_commands.lua`, its `WarModels` line.
Tests adapted: `tests/aiwar_vinput_commands_test.lua` (asks the class what it dispatches, over the
fake engine `aiwar_bot_class_test.lua` has), `tests/suites.lua`. Check: `check_lua.sh war`.
Risk: low.

Accepted when: `C/init.lua` holds only the class, its life, its enlistment and its kit; no
`features.aiwar.vinput_commands` is required anywhere; the commands a look dispatches are the same
table as before (the adapted test).

### Step 7. R1: the VInputs read their ground and way

- `NS/native/src/nb_player/vinputs.rs`, `vinputs_bind.rs`, and an `unsafe` module of its own for
  what it reads of the engine (the bot's nav area and its attributes, a hull trace): each tick the
  dispatch sets crouch over a crouch area or under a low ceiling ahead, a hop at a jump area or a
  knee-high obstacle ahead, and use at a door ahead; how far ahead and the hull are configured once
  (`SetBodyMeasures`), never sent each look.
- `C/body.lua`: `FeelAhead` and the look's `crouchArea`, `jumpArea`, `heading` deleted.

Tests adapted: `aiwar_vinput_commands_test.lua` (the commands no longer carry them). Check:
`check_lua.sh nextsoldier war`; `cargo clippy -- -D warnings` in `NS/native`. Live: on the restarted
server, the live check; a `lua_run` over ten minutes counts bots crouched in crouch areas (`navmesh.GetNavArea`
attribute `NAV_MESH_CROUCH`) and finds none standing there; the bench. Risk: medium: the first
engine reads of this kind in `nb_player`; a wrong offset crashes the server.

Accepted when: `C/` names no `FeelAhead`, `crouchArea`, `jumpArea`; every `unsafe` block has a
`// SAFETY:` comment; stuck recoveries over ten minutes at 8v8 no more than step 6's (the stranded
watch's count, read before and after); the bench in range.

### Step 8. R2: a sniper aims at the head

- `NS/native/`: the look's aim takes `aimAt` (`"center"` or `"head"`), configured; with `"head"`
  the binary traces from the eye to the target's head and aims there while it is clear, else at
  the centre.
- `C/body.lua`: `AimLiftAt` deleted; a sniper's `aimAt` set as it is enlisted a sniper.

Tests adapted: `aiwar_vinput_commands_test.lua`. Check: as step 7. Live: a `lua_run` reading a
sniper's `GetLookTarget` against its enemy's `EyePos` with the line clear; the bench. Risk: low.

Accepted when: `C/` names no `AimLiftAt`; live, a sniper with a clear line looks within 8 units of
its enemy's head, and one without at its centre.

### Step 9. The port's methods find their homes

Each method of Wetsands' port that an action, the director or `WT/monitors.lua` calls moves to
where it belongs, and the port's own becomes one line onto it, ==for this step only== (deleted in
step 10, which needs every home to exist):

| Port method | Its home |
|---|---|
| `Now`, `Health`, `MaxHealth`, `IsAlive`, `Position`, `RangeTo` | the player: `CurTime ()`, `Health`, `GetMaxHealth`, `Alive`, `GetPos`, `GetPos ():Distance` |
| `Enemy`, `HasEnemy`, `EnemyPosition`, `EnemyHealth` | the base where it has the name (`GetEnemy`, `HasEnemy`); else `C/vision.lua` |
| `MoveTo`, `Release`, `Hold`, `Repath`, `Detour`, `CanWalkTo`, `PassBlocker`, `DoorToOpen`, `BlockerKind`, `FollowCart`, `Unfollow`, `CoverSpot`, `PatrolSpot`, `WanderSpot`, `Sit`, `Stand`, `IsSeated` | `C/locomotion.lua` (new): over today's planner until step 13 |
| `Pose`, `Unpose`, `Gesture`, `Announce`, `Scope`, `LookAt`, `Watch`, `Hop`, `UseGadget` (and the trait's gadgets), `IsBurning`, `IsDisarmed`, `HurtSince` | `C/body.lua` |
| `Heal`, `FindHealthKits`, `CallMedic`, `CallingMedic`, `Mark`, the director's `Pin`, `Unpin`, `Sweep`, `HoldStill`, `RemoveScript`, `RunState`, `Move`, `Bot` | `C/init.lua`, or deleted where only the NPC used it |

Each is `BOT:Name (me, ...)`, named by the glua-style skill's two-word and verb rules. The
director's `entry.soldier:X (...)` calls (`A/sv_enlist.lua`, `sv_field.lua`, `sv_bots.lua`,
`sv_relations.lua` and the rest of §3's 18) become `InputController (ent):X (ent, ...)`.
`WT/monitors.lua`'s `HOST` gains `Now`, `BlockerKind`, `DoorToOpen`, `IsDisarmed` (wartactics reads
no class), Wetsands' `HOST` answers them, and `HealthShare` reads `me:Health ()`,
`me:GetMaxHealth ()`.

Tests adapted: `aiwar_bot_class_test.lua`, `aiwar_bot_legs_test.lua`, `aiwar_director_test.lua`,
`aiwar_controller_test.lua`, `wartactics_monitors_test.lua`, `nextsoldier_host_wetsands_test.lua`.
Check: `check_lua.sh war features`. Risk: medium: many small moves; the forwarding lines keep the
actions unchanged, so the live check catches what moved wrong.

Accepted when: no `A/` file reads `entry.soldier`; each port method of the table is one line;
`WT/monitors.lua` calls no `me:` method but the player's; the live check passes.

### Step 10. The actions take the player; the port is retired

- `C/init.lua`: the war's tree is inserted with the player as its actor
  (`engine.Insert (me, tree, me)`); the legs keep NextSoldier's port (`CreateSoldierPort`).
- `C/actions/*.lua`: every `me:X (...)` of the port becomes the player's call or the class's
  through `InputController (me)`, per step 9's table.
- Deleted: `gamemode/includes/trait_soldier.lua`; `C/sv_port.lua`'s `BotSoldier` but for the
  overrides NextSoldier's legs' port needs (its walker: `Steer`, `PlanRoute` and their parts, until
  step 13); every forwarding line of step 9.
- `tests/fake_soldier.lua` becomes `tests/fake_beachbot.lua`: a fake player with a fake input
  controller answering the homes, which the tests on it use as before.

Tests deleted: `aiwar_soldier_trait_test.lua`. Tests adapted: the files on the fake
(`aiwar_arena`, `aiwar_carnage`, `aiwar_explore_job`, `aiwar_freeform`, `aiwar_koth`,
`aiwar_points`, `aiwar_sniper`, `aiwar_soldier_behaviors`, `wartactics_monitors`, `fake_points.lua`),
`dev_reload_trait_test.lua` (its fixture becomes Sandcastle's `trait_teamplay`),
`nextsoldier_host_wetsands_test.lua`, `aiwar_bot_class_test.lua`, `tests/suites.lua`.
Check: `check_lua.sh war features nextsoldier tooling`. Live: the live check; the bench; ten
minutes of a payload round in which a bot calls a medic, throws a gadget and sits a cart.
Risk: high, and the largest diff: about 260 call sites in one step, since every action of a tree
shares one `me`.

Accepted when: `git grep -n trait_soldier` finds nothing outside `docs/`; no `C/actions/` file calls
a port method; `Port.Check` of NextSoldier's port passes on every enlisted bot's legs' actor; the
live checks and the bench pass.

### Step 11. Behaviour: N3, then `behavior.lua`

- NextSoldier first: N3, in `base_nextbot_player.lua`, `player_nextsoldier`'s `GetRootAction`
  left answering none and its `GetActor` answering its port for the legs. Tests adapted:
  `nextsoldier_player_test.lua` (the root is inserted each life), `nextsoldier_bot_player_test.lua`,
  `nextbot2_player_nextbot_walker_test.lua`.
- `C/behavior.lua`: `GetRootAction (me)` (enlisted: `Intention.InitialAction`, the
  `BeachBotMonitor`; else none), `GetResponder (me)` (enlisted: its legs, `LegsAtEase` given its
  squad identity). `CreateEnlistment` keeps the entry (`Enlisted`) and begins the intention through
  the base; `EndEnlistment` lets it go the same way. `entry.intention` keeps answering `Query`,
  `Event`, `Update`, `Stack`, `Watch`, `Destroy` for the director. The tree stays paced by `TreeJob`.

Deleted: the class's `engine.Insert`, `engine.EndGroup`, `group_identity.Give` calls, the
`EngineBehaviorFor` call. Tests adapted: `aiwar_bot_class_test.lua`, `aiwar_director_test.lua`,
`aiwar_soldier_folder_test.lua`. Check: `check_lua.sh nextsoldier war`; the live check; the bench.
Risk: medium-high: it changes the base for every bot player class, and a tree inserted at the
wrong moment of a spawn is a bot that stands still (`Reset` runs in `PlayerSpawn`, a tick before
the war enlists).

Accepted when: `C/` calls neither `engine.Insert`, `engine.End`, `engine.InsertGroup` nor
`engine.EndGroup`; live, each bot's stack is `BeachBotMonitor > BBotStrategyMonitor > ...` within a
second of each spawn over ten minutes of respawns, its legs' stack beside it; `engine.Stack` is
empty between its death and its next life; the bench in range.

### Step 12. R3: the vision looks on its own

- `NS/native/` (`nb_vision`, and the binding's `unsafe` module): a bot player's vision updates at
  its configured interval under a budget a tick shared by every vision, and queues `OnSight`,
  `OnLostSight`, `OnNewEnemy` to the bot's intention; the threat to keep is set when orders change
  (`KeepThreat`), not pinned before each look.
- `C/vision.lua`: `Look` deleted; the class sets the threat to keep from its orders. `C/body.lua`:
  the look is arming and the commands it sends. `A/sv_bots.lua`: the calendar's `looks` job
  (`ScheduleLook`, `LookJob`'s sight half) deleted.

Tests adapted: `aiwar_bot_class_test.lua`, `aiwar_bot_threats_test.lua`,
`nextsoldier_vision_pacing_test.lua`. Check: `check_lua.sh nextsoldier war`; clippy. Live: the live
check on the restarted server; the bench; the time from an enemy entering a bot's cone to its first
shot (a `lua_run` over `game_events`) inside step 11's range. Risk: medium-high: events queued
from the binary reach Lua trees, which a reload or a death in between must not find stale.

Accepted when: no `vision:Look` call in Lua; no `looks` system in `calendar:Report ()`; the war's
ms/s no higher than step 11's on the bench; reaction times inside step 11's range.

### Step 13. Locomotion: N4, then `locomotion.lua`

==Riskiest step.== It replaces route planning tuned live over the last week (the settle after a
teleport, the patience on a starved search, goals off the mesh, routes kept until a blocker
changes) with the base's kept move.

- An experiment first, `.workbench/experiments/beachbot-kept-move/`: **does a war bot on the
  base's kept move reach its goals as often, and stall as seldom, as on its own `PlanRoute`, at
  8v8 on ctf_2fort and pl_upward?** The step goes on only if it does; else what it lacks is added
  to N4 and the step waits.
- NextSoldier: N4.
- `C/locomotion.lua`: `GetPathSpec (me, route)` (what `RouteSpec` answers today; the one place of
  the class that reads `WS.Feature ("npc")`), `GetDesiredSpeed (me)` (its gait), the off-mesh goal
  (`MeshGoal`); `MoveTo` is the base's `FollowPath` with the class's straight walk at a near, clear
  goal and its spread when idle; a move's failure reaches its legs as `OnMoveToFailure`.

Deleted: `C/sv_port.lua` whole (`PlanRoute`, `RouteSearch`, `RoutePath`, `Holds`, `PathOutcome`,
`FollowedPath`, `Steer`, `Pin`'s bookkeeping, the replan and patience timers); the legs' port is
`player_nextsoldier`'s unchanged; the director's `plans` scheduler (`A/sv.lua:139`,
`A/sv_bots.lua`'s `PLAN_SECONDS` and `plans:Run`, `plans` in `war_director.FIELDS`). Tests adapted:
`aiwar_bot_class_test.lua`, `aiwar_bot_legs_test.lua`, `aiwar_controller_test.lua`,
`aiwar_director_test.lua`. Check: `check_lua.sh nextsoldier war`; the live check on two maps; the
bench; `ns_hazards_print` shows no area newly forcing respawns. Risk: high.

Accepted when: the experiment's answer is recorded in its README; `C/` holds no `sv_port.lua`, path
search, plan or route timer of its own; live at 8v8, over ten minutes a map, deaths by the stranded
watch and stuck recoveries are no more than the experiment's baseline, and a bot fires while it walks.

### After these

Not in this plan: `npc_nextsoldier`'s remainder, as §7 Q4 is answered; NextSoldier's
`nextsoldier.behavior.METHODS` losing the war's names (`Sit`, `Stand`, `IsSeated`, `FollowCart`,
`IsDisarmed`, `UseGadget`, `Heal`, `CallMedic`, `Announce`), which only its legs' port need now
answer; `gamemode/sv_next_soldiers.lua` (`ns_soldier_add`'s bots); `features/npc/bot_steering.lua`;
the retirement of `features/npc/sv_blockers.lua` and `sv_routes.lua`.

## 7. The operator's answers (2026-12-18)

- **Q1. Is `npc_nextsoldier` still a body the war fields? No: drop the NPC body.** The war fields
  only `player_beachbot`; the actions move into `C/` and the soldier port is retired. (Steps 1, 2,
  9, 10.)
- **Q2. "Components": the engine's own, configured by the class.** Not Lua component tables
  (`GetComponentClass`), which answer the engine call by call.
- **Q3. `unsafe` in R1 to R3: given, and before step 6** (the locomotion step, now step 13).

Open product questions:

- **Q4. What becomes of the NPC body once the war leaves it?** `npc_civilian` (the hostages' body)
  and `npc_ctfbot` (MvM's bomb carrier, spawned only by two dev probes) stand on it. (a) Keep it,
  war-free, as their base under its name; (b) fold what `npc_civilian` uses into it and retire
  `npc_ctfbot` with its probes; (c) rename it as a base (`base_` prefix). Recommended: (a) for this
  plan, which steps 1 to 13 do not depend on; (b) if the bomb carrier is to be a bot player.

## 8. Judgment calls (technical, made here; revisit if wrong)

1. "The soldier port is retired" is read as Wetsands' port: the war tree's `me`, `trait_soldier.lua`
   and `C/sv_port.lua`. NextSoldier's `nextsoldier.behavior.PORT` stays the actor of NextSoldier's
   own legs (`player_nextsoldier`'s `CreateSoldierPort`); retiring it would rewrite NextLegs and
   the squad behaviours in NextSoldier, which the operator did not ask.
2. The NPC leaves first (step 1), right after the pin: every later step otherwise keeps a second
   body in step (the trait's half, `aiwar_npc_soldier_test.lua`, an NPC live check), the folder
   cannot move while the NPC names `intention`, and the port cannot go while the NPC uses it. It
   waits on step 0 alone, which edits `trait_soldier.lua` and the same tests.
3. Player-spawned soldier NPCs no longer join the war (`Consider` goes): the war fields only the
   bot player (Q1).
4. The whole folder moves, `doctrine` and `situation` included, to `C/actions/`: the actions read
   them at each use and `dev.reload` reloads the folder as one. The scenarios keep reading
   `doctrine` by its new name. A subfolder keeps the class's included parts and its modules apart
   for `DEV/sv_reload.lua`. The mount becomes `BB`.
5. The port goes in two steps (9, 10), the first leaving a one-line forward per method for one
   step only, so each ships with the war playing; step 10 cannot be cut smaller, since a tree's
   actions share one `me`.
6. The port retires before N3 (step 11), so N3's actor hook has only the legs to answer for.
7. R1 and R2 come right after the body step, which gathers what they retire; R3 after N3, whose
   tree its events go to.
8. N3 puts the per-life reset in the base, for every class, as TF2 does.
9. The calendar keeps pacing trees; looks leave it in R3 (the draft kept both).
10. Step 13 is gated on an experiment, not on the tests: its tests run over fakes.
11. With no new tests, N1 to N4 and R1 to R3 are held by adapted cases and the live checks only.

## 9. What could break

- **The hostages and the bomb carrier.** Step 1 strips the war from their base; a body method that
  read the war fails only when a hostage map or the probe runs: step 1's live check runs both.
- **Renamed modules.** Step 2 renames every action module; a reader missed fails at load, and a
  live `dev.reload` would keep the old names' tables: the step changes map instead.
- **Spawn order.** `Reset` runs in `PlayerSpawn` before the loadout and a tick before enlistment.
  Steps 4 and 11 depend on what is known then (sniper or not, enlisted or not).
- **Two actors on one bot.** After step 10 the war's tree has the player and the legs NextSoldier's
  port; a legs action reaching for a war method finds none until §6's follow-up trims `METHODS`.
- **Points and vectors.** Actions that compared `Position ()` tables by key, or stored them, get
  `Vector`s from `GetPos` (step 10); the fake must answer the same.
- **The binary.** R1 to R3 read engine memory under `unsafe`: a wrong layout crashes srcds, and each
  needs a restart of the shared server (ask).
- **The shared dispatch.** A kept move and a look's commands share one dispatch (step 13): a move
  that settles stops the dispatch, so a bot may hold fire until its next look, up to 0.2 s.
