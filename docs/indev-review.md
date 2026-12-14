# What is on `indev`, for review

`indev` exists in the superproject and in each submodule changed; the superproject's `indev`
pins each at its `indev` commit. Each entry says what landed, where, and what was checked. Newest
first. Checked live means dev instance 1, ctf_2fort, 8v8 (16 soldiers), never more.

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
- **Live: not run.** To check, on instance 1, ctf_2fort, 8v8, loaded by a map change (the
  library's line is in `init.lua`, a root file), the plan's §4.4.2 step 7:
  - on one map change with `mp_aiwar_autostart 0` (put back after): `war_director` is a
    table, `FindDirector ()` nil and `WS.FeatureLoaded ("aiwar")` false, and still false after
    an `npc_nextsoldier` is spawned and killed;
  - `mp_aiwar_start`: `IsRunning ()` true, `FindDirector () == WS.Feature ("aiwar")`;
  - 16 NPCs, 150 s, and 16 bots, 170 s, against the numbers of the entry below: all enlisted,
    every stack whole from `WarSoldier` down, deaths and respawns (`ReportFallen`,
    `DischargeSoldier`), `aiwar_route_parity` 40 of 40, no new `lua_errors`;
  - every soldier's `entry.intention` answers `Stack ()`, under the kind `WarDirectives`;
  - an NPC sits on a cart and stands off it (`FindCart`, `FindSeats`), on a payload map;
  - `ns_soldiers_paused 1` and `0` (`IsPaused`); `mp_aiwar_slots_print`; `mp_aiwar_end`, then
    `IsRunning ()` false; a forced round end (`mp_forcewin 2`);
  - `dev.reload ({ files = { "A/sv_enlist.lua" } })` and of the library's file: the war goes
    on, the director the same table, the roster's count unchanged;
  - `dev_quicksave`, `dev_quickload`: the `aiwar` section restores its soldiers with no note;
  - the probes still reach the director: `aiwar_tick_probe`, `aiwar_route_parity`,
    `bot_status`, `stuck_census`.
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
