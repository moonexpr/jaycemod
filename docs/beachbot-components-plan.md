# `player_beachbot` owns its behaviours, vision and components: plan

Status: draft 2026-12-18, cut short when its author was paused; for the operator's review. Nothing here is built.

> "player_beachbot is missing behaviors, vision, and other components though. these are worth
> migrating over" (the operator, 2026-12-18)

Paths are under `addons/sandcastle/gamemodes/wetsands/` unless they start with `tests/`, `docs/`,
`addons/` or `.workbench/`. `C/` is `entities/nextbots/player_beachbot/`, `A/` is
`gamemode/features/aiwar/`, `NS/` is `addons/nextsoldier/`. The action names are those of the
rename under way (`BeachBotMonitor`, `BBotStrategyMonitor`, `BeachBotChase`...; `Travel` and
`Objective` unchanged).

## 1. Intent

**What:** *player_beachbot*'s class folder reads as NextBot2's convention does
(`NS/examples/nextbot2_troublebot/lua/nextbots/player_troublebot/`: `init.lua` + `vision.lua`):
the class declares its sight, names its tree, prices its paths and makes its keys through
`base_nextbot_player`'s hooks, under the base's names. What the base or the binary already does is
deleted from Wetsands; what the war's feature does *to* a bot from outside moves into the class.

**Why:** the programme's two rules: code leaves the feature controllers, and Lua configures while
Rust decides.

**Constraints:** rules live in the class's folder, no side "rules" modules and no thin wrappers
over the feature; the base's names (`GetEnemy`, `GetPathSpec`, `FollowPath`), never a second name;
no new behaviour fields on the bodies; ==no new tests== (existing ones adapted); no milestone
labels in code; Rust `unsafe` only with the operator's leave; each step ships to `indev` with the
war playing at 8v8.

**Reading taken of "components"** (conservative, §7 Q2): the class owns the *configuration* of the
engine's own locomotion, body and vision. It does not override them with Lua component tables
(`GetComponentClass`), which the engine would call into at tick rate.

## 2. History that binds the plan

| Question | Answer | Source |
|---|---|---|
| Why is `BOT.Vision` false on the war's bot? | Its vision *is* the binary's (`nextbot2.vision`) since 315ef868, but the port makes it itself each life, because its keys differ per bot and per life: marksmanship from `tf_bot_difficulty` shifted by the name's personality, a sniper's range, `hostility = "teams"` (82317824). The base makes one vision a bot from the class's one table, so the class opted out | `C/sv_port.lua:122`, `C/init.lua:69`, 27a8efbc |
| What decides a war bot's enemy? | The binary: the vision ranks what it recognises, with the threat its orders keep (`ThreatToKeep`) pinned before each look. Lua only pins and reads | `docs/nextsoldier-vision-config-plan.md`, `C/init.lua:206` |
| Who presses a war bot's keys? | The binary, each tick, from the standing VInput commands a look sends every 0.2 s (143d70b9, c6b172c7); the engine's `PathFollower` walks its path (indev-review 2026-12-15) | `C/init.lua:290` |
| Who runs its look and its tree? | The director's calendar, war-wide, under one budget a tick (`A/sv_bots.lua` `LookJob`, `A/sv_field.lua` `TreeJob`). Kept on purpose | `docs/aiwar-soldier-entities-plan.md` §4.4.5 (10) |
| Where do the behaviours live? | `entities/soldier/`, beside both bodies, by registry name; "neither body owns them" (decided 2026-12-13) | same, §5 |
| Who makes the enlistment? | Each body (`CreateEnlistment`), since slice 5b (decision R) | same, §4.4 |

The plan keeps the calendar and the soldier port, and changes the third and fifth rows only as §4
says. Nothing found contradicts the steps.

## 3. Inventory

"Base" is `player_nextsoldier` / `base_nextbot_player` at NextSoldier `origin/indev`, and the binary.

