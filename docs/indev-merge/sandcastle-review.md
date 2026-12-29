# sandcastle: indev (6513b7e) into main (9200a47), review

Reviewed 2026-12-24 by the architect. Read from the worktree of `origin/indev` and the diff
`origin/main...origin/indev`: 106 commits, 578 files, +23,215/−26,872. main is 0 ahead, so the
merge is a fast-forward. Nothing was pushed, committed or changed in product code.

## Verdict

**Merge with named conditions.** The code is consistent with itself and with the other four
repos' `indev`, and the suites that cover it pass. What stands between it and main is not a
defect I can fix a line for: it is four decisions only the PROMPTER can make, and a branch whose
own notes say half of it has never run.

Conditions:

1. **All five repos move together.** sandcastle `indev` does not run against foundation,
   nextsoldier or wartactics `main` (below, "Cross-repo ordering"). Fast-forward only: a squash or
   rebase of sandcastle leaves jaycemod's pin (6513b7e) naming a commit no branch holds.
2. **The PROMPTER answers `indev-sandcastle-foundation`**: Sandcastle now needs the foundation
   addon to load its rounds. Either that is intended (then say so), or it is a defect to fix first.
3. **The PROMPTER answers `indev-jaycemod-unplayed`** (the jaycemod architect's record): no client
   has run any `cl_` file since the controllers were retired, Sandcastle alone has never been
   booted, and MvM, defusal, hostages, the bosses and spells have not been played.
4. **The PROMPTER answers `indev-sandcastle-pr14`** before main moves under PR #14.
5. **Someone owns the list in `indev-sandcastle-derived`** for Club Random.

If 2 is answered "Sandcastle must stand without foundation", the verdict is **do not merge** until
the twelve reads are dealt with.

## 1. What the branch changes

Four themes, in the order the history has them.

**The war's soldier leaves the feature folder (12-13, 16 commits).** `features/aiwar/nextsoldier/`'s
2,322-line `behaviors.lua` becomes eight files of Wetsands' `entities/soldier/`. The war's
orchestrator becomes a library, `war_director`, later renamed `battle_brawlers`, which every caller
reaches it through. The bot's half of the soldier port moves into its class's folder; each body
makes and ends its own enlistment. Route searches read `graph.meshsearch`, foundation's new name
for `wetsands.navsearch` (aa6288a).

**Bot players on the engine's follower, and following NextSoldier's renames (12-14 to 12-18, about
35 commits).** The war's bots follow paths by the engine's `PathFollower`, first behind a switch,
then by default, then alone (7dbfc57): the Lua follower is gone and a server without NextBot2's
binary makes no bot player. Hull clearance is asked of the binary (b79057c). Class models are read
one a turn after the world is up. Then a long run of commits that only track nextsoldier:
renamed behaviour, locomotion, vision and body methods, `nav_notes`, `nextbot2.vision`,
`nextbot2.npc.Iterator`, `nextbot2.engine.CreateBotPlayer`, and `ws_bot_soldier` becoming
`player_beachbot` on `player_nextsoldier`.

**Wetsands' feature model retired; the gameplay moves up into Sandcastle (12-18 to 12-19, about 40
commits).** The feature loader (`includes/system/features.lua`, `WS.Feature`) is deleted with the
`nodegraph`, `system` and `combat` features. Then, feature by feature, what was Wetsands' becomes
Sandcastle's: conditions, attributes, hazards, the blast, the round rules, limits and timer, the
TF2 HUD, arena, KOTH, the wheel, holiday, tag, the graveyard, capture, flag, MvM, payload, defuse,
the editors and the builder. Sandcastle's own earlier round and capture entities
(`logic_sc_control_point`, `logic_sc_roundrules`, `logic_sc_timer_proxy`) are deleted: Wetsands'
implementation won. Green, yellow and grey teams are added. Several of these commits say
"unchecked" in their own messages (1ba4c6a, 6373a64, 3eee0b1).

