# headcrab_reach

**Question:** by the headcrab's reach rule as built (its own hull swept `LATCH_RANGE` ahead a tick, a
latch where its eyes are at least `LATCH_HEIGHT_SHARE` of the way up to the victim's), which leaps
from dead astern latch, bite or miss, against TF2's and GMod's standing and crouched bodies?

Run from the repo root: `luajit .workbench/experiments/headcrab_reach/reach.lua`. It prints its
answer; nothing is written.

**Status:** answered 2026-12-24 (docs/headcrab-class-plan.md, section 7). The permanent check is
`tests/headcrab_weapon_test.lua`, which flies the real weapon. Geometry only: no server has run it.
