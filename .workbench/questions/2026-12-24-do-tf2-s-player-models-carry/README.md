# Do TF2's player models carry every activity that playing them natively needs: ACT_MP_<MOVE>_<SLOT> for each weapon slot, and the loser state's?

**Status:** parked · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-do-tf2-s-player-models-carry`

## What would answer it

The activity list of each of the nine models/player/<class>.mdl, read from the model itself (Model Viewer in game, or pull request 18's mdl_rig.py), set against the acts docs/universes-plan.md §3.3 names.

## Evidence

1. file `docs/universes-plan.md`: `evidence/01-universes-plan.md`

## Where it stopped

Assumed yes, from the Workshop addon 2762448732, whose TranslateActivity hook returns these acts on the mounted models; no model was read. docs/universes-plan.md §3.3 and §6 rest on it.

**Needs:** TF2's content: a dedicated server or client with TF2 mounted (cl_model_viewer models/player/scout.mdl), or the .mdl files for mdl_rig.py. Check before phase 4.
