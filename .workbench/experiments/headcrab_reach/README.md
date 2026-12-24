# headcrab_reach

**Question:** by the headcrab's reach rule as built (its own hull swept `LATCH_RANGE` ahead a tick;
a first contact from behind, judged from where the crab came from, a latch at any height), which
leaps from dead astern latch, bite or miss, against TF2's and GMod's standing and crouched bodies?

Run from the repo root: `luajit .workbench/experiments/headcrab_reach/reach.lua`. It prints its
answer; nothing is written.

**Status:** answered 2026-12-24, again after the height rule was removed
(docs/headcrab-class-plan.md, section 7). No leap from dead astern bites, at any aim or distance.

| Body | Level leap latches | Falls short | The adversary's grid (touching to 400 units, pitch -40 to 88) | 100 to 200 units, pitch -10 to 20 |
|---|---|---|---|---|
| TF2 standing | 36 to 292 units | from 294 | 47.7% latch (5,679 of 11,895), 0 bite | 100% latch |
| TF2 crouched | 36 to 292 | from 294 | 42.7% latch, 0 bite | 88.5% latch, the rest pass over |
| GMod standing | 28 to 284 | from 286 | 43.7% latch, 0 bite | 94.5% latch |
| GMod crouched | 28 to 284 | from 286 | 33.5% latch, 0 bite | 52.9% latch |

What does not latch on the grid falls short, passes over the victim, or is still in the air when
the leap is spent (`LEAP_SECONDS`). The script's by-distance line starts at 28 units, where GMod's
hulls touch; TF2's touch at 36, and nearer than that they overlap, which no game allows.
`tests/headcrab_weapon_test.lua`, flying the real weapon, holds TF2's from 36. Geometry only: no server has run it.
