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

Results: `results/` (ignored by git): the VMF, BSP and vbsp's log.
