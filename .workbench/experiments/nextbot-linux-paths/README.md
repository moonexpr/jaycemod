# nextbot-linux-paths

**Question:** can NextBot2's native path cost (`nextbot2.locomotion.path_cost`, Direct) and
`engine.ComputePath` (slice 6 of `addons/nextsoldier/docs/nextbot2-linux-plan.md`) bind on GMod's
linux64 `server.so` as they bind on win64? Where are the area getter, the NavArea fields and the
engine's Path::Compute?

## How to run

`bss.py` needs `capstone` and reuses `../nextbot-trace-hitboxes/elfdis.py`. It reads `server.so`
from its file. It replays the static initialisers (`.init_array`) to rebuild the Lua method
tables that GMod writes into `.bss`, then disassembles a method's body past its wrapper:

    python3 .workbench/experiments/nextbot-linux-paths/bss.py SERVER_SO method GetCostSoFar
    python3 .workbench/experiments/nextbot-linux-paths/bss.py SERVER_SO dis 0x10D82F0 --insns 400

The Rust twin of the replay is `elf::parse_file_initialized`. The Rust tests hold the readers to
the file through it.

The live acceptance runs on the dev server with the gmod MCP's `lua_run`, each file's text as
the code (`dt gmod/mcp lua_run code="$(cat FILE)"`):

- `live_compare.lua` spawns an `npc_pathfollower` and, over 42 pairs, compares
  `engine.ComputePath` and `Path:Compute` with the native cost against GMod's `Path:Compute` with
  Lua's cost. It also prices every link of the mesh both ways. `live_read.lua` returns the
  results as JSON (`results/live_compare.json`).
- `live_walk.lua` gives a follower the longest of those routes as a task, counting
  `engine.ComputePath`'s calls. `live_walk_read.lua` returns the result (`results/live_walk.json`).


## Status

**Status: answered.** The answer is in the plan's slice 6 status
(`addons/nextsoldier/docs/nextbot2-linux-plan.md`) and in `results/`; read on 2026-12-04 from
server.so b64e4239, live on gm_construct (2031 areas).

- **Direct: yes.** Each NavArea method body asks GMod's getter with `mov edi, index; call 0xC56110`
  (`CNavArea* (int)`, null for anything else). The fields are id `0xC0`, cost so far `0x48`
  and centre `0x30`, the same as win64. ComputeAdjacentConnectionHeightChange calls `0x110C370`
  with the first area in `rdi`. `area_layout::read_itanium` reads these, and
  `test_read_itanium_holds_the_servers_file` holds them.
- **ComputePath: yes, by a port.** GCC inlined `Path::Compute` into the Lua method `Path:Compute`
  (body `0x10D82F0`). `path_compute::compute` is the SDK's, run over the engine's parts as
  `path_compute_itanium::read` finds them in that body (`test_read_holds_the_servers_file`).
- **Live: the same routes.** `engine.ComputePath` matches GMod's own `Path:Compute` with Lua's
  cost on 42/42 pairs: the same areas in order, the same segments and the same found flags. The
  native cost matches Lua's on 24,269 links, the largest difference 0.00049. A follower walked
  the longest route (46 segments) to 47.99 units of its goal in 40.65 s, on 19 `engine.ComputePath`
  calls (`results/live_walk.json`).

`results/` holds the method dumps (`method_*.txt`), the area getter, NavAreaBuildPath, the
compute body and the live results.
