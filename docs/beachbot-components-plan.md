# `player_beachbot` owns its behaviours, vision and components: plan

Status: revised 2026-12-18 a third time, for the operator's answers (§7: the war drops
`npc_nextsoldier`, kept unmaintained as `npc_beach_combatant`; the war's actions move into the class;
Wetsands' soldier port is retired; R1 to R3 before the locomotion step) and an adversary's
objections (folded into steps 1, 2, 12 to 14); step 14b added for the squad's roles (§10). Step 0
is done; nothing else is built.

> "player_beachbot is missing behaviors, vision, and other components though. these are worth
> migrating over" (the operator, 2026-12-18)

Paths are under `addons/sandcastle/gamemodes/wetsands/` unless they start with `tests/`, `docs/`,
`addons/`, `cfg/` (`addons/sandcastle/cfg/`) or `.workbench/`. `C/` is
`entities/nextbots/player_beachbot/`, `A/` is `gamemode/battle_brawlers/`, `NS/` is
`addons/nextsoldier/`, `WT/` is `addons/wartactics/lua/wartactics/`, `DEV/` is
`addons/sandcastle_dev/lua/sandcastle_dev/`, `IG/` is
`.workbench/experiments/ingame/ingame/checks/`. The action names are the rename's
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
Rust decides. With one body, Wetsands' soldier port, which let one action run on an NPC and a
player, has nothing left to join.

**Constraints:** rules live in the class's folder, no side "rules" modules and no thin wrappers
over the feature; the base's names (`GetEnemy`, `GetPathSpec`, `FollowPath`), never a second name;
no new behaviour fields on the bodies; ==no new tests== (existing ones adapted; tests of removed code
deleted; repairing a broken check is tooling, not a new test); no milestone labels in code; Rust
`unsafe` allowed for R1 to R3 (§7 Q3), each block with a `// SAFETY:` comment in a module of its own
(`NS/CLAUDE.md`); each step ships to `indev` with the war playing at 8v8.

**Components** (§7 Q2): the class configures the engine's own locomotion, body and vision; no Lua
component tables (`GetComponentClass`).

## 2. History that binds the plan

| Question | Answer | Source |
|---|---|---|
| Why did the war field `npc_nextsoldier` as well as bot players? | Bot players pass every map trigger and filter written for players; the NPCs were the other actor, never both, set aside once bots became the default | 229d76d7, 63940732, dbf8444c, 80d6c09b |
| What is the soldier port for? | One action running on an NPC and a player: NextSoldier's `nextsoldier.behavior.PORT` (`METHODS`, 42 names); Wetsands' halves: the NPC's (`npc_nextsoldier/sv_port.lua`), the bot's (`C/sv_port.lua`), the shared one (`gamemode/includes/trait_soldier.lua`) | a1006fac, 315480d5, 25d50be4, c1082dbd |
| Why do `npc_ctfbot` and `npc_civilian` derive from `npc_nextsoldier`? | For its body: climbs, vaults, hops, voice, deaths, steering (`SteerSelf`). Neither enlists: `npc_ctfbot` runs NextSoldier's native `ctfbot` kinds (spawned only by `DEV/probes/ctfbot_check.lua`, `ctfbot_demo.lua`); `npc_civilian` is `cs_logic_hostage`'s `BODY_CLASS` | 335701c9 |
| What does the roster hold? | `true` a soldier, not its entry, since sandcastle 88b656a (`A/sv_enlist.lua:48,55`); the entry is the body's (`Controller:Enlistment`) | 88b656a |
| Why is `BOT.Vision` false on the war's bot? | The port makes its vision each life, keys differing per bot and life | `C/sv_port.lua:122`, 27a8efbc, 82317824 |
| What decides a war bot's enemy? | The binary's vision, with the threat its orders keep (`ThreatToKeep`) pinned before each look | `docs/nextsoldier-vision-config-plan.md` |
| Who presses its keys? | The binary, each tick, from the standing VInput commands a look sends every 0.2 s | 143d70b9, c6b172c7 |
| Who runs its look and its tree? | The director's calendar, under one budget a tick (`A/sv_bots.lua` `ScheduleLook`/`LookJob`, `A/sv_field.lua` `ScheduleTree`/`TreeJob`) | `docs/aiwar-soldier-entities-plan.md` §4.4.5 (10) |
| Where do the behaviours live? | `entities/soldier/`, "neither body owns them" (2026-12-13). ==Overturned by §7 Q1== | same, §5 |

## 3. Inventory

"Base" is `player_nextsoldier` / `base_nextbot_player` at NextSoldier `indev` (pin 52bbd06), and the
binary.

