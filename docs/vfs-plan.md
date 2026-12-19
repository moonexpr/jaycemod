# vfs: named mounts over GMod's file system: plan

Status: approved 2026-12-13 and built, LuaJIT-tested, not yet checked on the server; with two changes written in below: every name held to the
naming rule (§ The API, "Names"), and caches for lookups (§ Lookup caches).

The operator's review of PR #49 (2026-12-13), on the paths paragraph of
`docs/aiwar-routes-plan.md` (`G/` is the gamemode, `A/` is `G/battle_brawlers/`...):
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
  and indexes load by lines written by hand, never by a folder scan. So `vfs.WalkFiles` is for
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
| Recursive Lua walk | Written by hand three times: foundation autorun `Send`, `sv_reload.lua:85` `Files`, `T.NextBotLoader`'s `ls` | `vfs.WalkFiles` replaces `sv_reload`'s. foundation's stays, because foundation sits below vfs |

**Exception (gmod-reuse):**

1. *What GMod lacks.* No Lua-level alias for a folder, as the `lua_run` above shows.
2. *Why GMod and foundation cannot simply be extended.* We cannot extend GMod's `file`
   library. foundation's rule rules it out too: all 58 index lines are `Twin`s, and a
   native twin of this module would have to call Lua's file functions during its own work
   ("Lua configures, Rust decides").
3. *What it uses and what it costs.* It uses `core.port` and foundation's caches
   (`cache.memo`, `cache.expiring`: § Lookup caches), so what it needs of foundation is
   the `core` and `cache` namespaces. It is about 400 lines of Lua and one test file.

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
    `require ("vfs")`, then
    `vfs.DefaultMounts = vfs.New (vfs.CreateGModPort (), vfs.CreateGModClock ())`.

  Autoruns run in alphabetical order (`foundation` before `vfs`). The autorun still
  includes `foundation/sh_init.lua` first, as NextSoldier's does.

  `tests/foundation_layers_test.lua` ranks the trees' modules (`foundation/`,
  `nextbot2/`, `navgenplus/`...), not an addon's `includes/modules/` (`action_registry`
  is not ranked either), so vfs has no line there.

## The API

A virtual path is `<mount>/<rest>`.

- **Mount names.** A name is one or more `/`-joined segments. Its first character is
  upper case (`G`, `NB`, `NB/lua`). GMod lowercases real paths, so a virtual path can
  never be mistaken for a real one (`IsVirtualPath`).
- **Mount table.** `vfs.New (port, clock[, policy])` → a `MountTable`. The module's
  functions (`vfs.Read (p)` and the rest) are `vfs.DefaultMounts`' methods.
  `vfs.DefaultMounts` is set by the autorun in game and by the harness in tests. `clock`
  is a port (`Now ()`, seconds) and `policy` the caches' numbers (§ Lookup caches).
- **Names.** Every name is held to the `glua-style` skill's Naming: a specific verb and
  its object, two words. So `ResolvePath`, `WalkFiles`, `IsVirtualPath`, `ClearCache`,
  `CountLookups`, `CreateGModPort` and `CreateGModClock` (`Create`: each makes an
  interface), `FILE_PORT`, `CLOCK_PORT`, `DefaultMounts`, and the harness's
  `T.CreateFilePort`. The functions that mirror GMod's `file` library (`Read`, `Find`,
  `Exists`, `IsDir`, `Time`) and its globals (`Include`, `AddCSLuaFile`) keep GMod's
  names: each is the same operation on a virtual path, and a reader who knows
  `file.Find` knows `vfs.Find`. `New` stands alone, as the rule allows.