**The controllers retired; the gameplay unit (12-22, 4 commits).** 88ecb33 removes every library's
realm root and `Controller`, and puts what ran the game into one global, `gameplay_system`, whose
parts are added by hand-written lines, ticked from `GM:Think`, and hear gamemode hooks by
`gameplay_system.Hook`, which patches the gamemode's own function. Its message: "Unchecked: held to
`luajit -bl` and the formatter alone, not run in the game or under a test. The tests are left
stale." 436ee4e adds `round_manager` and `game_manager` utilities ("Unchecked: not run in the
game"). 7585e61 fixes what the first server boot hit. 6513b7e fixes what a read-through found:
Sandcastle read Wetsands' `world.snapshot` in seven libraries, and four client-side errors.

## 2. The 26,872 deleted lines

| | Files | Lines |
|---|---|---|
| Deleted files (git's default rename detection) | 85 | 16,165 |
| Removed inside renamed files | 235 | 2,596 |
| Removed inside modified files | 155 | 8,111 |
| **Total** | | **26,872** |

At 15% rename detection, 22 of the 85 "deleted" files pair with a rewrite elsewhere, leaving 63
files and 10,163 lines with no counterpart. I matched every non-comment line of those 63 files, and
every removed line of the rewritten ones, against all `.lua`, `.rs`, `.py`, `.md` of the five
`indev` trees (`.workbench/experiments/indev-sandcastle-deletions/`).

Of the 5,242 code lines in the 63 files, 3,769 exist verbatim on `indev`:

- **3,118 elsewhere in sandcastle**: Wetsands' `features/` moved up into Sandcastle's `includes/`,
  `gameplay/` and `cl_` glue (rounds, capture, the TF2 HUD, blockers).
- **604 in nextsoldier**: `features/nbdebug/model.lua` (364 of 422), `nbdebug/sv.lua` (145),
  `cl_marks.lua`, `aiwar/nextsoldier/threats.lua`, `cl_nb_menu.lua`. It is NextBot2's debug layer.
- **47 in jaycemod and foundation.**
- **Nothing went to wartactics, `addons/navgenplus` or `addons/vfs`.**

**Gone with no home**, each by the branch's stated intent:

1. **The nodegraph feature**: `features/nodegraph/sv.lua` (561 lines) and `sh_nodegraph.lua` (116),
   deleted in 79472bb. It made an HL2 AI node graph from the nav mesh and wrote the `.ain`. Nothing
   on the five trees writes a `.ain` any more; `nextbot2/locomotion/flight.lua:44` only reads one.
   So `nextbot_cscanner` has air routes only on a map whose `.ain` already exists.
2. **Sandcastle's own round and capture stack**: `logic_sc_control_point.lua` (321),
   `logic_sc_roundrules.lua` (220), `logic_sc_timer_proxy.lua` (45), and the old bodies of
   `round_manager.lua`, `team_round_timer.lua`, `trigger_capture_area.lua`, `sc_gamerules.lua` and
   `team_control_point_master.lua` (about 1,250 removed lines). Replaced, not moved.
3. **The feature loader and every controller root**: `includes/system/features.lua` (273) and the
   `features/*/sv.lua`, `cl.lua` roots.
4. **What was left of Wetsands' NextBot debug controller** once its model went to nextsoldier:
   116 code lines of `nbdebug/sv.lua`, `cl_nb_menu.lua`'s `OverlayMenu`, `sv_nbdebug.lua`.

Checked and **not** lost: `ws_gamerules.lua`'s 21 `Input*` methods (TF2 maps fire these at
`tf_gamerules`) are a table in `gameplay/rounds_gamerules.lua:255-279`.

Limits of the method: a rewritten line counts as gone, so the 1,473 unmatched lines overstate the
loss; behaviour was not compared.

## 3. Merge-blocking risks

### A. Sandcastle needs foundation now (decision needed)

main's Sandcastle read no foundation global unguarded. indev reads them in eight libraries:

