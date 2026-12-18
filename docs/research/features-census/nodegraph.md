# nodegraph

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`, nextsoldier `b8b022b`, foundation
`f6d204e`). Paths under `gamemode/` are `addons/sandcastle/gamemodes/wetsands/gamemode/`. No
`main`-era draft existed.

**What it is:** a tool that makes an HL2 AI node graph for the map from its nav mesh (ground nodes
from hiding spots and walkable area centres, air nodes `AIR_HEIGHT` 72 over them for HL2's flyers),
checks each link with hull traces, and writes the engine's `.ain` to
`data/sandcastle/nodegraphs/<map>.dat`, for an admin to copy into `maps/graphs/` by hand
(`features/nodegraph/sv.lua:1-25`). It is **switched off**: `OFF = { nodegraph = true }`
(`includes/system/features.lua:31-34`, "not needed now"), and the loader refuses it
(`features.lua:235`).

**Size:** 677 lines in 2 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `features/nodegraph/sv.lua` (generation coroutine, `.ain` writer, overlay snapshot) | 561 |
| sh | `sh_nodegraph.lua` (root glue: `ws_nodegraph_max_nodes`, the four `ws_nodegraph_*` commands, the Utilities menu panel, `game_nodegraph_debug` and its client overlay) | 116 |

## State it holds

`Controller.job` (the generation coroutine while it runs, `BUDGET` 4 ms a tick), `graph` (the graph
last generated this map), `installed` (the installed `.ain`, read for the overlay)
(`sv.lua:29-34`). Per map; nothing persists but the `.dat` file.

## Wiring

- `shared.lua:82` includes `sh_nodegraph.lua`, whose line 7 returns at once while
  `system.features.OFF.nodegraph`: so on `indev` the convar, commands, menu panel, event and overlay
  are **never made**.
- Were it on: `ws_nodegraph_generate`, `_destroy`, `_debug`, `_status` would load the feature
  (`sh_nodegraph.lua:50-62`) and call `Generate`, `Destroy`, `ToggleDebug`, `Status`; `Think
  ws_nodegraph` steps the job (`sv.lua:551`); it fires `game_nodegraph_debug` to admins.

## Inbound: who uses it

**Nothing reaches it in the game.** Searched on `indev` across the gamemode, every linked addon and
the workbench: `WS.Feature ("nodegraph")` appears only in `sh_nodegraph.lua:50`, behind the early
return. What still names it:
- `includes/settings.lua:49`: `SETTINGS:Range ("ws_nodegraph_max_nodes", 64, 8192, NEXTSOLDIER)`, a
  menu setting for a convar that is never created while the feature is off (inferred effect: the
  settings menu offers a slider that changes nothing; not checked in game).
- Tests (below).
- `nextbot_cscanner` (`nextsoldier/lua/entities/nextbot_cscanner/init.lua:10`) flies "over the map's
  air nodes (... the nodegraph feature's or a mapper's)": it reads `maps/graphs/<map>.ain` through
  `nextbot2.locomotion.flight.Routes` (`flight.lua:36-45`, foundation's `nodegraph.Decode`). With the
  feature off, only a mapper's graph serves it, else it flies straight.

## Outbound: what it uses

foundation's `nodegraph` global (235 lines: `PickNodes`, `Candidates`, `Bridges`, zones, `.ain`
encode/decode); GMod's `navmesh`, `util.TraceHull`/`TraceLine`, `file`; `WS.Events`, `WS.Can`.

## Client side

Only in `sh_nodegraph.lua`: the Utilities → Sandcastle → "AI Node Graph" panel and the
`PostDrawTranslucentRenderables ws_nodegraph_debug` overlay. Both behind the early return.

## Tests

- `features_nodegraph_test.lua`: loads `features/nodegraph/sv.lua` by `loadfile` (line 126) over a
  fake world; holds ground and air nodes and links.
- `games_system_features_test.lua:284-289`: the feature is off and the loader refuses it.
- `ws_settings_test.lua:12`, `cfg_defaults_test.lua:61`: the convar's range and default.
- foundation's `nodegraph_test` covers the global, apart from this feature.

## Sandcastle counterpart

None. Sandcastle has no nav-mesh tooling and no foundation. The closest neighbour is NavGen+
(`addons/navgenplus`), the nav mesh's own generation and repair tool, which knows nothing of node
graphs.

## Proposed destination

1. **The feature and its glue** (`features/nodegraph/sv.lua`, `sh_nodegraph.lua`, the settings line,
   the feature's test and the OFF entry) → **delete**. Reason: switched off, nothing reaches it, and
   features are retiring; git keeps it. foundation's `nodegraph` global stays (out of scope; it has a
   live reader in NextBot2's flyer).
   - **Contestable alternative: an addon tool.** Move it whole to the **NextSoldier addon** (or
     NavGen+) as a server command that writes a map's `.ain`, beside `nextbot_cscanner`, its only
     consumer: the generator makes exactly the air nodes the scanner's routes read (`AIR_HEIGHT` is
     the scanner's hover). Cost: 677 lines kept alive for a tool "not needed now", a settings
     dependency to replace (`includes/settings.lua` is Wetsands'), and the hand copy into
     `maps/graphs/` still needed. NavGen+ is the better home if the operator wants it kept as a
     mapping tool for any gamemode (it already owns `mp_nav_*` and the map's mesh); NextSoldier if
     it is the scanner's.

## Blockers and risks

- **None to deleting it.** The one thing lost is the way to make air nodes for `nextbot_cscanner` on
  TF2 maps, which have none; the scanner then flies straight at its goal (its own fallback).
- The settings slider for `ws_nodegraph_max_nodes` is already dead on `indev`; delete it with the
  feature (or fix it if the feature is kept).
- `cfg_defaults_test.lua:61` and `ws_settings_test.lua:12` must drop the convar with it.
