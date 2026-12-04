# nextbot-trace-hitboxes

**Question:** why does NextBot2's Linux trace (`nextbot2.engine.TraceLine`) stop at a NextBot's
collision box where `util.TraceLine` stops at its hitboxes, and what makes the two equal?

**Answer (2026-12-04, GMod linux64 server.so b64e4239…, engine.so 54fd916d…):** GMod's
`util.TraceLine` (server.so `0xC7FDC0`, reached from the registration that loads `"TraceLine"`
at `0x796160` through its thunk `0xC80440`) builds a `CTraceFilterLua` (vtable `0x1887E70`; its
third virtual is `xor eax, eax`, no, as the binding's on Linux), ORs `CONTENTS_HITBOX` into the
mask whatever it was given (`or ebx, 0x40000000` at `0xC80113`), calls `TraceRay` (`call [rax+0x20]`),
then, unless the trace began solid, `UTIL_ClipTraceToPlayers` (`0xB6EAC0`: each live, solid
player within 60 units of the line, `ClipRayToEntity` with `mask | CONTENTS_HITBOX`, the nearer
hit kept). The binding now does both (`trace::line_mask`, `trace::clip_to_players`, `world.rs`).
Before: 20 of 62 probe traces differed, all `MASK_SOLID` (`results/before_fix.txt`); after the
mask alone, 0 of 62 but 1 of 7840 sweep rays (a bot player's hitbox 26 units out of its 24-unit
box, `results/sweep_after_fix.txt`); after the clip, 0 of 62 and 0 of 7840 (`results/after_clip.txt`,
`results/sweep_after_clip.txt`).

**Status: answered.** The answer now lives in the code and the plan: `addons/nextsoldier/native/src/engine/trace.rs` (`line_mask`, `util_trace_line`, `clip_to_players`, each held to server.so by its tests), `engine/world.rs` (`util_line`, `trace_line_masked`), `engine/binding/linux.rs` (`TraceLineRefused` where the clip is not found), and the Status of `addons/nextsoldier/docs/nextbot2-linux-plan.md`. Delete this folder once nothing reads it (git keeps it).

Run, on the dev server (Wetsands, gm_construct, the Linux release build loaded):

```bash
.workbench/experiments/nextbot-trace-hitboxes/probe.sh          # targets, then util vs binding, MASK_SOLID and MASK_SHOT
dt gmod/mcp lua_run code="SWEEP_MASK = MASK_SOLID SWEEP_BIND_MASK = MASK_SOLID $(cat .workbench/experiments/nextbot-trace-hitboxes/sweep.lua)"
dt gmod/mcp lua_run code="$(cat .workbench/experiments/nextbot-trace-hitboxes/above.lua)"   # hits outside the bot's box
dt gmod/mcp lua_run code="$(cat .workbench/experiments/nextbot-trace-hitboxes/sight.lua) return TS.Start ()"   # then TS.Wall (), TS.Report ()
python3 .workbench/experiments/nextbot-trace-hitboxes/elfdis.py SERVER_SO dis 0xC7FDC0 0x600   # the disassembly read
```

`probe.sh` runs twice the first time: a new bot player's joining RED restarts the round, which
clears the map's entities.
