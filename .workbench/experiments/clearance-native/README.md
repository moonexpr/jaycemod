# clearance-native

**Question:** Does NextBot2's binary find the same areas and links a hull fits as the Lua measurer it replaces, over a whole mesh, and what does it cost?

**Status:** answered 2026-12-16: the same, every one, and ten times faster. The Lua measurer is gone
(`navgenplus.clearance`'s `New`), so `compare.py` runs only where both stand: the binary of this
change over the Lua of superproject 7ecf803a.

| Map | Areas | Links | Bodies | Verdicts that differ | Lua, war bot | Binary, war bot |
|---|---|---|---|---|---|---|
| ctf_2fort | 902 | 4,293 | 6 | 0 | 459 ms | 45 ms |
| cp_dustbowl | 2,086 | 10,245 | 6 | 0 | 884 ms | 87 ms |

The bodies: a war bot's hull (48 by 82, crouched 62), the same never crouched, a player's (32 by
72, crouched 36), one that climbs 64, one 80 wide, one 16 by 30.

The first run differed on 6 links for the war bot and 19 for the wide body, all beside solid
`func_brush`es: the binary's trace went through every entity. `CEngineTraceServer::TraceRay` asks the
filter's third virtual (+0x10) and, answered yes, traced no entity there; the clearance's own
filter answers no.

## Files

| File | |
|---|---|
| `compare.py` | Runs `compare.lua` for each body on the server instance 1 runs: `compare.py --name MAP` writes `results/MAP.json`. The binary's times after the first body are for every body so far, since forgetting drops them all |
| `compare.lua` | One body measured by both over the mesh, each verdict compared |
| `read_methods.py` | Disassembles GMod's `NavArea` methods, as the area layout's offsets were found |
