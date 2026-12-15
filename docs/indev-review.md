# What is on `indev`, for review

`indev` exists in the superproject and in each submodule changed; the superproject's `indev`
pins each at its `indev` commit. Each entry says what landed, where, and what was checked. Newest
first. Checked live means dev instance 1, ctf_2fort, 8v8 (16 soldiers), never more.

## 2026-12-14: the gate of D3, bot players on the engine's `PathFollower`: yes, with conditions

The experiment `docs/aiwar-routes-plan.md` §5 asks for before any product work on D3:
`.workbench/experiments/bot-player-pathfollower/` (its README has the question, the numbers
and how to run it). No product work was started.

- **The answer:** the engine's `PathFollower::Update`, run on a bot player from its Upkeep with
  its `ILocomotion` answered in Rust, drives it: `Approach` and `FaceTowards` once an update,
  2600 units down ctf_2fort's stairs in 11.8 s against `path_delegate`'s 11.8 s, three of
  three. It does not get a bot out of BLU's spawn (the path crosses the doorway inside a door
  frame: none of three; `path_delegate` 8.2 s) and never takes the drop toward mid (the drop
  point's floor goes on; `path_delegate` 16.2 s). The switch needs the mesh's jambs and side
  drops solved natively first; the plan's D3 section says how the order changes.
- **What:**
  - NextSoldier, native: `engine.ExperimentFollowPath (ply, path, gait)` and
    `engine.ExperimentFollowReport (ply)`, named for what they are; nothing calls them, and a
    bot never handed a path is driven as before. `nb_player/experiment_follow.rs` (the
    locomotion, with tests), `experiment_follow_bind.rs`, `nb_locomotion/path_follow.rs`
    (where `Update` is in a path's vtable, read from GMod's `Path:Update` at bind, held to the
    binary by a test; win64 only). Shipped files touched: a `follow` field and one call in the
    soldier's Upkeep, `Driven::standing` and `direct`, `path_at`, the entries.
  - **New unsafe to look at:** `actors_bind::experiment_override_slot` writes one slot of an
    adopted component's vtable copy from outside the code that composed it, for
    `GetGroundNormal`, the first hook answering a reference; and the followed path is Lua's
    object held by address across ticks (kept from collection while followed).
  - The experiment: `follow.lua` (routes, legs, measuring), `run.py`, `lua_method_code.py`.
- **Where:** nextsoldier `ac92579`; superproject the commit carrying this entry.
- **Checks:** `cargo test --lib` in `addons/nextsoldier/native`: 481 pass (10 of them new), the 4 that pin
  offsets to an older `server.dll` fail as before (`area_layout`, `path_compute`, `reach`,
  `actor_layout`); clippy on the Windows target clean but for `memory/image.rs:252`, as before.
  `check_lua.sh nextsoldier tooling`: 2486 passed, only `cfg_defaults` and `hook_names` fail,
  as before. Live: instance 1, ctf_2fort, one bot at a time, 32 runs, no crash, no
  `lua_errors`. The war was not running; no A/B of the war's bots (that is D3's own).

## 2026-12-13: each soldier's body enlists itself; the bot's port in its class's folder

Slice 5b of `docs/aiwar-soldier-entities-plan.md` (§4.4.3; what was built and where it departs
from the plan, §4.4.4), steps 1 to 4, then checked live (below).

