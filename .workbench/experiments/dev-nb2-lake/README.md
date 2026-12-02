# dev-nb2-lake

**Question:** does NextBot2 walk what TF2's bots walk: sprint jumps, tight corners, ladders from
non-standing states (crouched, jumping, swimming), swimming, and an obstacle its nav mesh does not
know, crouch-jumped?

`dev_nb2_lake_map.py` writes `dev_nb2_lake.vmf`: a lake at the centre, a scenario on each shore,
each an `info_test_case` of the dev workbench's test kit (`addons/sandcastle_dev/lua/entities/`)
with its `info_test_playerstart`, `info_test_waypoint` chain, `trigger_multiple` objectives and
goal, and `logic_relay`s where a case changes the map (the crouch-jump's obstacle, a `func_brush`
disabled while the nav mesh is made and enabled as its case starts). Seven cases: `case_swim`,
`case_ladder_crouch`, `case_ladder_jump`, `case_ladder_swim`, `case_sprint`, `case_corners`,
`case_crouchjump`.

## Run

1. `python3 dev_nb2_lake_map.py results/dev_nb2_lake.vmf`, then compile it with `../vbsp-build`'s
   vbsp (its README's step 4), and copy `results/dev_nb2_lake.bsp` to the server's `maps/`.
2. On the server (cheats on), generate its nav mesh once: `navmesh.BeginGeneration()` (over RCON
   the Docker server flags repeated connections; Lua is surer).
3. Run a case: `ent_fire case_swim Start` (or `Fire("Start")` from Lua); its result is
   `data/sandcastle_dev/test_cases/case_swim.json` and the case's `Result()`.

## Status

Open. Checked live in Docker (2026-12-02), as data: the lake is water, the ladders ladder (the
lake's own both), the seven cases spawn from the map with whole routes (26 waypoints), a case
whose bot class the server lacks fails saying so, the crouch-jump's obstacle is open while the nav
mesh is made (an area under it) and solid once its relay fires; the nav mesh 156 areas, 20 under
water. **Not yet:** no bot has walked a case (the Docker server runs no NextBot2: that is phase 5,
a plain NextBot2 server, or the Wetsands stack); and GMod's nav generator builds **no nav ladder**,
neither from ladder-contents world brushes nor from `func_simpleladder` (`CNavMesh::BuildLadders`
reads only `func_simpleladder` in the SDK's source; GMod's branch made none of it), so the ladder
cases' routes have no nav ladder until one is authored.

**On a plain NextBot2** (`run_plain.sh`: the `nb2_plain` gamemode, NextBot2's own files and
`gmsv_nextbot2` alone, the case walker `nb2_case_walker`; 2026-12-02, first full run):

| Case | Result |
|---|---|
| `case_swim` | passed, 22.5 s (in the water at 8.7 s) |
| `case_corners` | timed out at 60 s, still going: 7 of its 10 waypoints, about 8 s a leg (its timeout raised to 180 s) |
| `case_sprint` | failed at 11 s: fell into the first gap (96), no sprint jump |
| `case_crouchjump` | failed: stood against the obstacle (x 630, it at 640), never crouch-jumped |
| `case_ladder_crouch` | failed: under the overhang, its first waypoint, then round the plateau: no nav ladder to climb |
| `case_ladder_jump` | failed: at the ladder's foot |
| `case_ladder_swim` | failed: sank to the lake's bed and stayed |

**With NextBot2's nav ladders** (`func_simpleladder` marks, `nextbot2.world.nav_ladders`: built
once the mesh loads, saved; 2026-12-02, second full run): the other cases as above, and

| Case | Result |
|---|---|
| `case_ladder_crouch` | passed, 11.5 s |
| `case_ladder_jump` | passed, 4.4 s (on the ladder at 3.0 s) |
| `case_ladder_swim` | failed: sank to the lake's bed at its start and stayed |

The saved mesh came back with ladders 1 and 3 (ladder_crouch and ladder_swim) joined at their
foot alone, no top area; ladder_jump's whole. The swim ladder has no route up; being looked into.

Getting there found two of NextBot2's dependencies its stands-alone test does not: a host's
`Marksmanship` must give `track` (alpha, beta, gamma) and `pan` (the port holds only that the
method exists), and base_nextbot2's speech reads `ResponseRules`, published only by the response
rules' autorun, now NextBot2's (nextbot2-split-plan.md §2). The one Lua error left is the rules'
engine saying it cannot read `responserules/response_rules.txt` (a plain server ships no talker
scripts): an absence it reports as an error.

Results: `results/` (ignored by git): the VMF, BSP, vbsp's and srcds's logs, the bench's output.
