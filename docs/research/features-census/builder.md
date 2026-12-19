# builder

**What it is:** The game builder behind Sandbox's Gameplay tools: helpers placed in the world
(`base_gameplay_piece` and its `ent_gameplay_*` classes, and `edit_scenario`) compile into TF2's map
entities (control points, a payload track and cart, flags and zones, spawns, rooms, lockers, signs,
`tf_logic_koth`) as a game starts and again after every cleanup, and go when it stops; it also places
helpers for the five tools, carries them through saves and dupes, and keeps Wire's entities through
cleanups. Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`); one line differs from `main`
(`sv.lua:245`, below).

**Size:** 540 lines in 2 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 294 |
| cl | none | 0 |
| sh | none | 0 |
| pure modules | `model.lua` (shipped to clients: the pieces' `shared.lua` and `ent_gameplay_node/cl_init.lua` require it) | 246 |
| resources.lua | none | 0 |

Beside it, about 1,500 lines in its entity family (counted): `gamemode/sv_builder.lua` (15, the
map's availability); five stools `entities/weapons/gmod_tool/stools/build_{flag,point,sign,spawn,trolley}.lua`
(199); `base_gameplay_piece` (305 over `init`, `shared`, `cl_init`); nine `ent_gameplay_*` classes
and `edit_scenario` (about 1,000). The builder's bulk is its entities.

## State it holds

`Controller` (`sv.lua:16-23`), lifetime the map from the first load (a tool's first use or a
helper's paste, `sv.lua:7`):
- `compiled`: name to entity, the game's made entities (cleared and remade each build).
- `running`: whether a game built from the helpers is on.
- `nextId`: the next helper id (ids order a track and the points).
- `clicks`: weak player to `{ piece, at }` (a second click updates).
- `hadPoints`: whether the last build made a master (for capture's rebuild).
- `rounds`: the rounds controller, loaded at the builder's load (`:18`).
- File-level `builtForWar` (`sv.lua:239`): built for an AI war that may be refused.

The helpers last the whole map and are saved by Sandbox's duplicator.

## Wiring

- `hook.Add` with id `ws_builder`: `GameStarting`, `MatchStart` (`Start`, `:223-224`), `GameStopped`
  (`Stop`, `:235`), `AIWarStarting` (`:241`), `AIWarRefused` (`:248`), `PostCleanupMap` (rebuild
  while running, `:252`).
- `timer.Create ("ws_builder_pasted", 0, 1)` after a paste (`:261`); `timer.Simple (0, ...)` to
  relink the track (`:124`), rebuild capture (`:232`), clear the war's spawn cache (`:245`).
- `undo.Create` a placement; `ChatPrint`/`PrintMessage` with `[Gameplay] `.
- At load: `rounds:KeepThroughCleanup` for every helper class and every `gmod_wire_*` class
  (`:25-28`).
- `gamemode/sv_builder.lua`: `hook.Add ("InitPostEntity", "ws_builder")` sets the global
  `ws_builder_available` (no map-made objective entity: `Model.IsScenarioMap`, `model.lua:26-41`).
- `base_gameplay_piece/init.lua:188`: `duplicator.RegisterEntityClass` a class, pasting through
  `Controller:Paste`.
- The hooks are run by `includes/gamemode/sv.lua:317-331,427` (`GameStarting`, `GameStopped`,
  `MatchStart`) and `battle_brawlers/sv_war.lua:237,256` (`AIWarStarting`, `AIWarRefused`).

No net/net2 messages, game_events, convars or concommands of its own (the tools' convars are the
stools').

## Inbound: who uses it

`includes.builder.model` is required by 27 files outside the feature (listed on `indev`): the five
stools, `gamemode/sv_builder.lua`, and 21 entity files (`base_gameplay_piece` init/shared,
`ent_gameplay_{cart,flag,locker,point,room,sign}` init and shared, `ent_gameplay_node`
init/shared/cl_init, `ent_gameplay_{spawn,zone}` shared, `edit_scenario` init/shared). What they
read: the Wire helpers (`WireValue`, `WireSwitch`, `WireOwn`, `WirePulse`), `CLASSES`, the kind
names, `Keys`, `EnemyOf`, `PartName`, `AreaName`, `CART_AREA_NAME`, `OnPass`, `ControlPoint`,
`PointPlate`, `NOTHING`, `Name`, `Text`, `WrapHelp`, `SPAWN_MODELS`, `PlayingTeam`, `NextOwner`,
`NETWORK_TYPES`, `CHECKPOINT_OWNER`; `sv_builder.lua` `IsScenarioMap`. All are the builder's own
family: no system outside it reads the model.

The controller (`WS.Feature ("builder")`, 15 call sites, all in the family):
- Stools (all five, `:26-27`): `Do (method, ply, ...)`, which runs `Place`, `Act`, `RemoveAt`.
- `base_gameplay_piece/init.lua:109,165,188`: `.compiled [name]` (a field read), `Adopt`, `Paste`.
- `ent_gameplay_point/init.lua:20,64`: `PieceOf`, `.compiled [...]`.
- `ent_gameplay_sign/init.lua:61`: `PieceOf`.
- `ent_gameplay_node/init.lua:36,46`: `Create`, and more through `builder`.
- `ent_gameplay_locker/init.lua:81`: through `builder`.
- `edit_scenario/init.lua:23`: `Create`.

No other feature calls it. Tooling: `.workbench/experiments/ingame/ingame/checks/builder.lua:7`
reads `.running` and `.compiled`.

## Outbound: what it uses

- Features: `rounds` (`KeepThroughCleanup`, `SetMode (ControlPoints.Mode)`), `capture` (`Rebuild`),
  `payload` (`ChooseMode`), and `includes.rounds.control_points` (pure).
- The AI war, through the service `battle_brawlers` (new on `indev`): `sv.lua:245`
  `battle_brawlers.FindDirector ().baseCache = nil` (was `WS.Feature ("aiwar").baseCache = nil` on
  `main`). `baseCache` is not among the director's `FIELDS` (`includes/modules/battle_brawlers.lua:35`:
  `behaviors`, `carts`, `doors`, `plans`, `war`): the builder still writes a private field of the war,
  now by way of the service.
- WS root: `WS.Rules:Fire` (the compiled gamerules inputs), `WS.MapIO:RecordKeyValue`,
  `WS.SpawnState`, `WS.Active`, `WS.GameplayStopped`.
- games: `gameplay.teams` (`model.lua:8`).
- GMod/Sandbox: `scripted_ents`, `duplicator`, `undo`; Wire's classes if installed.
- The helper entities read `flag` (`ent_gameplay_flag/init.lua:23`, `ent_gameplay_zone/init.lua:20`)
  and `capture` (`ent_gameplay_point/init.lua:63`); `edit_scenario` reads `WS.Rules`, `WS.State`,
  `WS.Localize`; the family reads `WS.TEAM_*` 37 times.
- Sandcastle managers: none.

## Client side

No view. The model ships to clients because piece entities' shared and client files require it
(kind names, classes, Wire helpers, `NETWORK_TYPES`). Needed as soon as a helper entity can exist.

## Tests

- `tests/features_builder_model_test.lua` (691): the model (scenario maps, compile, problems, Wire
  ports) over `tests/fake_builder.lua` (81, which `T.require`s the model and fakes pieces).
- `tests/features_builder_piece_test.lua` (342): the helpers under stubbed GMod globals; `:304-327`
  stubs `WS.Feature` and checks each stool asks `"builder"`; `:330` reads `includes/builder/sv.lua`'s
  source for `function Controller:<method>`.
- No test runs `sv.lua`'s hooks or `Build`.

## Sandcastle counterpart

No builder. What it builds is what Sandcastle's SDK ports run: `team_control_point_master`,
`trigger_capture_area`, `team_round_timer`, `team_train_watcher`, `item_teamflag`,
`func_capturezone`, `func_respawnroom`, `func_regenerate` are Sandcastle entities (`tf_logic_koth` is
not: koth's record). Sandcastle already has Sandbox editors (`edit_sun`, `edit_fog`, `edit_sky` on
`base_edit`), Sandbox's stools, and games that patch a map as it loads and each round starts
(`GAME:PatchMap`, run by `sc_gamerules.lua:86` through `game_manager.RunActive`; not run under
Wetsands, whose `ws_gamerules` replaces `sc_gamerules`).
`round_manager.Preserve` (`round_manager.lua:295`) is Sandcastle's `KeepThroughCleanup`.

## Proposed destination

Upstream into Sandcastle: Gameplay tools are Sandbox tooling for TF2's objectives, which is what
Sandcastle is. **Nothing global.** The 27 readers look like a service's, but by the test they are
not "widely used": every one is the builder's own family (its stools, its helper entities, its
availability glue). The controller is a shared resource only for that family, and the model is
their shared vocabulary.

1. **Sandcastle library `game_builder`** (`includes/game_builder.lua`, `GAMEMODE:Include
   ("game_builder")`, shipped to clients by an `AddCSLuaFile` line). Purpose: what helpers compile
   to and how a built game lives: kinds and classes, keyvalue and Wire helpers, placement, compile,
   build and clear, paste and ids. Merges `model.lua` and the controller's logic from `sv.lua`
   (about 500 lines; 39 top-level locals between the two files, counted, far under 200). The state
   (`compiled`, `running`, `nextId`, `clicks`, `hadPoints`) lives in one builder object the
   game class (piece 2) makes; the pure parts stay callable without it, as the tests use them.
   Readers: the five stools, the eleven helper classes, piece 2, the two tests. Not a grab-bag:
   everything in it is about helpers and the game they make. The Wire helpers are the one
   separable part; they stay because only helpers use them. `gameplay.teams` becomes Sandcastle's
   `TEAM_*`.
   Contestable: **the entities' shared base**, `base_gameplay_piece`, holding the vocabulary and
   compile as class members reached by `scripted_ents.GetMember` (Sandcastle's own precedent:
   `game_control_points.lua:27` takes `logic_sc_control_point`'s `Attach` so). It saves a library,
   but the stools, the availability check and the game class would reach into an entity's table,
   and the base (305 lines) would double.
2. **Sandcastle game class `game_builder`** (`gamerules/game_builder.lua`, about 80 lines, from
   `sv.lua`'s hooks and `sv_builder.lua`): `Applies` when helpers are placed on a map with no
   objective of its own (`IsScenarioMap`); `PatchMap` builds, which `sc_gamerules` runs as the map
   loads and each round starts, so the rebuild after a cleanup needs no hook; its end clears. The
   compiled master enables `game_control_points` as a map's would, so `rounds:SetMode`,
   `capture:Rebuild` and `payload:ChooseMode` (`sv.lua:197-202`) go. Contestable on ordering:
   `game_manager.RunActive` has no order between active games, and the builder's `PatchMap` must run
   before `game_control_points`' attaches its proxies to the points it makes; the alternative is
   **root glue `sv_builder.lua`** on Sandcastle's round hooks (`OnRoundStateChanged`,
   `MatchRestarted`) and `PostCleanupMap`, which keeps today's order and costs a file of hooks.
   Under Wetsands today no game's `PatchMap` runs at all: `ws_gamerules` stands in for
   `sc_gamerules` and calls no `RunActive ("PatchMap")` (searched), and Wetsands' interim
   `gamerules/game_control_points.lua:15` is an empty `PatchMap`. The game-class form works under
   Wetsands only after slice 5 (Wetsands' gamerules go for Sandcastle's).
3. **Entity code**: `base_gameplay_piece`, the nine `ent_gameplay_*`, `edit_scenario` and the five
   stools move to Sandcastle as they are, their `WS.Feature ("builder")` calls becoming the library's
   builder object. `ent_gameplay_flag`/`_zone` go with or after CTF (`game_ctf`);
   `ent_gameplay_point` after capture (slice 6); `edit_scenario` after rounds (it reads `WS.Rules`,
   `WS.State`) and koth (it builds `tf_logic_koth`).
4. **Wetsands root glue** for the AI war's two hooks: the war asks the builder to build
   (`AIWarStarting`) and to take it back (`AIWarRefused`); the builder names no war. The
   `baseCache` clear moves into the war's own `AIWarStarting` handling (the war clears its own cache a
   frame later), so nothing outside `battle_brawlers/` writes a director field.

## Blockers and risks

- **Rounds, capture, payload**: `Build` sets the rounds mode, rebuilds capture and makes payload
  choose its mode by hand, because Wetsands' round engine does not discover a map's objective from
  entities made at run time. With slices 3-6 (none built) and payload in `game_payload`, those three
  calls become `game_manager` picking games by `Applies`. Until then the builder is wired into three
  Wetsands controllers. Top blocker.
- **AI war coupling**: on `indev` it goes through `battle_brawlers`, but it writes `baseCache`, a field
  outside the service's `FIELDS`, so `battle_brawlers`'s promise (nothing outside `battle_brawlers/`
  reaches the war but through its port) does not hold for the builder. `docs/indev-review.md:767-768`
  notes the builder among those that "find where they loaded".
- **`WS.MapIO:RecordKeyValue`**, `WS.SpawnState`, `WS.Rules:Fire` are Wetsands root services;
  Sandcastle has its own keyvalue handling on its SDK ports (`keyvalues`, `kv` tables), which the
  compiled engine entities would reach.
- **`WS.TEAM_*`** (37 reads in the family) and `gameplay.teams` become Sandcastle's `TEAM_*`.
- `ws_builder_available` is a networked global read by the controller and set by `sv_builder.lua`;
  trivial to move but easy to miss.
- `tests/features_builder_piece_test.lua:330` reads `includes/builder/sv.lua` by path: it moves with
  the controller's methods.
- Rename-only temptation is strong: the model already acts as a library for 27 files; moving
  `model.lua` to `includes/` as it is would leave the controller's Wetsands wiring and the
  model/controller split without a reason.
