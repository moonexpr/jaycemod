# indev-jaycemod-pins: are all eight submodule pins of jaycemod indev reachable from a branch that survives the merge, and in what order must the repos merge?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-pins-are-all-eight`

## What would answer it

Each pin compared with its repo's remote indev/main head, and ancestry of main in indev for the four with an indev.

## Evidence

1. ran `git ls-tree origin/indev addons/ | grep commit | awk "{print \$3, \$4}"; for r in foundation nextsoldier sandcastle wartactics; do echo "$r remote: $(git -C /home/user/$r ls-remote origin refs/heads/main refs/heads/indev | tr "\n\t" "  ") main-ancestor-of-indev=$(git -C /home/user/$r merge-base --is-ancestor origin/main origin/indev && echo yes || echo no) indev-ahead=$(git -C /home/user/$r rev-list --count origin/main..origin/indev)"; done; for r in cstrike_weapons model_viewer teamtint ulx_luadev; do echo "$r remote main: $(git -C /home/user/$r ls-remote origin refs/heads/main | cut -f1)"; done`, exit 0: `evidence/01-run.txt`

## Verdict

Yes. foundation f6d204e, nextsoldier b8b022b, sandcastle 6513b7e, wartactics c475c1a equal their remote indev heads, and each repo's main is an ancestor of its indev (fast-forward: 2, 323, 106, 2 commits). cstrike_weapons 5c81684, model_viewer 1f4cba9, teamtint d26f815, ulx_luadev e2260d5 equal their remote main heads. Order: the four submodules' main must reach these exact commits (fast-forward or merge commit, never squash or rebase) before or with jaycemod's merge; a squash would leave jaycemod main naming commits only an indev branch holds.

Cites evidence 1.
