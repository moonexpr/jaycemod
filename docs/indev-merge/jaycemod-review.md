# jaycemod: is `indev` fit to merge into `main`?

Reviewed 2026-12-24. `origin/indev` fd8acfd over `origin/main` 9ddb489: 228 commits, 486 files,
+28,863/−8,700; main is 0 ahead, so the merge fast-forwards. Remote heads checked with
`git ls-remote` and equal to the local refs.

Checks ran on a tree assembled outside the repo from `git archive` of fd8acfd with all eight
submodules exported at their pins (`/tmp/claude-0/s/013360677536/scratchpad/jm-composite`).
Nothing in the repo was changed except the discourse records and this file.

## Verdict: merge with named conditions

The branch is mechanically sound: it fast-forwards, every pin resolves, the suites invariant
holds, both native modules build, and the three groups I ran pass in both passes. What it lacks is
evidence that it works: no recorded whole-suite run, no client has ever loaded it, and its most
delicate new mechanism has no test. Those are the author's to accept or close, so they are
conditions, not a refusal.

1. **The four submodules reach these exact commits on their `main` first, by fast-forward or merge
   commit**: foundation f6d204e, nextsoldier b8b022b, sandcastle 6513b7e, wartactics c475c1a. A
   squash or rebase there leaves jaycemod `main` naming commits only an `indev` branch holds.
2. **The whole suite is run on fd8acfd by the operator and its totals recorded** (question
   `indev-jaycemod-suite`). An agent is refused `check_lua.sh all`.
3. **The author decides whether an unplayed client realm may reach main** (question
   `indev-jaycemod-unplayed`). My recommendation: boot one client on Wetsands and on Sandcastle
   alone and read `lua_errors` first.
4. **The author decides the test gaps** (question `indev-jaycemod-tests`). My recommendation: a
   test on the real `gameplay_system.Hook` before the merge; the rest waived into follow-ups.

If conditions 2 to 4 are waived by the author in so many words, the merge can go once 1 holds.

## 1. What the branch changes

- **Wetsands' feature model retired; its gameplay moved up into Sandcastle.** The feature loader,
  every `Controller`, the part runners (`WS.IncludeParts`) and the load messages are gone. Rounds,
  capture, flag, payload, KOTH, arena, MvM, defuse, hostage, tag, the wheel, holiday, graveyard,
  conditions, attributes, hazards, the TF2 HUD, the editors and the builder are Sandcastle's. In
  their place is one global, `gameplay_system` (`gameplay/init.lua` in each gamemode), whose parts
  hear gamemode hooks by patching the gamemode's functions. Almost all of that code is in the
  sandcastle submodule; jaycemod's side is the tests, harness, workbench and docs that follow it.
- **The war's soldier restructured.** `war_director` became `battle_brawlers`; the war's behaviours
  moved into `entities/soldier`; `ws_bot_soldier` became `player_beachbot` on NextSoldier's new
  `nextsoldier_bot` class; a body's port, kit and debug subject are its class's.
- **Bot players follow by the engine's PathFollower; the Lua follower is deleted.** `nav_route`,
  `path_delegate` and base_nextbot2's steering model went with their tests; hull clearance is
  measured in the binary (`navgenplus.clearance` lost 153 lines).
- **NextBot2's API renamed throughout** (B13 to B19, R-01 to R-03): `nextbot2.senses` to
  `nextbot2.vision`, `nextbot2.bots` to iterators, actors to components, `nav_notes` as a global
  library, `nextbot2.contract`, the kept move, VInputs. About a hundred commits here are tests
  following those renames.
- **foundation:** `wetsands.navsearch` is `graph.meshsearch`; the Source SDK constants are
  NextSoldier's; a calendar fix.
