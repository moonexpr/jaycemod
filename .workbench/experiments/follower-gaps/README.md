# follower-gaps

**Question:** where is the engine's `PathFollower` on NextBot2's native `PlayerLocomotion`
(`ns_bots_follow_engine 1`) slower than, stalled against or failing against Lua's
`path_delegate` (0) for the AI war's bot players, on single routes and in an 8v8 war?

Status: **answered 2026-12-15.** Two gaps, both in the war and neither on a route walked alone;
both closed, after which the engine's follower is level with or ahead of Lua's on every measure
taken here, and the switch is on by default. Nothing of `sv_model`'s steering was ported: no leg
showed a need for it. Results: `results/` (ignored by git).

**Its `--follow 0` legs no longer mean anything (2026-12-16).** The Lua follower and `ns_bots_follow_engine` are deleted: every leg is the engine's follower (`tour.lua` and `war_watch.lua` record `follow = 1` where there is no switch to read). `run.py war --follow 1` and `tour --follow 1` still run, and are what the deletion was checked with, on win64 and (`--instance`) on a live linux64 server.

## How to run it

The dev server (instance 1) up on ctf_2fort, from the repo's root:

    .workbench/experiments/follower-gaps/run.py tour --follow 0 1 1 0 --seed 11 --routes 64 --name sweep
    .workbench/experiments/follower-gaps/run.py war --follow 0 1 1 0 --seconds 150 --name war
    .workbench/experiments/follower-gaps/compare.py results/sweep-*.json [--all]
    .workbench/experiments/follower-gaps/rests.py results/sweep-*.json --routes 20 --track

