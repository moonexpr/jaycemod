# navgenplus-obstacle-api

**Question:** does GMod's Lua give NavGen+'s obstacles what phase 1 assumes
(docs/navgenplus-obstacles-plan.md §3): a nav area blocked and unblocked from
Lua, a block that outlasts the engine's own re-check, and a settled prop's
collision convexes and sleep?

| Script | Runs |
|---|---|
| `probe.lua` | On a map with a nav mesh: which `CNavArea` and `PhysObj` methods exist, an area blocked from Lua, a crate dropped on another area; its state kept in `NAVGENPLUS_PROBE` |
| `probe_after.lua` | Some seconds later: whether the block held, the crate's sleep, mass and convexes; takes both back |
| `probe_cleanup.lua` | A block and a crate through `game.CleanUpMap ()`: the block right after and 5 s on, whether `EntityRemoved` ran; its answer in `NAVGENPLUS_CLEANUP` |
| `probe_trace.lua` | Run twice (a crate dropped, then sampled once asleep): whether the walker's standing trace, `smooth.lua`'s, meets a settled prop |

Run: `dt gmod/lua -f probe.lua`, wait (`lua_wait` on `NAVGENPLUS_PROBE.ready`), then
`dt gmod/lua -f probe_after.lua`. Each returns JSON. `dt gmod/lua -f probe_cleanup.lua`, then
`lua_wait` on `NAVGENPLUS_CLEANUP.ready` and return `util.TableToJSON (NAVGENPLUS_CLEANUP)`.

Results: `results/` (ignored by git). Status: answered (2026-12-05), GMod's Linux x64 server
in Docker, `gm_construct` (2031 areas), Wetsands:

- `CNavArea:MarkAsBlocked ()` with no argument blocks an area (`IsBlocked ()` and
  `IsBlocked (-2)` both true); held 65 s through the engine's own re-checks, on an empty
  server; `MarkAsUnblocked ()` clears it.
- `SplitEdit`, `MergeEdit` and `MarkObstacleToAvoid` are not on `CNavArea` in Lua: phase 2
  needs the binary for them, as planned.
- `PhysObj:GetMeshConvexes ()` gives each convex as a triangle soup of `{ pos }`s in the
  object's local space: a `wood_crate001a` is 1 convex, 36 points (12 triangles), its corners
  at about ±20. Points repeat; a silhouette dedupes them or takes them as they are.
- The crate dropped 48 above the floor was asleep within 2 s (`IsAsleep`), mass 30, motion on.
- The first crate spawned right after the map came up was gone 8 s later, likely swept by the
  round's cleanup; one spawned after stayed. Phase 1's registry must hear a prop removed.
- `game.CleanUpMap ()` (what a Wetsands round's start runs, `rounds/sv_effects.lua:177`) leaves a
  Lua block standing: still blocked right after and 5 s on, twice over. A prop it sweeps runs
  `EntityRemoved` at once (its `IsValid` still true until the frame ends). So a block is
  cleared only by whoever set it, on `EntityRemoved`, or it outlives the round.
- The engine's flag has other writers already: Wetsands' `features/npc/sv_blockers.lua:200`
  runs `MarkAsUnblocked ()` on every area under a `func_door` each refresh, and the map's
  `func_nav_blocker`s set it. A block NavGen+ set there would be wiped within a refresh.
- The walker's standing trace (`smooth.lua`'s `Standable`: the host's solid mask, 33701899, no
  filter) meets a settled `wood_crate001a` (2026-12-06): over its centre the floor trace lands
  on its top, 40.3 above the floor; 24 out from its centre the body trace hits it; 40 and past,
  free. The crate's half-width (20) and the walker's (16) make 36: the trace gives the
  silhouette's inflation itself. A traced raster takes a floor off the area's plane by more
  than a step as covered.
