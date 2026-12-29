# indev-sandcastle-signing: may the 72 unsigned commits of sandcastle indev enter main as they are?

**Status:** parked · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-sandcastle-signing-may-the-72`

## What would answer it

The author's word; they cannot be signed without rewriting commits that jaycemod indev pins.

## Seats

- author: empty

## Evidence

1. ran `cd /home/user/sandcastle && echo "indev over main, signature state by day (N none, E present but not checkable here):"; git log --format="%G? %ad" --date=short origin/main..origin/indev 2>/dev/null | sort | uniq -c; echo "main, whole history:"; git log --format="%G?" origin/main 2>/dev/null | sort | uniq -c; echo "attribution lines in indev messages: $(git log --format=%B origin/main..origin/indev | grep -ciE "co-authored-by|claude-session|generated with")"; git log --format="%an <%ae>" origin/main..origin/indev | sort | uniq -c`, exit 0: `evidence/01-run.txt`

## Links

- refines `2026-12-24-indev-sandcastle-does-sandcastle-origin-indev`: a finding of the review that does not decide it

## Where it stopped

Found while reviewing: 72 of indev's 106 commits (all of 12-17 to 12-22 not merged through GitHub's button) carry no signature; main has 13 unsigned of 92. Not treated as blocking: a fast-forward keeps them, and re-signing would rewrite commits jaycemod indev pins (6513b7e). No attribution lines; author is John Chandara throughout.

**Needs:** The author's word on whether unsigned history may reach main, before the PR is merged; if not, every sandcastle commit from 12-17 on is rewritten and jaycemod's pin moved.
