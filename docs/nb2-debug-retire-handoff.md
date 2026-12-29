# Hand-off: finish retiring ws_nb_* for nb2_debug

**Carried out (noted 2026-12-24):** none of the names this hand-off was to remove (`ws_nb_*`,
`includes/nbdebug`, `NPCMark`) is left in any source. Kept as the record of how it was done.

For an agent picking this up in a fresh checkout, without the dev server. Read
`docs/nb2-debug-retire-ws-nb-plan.md` first: it is the plan, and this page is how to carry it out.

## The goal

Wetsands (the gamemode in `addons/sandcastle/gamemodes/wetsands/`) has its own copy of the
NextBot debug layer: `includes/nbdebug`, `sv_nbdebug.lua` and `cl_nb_menu.lua`, with the commands
`ws_nb_select`, `ws_nb_debug`, `ws_nb_debug_filter`, `ws_nb_dump` and `ws_nb_behavior_print`.
NextBot2 (`addons/nextsoldier/lua/nextbot2/debug/`) has the same layer as `nb2_debug_select`,
`nb2_debug`, `nb2_debug_filter`, `nb2_dump` and `nb2_behavior_print`, and it can already show the
war's bot-player soldiers. Remove Wetsands' copy, and keep the AI war's own overlay
(`ws_aiwar_debug`) as a small feature of its own.

You're done when:

- `git grep` over `addons/sandcastle/gamemodes/wetsands`, `tests/` and `addons/nextsoldier/lua`
  finds none of these:
  - `features.nbdebug`, `includes/nbdebug`
  - `ws_nb_`
  - `NBDebugState`, `NBDebugNpcs`
  - `NPCMark`, `NPCPathComputed`
  - `WS.NpcDebugMenu`, `WS.NpcSelectOption`, `WS.NpcDebugAllowed`

  Commit messages and the two plan docs don't count.
- `ws_aiwar_debug` toggles the war's overlay through `WS.Feature ("war_overlay"):Toggle (ply)`.
- The checks below pass, apart from the failures already there (listed below).

## Where things stand

| Repo | Branch | What |
|---|---|---|
| `moonexpr/nextsoldier` (`addons/nextsoldier`) | `main` | Done; don't change it unless a step needs to. 658640a and eb48e27: `nextbot2.debug.subjects`, nb2_debug collecting bot players, its menu on bot players. |
| `moonexpr/sandcastle` (`addons/sandcastle`) | `nb2-debug-retire` | **Your starting point.** 8859358, a WIP commit on top of `sandcastle-stands-alone` (88108b9): plan steps 1, 2 and 5. It doesn't load yet: other files still read what it deleted. |
| `moonexpr/jaycemod` (the parent repo) | `main` | The plans, and `tests/` (the tests live here, not in the submodule). |

Set up:

```bash
git clone git@github.com:moonexpr/jaycemod.git && cd jaycemod
git submodule update --init addons/sandcastle addons/nextsoldier addons/foundation addons/wartactics
git -C addons/sandcastle fetch origin nb2-debug-retire && git -C addons/sandcastle checkout nb2-debug-retire
git -C addons/nextsoldier checkout main && git -C addons/nextsoldier pull
git checkout -b nb2-debug-retire
```

Work on `nb2-debug-retire` in both sandcastle and the parent; the parent's branch moves the
`addons/sandcastle` pointer to your last sandcastle commit. Don't merge to `main` or
`sandcastle-stands-alone`: the operator merges after checking the result in game. Push both branches.

## What's already true, so you don't need to re-derive it

- **`nextbot2.debug.model` holds what Wetsands reads of `includes.nbdebug.model`, but for `AIWAR`.**
  Checked live: every constant and function Wetsands reads (`MARK_*`, `MOVE_GROUND`, `MoveOfSegment`,
  `NewCostRecorder`, `NewPathReport`, `SOURCE_ENGINE`, `SOURCE_ROUTE`, the layers) is there and the
  same; only `DUMP_DIR` differs. `AIWAR` has left NextBot2's model (B14): the war's overlay is drawn
  there in the custom slot `GAME1`, which Wetsands claims (`includes.nbdebug.war_slot`). Swapping
  `WS.require ("includes.nbdebug.model")` for `nextbot2.debug.model` therefore means reading `GAME1`
  where Wetsands reads `AIWAR`.
