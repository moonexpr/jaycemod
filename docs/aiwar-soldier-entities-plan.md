# The AI war's soldiers as entities: plan

Status: proposed 2026-12-08, for the operator's review. Slice 1 is planned in
detail; the later slices are sketched. Nothing below is built.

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
2. **The tree's shape changes.** A second `engine.Insert` on a NextSoldier is
   refused, so the war's orders can no longer be inserted fresh each life
   (`engine.End`, then `Insert`, as now). The class's root is inserted once and
   lives as long as the bot. Each life's orders must become an action *under*
   that root. Anything that reads the stack's shape (the nb2 debug layer,
   `ns_*` reports, tests that assert on `Stack()`) will see an extra frame at the
   top.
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

## 3. Slice 1: the war's bot player as a class

A NextBot2 player class, `ws_bot_soldier` (the name is provisional), in
`gamemode/player_class/bot_soldier.lua`: GMod's usual folder for a player's class,
next to the `player_combatant_*` classes the bots already play. That folder then
holds two kinds of class, along two axes: a `player_manager` class says *what*
the player is in the game (its role, model and loadout), and a `nextbot2.player`
class says *who* drives it. The file is server-only and `init.lua` includes it by
a line written by hand.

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
   Find out how a life's orders go under a root inserted once. The candidates are
   the root's `InitialContainedAction` begun again each life (does the engine
   restart it on `Reset`?) or a `ChangeTo` from an at-ease action when the bot
   enlists. Decide from the engine's source and one probe on the dev server, not
   from the fakes.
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
6. **Live check** on the dev server, using the measures the earlier work used:
   ctf_2fort 8v8 (`docs/nextsoldier-engine-behaviors.md`'s run) and pl_upward
   16v16 (`docs/aiwar-components-plan.md`'s baseline). Pass means: 66.7 ticks a
   second held at 8v8; `aiwar_tick_probe` no worse than the last baseline at
   16v16; deaths and respawns with no new `lua_errors`; the nb2 debug layer shows
   each bot's stack; and `dev.reload` of the class reaches the live bots.

**Done when** `A/sv_bots.lua` has no per-bot hook, the quota's bots are created
from the class, each bot holds its own state, and §3.1 and §3.2.6 pass.

## 4. Later slices (sketch, to be planned when reached)

2. **`npc_nextsoldier` as a folder entity** (`behavior/`, `body/`, `vision/`,
   `locomotion/`, as Club Random's `npc_civilian`). It takes in `A/sv_soldier.lua`'s
   port and `WS.WarSoldier`, and its state moves onto `self`.
3. **A soldier trait** (`includes/trait_soldier.lua`, applied as
   `trait_teamplay` is): what the two ports share (routes, cover, kits, gadgets,
   health kits), applied to the class and to the entity.
4. **The behaviours move into the soldier**: `A/nextsoldier/behaviors.lua`
   (2,416 lines), `legs.lua`, `threats.lua` and `sniper.lua`, still registered by
   name. Mark `docs/nextsoldier-behaviours-plan.md` superseded.
5. **The orchestrator stands on its own.** `A/` loses its per-soldier parts
   (`sv_bots.lua`'s per-bot half, `sv_bot_soldier.lua`, `sv_bot_walk.lua`,
   `sv_soldier.lua`, and possibly `sv_gestures.lua` and `sv_responserules.lua`)
   and answers soldiers through a port in place of the 15 controller calls of §1.

## 5. Open questions

- **The orchestrator's home** once it stands alone, given that it is not a
  gamerules class. One candidate is a manager library in `includes/modules/`, as
  `round_manager` is. Another is a singleton in the manner of TF2's
  `CTFBotManager` or L4D2's Director. Decide before slice 5.
- **Where the behaviours live when one soldier has two bodies.** One option is
  the NPC entity's `behavior/` folder, which the bot class names by registry
  name. Another is a folder of their own beside both. Decide before slice 4.
- **The class's name and file.** `ws_bot_soldier` in `player_class/` is
  provisional (§3).
