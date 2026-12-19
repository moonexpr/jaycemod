# Game events

**Being replaced:** `docs/game-events-v2.md` is the agreed target (local
dispatch, no `E.Define`, self-describing encoding, a runtime check that
clients run the server's code). This file describes the code as it is.

Sandcastle's server and clients talk only through game events, modelled on
Source's `IGameEventManager` and TF2's `resource/modevents.res`. The server
fires facts ("the point was captured", "the Horsemann rose"). Each client
decides what to show and play: TF2's `clientmode_tf.cpp` works the same way,
for example playing `Halloween.HeadlessBossSpawn` when `pumpkin_lord_summoned`
arrives.

| Part | File | Job |
|---|---|---|
| Model | `gamemode/foundation/events.lua` (`foundation.events`) | Registry, field types, validation, wire format, listeners, request allowlist and rate limit. Pure; tested in `tests/events_test.lua`. |
| Adapter | `gamemode/sh_events.lua` (`WS.Events`) | Carries the registry on net2 (`docs/net2.md`). `sh_core.lua` includes it before anything else. Tested in `tests/ws_events_adapter_test.lua`. |

## The transport: net2

Since 2026-11-16 the adapter carries events on net2, not on net messages of
its own. `ws_game_event_fire` and `ws_game_event_request` are gone; every
event rides net2's one message, under the event's name.

- **The registry still decides what an event is.** `Fire` and `Request`
  hold the fields to the definition, fill the defaults and run the
  listeners, as before. The registry's own wire format (ids, typed writes)
  is no longer used.
- **A client's request is checked on arrival.** The server holds what
  arrives to the definition before any listener runs, and drops what does
  not fit. net2 admits requests at the definition's `rate`.
- **Events reach clients at the tick's end,** with the tick's other events,
  not at the moment of `Fire`. The server's own listeners still run at once.
- **`system_client_ready` now follows net2's handshake.** The client sends
  it once the server has answered its hello, a few ticks after
  `InitPostEntity`. A request made before then is held and sent then.
- **Each definition is registered with net2,** which compares the client's
  definitions with the server's as it loads and warns of a difference
  (`docs/net2.md`, "Registries"). A library's definitions are compared as a
  registry of their own, `wetsands/<library>`.
- **Numbers, vectors and angles arrive exact.** Floats are no longer cut to
  32 bits, and vectors no longer lose precision.

## API

```lua
local E = WS.Events

E.Define(name, fields, options)   -- both realms
E.Listen(name, id, fn)            -- both realms; fn(fields) on clients, fn(fields, ply) for a request on the server
E.Ignore(name, id)
E.Fire(name, fields, recipients)  -- server only
E.Request(name, fields)           -- client only; for client-sendable events
```

- `Fire` runs the server's own listeners first. It then sends the event to
  the recipients that are ready:
  - `nil`: every player
  - a team number: that team's players
  - a player
  - a list of players
  - a `Vector`: the players whose PVS holds that point
- A client is ready once its `client_ready` request has arrived
  (`WS.IsReady(ply)`). A net message sent before that point is lost, so
  bots and loading clients are skipped. Anything a joining client needs, the
  server sends when `client_ready` arrives. `sh_core.lua` does this with
  `system_library_load`, naming every library the server has included.
- On the client, `WS.LocalReady()` becomes true once the server has answered
  its hello.
- A listener `id` works like `hook.Add`'s: listening again under the same id
  replaces that listener in its place. Listeners run in the order they were
  added.
- The field types are on `WS.Events` too: `String()`, `Bool()`,
  `UInt(bits)`, `Int(bits)` (one of the bits is the sign), `Float()`,
  `Entity()`, `Vector()`, `Angle()`, `Team()` (a 10-bit uint),
  `List(type, countBits)`, `Record(fields)`, `Optional(type)` and
  `Default(type, value)`.
- Options:
  - `clientSendable = true`, which needs `rate = { count, seconds }`
  - `unreliable = true`, for high-rate snapshots small enough for one
    datagram

## Defining an event

Put the definition where the library loads, in both realms. That is the
library's `sh.lua` (`includes/<name>/sh.lua`, which its root includes before `sv.lua` and
`cl.lua`), or, for events every map needs, an always-loaded `ws/sh_*.lua`.
Name the event with a literal string. The id-collision test and the
defined-before-use test both scan the source for `Define("name"`. Reuse TF2's
event name and field names wherever TF2 has the event.

