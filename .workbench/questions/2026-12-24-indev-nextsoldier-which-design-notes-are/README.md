# indev-nextsoldier: which design notes are archived as superseded by the reference site, and which branch publishes the site?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-which-design-notes-are`

## What would answer it

The author's decision on each listed doc and on the Pages source branch.

## Seats

- author: empty

## Evidence

1. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier && for f in docs/*.md .workbench/artifacts/api-plan/*.md; do n=$(grep -cE 'nav_route|path_delegate|nextbot2\.senses|senses\.sight|player\.actors|nextbot_walker|ws_bot_soldier|engine\.Drive\b|Undrive|engine\.Adopt\b|world\.annotations|wetsands\.navsearch|usercmd|FoundationNavPricers|engine\.Panics|engine\.Observe\b' $f); k=$(grep -rlE "blob/indev/$f|$(basename $f)" docs/reference 2>/dev/null | wc -l); echo "$f | lines $(wc -l < $f) | lines naming removed/renamed API: $n | reference pages linking it: $k | $(sed -n '1,8p' $f | grep -m1 -iE 'status|design history|plan,|as of' | cut -c1-150)"; done; echo; echo 'Pages source:'; sed -n 1,12p .github/workflows/static.yml; grep -n 'blob/indev' CLAUDE.md | cut -c1-220; echo "reference pages linking blob/indev: $(grep -rl 'blob/indev' docs/reference | wc -l)"; echo "README links to blob/indev or tree/indev: $(grep -c '/indev' README.md)"`, exit 0: `evidence/01-run.txt`

## Waiting on

author: Archive candidates in nextsoldier, superseded by the reference site or finished: docs/ARCHITECTURE.md (1347 lines, self-headed 'Design history'), docs/nextbot2-split-plan.md (phases done), docs/nav-annotations-plan.md (built; annotations are nav_notes now), docs/lua-audit.md (as of 8f0ee6a), docs/gmod-player-bot.md (its Lua walk is gone), docs/layout-and-debugger-plan.md (status dated 2026-11-26), .workbench/artifacts/api-plan/*.md (the plan's inputs). Keep: api-authoring-plan.md (live checks still owed), PERFORMANCE.md, batteries.md, example-live-checks.md. Reference pages link 2 to 6 of these by blob/indev URL, so archiving moves links. Also: static.yml deploys Pages from both main and indev, last push wins. Which docs go to an archive folder, and which branch publishes the site?
