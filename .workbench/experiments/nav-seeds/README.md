# nav-seeds

**Question:** does seeding the nav generator at a spawn's origin, rather than at the floor under it, leave the spikes
and holes seen at TF2 spawns, and does dropping the seed to the floor (`sv_nav.lua`'s `SeedGround`) remove them?

On `dev_gravelpit_nav_seeds` (ns-bench: gravelpit's west spawn room, 8 spawns 32 units over the floor and 8 at 16),
generate with `navmesh.AddWalkableSeed` at each spawn, then `navmesh.BeginGeneration ()`, and count each spawn's mark
with `count_seed_marks.lua` (paste it into `lua_run`).

Results, 2026-12-02, instance 1:

| Seeds | Areas | 16 over | 32 over |
|---|---|---|---|
| at each spawn's origin | 74 | 8 holes | 8 holes |
| at the floor under each | 33 | 8 flat | 8 flat |

On the full gravelpit the 16-unit spawns raised a corner rather than leaving a hole; here both heights left holes.
The floor left uncovered after the fix is the generator's clearance beside props (the lockers on the north wall, the
east doorway), not seeds.

Status: answered. The fix is sandcastle 24dd58c.
