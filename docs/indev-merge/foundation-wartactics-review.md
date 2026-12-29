# indev → main review: foundation and wartactics

Reviewed 2026-12-24. Heads: foundation `f6d204e` (main `acc4b5a`), wartactics `c475c1a` (main `2bc47f2`).
Main is 0 ahead in both; no open PRs in either (`gh api repos/moonexpr/<repo>/pulls?state=open` → 0).
One reviewer; no second verdict was run. Records: `.workbench/questions/2026-12-24-indev-foundation-*`,
`2026-12-24-indev-wartactics-*` (uncommitted: this review commits nothing).

## Verdicts

| Repo | Verdict | Conditions |
|---|---|---|
| foundation | **Merge with conditions** | (1) Lands only as part of the five-PR set, by merge commit or fast-forward, before nextsoldier, sandcastle and jaycemod. (2) `gmsv_foundation` and `gmsv_nextsoldier` rebuilt and deployed together. |
| wartactics | **Merge with conditions** | Lands only with foundation indev and sandcastle indev, by merge commit or fast-forward, before jaycemod. |

Neither is fit to merge alone. Neither has a defect in its own diff.

## 1. What the commits change

### foundation

- `2ecec23` (2026-12-13) *graph.meshsearch: the route search's general home; the Source SDK constants leave*.
  `foundation.wetsands.navsearch` becomes `graph.meshsearch`: the Lua file is renamed unchanged (R100) and
  published by a `Twin` line in `graph/sh_index.lua`; the `wetsands` namespace, its index and its `Index` line in
  `sh_init.lua` go; the crate's `src/wetsands/` is `src/meshsearch/`; the userdata names are
  `foundation.graph.meshsearch.native.*`; the pricers' registry key is `FoundationMeshPricers001`
  (was `FoundationNavPricers001`). The crate loses its build script, the header parser and the vendored
  Source SDK, and with them `wetsands::source` (the generated constants). No alias is left for any old name.
- `f6d204e` (authored 2026-12-05, head) *A calendar lets itself go before raising a job's error*.
  `native/src/bind/calendar.rs`, +5/−1: `calendar:Run` drops its `RefMut` on the calendar by hand before
  `l.error()` at two sites, where it relied on the unwind to drop it. The message says GMod's Windows server did
  not, so every later `Run` was refused as "in use by a call still running" and the AI war's bots stood still.
  No test came with it.

### wartactics

- `d6fc160` (2026-12-13) *Lanes read graph.meshsearch, once wetsands.navsearch*. `lanes.lua:23`, one line.
- `c475c1a` (2026-12-18) *monitors: the mode names what TacticalMonitor suspends for*. `monitors.HOST` gains
  `DetourName(purpose)`; `TacticalMonitor:Update` gets each detour's behaviour through it (`"humiliated"`,
  `"hunt"`, `"retreat"`, `"call medic"`, `"open door"`) and no longer names `Humiliated`, `SeekAndDestroy`,
  `RetreatToCover`, `CallMedic`, `OpenDoor`. `hunt.lua`: a comment.

Attribution: all four commits are authored and committed as John Chandara, no trailers, no Claude mention.
Signatures are present and not checkable here (`%G?` = E, no public key).

## 2. foundation's 5134 deleted lines

5073 lines are 12 deleted files; 61 are lines removed inside files that stay.

| Lines | Deleted file | Where it is on the indev heads |
|---|---|---|
| 1 | `native/vendor/source-sdk-2013/COMMIT` | nextsoldier `native/nextsoldier/vendor/source-sdk-2013/COMMIT`, identical blob |
| 23 | `.../LICENSE` | nextsoldier, same path under `native/nextsoldier/vendor/`, identical blob |
| 17 | `.../README.md` | nextsoldier, identical blob (now stale, below) |
| 869 | `.../src/game/server/NextBot/Path/NextBotPath.h` | nextsoldier, identical blob |
| 498 | `.../src/game/server/nav.h` | nextsoldier, identical blob |
| 1061 | `.../src/game/server/nav_area.h` | nextsoldier, identical blob |
| 986 | `.../src/game/server/nav_pathfind.h` | nextsoldier, identical blob |
| 362 | `.../src/game/server/tf/nav_mesh/tf_nav_area.h` | nextsoldier, identical blob |
| 912 | `.../thirdpartylegalnotices.txt` | nextsoldier, identical blob |
| 306 | `native/build/headers.rs` | nextsoldier `native/nextsoldier/build/headers.rs`: same tokens, reformatted (three `;` added) |
| 32 | `native/build.rs` | nextsoldier `native/nextsoldier/build.rs`: the generator kept as `generate_source()`, the engine cfgs added |
| 6 | `lua/foundation/wetsands/sh_index.lua` | **Gone**: the namespace is retired; its one module is a line in `graph/sh_index.lua` |

