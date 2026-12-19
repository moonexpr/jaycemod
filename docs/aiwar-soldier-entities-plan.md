# The AI war's soldiers as entities: plan

Status: approved 2026-12-09 (PR #38). Slice 1 is built, tested over fakes
(§3.3) and checked live (§3.2.6, 2026-12-12). Slices 2 to 4 are built and checked
live (§4.1 to §4.3, 2026-12-13; slice 4's live run is in `docs/indev-review.md`). Slice 3 is built and checked live (§4.2,
2026-12-13). Slice 4 is built and tested over fakes (§4.3, §4.3.3, 2026-12-13),
its four decisions taken as recommended (§5, E to H) and its modules making no
global (§4.3.3); its live check passed (2026-12-13, `docs/indev-review.md`). Slice 5 is
planned (§4.4, 2026-12-13) in two halves, 5a (the director: the vocabulary,
the `battle_brawlers` library, the port) and 5b (the bodies enlist themselves:
the bot's port in its class's folder). 5a is built, tested over fakes
(§4.4.4, 2026-12-13) and checked live (2026-12-13, `docs/indev-review.md`). 5b
is built and tested over fakes (§4.4.4, 2026-12-13), steps 1 to 4; its live
check (§4.4.3, step 5) is the operator's to run. Its decisions I to R (§5) were
taken as recommended, the operator away: I, K and N's name wait for the
operator's word in review.

The goal, in the operator's words: "begin the delicate process of migrating wet
sands out of the feature-controller architecture into more standard gmod
structures and organizational patterns. Beginning with AI War, I want to express
bot behavior as an entity and nextbot architecture instead of as gamemode glue or
controller code."

Paths below are under `addons/sandcastle/gamemodes/wetsands/` unless they start
with `tests/`, `docs/` or `addons/`. `A/` is `gamemode/battle_brawlers/`.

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
    top level reads `battle_brawlers.profiles` to precache models in both realms.
    `WS.WarSoldier` requires `includes.ragdoll`, `includes.voices`, the HL2 path
    and `battle_brawlers.arms` as the entity registers. Both stay as they are, so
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
    folder scan loads `player_beachbot` at `Initialize`, on every map. A trait
    that required `includes.nbdebug.model` or `battle_brawlers.punt` at its top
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
17. **An action's name is its file's.** `action_registry.Register` refuses a
    name registered again from another file than the one that has it
    (`addons/nextsoldier/lua/includes/modules/action_registry.lua:112-116`).
    Slice 4 moves 15 names to new files, and its steps move some of them
    twice. In a fresh Lua state (a test, a map change) that is nothing. On a
    server that has the old files loaded, `dev.reload` of a new one errors on
    its first `Extend`. Each of the slice's steps reaches the dev server by a
    map change, and the live check says so (§4.3.2, step 8).
18. **One table was three surfaces.** The behaviours' module is what the
    scenarios read their numbers from, what `wartactics.tuning` writes 17
    constants into while the war runs, and what 2,098 lines of tests read
    about a hundred names off. Cut into files, a tuned constant that a file
    copied into a local at load would stop following the tuner, with no
    error. All 17 stay in one module, read through it at each use, and a test
    holds both (§4.3.1).
19. **A reload refills a class empty first.** Registered again, a class's
    table is cleared and then filled by the file that extends it
    (`action_registry.lua:122-124`). Methods another file had added to it
    would be gone until that file ran again. So no class is cut across
    files: `Objective` stays whole, about 900 lines. The classes the registry
    does not hold (the sides, the per-job `Objective` subclasses) are made per
    doctrine and cached; a reload reaches them when a soldier's tree is next
    made.
20. **The folder leaves the scans rooted at `gamemode/`.**
    `ws_nextsoldier_reads_test` walks only `gamemode/`, and `dev.reload`'s
    `Classify` cuts a path by the length of the gamemode's root: `entities/`
    is as long as `gamemode/`, so `wetsands/entities/soldier/travel.lua` reads
    today as the gamemode's `soldier/travel.lua` and is refused as a root
    file. Each is taught the folder, test first (§4.3.2, step 1 and 2).
21. ~~**`module ("entities.soldier.x")` makes a global `entities`.**~~ Answered
    as built (§4.3.3): the operator ruled out any new global, and the loader
    hands each module of `entities/` its table in `package.loaded` before its
    chunk runs, so `module (...)` builds no global. As first written: Lua's
    `module` builds its dotted name in the globals, as `features` and
    `includes` are built today. No Lua of the repo's addons reads or sets a
    global of that name (searched 2026-12-13), and GMod's own are `ents` and
    `scripted_ents`; what a Workshop addon on the server sets cannot be
    listed offline. Step 0 checks it is nil on the running server, and step 8
    that it holds the folder alone.
22. **A name left behind reads as nil, late.** In a `module (...)` file a
    name that is neither a local nor the module's own is a nil global, with
    no error until its line runs. A helper or constant that a cut left in
    another file would fail only where it is used, and the ambush, the
    assault and the carnage are the paths the tests and a 150-second run
    reach least. A test reads each file's bytecode for the globals it reads
    and holds them to the ones it sets (§4.3.1), and the live check forces
    the round's end.
23. **Clients stop receiving four files.** Under `features/` and not named
    `sv*`, the behaviours were sent to every client, which ran none of them.
    In `entities/soldier/` they are the server's alone. No client file
    requires them (`sh_aiwar.lua` and `cl_aiwar_slots.lua` read
    `battle_brawlers.model` and `.slots`); a test holds that the client list
    has none of the folder.

24. **A new global, on purpose.** Slice 4 was held to "no new global"; slice 5's
    `battle_brawlers` is the operator's own decision (§5). It is the first
    library in Wetsands' `includes/modules/`, and the server's alone. What a
    Workshop addon on the server sets cannot be listed offline: §4.4.2's step 0
    checks the name is free on the running server. `sh_aiwar.lua` is sent to
    clients, where the name is nil: its reads stay inside its server block.
25. **The old names are other things' names too.** `.npc` is also
    `includes/npc`'s field, `Orders` and `Directive` the squad layer's,
    `Fallen` and `Discharge` the model `War`'s own methods beside the
    director's, `Gesture` the soldier port's own beside the director's. A
    pattern run over the tree would rename all of them, and the tests of a
    renamed model would still pass against renamed fakes. Each is renamed by
    hand at the places §4.4 counts, and the vocabulary's test names what it
    leaves out and why.
26. **Two ways to the director, and one of them loads 10,000 lines.**
    `LoadDirector` loads the feature; `FindDirector` and `IsRunning` do not.
    A body that called the first would load the war on a map that fights
    none, which is what both bodies do today by `WS.Feature ("aiwar")`. A test
    holds the soldier's side to the two that load nothing (§4.4.1).
27. **A second director.** If a reload ran `A/sv.lua` without adopting the
    live table, there would be two: the library's and the feature loader's.
    `RegisterDirector` refuses a second table, and `sv_reload.lua` already
    refuses a root that returns another.
28. **The fixtures change in 29 test files.** A fake controller that had a
    `Map`, a `soldiers` table or an `npc` loses or renames them. The rule for
    the slice: a fixture's names may change, an assertion may not; a commit
    that changes one says why.
29. **The bot's port would load the war's models on every map (5b).** Its
    file requires three feature models at its top, and the class's folder is
    loaded on every map (risk 14 again, now for 659 more lines). They become
    reads on first use, the only lines of the move that are not word for
    word, and the existing test of the class's top level covers the new
    files.
30. **A live bot's port on the old class (5b).** `nextbot2.player.Refresh`
    points a live input controller at the reloaded class; the port is another
    object, with a metatable of its own. Unless the port class's table is
    kept and filled again in place, a reload reaches a bot's keys and not its
    port: half a reload, with no error. A test loads the class twice (§4.4.1).
31. **The order of an enlistment's effects (5b).** `Enlist` hands over the
    entry, starts the tree, gives the legs, then joins the squad and schedules
    the tree; `Discharge` stands the soldier, drops it from the roster, tells
    the others, then destroys the tree and ends the legs. Cut across the
    director and two bodies, a step moved is a soldier started before its
    entry is kept, or legs ended before their tree. The tests record the
    order with fakes before the cut.
32. **D3 edits the files 5b moves.** `sv_bot_soldier.lua` and
    `sv_bot_walk.lua` are where the routes plan's D3 removes the Lua
    follower. The two are done one after the other, 5b first (§4.4, §5 O).
33. **`init.lua` is a root file.** The library's include line reaches a
    running server only by a map change, and 5b's new files of the class
    likewise. Both live checks say so. After that the library reloads by its
    own kind.

## 3. Slice 1: the war's bot player as a class

A NextBot2 player class, `player_beachbot` (the name is provisional), in
`entities/nextbots/player_beachbot/init.lua`: NextBot2's `nextbots/` folder, a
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
   it. So the class has no root (`GetRootAction` returns none, which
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

- **nextbot2.player** (`addons/nextsoldier`): a class whose `GetRootAction` returns
  none inserts no root. `OnHurt` (from `PlayerHurt`) and `OnDied` (from
  `PlayerDeath`) tell a bot what the game has done. `OnInjured`
  (`EntityTakeDamage`) and `OnKilled` (`DoPlayerDeath`) come too early for the
  war: the first hears damage the game may refuse, and the second would discharge
  a bot before `sv_hazards.lua`'s own `PlayerDeath` hook reads its entry.
  `Refresh(name)` takes a re-registered class's methods into its live bots (§2.6).
- **`player_beachbot`**, `entities/nextbots/player_beachbot/init.lua`, loaded by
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
4. **The behaviours in a soldier folder**: planned in §4.3.
5. **The orchestrator stands on its own**, as the war director: planned in §4.4.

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
| `body/sv_body.lua` | Voice (`Say`, `TakeVoice`, `PainFeedback`), steps (`PlayStep`, `Gear`, `CustomThink`), `OnAnimEvent`, `OnLandOnGround`, `NoticeNoise`, arms (`ArmFor`, `OnWeaponChange`, `WarKit`), `OnTraceAttack`, stance and animation (`TakeStance`, `ShouldPlayJump`, `GetAnimation`), `OnDealtDamage`, deaths (`ClientRagdoll`, `CannedDeath`, `BurstDeath`) | `sh_war_soldier.lua` |
| `vision/sv_vision.lua` | `OnSpotted`, `OnLost`, `OnNewEnemy`, `OnLastEnemy` | `sh_war_soldier.lua:454-470` |
| `locomotion/sv_locomotion.lua` | Its `LocomotionDefaults` (`ClimbLedges`, `ClimbLedgesMaxHeight`, `DeathDropHeight`), the rappel (`OnLeaveGround`, `RappelBegin`, `RappelRun`, `RappelEnd`, `Rappel`), steering (`SteerSelf`, `ShowHeldPath`, `HoldFeet`, `OnIdle`, `OnChaseEnemy`, `OnAvoidEnemy`, `OnIdleEnemy`), `OnNavAreaChanged`, `GetGroundEntity`, `RepathNow`, `GetPathGenerator`, `GetNativePathSpec`, `GetLinkCost` | `sh_war_soldier.lua` |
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
  `init.lua:152`). They mirror `player_beachbot`'s methods of the same names
  (`entities/nextbots/player_beachbot/init.lua:70-72`).

**Controller calls that change** (of §1's seam and the controller's own):

| Call | Where | Change |
|---|---|---|
| `Controller:Enlist`, NPC branch | `A/sv_enlist.lua:56-77` | `self.Soldier.New (ent, self, team)` becomes `ent:SoldierPort (self, team)`; `ent.Brain = entry.npc` becomes `ent:Enlisted (entry)` (step 4) |
| `Controller:Discharge` | `A/sv_enlist.lua:238` | `ent.Brain = nil` becomes `ent:Discharged ()` for a non-player (step 4) |
| `OnNPCKilled` hook `ws_aiwar` | `A/sv_enlist.lua:506` | Removed. The entity's `OnDeath` calls `War ():Fallen (self, attacker)`, then `War ():Discharge (self)`, as `player_beachbot`'s `OnDied` does (step 5) |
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
   entity calls it. The war is reached as `player_beachbot` reaches it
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
   it into `player_beachbot/` for symmetry waits for slice 3's trait, which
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
the war's `battle_brawlers.punt` and `includes.nbdebug.model`, and
`base_nextbot2`'s locomotion model. Sandcastle names none of those
(`tests/ws_sandcastle_stands_alone_test.lua`), so the trait is Wetsands':
`addons/sandcastle/gamemodes/wetsands/gamemode/includes/trait_soldier.lua`,
taken with `include ("wetsands/gamemode/includes/trait_soldier.lua")`, in the
same form as `trait_teamplay`.

**What "applied to the class and to the entity" means.** A soldier has two
objects: its holder (the `npc_nextsoldier` entity, or the `player_beachbot`
input controller class) and its port (the object the orders drive, `entry.soldier`). The
port stays an object separate from the holder (§2.5: the port's `LookAt`,
`HoldStill` and `Hop` take different arguments from the entity's methods of the
same names). So the trait is applied in two places:

- **To each port class**, it adds the shared half: the 35 methods the bot port
  inherits today (34 from `A/sv_soldier.lua`, plus `UseGadget` from
  `A/sv_gadgets.lua`) and their gadget table. They are copied in rather than
  inherited. This is how `includes.flag.soldier`'s `Apply (class)` already gives
  a port class `HasTheFlag` and the rest (`gamemode/sv_next_soldiers.lua:45`,
  `entities/entities/npc_ctfbot.lua`). The port classes are `npc_nextsoldier`'s
  `Port` (`sv_port.lua`) and the war's `BotSoldier` (`A/sv_bot_soldier.lua`).
- **To each holder**, it adds the methods that keep the war's entry:
  `Enlisted`, `Discharged` and `Enlistment`. Today `npc_nextsoldier/init.lua:39-41`
  and `player_beachbot/init.lua:70-72` each write them out separately. The holder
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
`ReleaseManhack`, `PuntEnemy`), and folded `battle_brawlers.punt` into the trait
as a local function. The text below the table keeps the names of its time.

