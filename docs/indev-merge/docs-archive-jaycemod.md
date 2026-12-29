# Docs to archive on `indev` (jaycemod superproject)

Read at the worktree `/tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod` (HEAD `fd8acfd`,
2026-12-24), with the sibling worktrees for the submodules: sandcastle `6513b7e`, nextsoldier
`b8b022b`, wartactics `c475c1a`, foundation `f6d204e`. Nothing in the repository was changed.

Marks: **read** (I read the passage or file), **run** (a command's output), **inferred**.
"Landed" is judged against the code in those worktrees, not against commit messages.

## 0. What the question needs, and how each part was answered

| Sub-question | Evidence that answers it | How |
|---|---|---|
| Does the repo have an archive convention? | a `docs/archive/`, a status header, past deletions | run: `ls`, `git log --diff-filter=D/R -- docs`, grep for "Superseded" |
| Which plans are fully executed? | the plan's own step list, each step's product present in code | read the plan, run symbol and path checks over the five trees |
| Which handoffs were taken up? | the handoff's "done when" list against the code | read, run |
| Which notes are contradicted? | a quoted claim, and the code or newer doc that denies it | read both |
| Which experiments are answered? | the README's own status line | read |
| What breaks if a doc moves? | every inbound reference | run: one scan of all tracked text files in the five trees for each doc's filename (`inbound.txt`, kept in the session scratchpad) |

Caveat on "last touched": this checkout's history of `docs/` begins at `68303c8` (2026-12-06),
and `4144425` (2026-12-19, "Wetsands' features are libraries: tests, workbench and docs follow")
is a bulk path rewrite that touched 45 of the 64 docs. So the last-touched sha says when a path
string was rewritten, not when the content was last true. Content dates below come from the
docs' own text.

## 1. The archive convention found

- **No archive directory.** `docs/archive/` does not exist (run). `git log --diff-filter=D -- docs`
  and `--diff-filter=R` both print nothing: no doc has ever been deleted or moved in this history (run).
- **A header convention exists and is used on six docs** (read):
  - `**Superseded (2026-11-10) by `docs/net2.md`:** ... This document is kept as the record of what
    was weighed.` on `game-events-v2.md`, `-plan.md`, `-research.md`, `-handoff.md`.
  - `**Superseded 2026-12-08 by `docs/aiwar-soldier-entities-plan.md` §0** ... What follows is the
    record of the earlier decision.` on `nextsoldier-behaviours-plan.md`.
  - A blockquote variant on `team-classes-plan.md`: `> Since 2026-12-24 the current design is
    `docs/universes-plan.md` ... This document is kept as the history of the mechanism.`
  - The superseding doc names what it replaces (`docs/net2.md:6-8`, `docs/universes-plan.md:180`).
- **So the standing practice is "mark superseded in place, keep the file".** Moving files to an
  archive folder would be new. Nothing in `CLAUDE.md` or `.claude/` mentions archiving (run: grep
  for `archiv|supersed`, no hits but `FCVAR_ARCHIVE` and a web.archive.org link).
- **Experiments have their own rule** (the operator's global `rules/layout.md`, quoted in the
  task context): "An experiment ends when its question is answered: say so in its README, and
  delete the folder once nothing reads it (git keeps it)." Several READMEs already say "answered".
- **No test reads a doc's text.** Every `tests/` hit on a doc filename is a Lua comment (run: no
  string literal containing `docs/` in `tests/`, `.workbench/bin/` or `.claude/`). Moving a doc
  breaks no test.
- **One tool does name docs as data:** `.workbench/rag/eval.jsonl` expects
  `docs/research/foundation-admission-rule.md` (line 24), `docs/ns-performance-baseline.md`
  (lines 25, 35, 38), `docs/foundation-core.md` (line 38) and `docs/spawn-menu-design.md`
  (line 53) as search answers. Moving any of those four changes `dt rag/history eval` cases.

## 2. Candidates

Inbound counts are from the scan of all five trees; "docs" includes `ROADMAP.md`, `README.md`,
nextsoldier's docs and `.workbench/questions/`. Test and `CLAUDE.md` lines are always listed.

### 2.1 Archive: already marked superseded in the doc itself (high confidence)

| Path | Last touched | Superseded by | Inbound |
|---|---|---|---|
| `docs/game-events-v2.md` | `4144425` 2026-12-19 | `docs/net2.md` | 10: 9 docs (the other three v2 docs, `game-events.md:3`, `net2.md:7`), 1 code comment `addons/sandcastle/gamemodes/wetsands/gamemode/sh_events.lua:34` |
| `docs/game-events-v2-plan.md` | `4144425` | `docs/net2.md` | 2 docs (`game-events-v2-handoff.md:61`, `game-events-v2.md:15`) |
| `docs/game-events-v2-research.md` | `4144425` | `docs/net2.md` | 4 docs (`-handoff.md:59`, `-plan.md:9,572`, `multi-file-controllers-plan.md:126`) |
| `docs/game-events-v2-handoff.md` | `68303c8` 2026-12-06 | `docs/net2.md` | 1 doc (`game-events-v2-research.md:9`) |
| `docs/nextsoldier-behaviours-plan.md` | `4144425` | `docs/aiwar-soldier-entities-plan.md` §0 | 2 docs (`aiwar-soldier-entities-plan.md:37,1491`) |

