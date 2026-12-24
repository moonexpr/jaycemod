# nextsoldier: indev -> main merge review

Reviewed 2026-12-24. `origin/indev` b8b022b against `origin/main` d3eaf74: 323 commits, 364 files,
+59150/-7667, main 0 ahead (fast-forward). Review record:
`.workbench/questions/2026-12-24-indev-nextsoldier-does-nextsoldier-indev-b8b022b/` (parked, escalated,
not passed). Rubric: `.workbench/artifacts/indev-merge/nextsoldier-rubric.md`.

## Verdict: MERGE WITH CONDITIONS

Nothing found that breaks the build or the tests that a runner runs. One existing test regressed, two
decisions are the PROMPTER's and cannot be undone cheaply after the merge, and nothing here ran the game.

Conditions:

1. **Foundation indev merges with it, foundation first.** nextsoldier indev does not build against
   foundation main, and nextsoldier main does not build against foundation indev. jaycemod's pin after.
2. **`tests/lua/architecture_test.lua` is fixed or retired** (or the PROMPTER waives it): 5 of 5 on main,
   3 of 5 on indev.
3. **The PROMPTER decides whether eight Claude-attributed commits reach main.** After the merge, removing
   them means rewriting main.
4. **PR #14 is closed as superseded**; it is in indev already and conflicts with it.

