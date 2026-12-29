# indev-jaycemod-prs: what becomes of open PRs #46, #37, #18 and #16 once indev is main?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-prs-what-becomes-of`

## What would answer it

Each PR's paths compared with indev, and the author's choice per PR: close, or rebase onto the new main.

## Seats

- author: empty

## Evidence

1. file `../../../tmp/claude-0/s/013360677536/scratchpad/pr-effects.txt`: `evidence/01-pr-effects.txt`

## Waiting on

author: All four already conflict with main today (dirty; #16 unknown) and none is contained in indev. #16 (suites and tests pointed at the two roots, 2026-11-12): obsolete, it edits .devtools/bin/suites.lua and addons/sandcastle files in place, neither of which exists; close. #18 (TF2 hands, 2026-11-15): its addon addons/tf_weapons is untouched by indev, but its 16 tools sit in .devtools/bin and it edits tests/suites.lua; needs a port, not a rebase; close or re-cut. #46 (MvM three defects): not obsolete, its 4 sandcastle commits (tank_boss, game_mvm) are on no branch but the PR's and indev moved MvM into gameplay/mvm.lua and deleted round_manager_test; needs re-cutting on sandcastle indev. #37 (navgenplus silhouette): not obsolete, none of its three new modules is on indev, and indev rewrote clearance.lua, mesh.lua, ladders.lua, links.lua under it; needs a rebase with real conflicts. Choose per PR: close, or keep for a re-cut after the merge. Recommendation: close #16 and #18 now, keep #46 and #37 and rebase them after.
