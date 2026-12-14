# routes

**Question:** what do the server's route searches cost, and do they answer the same when told the
blockers and spawn rooms as data up front instead of asking Lua rules area by area? Searches are
recorded live and replayed offline under plain LuaJIT.

| Script | Does |
|---|---|
| `record_routes.lua` | Records the server's route searches (WSRouteRecord) |
| `capture_routes.lua` | Captures routes as the war walks them (WSRouteCapture) |
| `capture_nav_section.lua` | A section of the mesh as a test fixture |
| `route_replay.lua` | Replays a record offline: cost, and whether each replay matched |
| `route_told_check.lua` | Asked rules against told data, on the live mesh |

Results: `results/recorded/` (ignored by git). Status: closed 2026-12-13, unanswered by these
scripts, which no longer run. `record_routes.lua` and `route_replay.lua` read
`nextsoldier.locomotion.route_record` and `reach_memo`, which left NextSoldier on 2026-12-01
(moonexpr/jaycemod#25), and WetSands' route searches no longer keep a reach memo.
`route_told_check.lua` and `capture_routes.lua` hand the search a path strategy, limits and a
bot; the search (`graph.meshsearch`, once `wetsands.navsearch`) now takes a pricer
(`nextsoldier.locomotion.path_walker`'s `NewPricer`, or `LengthPricer`), and the strategies are
NextSoldier's (`nextsoldier.locomotion.path_hl2`). NextSoldier's
`nextsoldier.debug.route_record` (`nb2_routes record | stop | dump`) records base_nextbot2's
engine searches in its own format, for whoever asks the cost question again.