Not conditions, but known when merging: no live server run of b8b022b (win64 checks are owed by the
branch's own plan), and test creation was paused for the last 167 commits.

## 1. What the branch changes

Seven themes, from the history (13 to 18 December, 285 of the 323 commits on the last two days):

- **Bot players walk by the engine, not Lua.** The engine's `PathFollower` drives a bot player
  (`engine.DispatchVInputs`, was `Drive`), a native `PlayerLocomotion`, ladders, postures and hull measures
  in the binary. The Lua follower is deleted (`nav_route.lua`, `path_delegate.lua`, the steering rules in
  `sv_model.lua`): a bot player without the binary is refused (96b9ed9, 0c2a191).
- **linux64 follows paths**: `Path:Update`'s slot and a path's layout read from `server.so` (892bddb), a
  ladder-length check gating it (4aea495).
- **Path work in the binary**: hull clearance measured and kept natively (22a58ad), spatial queries without
  a path (`nextbot2.world.travel`, b4813ba), path fit to the body, path timers, the props' parts gating every
  move (ce65abc and three more: PR #14's work, rebased).
- **A third C interface, `NextBot2Components001`**: a component written in Rust installed as a bot player's
  locomotion, body or vision (dc11da3). `ShouldAttack` and `ShouldPickUp` join the query vtable (7b5f9dd).
  `TacticalMonitor` gets health and ammo upkeep (de617e9).
- **API renames across the Lua surface**: `nextbot2.senses` -> `nextbot2.vision`, `player.actors` ->
  components on `nextbot2.player`, `usercmd` -> `VInputCmd`, `world.annotations` -> the global `nav_notes`,
  `nextbot_walker` -> `player_walker`, `ws_bot_soldier`'s base lifted here as `player_nextsoldier`, ENT method
  prefixes (`PerformVault`, `GetStress`, `SpeakConcept`, `OnSoundHeard`), `nextbot2.contract`, `nextbot2.npc`.
- **Foundation follow-through**: `foundation::wetsands` -> `foundation::meshsearch`, `graph.meshsearch` in
  Lua, and the Source SDK headers vendored here (`native/nextsoldier/vendor/source-sdk-2013`, dc610fb).
- **An API reference site**: `docs/reference/` (51 pages), `mkdocs.yml`, the `reference_*.py` tools
  with their tests, a Pages workflow, two example addons (`examples/`), LuaLS contracts on the source. MSRV
  set to 1.82, `toml` 0.9 -> 0.8 to build on it. CLAUDE.md gains four sections dated 2026-12-18.

## 2. Merge-blocking risks

| # | Finding | Evidence | Blocking? |
|---|---|---|---|
| R1 | `tests/lua/architecture_test.lua` regressed: 5/5 on main, 3/5 on indev, first failing at 6e6d66e. No runner runs it (not in jaycemod's `suites.lua`, not in `static.yml`), so nothing noticed. One failure is the test's pattern not matching `function Loco:Update (now)` (`sv_locomotion.lua:175`, the space `lua_format.py` writes); the other is real: `base_nextsoldier/sv_intention.lua:53`, `npc_pathfollower/init.lua:202,226,295` reach `state.loco`. | review evidence 9; question `...tests-lua-architecture-test` | Yes, until fixed, retired or waived |
| R2 | Hard coupling to foundation indev: `native/nextsoldier/src/engine/path_walker_bind.rs:14` and `nb_locomotion/path_walker.rs:9` use `foundation::meshsearch`; the registry key is `FoundationMeshPricers001` (was `FoundationNavPricers001`). A `gmsv_foundation` built from main beside a `gmsv_nextsoldier` built from indev would not find each other's pricers. | question `...does-nextsoldier-indev-build` (answered) | Ordering, not a defect |
| R3 | Eight commits authored `Claude <noreply@anthropic.com>` with `Co-Authored-By` and `Claude-Session` trailers: 7d792c2, bb4f1ed, d837a41, f577fb3, 24a72d3, 5d1d282, d496d9b, 5a42fed. Global CLAUDE.md:28 forbids it. Main already has one (20ca584). 271 of 323 commits are unsigned (main: 56 of 111). | question `...eight-indev-commits-carry` | PROMPTER's decision |
| R4 | No live run. The crates' binary-layout tests (`action_layout_binary`, `actor_layout`, `area_layout`, `elf`, `image`) pass here without reading a server binary: `NEXTSOLDIER_SERVER_DLL`/`_SO` were unset. The branch's own plan (`docs/api-authoring-plan.md:448`) still owes: `ShouldAttack`/`ShouldPickUp` seen on win64, the parts gate end to end, an 8v8 match on `player_nextsoldier`. `docs/example-live-checks.md`: neither example addon has run in GMod. | question `...does-indev-head-b8b022b` (parked) | Not verified |

Checked and found sound:

- **`unsafe`**: 646 sites on main, 815 on indev. Uncommented `unsafe` blocks in library code: 4 on main, the
  same 4 on indev (`native/src/engine/nextbot_bind.rs:176,183,198,259`). The branch adds none. 481 `unsafe fn`
  have no `# Safety` section within 12 lines (424 on main): the Lua C functions; the rule quoted in
  nextsoldier's CLAUDE.md names blocks, so this is a description of the code, not a defect. The audit is a
  heuristic (`.workbench/experiments/indev-nextsoldier-unsafe-audit/audit.py`).
- **Hooks and patches**: no new patch kind. `Swap` (an object's vtable pointer) and `Patch` (a word of a
  shared vtable, linux64 only) both exist on main. `gmod13_close` (`native/src/engine/binding.rs:3087`) runs
  `unbind`, which restores every swap, closes `override_bind` and `path_compute_bind` (the shared
  `IPathCost::operator()` patch, `path_compute_bind.rs:277`), then takes `NextBot2Components001` and the
  pricers out of the registry. Read, not exercised.
- **Interfaces**: `NextBot2Interface001` and `NextBot2PathPricers001` are unchanged in shape; the diff to
  `native/api/src/engine/interface.rs` is one comment, `nb_locomotion/path_pricer.rs` is untouched.
  `NextBot2Components001` is new, versioned, `#[repr(C)]`. `Vec3` gains `#[repr(transparent)]`.
- **`unwrap`/`expect` in library code**: 2 on main, 2 on indev.
- **Build**: `cargo check --workspace --all-targets --locked` passes on the linux64 host and
  `x86_64-pc-windows-msvc` (and i686) against foundation f6d204e, rustc 1.97. `cargo test --workspace`: 801
  passed, 0 failed. `cargo clippy --workspace -- -D warnings` (as CLAUDE.md states it) passes on both.
  With `--all-targets` clippy 1.97 fails one test line, `native/src/nb_vision/nextbot_vision.rs:1850`
  (`assertions_on_constants`), which is on main too (line 1829). `cargo fmt --all --check` reports diffs
  only in foundation's files, none in nextsoldier's.
- **Secrets, binaries**: none added.

## 3. Cross-repo ordering

1. foundation indev (f6d204e): renames `wetsands` to `meshsearch`, drops the SDK headers.
2. nextsoldier indev (b8b022b), in the same sitting. Between the two, nextsoldier main is broken against
   foundation main only for whoever builds from mixed checkouts.
3. sandcastle (6513b7e) and wartactics (c475c1a): their live code names none of the modules nextsoldier
   deletes (checked by grep: `nav_route`, `path_delegate`, `player.actors`, `nextbot_walker`,
   `nextbot2.senses`, `engine.Drive`); sandcastle's class is `player_beachbot` on `player_nextsoldier`.
4. jaycemod (fd8acfd) last: it pins all four at their indev heads, and its tests assert the old names are
   gone (`tests/nextsoldier_player_test.lua:273`, `tests/foundation_index_test.lua:262`).

For the jaycemod reviewer: `.workbench/experiments/bot-player-pathfollower/*.lua` in jaycemod indev still
calls `nextbot_walker`, `path_delegate` and `nav_route`, which no longer exist. Dead experiment code.

The Cargo path dependency (`../../foundation/native`) resolves only with the two repos as siblings, as on
main.

## 4. Deletions: moved or lost

All ten deleted files are accounted for. None is accidental.

| Deleted | Where it went | Commit |
|---|---|---|
| `lua/nextbot2/locomotion/nav_route.lua`, `path_delegate.lua`, `tests/lua/path_delegate_test.lua` | Gone on purpose: the engine's follower walks bot players | 96b9ed9 |
| `lua/nextbot2/player/actors.lua` | `lua/nextbot2/player/components.lua` | bc24b98 |
| `lua/nextbot2/player/usercmd.lua` | `lua/nextbot2/player/vinputcmd.lua` | 5d1d282 |
| `lua/nextbot2/senses.lua`, `senses/sight.lua` | `lua/nextbot2/vision.lua` | 868cc81 |
| `lua/nextbot2/world/annotations.lua` | `lua/includes/modules/nav_notes.lua` | 35da845 |
| `lua/nextbots/nextbot_walker/init.lua` | `lua/nextbots/player_walker/init.lua` | f42b803 |
| `native/src/nb_player/drive_bind.rs` | `native/src/nb_player/vinputs_bind.rs` | c3603ee |

Also removed inside `sv_model.lua`: `RoundCorners`, `StepOff`, `StandPoints`, `DropBelow`, `Steering`. On
main only `player/actors.lua:64,77` called them, so they went with the Lua follower (0c2a191). The 5134
lines foundation indev deletes are the SDK headers, now at `native/nextsoldier/vendor/source-sdk-2013`.

A cost worth naming: a server without `gmsv_nextbot2` now has no bot players at all, where main walked
them in Lua.

## 5. Test coverage

- jaycemod indev's `nextsoldier` group, run in a tree composed of the five indev heads:
  **2372 passed, 0 failed**, both passes (Lua, then native twins). The type witness saw 352 of 1136
  contracted functions called.
- Crate tests: 597 `#[test]` on main, 828 on indev; 801 ran and passed here.
- jaycemod's tests for this addon: 59 files changed, +5528/-1097, 20 added. Five deleted
  (`nextbot2_locomotion_nav_route`, `nextsoldier_corners`, `_player_steer`, `_steer`, `_step_off`), each
  with the code it tested. No test was weakened to pass that I found.
- nextsoldier's own: `tests/lua/components_test.lua` 45/45; `architecture_test.lua` 3/5 (R1). The reference
  tools' tests pass except `test_reference_site.py`, which needs `mkdocs` (not installed here; CI on
  b8b022b is green).
- **Thin spots.** Test creation was paused on 2026-12-18 (`CLAUDE.md:45`) and 167 commits followed. Fewest
  test files naming them: `base_nextbot2/behavior/sv_travel.lua` (1), `player/vinputcmd.lua` (2; 349 lines,
  written after the pause), `squad/sv_overlay.lua` (2), `cl_overlay.lua` (3), `player_walker` (5),
  `player_nextsoldier/*` (6 to 10). CI builds no native code and runs no Lua tests: only the docs.

## 6. Open PRs

- **#14, NextBot2: the props' parts gate every move.** Superseded. Its four commits are in indev as
  ce65abc, e49a2bf, 0a4d890, e1f2e0f (plan item A-01, "rebase PR #14 onto indev"), with `annotations`
  renamed `nav_notes`. Against indev it conflicts in five files and modifies a deleted one
  (`lua/nextbot2/world/annotations.lua`). Close it once indev is main.
- **#22, linux64-addon-live.** Three new files under `.workbench/experiments/`, no product code. It merges
  clean into indev. Its script reads `engine.Panics`, which indev renamed `DrainPanicPool` (guarded, so it
  prints nothing rather than failing), and its one recorded run predates these 323 commits. Not obsolete,
  not current: rebase and rerun, or close.

## 7. Docs to archive

Superseded by the reference site or finished (the PROMPTER decides, question `...which-design-notes-are`):

| Doc | Why |
|---|---|
| `docs/ARCHITECTURE.md` (1347 lines) | Heads itself "Design history"; the reference site describes the code now |
| `docs/nextbot2-split-plan.md` | Phases 0 to 4 done; the split is the tree |
| `docs/nav-annotations-plan.md` | Phases 1 to 3 built; annotations are `nav_notes` |
| `docs/lua-audit.md` | An audit "as of 8f0ee6a"; the Lua it weighed is deleted or moved |
| `docs/gmod-player-bot.md` | Its conclusion (the walk runs in Lua) is no longer true |
| `docs/layout-and-debugger-plan.md` | Status dated 2026-11-26 |
| `.workbench/artifacts/api-plan/*.md` | Inputs to the API plan; `engine-names.md` and `unbuilt-api.md` name APIs since renamed |

Keep: `docs/api-authoring-plan.md` (carries the owed live checks), `PERFORMANCE.md`, `batteries.md`,
`example-live-checks.md`.

Two things to settle with it. Reference pages link 2 to 6 of these notes by `blob/indev/docs/...` URL
(CLAUDE.md asks for that form), so moving a note moves links, and the links name `indev` even from main.
And `static.yml` deploys Pages on a push to either `main` or `indev`: after the merge the site is whichever
branch was pushed last.

## Discourse records

| Id (prefix `2026-12-24-indev-nextsoldier-`) | State | Question |
|---|---|---|
| `does-nextsoldier-indev-b8b022b` | parked (escalated) | Does indev pass review for merge under the rubric? |
| `does-nextsoldier-indev-build` | answered | Does it build against foundation indev, and in what order must they merge? |
| `tests-lua-architecture-test` | waiting on author | Is the regressed architecture test fixed or retired before the merge? |
| `eight-indev-commits-carry` | waiting on author | Do eight Claude-attributed commits reach main as they are? |
| `is-the-new-lua` | waiting on author | Is the Lua written under the test pause accepted with the tests it has? |
| `what-happens-to-open` | waiting on author | What happens to PRs 14 and 22? |
| `which-design-notes-are` | waiting on author | Which design notes are archived, and which branch publishes the site? |
| `does-indev-head-b8b022b` | parked | Does b8b022b run on a live win64 and linux64 server? |

The records are not committed: this review was told not to commit.

## Not verified

- Any behaviour in the running game, on either platform, including module unload on a populated server.
- The crates' layout checks against a real `server.dll` or `server.so` (7 GB download; tests pass without one).
- An MSRV 1.82 build: only rustc 1.97 is installed here.
- A linked build (`cargo build`) for Windows; only `cargo check` for that target.
- `mkdocs build --strict` and `test_reference_site.py` locally (no `mkdocs`); CI reports them green on b8b022b.
- A line-by-line safety read of the roughly 15,000 added lines of native code. Read: the interface crate,
  the hook kit, `gmod13_close`/`unbind`, the components header.
- That the CLAUDE.md lines dated 2026-12-18 quote the PROMPTER: they were committed by a Claude session
  (d837a41, f577fb3).
- jaycemod's other test groups (`war`, `features`, `ws`) against this head: left to the jaycemod reviewer.