- **What:**
  - The bot's half of the soldier port is `entities/nextbots/ws_bot_soldier/`'s: `sv_port.lua`
    (was `features/aiwar/sv_bot_soldier.lua`), `sv_walk.lua` (`sv_bot_walk.lua`), `sv_legs.lua`
    and `sv_threats.lua` (`entities/soldier/bot_legs.lua`, `bot_threats.lua`), plain files
    `init.lua` includes by hand in that order, moved word for word. The port class is
    `BOT.warPort`, one table kept across a reload of the class and filled again in place.
  - The folder loads on every map, so the three feature models the port required at its top
    are read on first use (`BOT.WarModels`), and a sniper's sight is made with the first
    sniper's port.
  - The class makes what is a bot's own: `CreateSoldierPort` (was the war's `NewBotSoldier`),
    `EquipKit` (`KitBot`), `DebugSubject`, and its enlistment, `CreateEnlistment (me, director,
    team, member)` and `EndEnlistment (me, entry)`: its port, its directed intention, the entry
    kept and started, its legs, its senses, whether the engine drives its keys.
  - `npc_nextsoldier` makes its own too: `ENT:CreateEnlistment (director, team, member)` and
    `EndEnlistment (entry)` in `behavior/sv_intention.lua`, inherited by `npc_ctfbot` and
    `npc_civilian`; `ENT:SoldierPort` is `CreateSoldierPort`.
  - The war's `Enlist` keeps the war's side (the member, the slot, a sniper's mission, the
    roster, then the body's one call, a bot's look as a calendar job, an NPC's path spec and
    relations, the squad, the tree's schedule); `DischargeSoldier` calls the body's
    `EndEnlistment` where it destroyed the tree. `features/aiwar/` has no per-soldier file, no
    `BotSoldier`, and makes no port and no tree. `director.behaviors` joined the port's
    `FIELDS`.
  - NextSoldier: `nextbot2.player.IsRegistered (name)`.
- **Where:** sandcastle `50ac7ba`, `254f164`, `1e7ff29`; nextsoldier `a363928`, `fd1f1d9`
  (docs); superproject `61354e52`, `086f71b8`, `cb383ea4` and the docs commit after them.
  Nothing in wartactics or foundation; no Rust.
- **Checks:** `check_lua.sh war tooling ws nextsoldier features` at each step, both passes:
  6884, 6890, then 6910 passed, and only `cfg_defaults` (`cl_friendly_lower`) and `hook_names`
  (`CalcViewModelView`) fail, as before. Cases added to `aiwar_bot_class_test` (13 to 24),
  `aiwar_npc_soldier_test` (27 to 31), `aiwar_controller_test` (64 to 66) and
  `nextsoldier_player_test`. Each was seen failing first but one: the record of an NPC's
  enlistment order through the war's real `Enlist`, written before the cut, passes on both
  sides of it. Ratchets: the war's feature and `entities/soldier/` holding nothing of a bot's
  port, `NewBotSoldier`, `KitBot`, `Npc.New`, `EngineBehaviorFor`, `EndGroup` or `ReadyBot`
  again; the class's five files requiring no `features.*` model as they load, nor on a map
  with no director (seen failing on a require planted at `sv_port.lua`'s top).
- **Assertions changed, each because what it read moved:** the class's folder "is `init.lua`
  alone" is now the five files; `aiwar_director_test`'s allowance for the bot port's parts
  reading `Map.RED` and `Map.BLUE` is "no file of the soldier's side reads a `Map`";
  `aiwar_soldier_folder_test`'s readers of the folder (the war's root none, `sv_enlist.lua`
  the doctrine alone, the NPC the intention, the bot class both); `aiwar_bot_class_test`
  reads the war calling `CreateEnlistment` and `EndEnlistment` where it read `Enlisted`. The
  moved tests (`aiwar_bot_soldier_test`, `aiwar_bot_legs_test`, `aiwar_bot_threats_test`)
  keep theirs.
- **Live, 2026-12-14, passed** (ctf_2fort, loaded by a map change):
  - No war: `FindDirector ()` nil, `ws_bot_soldier` registered. Six of the war's pure models
    are loaded on every map (`features.aiwar.arms`, `kill_feed`, `marksmanship`, `model`,
    `profiles`, `slots`), none of the director's parts or the soldier's folder: whether those
    six should load is for review (not measured before this slice).
  - 16 bots, 170 s: 20 deaths, respawns after each, 15 of 15 on the roster enlisted with a
    whole stack and their legs' group, 13 moving at the sample, 66.7 ticks a second.
  - `dev.reload` of `E/nextbots/ws_bot_soldier/init.lua` (kind `nextbot`): a live bot's port
    kept its table and took new methods; 30 s on, nothing.
  - `mp_aiwar_end`: all 16 dropped, no `lua_errors`.
  - 16 NPCs, 140 s: all enlisted, every stack whole, 2 deaths, `aiwar_route_parity` 40 of 40;
    an `npc_ctfbot` made by hand has its stack. No `lua_errors` in any of it.
  - The server then ran an NPC war 2 h 36 m unattended before it was stopped: no crash.
  - Not run from the list below: the reload of each of the class's other files one by one.
- **To check live** (a map change first: the class's folder has files, and NextBot2 a
  function, that a running server has not loaded; ctf_2fort, 8v8, never more):
  - 16 bots: all enlist, die, respawn and enlist again with stack and legs whole at their
    second life; `RetreatToCover` or `OpenDoor` among the actions run; a sniper-class bot
    snipes (its legs' order its mission); no new `lua_errors`; the war within 5a's 181 to 261
    ms/s;
  - `mp_aiwar_end`: every bot is discharged and kicked with no error. This is the one place
    the engine is called where it was not: a kicked bot's legs are now ended (`EndGroup`) at
    its discharge, which the war skipped because its quota had already dropped the bot;
  - `dev.reload ({ files = { "E/nextbots/ws_bot_soldier/sv_walk.lua" } })` with a changed
    `Hop`: a live bot's port runs the new one at once (`debug.getinfo`), its enlistment kept;
    the same for `sv_port.lua`, `sv_legs.lua`, `sv_threats.lua` and `init.lua`. It is the
    first folder class whose `init.lua` includes files beside it through NextBot2's loader;
  - a map with no war (`mp_aiwar_autostart 0` for one map change, put back after):
    `WS.FeatureLoaded ("aiwar")` false, and `package.loaded` has none of
    `features.aiwar.marksmanship`, `features.aiwar.sniper`, `features.npc.bot_steering`,
    `entities.soldier.intention`;
  - 16 NPCs (`ns_soldiers_actor npc`): as 5a's run (66 ticks, 24.7 to 30.9 ms/s, every stack
    whole, deaths and respawns, `aiwar_route_parity` 40 of 40); an `npc_ctfbot` enlists and
    dies with no error;
  - `ns_bots_goto` and `ns_bots_release`; `nb2_debug` on a bot (its subject is the class's
    now); `aiwar_tick_probe` (`BotSoldier.*` read off the class); `dev_quicksave` and
    `dev_quickload`; a forced round end.
- **To look at in review** (each a call made where the plan was silent, the operator away;
  §4.4.4 has the reasons):
  - `nextbot2.player.IsRegistered`, a function added to NextSoldier's library so the port's
    file can find its class's last load without a `pcall` round `Get`;
  - `BOT.WarModels`, how the port's files reach the class's lazy models;
  - whether the engine runs a bot is the class's `not state.unbound`, not the war's
    `player.CreateNextBot2 and self.bots [ply]`, and the class reaches the engine through
    NextBot2's installed services (`Player.current.Engine`) as its base does;
  - a sniper's mission goes on the member before the class is called, and the class reads
    from `member.snipe` that it snipes and makes it its legs' order;
  - the roster is set before the body's call (it was set after the port and tree were made),
    and a bot's look is scheduled after its legs and senses (it was between them);
  - `ENT:CreateEnlistment` lives in `behavior/sv_intention.lua`; `Controller:ScheduleLook` is
    what is left of `ReadyBot`;
  - no test reached `Enlist`'s bot branch before this: the cases the plan says "move" are new;
  - `sv_walk.lua`'s and `sv_port.lua`'s three lines over 120 columns moved as they were (D3
    rewrites those files);
  - docs that are plans or handoffs of work already done (`nextlegs-war-bots-plan.md`,
    `wartactics-engine-plan.md` and the like) still name the old files.

## 2026-12-13: the war director, `war_director`, and the port a soldier reaches it by

Slice 5a of `docs/aiwar-soldier-entities-plan.md` (§4.4; what was built and where it departs
from the plan, §4.4.4), steps 1 to 6. Slice 5b (the bot's port into its class's folder, each
body making its own enlistment) is not started.

- **What:**
  - The words: a soldier's entry holds its directed intention as `entry.intention` (was
    `npc`); a port holds the war's orchestrator as `director` (was `controller`);
    `npc_nextsoldier`'s bridge is `ENT.directedIntention` in `behavior/sv_intention.lua` (was
    `warOrders`, `sv_orders.lua`); a soldier's tree is made under the kind `WarDirectives`
    (was `aiwar`).
  - `war_director`, Wetsands' first library in `gamemode/includes/modules/`, the server's:
    `PORT`, `METHODS` (19), `FIELDS` (`carts`, `doors`, `plans`, `war`), `RegisterDirector`,
    `LoadDirector`, `FindDirector`, `IsRunning`. `features/aiwar/sv.lua` registers its
    controller with it each time it runs. Nothing outside `features/aiwar/` names the aiwar
    feature but the library.
  - On the director, renamed at every caller: `IsKitReachable`, `FindSetupZone`,
    `CountGadgets`, `MeasureReadyDistance`, `PlayGesture`, `ReportFallen`, `DischargeSoldier`;
    added: `IsSoldier`, `FindCart`, `FindSeats`, `IsPaused`, and `seats` in the root.
  - A body's facts about the map (`Point`, `ToVector`, `IsDoor`, `DoorOpenable`,
    `PassThrough`, `OnFloor`, `WALK_MINS`, `WALK_MAXS`, `WALK_LIFT`, `WALK_MAX_RISE`) are the
    soldier trait's exports; `features/aiwar/sv_map.lua` takes them from it.
  - `dev.reload` reloads the gamemode's `includes/modules/<name>.lua` in place (kind
    `library`).
