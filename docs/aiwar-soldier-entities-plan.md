# The AI war's soldiers as entities: plan

Status: approved 2026-12-09 (PR #38). Slice 1 is built, tested over fakes
(§3.3) and checked live (§3.2.6, 2026-12-12). Slice 2 is built and checked
live (§4.1, 2026-12-13). Slice 3 is planned (§4.2); slices 4 and 5 are
sketched, their open questions decided (§5).

The goal, in the operator's words: "begin the delicate process of migrating wet
sands out of the feature-controller architecture into more standard gmod
structures and organizational patterns. Beginning with AI War, I want to express
bot behavior as an entity and nextbot architecture instead of as gamemode glue or
controller code."

Paths below are under `addons/sandcastle/gamemodes/wetsands/` unless they start
with `tests/`, `docs/` or `addons/`. `A/` is `gamemode/features/aiwar/`.

## 0. Decisions (2026-12-08)

- **The AI war is not a game mode.** The operator: "game rules are for gamemodes
  like payload or capture the flag, not aiwar. ai war is a non-gameplay related
  item which orchestrates the combat of ai actor. the actors engage with gameplay
  and by extension gamerules using wet sand's custom behavior code." So the war
  does not become a `gamerules/game_*.lua` class. It is an orchestrator: it keeps
  the roster, squads, lanes, rooms and intel, and it hands soldiers their orders.
  The soldiers are the ones that take part in the game.
- **Behaviours move into the soldier.** This supersedes
  `docs/nextsoldier-behaviours-plan.md`'s 2026-10-27 decision ("war uses
  nextsoldier and owns the behaviors"). The war's behaviours
  (`A/nextsoldier/behaviors.lua` and its siblings) become the soldier's own, as in
  Club Random ("AI lives in its entity"). They stay registered by name in
  `action_registry`, so the scenarios' seam (`wartactics.scenarios`,
  `wartactics.bridge`) does not change.
- **The first slice is the bot player class** (§3). Bot players are the default
  actor (`ns_soldiers_actor bot`), so they are the soldiers that actually play,
  and they are where the per-tick cost is (`docs/aiwar-components-plan.md`).

## 1. Where it stands (measured 2026-12-08)

- `A/` holds about 17,000 lines. `A/sv.lua` loads 30 parts onto one `Controller`.
- A soldier has one of two bodies, and each has its own implementation of the
  soldier port (`nextsoldier.behavior.PORT`):
  - **Bot players.** `Controller:AddBot` (`A/sv_bot_quota.lua`) creates them bare
    with `player.CreateNextBot2(name)`. `BotSoldier` (`A/sv_bot_soldier.lua`,
    592 lines; its walking is `A/sv_bot_walk.lua`; `A/nextsoldier/legs.lua` and
    `threats.lua` add methods to it) is their port. Global hooks in
    `A/sv_bots.lua` drive each bot from outside: `StartCommand`, `PlayerSpawn`,
    `PlayerHurt`, `PlayerDeath` and `PlayerDisconnected`.
  - **NPCs.** `entities/entities/npc_nextsoldier.lua` is a 71-line shell whose
    behaviour `WS.WarSoldier (ENT)` patches in. `Soldier` (`A/sv_soldier.lua`) is
    its port. That file's comments still say "DrGBase"; they predate
    `base_nextsoldier`.
- Each soldier's state belongs to the controller:
  `Controller.soldiers[ent] = { soldier = port, npc = games.npc.nextbot Npc, speaker }`.
- NextBot2's player classes (`nextbot2.player.Register`, `Create`, `Attach`,
  `base_nextbot_player`, with `nextbot_walker` as the worked example) give a bot
  player the same interface an ENT gives a NextBot. The war doesn't use them.
  `addons/nextsoldier/docs/ARCHITECTURE.md` §1.1 ("What still drives bot players
  by hand") already lists what the war's bots would need to adopt them: a class
  whose root contains the war's tree, whose `Legs` are `group_identity`'s, whose
  user command is `Drive`'s, and whose `OnSpawn`, `OnKilled` and `OnInjured`
  replace the war's `PlayerSpawn`, `PlayerDeath` and `PlayerHurt` hooks.
- The soldier ports reach the war through a narrow seam: about 15 calls on the
  controller (`doors`, `carts`, `TeamOf`, `SetupZone`, `KitReachable`, `Gesture`,
  `CallMedicLine`, `AnnounceStance`, `AnnounceLine`, `war`, `plans`). The rest of
  what they read from `Map` is constants (`WALK_*`, `RED`, `BLUE`) and pure
  helpers (`Point`, `ToVector`, `IsDoor`, `DoorOpenable`, `OnFloor`,
  `PassThrough`, `Masks`).

## 2. Objections and risks, before anything moves

1. **No CLuaNextBotPlayer has run on a live server** (`ARCHITECTURE.md` §1.1:
   "The Lua is tested over fakes"). Slice 1 is that machinery's first live run,
   carrying 31 bots at 16v16. Two things are inferred rather than measured: the
   binary's component slots (`layout.rs`'s inferred locomotion slot) and the
   class hooks' timing against the gamemode's own spawn setup. Expect at least
   one engine-level surprise, and budget for it.
