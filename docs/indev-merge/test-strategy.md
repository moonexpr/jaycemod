# Test strategy after the indev merge

Written 2026-12-24 by the test engineer, for the PROMPTER. Scope: jaycemod and its four submodules at
their indev heads (`/tmp/claude-0/s/013360677536/scratchpad/indev/`). Nothing was run, written or
committed for this: it is judgment from reading the three merge reviews, the harness
(`tests/harness.lua`) and about twenty test files. Sampled, not surveyed.

The PROMPTER's constraint is taken as fixed: no tests of source or doc text, no load-and-see smoke
tests, no tests of structure (file placement, who requires whom, layer, index and layout guards,
"every X is listed in Y").

## 0. The short answer

1. **Test behaviour through public names only.** A test names a published global, a registered class
   or action, a port. It never names a file path or matches source text. The harness alone knows
   where a file is.
2. **Turn each structural rule into a refusal in the thing that enforces it** (the loader, the
   runner, the registry), and test the refusal with the world passed in as data. The rule then moves
   with the code instead of failing on every restructure.
3. **Use oracles that do not know the layout:** a second implementation (the twins), a metamorphic
   relation, a conservation law, the engine's real binary.
4. **What only the game can settle goes to a plan on the live server**, not to a fake built to agree.

Why the last branch hurt: 87 of 527 test files open files or pipes on the tree, and `T.ROOT`,
`T.File` and `T.ADDON_TREES` appear about 190 times in test files. Tests that know paths are why
roughly 200 had to be repointed, and repointing is where assertions get lost unnoticed.

## 1. The kinds of test to write

### K1. Model scenarios over a port, asserted as effects in order

- **Asserts:** given a situation, the model produces these effects, in this order, at these times.
  `tests/rounds_game_test.lua` is the pattern (98 cases, the effect list per scenario).
- **Coupled to:** the model's public calls, its port, its tunables read by name. **Not to:** where the
  file lives, who includes it, its private fields.
