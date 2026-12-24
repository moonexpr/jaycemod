# indev-nextsoldier: eight indev commits carry Claude authorship and Co-Authored-By/Claude-Session trailers; do they reach main as they are?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-eight-indev-commits-carry`

## What would answer it

The author's decision: merge as is, or rewrite indev (strip_attribution.py, force-push, re-pin jaycemod) first.

## Seats

- author: empty

## Evidence

1. ran `cd /home/user/nextsoldier && git log origin/main..origin/indev --grep='Co-Authored-By' --format='%h | author %an <%ae> | %s%n%b' | grep -E '^[0-9a-f]{7} |Co-Authored-By|Claude-Session' | cut -c1-140; echo; echo 'authors on indev:'; git log --format='%an <%ae>' origin/main..origin/indev | sort | uniq -c; echo 'on main already:'; git log origin/main --grep='Co-Authored-By' --format='%h %an %s' | cut -c1-100; grep -n 'Co-Authored-By' /root/.claude/CLAUDE.md /home/user/jaycemod/CLAUDE.md | cut -c1-200; grep -n 'force-push' /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/CLAUDE.md | cut -c1-300`, exit 0: `evidence/01-run.txt`

## Waiting on

author: Eight indev commits (7d792c2, bb4f1ed, d837a41, f577fb3, 24a72d3, 5d1d282, d496d9b, 5a42fed) are authored 'Claude <noreply@anthropic.com>' with Co-Authored-By and Claude-Session trailers, against your global rule; main already has one (20ca584). Options: (a) merge as is and accept them in main [cheapest; irreversible without rewriting main]; (b) rewrite indev with strip_attribution.py first, force-push indev (nextsoldier's CLAUDE.md says never force-push indev) and re-pin jaycemod to the new head. Which?
