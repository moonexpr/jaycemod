# long-ticks

**Question:** what makes a server tick run past 100 ms during an 8v8 AI war of bot players, and
what makes it worse with `ns_bots_follow_engine 1`?

Status: **answered 2026-12-15, but for one thing.** Nothing found is the engine follower's: the
long ticks have the same causes with either follower, and the very long ones came with both
(13 s and 918 ms with Lua's, 7.2 s with the engine's). Three causes found and fixed, a fourth
recorded; after the fixes no tick ran past 100 ms in six legs on a quiet machine. What is not
answered: the long ticks of the next morning's legs on a loaded machine ("The loaded machine"
below). Results: `results/` (ignored by git).

**Its `--follow 0` legs no longer mean anything (2026-12-16).** `ns_bots_follow_engine` is gone with the Lua follower: every leg is the engine's follower, and the rcon line setting the switch is an unknown command the server ignores.

## How to run it

The dev server (instance 1) up on its map, from the repo's root:

    .workbench/experiments/long-ticks/run.py --follow 0 1 1 0 --name baseline
    .workbench/experiments/long-ticks/run.py --follow 1 --settle 0 --seconds 60 --name start \
        --lua .workbench/experiments/long-ticks/counters.lua
    .workbench/experiments/long-ticks/report.py results/baseline-*.json --lines --totals 10

| File | What |
|---|---|
| `catch.lua` | `LongTicks`: wraps every hook and the binary's entries for a window, and keeps each tick over the threshold with what ran in it: Lua's time by hook, the longest stretches between hooks (the engine's time, or Lua no hook ran), the entries called (`engine.ComputePath`, `WS.BridgeNavGaps`, `game.CleanUpMap`, `Player:Give` and `Entity:SetModel` by what was asked for), what the engine printed, the Lua heap, and any counter's reading |
| `counters.lua` | The binary's path timers (`engine.FreePathClocks`: the search, its clearance asks of Lua, the fit, the follower) as a counter of `catch.lua`'s |
| `run.py` | Legs of a war (8v8; more only time bounded, never over 24 bots), each watched by `catch.lua` and written to `results/`; `--settle 0` watches from before the war's start |
| `report.py` | A leg's long ticks, a line each or in detail, and the window's most demanding entries |
| `follower.lua` | `FollowerWatch`: a leg from outside its hooks, wrapping nothing: each tick's length, how the bots travel, the binary's path timers over the window |
| `compare.py` | Legs for each follower watched by `follower.lua`, with the server process's CPU time; `--probe` opens the workbench's `WarProbe` too (the war's time by hook and method) |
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

- The combat classes' models and their hands are loaded by the server ahead of play
  (`sv_classes.lua`, `GM.CombatantModels`): 57 models. First with the map (the server's start
  76 s without and 106 and 108 s with on the dev server); then, so players can join meanwhile,
  one a turn once the world is up, 0.5 s apart (`GM.PrecacheSpaced`): the start 72 and 73 s,
  then 32.5 s of stalls over the next 47 s (21 ticks over 100 ms, the worst 6.9 s). A war
  started in that first minute still meets them.
- A player's clearance is its standing hull's.
- A clearance is warmed over the whole mesh before a search reads it, in Lua then and since
  2026-12-16 in NextBot2's binary (`nextbot2.locomotion.clearance`, `nextbot2_clearance_ms`, 2 a
  tick), which a search reads with no Lua; a bot's `RouteSpec` is nil until its body's is warm, as while the mesh's snapshot
  is built.
- The solid brushes are known by the map's ids (`sv_blockers.lua`), so a clean-up changes
  nothing.
- `engine.FreePathClocks([on])`, the binary's timers of its path work, off until asked for
  (`debug/timers.rs`).

## The two followers, side by side

`compare.py`, the morning after the fixes, 150 s legs (`results/clean-*`, `results/probed-*`):

- **The war's time by method** (a probed leg each, every method wrapped, so inflated): 182 ms/s
  with the Lua follower, 166 with the engine's. The follower's own share was small: `Steer`
  23.8 to 10.7 ms/s, `WalkClear` 14.1 to 1.1 (52,265 calls to 2,758), `CanWalkTo` 8.4 to 1.4.
  The rest is the same either way: `LookAround` 83 and 75, the trees 39 and 41, the drive
  orders 18 and 18.
- **What replaced it runs outside the war's hooks:** the engine's follower 19 to 22 ms/s (about
  660 updates a second, 33 µs each), the fit 0.6 to 0.9 ms/s (0.11 to 0.16 ms a path, 1.6 ms at
  worst), the search 1 ms/s more. In all the two cost about the same, which is why the war's
  share fell only by a tenth.
- **Whole ticks and the process:** the server's CPU 701, 679, 678 ms/s with Lua and 692, 743,
  626 with the engine's; tick length p50 14.6 and 14.6 ms, p95 22.0 and 21.8, p99 32.8 and
  33.5 (the mean of three legs each).
- **Travel:** 161 to 167 units a second while moving with either; moving 78, 71 and 79 % of
  the time alive with Lua, 72, 72 and 68 % with the engine's. A timed errand of one team over
  the same ground (spawn to flag, 4,850 units, 45 s a leg) was tried and dropped: too few
  arrived in either run to compare.

## The loaded machine

Five of those clean legs ran with the machine's load average at 12 to 23 and another agent's
server (26 bots) in the same bottle until 09:53. They had ticks over 100 ms with both followers:
1, 9 and 7 with Lua (the worst 191, 183 and 918 ms), 8 and 4 with the engine's (266 and
140 ms). They wrapped nothing, so what ran in those ticks is not known. What is known: the
binary's timers put the search's longest call at 8.0 ms, the fit's at 1.6 ms and the follower's
at 37 ms in those legs; as the load fell the next three legs had none over 69 ms and an idle
server none over 34 ms; and fourteen busy loops on ten cores for a minute gave one tick of
106 ms (`results/loaded-1-follow0.json`: 7 ms of it Lua), so CPU contention alone does not make
918 ms. To catch: `run.py` while a second server is up in the bottle.

## What remains

- The loaded machine's long ticks, above.

- `Links.Bridge` is still two unbudgeted calls: about 0.4 s and then about 3 s in one tick each,
  once as a map's mesh loads and whenever a map really switches a brush (cp_dustbowl's stages).
  Both take callbacks for every candidate, so each could run as a coroutine giving way from its
  callbacks once a tick's slice is spent.
- The war's own start (above).
- A Workshop weapon first given loads in its tick (`weapon_bmesa_gluon` 108 ms,
  `weapon_bmesa_satchel` 79 ms, `weapon_bmesa_tripmine` 78 ms): once a weapon a server run.
- The comparison's own 922 ms and 695 ms ticks were not caught again as such. They are the size
  of a smaller model's first load (`cwork.mdl` 1.1 s): a fit, not a proof.
