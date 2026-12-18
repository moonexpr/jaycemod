# The feature loader itself

What retiring the feature model has to replace, apart from the features.
Paths below are under `addons/sandcastle/gamemodes/wetsands/gamemode/` unless
they start with `addons/`, `tests/` or `.workbench/`. Read on `indev` (jaycemod `102b75d`,
sandcastle `d4d85f7`).

## What the loader provides

| What | Where | What replaces it |
|---|---|---|
| Lazy loading per map: a feature runs the first time anything asks for it (`WS.Feature (name)`), once. The VM restarts on map change, so a map pays only for what its entities ask for | `includes/system/features.lua` `Loader:Feature`; `sh_core.lua:169` | `GAMEMODE:Include (name)` (`sandcastle/gamemode/includes/libraries.lua`) is lazy and cached already, for plain libraries. A global `module ()` file is not lazy: it loads when `shared.lua` includes it |
| Client loading by the server's word: a feature with a client part, once loaded on the server, is announced to every ready client (`system_feature_load`, a `WS.Events` event), and a joining client is sent the whole list (`system_client_ready` → `ClientFeatures`) | `sh_core.lua:119-123`, `:148-150`, `:195-209` | Nothing in Sandcastle does this. Its games' client side is `game_manager.UpdatePanels`, run each Think: each active game's `CreatePanel`. A client library loaded on first `GAMEMODE:Include` loads when client code first asks, which is only correct if some client code asks (a game's `CreatePanel`, an entity's `cl_init`) |
| A composition root per realm, with parts run in its env (`WS.FeatureParts (getfenv (1), name)` → `Part ("sv_x", ...)`) | `features.lua` `Parts`, `PartFile`; `sh_core.lua:177` | No Sandcastle counterpart. A library file is its own root; its parts would be plain `include`s or libraries of their own |
| `resources.lua` preloading: models (both realms), materials (clients), soundscapes (clients, `sh_announcer.lua:95`) handed out as a feature loads | `features.lua` `KINDS`, `Loader:Handle`; `sh_core.lua:159-166` | No counterpart. Seven features have one: arena, capture, holiday, hostage, npc, payload, wheel. A game class could list them (`GAME.Resources`) and `game_manager` precache them when the game applies |
| Switching a feature off with its code kept (`OFF`) | `features.lua:31` | Only `nodegraph` is off |
| A failed feature is never loaded again, its error kept and re-raised; a cyclic dependency is refused | `features.lua` `Load`, `Feature` | A library that errors in `GAMEMODE:Include` is not cached (`loaded [name]` is set after the include returns) and is retried on the next call, running its top level again |
| Memory report per map: `ws_memory`, `ws_memory_cl` list the loaded features | `sh_core.lua:188-214` | Would list the libraries `GAMEMODE:Include` has loaded |
| Which features this map loaded, read by other code | `sv_classes.lua:69` (`WS.FeatureLoader:Loaded ()`), `WS.FeatureLoaded` | |
| `CLIENT_DIRS` lists every folder whose shipping files are sent to clients, `features/` among them | `features.lua:55`, `init.lua:25-34` | `init.lua` sends the rest; a moved feature's client files are sent from where they land |

## Two gaps in Sandcastle's library form

- `GAMEMODE:Include (name)` searches one folder, hard-coded:
  `sandcastle/gamemode/includes/` (`sandcastle/gamemode/includes/libraries.lua:12`,
  made in `sandcastle/gamemode/shared.lua:41`). A Wetsands library cannot be reached
  through it today. "Wetsands plain library" as a destination needs `libraries.lua`
  to search the derived gamemode's `includes/` first (a derived gamemode's library of
  the same name replacing Sandcastle's, as `game_manager`'s classes do).
- Wetsands already has a lazy, global form of its own that Sandcastle lacks: the
  `games.*` namespaces, each module `Defer`red by its namespace's `sh_init.lua` and
  loaded on first read (`gameplay.capture`, `npc.nextbot`). A feature's pure model
  could become one of these with no new mechanism; what that form lacks is Sandcastle's
  vocabulary.

## Tooling that knows features

- `addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua`: `dev.reload` classifies
  a changed file as a feature root, part or module (`:276`, the module's name
  `features.<f>.<file>`) and reloads a feature in place (`ReloadFeature`, `:378`),
  keeping the controller the entities hold. On `indev` it also reloads a Wetsands global library (`gamemode/includes/modules/<name>.lua`,
  `battle_brawlers`) and the soldier's folder (`entities/soldier/`). A library cached by
  `GAMEMODE:Include` still has no reload rule: the first feature migrated to one needs it, or
  it cannot be tested live by the project's own rule (`.claude/rules/live-server.md`).
- `.workbench/server_lua/hotswap.lua`: stubs `WS.Feature` to an inert table and
  recompiles `features/<f>/sv.lua` (`:67`, `:206`).
- `addons/sandcastle_dev/lua/sandcastle_dev/sv_state.lua`, `sv_harness.lua`,
  `sv_util.lua` and twelve probes under `probes/` read features by name.
- `.workbench/bin/rooms/rooms_dump.lua`.

## Tests

520 test files on `indev`; the counts below were taken on `main` (500 files) and differ by a few. How (a file can do more than one):

| How a test reaches a feature | Files |
|---|---|
| Requires a pure module, `features.<f>.<module>` | 99 |
| Stubs or fakes `WS.Feature` | 38 |
| Loads a realm root (`features/<f>/sv.lua`, `cl.lua`, `sh.lua`) | 23 |
| Runs parts through `T.FeatureParts` / `T.RealmSource` (`tests/harness.lua:572-613`) | 15 |

The 99 are coupled to a module's name, not to the loader: moving a pure module
changes its `require` line and nothing else. The other ~60 are the real rewrite:
they drive a controller through the loader's shape, and each needs the
replacement's seam (a library's `New (ports)`, a game class driven through
`game_manager`).

## Vocabulary clash

Sandcastle already uses "controller" for something else: `sandcastle/gamemode/controllers.lua`,
`GM:AddController { type, ent }`, map entities registering with the games, which
`game_manager` reads (`ControllerInput`). Wetsands' "feature controller" is a
per-feature server root. Retiring the second leaves the word to the first.

## The first service on `indev`: `battle_brawlers`

`gamemode/includes/modules/battle_brawlers.lua` (69 lines), Wetsands' first global library: the
AI war's director "reached by name, as rounds are through round_manager". It holds none of the
war's rules or state, only which table the director is (the aiwar feature's root registers itself
as it runs), checked against a port once. By the operator's test (widely used, and a service or a
utility) it is a service: the soldiers act through it. It is the precedent for the target shape: a
small named service in front of a model that is not global.