- `includes/round_rules.lua:22,24,456` (`generator.state_machine`, `core.class`, `math.scalar`)
- `includes/round_rules/timer.lua:15`, `includes/match_start.lua:42` (`generator.state_machine`)
- `includes/wheel/model.lua:47` (`core.class`)
- `includes/capture/master.lua:18`, `includes/capture/model.lua:35` (`list.select`)
- `includes/payload/model.lua:4`, `includes/hostage/hud.lua:8-9`, `includes/mvm/model.lua:17`
  (`math.scalar`, `math.geometry`)

The rounds are not lazy: `gameplay/rounds.lua:615` hooks `InitPostEntity` on every map, calls
`Controller:SetUpMap ()`, whose `__index` runs `Begin ()`, which includes `round_rules`
(`rounds.lua:70`). Run under plain LuaJIT, `match_start.lua` dies with "attempt to index global
'generator' (a nil value)". So a server with Sandcastle and no foundation addon errors on every
map.

jaycemod's `CLAUDE.md` on indev still describes Sandcastle as "No foundation and no Wetsands
library"; `includes/modules/keyvalues.lua:4` says "Sandcastle stands on no foundation". Whether
the code or the sentence is right is the PROMPTER's call: `indev-sandcastle-foundation`.

### B. The stated invariant holds by its letter, not its spirit

`tests/ws_sandcastle_stands_alone_test.lua` passes, and my own scan agrees: no `WS`, no
`gameplay.`/`npc.`/`system.` namespace, no `"games.*"` module name anywhere in
`gamemodes/sandcastle`. But the test's five patterns do not see:

- foundation globals (risk A). The same blind spot let seven reads of Wetsands' `world.snapshot`
  through until 6513b7e found them by reading.
- Wetsands-only entity classes named by string: `hostage_entity` (`gameplay/hostage.lua:35`,
  `includes/builder/model.lua:39`), `tf_spell_pickup` and `tf_halloween_gift_pickup`
  (`gameplay/holiday.lua:7-8`), `ws_proxy` (`editor_actions.lua:27`, `gameplay/payload.lua:143`),
  `ws_projectile` (`entities/entities/base_hazard_bomb/init.lua:9`). On Sandcastle alone these
  features are inert or create nothing.

### C. Root modules: by hand, holds

Every root file of both gamemodes is loaded by a written line; `tests/ws_root_modules_test.lua`
passes. Both gameplay units add their parts by hand (`sandcastle/gamemode/gameplay/init.lua:129-159`,
`wetsands/gamemode/gameplay/init.lua:19-23`). Of 600 literal `include`/`AddCSLuaFile` calls, three
do not resolve in the tree, all as on main (`gui/IconEditor.lua` twice by case, GMod's
`drive/drive_sandbox.lua`). The one `file.Find` in a root loader (`wetsands/gamemode/init.lua:23`)
sends client files and includes nothing; it is on main too.

### D. What a derived gamemode depended on changed shape

Removed from Sandcastle's own tree between main and indev:

- `GM:RoundThink`, `GM:GetRoundEnd`, `GM:PaintRound`, `GM:EnsureGamerules`, `GM:RoundWinAnnounce`
- hooks `OnRoundStateChanged`, `MatchEnd`, `ControlPointOwnerChanged`, `ControlPointSetOwner`,
  `ControlPointCaptureEnd`, `ControlPointCaptureInterrupted`, `RoundTimerTimeAdded`,
  `RoundWinAnnounce`
- `round_manager.Think`
- entities `logic_sc_control_point`, `logic_sc_roundrules`, `logic_sc_timer_proxy`
- convars `mp_waitingforplayers_time`, `_cancel`, `_restart`

Added: 34 hook events, 8 `GM` methods, 32 entity classes, three teams. Nothing in sandcastle,
jaycemod's addons and tests, nextsoldier, wartactics, cstrike_weapons, teamtint or model_viewer
still reads a removed name. Club Random is named twice in the branch's notes as possibly affected
and is not on this machine: `indev-sandcastle-derived`.

### E. Declared unchecked by the branch itself

