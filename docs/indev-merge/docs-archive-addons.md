# Docs to archive on indev: nextsoldier, sandcastle, foundation, wartactics

Research for the indev→main pull requests. Read 2026-12-24 at the worktrees under
`/tmp/claude-0/s/013360677536/scratchpad/indev/`:

| Repo | indev sha | Markdown tracked |
|---|---|---|
| nextsoldier | `b8b022b` (2026-12-18) | 79 outside `.claude/skills/` (plus 46 skill files and one vendored README) |
| sandcastle | `6513b7e` (2026-12-22) | none |
| foundation | `f6d204e` (2026-12-05) | none |
| wartactics | `c475c1a` (2026-12-18) | none |
| jaycemod (inbound references only) | `fd8acfd` | its gitlinks are exactly the four shas above |

Each finding is marked **read** (I read the text), **run** (I ran a command) or **inferred**.
Nothing in any repo was changed; a `__pycache__` my first tool run left in nextsoldier's
`.workbench/bin/` (git-ignored) was removed.

## 1. The question, split

1. Which documents exist? (`git ls-files`, run.)
2. For each plan or handoff: has its work landed in the code? (file presence, greps, and the
   plan's own acceptance commands, run.)
3. For each note: does current code or a newer doc contradict it? (stale identifier scan, run; read.)
4. For each experiment: is its question answered, and does anything still read it?
5. Is any doc duplicated, within a repo or between nextsoldier's `docs/` and jaycemod's `docs/`?
6. What refers to each candidate (CLAUDE.md files, docs, code comments, jaycemod's tests)?
7. Is there an archive convention already?

## 2. Sandcastle, foundation, wartactics: nothing to archive

**Run.** `git ls-tree -r origin/indev` in each lists no `*.md`, no README and no `docs/`.
Sandcastle's only prose files are `gamemodes/*/*.txt` (gamemode manifests and credits).
Foundation's `main` has `native/vendor/source-sdk-2013/README.md` (Valve's, vendored); its
`indev` does not. Their pull requests have no docs to highlight for archiving. Their design
notes live in jaycemod's `docs/` (the other researcher's ground).

## 3. Archive conventions found

- **No archive directory** in any of the five repos: no `docs/archive/`, no path matching
  `archive|attic|superseded|obsolete|historical` (run).
- **nextsoldier has one in-place convention, used once**: a bold lead paragraph.
  `docs/ARCHITECTURE.md:3`: "**Design history.** This document records how NextSoldier was
  designed and built, and why. It is not kept level with the code..." It was applied by commit
  `b186430` (C-02 of the API plan; decision D2: "`docs/ARCHITECTURE.md` is marked design history").
- **The site already disclaims every design note** (`docs/reference/architecture/index.md`,
  "Design notes"): "Each records how the code was on the day it was written; where a note
  disagrees with the code, the code is right." It lists all nine notes by GitHub URL.
- **Plans carry a `**Status:**` first line** (`nav-annotations-plan.md:3`,
  `nextbot2-split-plan.md:3`, `layout-and-debugger-plan.md:3`); none says "superseded".
