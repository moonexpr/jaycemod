# vfs: named mounts over GMod's file system: plan

The operator's review of PR #49 (2026-12-13), on the paths paragraph of
`docs/aiwar-routes-plan.md` (`G/` is the gamemode, `A/` is `G/features/aiwar/`...):
"turn this into an actual in-game virtual file system library". This plan does that:
short virtual paths (`A/sv_lanes.lua`, `NB/lua/nextbot2/player.lua`) that game code,
the harness and the dev workbench all resolve the same way.

## History

Questions searched (`dt rag/history search`):

- "how does dev.reload take file paths, repo paths or LUA paths?": 987529ee (the hot
  reload), 8b60adba (folder entities, `T.LoadEntity`), 3ae4d663 (traits). They describe
  how `opts.files` is normalised (repo path → LUA path, `sv_reload.lua:434`). None of
  them rules out virtual paths.
- "how does the loader map a gamemode-relative path to an addon tree?":
  `docs/foundation-game-split-plan.md` § The loader and 9458045b. **Constraint:** modules
  and indexes load by lines written by hand, never by a folder scan. So `vfs.Walk` is for
  tools (reload stamps, shipping lists). No loader may use it to find modules.

Nothing else bears on this.

## Existing facilities

| Need | Existing | Verdict |
|---|---|---|
| Read, list and test files under a root | GMod `file.Read`/`Find`/`Exists`/`IsDir`/`Time` with path IDs `LUA`, `GAME`, `MOD`, `DATA` | **Used**: it is the port's in-game implementation |
| Register a search path or alias from Lua | None. On the live server (instance 1), `file` has `Append AsyncRead CreateDir Delete Exists Find IsDir Open Read Rename Size Time Write buffer`, so there is no `AddSearchPath` or `Mount`. `game.MountGMA` mounts a `.gma` archive, not a folder under a new name | **The gap**: GMod has no named prefixes and no aliases |
| Run and ship Lua | `include`, `AddCSLuaFile` (a full LUA path; GMod tries a path relative to the calling file first) | **Used** through the port |
| An interface checked at the seam | foundation `core.port` (`Port.New(name, methods)`, `Check`) | **Used** for the file port |
| Gamemode-relative path → LUA path | `WS.LoaderFile` + `ADDON_TREES` (`shared_loader.lua:36-45`) | Kept. It maps loader paths, not short names. Merging it into vfs is a later step, not this plan's |
| Repo path from a LUA path (harness) | `T.File`, `T.ADDON_TREES` (`tests/harness.lua:48-78`) | **Extended**: `T.File` takes a virtual path too |
| Folder listing port | `nextbot2.player.LOADER` (`Find`, `Include`; `player.lua:63`), `games.system.features` `ClientFiles(files, dirs)` (`init.lua:29-35`) | Left alone. Either can later take a vfs-backed adapter |
| Recursive Lua walk | Written by hand three times: foundation autorun `Send`, `sv_reload.lua:85` `Files`, `T.NextBotLoader`'s `ls` | `vfs.Walk` replaces `sv_reload`'s. foundation's stays, because foundation sits below vfs |

**Exception (gmod-reuse):**

1. *What GMod lacks.* No Lua-level alias for a folder, as the `lua_run` above shows.
2. *Why GMod and foundation cannot simply be extended.* We cannot extend GMod's `file`
   library. foundation's rule rules it out too: all 58 index lines are `Twin`s, and a
   native twin of this module would have to call Lua's file functions during its own work
   ("Lua configures, Rust decides").
3. *What it uses and what it costs.* It uses `core.port`. It is about 200 lines of Lua and
   one test file.

## Placement: `addons/vfs/`, an in-tree addon on foundation alone

- **Not foundation.** foundation holds pure modules with whole native twins. This module
  is GMod I/O behind a port, and a Rust twin could only call back into Lua. The admission
  rule's tests (a) to (c) would pass, but the twin rule would not.
- **Not Sandcastle's `includes/modules`.** NextBot2, NavGen+, wartactics and the workbench
  stand on foundation, not on a gamemode, so a gamemode global is out of their reach. The
  library names no game noun, so it should not live in a gamemode.
- **An addon of its own**, at the same rank as navgenplus (it reads foundation alone).
  It lives in the parent repo like `addons/navgenplus` and `addons/sandcastle_dev`, not as
  a submodule.