From `docs/indev-review.md` (jaycemod indev), 2026-12-22: "Still not checked by anyone: a client.
... none of the `cl_` files has drawn a frame since the move. Sandcastle alone has not been booted.
Mann vs. Machine, bomb defusal, hostages, the bosses and spells have not been played." No commit
after that changed code. `gameplay_system.Hook` is the part its author says to "look at hardest":
a function written onto the gamemode after the unit loads loses the patch until the first tick
(`GM:PlayerSpawn` at `sandcastle/gamemode/init.lua:133` and `GM:EntityTakeDamage` at `:337` are
both written after the unit loads at `:96`). I found no case where that loses an event before the
first tick, but nobody has run Sandcastle alone to see.

### What I checked and found clean

- 491 of 492 changed Lua files compile; `sandcastle/gamemode/cl_init.lua` fails on GMod's
  `continue`, as on main.
- jaycemod indev's suites at the pins, Lua pass: games, rounds, features, ws, war: 294 test files,
  3,898 cases, 0 failed. The tests 88ecb33 left stale were repaired in jaycemod bc6914b.
- No dangling reads in the sandcastle addon: every `WS.*` read is defined, every
  `gameplay_system.<Part>` is added, every `GAMEMODE:Include ("name")` and `WS.require` literal
  resolves (`.workbench/experiments/indev-sandcastle-dangling/`).
- Every gameplay library a client file reaches is sent to clients.
- New console commands are gated (`mp_forcewin` by admin, `mp_gameplay_begin` by `MayTamper`).
- No secrets in the diff; no attribution lines in any commit message.

## 4. Cross-repo ordering

sandcastle indev cannot run against the others' main:

- **foundation**: reads `graph.meshsearch`, which foundation main does not have (it has
  `wetsands.navsearch`).
- **nextsoldier**: reads `nextbot2.engine.CreateBotPlayer`, `SetBodyMeasures`, `SetupLook`,
  `DispatchVInputsPathRefused`, `nextbot2.vision`, `nextbot2.npc`, `nextbot2.contract`,
  `nav_notes`, and the class `player_nextsoldier`: none is on nextsoldier main.
- **wartactics**: its indev (2 commits) is what reads `graph.meshsearch` and lets the mode name
  what `TacticalMonitor` suspends for.
- **cstrike_weapons**: has no indev; the fix sandcastle indev needs (5c81684) is on its main already.

So: foundation, nextsoldier, wartactics and sandcastle `main` each fast-forward to their `indev`
head, then jaycemod. Between the first and the last, anyone tracking a single repo's `main` has a
broken set; do them in one sitting. The jaycemod architect's `indev-jaycemod-pins` record holds the
pins.

## 5. PR #14 (MvM: spawn room, robot classes, the Tank)

- Already unmergeable into main: `mergeable_state: dirty`, base 36 commits behind, one conflict
  (`gamerules/game_mvm.lua`).
- Against indev: six conflicts (`tf_populator.lua`, `game_mvm.lua`, `includes/libraries.lua`
  deleted by the PR and modified on indev, `round_manager.lua`, `init.lua`, `shared.lua`).
- Its premise contradicts indev. The PR's body: "`includes/libraries.lua` and `GAMEMODE:Include`
  are gone". On indev 94 files stand on `GAMEMODE:Include`.
- **Not obsolete.** `tank_boss`, `InvaderClass` and `DestroyIfAtCapturePoint` exist on neither main
  nor indev. Only its spawn-room part has a counterpart there (`Advance (now, placeable)`).

It needs redoing on indev's library model, not a rebase by hand: `indev-sandcastle-pr14`.
jaycemod#46 holds its tests and follows.

## 6. Docs to archive or correct (jaycemod's `docs/`, superseded by this branch)

Each still describes `features/<name>/`, `WS.Feature`, controller roots or the `logic_sc_*`
proxies as current. Counts are stale-name hits.

