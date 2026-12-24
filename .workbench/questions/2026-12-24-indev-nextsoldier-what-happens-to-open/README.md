# indev-nextsoldier: what happens to open PRs 14 and 22 once indev is main?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-what-happens-to-open`

## What would answer it

A trial merge of each PR head into indev, and the author's decision to close or keep each.

## Seats

- author: empty

## Evidence

1. ran `cd /home/user/nextsoldier && for p in pr14 pr22; do echo "== $p $(git rev-parse --short refs/tmp/$p) into indev b8b022b"; git merge-tree --write-tree --name-only origin/indev refs/tmp/$p 2>&1 | grep -E 'CONFLICT|^[0-9a-f]{40}$'; git diff --stat origin/main...refs/tmp/$p | tail -1; done; echo '== PR14 commits and their indev counterparts'; git log --format='%h %s' origin/main..refs/tmp/pr14 | cut -c1-110; git log --format='%h %ad %s' --date=short origin/main..origin/indev | grep -E "props' parts gate|RemoveByName for Lua|Parts' rule|say what component returns" | cut -c1-120; git range-diff --no-color -s origin/main..refs/tmp/pr14 ce65abc^..e1f2e0f; echo '== PR22: names its script calls that indev renamed'; git show refs/tmp/pr22:.workbench/experiments/linux64-addon-live/ns_addon.lua | grep -nE 'engine\.Panics|actor_refused|ComputePathRefused|path_cost\.Direct'; git grep -c 'DrainPanicPool' origin/indev -- native | head -3; gh api 'repos/moonexpr/nextsoldier/pulls?state=open' --jq '.[] | "#\(.number) \(.base.ref) <- \(.head.ref) mergeable_state=? \(.title)"'`, exit 0: `evidence/01-run.txt`

## Waiting on

author: PR 14 (parts gate every move) is already in indev as ce65abc, e49a2bf, 0a4d890, e1f2e0f (rebased by plan item A-01, annotations renamed nav_notes); against indev it conflicts in five files plus a modify/delete. PR 22 (linux64-addon-live experiment, three new files) merges clean but its script reads names indev renamed (engine.Panics). Recommended: close 14 as superseded once indev is main; close 22 or rebase it and rerun, since its one run predates 323 commits. Your call on each?