| Concern | Today, and where | What the base already gives | Gap |
|---|---|---|---|
| **Behaviour** | No root (`GetRootAction` nil, inherited). `C/init.lua` `CreateEnlistment` makes the port, the tree (`entities.soldier.intention` over `npc.nextbot.Npc`), calls `engine.EndGroup`, `group_identity.Give` for the legs; `EngineBehaviorFor` does `engine.Insert (me, tree, port)`. The director starts it (`A/sv_enlist.lua:49`) and paces it (`TreeJob`) | `GetRootAction`, `GetInitialAction`, `GetResponder`, `BOT.Behavior`, `state.debug` | The base inserts once, at `Initialize`, with `me` the player. The war's tree is per life and its actions take the soldier port as `me` (N3) |
| **Vision, enemy** | `BOT.Vision = false`. `C/sv_port.lua:43-57,119-143` builds the vision per enlistment. `C/init.lua` `LookAround` pins, looks, `TellSight`; `OnHurt` → `vision:Hurt`. `A/sv_bots.lua` `ForgetFighter` reaches `entry.soldier.vision` | `BOT.Vision` table → `self.vision` made at spawn, reset each life, joined to its factions; `GetEnemy`, `HasEnemy`, `CanSeeEntity`; `player_nextsoldier`'s port takes `self.vision` (`Enemy`, `KeepThreat`, `EnemyPosition`), `TellSight`, `OnHurt` | One table a class, made once a bot: no per-bot, per-life keys (N1) |
| **Body: look, keys** | `C/init.lua`: `LookAround` (gathers), `ArmFor`, `AimLiftAt`, `FeelAhead`, `SendVInputCommands`, `StartCommand`. `A/vinput_commands.lua` (47 lines, the class its only reader). `features/npc/bot_steering.lua` (shared with `sv_next_soldiers.lua`) | `DispatchVInputs`, `GetBodyMeasures`, `StartCommand` (`player_nextsoldier`'s: enlisted and alive, left as made), `VInputCmd`, `GetLookTarget` | The gathering each look (area attributes, two hull traces, a sniper's head trace) is Lua the binary could do (R1, R2) |
| **Locomotion, paths** | `C/sv_port.lua:189-471`, about 280 lines: `RouteSpec`, `RouteSearch`, `PlanRoute` (on the director's `plans` scheduler), `Steer`, `Holds`, `MeshGoal`, `PathOutcome`, `FollowedPath`, its timers. Reads `WS.Feature ("npc")`: `NavMeshReady`, `RefreshBlockers`, `SpawnRooms`, `navUncrossable`, `BlockerGeneration` | The kept move: `FollowPath`/`ChasePath`/`PrecisePath`, `UpdateMove` each tick (budgeted search, dispatch, settle), `GetPathSpec (me, route)`, `BOT.Routes`, `GetPricedAnnotations`, `GetDesiredSpeed`; `OnMoveToSuccess`/`OnMoveToFailure` told its trees; `player_nextsoldier`'s port `Steer` on it | A kept move is dispatched with path, speed and pan only: a class that fights as it walks cannot add its standing commands (N4) |
| **Factions, dispositions** | Sight by teams (`hostility = "teams"`, the host's `TeamOf`). The director's faction passes skip bot players | `GetFactions` (the host's `PlayerFactions`), `JoinFaction`, `GetDisposition`, `NextBotDefaults.DefaultRelationship` | None. `GetDisposition` answers D_NU of an enemy while its sight is hostile: set `DefaultRelationship = D_HT`, as `npc_nextsoldier` does |
| **Battery** | None of its own; its port's `URGENCY` says never exhausted | A battery a life from `BatteryDefaults`, off until `battery.Enable` | None. Nothing moves |
| **Debug subject** | `player_nextsoldier`'s `DebugSubject`, offered by `A/sv_bots.lua`'s `NextBot2DebugBots` hook | `nextbot2.debug.subjects`' own subject for a bot player | Its `Vision ()` answers nil, not the input controller's `vision` (N2) |
| **Enlistment, kit, life** | `C/init.lua` `CreateSoldierPort`, `CreateEnlistment`, `EndEnlistment`, `EquipKit`, `OnSpawn`, `OnHurt`, `OnDied` | `Enlisted`, `Discharged`, `Enlistment`, `EquipKit`, `Reset`, `OnHurt` | None: already the class's |
| **Shared port half** | `gamemode/includes/trait_soldier.lua` `CreatePort` (kits, cover, gadgets, doors) | n/a | Stays shared with `npc_nextsoldier` |

## 4. Target shape

```text
entities/nextbots/player_beachbot/
  init.lua        the class: Base, its profile, its life (OnSpawn, OnHurt, OnDied), its enlistment, its kit
  vision.lua      BOT.Vision, this life's sight (difficulty, personality, sniper), Look, ForgetEntity
  behavior.lua    GetRootAction, GetResponder, GetActor: the war's tree and its legs, by registry name
  body.lua        what a look gathers and sends: ArmFor, AimLiftAt, FeelAhead, SendVInputCommands
  locomotion.lua  GetPathSpec, GetDesiredSpeed, the off-mesh goal: what its kept move is priced and paced by
  sv_port.lua     the soldier port's bot half, thin: each method the base has is one line onto the class
  sv_walk.lua, sv_legs.lua, sv_threats.lua   as now (player_nextsoldier's parts, then the war's)
```

Each new file is `include`d by a line of `init.lua` and fills `BOT`, as `vision.lua` does for
*player_troublebot*.

**Moves in from the features:** `A/vinput_commands.lua` (into `body.lua`, as local functions: it
is no library); the look's sight glue in `A/sv_bots.lua` (`ForgetFighter`'s reach into a port).

**Deleted because the base or the engine does it:** the port's own vision construction and
`BotSoldier.VISION`; `BOT.Vision = false`; `StartCommand` but for the pause; the class's
`engine.EndGroup`/insert calls; `PlanRoute`, `RouteSearch`, `RoutePath`, `Holds`, `PathOutcome`,
`FollowedPath` and their timers; the `NextBot2DebugBots` hook and the `DebugSubject` it offers.

**Stays the director's, and why:** the roster and orders; the calendar that paces looks and trees
(one budget across every soldier, both bodies; §2); `MeasureReadyDistance` (measured once a place
for every bot); gunfire heard (`HearShot`, across soldiers). `features.aiwar.arms`, `sniper` and
`marksmanship` stay where they are: each has readers besides the class (the NPC body, the snipers'
part, the host and the vote).

**Where the behaviours live:** they stay in `entities/soldier/`, and *the class owns them by naming
them*, through `GetRootAction`, as `player_troublebot` names `TroubleBotWander`. Reasons: both bodies
still run them, by registry name, over the soldier port; the 2026-12-13 decision and
`tests/aiwar_soldier_folder_test.lua` hold that; a move is a rename of eight files that register
actions (a map change on every server) and changes no owner. If `npc_nextsoldier` stops being a
body the war fields, they move into `C/` and the port can go (§7 Q1).

**The soldier port stays the actions' `me`.** It is what lets one action run on an entity and on a
player, and `tests/fake_soldier.lua` fakes it for 11 test files. It becomes thin: where the base
has the method, the port's is a line onto it (`Enemy` → `GetEnemy`).

## 5. What has no base support yet

Lua changes to NextBot2 or NextSoldier (`NS/`, no `unsafe`), each its own step before the Wetsands
step that needs it:

- **N1. This life's sight.** `base_nextbot_player` asks the class for the keys its vision is set up
  with each life (default: `self.Vision`), and `Reset` sets the vision up again when they differ
  from the last life's. Today's port already calls `engine.SetupVision` each life, so the binary
  takes it.
- **N2. A bot player's vision in the debug layer.** `nextbot2.debug.subjects`' subject for a bot
  player answers `Vision ()` with its input controller's `vision`.
- **N3. A life's intention.** `Reset` begins the behaviour again, as TF2's `INextBot::Reset` resets
  its `IIntention`: it ends the main tree and the responder's, then inserts `GetRootAction (me)`
  and `GetResponder (me)` where each answers one, handing the actions `GetActor (me)` (the player
  by default). A class calls the same method when what its hooks answer changes (enlisted,
  discharged). It changes every bot player class: `player_walker` and `player_troublebot` get a
  fresh root each life.
- **N4. A kept move's commands.** Before `UpdateMove` dispatches, the class is handed the commands
  and returns them with its own added (aim, fire, weapon, crouch, hop); and a class may dispatch
  again between (its look) along the kept move's path without the move losing track of it.

Rust, in the binary's engine binding (==`unsafe`: the operator's leave first==), each after the Lua
steps and none required by them:

- **R1.** The VInputs read their own ground and way: the area's crouch and jump attributes, what is
  ahead at knee and head height, a door ahead. Retires `FeelAhead`, `crouchArea`, `jumpArea` and
  `heading` from the look.
- **R2.** A sniper's aim at the head while the line is clear, configured (`aimAt`), not traced by
  Lua each look. Retires `AimLiftAt`.
- **R3.** The vision looks on its own cadence under a budget and queues its events. Retires the
  calendar's `looks` job; the look left in Lua is arming and orders.

## 6. Steps

Every step: format with `.workbench/bin/check/lua_format.py`, run the named groups, then the live
check. **Live check (all steps):** dev server on a CTF or payload map held with `mp_timelimit 0;
mp_winlimit 0; mp_maxrounds 0`, `ns_soldiers_actor bot`, the quota at 8v8, `mp_aiwar_start`; load
with `dev.reload ({ files = { ... } })`; then, as data: no new `lua_errors` since the reload;
`python3 .workbench/experiments/ingame/ingame_one.py aiwar_bots` passes; a `lua_run` over
`nextbot2.player.NextBots ()` returns, for every bot alive 30 s, a stack that names
`BeachBotMonitor`, a position more than 300 units from its spawn, and for at least one bot a team
an enemy (`GetEnemy`) and a shot fired. Steps 5 and 6 add the saved-fight bench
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

### Step 1. NextSoldier: N1 and N2

Files: `NS/lua/nextbots/base_nextbot_player.lua` (`Reset` and the hook), `NS/lua/nextbot2/debug/subjects.lua`,
their reference pages; then the pin. Tests touched: `tests/nextsoldier_bot_player_test.lua`'s case
"it opts into a vision" and `tests/nextbot2_debug_subjects_test.lua`'s bot player case, each
changed to hold the new answer.
Check: `check_lua.sh nextsoldier`. Risk: low.

Accepted when: a class answering different keys in two lives is given a vision set up by each
(the adapted case); `player_walker`, which declares no sight, still has none.

### Step 2. Vision: `vision.lua`

- `C/vision.lua`: `BOT.Vision` (range 4000, 90 degrees, notice 256, memory 5, `cullByPVS`,
  `hostility = "teams"`); the N1 hook answering this life's keys from `MarksmanshipFor` and
  `SightFor` (difficulty, the name's personality) and a sniper's range; `BOT:Look (me)` (pin
  `ThreatToKeep`, `vision:Look ()`, `TellSight`); `BOT:ForgetEntity (me, ent)`;
  `BOT.NextBotDefaults = { DefaultRelationship = D_HT }`.
- `C/sv_port.lua`: `New` takes the class's `self.vision` (as `player_nextsoldier`'s
  `CreateSoldierPort` hands it); `Enemy` is `GetEnemy`. Deleted: `SIGHT_RANGE`, `BASE_SIGHT`,
  `SniperSight`, the `Vision.Vision` call, `BotSoldier.VISION`. `C/init.lua`: `BOT.Vision = false`
  deleted; `LookAround` calls `self:Look (me)`.
- `A/sv_bots.lua`: `ForgetFighter` calls `InputController (ply):ForgetEntity (ply, ent)`.

Tests adapted: `aiwar_bot_class_test.lua` (where the vision is made, `VISION`),
`aiwar_bot_threats_test.lua`, `aiwar_bot_legs_test.lua`, `nbdebug_contract_test.lua`. Check:
`check_lua.sh war features`. Risk: medium. The sniper's range and a difficulty vote now reach the
vision through `Reset`, which runs in `OnSpawn`, *before* the war enlists it and decides it
snipes: the hook must be asked again as it is enlisted, or a sniper's first life sees 4000.

Accepted when: no `nextbot2.vision.Vision` call is left in Wetsands' bot class; live,
`InputController (ply).vision` is the port's `vision` for every bot, a sniper's range reads 6000
in its first life, and a `tf_bot_difficulty` change reaches a bot's reaction at its next life.

### Step 3. The debug subject is the base's

Deleted: the `NextBot2DebugBots` hook in `A/sv_bots.lua`. The class no longer offers
`DebugSubject`. Tests adapted: `nbdebug_contract_test.lua`, `aiwar_bot_class_test.lua`. Check:
`check_lua.sh war features`. Risk: low.

Accepted when: live, `nb2_debug` on a war bot shows its stack, its vision's cone and sightings
and its path with the hook gone.

### Step 4. Body: `body.lua`

A move, no behaviour changed. `LookAround`'s gathering, `ArmFor`, `AimLiftAt`, `FeelAhead`,
`SendVInputCommands` go from `C/init.lua` to `C/body.lua`; `A/vinput_commands.lua`'s `Of` and
`Heading` become its local functions. `StartCommand` becomes a call through to the base's with the
director's pause. Deleted: `A/vinput_commands.lua`, its `WarModels` line.
Tests adapted: `tests/aiwar_vinput_commands_test.lua` (asks the class what it dispatches, over the
fake engine `aiwar_bot_class_test.lua` already has), `tests/suites.lua`. Check: `check_lua.sh war`.
Risk: low.

Accepted when: `C/init.lua` holds only the class, its life, its enlistment and its kit; no
`features.aiwar.vinput_commands` is required anywhere; the commands a look dispatches are the same
table as before (the adapted test).

### Step 5. Behaviour: N3, then `behavior.lua`

- NextSoldier first: N3, in `base_nextbot_player.lua`, with `player_nextsoldier`'s `GetRootAction`
  left answering none. Tests adapted: `nextsoldier_player_test.lua` (the root is inserted at
  `Initialize`: now each life), `nextsoldier_bot_player_test.lua`, `nextbot2_player_nextbot_walker_test.lua`.
- `C/behavior.lua`: `GetRootAction (me)` (enlisted: `Intention.InitialAction` over its state, the
  `BeachBotMonitor`; else none), `GetResponder (me)` (enlisted: its legs, `LegsAtEase` given its
  squad identity), `GetActor (me)` (its soldier port). `CreateEnlistment` makes the port and the
  entry, keeps it (`Enlisted`), and begins the intention through the base; `EndEnlistment` lets
  it go the same way. `entry.intention` keeps answering `Query`, `Event`, `Update`, `Stack`,
  `Watch` and `Destroy`, which the director's parts read. The tree stays paced by the
  director's `TreeJob`.

Deleted: the class's `engine.EndGroup` and `group_identity.Give` calls in `C/init.lua`, the
`EngineBehaviorFor` call. Tests adapted: `aiwar_bot_class_test.lua`, `aiwar_director_test.lua`,
`aiwar_soldier_folder_test.lua`. Check: `check_lua.sh nextsoldier war`; the live check; the bench.
Risk: medium-high. It changes the base for every bot player class, and a tree inserted at the
wrong moment of a spawn is a bot that stands still: the base's `Reset` runs in `PlayerSpawn`, a
tick before the war enlists.

Accepted when: `C/` calls neither `engine.Insert`, `engine.End`, `engine.InsertGroup` nor
`engine.EndGroup`; live, each bot's stack is `BeachBotMonitor > BBotStrategyMonitor > ...` within a
second of each spawn over ten minutes of respawns, with its legs' stack beside it; `engine.Stack`
is empty for a bot between its death and its next life; the war's ms/s is inside the recorded
range.

### Step 6. Locomotion: N4, then `locomotion.lua`

==Riskiest step.== It replaces route planning tuned live over the last week (the settle after a
teleport, the patience on a starved search, goals off the mesh, routes kept until a blocker
changes) with the base's kept move.

- An experiment first, `.workbench/experiments/beachbot-kept-move/`: **does a war bot on the
  base's kept move reach its goals as often, and stall as seldom, as on its own `PlanRoute`, at
  8v8 on ctf_2fort and pl_upward?** The step goes on only if it does; else what it lacks is added
  to N4 and the step waits.
- NextSoldier: N4.
- `C/locomotion.lua`: `GetPathSpec (me, route)` (what `RouteSpec` answers today: the walker's
  pricer, the spawn rooms, the uncrossable links, its clearance, the bound, the link limit; the
  one place of the class that reads `WS.Feature ("npc")`, so the retirement of `sv_blockers.lua`
  and `sv_routes.lua` edits one function), `GetDesiredSpeed (me)` (its gait), the off-mesh goal
  (`MeshGoal`).
- `C/sv_port.lua`: `Steer` is `player_nextsoldier`'s (`FollowPath` to where it is sent), with the
  class's straight walk at a near, clear goal and its spread when idle; a move's failure reaches
  its legs as `OnMoveToFailure`.

Deleted: `PlanRoute`, `RouteSearch`, `RoutePath`, `Holds`, `PathOutcome`, `FollowedPath`, `Pin`'s
own bookkeeping, the replan and patience timers (about 200 lines of `C/sv_port.lua`); the
director's `plans` scheduler, which only the bots' routes use: `A/sv.lua:139` (`Controller.plans`,
`PlanClock`), `A/sv_bots.lua`'s `PLAN_SECONDS` and `plans:Run` line, and `plans` in
`war_director.FIELDS`. Tests adapted: `aiwar_bot_class_test.lua` (the route cases), `aiwar_bot_legs_test.lua`,
`aiwar_controller_test.lua`, `aiwar_director_test.lua` (`FIELDS`). Check: `check_lua.sh nextsoldier war`; the live check on two maps; the
bench; `ns_hazards_print` shows no area newly forcing respawns.
Risk: high.

Accepted when: the experiment's answer is recorded in its README; `C/` holds no path search, plan
or route timer of its own; live at 8v8, over ten minutes a map, deaths by the stranded watch and
stuck recoveries are no more than the experiment's baseline, and a bot fires while it walks.

### After these

R1 to R3 (§5), each a plan of its own once the operator gives leave for the `unsafe`. Not in this
plan: `gamemode/sv_next_soldiers.lua` (`ns_soldier_add`'s bots, a second hand-made bot soldier),
`features/npc/bot_steering.lua` (shared with it), the retirement of `features/npc/sv_blockers.lua`
and `sv_routes.lua`.

## 7. Open questions for the operator (product)

- **Q1. Is `npc_nextsoldier` still a body the war fields?** The actions now carry the bot's name
  (`BeachBot...`) yet run on both bodies. If the NPC actor is to be dropped, the actions move into
  `C/` and the soldier port can be retired, a programme of its own. Recommended: keep both for this
  plan; decide before any work on the port.
- **Q2. "Components": the engine's own, configured by the class, or Lua component tables?**
  Recommended, and assumed: the engine's own. Lua tables (`GetComponentClass`) answer the engine
  call by call, which is the interop the programme is leaving.
- **Q3. Leave for `unsafe` in R1 to R3, and their place in the queue:** after step 6, or before it
  (R1 shrinks the look whichever way the routes go)?

## 8. Judgment calls (technical, made here; revisit if wrong)

1. The soldier port stays the actions' `me`; the class owns the tree by naming it. The other way,
   actions written to the player and its input controller, rewrites every action and the 11 test
   files on `tests/fake_soldier.lua`.
2. N3 puts the per-life reset in the base, for every class, as TF2 does, rather than a hook only
   *player_beachbot* uses.
3. The calendar keeps pacing looks and trees. Moving them to each bot's own `Think` loses the one
   budget that spreads a wave's work over the ticks.
4. `arms`, `sniper` and `marksmanship` stay feature models: each has readers besides the class.
5. Step 6 is gated on an experiment, not on the tests: its tests run over fakes and say nothing of
   a route on a map.
6. With no new tests, N1 to N4 are held by adapted cases and the live check only. Each new hook is
   one a later test should hold, once tests are written again.

## 9. What could break

- **Reload.** A new file of `C/` must reload with the class (`dev.reload`'s nextbot kind reloads
  the folder): check in step 2, the first to add one.
- **Spawn order.** `Reset` runs in `PlayerSpawn` before the gamemode's loadout and a tick before
  enlistment. Steps 2 and 5 each depend on what is known then (sniper or not, enlisted or not).
- **The shared dispatch.** A kept move and a look's commands share one dispatch (step 6): a move
  that settles stops the dispatch, so a bot may hold fire until its next look, up to 0.2 s.
- **The other body.** `npc_nextsoldier` shares the port's trait half and every action: every step
  runs `aiwar_npc_soldier_test.lua` (group `war`), and step 5's live check fields NPCs once
  (`ns_soldiers_actor npc`) to see their stacks whole.
