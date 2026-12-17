# blockers-out

**Question:** Do the binary's traces stop at what the engine's do, what does GMod tell Lua of a door, a brush or a nav area's blocked flag changing, and do NextBot2's own closures agree with the npc feature's blockers they replace?

Each script is run on dev server 1 (`dt gmod/mcp lua_run "code=$(cat FILE)"`):

- `trace_filter.lua`: a line through every door, brush and prop, by `engine.TraceLine` and `util.TraceLine`.
- `sight.lua`: what the standing bots' sight says of lines about them, against `util.TraceLine` (in a war).
- `told.lua`, `told_nav.lua`: what Lua hears as a door, a brush and the engine's blocked flag change (`TOLD` a few seconds after).

**Answered (2026-12-16), the traces:** no. The filters of a bot's sight, a flyer's way and a path's fit
answered the engine's third question yes, with which its search finds no entity: on ctf_2fort 29
`func_brush`es, 4 doors and 4 props stopped `util.TraceLine` and none stopped the binary's. Answered no,
all of them do.

**Answered, what Lua is told:** a door's `OnOpen`, `OnClose`, `OnFullyOpen` and `OnFullyClosed` outputs, sent
to `!self`, reach the `AcceptInput` hook with its `m_toggle_state` already changed; an input reaches it before
it acts; the `nav_blocked` game event comes for `func_nav_blocker` both ways and for `MarkAsBlocked`, not for
Lua's `MarkAsUnblocked`. `CNavArea:IsBlocked (team)` leaves `func_nav_blocker` out unless its second argument is
`false`, where the engine's path search does not.
