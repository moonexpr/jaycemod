# indev-jaycemod-tests: must the tests indev weakened, and the new code no test reaches, be repaired before main?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-tests-must-the-tests`

## What would answer it

The author's decision per item: fix before merge, or waive and track.

## Seats

- author: empty

## Evidence

1. ran `git show origin/indev:docs/indev-review.md | sed -n 12,22p; echo; echo '--- the gameplay unit (the review: look at this hardest) ---'; git show origin/indev:docs/indev-review.md | sed -n 84,88p; cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && echo 'tests loading gameplay/init.lua:' $(grep -l 'gameplay/init' tests/*.lua | wc -l); echo 'tests naming gameplay_system.Hook:' $(grep -l 'gameplay_system.Hook' tests/*_test.lua | wc -l); echo 'tests calling round_manager.TimeLeft/AddTime/SetTimeLeft/Announce:' $(grep -l -E 'round_manager\.(TimeLeft|AddTime|SetTimeLeft|Announce)' tests/*.lua | wc -l); echo 'the harness stands a fake in for the unit:'; sed -n 145,165p tests/harness.lua; echo; grep -n 'function gameplay_system\.' addons/sandcastle/gamemodes/sandcastle/gamemode/gameplay/init.lua`, exit 0: `evidence/01-run.txt`
2. ran `git show origin/indev:docs/indev-review.md | grep -n -A6 "^- \*\*Hooks\.\*\*"; git show origin/indev:docs/indev-review.md | grep -n -B2 -A6 "Weaker than they were"`, exit 0: `evidence/02-run.txt`

## Waiting on

author: Three items, each fix-before-merge or waive: (1) indev's review names five tests 'weaker than they were' (features_hostage_hotfixes, features_hostage_models, features_npc_route_ladders, nbdebug_contract, features_nbdebug_war_slot; evidence 2); (2) gameplay_system.Hook's patching (Sandcastle gameplay/init.lua: Patch, Resolve, Settle), which that review says to look at hardest, is loaded by no test, the harness substituting a fake (evidence 1); (3) round_manager's three tests were deleted and its new TimeLeft, AddTime, SetTimeLeft, Announce have none. Recommendation: fix (2) before merge with a test on the real unit; waive (1) and (3) into tracked follow-ups.