```lua
-- includes/capture/sh.lua
local E = WS.Events
E.Define("teamplay_point_captured", {
	cp = E.UInt(8),
	cpname = E.String(),
	team = E.Team(),
	cappers = E.Default(E.String(), ""),
})

-- includes/capture/sv.lua
WS.Events.Fire("teamplay_point_captured", {
	cp = index,
	cpname = name,
	team = team,
})

-- includes/capture/cl.lua
WS.Events.Listen("teamplay_point_captured", "ws_capture_view", function(fields)
	GAMEMODE:Include("rounds"):Announce(WS.TeamName[fields.team] .. " captured point " .. fields.cp, fields.team)
end)
```

Validation happens when the event is built, on the firing side:

- Every declared field must be present unless it is `Optional` or has a
  `Default`. A `Default` value is filled in, so local listeners and receivers
  see the same fields.
- No undeclared field is allowed.
- Every value must be of its declared type. Integers must be whole and fit
  their width.
- A list must be shorter than 2^countBits. Truncate long lists before firing.

A mistake raises a named error (`kind: message`):

| Kind | Meaning |
|---|---|
| `unknown_event` | No definition has that name, or no definition has the received id. |
| `bad_fields` | A field is missing, undeclared, of the wrong type, or out of range. |
| `bad_schema` | The definition itself is bad: bit width, option, default, or name. |
| `id_collision` | Two names share an id. Rename one. |
| `not_client_sendable` | A client tried to `Request` a server-only event. |

A library is included on first use, so a client defines its events when
`system_library_load` reaches it. That message travels on the same reliable, ordered
stream as every later event of the library, so definitions arrive first. Do not fire
from a library file's top level while it loads, because the clients have not
yet been told to include it. An event with `unreliable` can overtake the
reliable stream, so fire it only to players who already have its library.
No event is unreliable yet.

## Wire format

Each message is one event:

1. The id: the CRC32 of the name (IEEE, as `util.CRC` computes it) cut to its
   low 24 bits, written as `UInt(24)`. Every realm derives the same id,
   whatever order lazy loading defines events in. A collision among the
   events defined in one realm raises `id_collision` at declaration.
   `tests/events_test.lua` checks every name in the addon.
2. The fields, sorted by name, each written as its type:

| Type | Written as |
|---|---|
| string, bool, float, entity, vector, angle | `net.Write<Type>` |
| uint(n), int(n) | `WriteUInt` / `WriteInt` with n bits |
| team | `WriteUInt`, 10 bits |
| list | its count as `UInt(countBits)`, then each item |
| record | its fields, sorted by name |
| optional | a presence bit, then the value if present |

A defaulted field is always written, with its default filled in.

## Client-sendable events

Only an event defined with `clientSendable = true` and a `rate` may go from a
client to the server. Building a request for any other event on the client
is our own bug (`not_client_sendable`).

The server's `ReadRequest` refuses three things:

- an unknown id
- an event that is not client-sendable
- a request over its rate: a token bucket per player per event, holding
  `rate.count` and refilling at `rate.count` per `rate.seconds`

A refused request is dropped quietly, because it is the client's mistake.
`developer 1` prints the refusals. An admitted request runs the server's
listeners with `(fields, ply)`. The fields have the declared types, but what
they say is the client's word, so a listener checks what they mean (for
example, whether the player may do that now).

## The events

Always loaded (`ws/`):