Evidence (read): each carries the header quoted in §1. `net2.md:3-8`: "built in the Sandcastle
base gamemode ... It supersedes the game events v2 design (`docs/game-events-v2.md`, `-plan.md`,
`-research.md`, `-handoff.md`)". Code (run): `gamemodes/sandcastle/gamemode/includes/modules/net2.lua`
and `game_events.lua` exist. For the behaviours plan: the war's behaviours are in
`gamemodes/wetsands/entities/soldier/` (run: `carnage, doctrine, intention, objective, retreat,
situation, sniper, travel`), as its header says. No test or `CLAUDE.md` line names any of the five.

### 2.2 Archive: handoffs taken up (high confidence)

**`docs/nb2-debug-retire-handoff.md`** and **`docs/nb2-debug-retire-ws-nb-plan.md`** (both `4144425`).
- Claim (handoff, "You're done when"): "`git grep` over `addons/sandcastle/gamemodes/wetsands`,
  `tests/` and `addons/nextsoldier/lua` finds none of these: `features.nbdebug`, `includes/nbdebug`,
  `ws_nb_`, `NBDebugState`, `NBDebugNpcs`, `NPCMark`, `NPCPathComputed`, `WS.NpcDebugMenu`,
  `WS.NpcSelectOption`, `WS.NpcDebugAllowed`".
- Evidence (run, over exactly those three trees): no hit for any of them in code. Three comment
  remnants only: `tests/features_nbdebug_model_test.lua:1` ("it took includes.nbdebug.model's
  place") and `:564` ("The dump (ws_nb_dump)"), `tests/games_npc_nextbot_test.lua:626`
  ("ws_nb_debug BEHAVIOR"). `sv_nbdebug.lua`, `cl_nb_menu.lua` and `includes/nbdebug/` are gone;
  `NextBot2DebugMark` is raised from `includes/trait_soldier.lua:313`, `NextBot2DebugBots` answered
  in `sv_next_soldiers.lua:388` and `battle_brawlers/sv_bots.lua:37`.
- It landed in another shape than planned: the plan's `features/war_overlay` feature does not
  exist; the overlay is `gamemode/cl_war_overlay.lua` and `sh_war_overlay.lua` (the features
  tree itself is gone, sandcastle `88ecb33`). The handoff's second criterion ("`ws_aiwar_debug`
  toggles the war's overlay through `WS.Feature ("war_overlay"):Toggle (ply)`") is therefore
  not met literally and cannot be: `WS.Feature` no longer exists.
- Not done from the plan: step 8, "`docs/ns-debugging.md` names `ws_nb_select`" (still does,
  lines 39, 386, 388); step 7's test renames (`tests/features_nbdebug_*_test.lua` and
  `nbdebug_contract_test.lua` still carry the old names). Those are leftovers for the files they
  name, not reasons to keep the plan.
- Inbound: handoff 1 (`docs/research/features-census/nbdebug.md:148`); plan 7, all docs (the
  handoff `:4,117`, census `README.md:78`, `nbdebug.md:13`, `npc.md:260`,
  `wetsands-features-retirement-plan.md:271,654`). No test, no `CLAUDE.md`.
- Verdict: archive both. Confidence high.

**`docs/sandcastle-rounds-handoff.md`** (`4144425`).
- Claim: tasks "1. Audit ... 2. Bonus round in Sandcastle ... 3. Setup time in Sandcastle ...
  4. Stop and report before slice 3. Write a proposal for slice 3 into the plan doc."
- Evidence (read): `docs/wetsands-sdk-ports-plan.md:3-5`, "Built: the interim stand-apart, the
  audit, Sandcastle's bonus round and setup ... Slice 3 is proposed below", with the audit table
  at `:82-122` and the proposal at `:158`. So all four tasks were carried out.
- And the round it describes no longer exists: the handoff's "`round_manager.lua` (197 lines):
  the match is one coroutine", `OVER_TIME = 8`, `SandcastleRoundState` (run: none of
  `SandcastleRoundState`, `OVER_TIME`, `logic_sc_timer_proxy` occurs in `gamemodes/`;
  `round_manager.lua:1-4` now reads "carried out by the gameplay unit's rounds
  (gameplay_system.Rounds, gameplay/rounds.lua), whose round is TF2's whole flow (round_rules)").
- Inbound: 0.
- Verdict: archive. Confidence high.

**`docs/combat-repath-optimization.md`** (`4144425`).
- Claim: "The affected AI-war player bots plan synchronously: `BotSoldier:Steer` calls
  `ws_bot_navigator:PlanRoute`, which calls the engine's `Path:Compute` with `BotSoldier:RouteCost`
  as its cost callback." and "Instrument ... around `ws_bot_navigator:PlanRoute` and the
  `RouteCost` callback."