| File | What |
|---|---|
| `tour.lua` | `FollowerTour`: BLU's war bots (`player_beachbot`, the war running) set down on a route's start and pinned to its goal (`ns_bots_goto`'s pin), route after route, by whichever follower the switch names. Routes are drawn by a seed (nav area centre to centre, 600 to 3200 apart, none in a spawn room). RED waits in its spawn, every bot is invulnerable, a walker is told of no enemy and every walker runs at one speed, so a leg is a walk |
| `war_watch.lua` | `WarWatch`: a window of an ordinary war: the observer's recoveries, walks stalled (with where, and what the follower was at the tick before), routes failed, the engine's own `OnStuck`, stuck spells (a bot with a route and no fight that moved under 32 units in 8 s), deaths by cause, how many are enlisted |
| `run.py` | Legs of either, each a war started and ended; `tour` and `war` |
| `compare.py` | The sweep's legs side by side, a route a line, and which are gaps |
| `rests.py` | Where the bots of given routes stood still, and their tracks |
| `one_route.lua` | `OneRoute`: one route asked of a war bot's own search, with the fit and without |
| `spot_watch.lua` | `SpotWatch`: what the bots standing by a spot are doing: their paths' first points, the doors beside them |

Three things spoilt the first sweeps and are held out of the tour now: fights (a walker
stopped to shoot RED's bots, pinned or not: 43 s of a 53 s leg), the classes' speeds (a route's
two legs went to different bots, one at 272 units a second and one at 164), and spawn rooms (a
bot set down in the enemy's has no route out and is put back in its own by the observer, which
read as "arrived").

## The routes: no gap

64 routes, each walked twice by each follower (seed 11, before either fix):

| | Lua | Engine |
|---|---|---|
| Arrived, of 128 legs | 109 | 108 |
| The 53 routes both always finished, seconds at the mean of each route's runs | 960 | 864 |
| Stalls (under 20 units a second for half a second), seconds stalled | 102, 358 s | 121, 353 s |
| Jumps | 79 | 146 |

- The engine's follower is a tenth faster over what both finish. Lua's cuts a corner the
  engine's goes round on one route (5.7 s against 6.3 and 9.0, the 9.0 with two seconds of
  dithering at a corner, once in two runs).
- Every other difference was the tour's own: the route out of an enemy spawn room above. With
  spawn rooms out (64 other routes, once each, after the fixes): Lua 53 arrived, 6 timed out;
  the engine's 56 arrived, 1 timed out; 812 s against 735 s over the 52 both finished.
- Both strand in the same places, which are no follower's: the stair of nav area 399 on RED's
  side (near 995 2264 165: Lua's legs ended there on 5 routes, the engine's on 3, having taken
  another way on the rest), and 5 starts neither leaves.

So on a route walked alone the engine's follower lacks nothing Lua's steering gives.

## The war: two gaps

8v8, 150 s from 40 s in, legs in the order 0, 1, 1, 0 (before) and 1, 0, 0, 1 (after):

| | Recoveries | Walks stalled | Stuck spells | Deaths, by hazard | Enlisted | Moving | p99, worst tick |
|---|---|---|---|---|---|---|---|
| Before, Lua | 5, 4 | 10, 12 | 3 (28 s), 0 | 10, 11; 0 | to 16 | 72, 76 % | 25.7, 51; 26.6, 58 ms |
| Before, engine | 9, 10 | 189, 254 | 5 (72 s), 12 (166 s) | 10, 10; 0 | to 16 | 73, 59 % | 26.8, 57; 26.5, 68 ms |
| After, Lua | 2, 5 | 19, 16 | 2 (16 s), 3 (26 s) | 9, 13; 0 | to 16 | 72, 74 % | 25.6, 49; 25.7, 54 ms |
| After, engine | 1, 1 | 0, 0 | 2 (20 s), 0 | 14, 13; 0 | to 16 | 73, 70 % | 27.9, 53; 26.1, 71 ms |

(Enlisted is sampled every 2 s and dips to 9 to 14 between waves with either follower. A middle
pair of legs, after the first fix alone and with arrival told by the bot's distance from its
path's end in Lua: engine 2 and 4 recoveries, 27 and 36 walks stalled, no stuck spell.)

1. **A climb onto nothing, in RED's spawn doorway.** The mesh holds two slivers 19 units above
   the floor in the upper spawn's door (areas 2171 and 2172, 10 by 25, at z 275 over a floor at
   256), with nothing under them while the doors are open. The engine's path crosses the
   doorway as a `CLIMB_UP` onto one and a `DROP_DOWN` off it, and its follower takes a climb
   for reached only once the bot's feet are a step above the foot: it stood each bot at the
   threshold, the next behind it. Of the engine's legs' 17 stuck spells 13 were at that door
   (8 to 22 s each, four bots at once), and 11 of their 19 recoveries; Lua's delegate walks the
   points whatever their heights. No route of the sweep crosses it (BLU's walkers have no way into
   RED's spawn), which is why the routes showed nothing.
   - Closed in the fit (`nb_locomotion/path_fit.rs`' `level`, run before the legs are fitted):
     a climb whose top has floor within a step of its foot is laid as a walk, its top on that
     floor, and written back as a segment on the ground.
2. **A path walked to its end read as a walk stalled.** The follower lets a path go at its
   end as well as on failing, and the port called both a stall: the trees heard `OnStuck` and
   the route was planned again, 189 and 254 times a leg against Lua's 10 and 12. Telling them
   apart in Lua by where the bot stands at its next look does not work: by then its drive,
   sent nowhere, has moved it 50 to 100 units on (23 units from the path's end in the tick
   before, every time).
   - Closed in the binary: the drive judges a path's end in the tick its follower lets go
     (`nb_player/follow.rs`' `judge_outcome`), and `engine.PathOutcome (ply)` answers
     "arrived" or "failed". Arrived, the port holds the route as one walked; failed, the walk
     stalled; no word, the path is only dropped.

After both, the engine's follower reported no failed path in 300 s of war: its own stuck rule
(the drive's crouch jump) and the observer are what a wedged bot has. The engine's own stuck
monitor (`OnStuck` on the class) fired in no leg, with either follower.

## What was not looked at

- cp, pl and koth maps; a ladder; a real `CLIMB_UP` (ctf_2fort's paths have sprint jumps,
  `JUMP_OVER_GAP`, and the phantom climb only).
- 12v12.
- linux64, where the binary follows no path and the bots keep Lua's.
- The stair of area 399, which strands both.