| Event | Defined in | Fields | Fired by / heard by |
|---|---|---|---|
| `client_ready` (client-sendable, 2 per 10 s) | `sh_events.lua` | none | a client at `InitPostEntity`; the adapter marks the player ready, and `sh_core.lua` answers with `system_library_load` |
| `system_library_load` | `sh_core.lua` | `names` list(string, 16) | the server as it includes a library with a client half (the hook `LibraryIncluded`); clients include those libraries |
| `teamplay_broadcast_audio` | `sh_announcer.lua` | `team`, `sound`, `others` (default false) | `WS.BroadcastSound`, `BroadcastSoundToOthers`; the client plays the sound if `foundation.teams.HearsBroadcast` says its player hears it (`UNASSIGNED` means everyone) |
| `announcement` | `sh_announcer.lua` | `text`, `team` (default `UNASSIGNED`) | `WS.Announce`; the rounds view draws it |
| `gameplay_chat` | `sh_gameplay.lua` | `title`, `lines` list(string, 8) | the gamemode controller; chat |
| `gameplay_transition_cancelled` | `sh_gameplay.lua` | `sounds` list(string, 8) | the gamemode controller; clients stop the sounds |
| `nodegraph_debug` | `sh_nodegraph.lua` | `source`, `nodes` {pos, zone}, `links` {a, b, human} | the nodegraph code; the admin overlay |
| `npc_ragdoll_create` | `sh_npc_ragdolls.lua` | `body`, `model`, `skin`, `bodygroups`, `force`, `pose` (optional) {pos, ang, vel} | `sv_npc_ragdolls.lua` to the body's PVS; `cl_npc_ragdolls.lua` builds the ragdoll |

Per library (`includes/<name>/sh.lua`):

| Event | Library | Fields | Fired by / heard by |
|---|---|---|---|
| `teamplay_point_captured` | capture | `cp` uint8, `cpname`, `team`, `cappers` | capture controller on a sounding capture; the capture view announces "RED captured point N" |
| `teamplay_capture_blocked` | capture | `cp`, `cpname`, `team` (the defenders) | capture controller; the capture view adds "BLU defended X" as a round notice (for a point with a name) |
| `teamplay_timer_time_added` | rounds | `team`, `seconds_added` int32 | rounds controller; the rounds view flashes +m:ss |
| `pumpkin_lord_summoned`, `pumpkin_lord_killed` | npc | none | the Horsemann as it rises and once gone; the npc view plays `Halloween.HeadlessBossSpawn` / `HeadlessBossDeath` and prints TF2's line |
| `eyeball_boss_summoned`, `eyeball_boss_killed`, `eyeball_boss_escaped` | npc | `level` int16 | a map's MONOCULUS (never a spell's); `Halloween.MonoculusBossSpawn`, `MonoculusBossDeath`, `EyeballBossEscaped` and TF2's lines |
| `eyeball_boss_escape_imminent` | npc | `level`, `time_remaining` uint8 | at 60, 30 and 10 s left; `Halloween.EyeballBossEscapeSoon`, or `EscapeImminent` at 10 s or less, and TF2's line |
| `merasmus_summoned`, `merasmus_killed`, `merasmus_escaped` | npc | `level` int16 | Merasmus; `Halloween.MerasmusBossSpawn` (none when killed: his death music is broadcast as he falls), `EyeballBossEscaped`, and TF2's lines in his colour |
| `merasmus_escape_warning` | npc | `level`, `time_remaining` uint8 | at 60, 30 and 10 s left; as MONOCULUS's warning, with his words |
| `halloween_bomb_head` | npc | `player` entity, `duration` float (0: gone) | Merasmus's bomb heads; the npc view hangs the bomb on the player's head, and its carrier reads TF2's orders |
| `nb_debug_state`, `nb_debug_path`, `nb_debug_cost`, `nb_debug_behavior`, `nb_debug_nav`, `nb_debug_npc_removed` | nbdebug | see `includes/nbdebug/sh.lua` | the nbdebug controller to subscribed admins; the overlay |
| `aiwar_debug` | nbdebug | `fire_teams`, `spheres`, `lanes`, `soldiers` | the aiwar controller to AIWAR-layer admins; the overlay |

`foundation.npc.boss_events` names the boss events and decides each client
cue. The boss models fire them through the boss port's `FireGameEvent`.
