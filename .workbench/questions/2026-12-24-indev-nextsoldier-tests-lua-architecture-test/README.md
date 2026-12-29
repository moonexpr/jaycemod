# indev-nextsoldier: tests/lua/architecture_test.lua passes on main and fails on indev; is it fixed, or retired, before the merge?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-tests-lua-architecture-test`

## What would answer it

The author's decision: fix the code or the test so it passes, or retire the test, before or after the merge.

## Seats

- author: empty

## Evidence

1. ran `cd /tmp/claude-0/s/013360677536/scratchpad/compose/addons/nextsoldier && luajit tests/lua/architecture_test.lua; echo "indev b8b022b exit $?"; cd /tmp/claude-0/s/013360677536/scratchpad/ns-main-full && luajit tests/lua/architecture_test.lua | tail -1; echo "main d3eaf74 exit $?"; echo; echo 'runners naming the test:'; grep -rn 'architecture_test' /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod/tests/suites.lua /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod/.workbench/bin/check /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/.github 2>/dev/null | head -3; echo '(none above = no runner)'; grep -n 'architecture_test' /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/README.md; grep -n 'function Loco:Update' /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_locomotion.lua; grep -n 'Existing tests keep running' /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/CLAUDE.md | cut -c1-400; echo 'first failing first-parent commit by bisect: 6e6d66e (2026-12-17)'`, exit 0: `evidence/01-run.txt`

## Waiting on

author: tests/lua/architecture_test.lua is 5 of 5 on main and 3 of 5 on indev (failing since 6e6d66e, 2026-12-17; no runner runs it, the README names it). One failure is the test's own pattern missing 'function Loco:Update (now)' as lua_format now spaces it; the other is real: base_nextsoldier/sv_intention.lua:53 and npc_pathfollower/init.lua:202,226,295 reach state.loco. Options: (a) fix both before the merge [recommended: nextsoldier's CLAUDE.md says existing tests must keep passing]; (b) merge and fix after; (c) retire the test as superseded. Which?