- **Runs:** LuaJIT harness, both passes where a twin exists.
- **Example (round_manager's lost tests):** drive the real `gameplay_system.Rounds` part
  (`T.LoadRoundsController`) with a real round timer and a passed-in clock, through `round_manager`:
  `AddTime(30)` then advancing the clock 10 s leaves `TimeLeft` 20 s more than before; `AddTime(-n)`
  larger than what is left ends at 0, never below; `SetTimeLeft(-5)` is 0; with no HUD timer shown
  `AddTime` and `SetTimeLeft` answer `false` and the reason, and `TimeLeft` is 0; time credited to a
  team reaches the announcer effect and a negative one does not. Against a fake `Rounds` this would
  be a wiring test and should not be written: `round_manager` is now a 200-line facade, so its rule
  is only visible through the real round.

### K2. A mechanism run for real against the smallest host that can hold it

- **Asserts:** what the mechanism guarantees to its callers, observed from outside.
- **Coupled to:** the mechanism's three or four public functions and plain tables standing in for
  the gamemode. **Not to:** which parts register, or in what file.
- **Runs:** LuaJIT harness.
- **Example (`gameplay_system.Hook`, gap R3):** on a plain base table and a derived table with
  `BaseClass`:
  - a hooked event's callbacks run exactly once per call, though the base and the derived function
    are both patched and the derived calls its base;
  - the first callback returning non-nil is the answer and the gamemode's own function does not run;
  - with no answer, the gamemode's own function runs once with `self` and the arguments;
  - a function assigned over a patch after load is patched again at the first `Tick`, and the
    callbacks still run once;
  - hooking the same name again replaces the callback, never adds a second;
  - one part's `Tick` erroring is reported and every other part's `Tick` still runs.

  The three defects the indev review found by reading (a callback run twice, `CartRules` never
  reached, one erroring `Tick` stopping the rest) are each one of these, written first and seen
  failing against the commit before its fix.
- **Blocker:** `gameplay/init.lua` defines the hook core and then `include`s all fourteen parts in
  the same file, so the core cannot be loaded without them. Either sandcastle's owner moves the core
  (`Run`, `Resolve`, `Patch`, `Hook`, `Settle`) into a pure file of its own, or the harness loads
  `init.lua` with `include` answering inert parts. The first is right; the second is what the
  harness's current fake (`harness.lua:147-163`, `Hook = function () end`) should be replaced by
  meanwhile. That fake is why 0 tests reach the mechanism today.

### K3. Statechart scenarios, contracts and properties

- **Asserts:** the bot ends up doing X given a situation; an invariant holds in a state; an order
  holds across states.
- **Coupled to:** action names and the soldier port. Action names did change on indev (`Humiliated`
  to `BeachBotHumiliated`), so put names in domain steps: a rename is one step file, not every
  scenario. **Not to:** files, the engine's private fields.
- **Runs:** LuaJIT harness, on the Lua twin of the engine only. The native engine is not observed.
- **Example (`sv_travel.lua`, the squad, `player_nextsoldier/*`):** "a soldier travelling whose move
  fails as unreachable gives up the goal and does not ask the same route again" as a scenario; "while
  `LegsRetreat` is active the body is never asked to approach the threat" as a property; "leaving any
  `Legs*` action releases the body" as a state `post` contract bound in the shared setup.
- **Tooling gap:** jaycemod has no `lib_statechart`: no test file calls `Chart.Run`, `Chart.Feature`
  or a contract. The plugin's reference copy and its own tests must be vendored first.

### K4. Differential tests: two implementations, one generated input

- **Asserts:** the Lua twin and the native twin give the same observable answers to the same
  sequence of operations, the sequence drawn by `math.choice` from a seed in the failure message.
- **Coupled to:** the module's public interface. **Not to:** either implementation.
- **Runs:** native pass (it needs both twins in one process, as
  `foundation_native_boundary_test.lua:42` already does for one calendar case).
- **Example:** a few hundred seeded sequences of `System`, `Every`, `Wake`, `Cancel`, `Run`, with
  jobs that raise, against `list.calendar` and `native.list.calendar`: same jobs run in the same
  order, same `Size`, same `Report`. This is the test `f6d204e` (the calendar fix) lacked; on Linux
  it would not have caught the Windows fault either (see K6), but it holds the fix's intent.
- Today only 1 test file iterates both twins in one test and about 10 use seeded generation at all.

### K5. Metamorphic and round-trip properties on values

- **Asserts:** a known change to the input has a known effect on the output.
- **Coupled to:** the value's constructor and methods. **Not to:** anything else.
- **Runs:** LuaJIT harness.
- **Example (`player/vinputcmd.lua`, 349 lines, 2 test files):** `New` refuses the whole value
  naming the bad field for each kind of bad field; `With` returns a new value and leaves the old one
  equal to what it was; `AnglesTo` is unchanged when eye and target are translated together; `Steer`
  toward a point directly ahead asks no side move.

### K6. Refuse, then recover, at every seam, on the platform that has the bug

- **Asserts:** after any refused call, the object takes its next call and answers as if the refused
  one never happened.
- **Coupled to:** each native constructor and one call it refuses. **Not to:** how the binding holds
  its borrow.
- **Runs:** native pass on Linux (already: `foundation_native_boundary_test.lua`, the right shape),
  **and on a win64 server**, which is the only place the fault exists.
- **Example (the borrow not released on unwind):** for every native constructor, make an object,
  provoke one refusal it documents (`slots:Free` of a free slot, `calendar:System` of a taken name,
  `configstore:Range` of a stored key), then call it again: it must not answer "in use by a call
  still running". The review counted 173 guards and the fix patched two sites, so this is a sweep,
  not two cases. Run it as a workbench probe (`dev.probe`) on the CrossOver dev server, which is
  win64, three times. The Linux run of the same file is not evidence for this bug and must not be
  reported as such.

### K7. Tests against the real binary that cannot pass without it

- **Asserts:** the offsets, vtable slots and layouts the crate believes match the server binary.
  Oracle: the binary itself.
- **Coupled to:** the engine build. **Not to:** the crate's module layout.
- **Runs:** cargo, on a machine that has `server.dll` and `server.so`.
- **Example (gap R4):** `action_layout_binary`, `actor_layout`, `area_layout`, `elf`, `image` return
  early when `NEXTSOLDIER_SERVER_DLL`/`_SO` are unset (`native/src/memory/image.rs:455`: "those tests
  pass without reading it"). A test that passes without its input cannot fail. Mark them `#[ignore]`
  so a plain `cargo test` says "ignored", and have the run that has the binaries call them with
  `--ignored` and fail when the variable is unset. Record the engine build with each result.
- Beside it, the home that needs no test: the module verifies the layouts it depends on as it binds
  and refuses to bind, by name, where one is wrong (it already gates path following on a
  ladder-length check, 4aea495). A refusal at load is checked on every server start.

### K8. Checks on the live server, by a written plan

- **Asserts:** a claim about the shipped game, with an oracle: nothing left behind after removal;
  the Lua and engine route agree (`aiwar_route_parity` exists); `core.port.Check` holds on the live
  object the fakes imitate.
- **Coupled to:** the game. **Not to:** the tree.
- **Runs:** gmod MCP and the dev workbench (`dev.reload`, `scenario_load`, `dev.capture`/`dev.diff`,
  `dev.probe`), each check three times and once against a state broken on purpose.
- **Example (unplayed modes):** on an MvM map, from a saved scenario: every invader the population
  spawns is counted dead or alive, and when the wave is done none remains (`ents.FindByClass`
  against `population`'s `Remaining`); the round ends once. Server-side only. What a player sees of
  it is section 4.

### K9. Mutation as the audit of tests you did not write

Not a test in the suite: an experiment (`.workbench/experiments/`). For a test whose subject moved,
make one deliberate break in the subject (negate a comparison, return early) and run that one file.
A test that still passes asserts nothing about that code. This is the only honest way to answer
"do the ~200 repointed tests still assert what they did"; reading 200 diffs is not.

## 2. What to stop writing, and what to do with what exists

### Stop writing

| Category | Representative | Why it fails under rapid change |
|---|---|---|
| Source-text matching | `local_before_use_test`, `hook_names_test`, `nbdebug_contract_test`, nextsoldier `tests/lua/architecture_test.lua` | Fails on a formatter change: the architecture test broke on `function Loco:Update (now)`, a space |
| Tree and listing guards | `ws_root_modules_test`, `aiwar_soldier_folder_test`, `ws_mounts_test`, `suites_test` | Every move is a failure whose fix is editing the test |
| Layer and index guards | `foundation_layers_test` (517 lines), `foundation_index_test` | Same; and they hold a list of today's modules |
| Doc holders | `dev_library_index_test`, `fgd_sandcastle_test`'s Lua-reading half | A doc is a description; generate it or let it be wrong |
| "The old name is gone" | `nextsoldier_player_test.lua:273`, `foundation_index_test.lua:251-296` | A change detector with nothing left to detect once the rename lands |
| Tests over an inert fake of the subject | anything relying on `harness.lua:147-163` for `gameplay_system` | The subject is mocked out |
| Tests that pass without their input | the five crate layout tests | Cannot fail |

### The existing structural invariants, one by one

| Test | Constraint's verdict | Real defect it catches | What catches it instead |
|---|---|---|---|
| `tests/suites_test.lua` | Retire | A test no runner runs. Not hypothetical: nextsoldier's `architecture_test.lua` sat at 3 of 5 unseen for exactly this reason | `check_lua.sh` refuses to run when a `*_test.lua` on disk is in no group. The resolver's rule is tested with a listing passed in as data (K1), not against today's tree |
| `tests/foundation_layers_test.lua` | Retire | An upward read (foundation reading games) that breaks an addon standing alone | The harness runs each group with only its own rank and below published. An upward read is then a nil global in that group's behaviour tests. Weaker: it only sees paths a test executes |
| `tests/foundation_index_test.lua` | Retire | A module not published; a loader that scans | An unpublished module is nil at its first read in any behaviour test, loudly. "Never a loop or scan" is a style rule with no behavioural replacement: it becomes review's |
| `tests/dev_library_index_test.lua` | Retire | An agent misled by a stale index | Generate the index from the workbench's code, as `nextsoldier_index.py` already does for CLAUDE.md. A generated file cannot drift |
| `tests/ws_root_modules_test.lua` | Retire | A root file on disk that no line includes, so it silently never loads; a file including itself | Nothing automated. See the cost below |
| `tests/foundation_twin_parity_test.lua` | Split | A name one twin answers and the other does not: works on the server, breaks on clients | Keep the halves that compare twin against twin at run time (keys, metamethods, constructed methods): two implementations, no list of today's contents, both renamed together. Retire "every Twin line has a recipe" and "no gamemode code reads it". K4 then covers behaviour, not just shape. If the PROMPTER reads the run-time comparison as structural too, the uncaught defect is a client-only missing method |
| `tests/fgd_sandcastle_test.lua` | Rewrite | A keyvalue Hammer offers that the entity ignores | Parse the FGD as data (it is an input format) and feed each declared key and input to the loaded entity binding; the binding refuses a key it does not read. Needs the bindings to refuse unknown keys, which I did not verify they do |
| `client_shipping_test`, `nextbot2_client_files_test` | Split | A file a client runs that is never sent (indev's review found one: `attributes.lua`) | Keep the rule (`system.realms.ClientFiles`) tested over a fake tree (`T.MountFakeFiles`). Retire the half over the real tree. The real tree is then checked only by a client booting |
| `addons_nextsoldier_test`, `addons_wartactics_test`, `nextbot2_stands_alone_test`, `ws_sandcastle_stands_alone_test` | Rewrite | An addon that needs a gamemode it claims not to | Run that addon's own behaviour tests in a process where the other trees are absent. The greps go |
| nextsoldier `architecture_test.lua` | Retire the text halves | A native handle missing an interface method; a component reaching another's state | The first: in the native pass, construct the handle and `Check` it against `nextbot2.components.INTERFACES` (run time, no Rust source read). The second has a real finding the test is right about (`sv_intention.lua:53`, `npc_pathfollower/init.lua:202,226,295` reach `state.loco`): report it to the owner as a defect now; the rule itself is review's |

### The cost of the constraint, named once

One class goes uncaught by any automated test: **the silent omission**. A file on disk no line
loads, a client file never sent, a listener on a hook nothing fires (`sv_hits` on
`PreEntityTakeDamage` once took every hit sound and kill credit with it), a test no runner runs.
None raises an error, and a behaviour test only notices if it happens to exercise the missing piece
end to end, which for client files and hooks means a client. Three of these four have a refusal
that can replace the test (the runner, a hook registry that refuses an unknown name at `Add`, a
generated index). Unsent and unloaded root files have none: they are found by a client booting or by
a player. Two of the existing source-text tests (`local_before_use`, `hook_names`) could become a
lint step in `check_lua.sh` (a per-file, language-level check that does not care where files live);
whether a linter counts as a structural test is the PROMPTER's call, and I have not assumed it does
not.

### Keep, rewrite, retire by category

- **Keep:** model scenarios (`rounds_game_test`, `games_gameplay_*`, `wartactics_*`), foundation's
  structures in both passes (`list_*`, `cache_*`, `math_*`, `tree_*`, `graph_*`),
  `foundation_native_boundary_test`, the navgenplus planners, `vfs_test`, the population and popfile
  tests.
- **Rewrite:** the five weakened tests (section 3); the standing-alone tests; the FGD test; contract
  tests written as greps of both ends (`nbdebug_contract_test`: fire the event through the fake wire
  and assert the view's listener receives the fields, instead of reading both files).
- **Retire, each in its own commit saying what it caught and where the worry went:** the tables
  above. Not before its replacement exists where one is named.
- **Path knowledge:** as tests are touched, move `T.ROOT .. "..."` out of them and into a harness
  loader named for the thing loaded. Do not do this as one sweep: that is another 200-file repoint.

Coverage as a target (the 80% in the global ECC rule) contradicts all of this and should not drive
what is written. The type witness's figure (352 of 1136 contracted functions called in the
nextsoldier group) is useful as a map of what no test executes, never as a number to raise.

## 3. Each gap, and its test

| Gap | Kind | Note |
|---|---|---|
| `gameplay_system.Hook` untested | K2 | Six assertions above; three known defects as failing tests first. Needs the core loadable alone |
| `round_manager` `TimeLeft`, `AddTime`, `SetTimeLeft`, `Announce` | K1 through the real round | `Announce` is one forwarded call: wiring, no test. Its worry (the audience hears the line) is a client's, section 4 |
| Five tests "weaker than they were" | Per test: restore or remove | `features_hostage_hotfixes_test` carries a map list written into it: a restated fact; keep the rule (a hotfix finds its two areas by position on a regenerated mesh, tested with `off` displaced meshes) and drop the list. `features_npc_route_ladders_test` kept one case of three: write the two back as K1 or say which rule left the code. `nbdebug_contract_test`: rewrite as a wire round trip or retire as a source-text test. `features_hostage_models_test`, `features_nbdebug_war_slot_test`: not read; hold each to the four questions |
| ~200 repointed tests | K9 | Start with tests whose subject file was renamed or rewritten in the same commit that touched the test |
| No client has run the code; five modes unplayed | K8 for the server side; a human for the rest | Section 4 |
| nextsoldier `architecture_test.lua` | Retire the text halves; K-run-time port check | Report the `state.loco` reaches as a code defect |
| Thin: `sv_travel.lua`, squad overlays, `player_nextsoldier/*` | K3 | `sv_overlay.lua`: test what it sends as data over the fake wire. `cl_overlay.lua` draws: a client's |
| Thin: `vinputcmd.lua` | K5 | A pure value; the cheapest gap here |
| Borrow not released on unwind (Windows) | K6 on a win64 server, K4 for the calendar | The Linux pass cannot fail for it |
| Layout tests pass without a binary | K7 | And a bind-time refusal |

nextsoldier's test pause (its `CLAUDE.md`, the PROMPTER, 2026-12-18) still stands until the PROMPTER
says the policy is settled. This document is an input to that decision, not the decision.

## 4. What no automated test can cover under this constraint

Plainly:

- **Anything a client does.** No `cl_` file has drawn a frame since the move. The HUD, the menus,
  effects, client errors, whether every file a client runs was sent: a bot runs no client Lua, and
  `cl` chunks never answer. This needs the operator's client (`dt gmod/client`) or a person. In a
  cloud session it is blocked outright. Never inferred from what the server sent.
- **Whether MvM, bomb defusal, hostages, the bosses and spells play right.** K8 can check server
  conservation laws for each. Whether a wave is beatable, a bomb plantable by a human, a boss's
  attack readable, a spell castable from the HUD: a playtest with a written checklist per mode.
- **Silent omissions in the real tree** (section 2's cost).
- **The Windows unwind fault** until the sweep runs on a win64 server. No Linux run counts.
- **Layouts against the real binary** on a machine without one (a 7 GB download per platform).
- **The native engine running behaviours.** The statechart tooling observes the Lua twin. A bot
  player actually walking by the engine's `PathFollower`, ladders, postures, module unload on a
  populated server: live only.
- **Timing, prediction, lag, load.** One process and one clock model none of it.
- **"Never a loop or folder scan", naming, layering as style.** With their tests retired these are
  review's, and review will sometimes miss them.

Operator's checklist before the merge (one client, about fifteen minutes):

1. Join Wetsands on a control-point map. `lua_errors` on the server and the client console: no new
   error in the first minute. Round timer visible and counting; capture a point: HUD updates, a hit
   plays its sound and damage number.
2. Change to Sandcastle alone (no Wetsands). Spawn, open the spawn menu and the C menu: no error a
   frame (the review read one in `Hud:Add`).
3. KOTH map: both team clocks shown, the owning team's counts down.
4. One MvM map, one `de_` map, one `cs_` map: reach the first wave, plant, and a hostage follow.
   Note anything that cannot be done, not whether it feels good.
5. A Halloween map with Merasmus: he appears, no client `Think` error.

## 5. Priority

Before the merge:

1. **`gameplay_system.Hook` (K2).** Highest blast radius: every gameplay part hears the game through
   it, and three defects were already found by eye. Needs sandcastle's owner to make the core
   loadable alone, or the harness's inert fake replaced by the real file with inert parts.
2. **The operator's client checklist** (section 4). Not a test; the only evidence the client realm
   loads at all.
3. **The five weakened tests:** restored, or removed with the four answers written in the commit.
   A loosened test left in place is worse than none.
4. **`architecture_test.lua`:** retire the text halves, hand the `state.loco` finding to the owner.
   Cheap, and it removes a red test nothing runs.
5. **Round clock scenarios (K1)** through the real round.

Right after:

6. **The refusal sweep on the win64 dev server (K6)**, three runs, recorded with the native build
   and `rcon version`.
7. **Layout tests made unable to pass vacuously (K7).**
8. **Mutation audit of the repointed tests (K9)**, renamed subjects first.
9. **Vendor the statechart tooling**, then K3 for `sv_travel`, the squad and `player_nextsoldier`
   once the PROMPTER lifts the pause; K5 for `vinputcmd`.
10. **The runner's refusal of an unowned test, and group isolation in the harness**; only then retire
    `suites_test`, `foundation_layers_test` and the standing-alone greps, one commit each.
11. **Differential generators (K4)** for the foundation structures with the most native state:
    calendar, cache, slots, chain.
12. **A written plan per unplayed mode (K8)** with its operator checklist.

## Not verified

- No test was run for this document; pass counts quoted are the reviews'.
- I read about twenty of 527 test files. "87 files open files or pipes" is a grep; some of those read
  fixtures, not source, and I did not classify each.
- Whether entity bindings refuse unknown keyvalues (the FGD rewrite depends on it).
- Whether the CrossOver dev server is reachable from the session that will run K6.
- `features_hostage_models_test` and `features_nbdebug_war_slot_test` were not read.
