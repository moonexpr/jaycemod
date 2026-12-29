# indev-sandcastle-pr14: what becomes of PR #14 (MvM: spawn room, robot classes, the Tank) once indev is main?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-sandcastle-pr14-what-becomes-of`

## What would answer it

The author's decision: rebase it onto indev's library model, close it and redo the Tank and robot classes, or land it first.

## Seats

- author: empty

## Evidence

1. ran `cd /home/user/sandcastle && H=e98c7916e51515eda381edbf4a6e631ff1a83def && gh api repos/moonexpr/sandcastle/pulls/14 --jq "{title,state,base:.base.ref,base_sha:.base.sha,head_sha:.head.sha,mergeable,mergeable_state,commits,changed_files,updated_at,body}" && gh api "repos/moonexpr/sandcastle/pulls/14/files?per_page=100" --jq ".[] | \"\(.status) +\(.additions) -\(.deletions) \(.filename)\"" && echo "merge-base with main and with indev: $(git merge-base $H origin/main) $(git merge-base $H origin/indev); main commits past it: $(git rev-list --count $(git merge-base $H origin/main)..origin/main)" && echo "--- merge-tree PR head into main" && git merge-tree --write-tree --name-only origin/main $H | tail -n +2; echo "--- merge-tree PR head into indev"; git merge-tree --write-tree --name-only origin/indev $H | tail -n +2; for rev in origin/main origin/indev $H; do echo "== $rev: files naming"; for pat in tank_boss InvaderClass placeable RespawnTeams "GAMEMODE:Include" "includes/libraries.lua" DestroyIfAtCapturePoint; do echo "  $pat: $(git grep -lF "$pat" $rev -- gamemodes sandcastle.fgd | wc -l)"; done; done`, exit 0: `evidence/01-run.txt`

## Waiting on

author: PR #14 is already unmergeable into main (mergeable_state dirty, one conflict in game_mvm.lua; its base is 36 commits behind). Against indev it conflicts in six files (tf_populator.lua, game_mvm.lua, includes/libraries.lua deleted there and modified on indev, round_manager.lua, init.lua, shared.lua) and its premise contradicts indev: it deletes includes/libraries.lua and GAMEMODE:Include, which 94 files on indev now stand on (evidence 1). It is not obsolete: tank_boss, InvaderClass and DestroyIfAtCapturePoint exist nowhere on main or indev; only its spawn-room part has a counterpart (Advance's placeable). Choose: (a) merge indev first, then redo the Tank and the robot classes on indev's library model in a new PR and close #14; (b) rebase #14 onto indev, dropping its removal of libraries.lua; (c) land #14 on main first and resolve into indev (the most conflict work, and indev's game_mvm/mvm library overlap is already an open doubt). My recommendation: (a). jaycemod#46 holds its tests and follows whatever you choose.
