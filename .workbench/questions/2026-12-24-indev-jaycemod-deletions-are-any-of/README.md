# indev-jaycemod-deletions: are any of the 16 files indev deletes lost by accident rather than removed with their subject?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-deletions-are-any-of`

## What would answer it

For each deleted file, the deleting commit and whether its subject still exists on indev.

## Evidence

1. ran `git diff --name-status origin/main...origin/indev | grep -E "^D" | while read s f; do echo "$f <= $(git log --diff-filter=D --format="%h %s" origin/main..origin/indev -- $f | head -1 | cut -c1-120)"; done; echo; git diff --name-status -M origin/main...origin/indev | grep -E "^R"`, exit 0: `evidence/01-run.txt`
2. ran `P=gamemodes/sandcastle/gamemode/includes/modules/round_manager.lua; echo "round_manager.lua lines: sandcastle main $(git -C /home/user/sandcastle show origin/main:$P | wc -l), indev $(git -C /home/user/sandcastle show origin/indev:$P | wc -l)"; git show --stat --format='%h %s' 886dd63 | tail -12; cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && echo 'tests still naming round_manager:'; grep -l round_manager tests/*_test.lua; echo 'tests calling its new utilities (TimeLeft/AddTime/SetTimeLeft/Announce):'; grep -l -E 'round_manager\.(TimeLeft|AddTime|SetTimeLeft|Announce)' tests/*.lua | wc -l`, exit 0: `evidence/02-run.txt`

## Verdict

None is an accident: each of the 16 went in a commit that names the subject it removed (the Lua follower and steering, nodegraph, the feature loader, the controllers, the old coroutine round), and six more are renames. One is a loss of coverage rather than of a file: round_manager_test (462 lines), rounds_sc_roundrules_test and ws_round_manager_test went in 886dd63 with nothing added, while round_manager.lua lives on rewritten (511 to 200 lines) and no test calls its new TimeLeft, AddTime, SetTimeLeft or Announce. That gap is carried in the tests question.

Cites evidence 1, 2.