| Method | Contract |
|---|---|
| `AddMount (name, target)` | `target` is a table of path ID → root (`{ LUA = "wetsands/gamemode/", GAME = "gamemodes/wetsands/gamemode/" }`, each root `""` or ending in `/`), **or** a virtual folder (`"G/battle_brawlers/"`). An alias is flattened when it is mounted, into the roots of the mount it names, for each path ID that mount has. It must name a mount that already exists, so a cycle cannot be built. Mounting a name again with the identical target does nothing (live reloads). A different target is refused |
| `RemoveMount (name)` | Refused while an alias depends on the name, or when the name is unknown |
| `ResolvePath (vpath[, pathId])` | → real path, path ID. The longest mounted prefix wins (`NB/lua/x` takes `NB/lua` over `NB`). Without a `pathId`, the first that mount has in `PATH_ORDER = { "LUA", "GAME", "MOD" }`. With one, the longest mounted prefix that has a root under it (`NB/lua/x` under `MOD` is `NB`'s, `addons/nextsoldier/lua/x`), refused naming the longest when none has |
| `Read`, `Exists`, `IsDir`, `Time (vpath[, pathId])` | `ResolvePath`, then the port (`Exists` and `IsDir` through the lookup cache) |
| `Find (vpattern[, pathId])` | → files, folders: names, as `file.Find` returns them, each a fresh list (the listing through the lookup cache) |
| `WalkFiles (vdir[, pathId])` | A generator: `for vpath in fs:WalkFiles ("NB/lua/nextbot2/") do`. It yields each file's **virtual** path, recursively: a folder's files sorted, then its folders sorted |
| `Include (vpath)`, `AddCSLuaFile (vpath)` | Resolved with `LUA`. `Include` returns what `include` returns |
| `FindVirtualPath (realPath, pathId)` | → the shortest virtual path naming it, or nil. Used to report paths |
| `IsVirtualPath (path)`, `ListMounts ()` | The path's first character is upper case, as a mount name's is; `ListMounts ()` is a generator of name, roots, in name order |
| `ClearCache ()`, `CountLookups ()` | § Lookup caches |

Refusals are errors raised with `error (msg, 2)`, each naming the path and the reason:

- an unknown mount;
- a `..` or `.` segment, a leading `/`, or a `\`;
- a mount without a root for the asked path ID ("`NB` has no LUA root");
- a bad mount name or root.

The port is a `core.port`, `vfs.FILE_PORT`, with methods `Find`, `Read`, `Exists`,
`IsDir`, `Time`, `Include`, `AddCSLuaFile`. Each takes the real path and the path ID, as
GMod's functions do. `vfs.CreateGModPort ()` binds GMod's globals when it is called. The
clock is `vfs.CLOCK_PORT` (`Now`); `vfs.CreateGModClock ()` answers `SysTime ()`, which
runs while the server hibernates.

Realms: mounts and resolution are shared. I/O answers from each realm's own disk. On a
client, `MOD` `addons/...` simply does not exist, and its `LUA` reaches only what was sent.

## Lookup caches

The operator (2026-12-13): "include cache strategies too for lookups". Reading in chunks
is not wanted. The caches are foundation's own (`cache.memo`, `cache.expiring`), so the
library reads foundation's `core` and `cache` namespaces. Time comes from the clock port
handed to `vfs.New`. GMod gives no notice when a file changes, so what the disk can
change is kept for a term only.

A mount table carries a version, a whole number raised by every `AddMount` and
`RemoveMount` that changes it (an identical remount changes nothing).

| Lookup | Cache | Bound | Dropped by |
|---|---|---|---|
| `ResolvePath` (virtual path, path ID → real path, path ID, or the refusal) | `cache.memo`, stamped with the version | `resolveCapacity` entries, first in first out | a new version; `ClearCache` |
| `FindVirtualPath` (real path, path ID → virtual path, or none) | `cache.memo`, stamped with the version | `resolveCapacity` | a new version; `ClearCache` |
| `Exists`, `IsDir`, `Find`'s listing, when the answer is yes or a listing with a name in it | `cache.expiring`, by lookup, path ID and real path | `lookupCapacity`, the oldest written first | `lookupTerm` seconds after it was asked; a new version; `ClearCache` |
| The same, when the answer is no or an empty listing | a second `cache.expiring` | `lookupCapacity` | `missingTerm` seconds; a new version; `ClearCache` |
| `Read`, `Time`, `Include`, `AddCSLuaFile` | never cached: each asks the port | | |

- **Negative results are kept no longer than positive ones.** `vfs.New` refuses a policy
  whose `missingTerm` is above its `lookupTerm`. A file that was missing is the likelier
  to appear (a file just written).
- **A refusal is a resolution**, cached with the rest and raised again from the cache.
- **`Time` is not cached**: the workbench's reload reads it to see what changed.
- **Policy.** `vfs.New (port, clock, policy)`: `policy` gives any of `resolveCapacity`,
  `lookupCapacity`, `lookupTerm`, `missingTerm`, and `vfs.DEFAULT_POLICY` the rest.
- **`ClearCache ()`** drops all four at once. The dev workbench calls it as a reload
  begins, so its scan reads the disk, and again when it ends.
- **`CountLookups ()`** → `{ resolve, virtual, lookup }`, each `{ hits, misses, size }`:
  the lookups answered from the cache, those that had to be worked out or asked of the
  port, and the entries held (`lookup`'s size is both of its caches'). A test and the
  workbench read it.
- `WalkFiles` reads listings through the same cache.

Tests (written first, over the fake port, which counts what it is asked):

- a repeated `Exists`, `IsDir` and `Find` asks the port once;
- an `AddMount` or `RemoveMount`, the term elapsing, and `ClearCache` each make it ask
  again;
- a missing file is asked again after `missingTerm`, a present one not until
  `lookupTerm`; a policy with `missingTerm` above `lookupTerm` is refused;
- past `lookupCapacity` the oldest entry is evicted and asked again;
- `Read` and `Time` ask every time;
- a repeated `ResolvePath` and `FindVirtualPath` count as hits, and a mount change makes
  each a miss; `CountLookups` gives hits, misses and sizes.

## Standard mounts

`addons/sandcastle/gamemodes/wetsands/gamemode/sh_mounts.lua`, a root `sh_` module:

| Name | Target |
|---|---|
| `S` | `{ LUA = "sandcastle/gamemode/", GAME = "gamemodes/sandcastle/gamemode/" }` |
| `G` | `{ LUA = "wetsands/gamemode/", GAME = "gamemodes/wetsands/gamemode/" }` |
| `E` | `{ LUA = "wetsands/entities/", GAME = "gamemodes/wetsands/entities/" }` |
| `A` | `"G/battle_brawlers/"` |
| `SO` | `"E/soldier/"` (the soldier's folder, added 2026-12-13 with `docs/aiwar-soldier-entities-plan.md` §4.3) |
| `F`, `NB` | `{ MOD = "addons/foundation/" }`, `{ MOD = "addons/nextsoldier/" }` |
| `F/lua`, `NB/lua` | `{ LUA = "" }` |

Who mounts what:

- **Wetsands** mounts the table above. Sandcastle mounts nothing, so it takes no new
  dependency, and Wetsands may name its base.
- **The workbench** mounts `W` = `{ MOD = "addons/sandcastle_dev/" }` and
  `W/lua` = `{ LUA = "" }` in its own loader, next to where `sv_reload.lua` is included:
  a part of its own, `sv_mounts.lua`, loaded just before it, so a test loads the two as
  the workbench does. The reload walks the LUA path's folders under `W/lua/`.
- **The harness** sets `vfs.DefaultMounts = vfs.New (T.CreateFilePort (), clock)` and
  runs the same `sh_mounts.lua`, so the tests resolve exactly what the game resolves.
- **A test faking GMod's `file` library** puts vfs's default table over its fake with
  `T.MountFakeFiles (file)` (the reload's tests), under the same `sh_mounts.lua`.

`T.CreateFilePort` maps each path ID onto the repo:

- `LUA` → `T.File`;
- `GAME` `gamemodes/x` → `addons/sandcastle/gamemodes/x`;
- `MOD` → the path as it is (the repo root stands for `garrysmod/`);
- `Find` lists with `ls -1p`, as `T.NextBotLoader` does. Move that helper into
  `T.CreateFilePort`.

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
     - `WalkFiles`' order and that it yields virtual paths;
     - `Include` and `AddCSLuaFile` reach the port with the LUA path;
     - `FindVirtualPath` round-trips `ResolvePath`;
     - a port missing a method is refused by `New`;
     - the caches (§ Lookup caches' tests).
   - Check: `check_lua.sh addons` (or the new group) passes in both passes.
2. **Standard mounts and the harness.**
   - Write `tests/ws_mounts_test.lua` first: for every standard mount, `ResolvePath` then
     `T.CreateFilePort` gives a repo folder that exists. Also check that `A/sv_lanes.lua` and
     `NB/lua/nextbot2/player.lua` exist, that `T.File ("A/sv_lanes.lua")` equals
     `T.File ("wetsands/gamemode/battle_brawlers/sv_lanes.lua")`, and that `NB/native/`
     has no LUA root.
   - Then add `sh_mounts.lua`, its `include` line in `shared.lua`, its `AddCSLuaFile` line
     in `init.lua` (`ws_root_modules_test`, `client_shipping_test`), and `T.File`'s
     virtual branch.
   - `addons/sandcastle` is a submodule: commit it first, then the pointer.
   - Check: `check_lua.sh ws tooling`. On the server,
     `lua_run return vfs.ResolvePath ("A/sv_lanes.lua")` gives
     `"wetsands/gamemode/battle_brawlers/sv_lanes.lua", "LUA"`.
3. **`dev.reload` takes virtual paths.**
   - Write the test first, in `tests/dev_reload_*_test.lua`:
     `dev.reload ({ files = { "A/sv_lanes.lua" } })` plans the same reload as the LUA
     path does. `"NB/native/src/x.rs"` lands in `result.refused` with vfs's reason.
   - Then, at `sv_reload.lua:433`, resolve a path that passes `vfs.IsVirtualPath` with
     `LUA`, mount `W`, replace `Files` with `vfs.WalkFiles`, and call `vfs.ClearCache ()`
     as a reload begins and ends. A real path is taken as before.
   - Check: `check_lua.sh tooling`, then live: `dev.reload ({ files = { "A/sv_lanes.lua" } })`
     reloads with no new `lua_errors`, and `vfs.CountLookups ()` shows hits.

## Judgment calls

- Mount names start upper case, so virtual and real paths cannot be confused.
- The default path ID comes from `PATH_ORDER`. The alternative is to always require one.
- An alias is flattened when it is mounted, not followed at each lookup.
- `F` and `NB` name repo roots under `MOD`, so their `native/` resolves on the dev server
  only.
- The loaders are not ported to vfs in this plan.
- With a path ID asked, a path resolves by the longest prefix that has a root under it
  (found while building: with `NB/lua` = `{ LUA = "" }` over `NB` = `{ MOD = ... }`,
  `WalkFiles ("NB/", "MOD")` yielded `NB/lua/...` paths that `MOD` then refused). A
  path no prefix can serve is still refused (`NB/native/` under `LUA`).

## Decisions (operator)

1. **Home.** An in-tree `addons/vfs` (recommended), its own repo and submodule later if it
   earns one, or Sandcastle's `includes/modules` (cheaper, but out of reach of the
   foundation-only addons). Recommend the in-tree addon.
2. **The global's name.** `vfs` is free on the server today. The alternative is `mount`.
   Recommend `vfs`.
3. **Should the docs' paths paragraphs cite `sh_mounts.lua` as their source of truth?**
   Recommend yes, in the next plan that uses them.