- **Layout:**
  - `addons/vfs/addon.json`
  - `addons/vfs/lua/includes/modules/vfs.lua`: the global library, `module ("vfs")`, the
    same pattern as `action_registry`.
  - `addons/vfs/lua/autorun/vfs.lua`: `AddCSLuaFile ("includes/modules/vfs.lua")`, then
    `require ("vfs")`, then `vfs.Default = vfs.New (vfs.GModPort ())`.

  Autoruns run in alphabetical order (`foundation` before `vfs`). The module still
  includes `foundation/sh_init.lua` first, as NextSoldier does.

## The API

A virtual path is `<mount>/<rest>`.

- **Mount names.** A name is one or more `/`-joined segments. Its first character is
  upper case (`G`, `NB`, `NB/lua`). GMod lowercases real paths, so a virtual path can
  never be mistaken for a real one (`IsVirtual`).
- **Mount table.** `vfs.New (port)` → a `Vfs`. The module's functions (`vfs.Read (p)` and
  the rest) are `vfs.Default`'s methods. `vfs.Default` is set by the autorun in game and by
  the harness in tests.

| Method | Contract |
|---|---|
| `AddMount (name, target)` | `target` is a table of path ID → root (`{ LUA = "wetsands/gamemode/", GAME = "gamemodes/wetsands/gamemode/" }`, each root `""` or ending in `/`), **or** a virtual folder (`"G/features/aiwar/"`). An alias is flattened when it is mounted, into the roots of the mount it names, for each path ID that mount has. It must name a mount that already exists, so a cycle cannot be built. Mounting a name again with the identical target does nothing (live reloads). A different target is refused |
| `RemoveMount (name)` | Refused while an alias depends on the name, or when the name is unknown |
| `Resolve (vpath[, pathId])` | → real path, path ID. The longest mounted prefix wins (`NB/lua/x` takes `NB/lua` over `NB`). Without a `pathId`, the first that mount has in `PATH_ORDER = { "LUA", "GAME", "MOD" }` |
| `Read`, `Exists`, `IsDir`, `Time (vpath[, pathId])` | `Resolve`, then the port |
| `Find (vpattern[, pathId])` | → files, folders: names, as `file.Find` returns them |
| `Walk (vdir[, pathId])` | A generator: `for vpath in fs:Walk ("NB/lua/nextbot2/") do`. It yields each file's **virtual** path, recursively: a folder's files sorted, then its folders sorted |
| `Include (vpath)`, `AddCSLuaFile (vpath)` | Resolved with `LUA`. `Include` returns what `include` returns |
| `FindVirtualPath (realPath, pathId)` | → the shortest virtual path naming it, or nil. Used to report paths |
| `IsVirtual (path)`, `ListMounts ()` | The first segment is an upper-case mount name; `ListMounts ()` is a generator of name, roots |

Refusals are errors raised with `error (msg, 2)`, each naming the path and the reason:

