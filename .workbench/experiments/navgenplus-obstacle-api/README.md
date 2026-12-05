# navgenplus-obstacle-api

**Question:** does GMod's Lua give NavGen+'s obstacles what phase 1 assumes
(docs/navgenplus-obstacles-plan.md §3): a nav area blocked and unblocked from
Lua, a block that outlasts the engine's own re-check, and a settled prop's
collision convexes and sleep?

| Script | Runs |
|---|---|
| `probe.lua` | On a map with a nav mesh: which `CNavArea` and `PhysObj` methods exist, an area blocked from Lua, a crate dropped on another area; its state kept in `NAVGENPLUS_PROBE` |
| `probe_after.lua` | Some seconds later: whether the block held, the crate's sleep, mass and convexes; takes both back |

Run: `dt gmod/lua -f probe.lua`, wait (`lua_wait` on `NAVGENPLUS_PROBE.ready`), then
`dt gmod/lua -f probe_after.lua`. Each returns JSON.

Results: `results/` (ignored by git). Status: open.
