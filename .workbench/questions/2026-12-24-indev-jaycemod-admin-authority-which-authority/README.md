# indev-jaycemod-admin-authority: which authority decides the admin actions on main, CAMI privileges (as on main) or GM:MayTamper's IsAdmin levels (as on indev)?

**Status:** answered · **Asked by:** adversary · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-admin-authority-which-authority`

## What would answer it

the author's decision, and tests showing each admin action refused without its privilege

## Seats

- author: filled
- architect: filled

## Evidence

1. said from the author seat: `evidence/01-author.txt`
2. said from the architect seat: `evidence/02-architect.txt`

## Verdict

CAMI decides, by privileges named sc_<domain>_<permission>; sv_gameplay_tampering and GM:MayTamper are removed. Implemented in moonexpr/sandcastle#29, tested in moonexpr/jaycemod#65, neither merged and neither run in the game.

Cites evidence 1, 2.