| Name | What |
|---|---|
| `Trait.ARRIVED` | `64`, as `A/sv_soldier.lua` returns it today. `A/sv.lua` hands it to `sv_report` |
| `Trait.CreatePort (class)` | Copies every shared method into `class`, a port class, and returns `class`. The class's own methods are defined after this call, so each one replaces the shared method of the same name, as inheritance does today |
| `Trait.CreateEntity (ENT)` | An entity class's `ENT:Enlisted (entry)`, `ENT:Discharged ()` and `ENT:Enlistment ()`, on `self.state.enlisted` (`base_nextbot2`'s per-bot table) |
| `Trait.CreateInputController (BOT)` | Removed since: the same three in a NextBot2 input controller's form, `BOT:Enlisted (me, entry)`, `BOT:Discharged (me)` and `BOT:Enlistment (me)`, are `nextsoldier_bot`'s, which `player_beachbot` derives from, on the input controller's `self.state.enlisted` |

Both forms add functions to the class and nothing else. A table on
`ENT` would be copied into each entity (§4.1.2, step 6's first fault), and
GMod's `table.Merge` would follow it on reload (the second fault).

**The trait's top level loads no feature.** The bot class includes the trait on
every map (NextBot2's folder scan), and today it loads none of the war's models
until first use (§3.3). So the trait reads `includes.nbdebug.model` (for `Mark`)
and `battle_brawlers.punt` (for the punt gadget) on first call, and holds them in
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
| Methods mixed into a port class | `includes/flag/soldier.lua`'s `Apply (class)` | Followed: `Trait.Port (class)` |
| Keeping a port class across a reload | `npc_nextsoldier/sv_port.lua:12-16` (`scripted_ents.GetStored`, refilled in place) | Used unchanged: the refill now calls `Trait.Port (Port)` |
| A brain class reaching its live bots after a reload | `nextbot2.player.Refresh` | Used unchanged |
| Reloading a changed file live | `addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua` (`Classify`, kinds `entity`, `nextbot`, `feature`) | Extended: a `trait` kind (step 4). Today the file is refused as a gamemode root file (`sv_reload.lua:184`) |

No new mechanism beyond the trait file itself.

#### 4.2.1 Tests first (each seen failing)

- `tests/aiwar_soldier_trait_test.lua`, new, in the war group (`aiwar_*`):
  - The trait exists at `wetsands/gamemode/includes/trait_soldier.lua`, and
    `battle_brawlers/sv_soldier.lua` and `sv_gadgets.lua` do not exist.
    `dofile` under a fresh environment returns a table with `Port`, `Apply`,
    `ApplyBrain` and `ARRIVED == 64`, and sets no global.
  - Loaded, the trait calls `WS.require` for no `features.*` module. A fake
    `WS.require` records the names. The first `Mark` reads
    `includes.nbdebug.model`, and the first punt reads `battle_brawlers.punt`.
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
  - The holders. `player_beachbot/init.lua` and `npc_nextsoldier/init.lua` define
    none of `Enlisted`, `Discharged` and `Enlistment` themselves (text check), and
    both classes have all three. Loaded with `T.LoadEntity` and the bot-class
    loader of `aiwar_bot_class_test`, neither calls `WS.require` for a
    `features.*` module that it did not call at the base commit. The test
    records the base commit's list.
- `tests/dev_reload_trait_test.lua`, new, in the tooling group (`dev_*`):
  - `Classify` of `addons/sandcastle/gamemodes/wetsands/gamemode/includes/trait_soldier.lua`
    is a `trait` reload, not refused. It names `npc_nextsoldier` (an entity
    folder), `player_beachbot` (a nextbot class) and the `aiwar` feature, because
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
     `npc_nextsoldier/sv_port.lua:3-5, 56` and `player_beachbot/init.lua`.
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
   - `player_beachbot/init.lua:70-72` becomes `Trait.ApplyBrain (BOT)`.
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
     (`"entity npc_nextsoldier"`, `"nextbot player_beachbot"`,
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
   naming `entity npc_nextsoldier`, `nextbot player_beachbot` (listed twice)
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
- `npc_nextsoldier` and `player_beachbot` get `Enlisted`, `Discharged` and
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
   is. That belongs with moving the class into `player_beachbot/`.

### 4.3 Slice 4: the behaviours in a soldier folder

The war's behaviours stop being a part of the `aiwar` feature. They become a
folder of the soldier's own, `entities/soldier/` (Wetsands'), beside
`entities/entities/npc_nextsoldier/` and `entities/nextbots/player_beachbot/`.
Neither body owns it. Each soldier's tree is still made from the names
`action_registry` holds, and no registry name changes, so
`wartactics.scenarios`, `wartactics.monitors` and `wartactics.bridge` are not
touched. `A/nextsoldier/` is gone when the slice is done.

Today (measured 2026-12-13, `indev`):

- `A/nextsoldier/behaviors.lua` is 2,322 lines and one `module (...)`,
  `battle_brawlers.nextsoldier.behaviors`. It is three things at once:
  - **the doctrine**: the roles (`ROLES`, `EXPLORE_ROLE`), their goal geometry
    (`Ring`, `Lateral`, `GateSpot`, `Across`, `EntryPoint`, `SupportSphere`,
    `Focus`, `EnemyLine`), the payload doctrine (`PAYLOAD`) and about a hundred
    exported names. Eight scenario files, `sv_report`, `sv_missions`,
    `inspect` and the bot class read these;
  - **the actions**: 13 registered names (`Travel`, `Chase`, `Objective`,
    `Idle`, `WeakTravel`, `Humiliated`, `SeekAndDestroy`, `RetreatToCover`,
    `FindHealth`, `CallMedic`, `OpenDoor`, `StrategyMonitor`, `WarSoldier`),
    plus the unregistered side monitors and per-job `Objective` subclasses it
    makes as they are first asked for (`SIDE_OF`, `OBJECTIVE_OF`);
  - **the variant** `games.npc.nextbot` runs (`KIND`, `NewState`,
    `InitialAction`) and the `HOST` `wartactics.monitors` asks.
    `Controller:Enlist` hands the module itself to `NpcSystem.Npc.New`
    (`A/sv_enlist.lua:51, 70`).
- `sniper.lua` (102 lines) registers `SniperLurk` and `SniperAttack`.
- `legs.lua` (184) and `threats.lua` (74) are not actions. Each is an
  `Extend (Map, BotSoldier)` that adds methods to the bot's port class
  (`A/sv.lua:181-182`): the legs' port (`LegsHeadFor`, `LegsPace`, ...) and the
  threat judgement (`ThreatTier`). The NPC has neither.
- The module's table is also what `wartactics.tuning` tunes: `sv_commands.lua:166`
  hands it to the tuner as `orders`, which sets 17 of its constants by name
  while the war runs (`addons/wartactics/lua/wartactics/tuning.lua:46-62`).
  The module's functions read them as module globals, so a set value is read
  at the next call.
- The behaviours reach the war through three calls only, all on `state.war`:
  `Field` (22 places), `FireTeamMembers` and `Member`. They name no `WS`, no
  hook, no convar and no `Controller`.
- `dev.reload` refuses all four files today. `Classify`'s feature pattern
  takes one folder under `features/<f>/` (`sv_reload.lua:251`), so
  `battle_brawlers/nextsoldier/x.lua` falls through to "a root file" (`:267`).
- All four are sent to clients, as every file under `features/` not named
  `sv*` is (`includes/system/features.lua`'s `Ships`), though no client runs
  them.

History searched for this slice:

- "Why do the war's behaviours live in `battle_brawlers/nextsoldier` rather than
  in the soldier?" `95737534` (2026-10-28: "the war owns its behaviours and
  gives them to NextSoldier through a registry"), `e4de21ed`
  (`battle_brawlers.orders` became `ns_behaviors`), `e6f48960` and sandcastle
  `a21a22b` (2026-12-07: the war's "consumers of NextSoldier's legs and
  behaviours" gathered in `battle_brawlers/nextsoldier/`). §0 supersedes the
  first; the others are renames. This is the module's fourth name.
- "Why is an action's name owned by one file, and what happens when a file
  that registers actions is loaded again?" `e59cbdcf` (the registry refuses a
  name another file claims), `b68949ac` (a name registered again is refilled
  in place: cleared, then filled) and `8b60adba` (`dev.reload` of folder
  entities). These constrain the slice: risks 17 and 19 in §2.

**The folder**, `addons/sandcastle/gamemodes/wetsands/entities/soldier/`. It
is the server's alone, as `entities/nextbots/` is: nothing of it is sent to
clients. GMod's own loader reads only `entities/entities/`, `weapons/` and
`effects/` and ignores it. (As built, the modules make no global: §4.3.3.) Each file is a `module (...)` named
`entities.soldier.<file>`, loaded once by `WS.require`, as a feature's models
are. The files, in the order they may require one another (a file requires
only files above it):

| File | Holds | From (about) |
|---|---|---|
| `doctrine.lua` | What a scenario's doctrine is written in, and what the war reads of a soldier's job. The gaits (`WALK`, `RUN`, `PANIC`, `RUSH`). The roles' numbers and goal geometry (`Lateral`, `Ring`, `GateSpot`, `SupportSphere`, `InSphere`, `EntryPoint`, `Across`, `Behind`, `Focus`, `EnemyLine`). `ROLES`, `EXPLORE_ROLE`, `PickPatient`, `DoctrineOf`, `Goal`, `PAYLOAD`, `Snipes`, `SPECIAL_KINDS`. All 17 constants the tuner names. No action, no registry | `behaviors.lua:114-655`, `:1297-1324`, `:1421`, `:1859` |
| `situation.lua` | What more than one file's actions ask of a soldier's situation: `TeamContact`, and the local helpers that two files use, now exported (`OrdersRun`, `Halt`, `Lying`, `MusterLanes`, `AskInterrupted`, `RunsUnder`, `StageRole`, `StopFollowing`). The form is `nextsoldier.squad.behaviors.legs`' ("what the squad's own leggings' actions share") | `:541-655` in part, `:1015` |
| `travel.lua` | `Travel`, `Chase`, `OpenDoor`; `ChaseWanted`, `CHASES`, the stuck remedies' numbers, the `WANDER` and `PATROL` trip profiles | `:656-960`, `:2209-2228` |
| `objective.lua` | `Objective` whole (the job, its queries, following, roaming, cover, regroup, muster, the ambush and assault, the fight) and `Idle`; `ObjectiveFor` | `:960-1853` |
| `retreat.lua` | `RetreatToCover`, `FindHealth`, `CallMedic`; `Treated` | `:2067-2208` |
| `carnage.lua` | After the round: `Humiliated`, `SeekAndDestroy`, `WeakTravel`; `Hunting`, `HUNT_CLOSE` | `:1895-2066` |
| `sniper.lua` | `SniperLurk`, `SniperAttack`, unchanged | `sniper.lua` |
| `intention.lua` | The tree's root and what makes a soldier's tree: `WarSoldier`, `StrategyMonitor`, the sides (`SideFor`), `WatchPoint`, `JobOf`, `HOST`, and the variant (`KIND`, `NewState`, `InitialAction`). It requires every file above by a line written by hand, so requiring it registers every action | `:1-113`, `:1846-1893`, `:2230-2322` |
| `bot_legs.lua` | `Extend (Map, BotSoldier)`: the legs' port over the bot's port class, unchanged | `legs.lua` |
| `bot_threats.lua` | `Extend (Map, BotSoldier)`: the threat judgement, unchanged | `threats.lua` |

Every function, class and constant moves word for word. What changes is only
how a name from another file is read: `Doctrine.REGROUP_RANGE`,
`Situation.Halt (state, me)`, `Travel:New (...)` on a class taken at the
file's top with `action_registry.Get ("Travel")`. Where the table does not
name a constant or a helper, the rule places it:

- a name read by one file is that file's, a `local` if it was one;
- a function read by two or more files is `situation.lua`'s, exported;
- a constant read by two or more files is `doctrine.lua`'s if the war, a
  scenario or the tuner reads it, else the lowest reading file's;
- a class's methods are all in the file that extends it. `Objective` is not
  cut across files (risk 19).

The largest file falls from 2,322 lines to about 900 (`objective.lua`).

**How it loads.** No scan, and no `init.lua`:

- `A/sv_enlist.lua:8` requires `entities.soldier.intention` as the feature
  loads, where it requires `battle_brawlers.nextsoldier.behaviors` today.
  `intention.lua` requires its seven parts, a line each, as `behaviors.lua:106`
  requires the sniper's today.
- `A/sv.lua:181-182` requires `entities.soldier.bot_legs` and `bot_threats` and
  calls each one's `Extend`, as today.
- A map with no war loads none of it: neither body requires an action's file
  as it registers (§2.14 again). `player_beachbot` reads `doctrine` (for `WALK`)
  on first use, where it reads the whole module today (`init.lua:52`).
- `shared_loader.lua`'s `ModuleFile` (`:48`) learns one rule: a module named
  `entities.<...>` is the gamemode's `entities/<...>.lua`, so
  `WS.ModuleFile ("entities.soldier.doctrine")` is
  `"wetsands/entities/soldier/doctrine.lua"`. The rule goes in `ModuleFile`,
  not `LoaderFile`: to `LoaderFile`'s other callers a path that starts
  `entities/` is an addon's entity on the LUA root. `tests/harness.lua`'s
  `Path` (`:95`) learns the same rule.

**How each body names them.** By registry name, through the tree's root,
unchanged:

- `Controller:Enlist` makes the tree for both bodies with
  `NpcSystem.Npc.New (Intention, { war, member, behaviors }, port, engineBehavior)`,
  where `behaviors` is `nextbot2.behavior.action.Registered ()`
  (`A/sv_war.lua:163`). `Intention.InitialAction` asks it for `"WarSoldier"`.
  Everything below comes from the registry or from `wartactics.bridge`.
- `wartactics.monitors` suspends for `Humiliated`, `SeekAndDestroy`,
  `RetreatToCover`, `CallMedic` and `OpenDoor` by name, as today.
- The bot's legs are NextSoldier's own (`gib_behaviors.LegsAtEase`,
  `A/sv_bots.lua:85`).
- No file of either body's folder names a file of `entities/soldier/` but the
  bot class's lazy read of `doctrine`. No file of `entities/soldier/` names a
  body's class.

Who makes the tree does not move in this slice. It is one call in `Enlist`,
and its arguments (`war`, `member`) are the director's seam, which slice 5
replaces (judgment call 5).

**What of `A/` is left pointing at the folder.** Four modules, and a test
holds the list:

| Reader | Reads | Of |
|---|---|---|
| `sv_enlist.lua` | the variant handed to `Npc.New`; `Snipes` | `intention`; `doctrine` |
| `sv.lua` | `Extend (Map, Controller.BotSoldier)`, twice | `bot_legs`, `bot_threats` |
| `sv_report.lua` | `JobOf`; `Focus`, `SupportSphere` | `intention`; `doctrine` |
| `sv_missions.lua`, `inspect.lua` | `SPECIAL_KINDS`; `REGROUP_RANGE` | `doctrine` |
| `sv_commands.lua` | the tuner's `orders` table | `doctrine` |
| `scenario/*.lua` (eight) | the roles' numbers, `Ring`, `GateSpot`, `EXPLORE_ROLE`, `PAYLOAD`... | `doctrine` |

A reader's local is named for what it requires (`Doctrine`, `Intention`), not
`Orders`. `scenario/arena.lua` requires the module and reads nothing of it:
its line goes, unless `aiwar_arena_test` shows it relied on the actions being
registered, in which case it requires `intention` and says why.

The folder still reads the war's pure models: `battle_brawlers.model` (the role
names), `battle_brawlers.health`, `battle_brawlers.sniper` and
`includes.nbdebug.model` (the marks). They stay where they are. So does
`state.war`: what the actions ask of it (`Field`, `FireTeamMembers`, `Member`)
is the port slice 5 gives the director, and a test records the three names.

**What state the behaviours keep on the soldier.** None of it has to move:

- A soldier's `state` is made by `NewState`: `{ war, member, behaviors, host }`,
  plus the forty or so fields its actions write (`tactic`, `goal`, `element`,
  `coverSpot`, `job`, `heard`...). It belongs to the `Npc` object in the
  soldier's entry (`entry.npc.state`).
- The soldier holds its entry since slices 1 to 3: an NPC in
  `self.state.enlisted`, a bot in its input controller's (`trait_soldier.lua`'s
  `CreateEntity`; `nextsoldier_bot`'s `Enlisted`, `Discharged` and `Enlistment`).
  The roster holds `true`.
- `state.host` is `HOST`, built once as `intention.lua` loads. It moves with
  that file.
- `me`, in every hook, is the soldier's port (`entry.soldier`). The folder
  calls about 40 of its methods and no entity method.
- The readers of a soldier's state from outside (`sv_report`, `inspect`, the
  nbdebug overlay, the workbench's probes) read `entry.npc.state`, unchanged.

So no field or method is added to any entity, base or not.

**The reload story.** Today: refused. After:

- `dev.reload` knows the folder as a kind of its own, `soldier`. Any changed
  file of it reloads every `entities.soldier.*` module this map has loaded,
  once, in name order, each by the existing `ReloadModule` (`sv_reload.lua`):
  the chunk runs again, `module (...)` keeps its table, and
  `action_registry` refills each registered class in place, so a live action
  runs the new hooks at its next update. Reloading all of them resets the
  caches a single file would leave stale (`OBJECTIVE_OF` is keyed by
  `doctrine`'s role tables).
- What a reload does not reach until a soldier's tree is made again (a bot's
  next life, an NPC's next enlistment): its `state.host`, its side monitor and
  its per-job `Objective` subclass, which are unregistered classes made per
  doctrine.
- `bot_legs.lua` and `bot_threats.lua` take effect only when the feature runs
  again and calls `Extend` on a new `BotSoldier`: name `A/sv.lua` in the same
  `dev.reload`. A bot takes them with its next life's port, as it takes the
  trait (§5, D). This ends when the bot port moves into its class (slice 5).
- The scan finds the folder: `Stamps` walks `<gamemode>/entities/soldier/`.
- Not by `dev.reload`: the move itself. The registry refuses a name
  registered from another file than the one that has it (risk 17), so a server
  that loaded the old files takes each of steps 2 to 6 by a map change.
- vfs: `sh_mounts.lua` gains `vfs.AddMount ("SO", "E/soldier/")`, so a part is
  `SO/travel.lua` to `dev.reload`, the tests and the docs.

**Existing facilities** (`gmod-reuse`):

| Need | Covered by | Use |
|---|---|---|
| A file loaded once, read by many | `WS.require` and `module (...)` (`shared_loader.lua:53`), `T.require` (`tests/harness.lua:122`) | Extended: `ModuleFile` and `Path` resolve `entities.<...>` (step 1) |
| Classes named across files and bodies | `action_registry` (`Register`, `Get`, the owner rule, the refill) and `nextbot2.behavior.action.Extend` | Used unchanged |
| Helpers several action files share | `nextsoldier.squad.behaviors.legs` | Followed: `situation.lua` |
| Reloading a module live | `sv_reload.lua`'s `ReloadModule` | Used unchanged, by a new kind in `Classify` and one line in `Stamps` |
| A short name for a folder | `vfs.AddMount`, an alias of `E` (`sh_mounts.lua`) | One line |
| Which suite checks a file | `tests/suites.lua` | `E .. "soldier/"` claimed by the war group |
| A part's free names | LuaJIT's bytecode listing, `luajit -bl` | Read by a test (§4.3.1) |

No new mechanism: no loader of the folder's own, no base class, no wrapper
over the registry.

#### 4.3.1 Tests first (each seen failing)

Each case names the step it comes in with. It is written at that step's
start and seen failing before the step's code.

- `tests/aiwar_soldier_folder_test.lua`, new, in the war group (`aiwar_*`):
  - (step 1) `T.Path ("entities.soldier.doctrine")` is
    `addons/sandcastle/gamemodes/wetsands/entities/soldier/doctrine.lua`.
    `shared_loader.lua`, run over fakes of `GM`, `WS.Logger`, `CompileFile`
    and `include`, gives `WS.ModuleFile ("entities.soldier.doctrine") ==
    "wetsands/entities/soldier/doctrine.lua"`, and still
    `"wetsands/gamemode/battle_brawlers/model.lua"` and
    `"wetsands/gamemode/includes/gameplay/teams.lua"` for the names that have
    them today.
  - (step 2) `gamemode/battle_brawlers/nextsoldier/` does not exist. No Lua
    under `addons/sandcastle/`, `addons/sandcastle_dev/`, `addons/wartactics/`
    or `tests/`, and no file under `.workbench/bin/`, names
    `battle_brawlers.nextsoldier` or `battle_brawlers/nextsoldier`.
  - (step 2) Nothing lost. The base commit's module is recorded in the test
    as name -> type (every key of `battle_brawlers.nextsoldier.behaviors`,
    printed once by the harness at step 0). Every recorded name is a key, of
    the same type, of exactly one module of the folder. The test compares no
    constant's value: the tuning is held by the move being word for word, in
    review, not by a pin.
  - (step 2) The registry. Each of the 15 names (the 13 above,
    `SniperLurk`, `SniperAttack`) exists, with the base it had
    (`BaseOf ("WeakTravel") == "Travel"`), and `action_registry.Check ()`
    passes. From step 6, each is defined in the file the table gives it
    (`debug.getinfo (class.Init or class.Update, "S").short_src`).
  - (step 2) Lazy. After `T.LoadEntity` of `npc_nextsoldier/init.lua` and
    the bot class's load (`aiwar_bot_class_test`'s loader), `package.loaded`
    has no `entities.soldier.*`.
  - (step 2) Clients. `games.system.features`' `ClientFiles` over
    `CLIENT_DIRS` lists no file of the folder.
  - (step 3, and each step after for the file it adds) No free name. For
    each file of the folder, `luajit -bl` of it: every global it reads
    (`GGET`) is one it sets at its own top level (`GSET`), after its
    `module (...)`. A helper or constant left behind in another file would
    read as nil only when its line ran, which for the ambush, the assault
    and the carnage no other test may reach (risk 22).
  - (step 3) The tuner. A `wartactics.tuning` tuner made with
    `orders = Doctrine` sets `REGROUP_RANGE`, and `Doctrine.REGROUP_RANGE` is
    the new value. Every name `tuning.lua` declares for `orders` (read from
    its text) is a key of `doctrine.lua`. No file of the folder binds one to
    a local (`local [%w_, ]+=%s*Doctrine%.<NAME>` for each).
  - (step 6) The folder is exactly the ten files of the table.
  - (step 6) Who reads whom. Read from the files' text:
    - `doctrine.lua` requires no `entities.soldier.*` and names neither
      `action_registry` nor `Extend`;
    - a file requires only files above it in the table, and none but the
      tests and `A/sv_enlist.lua`, `A/sv_report.lua` require `intention`;
    - under `gamemode/battle_brawlers/`, the only modules of the folder named
      are `doctrine`, `intention`, `bot_legs` and `bot_threats`, and
      `scenario/*.lua` name `doctrine` alone;
    - `entities/entities/npc_nextsoldier/` names none, and
      `entities/nextbots/player_beachbot/` only `doctrine`;
    - the folder names no `npc_nextsoldier`, `player_beachbot`, `WS.`,
      `hook.`, `Controller` or `GetConVar`; of `features.*`, exactly
      `battle_brawlers.model`, `.health`, `.sniper` and `includes.nbdebug.model`;
      and of `war:`, exactly `Field`, `FireTeamMembers` and `Member`.
- `tests/dev_reload_soldier_test.lua`, new, in the tooling group (`dev_*`),
  over the fakes `dev_reload_trait_test` uses:
  - (step 1) `Classify` of `wetsands/entities/soldier/travel.lua` is a
    `soldier` reload, not refused; so is the repo path
    (`addons/sandcastle/gamemodes/wetsands/entities/soldier/travel.lua`) and
    the virtual one (`SO/travel.lua`). `wetsands/entities/weapons/x.lua` and
    `wetsands/gamemode/soldier.lua` classify as they do at the base commit.
    The case is needed: `Classify` cuts a path by the length of the
    gamemode's root (`:250`), and `entities/` is as long as `gamemode/`, so
    today the folder's file reads as the gamemode's `soldier/travel.lua`.
  - (step 1) Two changed files of the folder make one reload. With
    `entities.soldier.doctrine` and `.travel` in `package.loaded` and
    `.carnage` not, the reload runs those two, in name order, and reports
    the third as not loaded on this map.
  - (step 1) The scan's stamps include the folder's files.
  - (step 4) Over the real `action_registry` and `travel.lua`: with a live
    `Travel` instance held, the reload leaves the class the same table, and
    the instance's `Update` is a new function.
- `tests/ws_mounts_test.lua`: (step 1) `SO/travel.lua` resolves on `LUA` to
  `wetsands/entities/soldier/travel.lua`.
- These change because the code they load or name has moved. Each change is
  only a require line, a file path, or `Orders.<name>` becoming
  `<Module>.<name>` for a name that moved; no case's body changes otherwise,
  and the commit says so (`git diff --word-diff` shows nothing else):
  - `tests/features_aiwar_nextsoldier_behaviors_test.lua` (2,098 lines)
    becomes `tests/aiwar_soldier_behaviors_test.lua` at step 2 and stays one
    file. Its last case's source list (`:2070`) names the folder's files.
  - `aiwar_koth_test`, `aiwar_sniper_test`, `aiwar_explore_job_test`,
    `aiwar_points_test`, `aiwar_controller_test`, `aiwar_carnage_test`,
    `features_aiwar_scenario_test`, `features_aiwar_inspect_test`,
    `wartactics_tuning_test` and `tests/fake_points.lua`: their require.
  - `aiwar_bot_legs_test`, `aiwar_bot_threats_test` and
    `aiwar_bot_soldier_test`: the two files' paths and module names.
  - `wartactics_monitors_test.lua:89` asserts that the monitors load without
    the war's behaviours by the old module's name. It names
    `entities.soldier.intention`, or it would pass by asserting nothing.
  - `aiwar_soldier_trait_test`'s recorded list of what the bodies require
    (the bot class's `Models`) and `aiwar_bot_class_test`'s fake `WS.require`.
  - `ws_nextsoldier_reads_test`: its root gains `entities/soldier/`, and its
    last case also finds `nextsoldier.behavior.gib_behaviors`, which only
    `bot_legs.lua` reads. Without this the folder's reads of NextSoldier
    leave the guard.
  - `tests/suites.lua`: the war group claims `E .. "soldier/"`.
  - `tests/vfs_test.lua:28-29, 157`: the sample paths of its fake file system
    name the old folder; they follow it.
- These stay green unchanged: `aiwar_npc_soldier_test`, `aiwar_soldier_contract_test`,
  `aiwar_hostage_test`, `aiwar_ctf_test`, `aiwar_mvm_test`, `aiwar_defuse_test`,
  `aiwar_arena_test`, `aiwar_freeform_test`, `wartactics_*` but the two named,
  `addons_wartactics_test`, `nextsoldier_*`, `foundation_layers_test` (the
  folder is in none of its trees, as a feature's models are in none, and no
  ranked module names it), `ws_sandcastle_stands_alone_test`,
  `client_shipping_test`, `local_before_use_test` (it walks `entities/`
  already), `dev_reload_trait_test`, `dev_reload_entity_test` and
  `dev_reload_nextbot_test`.

Run `.workbench/bin/check/check_lua.sh foundation war tooling` at step 1
(the loader is the foundation group's source), then `war tooling ws
nextsoldier` (or `--changed`) at each step after. Never `all`. Format the Lua
that moves with `.workbench/bin/check/lua_format.py`.

#### 4.3.2 Steps (each one commit, behaviour preserved)

Each step is a commit in `addons/sandcastle` (`indev`) and one in the
superproject (`indev`) that pins it and carries the tests and the workbench.

0. **Baseline, and the lists** (no commit; the numbers go into step 2's
   message). On dev server instance 1, ctf_2fort, `mp_timelimit 0;
   mp_winlimit 0; mp_maxrounds 0`:
   - before anything of this slice is loaded, `lua_run` `return type (entities)`
     is `"nil"` (risk 21); as built it stays `"nil"` after (§4.3.3);
   - 16 NPCs (`ns_soldiers_actor npc`, `mp_aiwar_team_size 8`), then 16 bots,
     150 s each from the war's start: ticks a second, `aiwar_tick_probe`
     (the war's ms/s, its spread, a tick's p99), deaths and spawns, new
     `lua_errors`, each soldier's stack;
   - over each run, the set of action names seen in any stack, sampled every
     5 s (the live check compares it).

   §4.2.2 step 5's run stands as the tick baseline if `indev`'s head has not
   changed the war since. From the harness, print the two lists the tests
   record: the old module's keys with their types, and the 15 registered
   names with their bases.
1. **The loader, the reload and the mount know the folder.** No file moves.
   - `shared_loader.lua`: `ModuleFile` resolves `entities.<...>` under the
     gamemode's folder. `tests/harness.lua`: `Path` the same.
   - `sv_reload.lua`: `Classify` returns `{ kind = "soldier" }` for
     `^[%w_]+/entities/soldier/[%w_]+%.lua$`, matched before the cut at
     `:250`; `Once` gives it one reload however many files changed; it runs
     `ReloadModule` for each loaded `entities.soldier.*` in name order, in
     `ORDER` with `module`; `Stamps` walks the folder. The `dev-workbench`
     skill's index line for `dev.reload` follows
     (`tests/dev_library_index_test.lua` holds it).
   - `sh_mounts.lua`: the `SO` mount, and its line in the header.
   - `tests/suites.lua`: the war group's claim.
2. **The four files move, whole.** A rename and nothing else:
   - `behaviors.lua` becomes `entities/soldier/intention.lua`, still 2,322
     lines; `sniper.lua` keeps its name; `legs.lua` and `threats.lua` become
     `bot_legs.lua` and `bot_threats.lua`. `A/nextsoldier/` is deleted.
   - Every reader names the new module: the 14 files of `A/` above,
     `player_beachbot/init.lua:52`, and the tests listed. For now all of them
     require `intention`.
   - Comments that name the old path follow: `A/model.lua:6, 42, 177`,
     `A/health.lua:2`, `A/sniper.lua:5`, `A/sv_obstacles.lua:24`,
     `A/sv.lua:7, 180`, the scenario files' headers, and
     `tests/nextsoldier_responserules_test.lua:338`.
   - `ws_nextsoldier_reads_test`'s root widens here.
3. **`doctrine.lua` is cut out**, with the tuner's 17 constants, and its
   readers take it: the eight scenario files, `sv_missions`, `inspect`,
   `sv_commands`' tuner, `sv_report`'s and `sv_enlist`'s doctrine reads, and
   the bot class's `WALK`. Their locals become `Doctrine`. What is left in
   `intention.lua` reads `Doctrine.<name>` where it read a module global. The
   no-free-name case comes in here, for both files.
4. **`situation.lua` and `travel.lua` are cut out.** `intention.lua` requires
   both. The reload's live-instance case comes in here.
5. **`objective.lua` is cut out**, whole.
6. **`retreat.lua` and `carnage.lua` are cut out.** What is left is
   `intention.lua` as the table has it: the root, the sides, the variant, and
   its seven require lines. `sv_report` and `sv_enlist` are its only readers
   in `A/`. The folder-shape and who-reads-whom cases come in here.
7. **The docs follow.** `CLAUDE.md`'s Layout gains the folder's row.
   `docs/nextsoldier-behaviours-plan.md` is marked superseded by this plan's
   §0. `docs/aiwar-command.md` names the folder where it names the file.
   `addons/nextsoldier/docs/ARCHITECTURE.md` §1.1, if it names the war's
   behaviours' file. An entry in `docs/indev-review.md`.
8. **Live check** on dev server instance 1, ctf_2fort, 8v8, never more. Load
   the branch by `change_map` with `after="mp_timelimit 0; mp_winlimit 0;
   mp_maxrounds 0"`, never by `dev.reload` (risk 17). 16 NPCs, then 16 bots,
   150 s each. Pass means, for each body:
   - ticks a second within 1 of step 0's. `aiwar_tick_probe`'s war ms/s no
     worse than step 0's by more than twice its spread; outside that, the
     saved-fight bench at 8v8 (`aiwar_bench.py`) decides, since the war's cost
     moves more between runs than between versions (`docs/indev-review.md`);
   - all 16 enlisted, every stack whole from `WarSoldier` down, no new
     `lua_errors`, deaths and spawns comparable to step 0's;
   - one `lua_run`: each of the 15 names is registered and defined in its
     file of the table (`short_src` ends `entities/soldier/<file>.lua`);
     `package.loaded` has no `battle_brawlers.nextsoldier.*`; each soldier's
     `Enlistment ().npc.state.host` is `intention.lua`'s `HOST`;
   - the actions seen in the stacks over the run include every one step 0
     saw. Then force the round's end (`dev`'s round controls): the losers'
     stacks show `Humiliated` and the winners' `SeekAndDestroy`, so
     `carnage.lua` has run. With bots, a sniper's stack shows `SniperLurk`
     (`mp_allow_sniper_ai_on_ctf 1` on ctf_2fort), and one bot hurt below
     `RETREAT_HEALTH` shows `RetreatToCover` within the run;
   - the tuner: the war's tuning command sets `REGROUP_RANGE`, and
     `package.loaded ["entities.soldier.doctrine"].REGROUP_RANGE` reads the
     value; set it back;
   - `dev.reload ({ files = { "SO/travel.lua" } })` returns a `soldier`
     reload naming the loaded modules, and refuses nothing. A live soldier's
     running `Travel` has a new `Update` and the same class table. No
     `lua_errors` in the 60 s after;
   - with bots, `dev.reload ({ files = { "SO/bot_legs.lua", "A/sv.lua" } })`:
     a bot enlisted afterwards has the new `LegsPace`; no `lua_errors`;
   - `lua_run` `return type (entities)` is `"nil"`, and `package.loaded` has
     the folder's ten `entities.soldier.*`: the modules made no global
     (§4.3.3; as first planned this read the global `module` made).

   Afterwards set `ns_soldiers_actor` and `mp_aiwar_team_size` back. Record
   the numbers in this section.

**Done when:**

- `entities/soldier/` holds the ten files of the table, the largest about 900
  lines, and `gamemode/battle_brawlers/nextsoldier/` is gone;
- the 15 registry names are unchanged and `addons/wartactics` has no commit
  from this slice;
- `A/` names only `doctrine`, `intention`, `bot_legs` and `bot_threats`; the
  scenario files name `doctrine` alone; neither body's folder names an
  action's file;
- no entity, base or not, has a new field or method;
- `dev.reload` reloads the folder, and clients are sent none of it;
- §4.3.1 passes, and step 8 passes for NPCs and for bots.

**Judgment calls the operator may want to revisit:**

1. `Objective` stays one class in one file of about 900 lines. Its muster,
   special missions and fight are method families that call one another
   through `self`, and a class whose methods sit in two files is emptied by a
   reload of the first (risk 19).
2. All 17 of the tuner's constants live in `doctrine.lua`, ten of them read
   only by `objective.lua`. The other way was a second tuning group in
   `wartactics.tuning`, which this slice leaves untouched.
3. `battle_brawlers.health` stays a model of the war's, though `retreat.lua` is
   its only reader. The operator folded `battle_brawlers.punt` into the trait as
   a local function in the same case; `health` has a test of its own
   (`features_aiwar_health_test`), which folding would lose.
4. `PAYLOAD` stays in `doctrine.lua`, though `A/scenario/payload.lua` is where
   the other scenarios' doctrines suggest it belongs. Six tests read it there.
5. `Controller:Enlist` still makes each soldier's tree. A body making its own
   would be one call moved, with `war` and `member` passed through: it moves
   with the director's port in slice 5.
6. The reload reloads the whole folder for any changed file, rather than one
   module a file. It costs nothing and leaves no cache stale.
7. The big test stays one file. Cutting it along the folder's files would
   rewrite its fixtures in the slice that most needs it unchanged.
8. The mount is `SO`. `NS` would read as NextSoldier's, whose mount is `NB`.

#### 4.3.3 What was built (2026-12-13)

Steps 1 to 7, on `indev`. Step 8 (live) is the operator's.

| Step | sandcastle | superproject |
|---|---|---|
| 1 the loader, the harness, the reload | `6900332` | `3d2c9d42` |
| 2 the four files move, whole | `1722d50` | `12052713` |
| 3 `doctrine.lua` | `d7b1cd8` | `66cb0adc` |
| 4 `situation.lua`, `travel.lua` | `700b223` | `fef2586a` |
| 5 `objective.lua` | `b51d711` | `0d4dc916` |
| 6 `retreat.lua`, `carnage.lua` | `c504d45` | `6518b272` |
| 7 the docs | none | this commit |

No commit in `addons/wartactics`, `addons/nextsoldier` or `addons/foundation`;
no Rust changed; no registered name changed.

**The modules make no global** (the operator's change to the plan,
2026-12-13: "no new global"). The files are still `module (...)` files named
`entities.soldier.<file>`, the name being the path under the gamemode's
folder as every other module's is. What changed is the loader: Lua's `module`
builds a new module's dotted name in the globals only when `package.loaded`
has no table for the name; given one, it takes it as the module and builds
nothing. `WS.require` and `T.require` hand a module named `entities.<...>`
its table first (one line each), so there is no global `entities` at all, not
even a key under an existing root. The other ways, and why not:

- a name under a root that exists (`features.soldier.x`, `games.soldier.x`,
  `includes.soldier.x`): no new global, but the name would say the file is in
  `gamemode/features/`, `includes/<namespace>/` or `includes/`, where it is
  not; `games.` is ranked by `foundation_layers_test` and may not read
  features, which the folder does; and `module` would still write a new key
  (`features.soldier`) into a global table;
- plain files returning their table: every function of the 2,322 lines reads
  its siblings and its constants as module globals, which is what lets the
  tuner's value be read at the next call and the cut be word for word.
  Plain tables would rewrite every reference.

Code reads the modules by `require`, never by a global:
`package.loaded ["entities.soldier.doctrine"]` from a console. A chunk run
outside the two requires (a test loading `bot_legs.lua` under its own
environment) hands the module its table the same way.
`aiwar_soldier_folder_test` holds it: loading the folder adds no key to `_G`.

**Step 0.** The tick baseline is not retaken: it is today's recorded runs on
`indev` (`docs/indev-review.md`, `docs/aiwar-routes-plan.md`): 16 NPCs 66.3 to
66.7 ticks a second, the war 26.6 to 30.9 ms/s; 16 bots 66.7 ticks. The lists
are from the harness at the base commit: the old module's 128 names with
their types (recorded in `aiwar_soldier_folder_test`), and the 15 registered
actions, each deriving from `Action` but `WeakTravel`, from `Travel`. The set
of action names seen live in the stacks was not sampled: step 8 compares
against the registered 15.

**Where the build departs from the plan above:**

- **The mount and the suite's claim came with the files** (step 2, not 1):
  `ws_mounts_test` and `suites_test` hold each to a folder that exists, and
  step 1 has none.
- **`client_shipping_test` changed**, which the plan listed as unchanged. The
  war's `inspect.lua` and `scenario/*.lua` are sent to clients (any file under
  `features/` not named `sv*`) and require the doctrine, which clients are no
  longer sent. Only the war's server files require those two, so no client
  reaches the require; the test lets them, the folder's own files and
  `entities/nextbots/` name the folder, and no other shipped file. Risk 23's
  "no client file requires them" holds for what clients run, not for what
  they are sent. To look at: whether `inspect.lua` and `scenario/` should be
  sent at all.
- **`Hunting` is `situation.lua`'s**, not `carnage.lua`'s: `retreat.lua`,
  `carnage.lua` and the monitors' host all ask it, and `retreat.lua` is above
  `carnage.lua`, which reads its `RETREAT_DISTANCE`. The rule (a function two
  files read is `situation.lua`'s) decides it against the table.
- **Two locals became the doctrine's exports**, `OwnCart` and `GOLDEN_ANGLE`:
  the job and the stuck remedies read them too, and the doctrine can require
  nothing, so they could not be `situation.lua`'s.
- **Constants by the rule**: `STATION`, `RETRY_WAIT` and the muster's,
  ambush's and assault's numbers are `objective.lua`'s; the stuck remedies',
  `WANDER_*`, `PATROL_*` (with `PATROL_SHIFT`, which shares their comment) and
  `CHASE_*` are `travel.lua`'s; `GLANCE_TIME`, `GLANCES` and `HEARD_MEMORY`
  are `intention.lua`'s; `MEDIC_TREATING` is `retreat.lua`'s.
  `ZONE_SHUFFLE` stays in the doctrine with `ROAM_REST`, whose comment it
  shares, though only the job reads it.
- **A module's local is `TravelModule`, `ObjectiveModule`, `RetreatModule`,
  `CarnageModule`** where the class of the same name is a local too
  (`Travel`, taken with `action_registry.Get`); `Doctrine`, `Situation` and
  `Intention` otherwise.
- **`dev.reload` reloads the folder when a loaded file of it changed.** A
  changed file this map has not loaded is reported as skipped and reloads
  nothing by itself.
- **Eight lines were wrapped** that the qualifiers pushed past 120
  characters (one with a new local, `across`, in `Objective:Attack`). Every
  other line of the 2,322 is in the folder as it was, but for its qualifiers
  and the fourteen former locals now exported (the eight helpers of `situation.lua`, `OwnCart`, `GOLDEN_ANGLE`, `WANDER`, `PATROL`, `ObjectiveFor`, `Treated`) (checked by script: the files'
  lines, qualifiers undone, are the old file's).
- **`ws_nextsoldier_reads_test`'s new line was never seen failing**: the
  gamemode reads `gib_behaviors` outside `bot_legs.lua` too. Its root is
  widened all the same.
- **The bot port tests seed `package.loaded`** before running `bot_legs.lua`
  and `bot_threats.lua` under their own environment, as the requires do.
- `docs/aiwar-command.md` and NextSoldier's `ARCHITECTURE.md` name no file of
  the old folder, so neither changed.

### 4.4 Slice 5: the director

The war's orchestrator gets a name and a door of its own. It is the **war
director**: one object a map (the table `A/sv.lua` declares today as
`Controller`), reached through a global library, `battle_brawlers`, Wetsands'
`gamemode/includes/modules/battle_brawlers.lua`, as rounds are reached through
`round_manager`. Soldiers ask and tell it through a port the library defines,
in place of the controller reads of §1. `A/` then loses its per-soldier files:
the bot's port goes into the bot class's folder, and each body makes its own
enlistment.

The slice is cut in two, each a day and each shippable alone:

- **5a, the director**: the vocabulary, the library, the port. It leaves the
  bot's port in `A/` (two parts of the director still, reading the director
  through the port like the NPC's), `Controller.BotSoldier`, the
  `Extend (Map, BotSoldier)` seam and `Enlist`'s two branches.
- **5b, the bodies enlist themselves**: the bot's port and its legs and
  threats in `entities/nextbots/player_beachbot/`, `sv_bots.lua`'s per-bot half
  in the class, each body making and ending its own enlistment. It leaves
  `A/` with no per-soldier file, and what §4.4.6 lists.

Today (measured 2026-12-13, `indev`):

- `A/` is 10,581 lines in 45 files and `scenario/`. `A/sv.lua` (230 lines)
  declares the controller's state and loads 27 parts onto it, then extends the
  bot's port twice (`:181-182`). §4's sketch still lists `sv_soldier.lua`: it
  became `trait_soldier.lua` in slice 3.
- The soldier's side is 22 files, 5,404 lines: the trait (513), the NPC's
  folder (1,038), the bot class (387), `entities/soldier/` (2,805), and the
  bot's port still in `A/` (`sv_bot_soldier.lua` 565, `sv_bot_walk.lua` 94).
- That side reads the controller at 68 places, by 24 names (and the same map
  helpers 15 times more through the bot port's `Map` argument):

  | Read | Places | Where |
  |---|---|---|
  | `.Map` (`Point`, `ToVector`, `IsDoor`, `DoorOpenable`, `PassThrough`; the bot port also the `WALK_*` three, `RED`, `BLUE`) | 19 | the trait, the NPC port |
  | `.seats` | 6 | trait `:107`, NPC port `:96-98` (it keeps its seats on the controller, a field the root does not declare) |
  | `.soldiers [ent]` | 3 | NPC port `:102`, `:198`, `sv_bot_walk.lua:68` |
  | `:Enlistment` | 3 | trait `:111`, NPC port `:102`, `:183` |
  | `.doors` (`OpenFor`, `NoteShut`, `ForgetOpened`) | 3 | trait `:190`, `:194`, bot port `:276` |
  | `:AddGadget` 3, `:GadgetsOf` 2 | 5 | the trait's gadgets |
  | `:TeamOf` | 2 | both ports |
  | `:Gesture` | 2 | trait `:88`, `:358` |
  | `.carts:Under` | 2 | the trait's cover |
  | `.plans` | 2 | bot port `:310`, `:391` |
  | `.cartEntities [team]` | 2, one line | NPC port `:82` |
  | `:SetupZone`, `:KitReachable`, `:EjectFromCart`, `:CallMedicLine`, `:AnnounceLine`, `:AnnounceStance` | 1 each | trait, NPC port |
  | `.war` | 1 | `bot_legs.lua:105` (`war:Member`) |
  | through `WS.Feature ("aiwar")`: `.war` 4, `:Fallen` 2, `:Discharge` 2, `:EnlistBot`, `:ReadyDistance`, `.Map`, `.paused` | 12 | the bot class `:59-314`, `npc_nextsoldier/init.lua:57-60` |

  The behaviours read none of it. They ask the model `War` handed them as
  `state.war` three things: `Field` (22 places), `FireTeamMembers` (2),
  `Member` (2).
- Both bodies reach the controller by `WS.Feature ("aiwar")`, which loads the
  feature when it is not loaded: an `npc_nextsoldier` that dies on a map
  fighting no war loads all of `A/` to learn there is none
  (`npc_nextsoldier/init.lua:57`).
- Outside `A/`, 28 places in 16 files reach it the same way: `sh_aiwar.lua`
  (6: the commands `mp_aiwar_start`, `mp_aiwar_end`, `mp_aiwar_slots_*`, the
  autostart, the spawn bases), `sv_handicap.lua` (2), `sv_voices.lua`,
  `sh_toggles.lua`, `includes/builder/sv.lua`, the two bodies (3), the
  workbench's `sv_state.lua` (5: the `aiwar` section's capture and restore, the
  roster of `dev.state`) and eight probes (9).
- `dev.reload` of any `A/sv*.lua` runs `A/sv.lua` again with its
  `local Controller = {` replaced by the live table (`sv_reload.lua:357-382`),
  so the state is kept and every part defines its methods again. It refuses a
  root that returns another table.
- Wetsands has no `includes/modules/` yet. Its one global library fronting a
  feature is `sv_round_manager.lua`, whose functions the rounds feature carries
  out (`local function Rounds () return WS.Feature ("rounds") end`).
- The vocabulary to change: `entry.npc` is read at about 66 places in the
  gamemode, the entities and the workbench, and 227 in 29 tests;
  `ENT.warOrders` at 5 and one test; a port's `controller` field at 56.

History searched for this slice:

- "Why is the AI war a feature controller, and who may reach it with
  `WS.Feature`?" `docs/multi-file-controllers-plan.md` M4 (`42272dd`,
  `9bbbab1`: `A/sv.lua` split into parts on one `Controller`),
  `docs/wartactics-engine-plan.md` §6a (a part with state of its own is an
  object the root keeps and re-points at each load; "the controller is reached
  live with `WS.Feature ("aiwar")`"), `7e204b36` (slice 1). They constrain the
  slice: the root's `local Controller = {`, `Adopt` and `Recurring` are what a
  reload stands on, and stay.
- "What may be a global library in `includes/modules/`, and how is a manager's
  work given to it?" `19db1500`, `ac57eedc` and the worktree's `CLAUDE.md`
  ("libraries and managers only, and as few as can be", a named `module`,
  loaded by `include`). Wetsands' `sv_round_manager.lua` is the form followed.
  Nothing found forbids a module of Wetsands' own.

**The library**, `battle_brawlers`: `module ("battle_brawlers", package.seeall)`, as
`round_manager` is written. It is Wetsands', not Sandcastle's: it names the
feature loader (`WS.Feature`), foundation (`core.port`) and the soldier, none
of which Sandcastle may (`tests/ws_sandcastle_stands_alone_test.lua`), and a
war needs NextSoldier, which Sandcastle is Wetsands without. It is the
server's alone: one line written by hand in Wetsands' `init.lua`
(`Include ("includes/modules/battle_brawlers.lua")`, as `:150` loads
`sv_round_manager.lua`, before `sv_next_soldiers.lua`), no `AddCSLuaFile`. About 80 lines. It holds no rule of the war:

| Name | What |
|---|---|
| `battle_brawlers.PORT` | `core.port.New ("WarDirector", METHODS)`: what a soldier asks and tells the director |
| `battle_brawlers.METHODS`, `FIELDS` | The port's method names, and the names of the objects a soldier reads on the director (below), each a sorted list |
| `battle_brawlers.RegisterDirector (director)` | The director's root gives its object, each time it runs (`A/sv.lua`'s last line before `return Controller`). Held to `PORT` whole (`PORT:Check`), an error naming what it lacks. The same table again is nothing; another table while one is registered is refused: a reload that did not adopt the live director is our bug |
| `battle_brawlers.LoadDirector ()` | The director, its parts loaded on this map when first asked: the one place that names `WS.Feature ("aiwar")`. For what starts a war or edits its slots: the commands, the autostart, a restore |
| `battle_brawlers.FindDirector ()` | The director if this map has loaded it, else nil. It loads nothing: what a soldier's body, a probe or a capture asks |
| `battle_brawlers.IsRunning ()` | Whether a war is being fought: a director registered and its `war` not nil. It loads nothing |

The registered director is kept in the library's own table (as
`nextbot2.host` keeps `current`), and a file-level `director = director or nil`
is not enough: the file's locals are new at each run. So a reload of the
library's file keeps it.

**The port.** The director's object is itself the port: no facade, no
forwarding function, so no call a soldier makes costs a hop more than today. A
port (the soldier's, `entry.soldier`) holds it as `self.director`, given as it
is made. A body's own code (a death, a spawn, a look) asks the library.
Each name is by the rule (`glua-style`): a method the director has under a
name the rule refuses is renamed on the director, at every caller; one whose
name already has its verb and its object keeps it.

| Port | Today | Asked or told by |
|---|---|---|
| `IsSoldier (ent)` | `.soldiers [ent]`, a table read | both ports' trace filters, the NPC's seats |
| `Enlistment (ent)` | the same (72 callers; the trait's holders answer by the same name) | the trait's `Stand`, the NPC port |
| `TeamOf (ent)` | the same | both ports' `BlockerKind` |
| `IsKitReachable (kit)` | `KitReachable` | the trait's `FindHealthKits` |
| `FindSetupZone (team)` | `SetupZone` | the trait's cover |
| `CountGadgets (soldier, kind)` | `GadgetsOf` | the trait's gadgets |
| `AddGadget (gadget, soldier, kind, expires)` | the same | the trait's gadgets |
| `FindSeats (train)` | `.seats [train]`, made by the NPC port | the NPC's `Sit`, the trait's `Stand`: the cart's seat list, made when first asked, kept by the director in a field its root declares |
| `FindCart (team)` | `.cartEntities [team]` | the NPC's `Sit` |
| `EjectFromCart (ent, entry, train, quiet)` | the same | the trait's `Stand` |
| `MeasureReadyDistance (area)` | `ReadyDistance` | the bot class's `ArmFor` |
| `IsPaused ()` | `.paused` | the bot class's `StartCommand` |
| `PlayGesture (ent, occasion, now)` | `Gesture` | the trait's `Gesture`, `ThrowGrenade` |
| `CallMedicLine (ent)`, `AnnounceLine (ent, concept)`, `AnnounceStance (ent)` | the same | the trait, the NPC port |
| `EnlistBot (ply)` | the same | the bot class's `OnSpawn` |
| `ReportFallen (ent, attacker)` | `Fallen` | each body, dying |
| `DischargeSoldier (ent)` | `Discharge` | each body, dying |

Nineteen methods. And four objects of the director's a soldier reads by name
(`FIELDS`), each with methods of its own, read as they are today rather than
wrapped, because a wrapper would be a Lua call added to a cover search's
every area: `war` (the model `War`, nil when none is fought: `Member`),
`doors` (`OpenFor`, `NoteShut`, `ForgetOpened`), `carts` (`Under`) and `plans`
(the routes being planned, a `list.schedule`, until the routes plan's D3
retires them). 5b adds `behaviors` (the compiled registry a soldier's tree is
made from). `Map` leaves the port: see "the map's helpers" below.

The model `War` stays what a soldier's intention is handed as `state.war`,
and `Field`, `FireTeamMembers` and `Member` stay its own. §4.3 called these
"the port slice 5 gives the director". They are the director's answer already:
it makes the `War` and hands it in. Routing 22 `Field` calls a think through
the director would add a call to each and rewrite the fake `war` of 2,098
lines of tests, to change no owner. `aiwar_soldier_folder_test` keeps holding
the three names.

**What stays a feature, and what the library is.** The feature loader keeps
what it does well and the war needs: loading `A/`'s 10,581 lines only on a map
that fights a war, sending clients the war's shared models, `WS.FeatureParts`,
`dev.reload`'s adoption, `feature_parts_test`. So `A/sv.lua` stays the
director's composition root and its parts stay its parts; the library is how
it is reached and what it must answer. No loader is written for the director
(`gmod-reuse`). The convars (`mp_aiwar_*`, `ns_*`, `ws_aiwar_*`) and the
commands stay where they are, under their names; `sh_aiwar.lua`'s commands
call `battle_brawlers.LoadDirector ()` where they called `WS.Feature ("aiwar")`.
Inside `A/` the director's table keeps the local name `Controller`: the
reload adopts by that line of text and `feature_parts_test` reads it, and
8,000 lines of `function Controller:` renamed is a slice of its own that
changes no owner (§5, K).

`A/sv_gestures.lua` and `A/sv_responserules.lua` stay the director's. Each is
mostly what spans soldiers (the nearest witness of a death, greetings between
two soldiers, a team's audience for a cart's line, celebrations on a capture,
six hooks and three thinks between them), and what a soldier asks of them is
four port methods.

**The map's helpers.** The largest read of the controller is not the war at
all: `Point` and `ToVector` (a point as a table and back), `IsDoor`,
`DoorOpenable`, `PassThrough`, and the walk sweep's `WALK_MAXS`, `WALK_LIFT`,
`WALK_MAX_RISE`. They are a body's facts about the map, in `A/sv_map.lua`
because the ports were once parts. They move, word for word, into
`includes/trait_soldier.lua` as exports of its table (`Trait.Point`, ...),
with the locals they read (`DOOR_CLASSES`, `nextbot2.world.doors`).
`A/sv_map.lua` takes them from the trait and goes on returning them, so the
war's parts read `Map.Point` as before. `RED` and `BLUE` the bot port reads
from where `sv_map.lua` reads them. The trait's top level still loads no
feature (§2.14); the helpers need none.

**The vocabulary**, as decided (§5): the director issues *directives*; each
soldier runs its *directed intention*.

| From | To | Where |
|---|---|---|
| `entry.npc` | `entry.intention` | the entry's field, at every reader: `A/` (9 files), `includes/nbdebug`, the trait, both bodies, `entities/soldier/`, the workbench, 29 tests. `includes/npc`'s own `.npc` fields are another thing and stay |
| `ENT.warOrders` | `ENT.directedIntention` | `npc_nextsoldier`'s bridge (`behavior/sv_orders.lua:61` and its three readers). The file becomes `behavior/sv_intention.lua` |
| a port's `controller` field, and the `controller` argument of `Port.New`, `BotSoldier.New`, `ENT:SoldierPort` | `director` | the trait, both ports, `bot_legs` |
| `KIND = "aiwar"` (`intention.lua:78`), the chart a soldier's tree is made under | `KIND = "WarDirectives"` | and whatever reads the kind by its value (searched for at the step: the debug layer, `npc.nextbot`'s charts by kind) |
| "orders" in comments and in `docs/aiwar-command.md`, where it means what the war gives a soldier | "directives", "directed intention" | prose only |

Not renamed: `Situation.OrdersRun` and the squad layer's `Order`, `Directive`
and `orders` (`nextsoldier.squad`), which are another layer's words;
`ENT.warPort` and `WarSoldier` (a registered action's name: §2.17);
`Controller` inside `A/`; hook ids and console names.

**The state's home, and reload, capture and restore.**

- The director's state is the director's: the table `A/sv.lua` declares, its
  shared fields and its parts' objects, as today. The library holds only which
  table that is.
- Each soldier holds its own entry (slices 1 to 3); the director's roster
  holds `true`.
- `dev.reload` of `A/sv*.lua`: unchanged. The root runs again over the live
  table and registers it again, the same table.
- `dev.reload` of `includes/modules/battle_brawlers.lua`: today `Classify` reads
  the path as a `games.modules.battle_brawlers` module and skips it as not
  loaded. It learns one rule, test first: the gamemode's
  `includes/modules/<name>.lua` is kind `library`, its file compiled and run
  again in place (`module` keeps the table, the table keeps the director).
- The workbench's `aiwar` section, its roster and the probes reach the
  director by `battle_brawlers.FindDirector ()` (a capture, a probe: never
  loading) or `LoadDirector ()` (a restore that must start a war), and read
  the same object's same fields. Their two reads of `.npc` follow the
  vocabulary.
- A map change is a new Lua state: nothing carries over, as today.

**Where the bot's port goes (5b).** Into its class's folder,
`entities/nextbots/player_beachbot/`, as the NPC's is in its entity's
(`npc_nextsoldier/sv_port.lua`). Only a bot player has this port; the
shared half is already the trait; `entities/soldier/` is the behaviours',
which neither body owns.

| From | To |
|---|---|
| `A/sv_bot_soldier.lua` | `player_beachbot/sv_port.lua` |
| `A/sv_bot_walk.lua` | `player_beachbot/sv_walk.lua` |
| `entities/soldier/bot_legs.lua` | `player_beachbot/sv_legs.lua` |
| `entities/soldier/bot_threats.lua` | `player_beachbot/sv_threats.lua` |

`init.lua` includes the four by lines written by hand, in that order. They are
plain files, no `module (...)`: `sv_port.lua` publishes the port class as
`BOT.warPort` (as the NPC's is `ENT.warPort`) and the three after it read it
there. The class table is kept across a reload of the class and filled again
in place, as `npc_nextsoldier/sv_port.lua:14-16` keeps its, found on the
class registered before this load, so a live bot's port takes the new methods
at once. That ends §5's decision D (a live bot took them at its next life).
The legs' and threats' bodies stay inside their `Extend` function, now a
local called once at the file's end with `BOT.warPort`, so their lines move
unchanged.

The class's folder is loaded on every map (§2.14), and `sv_port.lua` requires
`includes.npc_manager.bot_steering`, `battle_brawlers.marksmanship` and
`battle_brawlers.sniper` at its top (`A/sv_bot_soldier.lua:24-27`), and builds
`SNIPER_SIGHT` from the last. Those three become reads on first use through
the class's `Models ()` (`init.lua:48`), and `SNIPER_SIGHT` is built when a
sniper's port is first made. These are the only lines of the four files that
change besides `Map.X` becoming the trait's and `controller` the director.

`sv_bots.lua`'s per-bot half goes to the class with it:

| `A/sv_bots.lua` | Becomes |
|---|---|
| `Controller:NewBotSoldier (ply, team, sniper)` | `BOT:CreateSoldierPort (me, director, team, sniper)`: its personality, its marksmanship, its port. `ENT:SoldierPort` is renamed `ENT:CreateSoldierPort` to match |
| `Controller:BotBehavior (ply, soldier)` | inside `BOT:CreateEnlistment` (below) |
| `Controller:ReadyBot (ply, entry)` | its legs, `soldier.sense` and `soldier.driven` inside `BOT:CreateEnlistment`; the look's job stays the director's, one line in `Enlist` (§2.4: no bot gets a think of its own) |
| `Controller:KitBot (ply)` | `BOT:EquipKit (me)` |
| `DebugSubject` | the class's, `BOT:DebugSubject (me)`; the `NextBot2DebugBots` hook stays the director's (it walks the roster) |

Kept by the director, because they span the bots or are a bench's commands:
`EnlistBot`, `PinBot`, `UnpinBots`, `ReadyDistance` and the sight lines it
measures, `LookJob`, `ForgetFighter`, the `Think` that runs the quota, the
calendar and the plans, and the four hooks on a death or a removal.

**Each body makes its enlistment (5b).** §4.3 left one call in `Enlist` for
this slice. `Controller:Enlist` keeps the war's side: the member
(`war:Enlist`), the slot, the sniper's mission, the squad, the tree's
schedule, the losers disarmed, the relations hurried. What is the body's
moves into the body, in the order `Enlist` has it today:

- `ENT:CreateEnlistment (director, team, member)` (`npc_nextsoldier`, so
  `npc_ctfbot` and `npc_civilian` inherit it): its port, the engine behaviour
  (`EngineBehaviorFor (self, port, nextbot2.engine, false)`), its intention
  (`npc.nextbot.Npc.New (Intention, { war = director.war, member = member,
  behaviors = director.behaviors }, port, engineBehavior)`), the entry
  `{ soldier, intention }` kept (`Enlisted`) and started. The entry.
  The lines after it in `Enlist`'s NPC branch that ask the director
  (`SoldierPathSpec`, `RelateToFactions`, `PassTeammates`, the pause, the
  solid mask, `WS.SetTeamMember`) stay in `Enlist`.
- `BOT:CreateEnlistment (me, director, team, member)`: the same with its own
  port and `EngineBehaviorFor (me, port, nextbot2.engine, true)`, then its
  legs given afresh, its `sense` and `driven`. The entry.
- `ENT:EndEnlistment (entry)` and `BOT:EndEnlistment (me, entry)`: the
  intention destroyed; a bot's legs ended after it (`engine.EndGroup`).
  `DischargeSoldier` calls it where it destroys the tree today.

`entities.soldier.intention` is required by each body when it first enlists
(§2.14), no longer by `A/sv_enlist.lua` for the tree. These are methods of
Wetsands' own classes; none is added to `base_nextsoldier` or `base_nextbot2`.

**Lua configures, Rust decides.** The slice adds no Lua to a tick or a link:
the port is the same object called the same way, and a rename costs nothing.
Where the director's own per-tick work could later go to Rust (not planned
here):

- `Tick`'s `ws_aiwar_move` (`A/sv_enlist.lua:476`): every soldier, every tick.
  An NPC's `Move (dt)` is the routes plan's follow-on (NextBot2's native ground
  locomotion); the seat's carry is a parent the engine would move; the heal
  is a rate the binary could apply, Lua setting the target.
- `Think`'s `calendar:Run` (5 ms a tick): the looks (2.4 ms at 16v16). The
  vision is the binary's already; the look could be paced from the bot's own
  native upkeep under one war-wide budget, Lua setting the interval and
  hearing `OnLooked`.
- `Think`'s `plans:Run` (2 ms a tick): retired by D3, which computes and
  follows a bot's path natively.
- `ForgetFighter`, a loop over every bot at each death: one call on the
  binary's vision world.

**Slice 5 and D3** (`docs/aiwar-routes-plan.md`: bots on the engine's
`PathFollower`). 5a touches none of the walking code and goes first. 5b goes
before D3. D3 would delete perhaps 200 of the 659 lines 5b moves
(`StandOnRoute`, `RoundCorners`, `Steer`, the plans), so D3 first would move
less; but D3 is gated on an experiment that may answer no, is Rust and several
days, and edits the same two files, while 5b is a day and certain. After 5b
the port reloads in place with its class, which is what D3's A/B runs want.
D3 does not start while 5b is open.

**Existing facilities** (`gmod-reuse`):

| Need | Covered by | Use |
|---|---|---|
| A global library, a singleton manager | `module ("<name>")` in `includes/modules/`, as `round_manager`, `game_manager` | Followed. Wetsands' first |
| A library whose work a feature carries out | Wetsands' `sv_round_manager.lua` over `WS.Feature ("rounds")` | Followed: `LoadDirector` |
| An interface a value is held to | foundation's `core.port` (`New`, `Check`), as `nextbot2.host`'s `NEXTBOT` | Used: `PORT` |
| Loading the war's code only on a map that fights one | the feature loader (`includes/system/features.lua`), `WS.FeatureParts` | Used unchanged |
| The director's state kept across a reload | `sv_reload.lua`'s `ReloadFeature` (the adoption) | Used unchanged |
| Reloading a library's file | `sv_reload.lua`'s `Classify` | Extended: kind `library` (5a, step 2) |
| A port class kept across a reload | `npc_nextsoldier/sv_port.lua:14-16` | Followed for the bot's (5b, step 1) |
| A class reaching its live bots | `nextbot2.player.Refresh`, `LoadClass` | Used unchanged |
| Lazy feature models in a class loaded on every map | `player_beachbot/init.lua`'s `Models ()` | Extended with three more |
| Recurring work spread over ticks | `list.calendar`, the director's | Used unchanged |

No new mechanism: no event bus between soldier and director, no facade, no
loader, no base class.

#### 4.4.1 Tests first (each seen failing)

Each case names its step and is written at that step's start.

- `tests/aiwar_director_test.lua`, new, in the war group (`aiwar_*`). It runs
  `includes/modules/battle_brawlers.lua` by `dofile`, as `round_manager_test`
  runs its library.
  - (5a.1) The vocabulary: no file of the gamemode, the entities, the
    workbench or `tests/` reads `entry.npc`, `%.npc:Event`, `%.npc:Query`,
    `%.npc:Stack`, `warOrders`, or a port's `%.controller`. `includes/npc/`
    is left out by name, with the reason. `Intention.KIND == "WarDirectives"`.
  - (5a.2) `battle_brawlers` is a table with exactly `PORT`, `METHODS`,
    `FIELDS`, `RegisterDirector`, `LoadDirector`, `FindDirector`,
    `IsRunning` as its public names. `FindDirector ()` is nil and
    `IsRunning ()` false before anything registers, and neither calls
    `WS.Feature` (a fake that errors).
  - (5a.2) `RegisterDirector` refuses a table lacking a port method, naming
    the method; takes the same table twice; refuses a second table.
    `IsRunning ()` follows the registered table's `war`.
  - (5a.2) Run again by `dofile`, the library still finds the director it
    was given.
  - (5a.2) Wetsands' `init.lua` includes the library by a line of its own and
    no file `AddCSLuaFile`s it; `tests/suites.lua` gives it to the war group.
  - (5a.5) `LoadDirector ()` returns what `WS.Feature ("aiwar")` returns (a
    fake loader counting its calls: one). The real `A/sv.lua`, loaded as
    `aiwar_controller_test` loads it, registers its controller; reloaded as
    `dev.reload` does (`Reload`), it registers the same table and nothing
    errors.
  - (5a.5) No file but the library and `A/` names `Feature ("aiwar")`: read
    from the text of the gamemode, the entities and the workbench.
  - (5a.5) No file of the soldier's side (the trait, `npc_nextsoldier/`,
    `player_beachbot/`, `entities/soldier/`) names `LoadDirector`.
  - (5a.4) The trait exports `Point`, `ToVector`, `IsDoor`, `DoorOpenable`,
    `PassThrough`, `WALK_MAXS`, `WALK_LIFT`, `WALK_MAX_RISE`, and
    `A/sv_map.lua`'s are the same values (`rawequal`). No file of the
    soldier's side reads `%.Map`.
  - (5a.4) The port is closed: every `director[.:]Name` the soldier's side
    reads (from its text, a pattern with `%s*`) is in `METHODS` or `FIELDS`,
    and every name of `METHODS` is read by at least one of them.
  - (5a.3) The real controller passes `PORT:Check`. `IsSoldier`, `FindSeats`,
    `FindCart`, `IsPaused` over it: a soldier enlisted is one and a stranger is not; a cart's
    seats are one table asked twice and another cart's are another; the
    cart is the field's for the team; paused follows `SetPaused`.
- `tests/dev_reload_library_test.lua`, new, in the tooling group, beside
  `dev_reload_trait_test`: (5a.2) `Classify` of
  `wetsands/gamemode/includes/modules/battle_brawlers.lua` is kind `library`;
  a reload runs the file once and reports it; a library this map has not
  loaded is skipped with the reason.
- `tests/aiwar_npc_soldier_test.lua`, `aiwar_bot_class_test.lua`: (5a.5) a
  soldier of each body dying with no director registered calls nothing and
  loads nothing (the fake `WS.Feature` errors if called). With one
  registered and running, `ReportFallen` then `DischargeSoldier`, in that
  order.
- (5b.1) `tests/aiwar_bot_class_test.lua`: the class's folder, loaded as
  NextBot2 loads it, requires no `features.*` module at its top level (the
  existing case, now over five files). `BOT.warPort` is the port class. The
  class loaded twice, a port made before the second load runs a method the
  second load changed, and `BOT.warPort` is the same table.
  `tests/aiwar_soldier_folder_test.lua`: the folder's modules are the eight
  without `bot_legs` and `bot_threats`. `dev_reload_soldier_test`: the same
  eight.
- (5b.2) `aiwar_bot_class_test`: `CreateSoldierPort` gives a port whose
  marksmanship follows the difficulty and the name's profile, as
  `NewBotSoldier`'s case holds today (the case moves); `EquipKit` clears the
  port's `thresholds`.
- (5b.3) `aiwar_npc_soldier_test`, `aiwar_bot_class_test`: `CreateEnlistment`
  returns an entry the body also answers by `Enlistment`, its intention
  started, its `state.war`, `state.member` and `state.behaviors` those handed
  in; a bot's has its legs given and `driven` set as `ReadyBot`'s case holds
  today. `EndEnlistment` destroys the intention, and ends a bot's legs after
  it (the calls' order recorded by fakes of `engine.EndGroup` and `Destroy`).
  `aiwar_controller_test`: `Enlist` then `DischargeSoldier` of each body
  leaves the roster, the war's members and the slots as before the move
  (the existing cases, unchanged).
- Green with only their fixtures' names changed, no assertion touched:
  `aiwar_soldier_trait_test`, `aiwar_soldier_contract_test`,
  `aiwar_soldier_behaviors_test`, `aiwar_bot_soldier_test`,
  `aiwar_bot_legs_test`, `aiwar_bot_threats_test`, `nbdebug_contract_test`,
  `dev_reload_trait_test`, `features_aiwar_bench_test`,
  `aiwar_drive_orders_test`, `feature_parts_test`, `client_shipping_test`,
  `ws_root_modules_test`, `ws_sandcastle_stands_alone_test`. A fixture that
  gave a fake controller a `Map` or a `soldiers` table gives it the trait's
  helpers and `IsSoldier`. If an assertion has to change, the commit says why.

#### 4.4.2 Steps, 5a (each one commit, behaviour preserved)

Each step: its tests first and seen failing, `lua_format.py` on what changed,
then `check_lua.sh war tooling ws nextsoldier features`, both passes, with
only the failures `docs/indev-review.md` records (`cfg_defaults`,
`hook_names`). Commits on `indev`, the submodule's before the superproject's
pointer. No Rust changes; nothing in `addons/wartactics` or
`addons/foundation`.

0. **Before anything moves.** On instance 1: `battle_brawlers` is nil
   (`lua_run`, `return battle_brawlers == nil`), and no addon on the server sets
   it. The tick baseline is not retaken: it is `docs/indev-review.md`'s
   (16 NPCs 66.3 to 66.7 ticks a second, the war 24.7 to 30.9 ms/s; 16 bots
   66.7 ticks, the war 181 to 261 ms/s).
1. **The vocabulary**, first and alone. The table above, by hand at each
   place and not by a pattern over the tree: `.npc` is also
   `includes/npc`'s word, and `Orders` the squad layer's (§2.25). First
   because it is pure renaming, checked by the tests passing with no
   assertion changed, and because every later step then writes its new code
   and tests in the final words once. Last, it would rename what 5a and 5b
   had just written, across the same 29 tests. `docs/aiwar-command.md`
   follows in the same commit.
2. **The library.** `includes/modules/battle_brawlers.lua`, its line in
   `init.lua`, its claim in `tests/suites.lua`, `Classify`'s `library` kind.
   Nothing calls it yet. `METHODS` lists the port as the table above has it,
   `FIELDS` the four objects.
3. **The port's names on the director.** `KitReachable`, `SetupZone`,
   `GadgetsOf`, `ReadyDistance`, `Gesture`, `Fallen` and `Discharge` renamed
   at every caller (the model `War`'s own `Fallen` and `Discharge`, and the
   soldier port's own `Gesture`, keep their names: by hand); `IsSoldier`,
   `FindSeats`, `FindCart` and `IsPaused` added, `seats` declared in the
   root. The soldier's side calls them. The controller now passes
   `PORT:Check`; nothing registers it yet.
4. **The map's helpers to the trait.** The eight names move; `A/sv_map.lua`
   returns the trait's. The soldier's side reads `Trait.X` (a local at each
   file's top) in place of `self.director.Map.X` and the `Map` upvalue. The
   bot port's parts still take `Map` as their argument for `RED` and `BLUE`
   until 5b. With this the soldier's side reads nothing of the director
   outside the port.
5. **The director registers, and everyone reaches it through the library.**
   `A/sv.lua` calls `battle_brawlers.RegisterDirector (Controller)` before it
   returns. The 28 places outside `A/` change:
   `WS.FeatureLoaded ("aiwar") and WS.Feature ("aiwar")` and every read that
   only looks become `battle_brawlers.FindDirector ()`; what starts or edits a
   war becomes `LoadDirector ()`. The two bodies ask `IsRunning ()` and
   `FindDirector ()`, so a soldier dying on a map with no war loads nothing
   (§5, P). `sh_aiwar.lua` is sent to clients, who have no `battle_brawlers`:
   its six reads are all inside its `if SERVER` block (`:100-229`) and stay
   there.
6. **The docs.** The worktree's `CLAUDE.md` (the layout's
   `includes/modules/` row names `battle_brawlers`; the `gamemode/features/`
   row), NextSoldier's `ARCHITECTURE.md` §1.1 if it names the reach,
   `.claude/skills/dedicated-server/SKILL.md` and the `dev-workbench` skill
   where they say `WS.Feature ("aiwar")`, this plan's status and §4.4.4.
7. **Live check**, instance 1, ctf_2fort, 8v8, never more; loaded by a map
   change (`init.lua` is a root file), with
   `after="mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0"`. Pass means all of:
   - before any war on the map: `battle_brawlers.FindDirector ()` is nil,
     `WS.FeatureLoaded ("aiwar")` false, and still false after an
     `npc_nextsoldier` is spawned and killed. The dev server's `server.cfg`
     starts a war on every map (`mp_aiwar_autostart 1`), which hides this
     case: it is checked on one map change with `mp_aiwar_autostart 0`, the
     convar put back after, and the run says so;
   - `mp_aiwar_start`: `battle_brawlers.IsRunning ()` true, and
     `FindDirector () == WS.Feature ("aiwar")`;
   - 16 NPCs (`ns_soldiers_actor npc`), 150 s: 66 ticks a second or more, the
     war within 24.7 to 30.9 ms/s (`aiwar_tick_probe`), all 16 enlisted,
     every stack whole from `WarSoldier` down, deaths and respawns,
     `aiwar_route_parity` 40 of 40, no new `lua_errors`;
   - 16 bots, 170 s: 66 ticks or more, the war within 181 to 261 ms/s, all
     enlisted, deaths and respawns, `RetreatToCover` or `OpenDoor` among the
     actions run, no new `lua_errors`;
   - a forced round end (`mp_forcewin 2`): `Humiliated` and
     `SeekAndDestroy` run;
   - `dev.reload ({ files = { "A/sv_enlist.lua" } })`: the war goes on, the
     director is the same table, the roster's count unchanged;
     `dev.reload` of the library's file: the same;
   - `dev_quicksave`, then `dev_quickload`: the `aiwar` section restores its
     soldiers with no note of a failure;
   - `ns_soldiers_paused 1` stops every soldier and `0` frees them;
     `mp_aiwar_slots_print` prints; `mp_aiwar_end` ends it and
     `IsRunning ()` is false;
   - every soldier's `entry.intention` answers `Stack ()`, and the kind it
     was made under is `WarDirectives`.

**5a is done when** no file outside the library and `A/` names
`WS.Feature ("aiwar")`, the soldier's side reads the director only by the
port's 19 methods and 4 objects, §4.4.1's 5a cases pass and step 7 passes.

#### 4.4.3 Steps, 5b (each one commit, behaviour preserved)

The same checks at each step.

1. **The bot's port into its class's folder.** The four files move as the
   table above has them. `A/sv.lua` loses its two `Part` lines and its two
   `Extend` lines, and `Controller.BotSoldier`; `sv_bots.lua` reads the port
   class through the class (`nextbot2.player.Get`), as does
   `aiwar_tick_probe`. `Classify` already reloads a class by any file of its
   folder (kind `nextbot`); `dev_reload_soldier_test` and the `SO` folder
   lose two modules. Neither moved file registers an action, so §2.17 does
   not bite, but the class's folder gains files a server has not loaded:
   reach the dev server by a map change.
2. **`sv_bots.lua`'s per-bot half into the class**, as the table above has
   it. `Enlist` and `Equip` call the class's methods through
   `nextbot2.player.InputController (ply)`.
3. **Each body makes and ends its enlistment.** `CreateEnlistment` and
   `EndEnlistment` on each body, `ENT:SoldierPort` renamed. `Enlist`'s two
   branches become one call each and what the director does after;
   `DischargeSoldier` calls `EndEnlistment`. The order of effects in `Enlist`
   and `DischargeSoldier` is what it is today, and the tests record it.
   `director.behaviors` joins `FIELDS`.
4. **The docs**: the worktree's `CLAUDE.md`, `ARCHITECTURE.md` §1.1,
   `docs/aiwar-bots.md`, `docs/aiwar-routes-plan.md` (the files D3 will
   edit are now the class's), this plan's status and §4.4.4.
5. **Live check**, as 5a's step 7 for the bots and the NPCs both (the same
   numbers), and besides:
   - `dev.reload ({ files = { "E/nextbots/player_beachbot/sv_walk.lua" } })`
     with a changed `Hop`: a live bot's port runs the new one without dying
     first (`debug.getinfo` of its `Hop`), and its enlistment is kept;
   - a bot's stack and its legs' are both whole after its second life;
   - before any war on the map, `WS.FeatureLoaded ("aiwar")` is false and
     `package.loaded` has none of `battle_brawlers.marksmanship`,
     `battle_brawlers.sniper` and `includes.npc_manager.bot_steering` that 5a's build
     did not have there (the same `lua_run` on each);
   - `ns_bots_goto` and `ns_bots_release` still pin and free a bot;
   - an `npc_ctfbot` (MvM or CTF's carrier) enlists and dies with no
     `lua_errors`: it inherits `CreateEnlistment`.

**5b is done when** `A/` has no `sv_bot_soldier.lua`, `sv_bot_walk.lua` or
`BotSoldier`, `entities/soldier/` holds behaviours alone, `Enlist` makes no
port and no tree, and §4.4.1's 5b cases and step 5 pass.

#### 4.4.4 What was built

**5a (2026-12-13), steps 1 to 6**, on `indev`; tested over fakes, the live
check (step 7) the operator's to run. No Rust changed; nothing in
`addons/wartactics`, `addons/foundation` or `addons/nextsoldier`.

| Step | sandcastle | superproject |
|---|---|---|
| 1. The vocabulary | `3d72f11` | `d5baa2fe` |
| 2. The library, `dev.reload`'s `library` kind | `514cec0` | `5bf8ef98` |
| 3. The port's names on the director | `366c12b` | `ce42403f` |
| 4. The map's helpers to the trait | `352dfcb` | `7cc6dc50` |
| 5. The director registers; everyone reaches it through the library | `4d000f7` | `7296b795` |
| 6. The docs | | the commit after them |

Tests: `tests/aiwar_director_test.lua` (15 cases) and
`tests/dev_reload_library_test.lua` (3), new; cases added to
`aiwar_controller_test`, `aiwar_npc_soldier_test`, `aiwar_bot_class_test` and
`foundation_layers_test`. Each was seen failing before its code.

Where the build departs from the plan:

- **The helpers moved are ten, not eight** (step 4). The NPC's port also read
  `Map.OnFloor`, `Map.WALK_MINS`, `Map.Masks`, `Map.RED` and `Map.BLUE`, which
  the plan's table missed. `OnFloor` and `WALK_MINS` moved to the trait with
  the eight; the port reads the masks as `WS.ClipMasks ()` and the teams as
  `WS.TEAM_RED` and `WS.TEAM_BLUE`, where `sv_map.lua` reads them. `Masks`
  stays `sv_map.lua`'s.
- **`bot_legs.lua` still reads the helpers off its `Map` argument** (step 4),
  not the trait: a module of `entities/soldier/` has no `include` under the
  harness's `require`, and the file moves in 5b. Its `Map` is what the war's
  root hands it, whose `Point` and `ToVector` are the trait's. The two parts
  in `A/` read the trait's and keep `Map` for `RED` and `BLUE`, as planned.
- **The library is sent to clients as source**, as the trait is: `init.lua`'s
  scan sends every file under `includes/` not named `sv*`
  (`system.features.Ships`), and no client runs either. No file names it in an
  `AddCSLuaFile`, which is what the test holds. Keeping both from clients is a
  rule for the scan, left for review.
- **The library's include is the first of `init.lua`'s server lines**, not
  the line before `sv_next_soldiers.lua`: `sv_handicap.lua`, included before
  that, asks the library as it loads.
- **`foundation_layers_test` learned the gamemode's libraries.** It read
  `includes/modules/battle_brawlers.lua` as an uncategorised games module. A
  gamemode library is now ranked in no tree and held to foundation's
  structures and formalisms instead.
- **The real controller's port cases are in `aiwar_controller_test`**, where
  the fixture that loads the real root is, not in `aiwar_director_test`.
- **The case "every method of the port is called by the soldier's side" came
  with step 5**, not step 4: until the bodies asked the library, `EnlistBot`,
  `ReportFallen`, `DischargeSoldier`, `MeasureReadyDistance` and `IsPaused`
  were called on `WS.Feature ("aiwar")`.
- **Who asks `LoadDirector` and who `FindDirector`** (step 5): the commands,
  the slots' viewer, the autostart, the spawn bases, `rooms_dump.lua` and the
  three probes that set a war up (`engineer_defense`, `tactical_behavior_check`,
  `war_round_check`) load; everything else finds. Three callers that loaded
  before now find, each where a war is already known to run (`sv_voices.lua`
  and `sh_toggles.lua` behind `WS.Match:IsRunning`, `includes/builder` inside
  the war's own `AIWarStarting` hook), so they change nothing. The probes that
  only look (`aiwar_tick_probe`, `aiwar_route_parity`, `bot_status`,
  `lane_audit`, `stuck_census`) no longer load the war on a map without one.
- **Tests' locals named `npc`** (`local me, npc = Enlist (...)`, about 130
  lines in `aiwar_soldier_behaviors_test`, `aiwar_carnage_test` and
  `aiwar_sniper_test`) were left: they are the fixtures' own names for the Npc
  object, read by no retired field.
- **`docs/aiwar-command.md`** got a note of the words at its head and one line
  changed; its body uses "orders" five times, four of them for other things.

**5b (2026-12-13), steps 1 to 4**, on `indev`; tested over fakes, the live
check (step 5) the operator's to run. No Rust changed; nothing in
`addons/wartactics` or `addons/foundation`.

| Step | sandcastle | nextsoldier | superproject |
|---|---|---|---|
| 1. The bot's port into its class's folder | `50ac7ba` | `a363928` | `61354e52` |
| 2. `sv_bots.lua`'s per-bot half into the class | `254f164` | | `086f71b8` |
| 3. Each body makes and ends its enlistment | `1e7ff29` | | `cb383ea4` |
| 4. The docs | | `fd1f1d9` | the commit after them |

As built: `A/` is 42 files and `scenario/`, none a soldier's
(`sv_bot_soldier.lua` and `sv_bot_walk.lua` gone, `sv_bots.lua` 228 lines to
174, no `BotSoldier`); `entities/soldier/` is the eight behaviour files;
`player_beachbot/` is `init.lua` (488 lines) and `sv_port.lua` (576),
`sv_walk.lua` (95), `sv_legs.lua` (184), `sv_threats.lua` (74). `Enlist` makes
no port and no tree: its bot branch is the sniper's mission, the roster, one
call to the class and the look's job; its NPC branch the pause, the solid mask,
the roster, one call to the entity and what the director does after.

Tests: cases added to `aiwar_bot_class_test` (13 to 24), `aiwar_npc_soldier_test`
(27 to 31), `aiwar_controller_test` (64 to 66) and `nextsoldier_player_test`;
`T.BotSoldierPort` in the harness loads the port for the three tests of it.
Each new case was seen failing before its code but one, which is the record
risk 31 asks for and passes on both sides of the cut: a real `npc_nextsoldier`
enlisted and discharged through the war's real `Enlist` (listed, `Enlisted`,
`Start`, related, scheduled; stood, `Discharged`, the member gone, `Destroy`).

Where the build departs from the plan:

- **`nextbot2.player.IsRegistered (name)`, new in NextSoldier** (step 1). The
  plan finds the kept port class "on the class registered before this load"
  through `nextbot2.player.Get`, which refuses a name not registered: the
  first load of a map has none. One function of the library (three lines, its
  test first), on no entity and no base class. The other way was a `pcall`
  round `Get`, which would also swallow a class that is its own base.
- **The models are published as `BOT.WarModels`** (step 1): `init.lua`'s
  `Models ()` is a local, and the port's files are other files. They take the
  function off `BOT` as they load and call it on first use. `Models ()` gained
  `Marksmanship`, `BotSteering` and (step 3) `Intention`.
- **`RED` and `BLUE` are `WS.TEAM_RED` and `WS.TEAM_BLUE`** in `sv_port.lua`,
  as the NPC's port reads them (5a), and `sv_legs.lua` includes the trait for
  `Point` and `ToVector`: no file of the soldier's side reads a `Map` now,
  which `aiwar_director_test` holds in place of its allowance for the two
  parts.
- **`module (...)` and the lines that localised globals for it are gone** from
  the legs and the threats, with `Extend`'s `Map` argument; nothing else of
  the four files changed but comments naming files that moved.
- **No case of `NewBotSoldier`'s, `KitBot`'s or `ReadyBot`'s existed to move**
  (§4.4.1 says they move): the bot branch of `Enlist` was reached by no test.
  The cases of `CreateSoldierPort`, `EquipKit` and `CreateEnlistment` are new,
  and `aiwar_controller_test` now enlists and discharges a bot through the
  real controller, its class a fake that records the order.
- **A sniper's mission** (step 3). `Enlist` made the port, then
  `SnipeOrder (ent, member, soldier)` put the mission on the member and on the
  port's legs, then made the tree. The port is the class's to make now, so
  `SnipeOrder (ent, member)` puts it on the member before the class is called,
  and `CreateEnlistment` makes it its legs' order and reads from it that it
  snipes (`member.snipe ~= nil`, where `Enlist` passed
  `member.role == AiWar.SNIPER`: the same members). The sniper's tree still
  starts with `member.snipe` set.
- **The roster is set before the body is called** (step 3), where it was set
  after the port and the tree were made and before `Enlisted`: `Enlisted` and
  `Start` are inside `CreateEnlistment` and need it listed. Making a port or
  an `Npc` reads no roster.
- **A bot's look is scheduled after its legs, senses and `driven`** (step 3),
  where `ReadyBot` scheduled it between its legs and its senses: the job runs
  on a later tick either way. `ReadyBot`'s one line left is
  `Controller:ScheduleLook`, beside `ScheduleTree`.
- **Whether the engine runs a bot is the class's own state** (step 3):
  `not state.unbound` (`base_nextbot_player`'s, set when the installed engine
  has no `Insert`), where the war asked `player.CreateNextBot2 and
  self.bots [ply]`; and it reaches the engine as its base does, through
  NextBot2's installed services (`Player.current.Engine`, which is
  `nextbot2.engine` on a server), so the tests fake it. The two agree for
  every bot the quota makes while it is connected. They differ at one place:
  a bot kicked is dropped from `bots` at `PlayerDisconnected`, before
  `EntityRemoved` discharges it, so the war skipped `EndGroup` for it; the
  class ends its legs while the player is still valid, as the war already
  destroyed its main tree there. To check live (the war's end kicks every
  bot).
- **`ENT:CreateEnlistment` and `EndEnlistment` are in
  `behavior/sv_intention.lua`**, the entity's bridge to its intention, and
  the port is still made in `sv_port.lua` (`CreateSoldierPort`).
- **`DebugSubject`'s class moved with `BOT:DebugSubject`** (step 2), its
  `GetVisionParameters` the port class's `SIGHT` taken as the subject is made; the hook
  offers a bot whatever its entry holds, where it asked `entry.soldier.vision`
  first (every bot's port has one).
- **Fixtures of two tests outside the plan's list changed** (step 3):
  `ws_nextsoldier_reads_test` walks `entities/nextbots/` too (the legs are
  given from there now), and `client_shipping_test` lists the NPC's
  `behavior/sv_intention.lua` among the server's files that read the soldier's
  folder.
- **`docs/aiwar-routes-plan.md`** got a note at §6 of where the two files D3
  edits are; its measured paths and line numbers above it were left as
  measured.

Not done: step 5, the live check. What slice 5 leaves is §4.4.6.

#### 4.4.5 Judgment calls (made here; the operator may revisit, §5)

1. The director's object is the port, checked once as it registers; no
   facade. A facade would enforce the port at each call and cost a call at
   each; the test that reads the soldier's side enforces it for nothing.
2. Four objects stay read by name (`war`, `doors`, `carts`, `plans`) rather
   than each of their methods becoming a director method.
3. `state.war` stays the model `War`.
4. The map's helpers are the trait's, and the war reads the soldier for
   them, as it reads it for the doctrine (§5, H).
5. The vocabulary is the first commit, and takes a port's `controller`
   field with it.
6. `KIND` becomes `"WarDirectives"`: the reading taken of "`WarDirectives`
   for the `Orders` chart". If the operator meant another name, it is one
   line and its readers.
7. `Enlistment`, `TeamOf`, `EnlistBot`, `AddGadget`, `EjectFromCart` and the
   three speech methods keep their names: each has its verb or is an
   established idiom (`WS.TeamOf`, the host's `TeamOf`), and `Enlistment`
   has 72 callers and the trait's holders answer by it.
8. `RegisterDirector`, not `Install`: the rule calls `Install` suspect, and
   `game_manager` registers.
9. 5b puts the legs and threats in the class's folder as plain files, their
   `Extend` kept as a local so their lines do not move.
10. The look's job stays one line of the director's `Enlist`, not the
    class's: the calendar is war-wide (§2.4).

#### 4.4.6 What slice 5 leaves

- The director's parts are still files of `battle_brawlers/`, loaded by the
  feature loader, the table named `Controller` inside them (§5, K).
- `sv_gestures.lua` and `sv_responserules.lua` are the director's. Their
  per-soldier ends (a soldier's `speaker`, its gesture memory) could become
  the trait's, the director keeping who witnesses and who greets.
- The NPC's seats are the director's (`FindSeats`); they could be the
  cart's own.
- `sh_aiwar.lua` and `cl_aiwar_slots.lua` are root files of the gamemode.
- D3, and the per-tick work listed above.

## 5. Open questions

- **Taken 2026-12-13, for slice 5 (§4.4), each as recommended.** I, K and N's
  name (`KIND = "WarDirectives"`) are product calls, taken as recommended in
  the operator's absence, to confirm in review; J, L, M, N's order, O, P, Q
  and R are technical calls, taken as recommended. 5a is built on them
  (§4.4.4); R is 5b's. Each is one rename or one later slice to change. The
  questions as they were put:
  - **I. The library's name** (product: the operator's vocabulary).
    Recommended: `battle_brawlers`. `director` alone is a broad role word, which
    the naming rule gives a narrowing noun; `war` is what it directs, and
    matches `WarDirectives` and `WarSoldier`. The others: `aiwar_director`
    (the mode's name, which the console already says with `mp_aiwar_*`),
    `combat_director`.
  - **J. Whose the library is** (technical). Wetsands'
    (`wetsands/gamemode/includes/modules/`, its first). It names the feature
    loader, foundation's `core.port` and the soldier; Sandcastle names none,
    and has no NextSoldier to direct.
  - **K. Whether the director's parts leave `battle_brawlers/`** (product: it
    is the end state of "out of the feature-controller architecture").
    Recommended: not in slice 5. After it the feature is the director's
    per-map loader and nothing else reaches it but through the library, so
    the move is a rename of 45 files and of `Controller` in 8,000 lines, with
    `dev.reload`'s adoption, `feature_parts_test`, the `A` mount, the suite's
    claim and 71 tests' `battle_brawlers.*` requires to follow. It changes no
    owner (§2.3). If wanted, it is a slice 6 of its own, and it should first
    say what replaces the feature loader's per-map loading.
  - **L. The port is the director's own object**, held to `PORT` once as it
    registers, no facade (technical). A soldier's call costs what it costs
    today. A test reads the soldier's side and holds it to the port's names.
  - **M. A soldier's intention keeps the model `War` as `state.war`**
    (technical), not the director: `Field`, `FireTeamMembers` and `Member`
    stay the model's.
  - **N. The vocabulary is the first commit of 5a** (technical), and it takes
    `entry.npc`, `ENT.warOrders`, a port's `controller` field and `KIND`. It
    leaves `Controller` inside `A/` (K), `ENT.warPort`, `WarSoldier` and the
    squad layer's words. `KIND = "WarDirectives"` is the reading taken of
    "`WarDirectives` for the `Orders` chart": the operator may mean another
    name (product, one line).
  - **O. The order: 5a, then 5b, then the routes plan's D3** (technical; which
    of 5b and D3 matters sooner is the operator's priority). 5b is a day and
    certain; D3 is gated on an experiment and edits the files 5b moves.
  - **P. A soldier dying on a map with no war no longer loads the war**
    (technical; the one behaviour 5a changes). Today `npc_nextsoldier`'s
    `OnDeath` loads all of `A/` to learn none is fought.
  - **Q. `sv_gestures.lua` and `sv_responserules.lua` stay the director's**
    (technical). §4's sketch had them as "possibly" per-soldier; most of each
    spans soldiers.
  - **R. Each body makes and ends its own enlistment, in 5b** (technical):
    `CreateEnlistment`, `EndEnlistment`, `CreateSoldierPort` on
    `npc_nextsoldier` and `player_beachbot`, none on NextSoldier's bases. If
    5b runs long, this step is the one to leave for a day of its own: 5b's
    steps 1 and 2 stand without it.
- **Decided 2026-12-13: the orchestrator's home (slice 5)** is a director: a
  singleton that is also a global library in `includes/modules/`, a
  `module ("...")` manager in the manner of `round_manager`, after L4D2's
  Director. Slice 3 keeps to it. The trait reaches the war only through a
  port's `controller` field, never `WS.Feature ("aiwar")` or `Controller`, so
  slice 5 changes what that field holds and not the trait.
- **Decided 2026-12-13: where the behaviours live (slice 4).** They go in a
  soldier folder of their own, beside both bodies (`npc_nextsoldier`,
  `player_beachbot`), registered by name in `action_registry`. Neither body owns
  them, and both name them by registry name. Slice 3 keeps to it. The trait
  holds no behaviour, and `A/nextsoldier/legs.lua` and `threats.lua` stay where
  they are. Slice 4 moves them into that folder, and their
  `Extend (Map, BotSoldier)` seam moves with them.
- **Taken 2026-12-13, for slice 4 (§4.3), each as recommended:** E, the folder
  is `entities/soldier/`; F, only `intention.lua`, `doctrine.lua` and the
  readers' locals take the new vocabulary now; G, `legs` and `threats` move as
  `bot_legs` and `bot_threats`; H, the doctrine is the soldier's. These are
  technical calls made while the operator was away, who may revisit any of
  them. The questions as they were put, each with its recommendation and what
  the other costs:
  - **E. Where the soldier folder is.** `entities/soldier/`, a sibling of
    `entities/entities/` and `entities/nextbots/`, or `gamemode/soldier/`,
    a sibling of `player_class/` and `gamerules/` (classes registered by
    name with a global manager, as these are with `action_registry`).
    Recommended: `entities/soldier/`. It is "beside both bodies" as decided,
    and a reader looks for a soldier's AI in the entity tree. It costs eight
    small changes, each test first (the loader's and the harness's
    `entities.<...>` rule, the reload's kind and scan, the mount, the suite's
    claim, one test's root; risks 20 and 21). `gamemode/soldier/` costs three
    (the reload's kind, the mount, the claim), needs no loader rule, and
    makes a global `soldier` instead of `entities`. Under it, step 1 loses
    its loader half and the module names are `soldier.<file>`; nothing else
    in §4.3 changes.
  - **F. How much of the "orders" vocabulary slice 4 takes.** Slice 4 has to
    name a new file for the tree's root and rewrite every
    `local Orders = require (...)` line (14 files of `A/`, the bot class, 14
    tests) whatever it is called. Recommended: take only that. The root file
    is `intention.lua` (the running tree: its root, its sides, `NewState`,
    `InitialAction`), the roles' file is `doctrine.lua`, and a reader's local
    is `Intention` or `Doctrine`. Named `behaviors.lua` or `monitors.lua` now,
    the file would be renamed in slice 5, and a rename of a file that
    registers actions is a map change on every server (risk 17) and the same
    readers again. Everything that is the director's seam waits for slice 5,
    as decided: `ENT.warOrders` and the bridge's "directed intention", the
    entry's `npc` field, read across `A/` through `Enlistment ()`,
    `WarDirectives`, `KIND = "aiwar"` and `docs/aiwar-command.md`. If the
    operator wants the vocabulary whole in one slice, the file is
    `monitors.lua` until then.
  - **G. `legs.lua` and `threats.lua`.** They are not actions. Each adds
    methods to the bot's port class (`Extend (Map, BotSoldier)`), and the
    NPC has neither. As decided they move into the soldier folder with their
    seam, here as `bot_legs.lua` and `bot_threats.lua`; that move is a
    rename (§2.3), and they move again when the bot port goes into
    `player_beachbot/` (slice 5, decision C). The other ways: leave them in
    `A/` until slice 5 and move them once; or put them in `player_beachbot/`
    now, where `dev.reload` would reload the class and not the port they
    extend. Recommended: as decided, so `A/nextsoldier/` is gone whole and
    the two reload with the folder; the names say whose they are.
  - **H. Whose the doctrine is.** `doctrine.lua` (the roles, their goals and
    numbers, the payload doctrine) is read by eight scenario files and by the
    soldier's `Objective` at every think. It could stay the war's
    (`A/doctrine.lua`), with the soldier folder reading the war for it.
    Recommended: the soldier's. The roles are the interface `Objective`
    defines and each scenario fills in, so they sit with what reads them;
    the war then reads the soldier for two things, the doctrine and the
    tree, and the soldier reads the war for its models and its field.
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
  - **C. Moving the bot port into `player_beachbot/`** (`sv_port.lua`,
    `sv_walk.lua`) now, rather than in slice 5 as §4 sketches. Recommended:
    not now. Its methods capture `Map` at load, which a class file does not
    have, and `legs.lua` and `threats.lua` extend it. Their move is slice 4's.
    Moving it now would mean either deciding that seam ahead of slice 4, or
    building a temporary lazy one.
  - **D. A live bot taking a reloaded trait at its next life**, as a feature
    reload reaches it today, rather than in place. Recommended: accept it until
    C is done.
- **The class's name.** `player_beachbot` in `entities/nextbots/`, as built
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