- **Experiments end by deletion, not archiving.** The READMEs say so themselves ("delete the
  folder once A-13 is merged"), which matches the PROMPTER's global layout rule ("delete the
  folder once nothing reads it (git keeps it)").
- **A PROMPTER rule constrains any move** (nextsoldier `CLAUDE.md`, "Linking design notes in
  guides", 2026-12-18): guides link design notes as
  `https://github.com/moonexpr/nextsoldier/blob/indev/docs/<file>.md`. Moving a note changes that
  URL; 24 such links exist (section 6). They also all name `indev`, not `main`.
- jaycemod: one sentence only, `docs/aiwar-soldier-entities-plan.md:1491` ("is marked superseded
  by this plan's..."); no directory.

## 4. Candidates

### 4.1 `nextsoldier:docs/api-authoring-plan.md` — ARCHIVE (confidence: medium-high)

Last touched `52bbd06`, 2026-12-18 (28 commits; added `319b4e5`, 2026-12-17).

A 48-task plan. Its own closing acceptance commands (§8) pass on indev (**run**):

| The plan says | Result on `b8b022b` |
|---|---|
| "`python3 .workbench/bin/reference_check.py` \| `the reference and the source agree`" | prints exactly that |
| "`--report` \| `sections: 0 legacy`, every function annotated" | `functions annotated: 1068 of 1068`; the word "legacy" no longer occurs in `reference_check.py` (C-04, `fd8a79a`) |
| "`grep -c '#L[0-9]' README.md` prints `0`" (C-01) | `0` (`dff0416`) |
| "`grep -rc -- '---@param' lua` ... above 600" | 1317 |
| "`git grep -c 'Parameter \| Type' -- docs/reference \| wc -l` \| `0`" | `0` |
| "in jaycemod, `.workbench/bin/check/nextsoldier_index.py --check`" (C-03) | the tool exists (`3832c25`) and jaycemod `CLAUDE.md:465` holds `<!-- nextsoldier-index: begin b8b022b... -->`, the current gitlink. The `--check` itself NOT VERIFIED: the worktree's `addons/nextsoldier` is an empty gitlink directory |

Tasks verified by the code being there (**run**, file and grep): A-02 `lua/nextbot2/contract.lua`
(`CORE`) and jaycemod `tests/nextbot2_body_contract_test.lua`; A-04 no `GetLinkCost` in
`base_nextbot_player.lua`; A-06 `AttendTo`/`SIGNIFICANCE` in `body/attention.lua` and
`native/src/nb_attention/`; A-07 the `NOTES` layer in `debug/model.lua`; A-09
`NextBot2Components001` in `native/api/src/engine/components.rs`; A-10 `NearestHealth`/`NearestAmmo`
in `nextsoldier/host.lua` and `monitor_nextsoldier_tactical.rs`; A-13 `lua/nextbots/player_nextsoldier/`
and sandcastle's `player_beachbot` including it; R-01 `lua/nextbot2/vision.lua`, no
`nextbot2.senses` left in nextsoldier, sandcastle or wartactics (`868cc81`); R-02 `GAME1`,
`ADDON1..3` in `debug/model.lua` (`2c46fae`); R-03 `SetupNextBot2`, `IsNextBot2`, `SetupFlight`,
`player.GetNextBots` (`b6f0602`); B18 `lua/nextbot2/npc.lua`, no `bots.lua` (`ea61f59`); B19
`GetComponentClass` (`e53a362`); T-06 `.github/workflows/static.yml` installs LuaJIT and watches
`native/**`; T-08 jaycemod `tests/witness.lua` (`a823b85`). I checked presence, not that each
task's tests pass.

Contradicted by later code (**read/run**):
- B15: "`engine.Undrive` becomes `engine.StopDriving` (`engine.Drive` keeps its name)". Now
  `DispatchVInputs` and `StopDispatchingVInputs` (`c3603ee`, 2026-12-18;
  `native/src/engine/binding.rs:2555`, and `:3295` lists `StopDriving` as a retired name).
- D-11 names a page `usercmd`; the page is `docs/reference/nextbot2/vinputcmd.md` (`5d1d282`).
- §9: "B4's build \| A-12's result" as blocked. B4 was built and run live (`478a3d8`, `ea90261`;
  the experiment README's "B4's build, run live (2026-12-18...)").
- §6 still shows P-03, P-04, P-05 as "open". NOT VERIFIED either way (I did not read the issues).

**How far this can be stated:** "the plan's tooling, documentation and rename phases have landed
and its closing acceptance commands pass". Not: "every task met its acceptance" (tests not run),
nor "nothing is left".

**What an archive must carry over first.** Two parts of the plan are recorded nowhere current:
- §9 "Blocked": C1 (lag compensation), C2, C3, C4, C5 (live checks owed: A-01, A-08 on win64,
  A-13's 8v8), C6, B6's sentries (jaycemod #7), A5 and A8. `docs/reference/status.md` holds only
  the "Not yet checked live" pair.
- §1, the PROMPTER's decisions D1–D5 and B1–B19, including the ones that decide *not* to build
  (B10 "No packaging moves", B11 "Batteries on missions are documented and left unbuilt", B12).

**Inbound references: 23 lines.**
- jaycemod tests (comments only, no test reads the file): `tests/nextbot2_witness_test.lua:1`,
  `tests/witness.lua:2`.
- Site pages (GitHub URLs): `docs/reference/architecture/index.md` (design notes list),
  `docs/reference/nextsoldier/player-nextsoldier.md`.
- Tool header comments: `.workbench/bin/comment_only.py:3`, `reference_check.py:40`,
  `reference_prose.py:4`, `reference_source.py:4` (each cites a section number).
- `.workbench/README.md` (2, generated from experiment READMEs), experiments `api-docs-drift`,
  `api-tables`, `bot-player-scripted-moves`, `gmod-nextbot-players`, `unbound-engine-table`
  (1 each), artifacts `actor-vision.md` (1), `engine-names.md` (6, two with line numbers:
  `docs/api-authoring-plan.md:35`), `tables.md` (1).
- No CLAUDE.md names it.

### 4.2 `nextsoldier:docs/layout-and-debugger-plan.md` — ARCHIVE (confidence: medium-high)

Last touched `bc24b98`, 2026-12-18 (6 commits; that commit only renamed identifiers in it).

Its header is the contradicted claim: "Status: in progress, 2026-11-26. Phases 1 and 2 are done;
Phases 3 to 6 are written, unit-tested and wired in, but not yet checked live." Its own later
sections report two live sessions on 2026-11-27, and all seven phases are in the tree (**run**):

| Phase | Evidence on indev |
|---|---|
| 1 by component | `lua/entities/base_nextbot2/{behavior,body,locomotion,vision}/` with `sv_`/`cl_` files |
| 2 `math.curve`, `math.trajectory` | `foundation/lua/foundation/math/curve.lua`, `trajectory.lua`; `sv_leap.lua` present, `leap.lua` gone |
| 3 extensions | `lua/nextbot2/extensions/{nav_area,nav_ladder,navmesh,path,pursuit}.lua`, `sv_ladder.lua` |
| 4 formalisms | `timer/cooldowns.lua` in foundation; `sv_motion.lua`, `sv_motion_engine.lua`; `sv_locomotion.lua:24-28` |
| 5 bench | `lua/entities/npc_pathfollower/` (`sv_behavior`, `sv_task`, `sv_probe`, `cl_vision`), `stools/ns_pathfollower.lua` |
| 6 debug operations | `debug/trace.lua`, `sv_trace.lua`; `engine.SetActionObserver` (`binding.rs:51`); `nb2_select`, `nb2_track` on `docs/reference/nextbot2/console.md:92-98` |
| 7 probe, route record, dead modules | `debug/route_record.lua`; `reach_memo`, `route_walk`, `deprecated.lua` match no file in `lua/` (the doc itself: "Done 2026-12-01") |

It also describes a project context that no longer exists: "Tests run from Club Random's root
with its harness (`luajit .workbench/tests/lua/harness.lua ...`)", "NextSoldier to `origin
clubrandom/popctrl`", "put `gmsv_nextsoldier_win64.dll` where the server loads it" (the engine is
`gmsv_nextbot2` since the split), "still published as `nextbot2.world.nav_gaps`" (no such file;
`lua/nextbot2/world/` holds `doors`, `navmesh_port`, `portal`, `travel`).

Superseded by: `docs/reference/nextbot2/debug.md`, `console.md`, `extensions.md`,
`npc-pathfollower.md`, `docs/reference/getting-started/developer-tools.md`.

What is still open in it, and where else it is held: "Still owed: a ladder climb (Phase 3/4), the
taunt, hard landing and leap cooldowns (Phase 4), the stool's left- and right-click (Phase 5),
the FightBack alert (Phase 6)" (NOT VERIFIED done; no later doc claims them); "Later: inspect and
trace operations" (the API plan's A10, left unbuilt); the float-rounding DIFF in route replay
("Open: a decision for the user"; the API plan's B12: "out of scope", an issue on foundation).

**Inbound references: 6 lines, no test, no CLAUDE.md.** `docs/reference/architecture/index.md`,
`docs/reference/architecture/spatial-mesh-operations.md`,
`docs/reference/getting-started/developer-tools.md` (GitHub URLs, on the published site);
`.workbench/artifacts/api-plan/unbuilt-api.md` (3). jaycemod: none.

### 4.3 `nextsoldier:docs/lua-audit.md` — ARCHIVE (confidence: medium-high)

Last touched `b6f0602`, 2026-12-18 (2 commits; the first is the repository's import `5efc378`).

"As of `8f0ee6a` (nextsoldier) and `e406e88` (sandcastle)". An audit of `lua/nextsoldier` before
the NextBot2 split, with a verdict per module. Every "deprecate" and "move" verdict has been
carried out, by the document's own closing section and by the tree (**run**):
- "`behavior/monitor.lua`, `behavior/registry.lua` ... **deprecate with the chart**": both gone.
- "`base.lua` ... **deprecate** ... **Retired**": gone.
- "`senses/vision.lua` ... **Retired.**": gone; yet "In short" still says "**Deprecate in steps,
  measured:** `senses/vision.lua`", contradicting its own table.
- "`wartactics.scenarios` ... **move.**": no `scenarios.rs` in `native/` ("**Moved**").
- "`nextsoldier.host` ... **keep, but split**": split (`lua/nextbot2/host.lua`, `lua/nextsoldier/host.lua`).
- The "keep" rows name files that have since moved or gone: `locomotion.lua`,
  `locomotion/pursuit.lua`, `ladder.lua`, `leap.lua`, `probe.lua`, `world/nav_gaps`, `nav_stairs`
  (none at those paths; NavGen+ and `base_nextbot2/locomotion/` hold their successors).

One row is still live: "`body/player_body.lua` ... **keep for now**" — `lua/nextbot2/body/player_body.lua`
exists and is read by `base_nextbot_player.lua`, `base_nextsoldier` and sandcastle. The same open
item is item 4 of `gmod-player-bot.md`, so nothing is lost.

Superseded by: `docs/nextbot2-split-plan.md` §2 and §8 (what went where), and the reference.

**Inbound references: 3 lines.** `README.md:41`, `docs/reference/architecture/index.md` (site),
`.workbench/artifacts/api-plan/unbuilt-api.md` (1). No test, no CLAUDE.md, no jaycemod.

### 4.4 Answered experiments — DELETE (the repo's form of archiving)

| Path | Last touched | Its README says | Evidence | Confidence | Inbound |
|---|---|---|---|---|---|
| `.workbench/experiments/a13-bot-class-census/` | `f42b803` 2026-12-18 | "Nothing reads this script; delete the folder once A-13 is merged." | A-13 is on indev: `lua/nextbots/player_nextsoldier/`, jaycemod `tests/nextsoldier_bot_player_test.lua` (run) | high | `.workbench/README.md` (generated) only |
| `.workbench/experiments/unbound-engine-table/` | `769ab48` 2026-12-17 | "answered (2026-12-17): no ... T-10's comparison is two `cargo test`s ... Delete the folder once nothing reads it." | both tests exist, `native/src/engine/binding.rs:3265`, `:3360` (run) | high | `.workbench/README.md` only |
| `.workbench/experiments/api-docs-drift/` | `a340c8a` 2026-12-18 | "The scripts no longer run on this tree." and "delete the folder once the plan they fed is settled." | the plan's closing checks pass (4.1); I did not run the scripts | high, if 4.1 is accepted | `.workbench/README.md`, `artifacts/api-plan/docs-state.md`, `docs/api-authoring-plan.md` (C-02's acceptance names "a script in the drift experiment") |
| `.workbench/experiments/api-tables/` | `cadc43f` 2026-12-17 | "Delete the folder once the architect has approved the list and D4's count is fixed." | D4 is enforced (1068 of 1068 annotated); the architect's approval NOT VERIFIED | medium | `.workbench/README.md`, `artifacts/api-plan/tables.md` |

Deleting any of them makes `.workbench/README.md` stale until `dt devtools/index` is rerun.

### 4.5 `nextsoldier:.workbench/artifacts/api-plan/*` — ARCHIVE WITH THE PLAN (confidence: medium)

Research snapshots the plan was written from, each dated in its first lines; all tracked in git.

| File | Last touched | Snapshot of | Overtaken by | Inbound |
|---|---|---|---|---|
| `docs-state.md` | `319b4e5` 2026-12-17 | "Measured on `indev` at b205916": 782 stub and 297 full entries, the gaps `status.md` admits | no stub pages remain (`b58e46e`: "no longer speak of Full and Stub pages"); 1068 of 1068 annotated | `tables.md` (5), `api-docs-drift/README.md`, the plan (2) |
| `unbuilt-api.md` | `319b4e5` 2026-12-17 | "what public API is planned, stubbed, refused ... on `indev`" at `b205916` | A1–A4, A6, A7, A9 and B1–B9, B13–B19 built or decided (4.1). e.g. "A1. The kept move's `how.tolerance` is not read on a bot player": the plan itself, §5: "A1 is done". Section D's stale claims were corrected by `b186430` | the plan (2) |
| `tables.md` | `cadc43f` 2026-12-17 | T-09's list "for the architect to approve" | D4 enforced by the check | `api-tables/README.md`, the plan |
| `actor-vision.md` | `33d8867` 2026-12-17 | A-11's list, "the list D-12's brief takes" | D-12 landed (`4095074`, `5dde040`) | none |
| `engine-names.md` | `9aef953` 2026-12-17 | B15's survey | applied by R-03 (`b6f0602`), then partly overtaken by `c3603ee` (`StopDriving` → `StopDispatchingVInputs`) | the plan (2); **code**: `native/src/engine/binding.rs:3287` ("B15's renames (`.workbench/artifacts/api-plan/engine-names.md`)") |
| `a08-query-smoke-linux64.txt` | not a doc | a smoke run's output | | none |

`unbuilt-api.md` still holds true rows the reference does not (A5, A8, A10, C1–C6): the same
residue as 4.1. If these go, `binding.rs:3287`'s comment needs its path changed.

## 5. Rewrite in place, or keep

### 5.1 `nextsoldier:docs/nextbot2-split-plan.md` — KEEP, rewrite its status and §1–§2 names (confidence: high that it must not be archived)

Last touched `f42b803`, 2026-12-18 (13 commits). Phases 0–4 and the category layout are done and
described as built in §8. Remaining:
- Phase 6, "**Later: its own addon.** `addons/nextbot2`": not done; the API plan's B10 decided
  "No packaging moves".
- §8 "Left" item 3, "**Attention's event half**": not built (item 2 says "Nothing calls
  `LookRequest` on a live bot yet: that wiring is item 3's").
- §7 open questions 3 and 4 (the monitors' home, NextLegs' spacing).
- Phase 5 ("A plain NextBot2, live ... This is the phase's acceptance"): the status line says
  "next, phase 5, live" and §8 lists it as left, while §2 reports "Settled by the plain server
  (2026-12-02)... dev-nb2-lake's `run_plain.sh`". Whether the acceptance passed: NOT VERIFIED.

Stale sentences (rewrite): §2 lists `locomotion` as "`path_cost` (native), `path_delegate`",
`world` with "`nav_gaps`, `nav_stairs`", and `player` as "`usercmd`, `commands`, `actors`"; none of
those files exists now (`vinputcmd.lua`, `components.lua`; `world/` has no `nav_*`).

It is also the only prose description of the native interface, and the most referenced doc:
**18 inbound lines.** jaycemod `CLAUDE.md:21`, `:401`, `:428` ("§4, §8"); jaycemod tests
(comments): `foundation_layers_test.lua:217`, `nextbot2_native_open_test.lua:5`,
`nextbot2_stands_alone_test.lua:3`, `nextsoldier_native_open_test.lua:4`; jaycemod
`.workbench/tests/test_native_linux.py:68`, `.workbench/experiments/dev-nb2-lake/` (2);
nextsoldier `README.md:10`, `lua/nextbot2/sh_init.lua:3`, `docs/nav-annotations-plan.md`,
`docs/reference/architecture/index.md`, `unbuilt-api.md` (4).

### 5.2 `nextsoldier:docs/nav-annotations-plan.md` — KEEP (confidence: medium)

Last touched `b186430`, 2026-12-18 (8 commits). Its status is accurate about itself: "phases 1 and
2 done; phase 3 done as revised (2026-12-13, the superproject's `docs/aiwar-routes-plan.md`); the
dev map and a live check next". Phases 1–4 are in the tree (`lua/includes/modules/nav_notes.lua`,
`lua/entities/info_annotator.lua`, `func_nav_prerequisite.lua`, the `NOTES` layer). What remains:
- "§4. The dev map: `dev_nb2_locomotion` (jaycemod's `.workbench/experiments/dev-nb2-locomotion/`...)":
  no such folder on jaycemod indev (run). Built elsewhere or not: NOT VERIFIED.
- The live check: `docs/reference/status.md` still lists `nav_notes.Set` and
  `ENT:GetPricedAnnotations` under parts as "Not yet checked live".
- §4b "must_pass's legs are priced by distance" still holds (`sv_model.lua:175`).

It is partly executed, so it stays. It is also the PROMPTER's own worked example of a design-note
link (nextsoldier `CLAUDE.md:90`). **21 inbound lines:** nextsoldier `CLAUDE.md:90`; jaycemod
tests (comments): `nextbot2_debug_annotations_test.lua:3`, `nextbot2_func_nav_prerequisite_test.lua:2`,
`nextbot2_info_annotator_test.lua:2`, `nextbot2_must_pass_test.lua:1`, `nextbot2_nav_notes_test.lua:2`;
jaycemod docs `aiwar-routes-plan.md:13`, `:338`, `navgenplus-obstacles-plan.md:224`; Lua headers
`nav_notes.lua:1`, `info_annotator.lua:2`, `func_nav_prerequisite.lua:2`, `sv_model.lua:173`; site
pages `architecture/index.md`, `spatial-mesh-operations.md` (3); the API plan; `unbuilt-api.md` (3).

### 5.3 `nextsoldier:docs/gmod-player-bot.md` — KEEP, rewrite four names (confidence: medium-high)

Last touched `dd2a9ac`, 2026-12-18. "Order of work" items 1–3 are struck through as done; item 4
is open and true: "`body/player_body.lua`'s key path is still loaded, and `base_nextbot_player` and
`base_nextsoldier` still read it" (run). Its reverse-engineering facts are cited from code
(`native/src/nb_player/input.rs:2`, `locomotion.rs:3`) and four times from the site
(`architecture/input-controller.md`). Stale: "`main_nextsoldier`" (lines 31, 73; now
`main_nextbotplayer`), "what `player.CreateNextSoldier` already does" (line 50; `CreateNextBot2`),
"(`engine.Actor`)" (line 117; `OverrideComponent`, which line 111 already uses).
**15 inbound lines**; one in jaycemod, `docs/aiwar-components-plan.md:43`; no test, no CLAUDE.md.

### 5.4 Smaller rewrites

- `nextsoldier:.workbench/experiments/luals-examples/README.md` (`3a320cf`): "It stays out of CI
  because ... the modules the meta does not hold yet, which are every section the batches of phase
  4 have not contracted." Every section is contracted now (4.1), so one of its two blockers is
  gone; the answer "not yet" may no longer follow. Keep; re-run or reword. Confidence medium (I
  did not run the probe).
- `nextsoldier:.workbench/experiments/linux64-layout/README.md` (`e54810e`): its status is a
  `## Status` heading, so the generated `.workbench/README.md` shows its status as "?". The body
  says "Answered ... kept for the next build's reading": keep.
- `nextsoldier:.workbench/experiments/linux64-compute-live/` (`879f8cb`, 2026-12-13): answered,
  nothing outside the folder reads it, and its README asks for no deletion. Insufficient evidence
  to call it; its `slot.py` is tied to build 27328237. Low confidence either way.

### 5.5 `nextsoldier:docs/ARCHITECTURE.md` — already marked; no action needed (confidence: high)

Last touched `52bbd06`. 1,347 lines, headed "**Design history.**" since `b186430`. It carries 20
uses of since-renamed identifiers, which its header licenses. **42 inbound lines** (jaycemod
`docs/aiwar-soldier-entities-plan.md` ×6; `README.md:36`, `:227` with an anchor; two site pages;
`api-docs-drift/survey.py:440,532` reads the file's text). If an archive directory is created it is
the natural first resident, at the cost of those links.

## 6. What any move must update

1. `docs/reference/architecture/index.md`, "Design notes": nine GitHub URLs, on the published site.
2. 24 `blob/indev/docs/...` links in all (run): `architecture/index.md` 9,
   `input-controller.md` 5, `spatial-mesh-operations.md` 10 (PERFORMANCE 6, nav-annotations 3,
   layout-and-debugger 1), `developer-tools.md` 1, `player-nextsoldier.md` 1, `CLAUDE.md` 1.
   `mkdocs build --strict` does not check them (external URLs; `docs_dir` is `docs/reference`).
   After the merge they still point at `indev`.
3. `README.md:36-43` (links to ARCHITECTURE, PERFORMANCE, lua-audit, gmod-player-bot, batteries),
   `README.md:10` (split plan).
4. jaycemod `CLAUDE.md:21,401,428` if the split plan moves (I recommend it does not).
5. Comments in four `.workbench/bin/reference_*.py`/`comment_only.py` headers and
   `native/src/engine/binding.rs:3287`.

**No test in any repo reads these documents' text.** jaycemod's `tests/` open only
`.claude/skills/dev-workbench/SKILL.md` (`dev_library_index_test.lua:9`); every other mention is a
`--` comment. nextsoldier's tools read `docs/reference/**` and the source, not the design notes;
the one exception is the dead `api-docs-drift/survey.py`.

## 7. Duplicates

None found. A line-overlap comparison (lines over 50 characters) of every nextsoldier doc against
jaycemod's `docs/**`, its experiment READMEs and root docs, and against each other, found no pair
sharing more than three lines; those are the reference pages' common boilerplate (run). No file
name is shared between nextsoldier's `docs/` and jaycemod's `docs/`. Topically adjacent, not
duplicates: jaycemod `docs/ns-debugging.md` and `nb2-debug-retire-*` (Wetsands' side of the debug
layer), `docs/ns-split.md`, `docs/aiwar-routes-plan.md` (which revised phase 3 of 5.2 and is cited there).

## 8. Examined and judged current

- `README.md` (`f42b803`): no line anchors, no renamed identifier (scan, run). Not read line by line.
- `CLAUDE.md` (`f42b803`): the PROMPTER's dated rules of 2026-12-18; MSRV line matches no `rust-toolchain.toml` claim.
- `docs/PERFORMANCE.md` (`ea61f59`): every file it names resolves; its measurements not re-run.
- `docs/batteries.md` (`b186430`): its constants exist (`SQUAD_BATTERY`, `MET_REWARD`, `FAILED_COST`, `AMBUSH_REWARD`, `BatteryDefaults`); consistent with B11.
- `docs/example-live-checks.md` (`3a320cf`): "Neither has been run in Garry's Mod"; no commit or guide says otherwise. Not verified beyond that.
- `docs/reference/status.md` and the 51 other pages of `docs/reference/` (all touched 2026-12-17/18): `reference_check.py` prints "the reference and the source agree" over 51 pages, 146 sections, 221 `lua` blocks (run). Removed pages (`senses`, `bots`, `player-actors`, `usercmd`) are absent. Their prose was not read.
- `.workbench/README.md` (`f42b803`): generated; current against the nine experiments.
- `.workbench/experiments/bot-player-scripted-moves/` (`f42b803`): answered and extended with B4's live run; read by `srcds_smoke/scripted_moves_smoke.lua` and its `run.sh`.
- `.workbench/experiments/gmod-nextbot-players/` (`f42b803`): answered; cited by `binding.rs:2308`, `nb_player/kind.rs:3` and jaycemod `tests/nextbot2_player_next_bots_test.lua:5`.

## 9. Not covered

- nextsoldier `.claude/skills/rust-design-patterns/**` and `rust-pattern-review/SKILL.md` (46 files): third-party skill text, not project docs.
- `native/nextsoldier/vendor/source-sdk-2013/README.md`: vendored.
- The prose of the 52 reference pages and of `ARCHITECTURE.md`, section by section.
- Whether each API-plan task's tests pass (`check_lua.sh`, `cargo test` not run).
- The state of GitHub issues and pull requests the docs cite (nextsoldier #2, #14; jaycemod #7, #25).
- Any "checked live" claim.

## 10. Unknown, and what would settle it

| Unknown | Settled by |
|---|---|
| Whether the API plan's P-03, P-04, P-05 are closed | reading the issues and PR #14 |
| Whether the architect approved `tables.md` | the PROMPTER or the architect |
| Whether the layout plan's owed live checks were ever run | the PROMPTER; no doc records them |
| Whether split-plan phase 5's acceptance passed | jaycemod's `dev-nb2-lake` results, or the PROMPTER |
| Whether the nav-annotation dev map exists under another name | a search of sandcastle's maps and jaycemod's `vbsp-build` |
| Where the unbuilt residue (C1–C6, A5, A8, A10) and decisions B1–B19 live once the plan is archived | a decision for the architect: an issue, `status.md`, or a short decisions note |
| Archive form: a `docs/archive/` move (breaks 24 URLs) or the existing "Design history" header in place | a decision for the PROMPTER |