2. ~~**The tree's shape changes.**~~ Answered by §3.2.1: it does not. On a bot
   player the inserted action *is* the root, and `Insert` replaces a root that
   `engine.End` has ended (`native/src/engine/binding.rs`'s `insert`). So the
   class inserts no root of its own, and the war goes on inserting each life's
   tree as before.
3. **Moving code without moving ownership only renames it.** If the controller's
   code moves into a class file but the state stays in `Controller.soldiers[ply]`,
   nothing has changed. Slice 1 counts as done only when the bot holds its own
   state and the global hooks are gone.
4. **The war's budget is war-wide and has to stay that way.** Looks are jobs on
   the war's `list.calendar`, so a wave enlisted in one tick is spread across
   ticks (`CALENDAR_SECONDS`, measured at 16v16). The class exposes its look; the
   orchestrator's calendar still decides when it runs. No bot gets a `Think` of
   its own.
5. **Method names can collide.** `nextbot2.player.Attach` copies class methods
   into the player's entity table, and GMod finds Player and Entity meta methods
   before the entity table. A port method named like an engine method would be
   shadowed without any error. In slice 1 the soldier port stays an object the
   class owns (`self.state.soldier`), not methods merged into `PLAYER`. A test
   guards the class's own names (§3.1).
6. **Live reload gets worse unless it is designed in.** The controller keeps its
   state across a reload (`Adopt`). A re-registered NextBot2 class reaches only
   bots created afterwards (`nextbot2.player.Register`'s comment), because
   `Attach` copies methods into each live bot. Slice 1 has to re-attach live bots
   of the class when its file is reloaded, or `dev.reload` stops working for the
   war's bots.
7. **Two drivers for the keys.** A driven bot's keys are made natively
   (`nextbot2.engine.Drive`, its orders sent by `SendOrders`); an undriven bot's
   come from `Controller:Drive`. `bot_mimic` has to bypass both. The class's
   `StartCommand` keeps all three cases exactly as `A/sv_bots.lua`'s hook has
   them.
8. **The NPC actor has not been the default since 2026-10-28** (`dbf8444c`: "the
   AI war's soldiers are bot players by default"). Slice 2 preserves the NPC
   soldier's behaviour, but no recent live run shows what that behaviour is.
   Measure it first (§4.1.2, step 0). If the NPC war is broken on ctf_2fort
   before anything moves, the slice cannot tell a regression from the old state,
   and the operator decides what to do (§5).
9. **`WS.WarSoldier` has three users, not one.** `npc_ctfbot` and Wetsands'
   `npc_civilian` (the hostage) install it too (`entities/entities/npc_ctfbot.lua:24`,
   `npc_civilian.lua:36`). Once the code is `npc_nextsoldier`'s, they derive from
   it (§4.1, judgment call 1). Moving them under it can break them in three ways:
   - Both capture a war-soldier method at load
     (`local SoldierInitialize = ENT.CustomInitialize`). Once the method lives
     on the base, the capture is nil.
   - `baseclass.Get` called at a file's top sets `ENT.Base` as the file loads.
     `1024aea9` made squad followers soldiers by accident that way.
   - `npc_civilian`'s `self.BaseClass.OnInjured` has one more level under it.
   The tests hold each case (§4.1.1).
10. **The NPC port and the bot port are one class family.** `BotSoldier`
    (`A/sv_bot_soldier.lua:83`) derives from `Soldier` and inherits 34 of its
    methods: routes, cover, kits, gadgets, health kits, seats, door watch, `Move`.
    If the whole of `A/sv_soldier.lua` moved into the entity, the bot port would
    inherit from an entity file. Only the 24 methods the bot overrides move
    (§4.1.2, step 3). The shared half stays in `A/sv_soldier.lua` until slice 3
    makes it `trait_soldier`. A test computes both sets, so a method the bot
    still inherits cannot move by mistake.
11. **A dead soldier's discharge moves later.** Today the war discharges an NPC
    from its own `OnNPCKilled` hook (`A/sv_enlist.lua:506`). That hook runs in no
    fixed order among the war's other `OnNPCKilled` hooks (hazards, speech,
    intel, gestures, marks, bots), so some of them may find the entry already
    gone. After the move, the entity discharges itself in `OnDeath`, which
    `base_nextbot2`'s `OnKilled` calls after `hook.Run ("OnNPCKilled")`
    (`addons/nextsoldier/lua/entities/base_nextbot2/init.lua:279`). Every hook
    then sees the entry. The order is now fixed rather than preserved, and the
    test says so.
12. **The entity still loads the war's models on every map.** `npc_nextsoldier`'s
    top level reads `features.aiwar.profiles` to precache models in both realms.
    `WS.WarSoldier` requires `includes.ragdoll`, `includes.voices`, the HL2 path
    and `features.aiwar.arms` as the entity registers. Both stay as they are, so
    the folder cannot join `tests/entity_ownership_test.lua`'s `CONVERTED` list,
    whose "nothing loaded at top level" check it would fail. Making the loads lazy
    would move the precache to first spawn, which brings back the hitch it exists
    to prevent. That change is left out.

13. **Copies replace inheritance in the port classes.** Today a method added
    to `Controller.Soldier` reaches both ports through `__index`. After slice 3,
    each port class holds its own copy of the shared half, made when its file
    runs. Anything that patches a shared method on one class at runtime reaches
    only that class. This includes `aiwar_tick_probe`, which wraps
    `controller.BotSoldier`'s methods to time them and will now time the shared
    ones too. The tests check that the port classes have no metatable (§4.2.1),
    and the live check compares probe numbers like with like (§4.2.2, step 5).
14. **The bot class would load the war's models on every map.** NextBot2's
    folder scan loads `ws_bot_soldier` at `Initialize`, on every map. A trait
    that required `features.nbdebug.model` or `features.aiwar.punt` at its top
    level would load them with it, and undo §3.3's "a map with no war loads
    none of them". The trait reads them on first use, and a test holds the
    top level to no `features.*` require (§4.2.1).
15. **`dev.reload` refuses the trait's file.** `sv_reload.lua`'s `Classify`
    treats any `gamemode/includes/*.lua` outside a namespace folder as a root
    file (`:184`). A trait that cannot be reloaded live makes the shared half
    worse to work on than the controller part it replaces. Slice 3 adds a
    `trait` kind (§4.2.2, step 4).
16. **Two forms of `Apply`.** An entity's methods take `self` as the entity. A
    brain's take `self` as the brain and `me` as the player. If one form is
    applied to the wrong holder, the entry is kept on the wrong table, with no
    error until the war reads it back. `Apply` and `ApplyBrain` are separate
    names, and the tests make a round trip through each one on its own kind of
    holder.

## 3. Slice 1: the war's bot player as a class

A NextBot2 player class, `ws_bot_soldier` (the name is provisional), in
`entities/nextbots/ws_bot_soldier/init.lua`: NextBot2's `nextbots/` folder, a
sibling of `entities/entities/`. It is not an entity folder. A class there is a
bot's brain, the `BOT` table its file fills. Each bot gets one brain instance
(`nextbot2.player.Brain(ply)`), and every method takes the player as `me`.
A `player_manager` class in `player_class/` still says *what* the player is in
the game (its role, model and loadout); the brain says *who* drives it.
The folder holds single-file classes (`<class>.lua`) and folder classes
(`<class>/init.lua` and what it includes). Both are server-side only: clients
simulate no bot's brain, so NextBot2 sends nothing of a class, and
`nextbot2.player` itself loads on the server alone. A class that wants
something drawn on clients sends its own files from its `init.lua`.
NextBot2 loads every root's classes by a folder scan at
`Initialize`, in this order: the addons' `lua/nextbots/`, then each gamemode's
from base to derived (`nextbot2.player.LoadFolders`, `Roots`, `LoadClass`), on the server.
This is the one exception to the "never a folder scan" rule, kept for GMod's own
entity convention. `dev.reload` reloads a class with its `nextbot` kind.

*(Revised after slice 1 was first built in `gamemode/player_class/bot_soldier.lua`,
with the class's methods copied onto the player. The user corrected both: the
class goes in the brain, not the player, and it lives in its own folder.)*

### 3.1 Tests first (each seen failing)

- `tests/aiwar_bot_class_test.lua`:
  - `AddBot` creates a bot of the class: `nextbot2.player.Of(bot)` names it.
  - Hurt: the attacker is noticed (`vision:Hurt`), and the orders hear
    `OnInjured`, through the class's `OnInjured` with no `PlayerHurt` hook.
  - Killed: the war hears `Fallen` and discharges the bot, through `OnKilled`.
  - Spawned: the bot is enlisted on the next tick, after the gamemode's own spawn
    setup, through `OnSpawn`.
  - `bot_mimic`, driven and undriven: each case's `StartCommand` leaves the same
    keys the hook left before.
  - None of the class's own method names is a Player or Entity meta method's.
- `aiwar_bot_soldier_test`, `aiwar_bot_legs_test`, `aiwar_bot_threats_test`,
  `aiwar_soldier_contract_test` and `aiwar_controller_test` stay green unchanged.
  If one has to change, say why in the commit.

### 3.2 Steps (each one commit, behaviour preserved)

1. **Verify the tree under a root, on the binary, before writing the class.**
   Done, from the engine's source (no dev server was reachable): on a bot player
   `engine.Insert` sets the action as the Behavior's root, and refuses a second
   only while the first runs; once `engine.End` has ended it, the next replaces
   it. So the class has no root (`RootAction` returns none, which
   `base_nextbot_player` now allows) and the war's End/Insert each life, which
   ran live on ctf_2fort, stands unchanged.
2. **Register the class** on `base_nextbot_player`. Its root derives from
   `NextBotPlayer`: at ease until the bot is enlisted, then the life's orders
   tree (step 1's mechanism). `Legs` are `group_identity`'s `LegsAtEase`.
   `Actor(kind)` returns nil for all three kinds, which leaves the components the
   engine's own, as today. `StartCommand` is the body of the `StartCommand` hook,
   and `OnSpawn`, `OnInjured` and `OnKilled` are the bodies of the `PlayerSpawn`,
   `PlayerHurt` and `PlayerDeath` hooks' per-bot branches.
3. **`AddBot` creates bots with `nextbot2.player.Create`.** `Controller.bots` is
   replaced by `nextbot2.player.Of(ply) == CLASS`. Remove the per-bot hooks.
   `ForgetFighter` (every bot forgets a dead enemy) stays the orchestrator's: it
   spans all the bots.
4. **The bot owns its state.** Its port and orders move to `ply.state.soldier`
   and `ply.state.orders`. `Controller.soldiers[ply]` keeps only the roster entry
   (member, squad). NPC soldiers keep their controller entry until slice 2.
   `Enlist`, `Discharge`, `LookJob` and `TellSight` read the bot's state.
5. **Reload.** When `bot_soldier.lua` runs again, it re-attaches the live bots of
   its class.
6. **Live check** on the dev server, ctf_2fort 8v8
   (`docs/nextsoldier-engine-behaviors.md`'s run). Also check, there, that none
   of the class's own method names is one of GMod's (`FindMetaTable
   ("Player")`, `FindMetaTable ("Entity")`), which no list here can show
   offline. Pass means: 66.7 ticks a second held; deaths and respawns with no
   new `lua_errors`; the nb2 debug layer shows each bot's stack; and
   `dev.reload` of the class reaches the live bots. No 16v16 run: the war's
   tactical soldiers cannot play 16v16 on the dev server (pl_upward's 15v15
   was too much for it), so `docs/aiwar-components-plan.md`'s baseline is not
   a measure for this slice; 16v16 can only be simulated on lighter bot
   players. Live checks keep to 16 bots, never over 24.

   Run 2026-12-12, passed: 16 bots of the class, all enlisted; 66.5 ticks a
   second; in about three minutes 9 deaths and 6 respawns, 14 of 16 moved off
   their spawn, no new `lua_errors`; every bot's stack from `WarSoldier` down;
   no method name shared with GMod's; `dev.reload` of the class kept each
   live bot's brain and enlistment and gave it the new class.
   `aiwar_tick_probe` now times the bots where their work lives
   (`nextbot2.player`'s hooks and the class's methods), not the removed
   `StartCommand/ws_aiwar_bots`.

**Done when** `A/sv_bots.lua` has no per-bot hook, the quota's bots are created
from the class, each bot holds its own state, and §3.1 and §3.2.6 pass.

### 3.3 What was built (2026-12-09)

- **nextbot2.player** (`addons/nextsoldier`): a class whose `RootAction` returns
  none inserts no root. `OnHurt` (from `PlayerHurt`) and `OnDied` (from
  `PlayerDeath`) tell a bot what the game has done. `OnInjured`
  (`EntityTakeDamage`) and `OnKilled` (`DoPlayerDeath`) come too early for the
  war: the first hears damage the game may refuse, and the second would discharge
  a bot before `sv_hazards.lua`'s own `PlayerDeath` hook reads its entry.
  `Refresh(name)` takes a re-registered class's methods into its live bots (§2.6).
- **`ws_bot_soldier`**, `entities/nextbots/ws_bot_soldier/init.lua`, loaded by
  NextBot2's folder scan.
  The quota creates bots of it. It took over `A/sv_bots.lua`'s per-bot hooks and
  per-bot code (`StartCommand`, the spawn, hurt and death branches, `Look`,
  `Arm`, `AimLift`, `SendOrders`, `FeelAhead`, `TellSight`, `Drive`), now
  `StartCommand`, `OnSpawn`, `OnHurt`, `OnDied`, `LookAround`, `ArmFor`,
  `AimLiftAt`, `SendDriveOrders`, `FeelAhead`, `TellSight` and `DriveKeys`. The
  war's feature models it reads are required on first use, so a map with no war
  loads none of them.
- **Step 4, in part.** The war hands a bot its entry as it enlists it
  (`Enlisted`) and takes it back on discharge (`Discharged`), and the bot reads
  only its own. `Controller.soldiers[ply]` still points to the same entry, so
  the roster and the bot share it. Cutting the roster down to the member alone
  touches every part that reads `entry.soldier` for NPCs and bots alike; it
  waits for slice 2, when the NPC's entry moves as well.
- **Kept by the war**, because they span the bots: enlisting, the looks as
  calendar jobs (`LookJob` calls `LookAround`), how far each place sees
  (`ReadyDistance`), `ForgetFighter`, the quota and its roster
  (`Controller.bots`), and `Controller.Map`, which the class reads for doors.
- **Tests.** `tests/aiwar_bot_class_test.lua` (new) and
  `tests/nextsoldier_player_test.lua` (its new cases). The war, nextsoldier and
  tooling groups pass, apart from four tooling failures that are on the base as
  well (`cfg_defaults`, `hook_names` over `cl_friendly_id.lua`, and Sandcastle's
  `cl_init.lua`, which LuaJIT cannot compile).

## 4. Later slices (sketch, to be planned when reached)

2. **`npc_nextsoldier` as a folder entity**: planned in §4.1.
3. **A soldier trait**: planned in §4.2.
4. **The behaviours move into the soldier**: `A/nextsoldier/behaviors.lua`
   (2,416 lines), `legs.lua`, `threats.lua` and `sniper.lua`, still registered by
   name. Mark `docs/nextsoldier-behaviours-plan.md` superseded.
5. **The orchestrator stands on its own.** `A/` loses its per-soldier parts
   (`sv_bots.lua`'s per-bot half, `sv_bot_soldier.lua`, `sv_bot_walk.lua`,
   `sv_soldier.lua`, and possibly `sv_gestures.lua` and `sv_responserules.lua`)
   and answers soldiers through a port in place of the 15 controller calls of §1.

### 4.1 Slice 2: `npc_nextsoldier` as a folder entity

The NPC soldier gets what the bot class got in slice 1. It holds the code that
`WS.WarSoldier (ENT)` installs today, its own half of the soldier port, its
entry, and its death. All of it lives in a folder entity,
`entities/entities/npc_nextsoldier/`.

The layout is Club Random's `npc_civilian`
(`~/Repositories/clubrandom/gamemodes/clubrandom/entities/entities/npc_civilian/`).
From it the slice takes:

- `init.lua`, `shared.lua` and `cl_init.lua` at the top of the folder;
- one folder per NextBot component (`behavior/`, `body/`, `vision/`,
  `locomotion/`), each file named for its realm (`sv_`, `cl_`, `sh_`);
- `init.lua` including the parts in order, the earlier parts publishing what
  the later ones read on `ENT` (its `ENT.citizenModel`, `ENT.citizenBehavior`,
  `init.lua:40`);
- the base reached as it is called (its `Base ()`, `init.lua:51`), never at
  load.

The folder follows `docs/entity-ownership-plan.md` §1.1 for what goes in each
top-level file. `dev.reload` already reloads folder entities
(`addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua:127`), and
`T.LoadEntity` loads them in tests (`tests/harness.lua:198`).

History searched for this slice:

- "Why is the war soldier's behaviour installed by WS.WarSoldier on three
  entities?" `696714f6` (the war leaves DrGBase: `WS.DrgSoldier` became
  `WS.WarSoldier` on `base_nextsoldier` alone) and `56fec52b` (`npc_nextsoldier`,
  one class with profiles, as TF2's CTFBot). Neither rules out a class
  hierarchy.
- "Where does an NPC soldier's state live?" `1024aea9` (`baseclass.Get` at load
  sets `ENT.Base`) and `docs/entity-ownership-plan.md` (state on `self`).
- "Why does the bot port extend the NPC port?" `229d76d7` (the bot port is the
  NPC port "where the two agree") and `a1006fac` (`nextsoldier.behavior.PORT`).

None of these constrains the slice beyond risks 9 to 11 in §2.

**The folder.** "From" names where the code is today. Every method moves word
for word, apart from the comments that still say DrGBase.

| File | What | From |
|---|---|---|
| `shared.lua` | `ENT.Base = "base_nextsoldier"`, `Type`, `PrintName`, `Category`, `Spawnable`, `NextBotDefaults`, `ENT.NSPlayer = true`, `KindModels`, the precache | `npc_nextsoldier.lua:1-46`; `WS.WarSoldier`'s first line |
| `cl_init.lua` | `include ("shared.lua")` alone | (new: clients need the precache and `NSPlayer`) |
| `init.lua` | `AddCSLuaFile`s, includes in order (`behavior/sv_orders.lua`, `body/sv_body.lua`, `vision/sv_vision.lua`, `locomotion/sv_locomotion.lua`, `sv_port.lua`). Also `Profile`, `OnProfile`, `CustomInitialize`, `OnDeath` (the war's half first, then today's body), and the new `SoldierPort`, `Enlisted`, `Discharged` and `Enlistment` (below) | `npc_nextsoldier.lua:48-69`; `sh_war_soldier.lua`'s `CustomInitialize`, `OnDeath` |
| `behavior/sv_orders.lua` | The bridge to the orders, `Trace`, `Show`, `Ask`, `Answered` and `Tell`, published to the later parts as `ENT.warOrders`. `OnRangeAttack`, `OnMeleeAttack`, `OnTakeDamage`, `ShouldRun` | `sh_war_soldier.lua:44-56, 367-452, 529-537` |
| `body/sv_body.lua` | Voice (`Say`, `TakeVoice`, `PainFeedback`), steps (`PlayStep`, `Gear`, `CustomThink`), `OnAnimEvent`, `OnLandOnGround`, `NoticeNoise`, arms (`ArmFor`, `OnWeaponChange`, `WarKit`), `OnTraceAttack`, stance and animation (`TakeStance`, `PlaysJump`, `OnUpdateAnimation`), `OnDealtDamage`, deaths (`ClientRagdoll`, `CannedDeath`, `BurstDeath`) | `sh_war_soldier.lua` |
| `vision/sv_vision.lua` | `OnSpotted`, `OnLost`, `OnNewEnemy`, `OnLastEnemy` | `sh_war_soldier.lua:454-470` |
| `locomotion/sv_locomotion.lua` | Its `LocomotionDefaults` (`ClimbLedges`, `ClimbLedgesMaxHeight`, `DeathDropHeight`), the rappel (`OnLeaveGround`, `RappelBegin`, `RappelRun`, `RappelEnd`, `Rappel`), steering (`SteerSelf`, `ShowHeldPath`, `HoldFeet`, `OnIdle`, `OnChaseEnemy`, `OnAvoidEnemy`, `OnIdleEnemy`), `OnNavAreaChanged`, `GetGroundEntity`, `RepathNow`, `GetPathGenerator`, `NativePathSpec`, `OnComputePath` | `sh_war_soldier.lua` |
| `sv_port.lua` | The NPC's half of the soldier port, made by `SoldierPort`: the 24 methods the bot port overrides (`New`, `LookAt`, `HoldStill`, `Scope`, `Sit`, `IsAlive`, `DoorToOpen`, `HasEnemy`, `CanWalkTo`, `PlansRoutes`, `MoveTo`, `Watch`, `Release`, `Sweep`, `Blocker`, `Heading`, `Hop`, `Repath`, `Enemy`, `BlockerKind`, `EnemyHealth`, `EnemyPosition`, `Pose`, `Unpose`) and the constants only they use (`HOP_*`, `SEATS_PER_CART`, `SEAT_*`, `CartParts`) | `A/sv_soldier.lua` |

The port goes at the folder's root rather than in `behavior/`. The port is how
the orders reach this body. It is not a behaviour, and `behavior/` stays clear
for slice 4's open question (§5). `behavior/` holds only the bridge
(`sv_orders.lua`), which is the entity's side of the orders.

`Sit` reads the convar `ws_aiwar_sitting_enabled` with `GetConVar` when called.
The convar is still created by `A/sv_soldier.lua`, where the war's
`StandSeated` callback watches it.

`A/sv_soldier.lua` keeps the shared half of the port: the 34 methods the bot
inherits, `ARRIVED`, `DOOR_*` and the sitting convar. It returns `Soldier,
ARRIVED` as before, and `Controller.Soldier` (`A/sv.lua:176`) still names it.
`A/sv_gadgets.lua` still extends it. Its header and comments no longer say
DrGBase.

**The entity's new methods** (server only, on `npc_nextsoldier` alone, never on
`base_nextsoldier`):

- `ENT:SoldierPort (controller, team)` returns a new port, `{ ent = self,
  controller, team, ticket = 0, relations = {} }`, the fields `Soldier.New` sets
  today. Its class is `sv_port.lua`'s table, whose `__index` falls through to
  `controller.Soldier`. That link is set again on every call, so a reload of
  the feature reaches the next enlistment. The port stays an object the entity
  holds, not methods merged into `ENT`: the port's `LookAt`, `HoldStill` and
  `Hop` take other arguments than the entity's methods of the same names (§2.5).
- `ENT:Enlisted (entry)`, `ENT:Discharged ()` and `ENT:Enlistment ()` keep the
  war's entry in `self.state.enlisted` (`base_nextbot2`'s per-bot table,
  `init.lua:152`). They mirror `ws_bot_soldier`'s methods of the same names
  (`entities/nextbots/ws_bot_soldier/init.lua:70-72`).

**Controller calls that change** (of §1's seam and the controller's own):

| Call | Where | Change |
|---|---|---|
| `Controller:Enlist`, NPC branch | `A/sv_enlist.lua:56-77` | `self.Soldier.New (ent, self, team)` becomes `ent:SoldierPort (self, team)`; `ent.Brain = entry.npc` becomes `ent:Enlisted (entry)` (step 4) |
| `Controller:Discharge` | `A/sv_enlist.lua:238` | `ent.Brain = nil` becomes `ent:Discharged ()` for a non-player (step 4) |
| `OnNPCKilled` hook `ws_aiwar` | `A/sv_enlist.lua:506` | Removed. The entity's `OnDeath` calls `War ():Fallen (self, attacker)`, then `War ():Discharge (self)`, as `ws_bot_soldier`'s `OnDied` does (step 5) |
| `Controller.Soldier` | `A/sv.lua:176` | Now the shared half alone (step 3) |
| `TeamOf`, `AnnounceStance`, `cartEntities`, `seats`, `soldiers [x]` | read by the moved `BlockerKind`, `Pose`, `Sit`, `Sweep`, `Blocker` | Same calls, now made from `sv_port.lua` through `self.controller` |
| `doors`, `carts`, `SetupZone`, `KitReachable`, `Gesture`, `CallMedicLine`, `AnnounceLine`, `EjectFromCart`, `war`, `plans`, `AddGadget`, `GadgetsOf` | the shared half and the gadgets | Unchanged |

The war keeps the hooks that span every soldier, whatever its body: `Tick`
`ws_aiwar_move` (seats, `Move`, heals), `EntityTakeDamage` `ws_aiwar` (the
cart's trigger, `hurtAt`), `EntityRemoved` `ws_aiwar`, `OnEntityCreated`
`ws_aiwar` (`Consider`), and the bots' `ForgetFighter` hooks. This is §2.4 and
slice 1's §3.3 "kept by the war": no soldier gets a `Think` of its own.

#### 4.1.1 Tests first (each seen failing)

- `tests/aiwar_npc_soldier_test.lua`, new, in the war group (`aiwar_*`). It runs
  over `T.LoadEntity` of `npc_nextsoldier/init.lua` with a fake engine and a fake
  war, as `tests/aiwar_bot_class_test.lua` does.
  - The folder is `init.lua`, `shared.lua`, `cl_init.lua`, `sv_port.lua`,
    `behavior/sv_orders.lua`, `body/sv_body.lua`, `vision/sv_vision.lua` and
    `locomotion/sv_locomotion.lua`. `entities/entities/npc_nextsoldier.lua` and
    `gamemode/sh_war_soldier.lua` do not exist, and no file defines or calls
    `WS.WarSoldier`.
  - Every method `WS.WarSoldier` installed is the class's own. The list is taken
    from `sh_war_soldier.lua` at the base commit and written into the test.
  - `npc_ctfbot` and `npc_civilian` have `ENT.Base == "npc_nextsoldier"`.
    Walking the bases through `base_nextbot2`'s profile walk, each one's
    `LocomotionDefaults` and `NextBotDefaults` are the values `WS.WarSoldier`
    gave it at the base commit, for example `ClimbLedgesMaxHeight ==
    HL2Path.SOLDIER_LIMITS.jumpHeight` and civilian `RunSpeed == 190`. Neither
    file reads a method of `ENT` at its top level. Each one's `CustomInitialize`
    runs the soldier's once (lag compensation set, voice taken). `npc_civilian`'s
    `OnInjured` reaches `base_nextsoldier`'s once, with no recursion.
  - Enlisted (the NPC branch of `Controller:Enlist`, over the real `A/sv_enlist.lua`
    in the fake war), the entity makes its port. The port passes
    `nextsoldier.behavior.PORT:Check` (`addons/nextsoldier/lua/nextsoldier/behavior.lua:158`).
    `ent:Enlistment ()` is the roster's entry, and `ent.Brain` is never written.
  - The bridge reads the orders from the entity's own entry. Hurt, the orders
    hear `OnInjured`, and a new enemy gives `OnContact` and the
    `NSPlayerContact` hook. Not enlisted, the bridge tells nothing and reads no
    feature: `WS.Feature` is never called.
  - Killed, every `OnNPCKilled` hook still finds the soldier's entry. A fake hook
    records `A.soldiers [ent]`, and that entry is not nil. After the hooks, the
    war hears `Fallen` and then `Discharge`. No `OnNPCKilled` hook named
    `ws_aiwar` is left. An `npc_ctfbot` or `npc_civilian` that dies, not
    enlisted, tells the war nothing.
  - Discharged, `ent:Enlistment ()` is nil.
  - The port split. With the method names read from the files, every method
    the bot port inherits (those in `A/sv_soldier.lua` and `A/sv_gadgets.lua` not
    defined in `A/sv_bot_soldier.lua`, `A/sv_bot_walk.lua`,
    `A/nextsoldier/legs.lua` or `A/nextsoldier/threats.lua`) is still in
    `A/sv_soldier.lua` or `A/sv_gadgets.lua`. Every method in `sv_port.lua` is
    one the bot defines. The shared half together with the bot's own methods
    covers `nextsoldier.behavior.METHODS`.
  - Reloaded, `sv_port.lua` run again (as `dev.reload` runs a folder's
    `init.lua`) gives a live soldier's port the new methods. The port's class
    table is kept and refilled in place, the way `A/sv.lua:164-166` keeps a
    part's object across a reload. The test compares a method on the live port
    before and after.
  - None of the entity's own new names (`SoldierPort`, `Enlisted`, `Discharged`,
    `Enlistment`, `warOrders`) is defined by `base_nextbot2` or
    `base_nextsoldier`. GMod's meta tables cannot be listed offline, so they are
    checked live (step 6).
- These tests change, each because the code they read as text or load has
  moved. Each change only points them at the folder (the same assertions on the
  folder's files read together, as `tests/nbdebug_contract_test.lua`'s
  `ReadFile` reads a folder), and the commit says so:
  - `tests/aiwar_soldier_noise_test.lua` and
    `tests/aiwar_soldier_lag_compensation_test.lua` now use `T.LoadEntity`
    rather than `WS.WarSoldier (ENT)`.
  - `tests/aiwar_soldier_contract_test.lua` now asks whether "the soldier reads
    every steering field" of the folder.
  - `tests/ws_soldier_profiles_test.lua`'s `FILES` lists the folder's files.
  - `tests/addons_nextsoldier_test.lua`'s jumping, rappel and hard-landing cases
    read the folder.
  - `tests/nbdebug_contract_test.lua`'s `WAR_SOLDIER` becomes the folder.
  - `tests/suites.lua`: `E .. "entities/npc_nextsoldier"` moves from the
    nextsoldier group's sources to the war group's (it is the war's soldier, and
    the war's tests hold it), and `G .. "sh_war_soldier.lua"` goes.
- These stay green unchanged: `aiwar_bot_class_test`, `aiwar_bot_soldier_test`,
  `aiwar_controller_test`, `aiwar_hostage_test`, `nextsoldier_ctfbot_test`,
  `features_hostage_*`, `aiwar_points_test`, `aiwar_carnage_test`,
  `ws_root_modules_test` (it holds the hand-written loads that drop
  `sh_war_soldier.lua`).

Run `.workbench/bin/check/check_lua.sh --changed`, or the same groups by name:
`check_lua.sh war nextsoldier ws features tooling`. Never `all`.

#### 4.1.2 Steps (each one commit, behaviour preserved)

0. **The NPC war's baseline, live, before any change** (no commit; the numbers
   go into step 1's message). Run the dev server, instance 1, on ctf_2fort with
   `ns_soldiers_actor npc` and `mp_aiwar_team_size 8` (16 NPCs), and
   `mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0`. Over three minutes, record:
   - ticks a second;
   - `aiwar_tick_probe`;
   - deaths and respawn waves;
   - new `lua_errors`;
   - each NPC's stack in the nb2 debug layer.

   Load the base branch's files the way slice 1's live check loaded its own
   (§3.2.6). If the NPC war does not play, stop and ask the operator (§5).
1. **`npc_nextsoldier` becomes a folder, no other change.** Its 71 lines become
   `shared.lua`, `init.lua` and `cl_init.lua`, which still call
   `WS.WarSoldier (ENT)`. The tests that name `npc_nextsoldier.lua` follow it.
2. **The entity takes in `WS.WarSoldier`.** Its body goes into the parts per the
   table above.
   - Delete `gamemode/sh_war_soldier.lua`, with its `Include` at
     `gamemode/shared.lua:96` and its `AddCSLuaFile` at `gamemode/init.lua:79`.
   - `npc_ctfbot.lua` and `npc_civilian.lua` lose their `WS.WarSoldier (ENT)`
     line and take `ENT.Base = "npc_nextsoldier"`. Each captured
     `SoldierInitialize` becomes `baseclass.Get ("npc_nextsoldier").CustomInitialize (self)`,
     called inside their `CustomInitialize`.
   - Correct the comments that name `sh_war_soldier.lua` or `WS.WarSoldier`:
     `sh_core.lua:414`, `sv_hits.lua:30`, `sv_npc_ragdolls.lua:11`,
     `sv_voices.lua:6`, `A/sv_soldier.lua`, `A/sv_enlist.lua`,
     `A/sv_obstacles.lua:410`, `A/sv_responserules.lua:129`, and
     `tests/nextsoldier_responder_test.lua` and `tests/wetsands_path_hl2_test.lua`
     (comments only).
3. **The NPC's half of the port moves in.** The 24 methods leave
   `A/sv_soldier.lua` for `sv_port.lua`, and `SoldierPort` makes the port.
   `Controller:Enlist`'s NPC branch calls it.
4. **The entity holds its entry.** Add `Enlisted`, `Discharged` and
   `Enlistment`. The bridge (`behavior/sv_orders.lua`'s `Brain`) reads
   `self:Enlistment ()`'s `npc`, not `self.Brain`. `Enlist` and `Discharge`
   hand over and take back the entry rather than writing `ent.Brain`.
   `Controller.soldiers [ent]` still points to the same entry, as it does for
   the bots after slice 1 (§3.3, "Step 4, in part").
5. **Its death is its own.** `OnDeath` tells the war `Fallen` and `Discharge`
   when it is enlisted, then plays today's death. Remove the `OnNPCKilled` hook
   `ws_aiwar` (`A/sv_enlist.lua:506-510`); `Controller:Fallen` stays and the
   entity calls it. The war is reached as `ws_bot_soldier` reaches it
   (`WS.Feature ("aiwar")`, only from an enlisted soldier), so a map with no
   war loads nothing more.
6. **Live check** on the dev server, instance 1, ctf_2fort, with step 0's
   settings (16 NPCs, 8v8; never more). Pass means:
   - ticks a second within 1 of step 0's, and `aiwar_tick_probe` no worse than
     step 0's by more than its run-to-run spread;
   - all 16 `npc_nextsoldier` enlisted, each one's `Enlistment ()` the roster's
     entry, and no `ent.Brain` on any of them;
   - deaths and respawn waves as at step 0, with no new `lua_errors`;
   - the nb2 debug layer shows each NPC's stack from `WarSoldier` down, as at
     step 0;
   - `dev.reload` of `npc_nextsoldier/sv_port.lua`, and of a body part, reaches
     the live NPCs: a `lua_run` comparing a method of a live port, and of the
     entity, before and after;
   - none of `SoldierPort`, `Enlisted`, `Discharged`, `Enlistment` or `warOrders`
     is a key of `FindMetaTable ("Entity")`, `("NPC")` or `("NextBot")`;
   - an `npc_ctfbot` made with `ents.Create` picks up the intel and heads for
     the capture zone within 60 seconds;
   - an `npc_civilian` made with `ents.Create` has `ClimbLedges` in its
     `LocomotionDefaults`, and no new `lua_errors`.

   Clients keep the `shared.lua` they were sent until the map changes
   (`sv_reload.lua:60`). Their copy differs in nothing they run, so no
   changelevel is needed. Afterwards set `ns_soldiers_actor bot` and
   `mp_aiwar_team_size` back.

   Run 2026-12-13. The first run found two faults the fakes hid, each now a
   test: GMod gives each entity a copy of its class's tables, so a port made
   through `self.warPort` read through to nothing (`Now`, `IsSeated`, `Stand`
   nil on every enlisted NPC; d1070fd); and GMod registers a reloaded class
   by `table.Merge`, which recursed for good into the port class's own
   `__index` (526f8f9). Then it passed: 65.6 ticks a second, the war 27.1 ±
   0.9 ms/s (p99 a tick 4.90 ms) against step 0's 29.1 ± 1.9; 16 enlisted,
   each `Enlistment ()` the roster's entry, no `Brain`; no new `lua_errors`;
   every stack from `WarSoldier` down; `dev.reload` of `sv_port.lua` kept a
   live port and gave it the new methods, and of `body/sv_body.lua` the
   entity's; no name among Entity's, NPC's or NextBot's; `npc_civilian` has
   `ClimbLedges`. Deaths were as sparse as at step 0 (2 in 175 s, then 0 in
   150 s, against 4 in 173 s and 2 in 120 s). `npc_ctfbot` did not carry the
   intel in 60 s, and does not on the code before this slice either: made at
   (0, -1200, 72), both walk into RED's base and stand on the stairs at
   (990, 2275, 160) to the end of two minutes (and one made in BLU's spawn
   room waits at its shut door, as the war opens spawn doors only for the
   soldiers it enlists). Not this slice's; noted for the soldiers' stairs.
7. **The roster holds no soldier's state** (bots and NPCs alike). This is the
   cut §3.3 deferred "until the NPC's entry moves as well". The operator
   decides whether it is in this slice (§5).
   - `Controller.soldiers [ent]` becomes `true`.
   - `Controller:Enlistment (ent)` returns the soldier's own entry: an NPC's
     `ent:Enlistment ()`, a bot's `nextbot2.player.Brain (ent):Enlistment (ent)`.
     It replaces every read of `soldiers [x].soldier`, `.npc`, `.speaker` and
     `.gestures`. Today there are about 110 such reads in 18 files of `A/`,
     `gamemode/sv_next_soldiers.lua` and `gamemode/cl_aiwar_slots.lua`'s server
     source, and four of the dev workbench's (`sv_state.lua`, and the probes
     `tactical_behavior_check`, `bot_status` and `war_round_check`).
   - The test fakes that build roster entries (`tests/fake_points.lua`,
     `aiwar_controller_test`, `aiwar_arena_test`, `aiwar_explore_job_test`,
     `aiwar_freeform_test`, `aiwar_points_test`) change with it, and the commit
     says why.
   - A new case in `aiwar_npc_soldier_test` is a ratchet: no source under
     `gamemode/` or `addons/sandcastle_dev/` matches `soldiers%s*%[[^%]]+%]%.`.
   - Check live again with step 6's criteria, for 16 NPCs and then for 16 bots
     (§3.2.6's criteria), because the hot loops (`ws_aiwar_move`, the relations
     job, speech) now make a call per soldier. Record the tick numbers in the
     commit.

   Built 2026-12-13 in two commits, then checked live. First every
   reader went through `Controller:Enlistment` (in `sv_enlist.lua`; nil for
   anyone off the roster), the roster still holding the entry; then the
   roster became `true`. `Enlist` now hands the soldier its entry before its
   orders `Start`, so a read through either path during the start finds it.
   The ratchet also covers `entities/` (the port read the roster too), and
   two lists that are not the roster but match its pattern were renamed
   (`cl_aiwar_slots.lua`'s one row, `sv_state.lua`'s saved soldier). Of the
   test fakes, only `aiwar_controller_test` built roster entries; the others
   the step named keep their own `battle.soldiers` lists and did not change.

   Live, 2026-12-13, ctf_2fort 8v8. 16 NPCs over 150 s: 66.7 ticks a second,
   the war 24.7 ± 0.9 ms/s (p99 a tick 4.42 ms), against step 6's 27.1 ± 0.9;
   the roster's 16 values all `true`, each soldier's entry read through
   `Enlistment`, every stack whole; an NPC killed by hand left the roster
   with no `lua_errors`. 16 bot players over 150 s: 66.9 ticks a second, 16
   deaths and 18 spawns, the roster all `true`, no `lua_errors`.

**Done when:**

- `npc_nextsoldier` is the folder above, holding what `WS.WarSoldier` did and
  the NPC's half of the port;
- `gamemode/sh_war_soldier.lua` and `WS.WarSoldier` are gone, with `npc_ctfbot`
  and `npc_civilian` on `npc_nextsoldier`;
- `A/sv_soldier.lua` holds only the shared half;
- no hook of the war's discharges an NPC;
- each NPC holds its own entry;
- §4.1.1 and step 6 pass;
- if the operator keeps step 7 in this slice, the roster holds no soldier's
  state and step 7's live check passes.

**Judgment calls the operator may want to revisit:**

1. `npc_ctfbot` and `npc_civilian` derive from `npc_nextsoldier` rather than
   keep a mixin. The other way was a base of their own,
   `base_nextsoldier_war`, under all three. Deriving makes them kinds of the
   war's soldier. They do override its relations and models, and
   `OnProfile` ignores them because they have no `SoldierKind`.
2. The port sits at the folder's root (`sv_port.lua`), not in `behavior/`, so
   slice 4's question stays open.
3. The bot port stays in `A/sv_bot_soldier.lua`, where slice 1 left it. Moving
   it into `ws_bot_soldier/` for symmetry waits for slice 3's trait, which
   decides what the two halves share.
4. Discharge on death now always comes after every `OnNPCKilled` hook (§2.11).
5. The folder is not added to `tests/entity_ownership_test.lua`'s `CONVERTED`
   (§2.12).

### 4.2 Slice 3: the soldier trait

What the two bodies' ports share stops being a part of the war's controller. It
becomes a trait, `gamemode/includes/trait_soldier.lua` (Wetsands'), that each
body takes in. Today the shared half is `A/sv_soldier.lua` and `A/sv_gadgets.lua`,
loaded as controller parts and published as `Controller.Soldier`. The NPC's port
class reads through to it by `__index` (`npc_nextsoldier/sv_port.lua:21`), and
so does the bot's (`A/sv_bot_soldier.lua:83`).

History searched for this slice. `dt rag/history search` hung for over six
minutes with no output, so these were searched with `git log --grep` instead:

- "Why are traits plain files returning a table?" `da0589e` (sandcastle):
  `trait_teamplay` is a plain file on no global, taken with `include (...).Apply (ENT)`.
- "Why do the bot's legs and threats extend the bot port from outside?"
  `a21a22b` (sandcastle): `legs.lua` and `threats.lua` are "the war's consumers
  of NextSoldier's legs and behaviours", which `sv.lua` extends onto the bot
  port with `Extend (Map, BotSoldier)`.
- "Why does the bot port extend the NPC port?" `229d76d7`, as in §4.1.

None of these constrains the slice beyond risks 13 to 16 in §2.

**Where the trait lives.** The shared half reads `WS` (`WS.Feature`,
`WS.InCondition`, `WS.TiedTo`, `WS.State`), foundation (`wetsands.path.tfbot`),
the war's `features.aiwar.punt` and `features.nbdebug.model`, and
`base_nextbot2`'s locomotion model. Sandcastle names none of those
(`tests/ws_sandcastle_stands_alone_test.lua`), so the trait is Wetsands':
`addons/sandcastle/gamemodes/wetsands/gamemode/includes/trait_soldier.lua`,
taken with `include ("wetsands/gamemode/includes/trait_soldier.lua")`, in the
same form as `trait_teamplay`.

**What "applied to the class and to the entity" means.** A soldier has two
objects: its holder (the `npc_nextsoldier` entity, or the `ws_bot_soldier`
input controller class) and its port (the object the orders drive, `entry.soldier`). The
port stays an object separate from the holder (§2.5: the port's `LookAt`,
`HoldStill` and `Hop` take different arguments from the entity's methods of the
same names). So the trait is applied in two places:

- **To each port class**, it adds the shared half: the 35 methods the bot port
  inherits today (34 from `A/sv_soldier.lua`, plus `UseGadget` from
  `A/sv_gadgets.lua`) and their gadget table. They are copied in rather than
  inherited. This is how `features.flag.soldier`'s `Apply (class)` already gives
  a port class `HasTheFlag` and the rest (`gamemode/sv_next_soldiers.lua:45`,
  `entities/entities/npc_ctfbot.lua`). The port classes are `npc_nextsoldier`'s
  `Port` (`sv_port.lua`) and the war's `BotSoldier` (`A/sv_bot_soldier.lua`).
- **To each holder**, it adds the methods that keep the war's entry:
  `Enlisted`, `Discharged` and `Enlistment`. Today `npc_nextsoldier/init.lua:39-41`
  and `ws_bot_soldier/init.lua:70-72` each write them out separately. The holder
  is either an entity class (`self` is the entity) or a NextBot2 input controller
  class (`self` is the input controller, and `me` the player), so there are two
  forms: `CreateEntity` and `CreateInputController`.

**Whether the shared half stops being a controller part.** Yes. Once it is the
trait, `A/sv_soldier.lua` and `A/sv_gadgets.lua` are deleted, `Controller.Soldier`
is gone, and no port class reads through to the controller. A port still reaches
the war only through its `controller` field. Slice 5 replaces that field's value
with the director (§5), and the trait does not change. The bot port itself
(`BotSoldier`, `A/sv_bot_soldier.lua`, `A/sv_bot_walk.lua`) stays a controller
part. §4 lists it among slice 5's per-soldier parts, and moving it now would
also move `legs.lua` and `threats.lua`, which slice 4 moves into the soldier
folder (§5, decided). The operator may pull the move forward (§5, decision C).

**The trait's interface** (`includes/trait_soldier.lua`, returning `Trait`, on
no global). The operator's review of sandcastle#16 (2026-12-13) named its
functions for what they create, called NextBot2's per-bot instance of a player
class its input controller (NextBot2's term since #39, `nextbot2.player.InputController`),
gave the port's `HealthKits` and `Burning` verbs (`FindHealthKits`, `IsBurning`),
made each gadget a named local function (`ThrowGrenade`, `PlaceTurret`,
`ReleaseManhack`, `PuntEnemy`), and folded `features.aiwar.punt` into the trait
as a local function. The text below the table keeps the names of its time.

| Name | What |
|---|---|
| `Trait.ARRIVED` | `64`, as `A/sv_soldier.lua` returns it today. `A/sv.lua` hands it to `sv_report` |
| `Trait.CreatePort (class)` | Copies every shared method into `class`, a port class, and returns `class`. The class's own methods are defined after this call, so each one replaces the shared method of the same name, as inheritance does today |
| `Trait.CreateEntity (ENT)` | An entity class's `ENT:Enlisted (entry)`, `ENT:Discharged ()` and `ENT:Enlistment ()`, on `self.state.enlisted` (`base_nextbot2`'s per-bot table) |
| `Trait.CreateInputController (BOT)` | The same three in a NextBot2 input controller's form, `BOT:Enlisted (me, entry)`, `BOT:Discharged (me)` and `BOT:Enlistment (me)`, on the input controller's `self.state.enlisted` |

Both forms add functions to the class and nothing else. A table on
`ENT` would be copied into each entity (§4.1.2, step 6's first fault), and
GMod's `table.Merge` would follow it on reload (the second fault).

**The trait's top level loads no feature.** The bot class includes the trait on
every map (NextBot2's folder scan), and today it loads none of the war's models
until first use (§3.3). So the trait reads `features.nbdebug.model` (for `Mark`)
and `features.aiwar.punt` (for the punt gadget) on first call, and holds them in
locals once read. Its top level reads only globals, foundation
(`foundation.wetsands.path.tfbot`, `.hl2`) and `base_nextbot2`'s locomotion
model, which `A/sv_soldier.lua:11` includes today. The convar
`ws_aiwar_sitting_enabled` moves to `npc_nextsoldier/sv_port.lua`, whose `Sit`
is its only reader. Bot players do not sit. The war's `StandSeated` callback
still watches it by name. The map helpers the shared half took as `Map` at load
(`Point`, `ToVector`, `IsDoor`) are read as `self.controller.Map.X` when called,
as `npc_nextsoldier/sv_port.lua` already reads them.

**Existing facilities** (`gmod-reuse`):

| Need | Covered by | Use |
|---|---|---|
| A mixin file on no global | `sandcastle/gamemode/includes/trait_teamplay.lua` | Followed: same form, `Apply (ENT)` |
| Methods mixed into a port class | `features/flag/soldier.lua`'s `Apply (class)` | Followed: `Trait.Port (class)` |
| Keeping a port class across a reload | `npc_nextsoldier/sv_port.lua:12-16` (`scripted_ents.GetStored`, refilled in place) | Used unchanged: the refill now calls `Trait.Port (Port)` |
| A brain class reaching its live bots after a reload | `nextbot2.player.Refresh` | Used unchanged |
| Reloading a changed file live | `addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua` (`Classify`, kinds `entity`, `nextbot`, `feature`) | Extended: a `trait` kind (step 4). Today the file is refused as a gamemode root file (`sv_reload.lua:184`) |

No new mechanism beyond the trait file itself.

#### 4.2.1 Tests first (each seen failing)

- `tests/aiwar_soldier_trait_test.lua`, new, in the war group (`aiwar_*`):
  - The trait exists at `wetsands/gamemode/includes/trait_soldier.lua`, and
    `features/aiwar/sv_soldier.lua` and `sv_gadgets.lua` do not exist.
    `dofile` under a fresh environment returns a table with `Port`, `Apply`,
    `ApplyBrain` and `ARRIVED == 64`, and sets no global.
  - Loaded, the trait calls `WS.require` for no `features.*` module. A fake
    `WS.require` records the names. The first `Mark` reads
    `features.nbdebug.model`, and the first punt reads `features.aiwar.punt`.
  - `Trait.Port ({})` holds exactly the 35 shared names, each one a function.
    The list is taken from `A/sv_soldier.lua` and `A/sv_gadgets.lua` at the base
    commit and written into the test. A class that defines `LookAt` after
    `Port` keeps its own.
  - `Trait.Apply (ENT)` adds exactly `Enlisted`, `Discharged` and
    `Enlistment`, all functions. On an entity with a `state` table, the three
    calls make a round trip. `Trait.ApplyBrain (BOT)` does the same in the
    brain's form: `brain:Enlisted (ply, entry)` and then
    `brain:Enlistment (ply) == entry`.
  - The cases `tests/aiwar_npc_soldier_test.lua` ran over `Part ("sv_soldier")`
    and `Part ("sv_gadgets")` (`:381-382`) now run over a port class given the
    trait. These include `HealthKits` (a kit of the soldier's team that it can
    reach is listed), `Stand` (it ejects through `controller:EjectFromCart`) and
    `UseGadget` (nil with no kit).
  - The ports. A port made by `npc_nextsoldier`'s `SoldierPort`, and one made by
    the war's `BotSoldier.New`, each passes `nextsoldier.behavior.PORT:Check`.
    Each one's `HealthKits` is defined in `trait_soldier.lua`
    (`debug.getinfo (fn, "S").short_src`). Neither port class has a metatable,
    so it reads through to nothing of the controller.
  - No source under `gamemode/`, `entities/` or `addons/sandcastle_dev/` reads
    `Controller.Soldier` or `controller.Soldier` (pattern
    `[Cc]ontroller%.Soldier%f[^%w_]`).
  - Reload. `npc_nextsoldier/sv_port.lua` is run again, as `dev.reload` runs the
    folder's `init.lua`. A live NPC port's `HealthKits` is then a new function
    from the trait, and the port is the same table.
  - The holders. `ws_bot_soldier/init.lua` and `npc_nextsoldier/init.lua` define
    none of `Enlisted`, `Discharged` and `Enlistment` themselves (text check), and
    both classes have all three. Loaded with `T.LoadEntity` and the bot-class
    loader of `aiwar_bot_class_test`, neither calls `WS.require` for a
    `features.*` module that it did not call at the base commit. The test
    records the base commit's list.
- `tests/dev_reload_trait_test.lua`, new, in the tooling group (`dev_*`):
  - `Classify` of `addons/sandcastle/gamemodes/wetsands/gamemode/includes/trait_soldier.lua`
    is a `trait` reload, not refused. It names `npc_nextsoldier` (an entity
    folder), `ws_bot_soldier` (a nextbot class) and the `aiwar` feature, because
    each one's files `include` it. Sandcastle's `includes/trait_teamplay.lua`,
    whose one includer is the gamemode's own `init.lua`, stays refused as a
    root file, as it is today.
  - Run over the fakes `dev_reload_entity_test` and `dev_reload_nextbot_test`
    already use, it reloads each includer once, in the order of `sv_reload.lua`'s
    `ORDER`.
- These change because the code they load has moved. Each change only points
  them at the trait, and the commit says so:
  - `tests/aiwar_npc_soldier_test.lua`. `SHARED` (`:287`) is read from the
    trait. The fake war (`:381-382`) no longer builds `controller.Soldier`. The
    port-split case reads "the bot inherits" as "the trait holds".
  - `tests/aiwar_bot_soldier_test.lua`, `aiwar_bot_legs_test.lua` and
    `aiwar_bot_threats_test.lua` load `A/sv_bot_soldier.lua` with `(Map)`, not
    `(Map, {})`. Their environment's `include` resolves the trait path
    (`T.File`).
  - `tests/suites.lua`. The war group's sources claim
    `G .. "includes/trait_soldier.lua"` (`tests/suites_test.lua` requires every
    source file to be claimed).
- These stay green unchanged: `aiwar_bot_class_test`, `aiwar_controller_test`,
  `aiwar_soldier_contract_test`, `aiwar_hostage_test`, `nextsoldier_ctfbot_test`,
  `aiwar_sniper_test`, `aiwar_carnage_test`, `ws_teamplay_test`,
  `ws_sandcastle_stands_alone_test`, `nbdebug_contract_test` and
  `dev_reload_entity_test`.

Run `.workbench/bin/check/check_lua.sh war tooling` (or `--changed`), plus
`nextsoldier` and `ws` after step 3. Never `all`.

#### 4.2.2 Steps (each one commit, behaviour preserved)

0. **Baseline, live, before any change** (no commit; the numbers go into step
   1's message). Use dev server instance 1, ctf_2fort,
   `mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0`. First run
   `ns_soldiers_actor npc` with `mp_aiwar_team_size 8` (16 NPCs), then
   `ns_soldiers_actor bot` with the same team size (16 bots). Run each for 150
   seconds from the war's start and record:
   - ticks a second;
   - `aiwar_tick_probe` (the war's ms/s and its spread, and the p99 of a tick);
   - deaths and spawns;
   - new `lua_errors`;
   - each soldier's stack in the nb2 debug layer.

   Load the base branch (`aiwar-soldier-slice2`'s head) as §4.1.2 step 0 did.
   Slice 2's step 7 numbers (NPCs: 66.7 ticks a second, 24.7 ± 0.9 ms/s; bots:
   66.9 ticks a second) give the order of magnitude, not the baseline.

   Done 2026-12-13: slice 2's step 7 live check, taken today on the base
   branch's head, stands as this step: 16 NPCs, 8v8, 66.7 ticks a second, the
   war 24.7 ± 0.9 ms/s; 16 bots, 8v8, 66.9 ticks a second, 16 deaths in 150 s.
1. **The shared half becomes the trait. The war builds its `Soldier` from it.**
   - Create `gamemode/includes/trait_soldier.lua`, holding
     `A/sv_soldier.lua`'s and `A/sv_gadgets.lua`'s methods word for word, with
     three changes:
     - the map helpers are read through `self.controller.Map`;
     - the two feature models are read on first use;
     - the header no longer calls the file a controller part.
   - Add `Port`, `Apply`, `ApplyBrain` and `ARRIVED`.
   - Delete `A/sv_soldier.lua` and `A/sv_gadgets.lua`.
   - In `A/sv.lua:176-178`, `Controller.Soldier` becomes
     `Trait.Port ({})` with `__index` set to itself, and `ARRIVED` becomes
     `Trait.ARRIVED`. So both port classes still read through to the controller,
     now to the trait's methods.
   - Move `CreateConVar ("ws_aiwar_sitting_enabled", ...)` to
     `npc_nextsoldier/sv_port.lua`.
   - Correct the comments that name `sv_soldier.lua` or `sv_gadgets.lua`:
     `A/sv_bot_soldier.lua`, `A/sv_gestures.lua`, `A/punt.lua`,
     `npc_nextsoldier/sv_port.lua:3-5, 56` and `ws_bot_soldier/init.lua`.
   - Change `tests/suites.lua` and `aiwar_npc_soldier_test`'s `SHARED` and fake
     war here.
2. **The ports take the trait, not the war.**
   - `npc_nextsoldier/sv_port.lua`: after its in-place clear (`:14`), call
     `Trait.Port (Port)`. `SoldierPort` no longer sets `Port`'s metatable to
     `controller.Soldier`.
   - `A/sv_bot_soldier.lua`: `local Map = ...` and
     `local BotSoldier = Trait.Port ({})`, replacing
     `setmetatable ({}, { __index = Soldier })` (`:83`).
   - `A/sv.lua`: remove `Controller.Soldier`. `Part ("sv_bot_soldier", Map)`
     loses its second argument.
   - The bot tests' loads change here.
3. **The holders take their entry methods from the trait.**
   - `npc_nextsoldier/init.lua:39-41` becomes `Trait.Apply (ENT)`.
   - `ws_bot_soldier/init.lua:70-72` becomes `Trait.ApplyBrain (BOT)`.
   - Their header comments say where the methods come from. `npc_ctfbot` and
     `npc_civilian` inherit them through `npc_nextsoldier`, as they do now.
4. **`dev.reload` knows traits.** In
   `addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua`'s `Classify`, an
   `includes/trait_<name>.lua` under either gamemode's `gamemode/` becomes a
   `trait` kind. It finds its includers by searching the gamemode's entities,
   nextbot classes and features for the include path (GMod's `file.Find` and
   `file.Read`, on the server). It
   then reloads each includer through the existing `entity`, `nextbot` and
   `feature` reloads. Update the `dev-workbench` skill's index line for
   `dev.reload` (`tests/dev_library_index_test.lua` holds it).
   - A live NPC port takes the new shared methods in place (the refill).
   - The bot port class is rebuilt with the feature, so a live bot takes the
     new methods with its next life's port, as a feature reload reaches it
     today.

   Steps 1 to 4 built 2026-12-13, one commit each. Where the build differs
   from the steps above:
   - The NPC's and the bot's port cases of §4.2.1 sit in
     `aiwar_npc_soldier_test` and `aiwar_bot_soldier_test`, where each body's
     fakes already are, not in `aiwar_soldier_trait_test`; the bot's is an
     instance of `BotSoldier`, not one made by `New`.
   - The debug model is first read by the door watchdog's mark
     (`HeldByDoor`), not by `Mark`, which reads no model.
   - Three tests not listed changed with step 1: `aiwar_controller_test`'s
     `include` runs a file among its own globals (the trait reads `WS` as it
     loads); `aiwar_soldier_contract_test` reads the trait beside the
     controller (the shared half sets `Seated` on a soldier); and
     `aiwar_soldier_lag_compensation_test` and `aiwar_soldier_noise_test` fake
     `CreateConVar`, which the NPC's port now calls.
   - `dev.reload`'s result lists each trait and its includers in `traits`
     (`"entity npc_nextsoldier"`, `"nextbot ws_bot_soldier"`,
     `"feature aiwar"`), and `dev.reload_plan` names them.
   - A feature reload adopts the live controller and keeps its keys, so a
     server that reloads the war from before step 2 keeps a stale
     `Controller.Soldier` until the map changes; nothing reads it.
5. **Live check** on dev server instance 1, ctf_2fort, with step 0's settings:
   16 NPCs, then 16 bots, 8v8, never more. Pass means, for each body:
   - ticks a second within 1 of step 0's, and `aiwar_tick_probe`'s war ms/s no
     worse than step 0's by more than twice its spread. The probe now also
     times the shared methods under `BotSoldier`, since they are copied there.
     Compare like with like.
   - all 16 enlisted and the roster's values all `true`. Checked with one
     `lua_run`:
     - each soldier's port passes `nextsoldier.behavior.PORT:Check`;
     - its `HealthKits` is defined in `trait_soldier.lua`
       (`debug.getinfo (...).short_src`);
     - `getmetatable` of its port class is nil;
     - the controller has no `Soldier`.
   - `port:HealthKits ()` returns the map's health kits that the soldier may
     take, for one NPC and one bot (ctf_2fort has them in both bases).
   - deaths and spawns comparable to step 0's, with no new `lua_errors`, and
     every stack whole (`WarSoldier` down).
   - `dev.reload ({ files = { ".../includes/trait_soldier.lua" } })` returns a
     `trait` plan naming the three includers and no refusal. Afterwards a live
     NPC port's `HealthKits` is a new function and the same port table. A bot
     enlisted after the reload has the new one. No `lua_errors`.
   - an `npc_civilian` made with `ents.Create` answers `Enlistment ()` with nil,
     and an `npc_ctfbot` likewise, with no `lua_errors`.

   Afterwards set `ns_soldiers_actor` and `mp_aiwar_team_size` back. Record the
   numbers in this section, as §4.1.2 did.

   Run 2026-12-13, passed. 16 NPCs over 150 s: 66.2 ticks a second, the war
   26.9 ± 1.0 ms/s (p99 a tick 4.53 ms) against step 0's 24.7 ± 0.9, within
   the runs' spread (27.1 at slice 2's step 6); `Controller.Soldier` gone, all
   16 enlisted, every port with the shared half's methods, every stack whole.
   `dev.reload` of the trait reloaded three and refused none, its `traits`
   naming `entity npc_nextsoldier`, `nextbot ws_bot_soldier` (listed twice)
   and `feature aiwar`; a live port kept its table and took the new methods;
   80 s on, no `lua_errors`. 16 bot players over 150 s: 66.9 ticks a second,
   10 deaths and 9 spawns, each brain holding its entry, ports whole, no
   `lua_errors`. `npc_civilian` and `npc_ctfbot` made by hand answer
   `Enlistment ()` with nil.

**Done when:**

- `gamemode/includes/trait_soldier.lua` holds the shared half and the entry
  methods, and loads no feature at its top level;
- `A/sv_soldier.lua` and `A/sv_gadgets.lua` are gone, and nothing reads
  `Controller.Soldier`;
- both port classes get the shared half from `Trait.Port`, and neither reads
  through to the controller;
- `npc_nextsoldier` and `ws_bot_soldier` get `Enlisted`, `Discharged` and
  `Enlistment` from the trait;
- `dev.reload` of a trait reloads its includers;
- §4.2.1 passes, and step 5 passes for NPCs and for bots.

**Judgment calls the operator may want to revisit:**

1. The trait is copied into each port class rather than inherited from one
   shared table. Each `include` returns a fresh table, as `trait_teamplay`'s
   does, so a single shared base would need a module of its own
   (`WS.require`), with a reload path of its own. Copying costs one copy of 35
   functions per port class, and a lookup into the port class is one step
   shorter.
2. `ws_aiwar_sitting_enabled` moves to the NPC's port, its only reader, rather
   than into the trait, which bots also include.
3. The bot port stays a controller part until slice 5 (decision C below).
4. A trait reload reaches a live bot at its next life. Reaching live bot ports
   in place would need the bot port class kept and refilled the way the NPC's
   is. That belongs with moving the class into `ws_bot_soldier/`.

## 5. Open questions

- **Decided 2026-12-13: the orchestrator's home (slice 5)** is a director: a
  singleton that is also a global library in `includes/modules/`, a
  `module ("...")` manager in the manner of `round_manager`, after L4D2's
  Director. Slice 3 keeps to it. The trait reaches the war only through a
  port's `controller` field, never `WS.Feature ("aiwar")` or `Controller`, so
  slice 5 changes what that field holds and not the trait.
- **Decided 2026-12-13: where the behaviours live (slice 4).** They go in a
  soldier folder of their own, beside both bodies (`npc_nextsoldier`,
  `ws_bot_soldier`), registered by name in `action_registry`. Neither body owns
  them, and both name them by registry name. Slice 3 keeps to it. The trait
  holds no behaviour, and `A/nextsoldier/legs.lua` and `threats.lua` stay where
  they are. Slice 4 moves them into that folder, and their
  `Extend (Map, BotSoldier)` seam moves with them.
- **Decided 2026-12-13, for slice 3 (§4.2), each as recommended:** A, the
  trait is Wetsands'; B, the `dev.reload` trait kind is in this slice; C, the
  bot port stays in `A/` until slice 5; D, a live bot takes a reloaded trait
  at its next life, accepted until C is done. The questions as they were put:
  - **A. The trait's home.** Wetsands' `gamemode/includes/trait_soldier.lua`,
    as planned, or Sandcastle's. Recommended: Wetsands'. The shared half names
    `WS`, foundation and the war's features, and Sandcastle is Wetsands without
    NextSoldier and foundation.
  - **B. The `dev.reload` trait kind in this slice** (§4.2.2, step 4).
    Recommended: yes. Without it, the shared half, which reloads live today as
    a feature part, could be loaded again only by a changelevel.
  - **C. Moving the bot port into `ws_bot_soldier/`** (`sv_port.lua`,
    `sv_walk.lua`) now, rather than in slice 5 as §4 sketches. Recommended:
    not now. Its methods capture `Map` at load, which a class file does not
    have, and `legs.lua` and `threats.lua` extend it. Their move is slice 4's.
    Moving it now would mean either deciding that seam ahead of slice 4, or
    building a temporary lazy one.
  - **D. A live bot taking a reloaded trait at its next life**, as a feature
    reload reaches it today, rather than in place. Recommended: accept it until
    C is done.
- **The class's name.** `ws_bot_soldier` in `entities/nextbots/`, as built
  (§3); rename before anything else names it, if at all.

- **Decided 2026-12-12: slice 2 fixes the NPC war first.** Step 0 ran on
  ctf_2fort, 8v8 NPCs (`ns_soldiers_actor npc`), 170 s: 66.7 ticks a second,
  the war 22.9 ± 1.0 ms/s, war per tick p99 3.75 ms, every NPC's stack whole
  (`NextSoldier > WarSoldier > ... > ScenarioMonitor > ...`), no new
  `lua_errors`, and no deaths: the soldiers kept to their own halves and were
  put back by the stuck recovery (`ns_hazards_print`: the stair areas near
  (-200, 2200) and (200, -2200) hundreds of times each). The operator chose
  to make the NPC war play first, in commits of their own, and retake the
  baseline before step 1.
  Why it did not play: the npc feature's route mesh (`sv_routes.lua`'s
  `NavMeshReady`) failed on its first link, `mesh:Link` taking a fifth
  argument (how the link is crossed) since foundation#2, whose Wetsands half,
  sandcastle#7 (1f28a8f), was never merged. With no mesh, every enlisted
  soldier's path cost refused every move (`WS.WarSoldier`'s `NoPath`), so its
  path was a straight line from its spawn to its goal, into the spawn room's
  wall; the stranded watch put it back. The bot players route by their own
  searches and were not held. Fixed by taking 1f28a8f onto slice 2's branch
  and foundation at its main (83fb71a). Baseline retaken (step 0), 173 s from
  the war's start: 65.6 ticks a second, the war 29.1 ± 1.9 ms/s (p99 a tick
  5.22 ms), 4 deaths and 5 recoveries (48 in 120 s before), no `lua_errors`,
  every stack whole; in the next 120 s, 2 deaths, 7 recoveries, BLU's
  couriers fighting in RED's half.
- **Decided 2026-12-12: the roster cut stays in slice 2**, as its last step,
  its own commit after step 6's live check.
- **Slice 2 decides neither of the questions above.** The behaviours stay in
  `A/nextsoldier/`. `behavior/` holds only the entity's bridge, and the port
  sits at the folder's root. The orchestrator gains no new seam: the entity
  calls `Fallen` and `Discharge`, as the bot class already does, and step 7's
  `Controller:Enlistment` is one more call slice 5's port will take over.
