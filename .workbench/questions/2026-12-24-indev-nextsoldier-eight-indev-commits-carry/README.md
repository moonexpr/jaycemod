# indev-nextsoldier: eight indev commits carry Claude authorship and Co-Authored-By/Claude-Session trailers; do they reach main as they are?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-eight-indev-commits-carry`

## What would answer it

The author's decision: merge as is, or rewrite indev (strip_attribution.py, force-push, re-pin jaycemod) first.

## Seats

- author: filled

## Evidence

1. ran `cd /home/user/nextsoldier && git log origin/main..origin/indev --grep='Co-Authored-By' --format='%h | author %an <%ae> | %s%n%b' | grep -E '^[0-9a-f]{7} |Co-Authored-By|Claude-Session' | cut -c1-140; echo; echo 'authors on indev:'; git log --format='%an <%ae>' origin/main..origin/indev | sort | uniq -c; echo 'on main already:'; git log origin/main --grep='Co-Authored-By' --format='%h %an %s' | cut -c1-100; grep -n 'Co-Authored-By' /root/.claude/CLAUDE.md /home/user/jaycemod/CLAUDE.md | cut -c1-200; grep -n 'force-push' /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/CLAUDE.md | cut -c1-300`, exit 0: `evidence/01-run.txt`
2. said from the author seat: `evidence/02-author.txt`

## Verdict

Rewritten. nextsoldier indev newest 19 commits rebuilt with strip_attribution.py from 7d792c2 (b8b022b became b1db61d, trees identical); jaycemod indev rebuilt to follow the pins and to make b304289 the owner's (now a7568d3). No Claude author, committer or attribution line remains in main..indev of either. The 16 merge subjects naming claude/ branches were left.

Cites evidence 2.