- **The one behaviour changed (decision P):** a soldier's body on a map with no war (an
  enlisted NPC dying, a bot's spawn, keys or death) no longer loads the war's feature to learn
  none is fought. The probes that only look no longer load it either.
- **Where:** sandcastle `3d72f11`, `514cec0`, `366c12b`, `352dfcb`, `4d000f7`; superproject
  `d5baa2fe`, `5bf8ef98`, `ce42403f`, `7cc6dc50`, `7296b795` and the docs commit after them.
  Nothing in wartactics, nextsoldier or foundation; no Rust.
- **Checks:** `check_lua.sh war tooling ws nextsoldier features` at each step, both passes
  (with `foundation` at step 2 and `games rounds addons foundation` at step 5): only
  `cfg_defaults` and `hook_names` fail (and `foundation_index` over `features/wheel/cl.lua` in
  the foundation group), as before. New tests: `aiwar_director_test` (15 cases) and
  `dev_reload_library_test` (3); cases added to `aiwar_controller_test`,
  `aiwar_npc_soldier_test`, `aiwar_bot_class_test` and `foundation_layers_test`. Each was seen
  failing first. Fixtures followed the names in 15 existing test files; no assertion changed.
- **Live, 2026-12-13, passed** (ctf_2fort, loaded by a map change):
  - With no war: `war_director`'s four functions exist, `FindDirector ()` nil, `IsRunning ()`
    false; an `npc_nextsoldier` made and killed by hand left `FindDirector ()` nil (the feature
    not loaded), no `lua_errors`.
  - `LoadDirector ()` gave the aiwar feature's controller, and `FindDirector ()` it after.
  - 16 NPCs, 150 s: 66.5 ticks a second, the war 27.6 ± 0.9 ms/s (p99 a tick 5.33 ms), 6
    deaths, all enlisted, each entry with `intention` and no `npc`, the bridge
    `directedIntention` and no `warOrders`, every stack whole, `aiwar_route_parity` 40 of 40.
  - `dev.reload` of `A/sv_enlist.lua` and of `G/includes/modules/war_director.lua` (kind
    `library`): both reloaded, the director still registered and running.
  - `dev_quicksave` then `dev_quickload`: 16 soldiers kept, nothing missing.
  - 16 bots, 150 s: 14 deaths, all enlisted, `ws_aiwar_report` prints; no `lua_errors` in any
    of it.
  - Not checked live: pause, the slots commands.