| Concern | Today, and where | What the base already gives | Gap |
|---|---|---|---|
| **The NPC body** | `npc_nextsoldier/` (1057 lines): its war half (`Profile`/`OnProfile`, `CreateEnlistment`/`EndEnlistment`, `sv_port.lua`, `OnDeath`'s report) and its body (`body/`, `locomotion/`, `vision/`, the bridge `ENT.directedIntention` that `locomotion/sv_locomotion.lua:11` reads as it loads). The war drafts it (`A/sv_enlist.lua` `Draft`, `Reinforce`, `DismissDrafted`, `Consider`; `ns_soldiers_actor`); the workbench restores it (`DEV/sv_state.lua:440-449`) | n/a | Leaves the war (step 2); renamed `npc_beach_combatant`, kept unmaintained (step 3) |
| **Actions** | `entities/soldier/` (8 files), modules `entities.soldier.<file>`, mount `SO/` | `GetRootAction`, `GetResponder` | Move into `C/actions/` (step 5) |
| **Their `me`** | Wetsands' port: `trait_soldier.lua`'s `Soldier` + `C/sv_port.lua`'s `BotSoldier`, one object that is also the legs' port (`C/init.lua:113-123`). The actions call 42 of its methods 261 times (objective 111, travel 50, retreat 25, carnage 21, sniper 16, intention 9, situation 6); the director through `entry.soldier`; `WT/monitors.lua` (`HealthShare`: `me:MaxHealth ()`); the host's `NearestHealth` (`soldier:FindHealthKits ()`, asked by the native TacticalMonitor, `NS/native/nextsoldier/src/engine/act_bind.rs:93-112`); probes and checks | The player (`Health`, `GetMaxHealth`, `Alive`, `GetPos`); the base's `GetEnemy`, `HasEnemy`, `FollowPath` | Homes (step 12), the actions moved file by file (13a-d), the actor swapped (14) |
| **The trait's helpers** | `Point`, `ToVector`, `OnFloor`, `IsDoor`, `DoorOpenable`, `PassThrough`, `WALK_*`, `ARRIVED`, read by `A/sv.lua:180`, `A/sv_map.lua:14-18`, `C/init.lua:84`, `C/sv_walk.lua:6`, `C/sv_legs.lua:9` | `math.geometry`, `nextbot2.world.doors` | Homes (step 12) |
| **Behaviour** | `C/init.lua` `CreateEnlistment` makes the port and tree, `engine.EndGroup`, `group_identity.Give`, `EngineBehaviorFor`; paced by `TreeJob` | `GetRootAction`, `GetResponder`, `BOT.Behavior` | The base inserts once, at `Initialize` (N3) |
| **Vision** | `BOT.Vision = false`; the port builds it per enlistment; `LookAround` pins, looks, `TellSight` | `BOT.Vision` → `self.vision` each life; `GetEnemy`, `TellSight`, `OnHurt` | Per-life keys (N1); looks on the calendar (R3) |
| **Body: look, keys** | `C/init.lua` `LookAround`, `ArmFor`, `AimLiftAt`, `FeelAhead`, `SendVInputCommands`, `StartCommand`; `A/vinput_commands.lua` | `DispatchVInputs`, `GetBodyMeasures`, `VInputCmd`, `GetLookTarget` | The look's gathering (R1, R2) |
| **Locomotion** | `C/sv_port.lua:189-471`: `RouteSpec`, `RouteSearch`, `PlanRoute` (the `plans` scheduler), `Steer`, `Holds`, `MeshGoal`, `PathOutcome`, `FollowedPath`, `Repath`, `Pin` | The kept move | Its commands (N4) |
| **The legs** | NextSoldier's `group_identity`/`gib_behaviors` on NextSoldier's port; Wetsands overrides what its legs ask (`IsSeated`, `FindHealthKits`, `IsDisarmed`, `Repath`, `Pin`, the walker), else they get `player_nextsoldier`'s stand-ins (`NS/lua/nextbots/player_nextsoldier/sv_port.lua:79-98,205-208`) | the same | The class keeps answering them (steps 14, 17) |
| **Debug subject** | `player_nextsoldier`'s `DebugSubject` via `A/sv_bots.lua`'s `NextBot2DebugBots` | `nextbot2.debug.subjects`' own | `Vision ()` nil (N2) |
| **The checks** | `IG/aiwar_bots.lua:57`, `aiwar_sitting.lua:12-13`, `aiwar_arena.lua:127-128`, `bot_nav_bench.lua:27-28` index the roster as entries: "attempt to index a boolean value". The one bench scenario (`.workbench/scenarios/cp_dustbowl/aiwar_bench_16v16.json`) holds 29 players | n/a | Repaired first (step 1) |

## 4. Target shape

```text
entities/nextbots/player_beachbot/
  init.lua        the class: Base, its profile, its life, its enlistment, its kit, what its legs' port answers as it does
  vision.lua      BOT.Vision, this life's sight, the sight methods the base lacks
  body.lua        what a look sends, gestures, poses, gadgets
  behavior.lua    GetRootAction, GetResponder, GetActor: the war's tree and its legs
  locomotion.lua  GetPathSpec, GetDesiredSpeed, the off-mesh goal, spots, seats
  sv_walk.lua, sv_legs.lua, sv_threats.lua   the legs' port's war parts
  actions/        doctrine, situation, travel, objective, retreat, carnage, sniper, intention
                  (modules entities.nextbots.player_beachbot.actions.<file>)
entities/entities/npc_beach_combatant/   ex-npc_nextsoldier, war-free, unmaintained
```

**Gone by the end:** `npc_nextsoldier` (as a name and as a war body); `ns_soldiers_actor`;
`entities/soldier/`; `trait_soldier.lua`; `C/sv_port.lua`; `A/vinput_commands.lua`; the
`NextBot2DebugBots` hook; `ws_aiwar_trace`; the calendar's `looks` job (R3); the `plans` scheduler.

**The actions' `me` is the player.** An action asks the player what the player knows, the base by
its names, and the class by `InputController (me):Method (me, ...)`. Positions stay
`math.geometry` points: it reads a `Vector`'s `x, y, z`, and the class converts at its seam.

**One port is left: NextSoldier's, for the legs.** `nextsoldier.behavior.PORT` stays NextSoldier's
(§7). The class makes it (`CreateSoldierPort`) for its legs alone and overrides there what its
legs must hear answered as the class does, each a line onto the class's own method.

**Stays the director's:** the roster and orders; the calendar pacing trees; `MeasureReadyDistance`;
`HearShot`; `battle_brawlers.arms`, `sniper`, `marksmanship`.

**`npc_beach_combatant` is kept, not maintained** (§7 Q4): no step improves it; a later step that
breaks its load fixes the load only. Its tests keep running in their groups.

## 5. What has no base support yet

Lua in NextBot2 or NextSoldier (`NS/`):

- **N1. This life's sight.** `base_nextbot_player` asks the class for its vision's keys each life
  (default: `self.Vision`); `Reset` sets the vision up again when they differ.
- **N2. A bot player's vision in the debug layer.** The bot player subject's `Vision ()` answers its
  input controller's `vision`.
- **N3. A life's intention.** `Reset` ends the main tree and the responder's and inserts
  `GetRootAction (me)` and `GetResponder (me)`, each tree's actions handed `GetActor (me, root)`
  (the player by default; `player_nextsoldier` answers its port for its legs). A class calls the
  same method when its hooks' answers change (enlisted, discharged).
- **N4. A kept move's commands.** Before `UpdateMove` dispatches, the class adds its own commands
  (aim, fire, weapon, crouch, hop); a class may dispatch between along the kept move's path.

Rust in the binary (`NS/native/`), `unsafe` given (§7 Q3). Each rebuilds the binary for win64
(`cargo xwin build --release --workspace --target x86_64-pc-windows-msvc` in `NS/native`,
`.workbench/gmod.toml`'s `[native.win64]`) and linux64 (`.workbench/bin/native_linux.py`);
`check_lua.sh` builds only the macOS dylibs its native pass loads. ==A new binary loads only on a
server restart: ask before restarting the shared dev server.==

- **R1. The VInputs read their own ground and way** (crouch and jump attributes, knee and head
  height ahead, a door ahead). Retires `FeelAhead`, `crouchArea`, `jumpArea`, `heading`. Needs step
  0's one command type and step 9's `body.lua`.
- **R2. A sniper's aim at the head**, configured (`aimAt`), traced by the binary. Retires
  `AimLiftAt`. Needs steps 7 and 9.
- **R3. The vision looks on its own cadence** under a war-wide budget and queues sight events to
  the intention. Retires the calendar's `looks` job. Needs N1, step 14 (events reach a tree whose
  `me` is the player) and N3 (the base owns that tree).

## 6. Steps

Every step: format with `.workbench/bin/check/lua_format.py`, run the named groups, then the live
check. **Live check (all steps):** dev server on a CTF or payload map held with `mp_timelimit 0;
mp_winlimit 0; mp_maxrounds 0`, the quota at 8v8, `mp_aiwar_start`; loaded with
`dev.reload ({ files = { ... } })` unless the step says otherwise; then, as data: no new
`lua_errors` since the load; `python3 .workbench/experiments/ingame/ingame_one.py aiwar_bots`
passes; a `lua_run` over `nextbot2.player.NextBots ()` returns, for every bot alive 30 s, a stack
naming `BeachBotMonitor`, a position more than 300 units from its spawn, and for at least one bot
a team an enemy (`GetEnemy`) and a shot fired. **Map change**, where a step says so: the MCP's
`change_map` with `after="mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0"`, `lua_errors` read 5 s
after the map loads and again after 2 minutes.

**The bench** (steps 10, 11, 12 to 17): step 1's 8v8 scenario, run three times on the same server
instance at the step's parent commit and three times at the step; it passes when the step's median
war ms/s is no more than the parent's median plus the larger of the parent's spread (max − min) and
5%. Both sets of numbers go in the step's commit message.

### Step 0. NextSoldier pinned at its `indev` head: ==done==

Done and pushed (superproject 2cc67f05, sandcastle 1afd7a0, NextSoldier pin 52bbd06): the class
renames (`player_nextsoldier`, `player_walker`), `VInputCmd`, the tests adapted, `CLAUDE.md`'s index.
==Its live check is pending== on a server restarted on the new binary (built for win64 by
`cargo xwin`, linux64 by `native_linux.py`; `check_lua.sh` built only the macOS dylibs), and needs
step 1's repaired checks to pass.

### Step 1. Checks that can run

Tooling repair, before anything leans on these checks.

- `IG/aiwar_bots.lua:57`, `IG/aiwar_sitting.lua:12-13`, `IG/aiwar_arena.lua:127-128`,
  `IG/bot_nav_bench.lua:27-28`: they iterate the roster for its soldiers and read each one's entry
  by `aiwar:Enlistment (ent)`, not the roster's value.
- An 8v8 bench scenario saved with `scenario_save` on ctf_2fort (16 bot players, under the 24 cap):
  `.workbench/scenarios/ctf_2fort/aiwar_bench_8v8.json`; `.workbench/experiments/aiwar-bench/`'s
  README names it and the protocol above in place of the 181-261 range.
  `cp_dustbowl/aiwar_bench_16v16.json` (29 players) is deleted.

Check: `check_lua.sh tooling`. Live: `aiwar_bots`, `aiwar_sitting`, `aiwar_arena`, `bot_nav_bench`
run on HEAD; the bench run three times, its spread recorded in the README. Risk: low.

Accepted when: the four checks run on HEAD with no "attempt to index" error (each passes, or fails
on what it checks, which the README records as the baseline); three bench runs on the new scenario
are recorded.

### Step 2. The war fields only bot players

- **The choice of actor:** `A/sv_bot_quota.lua`'s `ns_soldiers_actor`, its callback and
  `Controller:Actors`; `WT/bot_quota.lua`'s `NPC`, `BOT`, `Actors`; `cfg/sandcastle_defaults.cfg:128`.
- **The draft:** in `A/sv_enlist.lua`, `Enlist`'s and `Enlistment`'s NPC branches,
  `DischargeSoldier`'s `not ent:IsPlayer ()` lines, `Draft`, `Reinforce`, `WaveLength`,
  `DismissDrafted`, `Consider` and its callers (`sv_enlist.lua:473`, keeping `NoteMonster`;
  `A/sv_war.lua:276`), `A/sv_field.lua:381`'s `Reinforce`; what only these read in `A/model.lua`
  (`SOLDIER_CLASS`, `War:Draft`, `DraftedCount`, `Reinforcements`) and `A/sv_relations.lua` (an
  NPC's `RelateToFactions`, `PassTeammates`). `A/sv_obstacles.lua`'s `SoldierPathSpec` stays
  (`A/sv_probe.lua`). `A/profiles.lua` stays (the NPC body reads it). The medic code stays,
  unreached, until §7 Q5.
- **The workbench's restore:** `DEV/sv_state.lua:440-449` notes and skips a saved soldier that is no
  bot player before calling `Enlist` (the war lists a member before the body is asked, so a refused
  enlistment would leave one). `.workbench/scenarios/ctf_2fort/quick_1.json` (16 `npc_nextsoldier`)
  is saved again with bot players, or deleted if it cannot be.
- **The NPC's war half,** leaving its body loading: `sv_port.lua`; `behavior/sv_intention.lua`'s
  `CreateEnlistment`, `EndEnlistment`, its `entities.soldier.intention` require and its `Trace`;
  `ENT.directedIntention` stays, its `Ask`/`Tell` answering as for a soldier never enlisted (nothing
  told, nil answered) with no entry to read, so `locomotion/sv_locomotion.lua:11,175` and the hooks
  `npc_civilian` and `npc_ctfbot` reach (`ShouldRun` with `RunPace`, `OnTakeDamage`,
  `OnMeleeAttack` and its `battle_brawlers.arms` read, `OnRangeAttack`) keep working; `init.lua`'s
  trait `CreateEntity` line and `OnDeath`'s report to the director.
- **The trait:** `Trait.CreateEntity` and `Entry`; its port half stays until step 14.
- **Commands:** `ws_aiwar_trace` (`A/sv_commands.lua:221-237`): only the NPC's bridge read `WarTrace`.
- **Clients:** the `npc_nextsoldier` scans in `cl_conditions.lua:38`, `cl_medic_effects.lua:33`.
- **Tools:** `DEV/probes/aiwar_route_parity.lua` and its index line; `ns_soldiers_actor` and the
  `npc` leg in `.workbench/experiments/aiwar-bench/aiwar_ab_bench.py` (+ its test's case),
  `follower-gaps/run.py`, `long-ticks/compare.py`, `long-ticks/run.py`, `ns-bench/ns_bench_run.py`,
  `stranding-ab/stranding_ab.py`.
- **Docs:** `CLAUDE.md`'s rows naming the NPC's `CreateEnlistment` and "both its bodies".

Tests deleted (only removed code): `aiwar_npc_soldier_test.lua`, `aiwar_soldier_contract_test.lua`,
`dev_route_parity_test.lua`, `wartactics_bot_quota_test.lua`'s case "the actors parse from
ns_soldiers_actor's words"; their lines in `tests/suites.lua`. Adapted: `aiwar_soldier_trait_test.lua`
(no `CreateEntity`), `aiwar_soldier_behaviors_test.lua:2095` (its file list without the NPC's
`sv_port.lua`), `dev_reload_trait_test.lua:32-49,134-146` (its fixture without the NPC's
`sv_port.lua` and `CreateEntity`), `aiwar_director_test.lua`, `aiwar_controller_test.lua`,
`aiwar_soldier_folder_test.lua`, `ws_soldier_profiles_test.lua`, `nbdebug_contract_test.lua`,
`addons_nextsoldier_test.lua`, `client_shipping_test.lua`.

Check: `check_lua.sh war features ws addons tooling`. Live: by map change (an entity file's
`ENT` hooks change); the live check; `DEV/probes/ctfbot_check.lua` passes; on a map with
`cs_logic_hostage`, a `lua_run` returns each `npc_civilian` within 200 units of its leader
(`SetLeader`) 10 s after it is set, and a hurt armed civilian runs (`ShouldRun`); `scenario_load`
of the re-saved `quick_1` with no `lua_errors`. Risk: medium.

Accepted when: `git -C addons/sandcastle grep -nE 'ns_soldiers_actor|SOLDIER_CLASS|WarTrace|:Draft \(|Reinforce \('`
finds nothing; `npc_nextsoldier/` names no `battle_brawlers`, `entities.soldier`, `trait_soldier`; `A/`
branches on `IsPlayer ()` for no soldier; the live checks pass.

### Step 3. `npc_nextsoldier` is `npc_beach_combatant`

A rename, kept unmaintained from here (§4). `git mv entities/entities/npc_nextsoldier
entities/entities/npc_beach_combatant`; its header says it is kept, not maintained. Its callers:

- **Derived classes:** `npc_civilian.lua` and `npc_ctfbot.lua` (`ENT.Base`,
  `baseclass.Get (...)`, comments). `hostage_entity` spawns `cs_logic_hostage`'s `BODY_CLASS`,
  `npc_civilian` (`cs_logic_hostage/init.lua:10`, `hostage_entity/init.lua:26`): unchanged, checked.
- **Gamemode:** `sh_aiwar.lua`, `sh_core.lua:414`, `sv_hits.lua`, `sv_npc_ragdolls.lua`,
  `sv_voices.lua`, `includes/voices.lua`, `A/kill_feed.lua`, `A/profiles.lua`, `A/sv_relations.lua`,
  `A/sv_responserules.lua`, `A/sv_field.lua`, `A/sv_obstacles.lua`, `A/sv.lua`, `A/sv_enlist.lua`
  (what step 2 left of them, mostly comments); `C/init.lua`, `C/sv_port.lua` (comments).
- **Tools:** `DEV/sv_reload.lua`; `DEV/probes/ctfbot_check.lua`, `ctfbot_demo.lua` spawn
  `npc_ctfbot` (unchanged, checked); the scenarios under `.workbench/scenarios/`.
- **Tests:** `addons_nextsoldier_test`, `aiwar_soldier_folder_test`,
  `aiwar_soldier_lag_compensation_test`, `aiwar_soldier_noise_test`, `aiwar_soldier_behaviors_test`,
  `aiwar_controller_test`, `aiwar_director_test`, `client_shipping_test`, `dev_reload_trait_test`,
  `nbdebug_contract_test`, `nextsoldier_path_hl2_test`, `nextsoldier_responder_test`,
  `npc_door_flags_test`, `ws_mounts_test`, `ws_soldier_profiles_test`, `tests/suites.lua`.
- **`CLAUDE.md`:** the rows naming `npc_nextsoldier` (the nextsoldier addon's, `entities/soldier/`'s,
  the nextbots' `ENT:CreateEnlistment` sentence).

Check: `check_lua.sh war features ws addons tooling`. Live: by map change; as step 2's hostage and
ctfbot checks. Risk: low.

Accepted when: `git grep -n npc_nextsoldier` (superproject and `addons/sandcastle`) finds it only
in `docs/` and `.workbench/experiments/`; the hostage and ctfbot checks pass.

### Step 4. The stranded recovery's sweep

`A/sv_posts.lua:100` calls `soldier:Sweep (pos, spot).Hit`, but a bot's `Sweep` is NextSoldier's
box (`NS/lua/nextbots/player_nextsoldier/sv_walk.lua:38-41`, no arguments, two `Vector`s): `.Hit`
is nil, so a stranded bot is sent through walls. It becomes a hull trace from `pos` to `spot` with
that box under the solid mask. Fixed before steps 10 and 17 use stranded counts, which it changes.
Tests adapted: the case of `Recover`'s spot, if one exists, holds the refusal; else the live check
only (§8.12). Check: `check_lua.sh war`. Live: a snapshot breakpoint on `Controller:Recover`
over ten minutes; no `spot` it captures has a solid hull trace from the bot's `pos`. Risk: low.

Accepted when: no `Sweep` call in `A/` passes arguments; the live capture holds.

### Step 5. The actions move into the class

- `git mv entities/soldier/*.lua C/actions/`; module names
  `entities.nextbots.player_beachbot.actions.<file>` in each file's `require`s and every reader:
  `C/init.lua`, `A/health.lua`, `inspect.lua`, `model.lua`, `sniper.lua`, `sv.lua`, `sv_commands.lua`,
  `sv_enlist.lua`, `sv_missions.lua`, `sv_obstacles.lua`, `sv_report.lua`, the eight
  `A/scenario/*.lua`, the comment at `gamemode/shared_loader.lua:48`.
- `gamemode/sh_mounts.lua`: `SO` → `BB`, `E/nextbots/player_beachbot/`.
- `DEV/sv_reload.lua`: `SOLDIER_FILE` and `SOLDIER_MODULES` follow the folder, classed `soldier`
  before `NEXTBOT_DIRS` claims it.
- `CLAUDE.md`'s `entities/soldier/` row becomes `C/actions/`'s.

Tests adapted (names and paths): `aiwar_soldier_folder_test`, `dev_reload_soldier_test`,
`ws_mounts_test`, `client_shipping_test`, `aiwar_soldier_behaviors_test`, and those requiring the
modules: `aiwar_bot_class`, `aiwar_carnage`, `aiwar_controller`, `aiwar_director`,
`aiwar_explore_job`, `aiwar_koth`, `aiwar_points`, `aiwar_sniper`, `features_aiwar_inspect`,
`features_aiwar_scenario`, `nextsoldier_responserules`, `wartactics_monitors`, `wartactics_tuning`,
`ws_nextsoldier_reads`, `fake_points.lua`. Check: `check_lua.sh war features ws tooling`. Live: by
map change (a reload would leave the old names' tables loaded). Risk: low.

Accepted when: no file outside `docs/` names `entities.soldier` or `entities/soldier`;
`action_registry.Check ()` clean live; `dev.reload` of `C/actions/objective.lua` answers kind
`soldier` and reloads every loaded module of the folder.

### Step 6. NextSoldier: N1 and N2

Files: `NS/lua/nextbots/base_nextbot_player.lua`, `NS/lua/nextbot2/debug/subjects.lua`, their
reference pages; then the pin. Tests adapted: `nextsoldier_bot_player_test.lua`'s "it opts into a
vision", `nextbot2_debug_subjects_test.lua`'s bot player case. Check: `check_lua.sh nextsoldier`.
Risk: low.

Accepted when: a class answering different keys in two lives is given a vision set up by each;
`player_walker`, which declares no sight, still has none.

### Step 7. Vision: `vision.lua`

- `C/vision.lua`: `BOT.Vision` (range 4000, 90 degrees, notice 256, memory 5, `cullByPVS`,
  `hostility = "teams"`); the N1 hook answering this life's keys from `MarksmanshipFor`, `SightFor`
  and a sniper's range; `BOT:Look (me)`; `BOT:ForgetEntity (me, ent)`;
  `BOT.NextBotDefaults = { DefaultRelationship = D_HT }`.
- `C/sv_port.lua`: `New` takes the class's `self.vision`; `Enemy` is `GetEnemy`. Deleted:
  `SIGHT_RANGE`, `BASE_SIGHT`, `SniperSight`, the `Vision.Vision` call, `BotSoldier.VISION`.
  `C/init.lua`: `BOT.Vision = false` deleted; `LookAround` calls `self:Look (me)`.
- `A/sv_bots.lua`: `ForgetFighter` calls `InputController (ply):ForgetEntity (ply, ent)`.

Tests adapted: `aiwar_bot_class_test`, `aiwar_bot_threats_test`, `aiwar_bot_legs_test`,
`nbdebug_contract_test`. Check: `check_lua.sh war features`. Risk: medium: `Reset` runs before the
war enlists the bot and decides it snipes, so the hook is asked again as it is enlisted.

Accepted when: no `nextbot2.vision.Vision` call in `C/`; live, `InputController (ply).vision` is the
port's `vision` for every bot, a sniper's range reads 6000 in its first life, a
`tf_bot_difficulty` change reaches a bot's reaction at its next life.

### Step 8. The debug subject is the base's

Deleted: `A/sv_bots.lua`'s `NextBot2DebugBots` hook; the class's `DebugSubject`. Tests adapted:
`nbdebug_contract_test`, `aiwar_bot_class_test`. Check: `check_lua.sh war features`. Risk: low.

Accepted when: live, `nb2_debug` on a war bot shows its stack, its vision's cone and sightings and
its path.

### Step 9. Body: `body.lua`

A move. `LookAround`'s gathering, `ArmFor`, `AimLiftAt`, `FeelAhead`, `SendVInputCommands` go to
`C/body.lua`; `A/vinput_commands.lua`'s `Of` and `Heading` become its locals; `StartCommand` calls
through to the base's with the director's pause. Deleted: `A/vinput_commands.lua`, its `WarModels`
line. Tests adapted: `aiwar_vinput_commands_test.lua`, `tests/suites.lua`. Check:
`check_lua.sh war`. Risk: low.

Accepted when: `C/init.lua` holds only the class, its life, its enlistment and its kit; no
`battle_brawlers.vinput_commands` anywhere; a look dispatches the same table as before.

### Step 10. R1: the VInputs read their ground and way

- `NS/native/src/nb_player/vinputs.rs`, `vinputs_bind.rs`, and an `unsafe` module of its own for
  the engine reads (the bot's nav area and its attributes, a hull trace): each tick the dispatch
  sets crouch over a crouch area or under a low ceiling ahead, a hop at a jump area or a knee-high
  obstacle ahead, use at a door ahead; distances and hull configured once (`SetBodyMeasures`).
- `C/body.lua`: `FeelAhead` and the look's `crouchArea`, `jumpArea`, `heading` deleted.

Tests adapted: `aiwar_vinput_commands_test.lua`. Check: `check_lua.sh nextsoldier war`;
`cargo clippy -- -D warnings` in `NS/native`. Live: restarted server; the live check; the bench;
a `lua_run` sampling for ten minutes finds no bot standing in a `NAV_MESH_CROUCH` area. Risk:
medium: a wrong engine layout crashes srcds.

Accepted when: `C/` names no `FeelAhead`, `crouchArea`, `jumpArea`; every `unsafe` block has a
`// SAFETY:` comment; stuck recoveries over ten minutes at 8v8 no more than step 9's; the bench passes.

### Step 11. R2: a sniper aims at the head

- `NS/native/`: the look's aim takes `aimAt` (`"center"` or `"head"`); with `"head"` the binary
  aims at the target's head while the line from the eye is clear, else at its centre.
- `C/body.lua`: `AimLiftAt` deleted; a sniper's `aimAt` set as it is enlisted a sniper.

Tests adapted: `aiwar_vinput_commands_test.lua`. Check: as step 10. Live: restarted server; a
`lua_run` reading a sniper's `GetLookTarget` against its enemy's `EyePos`; the bench. Risk: low.

Accepted when: `C/` names no `AimLiftAt`; live, a sniper with a clear line looks within 8 units of
its enemy's head, one without at its centre.

### Step 12. The port's methods find their homes

Every method of Wetsands' port that anyone calls gets a home; the port becomes an adapter, each
method one line onto its home over the `ent` it holds, ==kept until step 14== so the actions run
unchanged while steps 13a-d move them.

| Port method | Its home |
|---|---|
| `Now`, `Health`, `MaxHealth`, `IsAlive`, `Position`, `RangeTo` | the player: `CurTime ()`, `Health`, `GetMaxHealth`, `Alive`, `GetPos`, `GetPos ():Distance` |
| `Enemy`, `HasEnemy`, `EnemyPosition`, `EnemyHealth` | the base where it has the name (`GetEnemy`, `HasEnemy`); else `C/vision.lua` |
| `MoveTo`, `Release`, `Hold`, `Repath`, `Pin`, `Unpin`, `Detour`, `CanWalkTo`, `PassBlocker`, `DoorToOpen`, `BlockerKind`, `FollowCart`, `Unfollow`, `CoverSpot`, `PatrolSpot`, `WanderSpot`, `Sit`, `Stand`, `IsSeated`, `HoldStill`, `RunState`, `Move` | `C/locomotion.lua` (new), over today's planner until step 17 |
| `Pose`, `Unpose`, `Gesture`, `Announce`, `Scope`, `LookAt`, `Watch`, `Hop`, `UseGadget` and the trait's gadgets, `IsBurning`, `IsDisarmed`, `HurtSince` | `C/body.lua` |
| `Heal`, `FindHealthKits`, `CallMedic`, `CallingMedic`, `Mark`, `Sweep`, `RemoveScript`, `Bot` | `C/init.lua`; `Sweep` is NextSoldier's box alone (step 4 left no second signature) |

Each is `BOT:Name (me, ...)`, named by the glua-style skill's rules. And:

- **The director** (`A/sv_enlist.lua`, `sv_field.lua`, `sv_bots.lua`, `sv_relations.lua`,
  `sv_posts.lua` and the rest that read `entry.soldier`) calls `InputController (ent):X (ent, ...)`.
- **The monitors and the host** are asked by the tree with whatever actor it was inserted with, the
  port now and the player after step 14. `WT/monitors.lua` asks its `HOST` for `Now`, `Health`,
  `MaxHealth`, `BlockerKind`, `DoorToOpen`, `IsDisarmed` of `me` (`HealthShare` included), never `me`
  itself; Wetsands' `HOST`, and `sh_nextsoldier_host.lua`'s `NearestHealth` (asked by the native
  TacticalMonitor), find the player from the actor by one local function in the host
  (`actor.ent` until step 14 makes it `actor`), and call the class.
- **The trait's helpers:** each goes to an existing facility that does it (`math.geometry`,
  `nextbot2.world.doors`), else to its one reader; what both `A/` and `C/` read moves to a plain file
  of `gamemode/includes/` named for what it is, so `A/sv.lua:180`, `A/sv_map.lua:14-18`,
  `C/init.lua:84`, `C/sv_walk.lua:6`, `C/sv_legs.lua:9` include no `trait_soldier.lua`.
- **Tools:** `DEV/probes/aiwar_look_probe.lua`, `war_round_check.lua`, `bot_status.lua`,
  `stuck_census.lua`, `tactical_behavior_check.lua`, `IG/aiwar_sitting.lua`, `IG/aiwar_arena.lua`,
  `IG/bot_nav_bench.lua` (`Pin`), and `.workbench/experiments/follower-gaps/tour.lua:233-259` (its
  `Enemy`/`HasEnemy` override becomes one of the class's) call the class, not `entry.soldier`.

`tests/fake_soldier.lua` is ==not== changed in this step: the tests run the moved monitors and
director over today's actor, which is what would catch a home the port cannot reach. Tests adapted:
`aiwar_bot_class_test`, `aiwar_bot_legs_test`, `aiwar_director_test`, `aiwar_controller_test`,
`wartactics_monitors_test`, `nextsoldier_host_wetsands_test`. Check: `check_lua.sh war features
addons tooling`. Live: the live check; every enlisted bot's stack names `TacticalMonitor` after 2
minutes with no `lua_errors`; a hurt bot's `NearestHealth` answers a position; the probes above run;
the bench. Risk: medium.

Accepted when: no `A/`, `DEV/` or `IG/` file reads `entry.soldier`; each port method is one line;
`WT/monitors.lua` and the host call no `me:` method; nothing includes `trait_soldier.lua` but
`C/sv_port.lua`; the live checks pass.

### Steps 13a to 13d. The actions reach the player through `me.ent`

One file group a step, each shippable alone, loaded by `dev.reload`: the tree's actor is still the
port, whose `ent` is the player. In each file, `me:X (...)` of the port becomes the player's call on
`me.ent` or the class's, `InputController (me.ent):X (me.ent, ...)`, per step 12's table.

- **13a.** `C/actions/situation.lua`, `intention.lua`, `sniper.lua` (31 calls).
- **13b.** `carnage.lua`, `retreat.lua` (46).
- **13c.** `travel.lua` (50).
- **13d.** `objective.lua` (111).

`tests/fake_soldier.lua` gains `ent`, a fake player with a fake input controller answering the
homes, beside its present methods, so the moved and unmoved files both run. Tests adapted: those
over the moved files (`aiwar_soldier_behaviors`, `aiwar_carnage`, `aiwar_sniper`, `aiwar_koth`,
`aiwar_points`, `aiwar_arena`, `aiwar_freeform`, `aiwar_explore_job`, `wartactics_monitors`,
`fake_points.lua`). Check: `check_lua.sh war features`. Live: the live check; the bench. Risk:
low each.

Accepted when, for each: the step's files call no method of the port but through `me.ent`.

### Step 14. The tree's actor is the player; Wetsands' port is retired

- `C/init.lua`: the war's tree is inserted with the player as its actor; the class still makes
  NextSoldier's port (`CreateSoldierPort`) for its legs (`group_identity.Give`), and keeps
  answering there what its legs ask as the class does, each a line onto the class's method:
  `IsSeated`, `FindHealthKits`, `IsDisarmed`, `Repath` (which resets its planner until step 17),
  `Pin`, and the walker's `Steer` and its parts until step 17.
- `C/actions/*.lua`: `me.ent` → `me`, mechanical; the host's local function returns the actor.
- Deleted: `trait_soldier.lua`; every adapter method of step 12 the legs do not call.
- `tests/fake_soldier.lua` becomes `tests/fake_beachbot.lua`, the actor its fake player.

Tests deleted: `aiwar_soldier_trait_test.lua`. Adapted: the files on the fake (13a-d's),
`dev_reload_trait_test.lua` (its fixture becomes Sandcastle's `trait_teamplay`),
`aiwar_soldier_behaviors_test.lua:2095`, `nextsoldier_host_wetsands_test`, `aiwar_bot_class_test`,
`tests/suites.lua`. Check: `check_lua.sh war features nextsoldier addons tooling`. Live: ==by map
change==: a running tree keeps the actor it was inserted with
(`NS/lua/nextbot2/behavior/action.lua:333-343`) and `InputController` of the port is nil
(`NS/lua/nextbot2/player.lua:253`), so a reload would break every live bot; the live check; the
bench; ten minutes of a payload round in which a bot sits a cart and calls a medic.

Accepted when: `git grep -n trait_soldier` finds nothing outside `docs/`; no `C/actions/` file names
`me.ent`; for every enlisted bot a `lua_run` finds its legs' port's `IsSeated`, `#FindHealthKits`
and `IsDisarmed` equal to the class's answers, and a `LegsRepath` clears its route; `IG/bot_nav_bench`
passes; the bench passes.

### Step 14b. The squad's roles move into the legs

The operator: "squadmonitor and behavior will move into nextleg's responsibilities". After step 14,
because the legs' port is then the class's legs alone, and the method this step adds to it is one
more line onto the class, as step 14's overrides are; before step 12 it would land on the object
steps 12 to 14 take apart. Line numbers are today's: the war's actions' are in `entities/soldier/`,
which step 5 moves to `C/actions/`.

**What moves.** `WT/monitors.lua:98-133`: `SquadMonitor` (a passthrough picking a role by
`wartactics.squad.Kind (state.member)`) and its three roles, each a monitor containing
`ScenarioMonitor` whose `Update` changes to the role the member's place now names. `SquadLeader`
and `Solo` add nothing. `SquadMember` adds one query, `ThreatToKeep` (`:119-125`): its fire team's
elected leader's `enemy` (the roster field `BBotStrategyMonitor:Update` writes from the leader's own
`Enemy`, `intention.lua:161-162`), unless it is the leader; it ignores
`member.host`, which `LeaderOf` (`objective.lua:359-364`) honours. So the move is one answer and a
name in the stack, not a behaviour.

**What NextLegs has.** `NS/native/nextsoldier/src/nb_intention/main_nextlegs.rs`: a root with one
hook, `InitialContained`, keeping nothing. Under it `gib_behaviors`' `Legs` actions, which read only
their port's `Legs*` methods and their order (`LegsOrder ()`, whose `leader` is the order's own,
taken by the first member to take it, `group_identity.lua:292-304`, not the fire team's). No
squad kind is read anywhere in NextSoldier, and no port has a squad method: `nextsoldier.behavior`'s
`METHODS` and `nextsoldier.host` have none, and Wetsands' actions read `state.member` with
`wartactics.squad` directly (`objective.lua`, `situation.lua:37`, `travel.lua:178`). NextSoldier's
`nextsoldier.squad.behaviors.member` registers a main-stack `SquadMember` of its own (unused by
Wetsands): the name is taken in `action_registry` (`NS/lua/nextbot2/behavior/action.lua:56-67`).

**How the legs learn the kind and the leader: the legs' port.** Not `nextsoldier.host` (one per
mode, asked of no soldier), and not `wartactics.bridge` (it would put wartactics' actions in
NextSoldier's tree, and NextLegs would own the role in name only). The legs' port gains
`LegsSquad ()` → `kind` (`"leader"`, `"member"` or `"solo"`) and `leader` (the leader's player, nil
unless a member), beside `LegsOrder` and `LegsTeammates`: NextSoldier's stand-in
(`NS/lua/nextbots/player_nextsoldier/sv_legs.lua`) answers `"solo"`; `player_beachbot` answers
from `war:Member (ent)` by `wartactics.squad`'s `Kind` and `Leader`, which stay the one election.
The legs read the leader's enemy through the base (`GetEnemy` of the leader's input controller),
the same vision the roster field was written from. **Lua, not native:** the answer is roster
tables read each time it is asked; NextLegs in Rust would call back into Lua for it and gain
nothing.

**`ThreatToKeep` does not reach the vision from the legs today.** `engine.Query`
(`NS/native/src/engine/binding.rs:2065-2075`) asks the main tree's root alone (`behavior_of`,
`:1206-1232`), and the class pins what `intention:Query ("ThreatToKeep")` answers
(`C/init.lua`'s `LookAround`, `:206`); `soldier_next_contained` reaches the legs only for the
engine's own events and contextual queries (`ShouldAttack`, `ShouldHurry`, `ShouldRetreat`,
`ShouldPickUp`, `IsHindrance`). So `engine.Query` (NextBot2's, generic) asks an actor's legs' root
after its main tree's when the main tree gives no answer: a bot player's `soldier.group`, an NPC's
`npc_legs`. Main first keeps today's precedence: a chase's or a sniper's `ThreatToKeep`
(`travel.lua:350`, `sniper.lua:29-44`) is nearer the terminal than `SquadMember` was, and already
answers before it.

- `NS/native/src/engine/binding.rs`: `query` asks the legs' root after the main one; its doc says
  so. `nextbot2.engine.Query`'s reference page follows (`reference_check.py`).
- `NS/lua/nextsoldier/behavior/gib_behaviors.lua`: `LegsSquad`, one legs action between `NextLegs`
  and the order actions (its `InitialContainedAction` the first action `Give` was handed), answering
  `ThreatToKeep` when `me:LegsSquad ()` names it a member. No `Update`: a member made leader keeps
  its order action, where `SquadRole:Update`'s `ChangeTo` restarted the scenario's.
- `NS/lua/nextsoldier/behavior/group_identity.lua`: `InitialAction` roots `NextLegs` on `LegsSquad`.
- `NS/lua/nextbots/player_nextsoldier/sv_legs.lua`: the stand-in `LegsSquad`.
- `WT/monitors.lua`: `SquadRole`, the roles and `SquadMonitor` deleted; `TacticalMonitor` contains
  `ScenarioMonitor`; the tree's comment and `Build`'s answer follow. `WT/bridge.lua`: no
  `SquadMonitor` registered.
- `C/`: the legs' port's `LegsSquad`, a line onto the class's `SquadOf (me)`;
  `C/actions/intention.lua`'s `JOB_PATH` loses `SquadMonitor/(%a+)/`, and `JobOf`'s role is
  `wartactics.squad.Kind` of the member; `A/sv_report.lua:42` reads it so.

Tests deleted: the role cases of `wartactics_monitors_test` (`:103-106`, `:126-138`). Adapted:
`wartactics_bridge_test`, `aiwar_soldier_behaviors_test` (`:672-701`, `:794-805`, `JobOf` at
`:1901`, `:2052-2055`: the member's `ThreatToKeep` asked of the legs), `aiwar_koth_test:217-229`,
`nextsoldier_group_identity_test:9-38`, `nextsoldier_gib_behaviors_test`, `aiwar_bot_legs_test`,
`nextsoldier_native_open_test`. Check: `check_lua.sh nextsoldier war features addons`; `cargo fmt`,
`cargo clippy --workspace -- -D warnings`, `cargo test` in `NS/native`; the win64 build. Live:
==restarted server== (the binary; ask first); the live check; the bench; for every member with no
chase or sniper action, `nextbot2.engine.Query (bot, "ThreatToKeep")` equals its leader's
`GetEnemy` within a look, and `nb2_debug`'s TDBN shows `... ( ScenarioMonitor ...` with no
`SquadMonitor`, the legs' tree after ` | ` as `... ( LegsSquad ( NextLegs ) )`.

Accepted when: `git grep -n "SquadMonitor\|SquadLeader\|\"Solo\""` finds nothing in `WT/` or
`C/`; the live comparison holds for every member over ten minutes; the bench passes. Risk: medium.
`engine.Query` reaching the legs changes every Lua query asked of a bot, not this one: each
`QUERIES` name a `Legs` action answers (`gib_behaviors`, `squad/behaviors/*`) is listed and checked
before the step, `ShouldAttack` and `ShouldHurry` first (`C/init.lua:213,216` ask them). And
`wartactics.squad.Leader` writes `fireTeam.leader` as it elects: asked from the legs' port, it
runs at another moment of the tick than the monitor's `Update`.

### Step 15. Behaviour: N3, then `behavior.lua`

- NextSoldier: N3 in `base_nextbot_player.lua`; `player_nextsoldier`'s `GetRootAction` answers
  none and its `GetActor` its port for the legs. Tests adapted: `nextsoldier_player_test`,
  `nextsoldier_bot_player_test`, `nextbot2_player_nextbot_walker_test`.
- `C/behavior.lua`: `GetRootAction (me)` (enlisted: `Intention.InitialAction`, the
  `BeachBotMonitor`), `GetResponder (me)` (enlisted: its legs, `LegsAtEase`). `CreateEnlistment`
  keeps the entry and begins the intention through the base; `EndEnlistment` the same way.
  `entry.intention` keeps answering the director. `TreeJob` keeps pacing it.

Deleted: the class's `engine.Insert`, `engine.EndGroup`, `group_identity.Give`, `EngineBehaviorFor`
calls. Tests adapted: `aiwar_bot_class_test`, `aiwar_director_test`, `aiwar_soldier_folder_test`.
Check: `check_lua.sh nextsoldier war`. Live: by map change; the live check; the bench. Risk:
medium-high: a base change for every bot player class, and a tree inserted at the wrong moment of a
spawn is a bot that stands still.

Accepted when: `C/` calls no `engine.Insert`, `engine.End`, `engine.InsertGroup`, `engine.EndGroup`;
live, each bot's stack is `BeachBotMonitor > BBotStrategyMonitor > ...` within a second of each
spawn over ten minutes, its legs' stack beside it; `engine.Stack` empty between death and next life.

### Step 16. R3: the vision looks on its own

- `NS/native/` (`nb_vision`, the binding's `unsafe` module): a bot player's vision updates at its
  configured interval under a budget a tick shared by every vision, and queues `OnSight`,
  `OnLostSight`, `OnNewEnemy` to the bot's intention; the threat to keep is set when orders change.
- `C/vision.lua`: `Look` deleted. `A/sv_bots.lua`: `ScheduleLook` and `LookJob`'s sight half deleted.

Tests adapted: `aiwar_bot_class_test`, `aiwar_bot_threats_test`, `nextsoldier_vision_pacing_test`.
Check: `check_lua.sh nextsoldier war`; clippy. Live: restarted server; the live check; the bench;
the time from an enemy entering a bot's cone to its first shot (over `game_events`) inside step
15's range. Risk: medium-high: queued events must not reach a tree a reload or a death replaced.

Accepted when: no `vision:Look` call in Lua; no `looks` system in `calendar:Report ()`; the bench
passes; reaction times inside step 15's range.

### Step 17. Locomotion: N4, then `locomotion.lua`

==Riskiest step.== It replaces route planning tuned live over the last week with the base's kept move.

- An experiment first, `.workbench/experiments/beachbot-kept-move/`: **does a war bot on the
  base's kept move reach its goals as often, and stall as seldom, as on its own `PlanRoute`, at 8v8
  on ctf_2fort and pl_upward?** The step goes on only if it does; else N4 grows and the step waits.
- NextSoldier: N4.
- `C/locomotion.lua`: `GetPathSpec (me, route)` (today's `RouteSpec`; the class's one read of
  `WS.Feature ("npc")`), `GetDesiredSpeed (me)`, the off-mesh goal; `MoveTo` is the base's
  `FollowPath` with the class's straight walk and idle spread; a move's failure reaches the legs as
  `OnMoveToFailure`. The legs' port's `Repath` and `Pin` answer the kept move.

Deleted: `C/sv_port.lua` whole (what the legs' port still overrides moves to `C/init.lua`'s
`CreateSoldierPort`); the `plans` scheduler (`A/sv.lua:139`, `A/sv_bots.lua`'s `PLAN_SECONDS` and
`plans:Run`, `plans` in `battle_brawlers.FIELDS`). Tests adapted: `aiwar_bot_class_test`,
`aiwar_bot_legs_test`, `aiwar_controller_test`, `aiwar_director_test`. Check: `check_lua.sh
nextsoldier war`. Live: the live check on two maps; the bench; `ns_hazards_print` shows no area
newly forcing respawns. Risk: high.

Accepted when: the experiment's answer is in its README; `C/` holds no `sv_port.lua`, path search,
plan or route timer of its own; live at 8v8, over ten minutes a map, stranded deaths and stuck
recoveries no more than the experiment's baseline, and a bot fires while it walks.

### After these

Not in this plan: NextSoldier's `METHODS` losing the war's names, which only the legs' port then
answers; `gamemode/sv_next_soldiers.lua`; `includes/npc_manager/bot_steering.lua`; the retirement of
`includes/npc_manager/sv_blockers.lua` and `sv_routes.lua`; whatever §7 Q5 decides for medics.

## 7. The operator's answers (2026-12-18)

- **Q1. Is `npc_nextsoldier` still a body the war fields? No: drop the NPC body.** The war fields
  only `player_beachbot`; the actions move into `C/`; the soldier port is retired: ==Wetsands' port
  only==; NextSoldier's `nextsoldier.behavior.PORT` stays. (Steps 2, 5, 12 to 14.)
- **Q2. "Components": the engine's own, configured by the class.**
- **Q3. `unsafe` in R1 to R3: given, and before the locomotion step** (now step 17).
- **Q4. The NPC body:** "keep but do not maintain it any longer using the name
  npc_beach_combatant". (Step 3.)

Open product questions:

- **Q5. Medics.** The medic role came only from the NPCs' draft (`A/model.lua:111,892`, the
  vortigaunt's `FixedRole`); bot players are given roles by `PickRole`, which never yields it. With
  the NPCs gone, `ApplyHeal` (`A/sv_enlist.lua:398-431`), `MEDIC_KITS`, the doctrines' medic roles
  (`A/scenario/control_points.lua:289`, `ctf.lua:238`, `mvm.lua:180-197`) and MvM's `AttachMedic`
  are unreached: no change from today's default (bots), but a capability lost. (a) Drop medics and
  that code; (b) bot players take the role (a stance's count, or TF2's medic class). Recommended:
  (b) if MvM's medics matter, else (a); the plan leaves the code untouched until answered.
  **Answer (the operator, 2026-12-18): "these roles become player classes."** A role such as medic
  is what a bot player is, by its player class, not a war role handed out by `PickRole`. It needs a
  plan of its own; until then this plan leaves the medic code untouched.

- **Q6. One squad leader or two?** A fire team's leader is elected by `wartactics.squad.Leader`
  (pin, hero, then seniority); the legs' order has a leader of its own, the first member to take
  the order (`group_identity.lua:292`), which alone calls a fall-back and whom `LegsStayClose`
  follows. After step 14b both live in the legs. (a) Keep them apart (step 14b changes neither);
  (b) the order's leader is the fire team's. Recommended: (a) for step 14b, (b) as a step of its own
  if a fall-back called by a private while the elected leader advances is seen as wrong.
- **Q7. A member escorting a host** (`member.host`, `LeaderOf`'s first answer) keeps to its fire
  team leader's enemy today, not its host's. Step 14b keeps that; say if a member should keep to the
  host's enemy instead.

## 8. Judgment calls (technical, made here; revisit if wrong)

1. The NPC leaves first (step 2, after the checks are repaired): every later step otherwise keeps
   a second body in step, the folder cannot move while the NPC names `intention`, and the port
   cannot go while the NPC uses it.
2. The rename to `npc_beach_combatant` is a step of its own (3), after the war's removal: two map
   changes, but each step's diff says one thing, and the rename's caller list is shorter once the
   war's NPC code is gone.
3. The NPC's bridge (`ENT.directedIntention`) is kept, answering as for a soldier never enlisted,
   rather than removed: its body's locomotion reads it as it loads and the civilians reach its
   hooks, and the class is not to be improved (Q4).
4. Player-spawned soldier NPCs no longer join the war (`Consider` goes), and `ws_aiwar_trace` goes
   with the bridge's `Trace`, its only reader.
5. `A/profiles.lua` stays: the unmaintained NPC body reads it.
6. The whole folder moves to `C/actions/`, `doctrine` and `situation` included. The mount becomes `BB`.
7. Wetsands' port leaves in stages: homes and an adapter (12), the actions file by file through
   `me.ent` (13a-d, the adversary's split), then the actor swap (14), which is mechanical. The
   adapter is a deliberate short-lived wrapper, deleted in 14.
8. One port is left, NextSoldier's, which the class makes for its legs and overrides where its
   legs must hear the class (step 14), since one object was both the tree's actor and the legs'
   port and the stand-ins would answer otherwise.
9. The monitors and the host reach the player through the host, by one function that steps 12 to
   14 change in one place, so the actor swap does not break `HealthShare` or `NearestHealth`.
10. The bench gate is a before-and-after on one map and instance, which can fail; the old 181-261
    range spanned 40% and mixed conditions.
11. R1 and R2 come right after the body step; R3 after N3.
12. The stranded sweep (step 4) is a bug fix without a test first: the rule wants one, the standing
    rule forbids new tests; a snapshot breakpoint stands in. Revisit when tests are written again.
13. With no new tests, N1 to N4 and R1 to R3 are held by adapted cases and the live checks only.

Objections not taken: none rejected. Two settled by reading: the in-game runner catches a check's
error (`xpcall`, `.workbench/experiments/ingame/ingame/*.lua:269`), so step 1's broken checks fail
rather than abort; whether a stance can make `PickRole` yield a medic is left to Q5.

## 9. What could break

- **The hostages and the bomb carrier.** Steps 2 and 3 change their base; steps 2 and 3 run the
  hostage map and the ctfbot probe.
- **Saved scenarios.** One with NPC soldiers is skipped with a note (step 2); one not re-saved
  loads with fewer soldiers.
- **Renamed modules and classes.** Steps 3 and 5 load by map change; a reader missed fails at load.
- **The actor swap.** Step 14 loads by map change; anything still asking the port's methods of the
  player fails at once, which the 5-second `lua_errors` read catches.
- **The legs' answers.** A legs override missed in step 14 falls to NextSoldier's stand-in silently
  (a seated bot told it is not); step 14's comparison checks the ones known.
- **Spawn order.** `Reset` runs before enlistment: steps 7 and 15 depend on what is known then.
- **The binary.** R1 to R3 read engine memory under `unsafe`; each needs a restart of the shared
  server (ask).
- **The shared dispatch.** A kept move and a look share one dispatch (step 17): a bot may hold fire
  up to 0.2 s after a move settles.

## 10. Handoff (2026-12-18, paused for a cloud session)

Done and pushed: step 0 (superproject `2cc67f05`, sandcastle `1afd7a0`, NextSoldier pin `52bbd06`).
The dev server (instance 1, ctf_2fort) runs the new win64 binaries; an 8v8 war was left running for
the operator's `nb2_debug` checks. Step 0's formal live check waits on step 1 (the in-game checks
index the roster's `true`).

Asked of the operator after §7 and not yet started (no code, no plan text yet):

- ==Written as step 14b (2026-12-18); §7 Q6, Q7 open. The question's premise below is wrong:
  `engine.Query` asks the main tree alone, so the step makes it ask the legs after.==
  **SquadMonitor moves into NextLegs (operator: "squadmonitor and behavior will move into nextleg's
  responsibilities").** `wartactics.monitors`' `SquadMonitor` and its roles (`SquadLeader`,
  `SquadMember`, `Solo`) leave the main tree, `TacticalMonitor` containing `ScenarioMonitor`
  directly; NextLegs takes the role kept by the member's place in its squad
  (`wartactics.squad.Kind`) and `SquadMember:ThreatToKeep` (a member keeps to its leader's enemy).
  To settle: how NextLegs (NextSoldier, which reads no wartactics) learns a squad's kind and leader
  (the soldier port, `nextsoldier.host` or `wartactics.bridge`); Lua or native; that the legs'
  tree answering `ThreatToKeep` reaches the vision (the engine asks the main tree, then the legs':
  `soldier_next_contained`, `NS/native/src/nb_intention/main_nextbotplayer.rs`); its place among
  steps 12 to 14. Needs a step written here first.
- ==Done: NextSoldier fd47bfa.== **nb2_debug draws a bot player's two trees as one.** `DebugNpc`
  (`NS/lua/nextbot2/behavior/action.lua:254-264`) appends the legs' frames to the main tree's, both
  at depth 1, so the notation (`NS/lua/nextbot2/debug/model.lua`'s `ActiveLevels`, `Obn`, `Tdbn`)
  reads `NextLegs` as buried under `BeachBotMonitor` and shows `NextLegs<BeachBotMonitor> ( ... )`.
  The engine answers the main tree first; the legs' tree should show as a root of its own, after it.
- ==Done: NextSoldier ae10694, Sandcastle d4d85f7 (the relay removed).== **NPCs' vision tells the
  engine nothing (operator chose a Rust fix, `unsafe` allowed for it).**
  NextBot2's NPC `IVision` (`NS/native/src/nb_vision/nextbot_vision.rs`, events from `known.rs`)
  replaces the stock `UpdateKnownEntities`, so on a sight change it neither calls
  `INextBot::OnSight` / `OnLostSight` (an action's `OnSight` never fires on an NPC) nor prints
  `nb_debug VISION`'s "caught sight of" / "Lost sight of" with its overlay line
  (`source-sdk-2013/game/server/nextbot/nextbotvisioninterface.cpp:185-200, 300-315`). Lua's
  `Tell` (`NS/lua/entities/base_nextbot2/vision/sv_vision.lua:519`) only calls the entity's hooks.
  Fix in Rust at the look, keeping the Lua queue; check no Lua relays `OnSight` already. Every
  `unsafe` block listed for the operator's review; no new tests.
- ==Done: NextSoldier 959947e, b8b022b.== **`nb_debug LOOK_AT` prints nothing for either actor (same
  allowance).** NextBot2's Rust head aim
  (`NS/native/src/nb_body/`, a bot player's `soldier_upkeep`) replaces `PlayerBody::Upkeep` and
  `AimHeadTowards`, whose `IsDebugging (NEXTBOT_LOOK_AT)` blocks print the accepted and rejected
  looks and draw the lines and crosses (`.../player/nextbotplayerbody.cpp:164-245, 358-565`). Give
  both actors the same output at the matching decisions; list what has no equivalent. A separate
  commit, reusing the vision fix's debug helpers.

Each native change needs a win64 build (`cargo xwin build --release --workspace --target
x86_64-pc-windows-msvc` in `NS/native`) and a restart of the shared dev server, which the operator
approves.
