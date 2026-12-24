# indev-nextsoldier-unsafe-audit

**Question:** How many `unsafe` sites in nextsoldier's native crates lack a `SAFETY` statement, on main and on indev?

Run: `python3 audit.py <nextsoldier>/native [--list] [--files]`

Status: answered for the indev->main merge review of 2026-12-24 (see the discourse record `indev-nextsoldier-*`). Heuristic (a 12-line window above each site); a hit is a candidate to read, not proof.