- Evidence: `docs/aiwar-routes-plan.md:323-324` (read): "`MeshSearch`, `EngineSearch`,
  `Navigator`, `PrepareRoutes`, `RouteCost`, `ns_bots_routes_engine` and `ws_bot_navigator` are
  deleted", then `:345` "Checkpoint 2 built (items 1 to 3), 2026-12-13". Code (run):
  `ws_bot_navigator` and `RouteCost` occur in no source file of any tree;
  `tests/nextsoldier_bot_players_test.lua:537-541` asserts `sv_next_soldiers.lua` names none of
  `ws_bot_navigator`, `BotNavigator`, `EngineCost`, `Path:Compute`;
  `entities/nextbots/player_beachbot/sv_port.lua:191-194` says the route "is asked of the engine's
  own search on the bot itself (RouteSearch: NextBot2's, priced natively by RouteSpec, under the
  budget every bot's searches share) in the war's planning time (PlanRoute), never in the look
  that asks". The handoff's subject (a synchronous search with a Lua callback a link) is gone.
- Not verified: whether the reported one-second stall itself was ever measured gone. The
  measurements nearest to it are `.workbench/experiments/long-ticks/` and
  `docs/indev-review.md:496` ("the long ticks: none is the engine follower's; three causes fixed").
- Inbound: 4. **`CLAUDE.md:42`** ("`docs/combat-repath-optimization.md` is the handoff for
  profiling and optimizing AI-war combat repaths") must be rewritten with it;
  `docs/wartactics-engine-plan.md:68`; `addons/nextsoldier/docs/PERFORMANCE.md:73,85` (permalinks
  to a fixed commit on GitHub, which survive a move).
- Verdict: archive. Confidence high.

### 2.3 Archive: plans whose work has landed, or that a later plan replaced

**`docs/multi-file-controllers-plan.md`** (`4144425`). Confidence high.
- Claim: its product is the feature loader's realm parts (`WS.FeatureParts`, `PENDING_SPLIT` in
  `tests/feature_parts_test.lua`, "Every server controller is split or under 600 lines").
- Contradicted by `docs/wetsands-features-retirement-plan.md:11-13` ("What is retired ...
  `WS.Feature`, `WS.FeatureParts`, `WS.FeatureLoaded`, `WS.FeatureLoader`") and `:570-575` ("the
  `<realm>_<part>.lua` parts and their runner ... are deleted"). Code (run): `WS.FeatureParts`,
  `WS.FeatureLoader`, `system_feature_load` occur in no source of any tree; `gamemode/features/`
  does not exist.
- Inbound: 2 docs: `ROADMAP.md:20` (item 2, "Multi-file controllers, checked in game"),
  `docs/aiwar-soldier-entities-plan.md:1747`. No test, no `CLAUDE.md`.

**`docs/foundation-simplification-plan.md`** (`4144425`; written 2026-10-10). Confidence high.
- Claim: "Status: proposed"; "3.2 Moves to a feature, as pure model files (67 modules)"; phases
  4 and 5 gated on the multi-file controllers task.
- Superseded by `docs/foundation-game-split-plan.md` (operator decisions 2026-10-22, all stages
  done) and by the code: `gamemode/foundation/` no longer exists (foundation is the addon
  `addons/foundation`), and there are no features to move models into.
- Inbound: 3 docs (`multi-file-controllers-plan.md:9,424`, `team-classes-plan.md:32`). No test,
  no `CLAUDE.md`.

**`docs/wetsands-sdk-ports-plan.md`** (`4144425`). Confidence medium-high.
- Claim (`:274-280`): "3. **Wetsands' round on `round_manager`.** Wetsands' rounds feature becomes
  a listener of Sandcastle's round ..., its state machine off." Status line: "slices 1 and 2 in part".
- Contradicted by `docs/wetsands-features-retirement-plan.md:198-200`: "**The round goes up whole**
  (the operator, 2026-12-19, in place of porting each feature into Sandcastle's round coroutine):
  Wetsands' TF2 round engine becomes Sandcastle's round", and `:218-221`: "Sandcastle's coroutine
  round is deleted ... and `round_manager` is Wetsands' delegating one, now Sandcastle's";
  `:369` "Capture: Wetsands' wins".
- Code (run): Wetsands' bindings the plan lists (`team_control_point_master`, `trigger_capture_area`,
  `team_round_timer`, `tf_gamerules`, `ws_gamerules`) are absent from
  `gamemodes/wetsands/entities/entities/`; `includes/rounds/` and `includes/capture/` are absent
  from Wetsands; `ws_gamerules` occurs nowhere; Sandcastle has `includes/round_rules/`.
- What remains live in it: the interim `gamerules/game_teamplay.lua` still exists in Wetsands
  (its comment at `:7` cites this plan), and the audit table records gaps. The features plan
  carries the rest.
- Inbound: 17: 16 docs (`wetsands-features-retirement-plan.md`, `sandcastle-rounds-handoff.md`,
  `entity-ownership-plan.md`, `sandcastle-subsystems.md`, census records), 1 code comment
  `gamemodes/wetsands/gamemode/gamerules/game_teamplay.lua:7`. No test, no `CLAUDE.md`.

**`docs/nextsoldier-vision-config-plan.md`** (`4144425`). Confidence high.
- Claim: "A step is done when all three columns are done and the opinion method it replaces is
  gone (step 6)." Row 6 (read): Rust "done `15df9a5`", Lua "done in the same change", Live
  "checked on `15df9a5`: bot players found enemies in 93 of 413 samples ... no Lua errors".
  Rows 1 to 5 likewise done and checked.
- Code (run): `LuaOpinion`, `trait Opinion`, `NativeOpinion` occur nowhere in
  `addons/nextsoldier/native`, its Lua or the gamemodes.
- Inbound: 1 doc (`beachbot-components-plan.md:53`). No test, no `CLAUDE.md`.

**`docs/survivorbot-adoption-plan.md`** (`410b24d` 2026-12-18). Confidence medium-high.
- Claim: the status table, all eight rows "done" (two with a tail: row 4 "orphan ownership awaits
  a host with squads", row 8 "the slot's place in GMod's vtable awaits the live probe").
- Code (run): `nextbot2/body/area_exposure.lua`, `nextsoldier/behavior/pace.lua`, `danger.lua`,
  `group_identity.lua`, `nextbot2/locomotion/retreat_search.lua`, `native/src/nb_vision/closest.rs`
  and `known.rs` all exist.
- Not verified: row 8's `IsHindrance` slot and the two tails. A "Smaller, unplanned" section
  (`:148`) lists ideas not taken; they are not steps.
- Inbound: 0.

**`docs/nextlegs-war-bots-plan.md`** (`4144425`). Confidence medium (the plan has no status line;
judged from code alone).
- Claim: six changes: `retreat_search`, the legs answering `OnStuck`/`OnMoveToFailure`
  (`LegsRepath`), drawn timers (`TIMER_SPREAD`), `LegsRetreat`, the war's bot implementing the
  port (`LegsThreat`, `LegsWayFrom`), a mesh port.
- Code (run): `LegsRetreat`, `LegsRepath`, `LegsWayFrom`, `LegsThreat` each occur in 3 source
  files, `TIMER_SPREAD` in 2, `PlanRetreat` in 2, `RETREAT_UNSEEN` in 1; the bot's port is
  `entities/nextbots/player_beachbot/sv_legs.lua` (the plan's `battle_brawlers/sv_bot_legs.lua`).
  `survivorbot-adoption-plan.md` row 7 cites it as done.
- Not verified: behaviour of each item; only that its named pieces exist.
- Inbound: 3 docs (`indev-review.md:828`, `nextsoldier-engine-behaviors.md:208`,
  `survivorbot-adoption-plan.md:26`). No test, no `CLAUDE.md`.

**`docs/base-nextsoldier-plan.md`** (`4144425`). Confidence medium-high.
- Claim: "**Status: implementation in progress.** `nextsoldier.base` and `base_nextsoldier` are
  implemented"; the contract "`nextsoldier.base` (seven components ...), the in-game check
  `ns_base_contract`, and `drg_interface.py check`"; slice 8 "DrGBase leaves the server's mounts".
- Contradicted by code (run): `nextsoldier.base` occurs in no source file; `ns_base_contract` and
  `drg_interface` occur only in this doc and `addons/nextsoldier/docs/lua-audit.md`;
  `.workbench/gmod.toml` has no DrGBase mount. The base is `base_nextbot2` with `base_nextsoldier`
  on it (`addons/nextsoldier/lua/entities/`), described by
  `addons/nextsoldier/docs/nextbot2-split-plan.md` and `CLAUDE.md`'s nextbot2 index.
- Inbound: 1 code comment, `addons/nextsoldier/lua/entities/base_nextsoldier/shared.lua:1`.

**`docs/ns-split.md`** (`4144425`). Confidence medium-high.
- Claim: "**Status: plan, for the operator's approval. Nothing below is built.**"; its module map
  sends `aiwar/orders.lua` to `ns/orders.lua`, splits the controller into "`features/ns/sv.lua`"
  and "`battle_brawlers/sv.lua`", and renames `ws_aiwar_debug` to `ns_overlay_toggle`.
- Contradicted: the split exists, in another shape. `CLAUDE.md:392` itself cites this doc for
  "two libraries in one addon ... which run without the war's tactics engine";
  `addons/nextsoldier/lua/{nextbot2,nextsoldier}` and `addons/wartactics/` exist;
  `tests/addons_nextsoldier_test.lua` holds the separation. None of the plan's destinations
  exists (run: no `aiwar/doctrine`, no `features/`, and `ns_overlay_toggle`, `ns_soldiers_print`,
  `ns_soldier_trace`, `ns_stack_debug` occur nowhere; `ws_aiwar_report`/`ws_aiwar_trace` remain).
- Inbound: 6. **`CLAUDE.md:392`**; `ROADMAP.md:50` (item 7, still unchecked); `docs/ns-debugging.md:13`;
  `addons/nextsoldier/README.md:20`; 2 code comments, `battle_brawlers/inspect.lua:9` and `overlay_parts.lua:6`.

**`docs/aiwar-routes-plan.md`** (`4144425`). Confidence medium.
- Claim (status): "Checkpoint 1 is built and checked live; checkpoint 2 is built (items 1 to 3),
  its live check next." and §5's D3, bot players on the engine's `PathFollower`.
- Evidence: `docs/indev-review.md:407` "the war's bots follow by the engine's `PathFollower` by
  default" and `:276` "bot players need the binary; the Lua follower is deleted" (read). Code (run):
  `path_delegate` and `nav_route` are absent from `addons/nextsoldier/lua` (its `nextbot2/locomotion/`
  holds `clearance, flight, move, retreat_search, straight_walk`); `ns_bots_follow_engine` occurs
  in one experiment script only.
- Not verified: that item 4 of checkpoint 2 ("Live check, NPCs and then bots") was recorded as
  such; the indev-review entries of 12-14 to 12-16 are live runs of the bots on the result, which
  I take as covering it (inferred).
- Inbound: 14, all docs (`indev-review.md` ×4, `vfs-plan.md`, `aiwar-soldier-entities-plan.md`,
  two experiment READMEs, nextsoldier docs). No test, no `CLAUDE.md`.

**`docs/aiwar-components-plan.md`** (`4144425`). Confidence medium.
- Claim: "Slices 1 and 2 done." Slices 3 to 5: `PlayerLocomotion` in Rust, "`PathFollower` drives
  the bot players", the head on `IBody`.
- Evidence: its own later heading "Key presses as standing orders (slices 3 and 5, as built)"
  (read); slice 4 is the routes plan's D3, landed as above. So the status line understates.
- Not verified: slice 5's "`player_body.lua`'s key path retired" (`nextbot2/body/player_body.lua`
  still exists; I did not read whether the key path within it is gone).
- Inbound: 2 docs (`aiwar-soldier-entities-plan.md:45,367`).

**`docs/incursion-native-plan.md`** (`4144425`). Confidence medium-high on "executed"; the cost
is its inbound links.
- Claim ("Done"): "Steps 1 to 4 (2026-10-30) ... Step 5: the rooms overlay ...". Step 6: "Lanes on
  the spanning tree: a later plan." "Open" lists two wishes, not steps.
- Code (run): `addons/foundation/native/src/paths.rs`; `foundation/graph/paths.lua:24` the refusing
  stub; `wartactics/{incursion,classes,ambush}.lua`; `battle_brawlers/sv_classes.lua`.
- Inbound: 6. **`CLAUDE.md:306`** (`graph.paths` row) and **`CLAUDE.md:630`** (`incursion` row);
  code comments `battle_brawlers/sv_classes.lua:3`, `wartactics/ambush.lua:1`, `classes.lua:1`,
  `incursion.lua:1`.

**`docs/foundation-game-split-plan.md`** (`4144425`). Confidence high on "executed", medium on
"archive" because 26 references treat it as the description of the split.
- Claim ("Status"): "Stage 1: done. Stage 2: done ... Stage 3: done ... Evacuation (decision 10):
  done ... PENDING is empty. Renames (decision 11): done." Its "Before merging into main" steps
  name `.workbench/bin/foundation_rename.py`, which does not exist in `.workbench/bin/` (run).
- Its own layout is stale again since: it places feature models at `includes/<feature>/model.lua`
  and debug models in `includes/nbdebug`, both gone.
- Inbound: 26. **`CLAUDE.md:25`** and **`CLAUDE.md:387`**; test comments
  `tests/foundation_index_test.lua:6` and `tests/foundation_layers_test.lua:89`; 21 code comments:
  every `sh_index.lua` of foundation (13 files, line 2 or 3), `foundation/sh_init.lua:8`,
  Wetsands' five `includes/**/sh_init.lua`, `shared_loader.lua:6`, `wartactics/sh_init.lua:7`;
  1 doc.

**`docs/vfs-plan.md`** (`4144425`). Confidence medium.
- Claim: "Status: approved 2026-12-13 and built, LuaJIT-tested, not yet checked on the server".
- Code (run): `addons/vfs/` has `addon.json` and `lua/`; `CLAUDE.md`'s "vfs index" restates the API.
- Not verified: whether the server check was ever made (no record found in `indev-review.md`).
- Inbound: 1, **`CLAUDE.md:23`** ("no loader finds its modules by it (`docs/vfs-plan.md`)").

**`docs/pass2-contract.md`** (`68303c8`), **`docs/pass3-halloween.md`**, **`docs/pass4-koth-cp.md`**
(`4144425`), and **`docs/payload-census.txt`**. Confidence medium.
- Claim: each is the working contract of a finished pass ("Pass 2 brings the entities to roughly
  75% of TF2's behaviour ... Four agents work in parallel, each in its own git worktree"; pass 4
  "turns the always-loaded round and control point code into lazily-loaded features with
  foundation models behind them ... `WS.Feature`"). `foundation-simplification-plan.md:487` already
  calls pass 3 "historical".
- Contradicted in structure: the feature model pass 4 built is retired (§2.3 above); the round
  and capture code moved to Sandcastle.
- Not verified: each pass's acceptance list against the game; judged from the passes' products
  being long since reworked, not from a checklist.
- Inbound: pass2 3 docs; pass3 9 (4 docs; `.workbench/experiments/ingame/ingame/checks/{bosses,load,skeletons,spells}.lua`
  line 1 or 2; `gamemodes/wetsands/entities/entities/eyeball_boss/model.lua:23`); pass4 9 (2 docs;
  five ingame checks, `ingame_tests.py:112`; test comment **`tests/rounds_modes_test.lua:151`**,
  "docs/pass4-koth-cp.md, section 2.4"); `payload-census.txt` 1 (`pass2-contract.md:118`).

**`docs/team-classes-plan.md`** (`fd8acfd` 2026-12-24). Confidence medium.
- Its header already says "kept as the history of the mechanism" and names
  `docs/universes-plan.md` as the current design. Its status line "Nothing below is built" is
  false: `gamemodes/sandcastle/gamemode/team_class/{hl2,cstrike,blackmesa}.lua` and
  `gamerules/game_team_class.lua` exist (run).
- Against archiving now: the superseding design is itself "proposed, 2026-12-24 ... Nothing below
  is built", so this is still the only description of the mechanism the code runs.
- Inbound: 2 (`docs/universes-plan.md:180`, and its copy in
  `.workbench/questions/2026-12-24-do-tf2-s-player-models-carry/evidence/01-universes-plan.md:180`,
  which the `discourse` command owns).

**`docs/foundation-core-survey.md`** (`4144425`). Confidence medium-low.
- Claim ("Status, 2026-10-27"): "The work is tracked in epic #12 ... The paths below are from
  before the foundation/games split"; the table marks each finding built or decided against.
  `ROADMAP.md:58` : "The survey's listed items are done."
- Remaining: its "Still hand-rolled" section lists sites by pre-split paths.
- Not verified: epic #12's state (not opened).
- Inbound: 2 docs (`ROADMAP.md:55`, `docs/foundation-core.md:49`).

**`docs/aiwar-koth-cp.md`** (`4144425`). Confidence medium-low: executed, but still used as a spec.
- Claim: "Today the AI War refuses any map without a payload cart"; work packages creating
  `G/foundation/aiwar/scenario/control_points.lua`, `koth.lua`, `hunt.lua`.
- Code (run): `battle_brawlers/scenario/{control_points,koth,payload,...}.lua` and
  `wartactics/hunt.lua` exist; the plan's paths do not.
- Inbound: 14. Test comments **`tests/aiwar_controller_test.lua:1,39,1665`** and
  **`tests/fake_points.lua:3`** cite its §2.4, §2.10 and §3 for constants; code comments in
  `battle_brawlers/scenario/control_points.lua:6`, `koth.lua:80`, `sv_field.lua:64,214,342`;
  ingame checks. Those comments lean on its section numbers.

### 2.4 Rewrite in place (not archive)

| Path | Last touched | The stale claim (quoted) | What contradicts it | Confidence | Inbound of note |
|---|---|---|---|---|---|
| `docs/game-events.md` | `4144425` | "**Being replaced:** `docs/game-events-v2.md` is the agreed target"; "`gamemode/foundation/events.lua` (`foundation.events`)" | `net2.md:3-10` (v2 superseded; `WS.Events` rides net2); the model is `gamemode/includes/system/events.lua` (run) | high | `CLAUDE.md:83`; `sh_events.lua:1` |
| `docs/spawn-menu-design.md` | `4144425` | "Status: design only. Nothing here is implemented." (line 3) | its own line 1129: "**Status (2026-10-16): built on main, 29e5087..df05628**" | high | test comment `tests/games_gameplay_handicap_test.lua:1`; `rag/eval.jsonl:53` |
| `docs/ns-debugging.md` | `4144425` | "`ws_nb_debug PATH\|COST\|BEHAVIOR\|NAV`" (39), "`ws_nb_select <entity index>`" (386), "until the split in `docs/ns-split.md`" (13) | `ws_nb_*` occurs in no source (§2.2) | high | 2 code, 4 docs |
| `docs/foundation-core.md` | `68303c8` | "Core is split into `structs/`, `parsers/`, `math/`, `meta/`"; "`foundation.pathfinder.astar`"; "`foundation.wartactics`"; "decide which to back natively" | `addons/foundation/lua/foundation/` has `analysis cache core encoding file generator graph list math timer tree world` (run); `native-foundation-plan.md:200` "All of it is done" | medium (heavy rewrite; its "Taken from GLib" section is the only home of that record) | **`CLAUDE.md:386`**; `rag/eval.jsonl:38` |
| `docs/native-foundation-plan.md` | `4144425` | "Two crates, two DLLs ... `native/foundation` ... `native/wetsands`" | one crate, `addons/foundation/native` (`Cargo.toml`, `src/meshsearch`, run); its "Order" ends "All of it is done". Executed as a plan, but `CLAUDE.md` points to it for the standing twin rule | medium | **`CLAUDE.md:41,308,655`**; `ROADMAP.md:62`; code `foundation/core/namespace.lua:13`, `foundation/sh_init.lua:32`, `native/src/bind/mod.rs:113` |
| `docs/aiwar-bots.md` | `4144425` | "The DrGBase soldiers stay: the war's NPCs fill the slots the bots leave." | no DrGBase mount in `.workbench/gmod.toml` (run); the NPC body is `npc_nextsoldier` on `base_nextsoldier` | medium | `CLAUDE.md:632`; `ROADMAP.md:36` |
| `docs/aiwar-soldier-entities-plan.md` | `4144425` | status: 5b "its live check ... is the operator's to run" | slices 1 to 5 built by its own status; not archived here because `CLAUDE.md:27,34,35` cite its sections as the description of `entities/soldier/` and the director, and `beachbot-components-plan.md` builds on it | low | **`CLAUDE.md:27,34,35`** |
| `ROADMAP.md` | `68303c8` | item 2 "Multi-file controllers, checked in game"; item 7 "Split NextSoldier from the AI war ... [ ] A soldier that runs without the tactics engine"; item 4 "matching the DrGBase soldiers they replace" | §2.3 above; `tests/addons_nextsoldier_test.lua`; names `docs/design-language.md`, which does not exist (run) | high | `README.md` links it |
| `README.md` | `68303c8` | "`cargo build --release` in `native/foundation` and `native/wetsands`"; "The native modules are optional" | crate is `addons/foundation/native`; `indev-review.md:276` "bot players need the binary" | medium | — |

### 2.5 Keep: plans partly executed, or not started and still wanted

| Path | Why keep | What remains |
|---|---|---|
| `docs/wetsands-features-retirement-plan.md` | status: "waves 0 to 2b done ... waves 3 and 4 ... next"; the live plan of this merge | waves 3 to 5, and every section marked "unchecked" |
| `docs/beachbot-components-plan.md` | "Step 0 is done; nothing else is built" (run: `npc_beach_combatant` occurs nowhere; `player_beachbot/` has no `vision.lua` or `body.lua`) | steps 1 to 17 |
| `docs/universes-plan.md` | proposed 2026-12-24 | all of it |
| `docs/mvm-plan.md` | "slices 1 to 3 are built ... Slice 4 is sketched" | slice 4 |
| `docs/navgenplus-obstacles-plan.md` | "phase 1 under way"; `navgenplus.obstruction` exists (run) | rest of phase 1, phase 2 (gated) |
| `docs/weapon-balance-plan.md` | "Phase 1 has shipped; phases 2 and 3 are planned" (run: no `weapon_ws_jarate`) | phases 2, 3 |
| `docs/engineers-plan.md` | no `engineer` model, mission or nav sidecar in code (run: `DefenseEngineer`, `sv_engineer`, `tf_attributes` absent). Its §1 "TF2 buildings: None" is stale: `obj_sentrygun`, `obj_dispenser`, `obj_teleporter` exist | steps 1, 2, 4 to 6 |
| `docs/director-plan.md` | "paused (2026-10-27) ... Nothing below is built" (run: no pacing symbols) | all; the operator's call whether it is still wanted |
| `docs/entity-ownership-plan.md` | "proposed ... Nothing below is built"; `tests/entity_ownership_test.lua:15,18` has `CONVERTED = {}` and `RETIRED = {}` (read). Its §3.8 defers to the SDK-ports plan, now superseded | all; test comment `tests/entity_ownership_test.lua:1` cites it |
| `docs/places-plan.md`, `docs/special-missions-plan.md`, `docs/squad-missions-plan.md` | each partly built (rooms, intel, classes, incursion, missions exist in `wartactics/`); remaining steps not verified one by one | NOT VERIFIED step by step. Cited by tests' comments (`tests/aiwar_soldier_behaviors_test.lua:821,993`, `wartactics_intel_test.lua:2`, `wartactics_mission_test.lua:258`) and `CLAUDE.md:629` |
| `docs/wartactics-engine-plan.md` | a handoff of 2026-11-11 whose §4 is mostly done, §5 "Nothing ... is built", §6b "planned, not built" | NOT VERIFIED section by section |
| `docs/aiwar-command.md` | phases 1 to 3 "Built as", 4 to 7 not marked; cited 33 times as the design of the tree (10 code comments) | phases 4 to 7 NOT VERIFIED; its opening ("`foundation.aiwar` gives each soldier a role") is stale wording |
| `docs/aiwar-sniper-plan.md` | has "Status (2026-12-06)" with a "Not done" list | that list |
| `docs/hostage-rescue-plan.md` | has "Built" and "Open" sections | "Open"; its "feature folder" wording is stale |
| `docs/team-theming-plan.md` | "built through Phase 2 ... see Status for what remains, which needs the game" | Phase 3 in game |
| `docs/research/features-census/` (README + 28 records) | the census the retirement plan "acts on"; describes features that no longer exist as features | archive together with the retirement plan when it closes, not before |
| `docs/indev-review.md` | the review log of `indev` over `main`, newest entry 2026-12-22 | **becomes history the moment this PR merges**; then archive, or carry on as the next branch's log. Inbound: `.claude/skills/dedicated-server/SKILL.md:74` ("`docs/indev-review.md`, "linux64 follows paths", has the patch"), 16 docs |

### 2.6 Experiments whose question is answered (`.workbench/experiments/*/README.md`)

By the layout rule these are deleted, not archived, "once nothing reads it".

| Experiment | README status (quoted) | Last touched | Who still reads it | Verdict | Confidence |
|---|---|---|---|---|---|
| `routes` | "closed 2026-12-13, unanswered by these scripts, which no longer run" | `c77dfe1` 12-13 | `indev-review.md:975`; `addons/nextsoldier/docs/layout-and-debugger-plan.md:704`; census `npc.md:58,117` | delete | high |
| `clearance-native` | "answered 2026-12-16: the same, every one, and ten times faster. The Lua measurer is gone" | `c7af450` 12-16 | `indev-review.md:69` (records that `compare.lua` calls a deleted function), `:191` | delete | high |
| `nav-seeds` | "Status: answered. The fix is sandcastle 24dd58c." | `68303c8` | none found | delete | high |
| `rounds-six-bisect` | "Status: answered." | `eb80408` 12-13 | none found | delete | high |
| `blockers-out` | "**Answered (2026-12-16), the traces:** no. ... **Answered, what Lua is told:** ..." | `325955c` 12-16 | `indev-review.md:157` | delete | high |
| `bot-player-pathfollower` | "answered 2026-12-14: yes, with conditions; closed the same day"; "No longer runnable as written"; but "`walker_routes.lua` still runs" | `4144425` | `indev-review.md:694`; `aiwar-routes-plan.md:405`; census `npc.md:118` | delete all but `walker_routes.lua`, or keep | medium |
| `navgenplus-obstacle-api` | "Status: answered (2026-12-05; nav blockers 2026-12-06)" | `4144425` | `docs/navgenplus-obstacles-plan.md:318` (a live plan cites its probes) | keep until phase 1 ends | medium |
| `follower-gaps` | "answered 2026-12-15"; "`--follow 1` still run, and are what the deletion was checked with" | `d22f280` 12-18 | `indev-review.md:409`; `aiwar-routes-plan.md:519`; `beachbot-components-plan.md:213,406` (a live plan names its scripts to change) | keep | medium |
| `long-ticks` | "answered 2026-12-15, but for one thing" (the loaded machine's long ticks) | `032193c` 12-18 | `indev-review.md:498`; `beachbot-components-plan.md:213` | keep (one thing open) | medium |
| `devtools-audit` | "answered; kept until the cleanup it ordered is done, then deleted" | `68303c8` | none found | keep until the cleanup; NOT VERIFIED whether the cleanup is done | low |
| `dustbowl-stage2` | "open; likely answered, so close it when you agree" | `68303c8` | none found | the operator's call | low |
| `ingame` | "open. The dev workbench ... replaced it for day-to-day checks; close it, or move its checks into the workbench, when the roadmap item is settled" | `68303c8` | `ROADMAP.md` item 2; its checks cite `pass3`, `pass4`, `aiwar-koth-cp` docs | the operator's call; tied to the pass docs above | low |
| `vbsp-build` | "Status: answered, yes" | `68303c8` | `dev-nb2-lake/README.md` step 1 uses its vbsp | keep (a tool in use) | medium |

Open by their own word, left alone: `aiwar-bench`, `dev-3house`, `dev-nb2-lake`,
`foundation-bench`, `hostage-survey`, `ns-bench`, `popfile-corpus`, `stranding-ab`.

## 3. Examined and judged current (one line each)

- `docs/net2.md`: status "built in the Sandcastle base gamemode"; `net2.lua`, `game_events.lua` present.
- `docs/sandcastle-game-utilities.md`: written 2026-12-22 against the code, says so ("Unchecked").
- `docs/sandcastle-subsystems.md`: the 2026-12-18 decisions the retirement plan points to.
- `docs/nextsoldier-engine-behaviors.md`: reference for the engine binding; cited 20 times. Its framing ("what stands between that and soldiers running on it") reads older than the code; not checked line by line.
- `docs/ns-response-rules.md`: describes the addon's response rules; paths exist (`CLAUDE.md:21` cites it).
- `docs/ns-performance-baseline.md`: a dated measurement (2026-10-16), kept as a record; three RAG eval cases expect it.
- `docs/prediction.md`: reference on GMod's prediction; NOT VERIFIED against code beyond its one inbound code comment.
- `docs/server-logging.md`: `WS.Logger` and `con_spew` exist in `gamemode/logging.lua:30,60`; its list of subsystems NOT VERIFIED.
- `docs/vendor.md`: the vendored files listed exist; two stale path strings ("`Features.CLIENT_DIRS`", "`.workbench/bin/check_lua.sh`"), a sentence each; 19 code comments cite it.
- `docs/research/foundation-admission-rule.md`: the admission rule `CLAUDE.md:42` and `tests/foundation_layers_test.lua:2,106` point to.
- `docs/research/navmesh-hole-repair.md`: research behind `navgenplus.holes` (`CLAUDE.md:569`).
- `docs/research/places-prior-art.md`: research for `places-plan.md`.
- `docs/research/bot-surfing.md`: "researched, nothing built (2026-12-03)".
- `.workbench/README.md`: generated index; every experiment folder is listed and every `bin/` path it names exists (run). `dt devtools/index --check` itself was not run.
- `addons/navgenplus/`, `addons/vfs/`, `addons/sandcastle_dev/`: no `.md` file in any of them (run); nothing to judge.

## 4. Not covered

- `docs/research/features-census/*.md`: the 28 records were not read one by one; judged as a set from the README and the plan.
- Step-by-step verification of `places-plan`, `special-missions-plan`, `squad-missions-plan`, `wartactics-engine-plan`, `aiwar-command`, `aiwar-sniper-plan`, `hostage-rescue-plan`, `team-theming-plan`, `mvm-plan`: only their status wording and a few symbols.
- `docs/prediction.md`, `docs/ns-response-rules.md`, `docs/nextsoldier-engine-behaviors.md`, `docs/net2.md`: not read in full.
- `.workbench/questions/` (the discourse records) and `.workbench/artifacts/`: out of the stated scope; not examined beyond inbound hits.
- nextsoldier's own docs: another researcher's.
- Nothing was run in the game, in LuaJIT or through `check_lua.sh`; `dt rag/history` was not used.
- `CLAUDE.md` on `indev` is itself stale in places this report touches (it still describes
  `gamemode/features/<feature>/`; the indev copy was read only where a doc is cited). That is a
  rewrite of `CLAUDE.md`, outside this question.

## 5. What remains unknown, and what would settle it

1. **Archive by moving, or by header?** The repo's practice is a header and the file left in
   place; no `docs/archive/` exists. Which the PR proposes is a decision for the architect and
   the PROMPTER. Moving costs: the `CLAUDE.md` lines listed (23, 25, 42, 306, 387, 392, 630 for
   the archive set), about 35 code comments across four submodules (each its own repository and
   commit), and the four RAG eval cases if any of those four docs moves.
2. **Whether the one-second repath stall is gone** (for `combat-repath-optimization.md`): a
   profile of a live 8v8 after `Path.ComputeBudgeted` would settle it; the handoff's method no
   longer applies either way.
3. **`team-classes-plan.md`**: archive now on its own header, or when universes phase 1 lands.
4. **`indev-review.md` after the merge**: archive, or continue.
5. **`vfs-plan.md`'s server check** and **`aiwar-routes-plan.md` checkpoint 2 item 4**: a line in
   `indev-review.md` saying each was run would move both from medium to high.