- **To look at in review:**
  - decisions I to R of the plan's §5, taken as recommended, the operator away. Three are
    product calls to confirm: the name `war_director` (I), the director's parts staying in
    `features/aiwar/` with `Controller` as their local (K), and `KIND = "WarDirectives"` (N);
  - the library is sent to clients as source, as `trait_soldier.lua` is, by `init.lua`'s scan
    of `includes/`, and run by none: should the scan leave `includes/modules/` and the traits
    out?
  - ten helpers moved to the trait, not the plan's eight (`OnFloor` and `WALK_MINS` too); the
    NPC's port reads the clip masks and the teams from `WS`;
  - the trait's top level now reads `gameplay.movement` (for the walk sweep's box), on every
    map, as the bodies' files include it; it still requires no feature;
  - `bot_legs.lua` reads the helpers off its `Map` argument until 5b moves it;
  - `IsSoldier` in the ports' trace filters is a method call where it was a table read;
  - `foundation_layers_test` ranks a gamemode library in no tree and holds it to
    foundation's structures and formalisms;
  - `dev.reload`'s `library` kind is the running gamemode's own `includes/modules/` only:
    Sandcastle's libraries keep state in file locals a rerun would lose;
  - who loads and who finds (§4.4.4): `sv_voices.lua`, `sh_toggles.lua` and
    `features/builder` find where they loaded, each behind a war known to run;
  - the tests' locals named `npc` were left, and `docs/aiwar-command.md` got a note of the
    words rather than a rewrite.

