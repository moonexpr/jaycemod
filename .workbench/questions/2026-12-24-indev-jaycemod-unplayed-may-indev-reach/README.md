# indev-jaycemod-unplayed: may indev reach main with no client ever having run its cl_ files, Sandcastle alone never booted, and MvM, defusal, hostages, bosses and spells unplayed?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-unplayed-may-indev-reach`

## What would answer it

The author's decision: merge as is, or name which live checks must pass first.

## Seats

- author: empty

## Evidence

1. ran `git show origin/indev:docs/indev-review.md | sed -n 50,66p; echo ...; git show origin/indev:docs/indev-review.md | sed -n 111,124p; echo; git log --format="%h %ad %s" --date=short bc6914b..origin/indev; git diff --stat bc6914b origin/indev | tail -1`, exit 0: `evidence/01-run.txt`
2. ran `git show origin/indev:docs/indev-review.md | grep -n -A3 "Still not checked by anyone"; git show origin/indev:docs/indev-review.md | grep -n -A6 "^- \*\*Not checked:\*\* anything a client"; git show origin/indev:docs/indev-review.md | grep -n -A4 "^- \*\*Checked: no test suite"`, exit 0: `evidence/02-run.txt`

## Waiting on

author: indev's own review (docs/indev-review.md, 2026-12-22; evidence 2) says no client has drawn a frame since the controllers were retired, Sandcastle alone has not been booted, and MvM, bomb defusal, hostages, the bosses and spells have not been played; nothing after it changed code. Choose: (a) merge as is and accept main is server-checked only; (b) first boot one client on Wetsands and on Sandcastle alone and read lua_errors; (c) also play the unplayed modes. Recommendation: (b), the cheapest check that covers every cl_ file loading.