- **The subject port** (`addons/nextsoldier/lua/nextbot2/debug/subjects.lua`). nb2_debug asks each bot
  for `Stack`, `Watch`, `PathWatch`, `Vision`, `GetVisionParameters` and `Look`. A host offers its bots with
  `hook.Add ("NextBot2DebugBots", name, function (found) found [ent] = subject end)`.
  - The war's subject is `DebugSubject` in `battle_brawlers/sv_bots.lua`. Its `PathWatch` is empty
    today; plan step 4 makes it set `ent.DebugPathWatch`, which `ws_bot_navigator` reads.
- **The hooks nb2_debug hears:**
  - `OnPathComputed (ent, report)`: path reports;
  - `NextBot2DebugMark (ent, kind, detail, from, to)`: marks;
  - `NextBot2DebugState (layers, selected)`: on clients, after a change;
  - `NextBot2DebugMenu (menu, index)`: on clients, to add entries to a bot's Debug NPC menu.
- **On clients `nextbot2.debug.menu`** has `SelectOption (menu, index)` and `DebugMenu (menu, index)`;
  the WIP's `cl_aiwar_slots.lua` already uses them.
- **The war overlay's client convars** (`ns_<part>_debug`, from `features.war_overlay.parts`'
  `ConVar`) were created in `cl_nb_menu.lua`, which is deleted. Create them in `cl_ns_debug.lua`
  (plan step 6) before the panel uses them.

## Rules of this repo you'll trip over

- **Two Lua styles.**
  - Wetsands' Lua is notcake's: `f (x)`, tabs. Format it with
    `.workbench/bin/check/lua_format.py PATH...`, and keep lines under 120.
  - NextSoldier's Lua (`addons/nextsoldier/**`) has its own style: `f(x)`, no space. **Never run
    `lua_format.py` on it**; an earlier commit of this work did by mistake and had to be undone.
- **Every test belongs to one group** in `tests/suites.lua` (`tests/suites_test.lua` checks it).
  Renamed and new tests need their line there.
- **Write a test first and see it fail** before changing behaviour (`CLAUDE.md` and the global rules).
- **Commits:** author John Chandara, with no Claude attribution of any kind (no `Co-Authored-By`, no
  session links). Without the operator's GPG key, commit with `--no-gpg-sign` and say so in the
  message ("unsigned: made in a cloud session").

## Checks

```bash
.workbench/bin/check/check_lua.sh --changed      # or name groups: features ws war nextsoldier
```

Each group runs twice, Lua then native. The native pass builds the Rust crates
(`addons/foundation/native`, `addons/nextsoldier/native`). If you can't build them, run the Lua pass
of each test directly with `luajit tests/<name>_test.lua` and say which you couldn't run.

**Failures already there, which aren't yours:** the `sandcastle-stands-alone` branch moved
Sandcastle's files, and these tests still point at the old paths:

- `client_load_order_test` and `harness_test` (`gamemodes/sandcastle/gamemode/...`);
- `gamemode_manifest_test` (base `sandbox`);
- `content_downloads_test`, `feature_parts_test` ("found the features' parts");
- `suites_test` (a group claims `gamemodes/sandcastle/gamemode/includes/gameplay/`; unclaimed files);
- the `shared.lua:23 DEFINE...` errors;
- `hook_names_test` (`PlayerSay` in `ulx_luadev`);
- `feature_parts_test`: `aiwar/sv_bot_soldier.lua` is over 600 lines (it was 616 before this work);
- 9 cases of `nav_generate_test` (Sandbox mode requests, seam sweeps).

Compare your run with a run on the branch's starting point if anything else fails.

## When you're done

1. Mark the steps done in `docs/nb2-debug-retire-ws-nb-plan.md`, and write the known gaps as they
   now stand.
2. Push both `nb2-debug-retire` branches.
3. In your last message, report each plan step (done, or why not), the checks you ran with their
   results, and anything you changed beyond the plan. Don't claim it works in game: no one has
   loaded it yet. The operator will run it on the dev server with
   `nb2_debug_select` + `nb2_debug VISION` on a war soldier, and `ws_aiwar_debug`.