Renamed, not deleted: `lua/foundation/wetsands/navsearch.lua` → `graph/meshsearch.lua` (R100) and the eight
files of `native/src/wetsands/` → `native/src/meshsearch/` (R60–R100). The 61 in-file deletions are the renames'
`use crate::wetsands::…` lines, the `source` module and its test `mod headers` in `meshsearch/mod.rs`, the
`wetsands` namespace entry in `bind/mod.rs`, and doc lines. Nothing was lost; the SDK's licence files travelled
with the headers.

### Consumers

| Checked | Result |
|---|---|
| Code on indev heads of foundation, wartactics, nextsoldier, sandcastle, jaycemod reading `wetsands.navsearch`, `wetsands::`, `foundation[./]wetsands`, `FoundationNavPricers`, `Namespace ("wetsands")`, `src/wetsands` | None. |
| jaycemod indev `tests/foundation_index_test.lua:251-296` | Already guards both: no code names the retired namespace; foundation's crate reads no SDK name and holds no vendored SDK. Passes. |
| jaycemod indev `tests/foundation_layers_test.lua:86`, `tests/foundation_twin_parity_test.lua:320`, `tests/graph_meshsearch_test.lua` | Name `graph/meshsearch`. Pass. |
| nextsoldier indev's use of the crate | `foundation::lua`, `::userdata`, `::module`, `::astar`, `::meshsearch::pricer`; reads its SDK constants from its own `crate::source`. Workspace builds against foundation indev. |
| Other addons at their checkouts (cstrike_weapons, teamtint, model_viewer, ulx_luadev) | No reader. |
| **jaycemod indev `.workbench/bin/vendor_source_sdk.sh:10`** | **Stale: still copies the SDK into `addons/foundation/native/vendor/source-sdk-2013`.** A jaycemod defect; see risks. |

### What was run (foundation `f6d204e`)

| Check | Result |
|---|---|
| `cargo check --all-targets --locked` | clean |
| `cargo clippy --all-targets --locked -- -D warnings` | clean |
| `cargo test --locked` | 82 passed, 0 failed |
| `cargo check --locked --no-default-features` (as nextsoldier takes it) | clean |
| `cargo check --locked --target x86_64-pc-windows-msvc` | clean |
| nextsoldier indev `cargo build --release --workspace` against it | builds (`libnextbot2.so`, `libnextsoldier.so`) |
| jaycemod indev group `foundation`, Lua and native passes, composed indev tree | 126 file runs, 1357 passed, 0 failed |
| jaycemod indev group `war`, both passes, composed indev tree | 132 file runs, 2134 passed, 0 failed |

The composed tree is jaycemod `fd8acfd` with foundation `f6d204e`, wartactics `c475c1a`, nextsoldier `b8b022b`,
sandcastle `6513b7e`, cstrike_weapons `5c81684` exported into `addons/`; the toolchain was cargo 1.97 on Linux.
Scripts: `.workbench/experiments/indev-foundation-wartactics-merge/`.

## 3. Risks

1. **Blocking if merged alone: no old name survives, and every sibling main reads one.** Files reading a retired
   name at `origin/main`: wartactics 1 (`lua/wartactics/lanes.lua:23`), nextsoldier 11 (Lua and Rust, e.g.
   `native/nextsoldier/src/engine/path_walker_bind.rs`), sandcastle 8, jaycemod 19. foundation main beside any of
   them, or the reverse, fails at load (`wetsands` is nil) and at `cargo build` (`foundation::wetsands`).
2. **Blocking if merged alone: wartactics and sandcastle are coupled both ways.** `monitors.lua:42` adds
   `DetourName` to `HOST`; sandcastle main's host
   (`gamemodes/wetsands/gamemode/features/aiwar/nextsoldier/behaviors.lua:2304`) has none, so `HOST:Check` refuses
   it at load. wartactics main asks `behaviors:Get ("Humiliated")`, which sandcastle indev registers as
   `BeachBotHumiliated`.
