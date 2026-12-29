# indev-nextsoldier: is the new Lua written while test creation was paused accepted into main with the tests it has?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-is-the-new-lua`

## What would answer it

The author's waiver or a list of tests owed before the merge, against the measured coverage of the new files.

## Seats

- author: empty

## Evidence

1. ran `cd /home/user/nextsoldier && echo 'new lua files on indev: files in jaycemod indev tests/ naming them (by basename, or folder for init/shared) | file'; git diff --diff-filter=A --name-only origin/main...origin/indev -- lua | while read f; do b=$(basename $f .lua); d=$(basename $(dirname $f)); key=$b; case $b in init|shared|cl_init) key=$d;; esac; n=$(git -C /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod grep -l -- "$key" HEAD -- tests | wc -l); echo "$n | $(git show origin/indev:$f | wc -l) lines | $f"; done | sort -n | head -24; echo; echo 'commits by day:'; git log --format='%ad' --date=short origin/main..origin/indev | sort | uniq -c | tr '\n' ' '; echo; echo 'non-doc commits after the pause (d837a41) touching lua/ or native/:'; git log --format='%h %s' d837a41..origin/indev -- lua native | cut -c1-110; echo; echo 'jaycemod tests for this addon, main..indev:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod diff --shortstat origin/main...HEAD -- 'tests/nextbot2_*' 'tests/nextsoldier_*'; echo 'deleted with their subjects:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod diff --diff-filter=D --name-only origin/main...HEAD -- 'tests/nextbot2_*' 'tests/nextsoldier_*'; echo; echo 'crate tests: main vs indev #[test] count'; git grep -c '#\[test\]' origin/main -- native | awk -F: '{s+=$NF} END {print "main", s}'; git grep -c '#\[test\]' origin/indev -- native | awk -F: '{s+=$NF} END {print "indev", s}'; echo; echo 'group run (review record evidence 7): TOTAL 2372 passed, 0 failed; WITNESSED 352 functions of the 1136 contracted'`, exit 0: `evidence/01-run.txt`

## Waiting on

author: Test creation was paused on 2026-12-18 (CLAUDE.md:45) and 167 of the 323 commits are from that day. What exists passes (jaycemod's nextsoldier group 2372/0 in both passes, 801 crate tests), but the type witness saw 352 of 1136 contracted functions called, and the thinnest new files are sv_travel.lua (1 test file names it), vinputcmd.lua (2, 349 lines, written after the pause), squad overlays (2 to 3), player_walker (5), player_nextsoldier/* (6 to 10). Options: (a) accept into main as covered now, tests owed when the policy settles [recommended, the pause is your instruction]; (b) hold the merge for tests of vinputcmd and player_nextsoldier. Which?
