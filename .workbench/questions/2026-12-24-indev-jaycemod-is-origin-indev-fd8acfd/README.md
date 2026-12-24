# indev-jaycemod: is origin/indev (fd8acfd) of jaycemod fit to merge into main (9ddb489)?

**Status:** parked · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-is-origin-indev-fd8acfd`

## What would answer it

Submodule pins reachable and equal to the sibling indev heads, tests/suites.lua covering every test and source on indev, no accidental deletions, the open PRs' fate known, and the affected check groups run green on the indev tree.

## Evidence

1. ran `git rev-list --left-right --count origin/main...origin/indev; git diff --shortstat origin/main...origin/indev; git ls-tree origin/indev addons/ | grep commit; for r in foundation nextsoldier sandcastle wartactics; do echo "$r indev=$(git -C /home/user/$r rev-parse origin/indev) main-is-ancestor-of-indev=$(git -C /home/user/$r merge-base --is-ancestor origin/main origin/indev && echo yes || echo no)"; done; for r in cstrike_weapons model_viewer teamtint ulx_luadev; do echo "$r origin/main=$(git -C /home/user/$r rev-parse origin/main)"; done`, exit 0: `evidence/01-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && luajit tests/suites_test.lua 2>&1 | tail -3`, exit 0: `evidence/02-run.txt`
3. ran `cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && for g in tooling navgenplus vfs; do p=0; f=0; for t in $(luajit .workbench/bin/check/suites.lua tests $g); do o=$(luajit $t 2>&1 | grep 'passed, '); p=$((p+$(echo $o | awk '{print $1+0}'))); f=$((f+$(echo $o | awk '{print $3+0}'))); done; echo "$g (Lua pass): $p passed, $f failed"; done`, exit 0: `evidence/03-run.txt`
4. ran `git show origin/indev:docs/indev-review.md | sed -n 7,22p; git show origin/indev:docs/indev-review.md | sed -n 50,66p; git show -s --format=%B bc6914b`, exit 0: `evidence/04-run.txt`
5. ran `git diff --name-status origin/main...origin/indev | grep -E "^D" | while read s f; do echo "$f <= $(git log --diff-filter=D --format="%h %s" origin/main..origin/indev -- $f | head -1 | cut -c1-110)"; done`, exit 0: `evidence/05-run.txt`
6. ran `cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && echo 'tests loading the real gameplay unit:'; grep -l 'gameplay/init' tests/*.lua | wc -l; echo 'tests naming gameplay_system.Hook:'; grep -l 'gameplay_system.Hook' tests/*_test.lua | wc -l; echo 'tests calling round_manager.TimeLeft/AddTime/SetTimeLeft/Announce:'; grep -l -E 'round_manager\.(TimeLeft|AddTime|SetTimeLeft|Announce)' tests/*.lua | wc -l; sed -n 145,165p tests/harness.lua`, exit 0: `evidence/06-run.txt`
7. ran `python3 -c 'import sys; sys.path.insert(0,"/home/user/claude-config2/plugins/gmod/bin"); from pathlib import Path; from project import Project
for root in sys.argv[1:]:
    try: p=Project.load(Path(root)); print(root, "OK", sorted(p.addons))
    except Exception as e: print(root, "REFUSED", str(e)[:200])' /tmp/claude-0/s/013360677536/scratchpad/jm-composite /home/user/jaycemod; git -C /home/user/claude-config2 log --oneline -1`, exit 0: `evidence/07-run.txt`
8. ran `for n in 46 37 18 16; do gh api repos/moonexpr/jaycemod/pulls/$n --jq "\"#\(.number) \(.title[0:60]) base=\(.base.sha[0:9]) head=\(.head.sha[0:9]) mergeable=\(.mergeable) state=\(.mergeable_state) updated=\(.updated_at)\""; done`, exit 0: `evidence/08-run.txt`
9. ran `cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && ls addons/foundation/native/target/release/libfoundation.so addons/nextsoldier/native/target/release/libnextbot2.so addons/nextsoldier/native/target/release/libnextsoldier.so && for g in tooling navgenplus vfs; do p=0; f=0; n=0; for t in $(luajit .workbench/bin/check/suites.lua tests $g); do o=$(WS_NATIVE=1 luajit $t 2>&1 | grep 'passed, '); [ -n "$o" ] && n=$((n+1)); p=$((p+$(echo $o | awk '{print $1+0}'))); f=$((f+$(echo $o | awk '{print $3+0}'))); done; echo "$g (native pass, WS_NATIVE=1): $n files summed, $p passed, $f failed"; done`, exit 0: `evidence/09-run.txt`
10. ran `git ls-remote origin refs/heads/main refs/heads/indev; for r in sandcastle nextsoldier foundation wartactics cstrike_weapons model_viewer teamtint ulx_luadev; do echo "$r: $(git -C /home/user/$r ls-remote origin refs/heads/main refs/heads/indev | tr "\n\t" "  ")"; done`, exit 0: `evidence/10-run.txt`

## Links

- depends-on `2026-12-24-indev-jaycemod-unplayed-may-indev-reach`: the review cannot pass until the author decides this
- depends-on `2026-12-24-indev-jaycemod-suite-does-the-whole`: the review cannot pass until the author decides this
- depends-on `2026-12-24-indev-jaycemod-tests-must-the-tests`: the review cannot pass until the author decides this
- refines `2026-12-24-indev-jaycemod-prs-what-becomes-of`: the open PRs' fate is part of the merge's effect, not a gate on it

## Where it stopped

One reviewer, one round. Settled by the code: pins reachable and equal to the remote heads (1, 10), suites invariant green (2), deletions deliberate (5), gmod.toml read by the plugin (7), both native modules build at the pins and three groups of eleven pass in both passes (3, 9). Not settled: the whole suite has no recorded run, no client has run the branch, and the tests around the gameplay unit are weak or absent (4, 6).

**Needs:** The author's answers in the unplayed, suite and tests questions; then a fresh round on whatever commit indev is at.