- an unknown mount;
- a `..` or `.` segment, a leading `/`, or a `\`;
- a mount without a root for the asked path ID ("`NB` has no LUA root");
- a bad mount name or root.

The port is a `core.port`, `vfs.PORT`, with methods `Find`, `Read`, `Exists`, `IsDir`,
`Time`, `Include`, `AddCSLuaFile`. Each takes the real path and the path ID, as GMod's
functions do. `vfs.GModPort ()` binds GMod's globals when it is called.

Realms: mounts and resolution are shared. I/O answers from each realm's own disk. On a
client, `MOD` `addons/...` simply does not exist, and its `LUA` reaches only what was sent.

## Standard mounts

`addons/sandcastle/gamemodes/wetsands/gamemode/sh_mounts.lua`, a root `sh_` module:

| Name | Target |
|---|---|
| `S` | `{ LUA = "sandcastle/gamemode/", GAME = "gamemodes/sandcastle/gamemode/" }` |
| `G` | `{ LUA = "wetsands/gamemode/", GAME = "gamemodes/wetsands/gamemode/" }` |
| `E` | `{ LUA = "wetsands/entities/", GAME = "gamemodes/wetsands/entities/" }` |
| `A` | `"G/features/aiwar/"` |
| `F`, `NB` | `{ MOD = "addons/foundation/" }`, `{ MOD = "addons/nextsoldier/" }` |
| `F/lua`, `NB/lua` | `{ LUA = "" }` |

Who mounts what:

- **Wetsands** mounts the table above. Sandcastle mounts nothing, so it takes no new
  dependency, and Wetsands may name its base.
- **The workbench** mounts `W` = `{ MOD = "addons/sandcastle_dev/" }` and
  `W/lua` = `{ LUA = "" }` in its own loader, next to where `sv_reload.lua` is included.
- **The harness** sets `vfs.Default = vfs.New (T.FilePort ())` and runs the same
  `sh_mounts.lua`, so the tests resolve exactly what the game resolves.

`T.FilePort` maps each path ID onto the repo:

- `LUA` → `T.File`;
- `GAME` `gamemodes/x` → `addons/sandcastle/gamemodes/x`;
- `MOD` → the path as it is (the repo root stands for `garrysmod/`);
- `Find` lists with `ls -1p`, as `T.NextBotLoader` does. Move that helper into
  `T.FilePort`.

## Steps (one commit each; the test is written first and seen failing)

1. **The library.**
   - Write `tests/vfs_test.lua` over an in-memory fake port first. Then add `addons/vfs/`,
     a line for its folder in `T.MODULE_DIRS`, a `.workbench/gmod.toml` `addons` line, a
     `tests/suites.lua` group (beside navgenplus), and a `CLAUDE.md` layout row.
   - If `tests/foundation_layers_test.lua` must rank every addon module, rank vfs where
     navgenplus is ranked.
   - Cases to cover:
     - resolve for each path ID;
     - the longest prefix wins;
     - `PATH_ORDER` picks the default path ID;
     - an alias is flattened, an alias of an unknown mount is refused, and `RemoveMount` of a
       mount an alias depends on is refused;
     - remounting identically does nothing, remounting differently is refused;
     - each refusal (unknown mount, `..`, `.`, `/x`, `\`, a missing path ID, a lower-case
       name);
     - `Walk`'s order and that it yields virtual paths;
     - `Include` and `AddCSLuaFile` reach the port with the LUA path;
     - `FindVirtualPath` round-trips `Resolve`;
     - a port missing a method is refused by `New`.
   - Check: `check_lua.sh addons` (or the new group) passes in both passes.
2. **Standard mounts and the harness.**
   - Write `tests/ws_mounts_test.lua` first: for every standard mount, `Resolve` then
     `T.FilePort` gives a repo folder that exists. Also check that `A/sv_lanes.lua` and
     `NB/lua/nextbot2/player.lua` exist, that `T.File ("A/sv_lanes.lua")` equals
     `T.File ("wetsands/gamemode/features/aiwar/sv_lanes.lua")`, and that `NB/native/`
     has no LUA root.
   - Then add `sh_mounts.lua`, its `include` line in `shared.lua`, its `AddCSLuaFile` line
     in `init.lua` (`ws_root_modules_test`, `client_shipping_test`), and `T.File`'s
     virtual branch.
   - `addons/sandcastle` is a submodule: commit it first, then the pointer.
   - Check: `check_lua.sh ws tooling`. On the server,
     `lua_run return vfs.Resolve ("A/sv_lanes.lua")` gives
     `"wetsands/gamemode/features/aiwar/sv_lanes.lua", "LUA"`.
3. **`dev.reload` takes virtual paths.**
   - Write the test first, in `tests/dev_reload_*_test.lua`:
     `dev.reload ({ files = { "A/sv_lanes.lua" } })` plans the same reload as the LUA
     path does. `"NB/native/src/x.rs"` lands in `result.refused` with vfs's reason.
   - Then, at `sv_reload.lua:433`, resolve a path that passes `vfs.IsVirtual` with `LUA`,
     mount `W`, and replace `Files` with `vfs.Walk`.
   - Check: `check_lua.sh tooling`, then live: `dev.reload ({ files = { "A/sv_lanes.lua" } })`
     reloads with no new `lua_errors`.

## Judgment calls

- Mount names start upper case, so virtual and real paths cannot be confused.
- The default path ID comes from `PATH_ORDER`. The alternative is to always require one.
- An alias is flattened when it is mounted, not followed at each lookup.
- `F` and `NB` name repo roots under `MOD`, so their `native/` resolves on the dev server
  only.
- The loaders are not ported to vfs in this plan.

## Decisions (operator)

1. **Home.** An in-tree `addons/vfs` (recommended), its own repo and submodule later if it
   earns one, or Sandcastle's `includes/modules` (cheaper, but out of reach of the
   foundation-only addons). Recommend the in-tree addon.
2. **The global's name.** `vfs` is free on the server today. The alternative is `mount`.
   Recommend `vfs`.
3. **Should the docs' paths paragraphs cite `sh_mounts.lua` as their source of truth?**
   Recommend yes, in the next plan that uses them.