## 2026-12-13: the war's behaviours in the soldier's own folder, `entities/soldier/`

Slice 4 of `docs/aiwar-soldier-entities-plan.md` (§4.3; what was built and where it departs
from the plan, §4.3.3), steps 1 to 7.

- **What:** `features/aiwar/nextsoldier/` is gone. Its 2,322-line `behaviors.lua` is eight
  files of Wetsands' `entities/soldier/` (`doctrine`, `situation`, `travel`, `objective`,
  `retreat`, `carnage`, `sniper`, `intention`), with `bot_legs` and `bot_threats` beside them,
  cut word for word; the largest is `objective.lua`, 885 lines. The 15 registered action names
  are unchanged. The loader resolves a module named `entities.<...>` under the gamemode's
  `entities/`; `dev.reload` reloads the folder (kind `soldier`); the mount is `SO`.
- **No new global.** The modules are named `entities.soldier.<file>` in `package.loaded`
  alone: `WS.require` hands each its table before its chunk runs, and `module (...)` then
  builds no global. There is no global `entities`.
- **Where:** sandcastle `6900332`, `1722d50`, `d7b1cd8`, `700b223`, `b51d711`, `c504d45`;
  superproject `3d2c9d42`, `12052713`, `66cb0adc`, `fef2586a`, `0d4dc916`, `6518b272` and the
  docs commit after them. Nothing in wartactics, nextsoldier or foundation; no Rust.
- **Checks:** `check_lua.sh war tooling ws nextsoldier` at each step (`foundation war tooling`
  at the first), both passes: only `cfg_defaults` and `hook_names` fail (and `foundation_index`
  over `features/wheel/cl.lua` in the foundation group), as before. New tests:
  `aiwar_soldier_folder_test` (17 cases) and `dev_reload_soldier_test` (6).
- **Live, 2026-12-13, passed** (loaded by a map change): no global `entities`; the actions'
  functions come from `travel.lua`, `objective.lua`, `retreat.lua`, `carnage.lua` and
  `sniper.lua`; `SO/travel.lua` resolves.
  - 16 NPCs, 150 s: 66.5 ticks a second, the war 28.2 ± 0.8 ms/s (p99 a tick 5.79 ms), 3
    deaths, all enlisted, every stack whole, `aiwar_route_parity` 40 of 40, no `lua_errors`.
  - `dev.reload ({ files = { "SO/travel.lua" } })` reloaded the folder's ten modules and
    `Travel` took new functions.
  - A forced round end (`mp_forcewin 2`): `Humiliated` and `SeekAndDestroy` ran, no
    `lua_errors`.
  - 16 bots, about 170 s: 19 deaths, all enlisted, `RetreatToCover`, `OpenDoor` and
    `FindHealth` among the actions run, no `lua_errors`;
    `dev.reload ({ files = { "SO/bot_legs.lua", "A/sv.lua" } })` reloaded both, nothing after.
  - Not checked live: a sniper's `SniperLurk` (none was drafted) and the tuner on
    `REGROUP_RANGE`.
