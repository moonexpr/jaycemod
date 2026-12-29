# On a TF2 body, do Sandcastle's carry gesture and Wetsands' loser hook return activities the model has no sequence for?

**Status:** parked · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-on-a-tf2-body-do-sandcastle`

## What would answer it

A TF2-bodied player carrying a prop and one on the losing team at round end, watched in game; or the two activity sets checked against the models' activity lists.

## Links

- depends-on `2026-12-24-do-tf2-s-player-models-carry`: Both are settled by reading the same nine models' activity lists.

## Where it stopped

Assumed yes: both return ACT_HL2MP_* (S/gestures/player_use.lua:437, W/sh_core.lua:339) and both answer before the player class does, and a TF2 skeleton has no HL2MP sequences. Not checked on a model. The plan gives each a TF2 answer or has it step aside (§3.3).

**Needs:** The same as the activity question: TF2's content and a look in game. Check during phase 4.