- **NavGen+ (this repo's own code):** ladders reconnected as a loaded mesh is repaired, a reconnect
  bug fixed in the last review.
- **Tooling:** a type witness in the harness (`tests/witness.lua`), `nextsoldier_index.py`
  generating CLAUDE.md's NextSoldier index, `merge_indev.sh`, three migration tools,
  `gmod.toml` in the plugin's current form, the Linux builder on arm64.
- **Rules file:** CLAUDE.md gains "Merge straight into `indev`; open no pull request" (the
  operator, 2026-12-18), and its indexes are rewritten for all of the above.
- **Docs:** 36 new files, among them the retirement plan, a 30-file features census,
  `indev-review.md`, `sandcastle-subsystems.md`, `universes-plan.md`.

## 2. Merge-blocking risks

**R1. No client has run this code.** `docs/indev-review.md` on indev, 2026-12-22: "Still not
checked by anyone: a client. Every finding above on the client realm came from reading; none of
the `cl_` files has drawn a frame since the move. Sandcastle alone has not been booted. Mann vs.
Machine, bomb defusal, hostages, the bosses and spells have not been played." That same review
found four client faults by reading alone (an unsent `attributes.lua`, an error a frame in
Sandcastle's `Hud:Add`, KOTH's clock, Merasmus' client `Think`). Nothing after it changed code
(bc6914b..fd8acfd is docs and question records). Question `indev-jaycemod-unplayed`.

**R2. The whole suite has no recorded run.** The only result is bc6914b's commit message:
12,657 passed, 10 failed (`server_luadev_test` without the gmod plugin). The pins did not move
between bc6914b and fd8acfd, so that result would still describe the head if it is true. I ran
three of eleven groups with both native modules built at the pins: tooling 284, navgenplus 162,
vfs 33, each 0 failed in the Lua and the native pass. The other eight groups (foundation, games,
nextsoldier, war, rounds, features, ws, addons) are NOT VERIFIED. Question `indev-jaycemod-suite`.

**R3. The gameplay unit's hook patching has no test.** `gameplay_system.Hook` in
`addons/sandcastle/gamemodes/sandcastle/gamemode/gameplay/init.lua:104` patches the gamemode's
functions per owner, unwraps nested patches (`Resolve`, line 74) and patches again at the first
tick (`Settle`). Indev's own review says "Look at this hardest". No test loads `gameplay/init.lua`
and none names `gameplay_system.Hook`; `tests/harness.lua:147-163` stands a fake in for the unit.
The review already found three defects in it by reading (a callback run twice, `CartRules` never
reached, one erroring `Tick` stopping the rest). Question `indev-jaycemod-tests`.

**R4. Tests were weakened to pass, by the branch's own account.** `docs/indev-review.md`: "Weaker
than they were, and worth a second look: `features_hostage_hotfixes_test` (no reason strings, its
map list written into the test), `features_hostage_models_test`,
`features_npc_route_ladders_test` (one case of three...), `nbdebug_contract_test`,
`features_nbdebug_war_slot_test` (rewritten)." A loosened test is a defect until the author
waives it. Same question.

**R5. `round_manager` lost its tests.** 886dd63 deleted `round_manager_test.lua` (462 lines),
`rounds_sc_roundrules_test.lua` and `ws_round_manager_test.lua` and added none. The module lives
on, rewritten (511 to 200 lines in sandcastle); no test calls its new `TimeLeft`, `AddTime`,
`SetTimeLeft` or `Announce`. The round itself is covered elsewhere (`rounds_game_test`, 98
cases). Same question.

Lesser, not blocking:

- Five tests indev changed are not in `lua_format.py`'s layout (`aiwar_koth_test`,
  `dev_reload_library_test`, `hook_names_test`, `nextbot2_nav_notes_test`,
  `nextsoldier_cscanner_test`); 21 test files in all fail `--check`.
- b304289 was committed as `Claude <noreply@anthropic.com>` (author is John Chandara). CLAUDE.md
  forbids Claude attribution in git metadata; fixing it rewrites indev's history, which CLAUDE.md
  also forbids force-pushing. 155 of the 228 commits carry no signature. No commit message has an
  attribution trailer.
- `.workbench/bin/merge_indev.sh` hardcodes `/home/user/sandcastle` and a symlinked
  `addons/sandcastle`; it works on one machine.
- `.workbench/bin/sand_migrate.py:48` still matches `WS.IncludeParts`, which no longer exists
  (the indev review names it too).
- No secrets in the added lines; all 317 added or modified Lua files compile; the addons this repo
  owns (navgenplus, sandcastle_dev, vfs) and `.workbench/server_lua` pass the format check;
  `dt devtools/index --check` passes.

## 3. Cross-repo ordering

| Submodule | indev pin | Equals | Its main to indev |
|---|---|---|---|
| foundation | f6d204e | remote indev head | fast-forward, 2 commits |
| nextsoldier | b8b022b | remote indev head | fast-forward, 323 commits |
| sandcastle | 6513b7e | remote indev head | fast-forward, 106 commits |
| wartactics | c475c1a | remote indev head | fast-forward, 2 commits |
| cstrike_weapons | 5c81684 | remote main head (moved from 44789c4) | no indev |
| model_viewer | 1f4cba9 | remote main head, unchanged | no indev |
| teamtint | d26f815 | remote main head, unchanged | no indev |
| ulx_luadev | e2260d5 | remote main head, unchanged | no indev |

- **Order:** foundation, then nextsoldier and wartactics (nextsoldier's crate builds on
  foundation's by path), then sandcastle, then jaycemod. jaycemod's tests read all four at their
  indev content: merged alone, jaycemod `main` still resolves (the pins exist on the indev
  branches) but names commits no `main` has.
- **`.workbench/gmod.toml`:** the gmod plugin at claude-config2 3fc8878 loads indev's file and
  refuses main's ("[downloads] is now part of [workshop]"). The merge repairs main for the current
  plugin; a machine on an older plugin must update it first.
- **Lower-layer interfaces:** `wetsands.navsearch` to `graph.meshsearch` and the `nextbot2.*`
  renames are followed by renamed tests here (`graph_meshsearch_test`, `nextbot2_vision_test`,
  `nextbot2_nav_notes_test`). Both native workspaces build at the pins on this machine (linux64).
  win64 NOT VERIFIED.
- `check_lua.sh` now calls `addons/nextsoldier/.workbench/bin/reference_tool.py --witness`, so the
  suite cannot run against a nextsoldier older than the pin.

## 4. Deletions

Sixteen deleted, six renamed. None is an accident; each went in a commit naming the subject
removed.

| Deleted | Commit | Why |
|---|---|---|
| `nextbot2_locomotion_nav_route_test`, `nextsoldier_player_steer_test` | 8025314 | the Lua follower deleted |
| `nextsoldier_corners_test`, `_steer_test`, `_step_off_test` | 7e43072 | steering no bot reads |
| `fixtures/cp_5gorge_bridge.lua` | c7af450 | clearance measured in the binary |
| `features_nodegraph_test` | b8fce58 | nodegraph feature deleted |
| `games_system_features_test` | 4144425 | feature loader retired |
| `aiwar_drive_orders_test` | 38a2c81 | DispatchVInputs rename |
| `capture_`, `rounds_`, `npc_controller_load_test`, `features_npc_search_step_test` | bc6914b | controllers retired |
| `round_manager_test`, `rounds_sc_roundrules_test`, `ws_round_manager_test` | 886dd63 | old round deleted; **coverage lost, see R5** |

Renames: `wetsands_navsearch_test` to `graph_meshsearch_test`, `feature_parts_test` to
`library_parts_test`, `nextsoldier_senses_sight_test` to `nextbot2_vision_test`,
`nextbot2_world_annotations_test` to `nextbot2_nav_notes_test`,
`nextsoldier_player_usercmd_test` to `_vinputcmd_test`,
`features_aiwar_nextsoldier_behaviors_test` to `aiwar_soldier_behaviors_test`.

## 5. The suites invariant, and untested code

`tests/suites_test.lua` passes 7 of 7 on the assembled tree: 514 tests each in exactly one group,
no unclaimed `.lua` or `.rs`, every claimed path names something. Main has 500 tests.

Changed code with no test:

- `gameplay_system.Hook`, `Run`, `Tick` and the patching behind them (R3).
- `round_manager.TimeLeft`, `AddTime`, `SetTimeLeft`, `Announce` (R5).
- Every `cl_` glue file is tested, if at all, over fakes only (R1).
- `.workbench/bin/merge_indev.sh`, `sand_migrate.py`, `sand_move_library.py`, `unmodule.py`: no
  test file beside them. NOT VERIFIED whether a `test_*.py` elsewhere covers them.
- Not audited test by test: whether each of the roughly 200 tests the last review repointed still
  asserts what it did. Only the five the branch itself names are known weaker.

## 6. Open PRs

All four already conflict with main today (GitHub: `dirty`; #16 `unknown`). None is contained in
indev. #18's and #16's bases are outside this shallow clone, so they were compared by path only.

| PR | After the merge | Why |
|---|---|---|
| #46 MvM three defects | **Not obsolete; must be re-cut** | Its sandcastle pin e98c791 (4 commits: `tank_boss`, `game_mvm` +600) is on no branch but the PR's. Indev moved MvM into `gameplay/mvm.lua`, deleted `round_manager_test.lua` which the PR edits, and changed `game_mvm_test`, `tf_populator_test`, `sandcastle_libraries_test`, `suites.lua`. The MvM defects it fixes are still open on indev, which says MvM "has not been played". |
| #37 navgenplus silhouette | **Not obsolete; rebase with real conflicts** | None of its three new modules is on indev. Indev changed `clearance.lua` (−153), `mesh.lua`, `mesh/ladders.lua`, `mesh/links.lua`, `sh_init.lua` under it, deleted two tests it edits, and its three submodule pins are all behind. 25 of its 66 paths changed. |
| #18 TF2 hands | **Stale; port or close** | `addons/tf_weapons` is untouched by indev, but 16 of its 32 files sit in `.devtools/bin/`, a folder neither main nor indev has, and it edits `tests/suites.lua`. |
| #16 suites at the two roots | **Obsolete; close** | It edits `.devtools/bin/suites.lua` and two `addons/sandcastle/...` files as plain files; the first is gone and sandcastle is a submodule. Three more of its tests no longer exist. Its purpose is what main already does. |

## 7. Docs that later work supersedes

A heuristic from each doc's status line and a count of retired names; no doc was read line by
line. Full list with reasons: evidence 1 of `indev-jaycemod-docs`.

- **Say so themselves:** `game-events-v2.md`, `-plan.md`, `-research.md`, `-handoff.md`
  (superseded by `net2.md`, 2026-11-10); `nextsoldier-behaviours-plan.md` (superseded by
  `aiwar-soldier-entities-plan.md` §0).
- **Finished or overtaken by this branch:** `multi-file-controllers-plan.md`;
  `research/features-census/` (30 files); `aiwar-routes-plan.md`; `nextlegs-war-bots-plan.md`;
  `aiwar-soldier-entities-plan.md`; `aiwar-components-plan.md`; `nb2-debug-retire-handoff.md` and
  `-ws-nb-plan.md`; `foundation-game-split-plan.md`; `ns-split.md`;
  `sandcastle-rounds-handoff.md`; `wartactics-engine-plan.md`; `pass2-contract.md`,
  `pass3-halloween.md`, `pass4-koth-cp.md`.
- **Live but carrying retired names (fix, do not archive):** `entity-ownership-plan.md`,
  `spawn-menu-design.md`, `sandcastle-subsystems.md`, `beachbot-components-plan.md`,
  `vfs-plan.md`, `foundation-core-survey.md`.

## Discourse records

In `/home/user/jaycemod/.workbench/questions/`, all prefixed `2026-12-24-indev-jaycemod-`. They
are **not committed**: this review may not commit.

| Id | State | Question |
|---|---|---|
| `is-origin-indev-fd8acfd` | parked | The review thread: is indev fit to merge? Depends on the three below. |
| `unplayed-may-indev-reach` | waiting on author | May indev reach main with no client run, Sandcastle alone unbooted, five modes unplayed? |
| `suite-does-the-whole` | waiting on author | Does `check_lua.sh all` pass on fd8acfd? Operator must run it. |
| `tests-must-the-tests` | waiting on author | Fix or waive: five weakened tests, untested `gameplay_system.Hook`, `round_manager`'s lost tests. |
| `prs-what-becomes-of` | waiting on author | Close or re-cut each of #46, #37, #18, #16. |
| `docs-which-docs-does` | parked | Which superseded docs to archive, and where. Does not gate the merge. |
| `pins-are-all-eight` | answered | All eight pins reachable and equal to remote heads; order and no-squash constraint. |
| `suites-does-tests-suites` | answered | `suites_test` 7 of 7 on the assembled tree. |
| `deletions-are-any-of` | answered | No accidental deletion; one coverage loss. |
| `gmodtoml-does-the-gmod` | answered | The current plugin reads indev's `gmod.toml` and refuses main's. |

## Not verified

- Eight of eleven test groups on fd8acfd: foundation, games, nextsoldier, war, rounds, features,
  ws, addons. The 12,657/10 figure is a commit message, not a run I saw.
- Anything on a live server or a client; the dev server was not touched.
- win64 builds of the native modules. linux64 built here.
- Three-way merge results for the four PRs (their head commits are not in this clone; #18's and
  #16's bases neither). Conflicts are inferred from overlapping paths.
- Whether each repointed test still asserts what it did, beyond the five the branch names.
- Whether the docs listed as overtaken are complete in every step (`nb2-debug-retire-*`
  especially).
- The content of the submodules' own diffs: other reviewers' scope.
- Whether `server_luadev_test`'s ten failures reproduce: it passed here inside the tooling group,
  with the gmod plugin present on this machine.