- **To look at in review:**
  - the module naming: a table seeded in `package.loaded` rather than a name under an existing
    root (`features.`, `games.`) or plain files; the reasoning is §4.3.3's;
  - decisions E to H of the plan's §5 were taken as recommended, the operator away;
  - `client_shipping_test` now lets the war's `inspect.lua` and `scenario/*.lua` (sent to
    clients, run by none) name the folder clients are not sent: should those be sent at all?
  - `Hunting` is `situation.lua`'s, not `carnage.lua`'s, and `OwnCart` and `GOLDEN_ANGLE` are
    the doctrine's exports: the plan's own rules against its table;
  - the modules' locals `TravelModule`, `ObjectiveModule`, `RetreatModule`, `CarnageModule`;
  - a soldier reload runs the modules in name order, so `intention` before `retreat`: its host
    reads the others through their modules at each call, so nothing is stale;
  - the SO mount and the suite's claim landed with the files (step 2), not step 1;
  - eight lines wrapped past 120 characters, the only edits to the moved code besides the
    qualifiers and fourteen locals exported.

## 2026-12-13: `graph.meshsearch`, and Source's constants out of foundation

- **What:** `foundation.wetsands.navsearch` is `graph.meshsearch`, beside `graph.pathfinder` and
  `graph.search`; the `wetsands` namespace is gone. foundation's Source SDK constants (the
  generator, `build/headers.rs`, `vendor/source-sdk-2013`) moved to
  `addons/nextsoldier/native/nextsoldier`, their only reader.
- **Where:** foundation `2ecec23`, nextsoldier `dc610fb`, sandcastle `aa6288a`, wartactics
  `d6fc160`, superproject `c77dfe13`.
- **Checks:** `check_lua.sh foundation games nextsoldier navgenplus war features tooling`, both
  passes: only `cfg_defaults`, `hook_names` and `foundation_index` (`features/wheel/cl.lua`)
  fail, as before. `cargo test`: foundation 81 pass, nextsoldier and the api crate pass,
  nextbot2's 4 server-binary-pinned failures as before. Clippy clean on foundation and
  nextsoldier's crate.
- **Live:** `graph.meshsearch.New` native, `wetsands` nil, `CreateSearchWalker` a function; 16
  NPCs enlisted; `aiwar_route_parity` 40 of 40; lanes planned for both teams; no `lua_errors`.
- **To look at in review:**
  - the name `graph.meshsearch`;
  - Source's `GO_*` traverse kinds stay in it, a contract shared with `navgenplus.obstruction`;
  - callers keep the local name `NavSearch`;
  - the moved Rust was not run through `cargo fmt` (the crates are not rustfmt-clean);
  - `.workbench/experiments/routes` is marked closed, not ported.

## Known and unresolved, across what is on `indev`

- linux64 is not compiled here (no Docker, no linux target): the nextsoldier merge of the
  linux64 work with the pricer design is unverified there.
- `cargo clippy -D warnings` fails in nextbot2 files nothing here touched (`memory/image.rs`,
  `memory/elf.rs`, `nb_vision/nextbot_vision.rs`, `path_compute_linux64.rs`).
- The war's cost moves more between runs than between versions (NPCs 24.7 to 30.9 ms/s, bots
  181 to 261): a verdict needs the saved-fight bench (`aiwar_bench.py`) at 8v8.
- Single long ticks seen once or twice a run (150 to 449 ms), unexplained.
- Not checked live: a boss's paths and the setup gates' routes through the handed-in pricer.
