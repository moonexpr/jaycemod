# Can a derived gamemode add a roster to a universe's side without changing how team_manager registers a class?

**Status:** answered · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-can-a-derived-gamemode-add-a`

## What would answer it

team_manager.RegisterClass and GetClass read against tests/team_manager_test.lua: whether a registered side is a table a Wetsands file may extend, or a value the manager copies or checks.

## Evidence

1. ran `sed -n 257,333p addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/team_manager.lua`, exit 0: `evidence/01-run.txt`
2. ran `grep -c -E 'RegisterClass|GetClass|Current|SideOf|sides' tests/team_manager_test.lua; grep -rn -E 'team_manager\.(RegisterClass|GetClass|Current|SideOf)|RegisterClass = function \(name, class\)' tests | head -20`, exit 0: `evidence/02-run.txt`

## Verdict

Yes. RegisterClass (team_manager.lua:292-298) checks only that sides is a table, that each side key is RED or BLUE and names a string player_class (Owners, 279-290), then stores the caller's own table; GetClass, Current and SideOf hand that same table back by reference. Nothing copies, freezes or refuses an unknown side field, so a Wetsands file can add a roster to a registered side with no change to registration. Three things the plan assumed that the code does not bear out: (1) tests/team_manager_test.lua does not test registration at all (no RegisterClass, GetClass, Current or SideOf in it; the only test that loads the team classes is player_combatant_roles_test.lua, with a fake manager), so the behaviour rests on reading, not on a test, until phase 1 writes one; (2) a field added from outside is dropped without a word when the class is registered again (a dev reload of its file), so the roster is better kept by the manager under the universe's name and team than on the side table; (3) Current () is nil on a TF2 map, which names no team class, so a field on registered sides gives such a map no roster: the fallback to mixed has to be Wetsands' own. Decision for phase 1: a second call on the manager (SetRoster / RosterOf), kept apart from the registered table.

Cites evidence 1, 2.