3. **The calendar fix is unverified where it matters, and may be one site of many.** `f6d204e` patches two raises
   in `calendar:Run`. The rest of the crate still raises with a guard alive: `slots:Free` of a slot not in use
   (`native/src/bind/list.rs:374-380`), `calendar:System` of a name taken (`calendar.rs:241-244`), and more
   (173 guards taken, 23 `respond` and 15 `pure` sites). If the Windows unwind drops nothing, each leaves its
   userdata refused for good after one caller's mistake. The tests that cover this
   (`tests/foundation_native_boundary_test.lua`, `tests/list_calendar_test.lua:264`) pass on Linux, where the
   unwind does drop, so they cannot fail for this bug. Same exposure on main: the merge adds none, and fixes one.
4. **Stale binaries.** The pricers' registry key changed. A `gmsv_nextsoldier` built before `2ecec23` beside a
   new `gmsv_foundation` registers no walker with foundation's pricers.
5. **jaycemod indev defect (not foundation's):** `.workbench/bin/vendor_source_sdk.sh` and
   `.workbench/README.md:48` still target foundation's crate. Run as written it re-creates the folder
   `tests/foundation_index_test.lua` refuses.
6. **Pins and merge method.** jaycemod indev pins `f6d204e` and `c475c1a`. A squash or rebase merge of either PR
   leaves the pin on no main. The last merges of both were merge commits (`acc4b5a`, `2bc47f2`), and jaycemod main
   pins those PRs' heads.

## 4. Order

One set, one sitting: foundation, wartactics, nextsoldier, sandcastle, then jaycemod last. foundation goes first
because everything builds on it; jaycemod last because its pins must already be on each main. Between the first
merge and the last, standalone checkouts of the mains do not work together; jaycemod main keeps working
throughout, on its old pins.

## 5. Descriptions superseded (for archiving or rewriting)

Neither repo holds docs. What describes them elsewhere and is now false:

| Where | What is stale |
|---|---|
| nextsoldier `native/nextsoldier/vendor/source-sdk-2013/README.md` | Names `native/wetsands/build.rs`, `wetsands::source::<header>`, `.devtools/bin/vendor_source_sdk.sh` |
| jaycemod `docs/native-foundation-plan.md:12-13` | A two-crate table (`native/foundation`, `native/wetsands`, `gmsv_wetsands_win64.dll`); lines 56 and 86 below it already say the namespace is gone |
| jaycemod `docs/aiwar-soldier-entities-plan.md:843`, `docs/survivorbot-adoption-plan.md:136` | Plan against `foundation.wetsands.path` |
| jaycemod `.workbench/bin/vendor_source_sdk.sh`, `.workbench/README.md:48`, `.workbench/tests/test_publish_public.py:9` | The SDK under foundation's or the root's `native/vendor` |
| jaycemod **main** `CLAUDE.md` | The `wetsands` index section, `FoundationNavPricers001`, foundation's `vendor/source-sdk-2013`; indev's `CLAUDE.md` is already rewritten |

## 6. Discourse records

| Id | State | Question |
|---|---|---|
| `2026-12-24-indev-foundation-is-foundation-origin-indev` | answered | Is foundation indev fit to merge? Merge with conditions. |
| `2026-12-24-indev-wartactics-is-wartactics-origin-indev` | answered | Is wartactics indev fit to merge? Merge with conditions. |
| `2026-12-24-indev-foundation-indev-wartactics-will-the` | waiting on the author | Do the five PRs land as one set, by merge commit or fast-forward, jaycemod last? |
| `2026-12-24-indev-foundation-on-gmod-s-windows` | parked | On the Windows server, does a raise under a held guard leave the userdata "in use" elsewhere, and is the calendar fix confirmed? Needs a Windows GMod server. |
| `2026-12-24-indev-foundation-does-jaycemod-indev-s` | answered | Does jaycemod's `vendor_source_sdk.sh` still vendor into foundation? Yes; fix in jaycemod. |

## 7. Not verified

- `f6d204e`'s fix on a Windows GMod server, and whether other raises under a guard have the same fault there.
- Anything on a live server: no srcds run, no client, no map load.
- The Windows build beyond `cargo check` for `x86_64-pc-windows-msvc` (no link, no DLL); the 32-bit target not at all.
- The build on the project's pinned toolchain: checked with cargo 1.97 only; foundation has no `rust-toolchain` file.
- jaycemod's other test groups (games, nextsoldier, rounds, features, ws, addons, tooling, navgenplus, vfs)
  against these heads: only `foundation` and `war` were run.
- The commit signatures.
- The parked record's first note and its would-answer name `queue:PopFront` as a refusal site; it is not one.
  The second parking note corrects it (`slots:Free`).
