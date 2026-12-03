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

**With NextBot2's nav ladders** (`nextbot2.world.nav_ladders`: built from the map's
`func_simpleladder`s once the mesh loads, joined both ways, saved; 2026-12-03, third full run): the
other cases as above, and every ladder case passes:

| Case | Result |
|---|---|
| `case_ladder_crouch` | passed, 11.5 s |
| `case_ladder_jump` | passed, 4.4 s (on the ladder at 3.0 s) |
| `case_ladder_swim` | passed, 5.7 s (on the ladder at 3.3 s) |

Found on the way: `func_simpleladder` is a built-in class on GMod's server (a Lua entity of the name
never spawns), whose generator still builds no nav ladder of it, so its `Open` keyvalue is read
through `EntityKeyValue`; `CNavLadder:ConnectTo` puts a top area in the slot its side calls for
(forward, behind, left or right) and clears what `SetTopForwardArea` set; and a waypoint in open
water (200 over the bed) has no nav area near enough for a path to end at (the swim case's first
point, now on the bed at the ladder's foot).

**With NavGen+'s smoothing** (corners, notches, merge as the mesh loads; 2026-12-03, fresh mesh):
"3 corners put back, 10 areas grown to the walls, 47 merged into 13", no Lua error of it. Five
pass as before (swim, sprint, the three ladders); `case_crouchjump` fails as before;
`case_corners` still stops after wp6, at the bend below: the notch pass grows a side only when
the whole side's strip is clear, and the side running past the pillar is not.

**With NavGen+'s holes** (`navgenplus.holes`, the plain host's body the walker's ±16; 2026-12-03,
fresh mesh): "5 laid in holes", no Lua error of it. `case_corners` **passes**, all ten
waypoints in 71.2 s; swim, sprint and the three ladders pass as before; `case_crouchjump` fails as
before (its obstacle is an entity the mesh does not know).

**With pass-beside** (NextBot2's `PassBeside` on the case walker, `case_pillar` added; 2026-12-03,
fresh mesh): all pass but `case_crouchjump`, as before: `case_pillar` in 6.2 s ("round a top"),
`case_sprint` in 30.4 s (46.6 before), `case_corners` in 70.6 s. `case_pillar`'s corridor is meshed
by the bench (`plain_bench.lua`'s `PillarMesh`: west, east and the pillar's top, joined only over
the top), so it proves the fallback, not that the generator leaves such a hole. Adding its
corridor moved the generator's grid and with it `case_sprint`'s 160 gap, laid from inside the
areas as 191 and past the walker's run: sprint jumps are now laid from ledge to ledge
(`navgenplus.gaps`' `SprintCandidates`, a floor's reach). `BENCH_CASES="case_a case_b"` runs
named cases alone; the traced cases log each second's path goal and their `beside` steps.

**Why `case_corners` failed** (before the holes pass) (2026-12-03, probed live): not the walker. At bend 7 GMod's generator
laid no floor beside the pillar by the east gap: the gap's area (143) and wp7's corridor (775 and
on) join only through area 718, 25 square on the pillar's top (z 128), which the path cost refuses.
A standing player hull fits north of the pillar (48 clear), so it is the generator's miss; the
other bends' identical pillars were meshed by where its grid fell. With the search bounded (4096)
wp7 is not found and the path ends at the area nearest it (723), across the wall, where the bot
stays; unbounded, the route goes back round the whole serpentine and in from its far end.

Getting there found two of NextBot2's dependencies its stands-alone test does not: a host's
`Marksmanship` must give `track` (alpha, beta, gamma) and `pan` (the port holds only that the
method exists), and base_nextbot2's speech reads `ResponseRules`, published only by the response
rules' autorun, now NextBot2's (nextbot2-split-plan.md §2). The one Lua error left is the rules'
engine saying it cannot read `responserules/response_rules.txt` (a plain server ships no talker
scripts): an absence it reports as an error.

Results: `results/` (ignored by git): the VMF, BSP, vbsp's and srcds's logs, the bench's output.
