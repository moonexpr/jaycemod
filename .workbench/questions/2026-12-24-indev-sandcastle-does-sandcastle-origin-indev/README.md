# indev-sandcastle: does sandcastle origin/indev (6513b7e, 106 commits over main 9200a47) pass review for merge into main?

**Status:** parked · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-sandcastle-does-sandcastle-origin-indev`

## What would answer it

Each rubric criterion checked against captured evidence, and the PROMPTER's decision on every criterion that turns on their intent.

## Evidence

1. file `../../../tmp/claude-0/s/013360677536/scratchpad/sc-review/rubric.md`: `evidence/01-rubric.md`
2. ran `git -C /home/user/sandcastle rev-list --left-right --count origin/main...origin/indev; git -C /home/user/sandcastle rev-parse origin/main origin/indev; git -C /home/user/sandcastle diff -M --shortstat origin/main...origin/indev; git -C /home/user/sandcastle diff -M --summary origin/main...origin/indev | cut -d" " -f2 | sort | uniq -c`, exit 0: `evidence/02-run.txt`
3. file `.workbench/experiments/indev-sandcastle-deletions/results/survival.txt`: `evidence/03-survival.txt`
4. ran `cd /home/user/sandcastle && for rev in origin/main origin/indev; do echo "== $rev: unguarded foundation globals read in gamemodes/sandcastle"; git grep -nE "(generator\.state_|core\.class|list\.select|math\.(geometry|scalar)|world\.snapshot)" $rev -- gamemodes/sandcastle | grep -v ":\s*--" | cut -c1-170; done; echo "== indev: where the rounds begin"; git grep -nE "Controller:SetUpMap|GAMEMODE:Include \(\"round_rules\"\)" origin/indev -- gamemodes/sandcastle/gamemode/gameplay/rounds.lua`, exit 0: `evidence/04-run.txt`
5. ran `cd /tmp/claude-0/s/013360677536/scratchpad/sc-review/out && for g in games rounds features ws war; do echo "$g: $(grep -c "^== " $g.txt) test files, $(grep -hE "[0-9]+ passed, [0-9]+ failed" $g.txt | awk "{p+=\$1;f+=\$3} END{print p\" passed, \"f\" failed\"}"), exits nonzero: $(grep -c "^EXIT [1-9]" $g.txt)"; done; grep -A2 -hE "^== tests/(ws_sandcastle_stands_alone|ws_root_modules|fgd_sandcastle)_test.lua" ws.txt features.txt; echo "composite: jaycemod indev fd8acfd archive with addons/{sandcastle,foundation,nextsoldier,wartactics} at their indev heads; Lua pass only (no WS_NATIVE)"`, exit 0: `evidence/05-run.txt`
6. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/sandcastle/gamemodes/sandcastle/gamemode && for f in includes/round_rules.lua includes/match_start.lua includes/round_rules/timer.lua includes/wheel/model.lua includes/payload/model.lua; do luajit -e "GM = { Include = function () return setmetatable ({}, { __index = function () return {} end }) end } dofile (\"$f\")" 2>&1 | head -1 | cut -c1-200; done; echo "(plain LuaJIT, no foundation globals published: what a server without the foundation addon has when the library is first included)"`, exit 0: `evidence/06-run.txt`
7. ran `cd /home/user/sandcastle && H=e98c7916e51515eda381edbf4a6e631ff1a83def && gh api repos/moonexpr/sandcastle/pulls/14 --jq "{title,state,base:.base.ref,base_sha:.base.sha,head_sha:.head.sha,mergeable,mergeable_state,commits,changed_files,updated_at}" && gh api "repos/moonexpr/sandcastle/pulls/14/files?per_page=100" --jq ".[] | \"\(.status) +\(.additions) -\(.deletions) \(.filename)\"" && echo "merge-base with indev: $(git merge-base $H origin/indev)" && echo "--- merge-tree PR head into main" && git merge-tree --write-tree --name-only origin/main $H | tail -n +2; echo "--- merge-tree PR head into indev"; git merge-tree --write-tree --name-only origin/indev $H | tail -n +2; for rev in origin/main origin/indev $H; do echo "== $rev: files naming"; for pat in tank_boss InvaderClass placeable RespawnTeams "GAMEMODE:Include" DestroyIfAtCapturePoint; do echo "  $pat: $(git grep -lF "$pat" $rev -- gamemodes sandcastle.fgd | wc -l)"; done; done`, exit 0: `evidence/07-run.txt`
8. ran `cd /home/user/sandcastle && git log --format="%h %ad %s%n%b" --date=short origin/main..origin/indev | grep -n -i -B12 "unchecked\|not run in the game\|left stale" | grep -E "^[0-9]+[-:][0-9a-f]{7} 2026|nchecked|not run|stale" | cut -c1-220; echo; echo "== titles saying unchecked"; git log --format="%h %s" origin/main..origin/indev | grep -i "unchecked" | cut -c1-160`, exit 0: `evidence/08-run.txt`
9. ran `sed -n 7,78p /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod/docs/indev-review.md; echo ...; sed -n 110,138p /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod/docs/indev-review.md; echo "... (jaycemod indev fd8acfd, docs/wetsands-features-retirement-plan.md, Doubts)"; sed -n 669,714p /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod/docs/wetsands-features-retirement-plan.md`, exit 0: `evidence/09-run.txt`
10. file `.workbench/experiments/indev-sandcastle-dangling/results/dangling.txt`: `evidence/10-dangling.txt`
11. file `../../../tmp/claude-0/s/013360677536/scratchpad/sc-review/shape.txt`: `evidence/11-shape.txt`

## Links

- depends-on `2026-12-24-indev-sandcastle-foundation-is-sandcastle-the`: criterion 3 and 5 of the rubric turn on whether Sandcastle may require foundation Cites evidence 4, 6.
- depends-on `2026-12-24-indev-sandcastle-derived-do-the-gamemodes`: criterion 5: a derived gamemode's dependencies changed shape and the only one named cannot be checked here Cites evidence 11.
- depends-on `2026-12-24-indev-sandcastle-pr14-what-becomes-of`: criterion 8: PR #14's fate must be stated before main moves under it Cites evidence 7.
- depends-on `2026-12-24-indev-sandcastle-deletions-of-the-lines`: criterion 2 of the rubric is this account
- depends-on `2026-12-24-indev-jaycemod-unplayed-may-indev-reach`: criterion 7: the branch's own notes say no client has run its cl_ files and Sandcastle alone was never booted; that decision is already with the author in this record Cites evidence 9.
- depends-on `2026-12-24-indev-jaycemod-pins-are-all-eight`: criterion 8: the merge order is that record's verdict; sandcastle's part is that its main must reach 6513b7e itself, with foundation, nextsoldier and wartactics at their indev heads

## Where it stopped

Round 1 of 1, one reviewer. Passed on evidence: 1 fast-forward (ev 2); 2 deletions accounted (the deletions record, answered); 4 root modules by hand and every literal include resolves; 6 compiles (491 of 492 changed files; cl_init.lua fails on GMod's continue, as on main) and the games, rounds, features, ws and war suites pass in the Lua pass at the pins, 3,898 cases, 0 failed (ev 5). Criterion 3 passes by its letter (no WS, no gameplay/npc/system, no games.* in Sandcastle's tree; the test passes) but Sandcastle now needs foundation to load its rounds (ev 4, 6) and names five Wetsands-only entity classes. Not passed, each a choice of the author's: 3 and 5 (foundation; derived gamemodes), 7 (unplayed clients and Sandcastle alone), 8 (PR #14). Escalated, not passed. My reading: mergeable as a fast-forward together with the other four repos once those four are decided; nothing found in the code that the tests or a server boot would have caught and did not.

**Needs:** The author's answers in the foundation, derived, pr14 and jaycemod-unplayed records; then a fresh round only if an answer asks for code to change. Not run here: the native pass, any client, any live server.