| Doc | Hits | What it is now |
|---|---|---|
| `multi-file-controllers-plan.md` | 39 | A plan for the controllers this branch deleted: archive |
| `research/features-census/*.md` (aiwar, rounds, capture, haunting, loader, koth, gamemode, builder) | 8 to 26 each | The census the retirement acted on; its subject is gone: archive as history |
| `entity-ownership-plan.md` | 28 | "Proposed, nothing built", on the feature model: archive or redo |
| `spawn-menu-design.md` | 33 | Design only, on feature paths: correct if still wanted |
| `game-events-v2-plan.md` | 49 | Names `includes/<name>/{sv,cl,sh}.lua` roots throughout: correct |
| `wetsands-sdk-ports-plan.md` | 19 | Built on `logic_sc_*` proxies, deleted: correct or archive |
| `foundation-simplification-plan.md` | 11 | Proposed 2026-10-10 on feature paths: archive |
| `pass3-halloween.md`, `pass4-koth-cp.md`, `aiwar-koth-cp.md` | 8 to 10 | Pass notes on `WS.Feature`: archive |
| `aiwar-soldier-entities-plan.md`, `aiwar-routes-plan.md` | 39, 25 | Done; name `war_director`, `ws_bot_soldier`, `path_delegate`: mark closed |
| `wetsands-features-retirement-plan.md` | 31 | Live, but its status line says waves 3 and 4 are "next" while the same file records them done: correct the status |

Sentences this branch made false, to rewrite: jaycemod `CLAUDE.md` row for
`gamemodes/sandcastle/gamemode/` ("No foundation and no Wetsands library"; also "plus `rounds.lua`
(rounds, match)", which no longer holds the round); `keyvalues.lua:4`; `CLAUDE.md`'s
"the nodegraph feature lays air nodes over the ground ones".

## Discourse records

All in `/home/user/jaycemod/.workbench/questions/`, uncommitted: the main session commits them.

| Id | State | Question |
|---|---|---|
| `2026-12-24-indev-sandcastle-does-sandcastle-origin-indev` | parked (escalated, not passed) | Does sandcastle indev pass review for merge into main? |
| `2026-12-24-indev-sandcastle-foundation-is-sandcastle-the` | waiting on the author | Is Sandcastle meant to require the foundation addon from this merge on? |
| `2026-12-24-indev-sandcastle-derived-do-the-gamemodes` | waiting on the author | Does Club Random survive the shape changes to Sandcastle? |
| `2026-12-24-indev-sandcastle-pr14-what-becomes-of` | waiting on the author | What becomes of PR #14 once indev is main? |
| `2026-12-24-indev-sandcastle-deletions-of-the-lines` | answered | What of the deleted lines has a home, and what is gone? |
| `2026-12-24-indev-sandcastle-signing-may-the-72` | parked | May the 72 unsigned commits enter main as they are? |

Linked to, not mine: `2026-12-24-indev-jaycemod-unplayed-may-indev-reach` (waiting),
`2026-12-24-indev-jaycemod-pins-are-all-eight` (answered).

## Not verified

- **The native pass** (`WS_NATIVE=1`): not run. Only the Lua pass of five groups.
- **The whole suite**: not run (refused to agents). The nextsoldier, foundation, navgenplus, vfs,
  addons and tooling groups were not run by me.
- **Any client.** Nothing in `cl_*.lua`, the HUDs or the views was executed.
- **Any live server.** I booted nothing; the server checks cited are the branch's own claims.
- **Sandcastle alone**, with or without foundation, in the game.
- **Club Random**: not on this machine.
- **Behaviour of the rewritten rounds and capture** against main's: compared by name and by line,
  not by play.
- **PR #14's respawn-loop and spawn-room parts** against indev's `placeable`: I counted files
  naming each, I did not compare the logic.
- **Whether any map still has a usable `.ain`** for the scanner now that nothing generates one.
- **Signatures**: 34 commits show a signature I could not check (no allowed-signers file here); 72
  show none.
- My test run used `cstrike_weapons`, `teamtint`, `model_viewer` and `ulx_luadev` from the main
  checkouts, which are the commits jaycemod indev pins for the first three; `ulx_luadev` not
  compared.
