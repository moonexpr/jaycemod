# indev-sandcastle-dangling

**Question:** After Wetsands' features moved up into Sandcastle on indev, which names does the sandcastle addon's Lua still read that nothing on indev defines (WS.*, gameplay_system.*, the manager modules' functions, GAMEMODE:Include and WS.require targets)?

Run: `python3 dangling.py INDEV_ROOT > results/dangling.txt`. Static, by pattern: a hit is a lead to read, not a proof.

Status: answered for the indev->main merge review of 2026-12-24 (`.workbench/artifacts/indev-merge/sandcastle-review.md`).
