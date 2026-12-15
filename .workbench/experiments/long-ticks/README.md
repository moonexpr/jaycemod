# long-ticks

**Question:** what makes a server tick run past 100 ms during an 8v8 AI war of bot players, and
what makes it worse with `ns_bots_follow_engine 1`?

Status: **answered 2026-12-14.** Nothing found is the engine follower's: the long ticks have the
same causes with either follower, and the two very long ones of the comparison
(`docs/indev-review.md`, "the two followers compared") fit the second and third below, which fell
in whichever leg first met them. Four causes, three fixed, one recorded; what is left is under
"What remains". Results: `results/` (ignored by git).

## How to run it

The dev server (instance 1) up on its map, from the repo's root:

    .workbench/experiments/long-ticks/run.py --follow 0 1 1 0 --name baseline
    .workbench/experiments/long-ticks/run.py --follow 1 --settle 0 --seconds 60 --name start \
        --lua .workbench/experiments/long-ticks/counters.lua
    .workbench/experiments/long-ticks/report.py results/baseline-*.json --lines --totals 10

| File | What |
|---|---|
| `catch.lua` | `LongTicks`: wraps every hook and the binary's entries for a window, and keeps each tick over the threshold with what ran in it: Lua's time by hook, the longest stretches between hooks (the engine's time, or Lua no hook ran), the entries called (`engine.ComputePath`, `WS.BridgeNavGaps`, `game.CleanUpMap`, `Player:Give` and `Entity:SetModel` by what was asked for), what the engine printed, the Lua heap, and any counter's reading |
| `counters.lua` | The binary's path timers (`engine.PathTimers`: the search, its clearance asks of Lua, the fit, the follower) as a counter of `catch.lua`'s |
| `run.py` | Legs of a war (8v8; more only time bounded, never over 24 bots), each watched by `catch.lua` and written to `results/`; `--settle 0` watches from before the war's start |
| `report.py` | A leg's long ticks, a line each or in detail, and the window's most demanding entries |
| `brushes.lua` | `BrushWatch`: the npc feature's list of solid `func_brush`es each time it changes, by entity index and by the map's ids |
| `stall.lua` | `StallWatch`: a debug hook timing every call from Lua into C. It saw none on this server (LuaJIT ran the hook for no C function here): kept as a record of what did not work |

## What a long tick was

Each long tick, read from `results/` (`report.py --lines`):

1. **A path search reading a hull's clearance with no verdicts** (100 to 250 ms, either follower,
   several a war). `engine.ComputePath` asks Lua (`navgenplus.clearance`'s `Area` and `Link`,
   several hull traces each) for every area and link it meets that the hull's memo has no verdict
   for. The binary's timers: 221 ms of search of which 214 in 2,642 asks; 151 of which 147 in
   2,157; 89 of which 88 in 475. The fit took at most 1 ms and the follower 0.1 ms a call. Two
   things kept the memo cold: it was forgotten at every war's start (4 below), and it was kept by
   the player's collision bounds, so a bot asking while ducked filled a second memo (48 by 62)
   from nothing, and was routed as a body shorter than walks.
2. **A player model first set in play** (2 to 7 s, once a model a server run). `Entity:SetModel`
   of a combat class's Workshop model not yet loaded reads it from disk in that tick:
   `marine.mdl` 6.9 s, `scientist_cleansuit.mdl` 2.9 s, `engineer.mdl` 2.0 s, the hands 120 to
   180 ms; three in one tick made one of 13 s. `util.PrecacheModel` loads the same (5.7 s for
   `marine_old.mdl`) and the `SetModel` after it took 0.2 ms.
3. **The mesh's sprint jumps looked for again** (3.0 to 3.4 s, once a war, 4 to 5 s after its
   start), and the seams before them (360 to 380 ms in `WS.BridgeNavGaps`). `navgenplus`'s
   `Links.Bridge` looks for its candidates in one call each (`NavGaps.Candidates`, then
   `NavGaps.SprintCandidates` as the seams' timer ends: the stall follows its print of "linked 0
   of 130 seams"). It ran at every war's start because of 4.
4. **The solid brushes signed by entity index.** The npc feature bridges the mesh again and
   forgets every hull's clearance when the set of solid `func_brush`es changes
   (cp_dustbowl's stages). A war's start cleans the map up, which makes each brush again under
   another entity index: `brushes.lua` saw the list change from 311,312,... to 1403,1404,... with
   the map's own ids (1668,1669,...) and their solidity the same. So every war began with 3 and
   with 1's cold memo.

The war's start also has ticks of its own, measured and left: `game.CleanUpMap` 360 to 380 ms
(the engine's), and 520 to 690 ms in `Think/ws_slow_transactions` with 115 to 360 ms in
`Think/ws_aiwar_bots` in its first two seconds (the war's own setup).

## What was done

- The combat classes' models and their hands are loaded as the map loads
  (`sv_classes.lua`, `GM.CombatantModels`): 57 models, the server's start 76 s without and
  106 s with on the dev server.
- A player's clearance is its standing hull's (`navgenplus.clearance`).
- A clearance is warmed over the whole mesh before a search reads it: `WarmUp`, `IsWarm`,
  `WarmNext`, run by `navgenplus.mesh` from when one is first asked for, `mp_nav_clearance_ms`
  (2) a tick; a bot's `RouteSpec` is nil until its body's is warm, as while the mesh's snapshot
  is built.
- The solid brushes are known by the map's ids (`sv_blockers.lua`), so a clean-up changes
  nothing.
- `engine.PathTimers([on])`, the binary's timers of its path work, off until asked for
  (`debug/timers.rs`).

## What remains

- `Links.Bridge` is still two unbudgeted calls: about 0.4 s and then about 3 s in one tick each,
  once as a map's mesh loads and whenever a map really switches a brush (cp_dustbowl's stages).
  Both take callbacks for every candidate, so each could run as a coroutine giving way from its
  callbacks once a tick's slice is spent.
- The war's own start (above).
- A Workshop weapon first given loads in its tick (`weapon_bmesa_gluon` 108 ms,
  `weapon_bmesa_satchel` 79 ms, `weapon_bmesa_tripmine` 78 ms): once a weapon a server run.
- The comparison's own 922 ms and 695 ms ticks were not caught again as such: nothing over 250 ms
  was seen that is not one of the above.
