# rounds-six-bisect

**Question:** which commit broke each of the six `rounds` failures of 2026-12-13
(player_classes 4, player_spectator 1, teams_controller 1), and was it the code or the test?

`bisect.sh [SINCE]` checks out every jaycemod commit since SINCE that touched the three tests,
the harness or a submodule pointer, in a worktree under `results/tree`, with each submodule at
that commit's pointer, runs the three tests under LuaJIT and writes each commit's failures to
`results/bisect.txt`. Read it along `git rev-list --first-parent main`: side branches interleave.
Remove the worktree after with `git worktree remove --force results/tree`.

Results: `results/` (ignored by git). Status: answered.

| Test | Failing since (first parent) | Verdict |
|---|---|---|
| shared loader includes and sends every player class | 0347746, notcake's layout | test: found `Include("` literally; the layout spaces the paren |
| player classes register under distinct names | a448dd3 uncovered it | test: its env lacked `hook`, and kept only a file's last registration |
| the loadout driver's families | 9bf480e8, the split | test: HL2 is Sandbox's set and CS:S cstrike_weapons' (sandcastle 049f48a) |
| the combatant's and Sandcastle's loadouts | 9bf480e8, the split | code: the split dropped HL2 Extended and gave the combatant a physgun |
| PlayerSpawn passes over Sandcastle's | 9bf480e8, the split | test: read `self.BaseClass.BaseClass`; the split names base by `baseclass.Get` |
| a team request in GMod's numbers | 4aad245, sandcastle 4d8b398 | test: the fake player had no `GetRagdollEntity` |

One foundation pointer (13a27ac) and one sandcastle pointer (8a2ef29) on side branches no longer
exist upstream; their commits run with the submodule where it was.
