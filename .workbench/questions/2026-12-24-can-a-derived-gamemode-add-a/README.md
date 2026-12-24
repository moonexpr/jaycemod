# Can a derived gamemode add a roster to a universe's side without changing how team_manager registers a class?

**Status:** parked · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-can-a-derived-gamemode-add-a`

## What would answer it

team_manager.RegisterClass and GetClass read against tests/team_manager_test.lua: whether a registered side is a table a Wetsands file may extend, or a value the manager copies or checks.

## Where it stopped

Left to the session that builds phase 1 (docs/universes-plan.md §3.1): a second registration call, or a field Wetsands adds to the registered sides. Only the header and Current/SideOf of team_manager.lua were read.

**Needs:** Reading S/includes/modules/team_manager.lua's registration and its tests; nothing but the checkout. First thing in phase 1.
