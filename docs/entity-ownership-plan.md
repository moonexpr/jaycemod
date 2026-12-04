# Entities that own themselves: plan

Status: proposed, for the operator's review. Nothing below is built.

The goal, in the operator's words: "the initial rationale for moving most of the
entity code into library code was to get something working as fast as possible.
but now we have time to start polishing these entities into containers that can
take on their own responsibilities."

Wetsands' map entities (`addons/sandcastle/gamemodes/wetsands/entities/entities/`)
are mostly thin bindings: `Initialize` hands `self.kv` to a feature controller
(`WS.Feature ("capture"):BindArea (self, self.kv)`), each `ENT:InputX` forwards
by name (`self.capture:AreaInput (self, "enable", value)`), and the controller
keeps the entity's state in a table keyed by the entity. This plan moves each
entity's state, its I/O and its engine effects into the entity, keeps the rules
as pure models, and keeps managers only for what spans entities. As each entity
converts, the two standing decisions are undone for it: keys a feature parsed as
raw text (`KeepText`) get typed parsers in the entity, and inputs stop
forwarding by name to a feature.

Paths below are under `addons/sandcastle/gamemodes/wetsands/` unless they start
with `tests/`, `docs/`, `.workbench/` or `addons/`. `E/` is
`entities/entities/`, `G/` is `gamemode/`.

## 0. Why the bindings are the way they are (history)

Questions searched (`dt rag/history search`), and what they found:

- *Why are map entities thin bindings to a feature controller?*
  `docs/pass3-halloween.md` §0.1 (commit `e7f53c81`, 2026-09-28): the layers are
  Model, Controller, Entity, View; "Entities are thin bindings from keyvalues,
  inputs and outputs to controller calls. They hold no rules."
  `docs/pass4-koth-cp.md` §5 (2026-09-29), "Bindings (entities: no rules)",
  applied it to rounds, capture and koth.
- *Why are features loaded lazily when an entity spawns?* `56df399c`,
  `f8811b1a`, `c7d153d6` (2026-09-28) and pass3 §0.2: "An entity file requires
  nothing at top level, because GMod registers every entity file on every map";
  `WS.Feature` loads a controller and its client view only on maps whose
  entities ask for it, to keep Lua RAM low (memory: foundation-lazy-loader).
  **This constraint survives the refactor** and shapes §1.
- *Why does a feature parse an entity's keyvalues as raw text?* Only `c132855d`
  and `f80f47c4` (2026-12-04, the entity I/O pattern and `tests/entity_io_test.lua`)
  bear on it: `KeepText` kept the bindings passing the new test without moving
  parsers out of the controllers. No earlier rationale was recorded.
- *Why does Sandcastle's entity own its code but Wetsands binds to features?*
  `e28ec12d` (2026-11-09) split the game, moving the bindings to Wetsands whole;
  the operator's rule of 2026-11-16 (memory: feedback-sandcastle-entities-own-code)
  made Sandcastle's entities owners. `docs/wetsands-sdk-ports-plan.md`
  (`ae76f71c`, 2026-11-21, proposed, no slice started) already plans for
  Wetsands' **capture and round bindings to go**, replaced by Sandcastle's own
  SDK ports, which already own themselves and parse typed keys
  (`sandcastle/entities/entities/trigger_capture_area.lua`: `ParseCount`,
  `ParseFlag`).
- *Hazards' last-frame callbacks*: `0317d3dd` made a removed hazard's callbacks
  in its last frame do nothing because `Unbind` had dropped its model. Once the
  entity holds its model, that guard is gone (risk in §3.1).

## 1. The target shape

### 1.1 The container

A converted entity is a folder entity:

```
E/<class>/
  shared.lua    ENT.Type, ENT.Base, ENT:SetupDataTables (NetworkVars: what clients read of it)
  init.lua      AddCSLuaFile ("shared.lua") (and cl_init.lua if it exists); include ("shared.lua");
                KEYVALUES with typed parsers, OUTPUTS, ENT:Initialize, ENT:InputX methods,
                INPUTS, AcceptInput, Think, OnRemove, and its effects on the engine
  cl_init.lua   only when the entity draws itself (include ("shared.lua"))
  sv_<part>.lua server parts when init.lua passes ~300 lines, included by init.lua
```

What lives in it:

- **State**: every field the controller kept in `self.<table> [ent]` becomes a
  field on `self` (the model instance, `self.hazard`; timers; references to
  other entities). State a client reads becomes a NetworkVar in `shared.lua`
  where it is per-entity; a `SetGlobal2*` key stays only for what a HUD reads
  map-wide.
- **I/O**: `KEYVALUES` parse to typed values (`ParseNumber`, `ParseFlag`,
  `ParseCount`, `ParseText`, one per kind, never `KeepText`); each
  `ENT:InputX` runs the entity's own rule (asks its model, then carries out the
  answer); outputs fire from the entity (`self:TriggerOutput`).
- **Effects**: the controller's "carry out what the model answers" code (the
  hazards controller's `APPLY` table, the wheel's world port) moves into the
  entity as `ENT:Carry (outcome)` or the port's methods on `ENT`.

What it must not do:

- **Load anything at top level.** No `WS.require`, no `WS.Feature`, and no read
  of a Deferred global (`gameplay.hazards` loads its module on first read) at a
  file's top level: GMod runs every entity file on every map. Read them inside
  `Initialize` or later (`local Hazards = gameplay.hazards` as the first line
  of a function). `tests/entity_ownership_test.lua` (§2) holds it.
- **Name a scenario or game** (memory: feedback-entity-scenario-relationship).
- **On NextSoldier's entities (`base_nextsoldier*` and classes on them), gain
  behaviour state** (memory: feedback-nextsoldier-separation): behaviour state
  stays in the actions.

### 1.2 What stays a pure model, in `G/includes/`

A rule that can be stated without GMod (given the entity's state, time and what
happened, it returns an outcome) is a pure model. Models leave `G/features/<f>/`
for `G/includes/gameplay/<name>.lua` (its parts in `G/includes/gameplay/<name>/`),
published with a `Defer` line in `G/includes/gameplay/sh_init.lua`, so a map that
has none of its entities never loads it, and tested with `T.require`. They get a
line in `tests/foundation_layers_test.lua` (rank: gameplay) and in CLAUDE.md's
games index. Precedent: `gameplay.buildings`, the rules of `obj_sentrygun`,
`obj_teleporter` and `obj_door`. The model's interface does not change in this
refactor beyond its module name; it already takes time and randomness as
arguments.

### 1.3 What stays a manager

A manager holds what spans entities: choosing among many, the round's clock and
phases, a per-player or per-caster store, a schedule, a registry. Managers are
`game_manager`, `round_manager` (Sandcastle's), and these Wetsands features,
which keep a controller but lose every per-entity table:

| Manager | Spans | Stays until |
|---|---|---|
| `rounds` | the round, its timers, team clocks, the mode, `WS.Rules` | the SDK-ports plan's slices 3–5 |
| `capture` | the point set, the master's choice among rounds and areas | the SDK-ports plan's slice 6 |
| `combat` | explosions against the world (`Explode`), `TeamOf`, `InRespawnRoom` | stays |
| `attributes` | each player's attributes | stays |
| `spells` | each caster's book | stays |
| `holiday` | the map's holiday, spells on or off, the gift schedule | stays |
| `npc` | the NPC registry by kind, nav check, blockers, routes, profiling | stays |
| `hostage`, `defuse` | the round's rule over all hostages or sites | stays, smaller |

### 1.4 The rule, applied in order

1. **One entity's facts** (its keys, health, timers, progress, its model
   instance) live on the entity. If a manager holds a table keyed by entity,
   that table moves to the entity; the manager keeps at most a weak set of
   them, or finds them with `ents.FindByClass` as TF2 does with
   `FindEntityByClassname`.
2. **A rule statable without GMod** is a pure model in `includes/` (§1.2); the
   entity holds its instance and carries out its answers.
3. **What spans entities of several classes, players or the round** is a
   manager's (§1.3). The entity calls the manager's public methods; it never
   hands the manager its keyvalues or its input names.
4. **Entity to entity**: outputs and inputs (`logic_relay`, `math_counter`,
   memory: feedback-sandcastle-native-io-wiring), else a method on the other
   entity found by class or name (`wheel:IsBusy ()`), never through a feature.
5. **What clients draw**: per-entity state as NetworkVars; a map-wide view and
   per-map client resources (particles, materials) stay a feature's `cl.lua`,
   `sh.lua` and `resources.lua`, loaded by the entity's `Initialize` calling
   `WS.Feature ("<f>")`. A feature may be left with no `sv.lua`: the loader
   (`G/includes/system/features.lua:199`) runs `sh.lua` and returns nil.

## 2. Existing facilities (gmod-reuse)

| Need | Covered by | Used, extended or refused |
|---|---|---|
| Per-entity state and parts | GMod folder entities (`ENT`, `self`), Sandcastle's `item_teamflag/`, `team_train_watcher/` | used |
| What clients read of an entity | `ENT:SetupDataTables` / `NetworkVar` | used |
| Lazy per-map loading of models | `core.namespace` `Defer`, `G/includes/gameplay/sh_init.lua` | used |
| Lazy per-map client views and resources | `WS.Feature` (`G/sh_core.lua:169`, `games.system.features`) | used, features shrink to views |
| A hook that lives as long as the entity | `hook.Add (event, ent, fn)` (GMod removes it once `IsValid (ent)` is false) | used |
| Entities meeting | map I/O, `logic_relay`; `ents.FindByClass` | used |
| Timers in an entity | `ENT:Think`/`NextThink`; `timer.countdown` | used |
| An entity's I/O | `.claude/skills/glua-style/references/entity-io.md`, `tests/entity_io_test.lua` | used; the reference gains a section on owning entities |
| Loading an entity file under LuaJIT | `T.LoadServerInit` (`tests/harness.lua:141`); `tests/flag_test.lua:321` `EntityClass` | **extended**: `T.LoadEntity` (§4.0) |
| Reloading an entity live | `dev.reload`, `addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua:215` | **extended**: folder entities (§4.0) |
| Capture and round entities that own themselves | Sandcastle's SDK ports | used, through `docs/wetsands-sdk-ports-plan.md` |

No new module, library or mechanism is added.

## 3. The families

### 3.1 hazards (the template): `func_croc`, `halloween_zapper`, `tf_generic_bomb`, `tf_pumpkin_bomb`, and `trigger_ignite`

Today: `G/features/hazards/sv.lua` (253 lines) keeps `hazards [ent]`, feeds
damage, touches, inputs and ticks to `features.hazards.model`, and carries out
its outcomes (`APPLY`: EXPLODE, FIZZLE, ZAP, ANIMATE, HURT). Only these four
entities call it. `trigger_ignite` already holds its own `features.hazards.ignite`
model. No `KeepText`.

Moves:

- The model `features.hazards.model` and its parts `croc`, `zapper`,
  `pumpkin_bomb`, `generic_bomb`, `ignite` → `G/includes/gameplay/hazards.lua`
  and `G/includes/gameplay/hazards/<part>.lua`, `Defer (gameplay, "hazards",
  "games.gameplay.hazards")`; parts loaded as `games.gameplay.hazards.<part>`.
- Each outcome goes to the entities that produce it (checked: croc builds
  Animate and Hurt, zapper Zap, the bombs Explode, the pumpkin Fizzle too):
  - `E/func_croc/`: ANIMATE (the prop) and HURT;
  - `E/halloween_zapper/`: ZAP;
  - `E/base_hazard_bomb/` (new base, `ENT.Base = "base_anim"`): the model's
    drive (`OnTakeDamage`, `Touch`, `Think`), `Credited`, EXPLODE and FIZZLE
    (`BlastPoint`, `Scorch`, the blast through `WS.Feature ("combat"):Explode`),
    and `SetUpBody`; `E/tf_pumpkin_bomb/` and `E/tf_generic_bomb/` on it, each
    only its keyvalues, its variant and its inputs;
  - `E/trigger_ignite/`: only its model's path changes.
- `G/features/hazards/sv.lua` is deleted. `sh.lua` (the particles) stays and
  reads `games.gameplay.hazards.pumpkin_bomb`; each entity's `Initialize` calls
  `WS.Feature ("hazards")` so the particles load on the server and clients.

Stays: `combat` (Explode, TeamOf) as a service.

Depends on: combat only. Nothing reads the hazards controller but these entities.

Risks:

- **Last-frame callbacks** (`0317d3dd`): a map's `Kill` or a pumpkin's own blast
  used to unbind at once, so a chained blast or a last Think in that frame did
  nothing. The model's `dead` flag still stops a bomb's echo (`Handle`,
  `model.lua:116`); a zapper or croc Killed by the map keeps its model to the
  end of the frame. Test it (below) and check it live; if a last-frame zap
  shows, `OnRemove` clears `self.hazard` and the callbacks read the entity's
  `IsFinished` state, not a guard on nil.
- **Lua RAM**: the effect code (~200 lines) now compiles on every map with the
  entity files. Measure it (below).
- Two classes on a new base: `tests/entity_baseclass_test.lua` holds bases;
  run it.

### 3.2 wheel: `wheel_of_doom`

Today: `G/features/wheel/sv.lua` (244) keeps a `features.wheel.model` per
wheel, implements its world port, reapplies effects on `player_spawn`, holds
the gravity multiplier and networks the HUD effect (`ws_wheel_effect*`);
`G/features/boss_timer/sv.lua:93` asks `WS.Feature ("wheel"):Busy (wheel)`.

Moves: the model (644) → `gameplay.wheel`; the world port, the effects, the
`player_spawn` reapply (`hook.Add ("player_spawn", self, ...)`), the gravity
multiplier and the HUD keys → `E/wheel_of_doom/`; `ENT:IsBusy ()` replaces
`Controller:Busy`, and `boss_timer` reads `wheel:IsBusy ()`. `sv.lua` is
deleted; `cl.lua` (the effect icon) and `resources.lua` stay.

Stays: `attributes` (speed, jump, head scale per player).

Depends on: attributes; read by boss_timer.

Risks: the wheel's effects end with the entity (as `CWheelOfDoom` keeps its
effect manager); today they outlive it while the controller lives. A map
cleanup between rounds now clears them. Check this matches TF2 on the live
server before deciding it is a fix.

### 3.3 arena: `tf_logic_arena`

Today: `G/features/arena/sv.lua` (93) sets the arena mode on the rounds
controller, gives the round the arena's convars, fires `OnArenaRoundStart` and
`OnCapEnabled` on the entity and publishes `ws_arena_cap_enable_time`.

Moves: all of it into `E/tf_logic_arena/` (CArenaLogic is that entity in TF2);
`features.arena.round` → `gameplay.arena`. The entity hears the arena round
start through `rounds:AddRoundListener (PHASE_ARENA_START, ...)` calling its
own `self:InputRoundStart ()`-style method, and removes the listener in
`OnRemove`: the rounds manager gains `RemoveRoundListener (fn)` (its listeners
are deduplicated by source line, `G/features/rounds/sv.lua:287`, so a removed
entity's closure would otherwise stay until the next one replaces it).
`sv.lua` is deleted; `cl.lua` and `resources.lua` stay.

Depends on: rounds (manager). When the SDK-ports plan's slice 3 puts Wetsands
on `sc_gamerules`, which sends `RoundSpawn`/`RoundActivate` as inputs to every
entity (`sandcastle/entities/entities/sc_gamerules.lua:111`), the listener lines
go and the inputs reach the methods directly.

Risks: listener order (`LISTEN_LOGIC`) must be what it was; `rounds_modes_test`
and `features_arena_round_test` cover the mode.

### 3.4 koth: `tf_logic_koth`

Today: `G/features/koth/sv.lua` (137) holds the `Koth` model, makes the two
team clocks through the rounds controller at RoundSpawn, locks the points
through the capture controller at RoundActivate, maps `Set/Add<Team>Timer` to
the clocks, and publishes `ws_koth_clock_*` at 10 Hz.

Moves: all of it into `E/tf_logic_koth/`; `features.koth.model` →
`gameplay.koth`. `InputRoundSpawn` and `InputRoundActivate` do the work
themselves (they already exist as methods); the round listeners call them, as
in §3.3. The 10 Hz publish becomes the entity's `Think`. `sv.lua` is deleted;
`cl.lua` stays.

Stays: rounds (`CreateTimer`, `SetTeamClock`, `TeamClock`, `TimerInput`,
`TimerOf`, `SetMode`), capture (`Points`, `SetPointLocked`,
`SetPointUnlockTime`) as managers, reached only through those methods so the
SDK-ports slices change the call sites in this one folder.

Depends on: rounds and capture. Do it after arena, and before the SDK-ports
slice 4 (the timer) only if the operator wants it sooner; otherwise after.

Risks: the clocks are named `zz_red_koth_timer`/`zz_blue_koth_timer` so maps'
AddOutputs reach them; keep the names. `aiwar_koth_test` and wartactics'
koth scenario read the clocks: run the `war` group.

### 3.5 holiday: `tf_logic_holiday`, `tf_logic_on_holiday`, `halloween_fortune_teller`, `tf_halloween_gift_pickup`, `tf_halloween_gift_spawn_location`, `tf_spell_pickup`

Today: `G/features/holiday/sv.lua` (223) owns the holiday model (which holiday,
spells on), the gift schedule, spell pickup drops, and every fortune teller's
model and effects. Read by haunting, spells, boss_timer and tag.

Moves:

- `E/halloween_fortune_teller/`: its timeline model (`features.holiday.fortune`
  → `gameplay.holiday.fortune`), `BindFortuneTeller`, `FortuneInput`,
  `ThinkFortune`, `CarryOutFortune` (outputs, sounds, teleports).
- `E/tf_halloween_gift_pickup/`: its touch and despawn (it already holds
  `self.gift`); `E/tf_spell_pickup/`: its touch, handing the spell to the
  spells manager.
- `E/tf_logic_on_holiday/`: `Fire` asks the manager's `HolidayActive` and fires
  its own `Is*` outputs.
- `E/tf_logic_holiday/`: parses `holiday_type` typed and tells the manager
  (`SetHoliday`), and `HalloweenSetUsingSpells` calls `SetUsingSpells`.

Stays: the holiday manager (the map's holiday and spells are gamerules state,
`CTFGameRules::IsHolidayActive`, read by four features), the gift schedule
(spans players and the spawn locations), `AddGiftLocation`.

Depends on: spells (pickups), haunting and boss_timer (readers, unchanged).

Risks: six entities and four readers; the holiday model's tests
(`features_holiday_model_test`, `fortune_test`, `holiday_on_holiday_test`)
split between the manager's model and the fortune teller's.

### 3.6 The rest

Each is small; convert one family per commit, in this order.

| Family | Entities | Moves to the entity | Stays a manager |
|---|---|---|---|
| combat | `tf_point_weapon_mimic` | `BindWeaponMimic`, `FireWeaponMimic` and its mimic model's state | `Explode`, `TeamOf`, `InRespawnRoom` |
| attributes | `trigger_add_or_remove_tf_player_attributes` | already only touches; check it forwards no input by name | the per-player store |
| mvm | `tf_logic_mann_vs_machine` | the mode it sets, typed keys | the wave (spans the round, flags, spawn rooms) |
| defuse | `func_bomb_target`, `cs_defuse_logic` | the site's own state; `cs_defuse_logic` parses its 7 `KeepText` keys typed (`features.defuse.config`'s parsers move in) and the manager reads the typed values | the round's bomb, plant and defuse across sites |
| hostage | `hostage_entity`, `cs_logic_hostage` | the hostage's observed state; `cs_logic_hostage`'s 4 `KeepText` keys typed | the round's rule over all hostages |
| spells | `tf_projectile_spell*`, `tf_spell_meteorshowerspawner` | each shot's state (`BindSpellProjectile`'s table) | each caster's book |

### 3.7 npc: `tf_zombie_spawner`, `tf_zombie`, `tf_projectile_spellspawnzombie`, `halloween_base_boss` and its bosses

Today: `G/features/npc/sv.lua` and parts (2,123) keep an `Npc` per NPC (which
`base_nextsoldier_npc` already holds as `self.npc`), the spawner models, a
registry by kind, per-variant shared state, the nav check, blockers, routes and
profiling.

Moves: `E/tf_zombie_spawner/` owns its spawner model and parses its 6 `KeepText`
keys typed (`Zombie.SpawnerConfig`'s parsing moves in); `tf_zombie`'s 2
`KeepText` keys typed.

Stays: everything else. The bosses are on `base_nextsoldier_combat`, so they
gain no behaviour state (memory: feedback-nextsoldier-separation); the
controller's per-entity table becomes a registry (weak set by kind) only.

Risks: the largest blast radius (bosses, skeletons, the AI war's soldiers);
run the `nextsoldier` and `war` groups too.

### 3.8 capture and rounds: through the SDK-ports plan

`trigger_capture_area`, `team_control_point_master`, `team_round_timer`,
`tf_gamerules` and `ws_gamerules` are not converted here:
`docs/wetsands-sdk-ports-plan.md` deletes them in favour of Sandcastle's own
ports, which already own their state and parse typed keys. Converting them
first would be work thrown away. This plan adds to that one:

- The entities Sandcastle has no port of: `team_control_point_round` (5
  `KeepText`), `tf_logic_cp_timer` (4), `headless_hatman`'s capture port,
  `cs_gamerules`, `tf_logic_competitive`, `tf_logic_player_destruction`,
  `tf_logic_robot_destruction`, `npc_ctfbot`'s read of the round mode. In its
  slice 6, port `team_control_point_round` and `tf_logic_cp_timer` to
  Sandcastle from source-sdk-2013 as the others were (memory:
  feedback-sandcastle-gamerules-proxies); the rest follow §1.4 once the round
  they read is Sandcastle's.
- If the operator declines the SDK-ports plan, capture converts last here,
  with the master (its choice among rounds and areas) as the manager, and the
  rounds feature stays the round's manager with its timer per
  `team_round_timer` moved onto the entity.

## 4. Order and acceptance

Order: 0 groundwork, 1 hazards (template), 2 wheel, 3 arena, 4 koth, 5 holiday,
6 the rest (combat, attributes, mvm, defuse, hostage, spells), 7 npc, 8 capture
and rounds (the SDK-ports plan). Each step is one or more signed commits on
main, pushed as it passes (memory: feedback-commit-push-often).

For every step:

- Write or move the tests first and watch the new ones fail.
- `.workbench/bin/check/lua_format.py --check <changed paths>` exits 0.
- `.workbench/bin/check/check_lua.sh <groups>` passes (groups named per step;
  `--changed` also works). Never `all` (the operator's).
- `tests/entity_io_test.lua` passes for the new folders (it walks folder
  entities already).
- Live, per `.claude/rules/live-server.md`: `dev.reload ({ files = { ... }, cleanup = true })`
  (`cleanup` because `Initialize` must run again for live entities to build
  their own state; the controller they bound to is gone), `lua_errors` with
  `since` shows nothing new, and the checks named per step return as data
  from `lua_run`. Before and after, `ws_memory` on a map without the family's
  entities (`ctf_2fort`): record both numbers in the commit message.

### 4.0 Groundwork

1. **`dev.reload` reloads folder entities.** Today `Classify`
   (`sv_reload.lua:102`) names the class from the file name, so
   `E/func_croc/init.lua` is class `init` and is skipped. Test first: a case
   beside `tests/dev_reload_adopt_test.lua` (a new `tests/dev_reload_entity_test.lua`) that
   classifies `.../entities/entities/func_croc/init.lua` and
   `.../func_croc/shared.lua` as entity `func_croc`, running `init.lua`.
   Then fix `Classify` and `ReloadEntity` (`ENT.Folder` already set).
2. **`T.LoadEntity (path, env)`** in `tests/harness.lua`, built on
   `T.LoadServerInit`: sets `env.ENT = {}`, resolves `include ("shared.lua")`
   relative to the folder, returns the class. Factor `flag_test.lua`'s
   `EntityClass` onto it so there is one way; `tests/harness_test.lua`
   gains a case.
3. **`tests/entity_ownership_test.lua`** (tooling group), a ratchet over a
   `CONVERTED` list of classes, one line per converted entity:
   - its folder exists and its old single file does not;
   - no `KeepText` in it;
   - no forwarding: no `:%u%a*Input%s*%(%s*self%s*,%s*"` and no
     `:Bind%a*%s*%(%s*self` naming its own family's feature;
   - nothing loaded at top level: no unindented line reading `WS.require`,
     `WS.Feature` or a Deferred global (take the names from
     `T.Published.module`); this replaces `croc_test.lua`'s "W8 bindings"
     check, whose list moves into it;
   - and a `RETIRED` list of controller files that must not exist
     (`G/features/hazards/sv.lua` after step 1).
4. **The reference.** `.claude/skills/glua-style/references/entity-io.md`
   gains a section "An entity that owns itself" summarising §1, so later work
   follows it.

Run: `check_lua.sh tooling`. Live: `dev.reload` of a touched folder entity
returns `{ entity = "<class>" }`, not `skipped`.

### 4.1 hazards (template)

Tests (first):

- Move `tests/features_hazards_model_test.lua` →
  `tests/games_gameplay_hazards_test.lua`, `tests/croc_test.lua` →
  `tests/games_gameplay_hazards_croc_test.lua`; `tests/trigger_ignite_test.lua`
  requires `games.gameplay.hazards.ignite`. Update `tests/suites.lua` (they
  join the `games` group) and `tests/foundation_layers_test.lua`.
- New `tests/hazards_entities_test.lua` (features group), loading each folder
  through `T.LoadEntity` with fakes of GMod's surface (`ents.Create`,
  `util.ParticleTracerEx`, `TakeDamageInfo`, `TriggerOutput` recorded, a fake
  combat with `Explode` and `TeamOf`):
  - a pumpkin damaged to 0 by a RED attacker explodes once, crediting its
    thrower's owner, fires its output and removes itself; damaged again in the
    same frame, it does nothing;
  - a generic bomb's `Detonate` input explodes it with its keyvalues' radius
    and damage;
  - a croc's touch by a RED player plays the croc prop at their feet; still
    inside after the delay, they take the bite and `OnEat` and `OnEatRed` fire;
    one who left takes nothing;
  - a zapper's `Enable` then think zaps each toucher once per interval; after
    `Disable`, none;
  - a zapper removed by `Kill` zaps nobody in its last frame (§3.1 risk).
- Add `func_croc`, `halloween_zapper`, `tf_pumpkin_bomb`, `tf_generic_bomb`,
  `trigger_ignite` to `CONVERTED`, `G/features/hazards/sv.lua` to `RETIRED`.

Run: `check_lua.sh games features tooling`.

Live: on any map, `lua_run` spawns a `tf_pumpkin_bomb` and a
`tf_generic_bomb` in front of a bot, deals each enough damage with a RED
attacker, and returns `{ pumpkin = IsValid (p), bomb = IsValid (b) }` a tick
later (both false) and the bot's health drop; `game_events` shows the kills
credited. On `pl_terror_event` (croc) and `plr_hightower_event` (zappers) if
the dev server has them (`.workbench/gmod.toml`), `scenario_save` once, then a
player walked into the croc loses health and the map's `OnEat` relay fires
(`dev_gamerules_harness` trace), and the zappers draw beams after their
relays `Enable` them; if the maps are absent, list these for the operator's
in-game check. `ws_memory` on `ctf_2fort` before and after: if it grows by
more than 50 KB, stop and report (judgment call 7).

The template is done when a reviewer can convert the next family by copying
its shape: folder, typed keys, `ENT:Carry`, model in `includes/gameplay`,
feature reduced to `sh.lua`, entity test through `T.LoadEntity`, ratchet line.

### 4.2 wheel

Tests: `tests/wheel_test.lua` → `tests/games_gameplay_wheel_test.lua` for the
model; its file-reading case (`wheel_test.lua:599`) reads
`E/wheel_of_doom/init.lua`. New `tests/wheel_entities_test.lua`: a spin's
effect reapplied to a player who respawns while it lasts; `IsBusy` true while
spinning; gravity restored when the effect ends and when the wheel is removed.
Ratchet: `wheel_of_doom`; `G/features/wheel/sv.lua` retired.
Run: `check_lua.sh games features tooling`.
Live: spawn a `wheel_of_doom` by `lua_run`, fire `Spin`, return
`{ busy = w:IsBusy (), effect = GetGlobal2String ("ws_wheel_effect") }`, then
after a respawn the player's attributes (`WS.Feature ("attributes"):Of (ply)`).

### 4.3 arena

Tests: `features_arena_round_test` → `games_gameplay_arena_test`; new
`arena_entities_test`: at the arena round's start `OnArenaRoundStart` fires;
`OnCapEnabled` fires once the cap-enable time passes, not before; a removed
logic's listener is gone (`RemoveRoundListener`, tested in the rounds
controller's own test). Ratchet: `tf_logic_arena`; `G/features/arena/sv.lua`.
Run: `check_lua.sh games rounds tooling`.
Live: on an arena map (`arena_well` or the one `gmod.toml` lists),
`mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0`, then `lua_run` returns
`GetGlobal2Float ("ws_arena_cap_enable_time")` and the point's lock state
before and after it; `game_events` shows the round start.

### 4.4 koth

Tests: `tests/koth_test.lua`'s model cases →
`tests/games_gameplay_koth_test.lua`; its "as the koth controller does it"
glue (`koth_test.lua:143`, `:173`) becomes `tests/koth_entities_test.lua`
driving `E/tf_logic_koth/` with the rounds and capture managers faked by
their public methods: RoundSpawn makes two paused clocks named
`zz_red_koth_timer`/`zz_blue_koth_timer` of `timer_length`, a second
RoundSpawn replaces rather than doubles them; RoundActivate locks every point
for `unlock_point`; `SetRedTimer 60` reaches RED's clock.
Ratchet: `tf_logic_koth`; `G/features/koth/sv.lua`.
Run: `check_lua.sh games rounds war tooling`.
Live: `koth_viaduct` (`change_map` with the `after` that turns off the
limits), `scenario_save`; `lua_run` returns both clocks' remaining time and
`ws_koth_clock_*` keys; capture the point with a bot and check the capping
team's clock runs and the other's pauses.

### 4.5 holiday

Tests: `features_holiday_model_test`, `fortune_test`,
`holiday_on_holiday_test` → `games_gameplay_holiday*_test`; new
`holiday_entities_test`: a fortune teller's timeline fires its outputs and
teleports in order; `tf_logic_on_holiday`'s `Fire` fires `IsHalloween` on a
Halloween map; a gift is taken only by its player. Ratchet: the six classes;
no `RETIRED` (the manager stays), but the holiday controller has no method
taking an entity it keeps state for (`BindFortuneTeller`, `FortuneInput`,
`ThinkFortune`, `UnbindFortuneTeller`, `CarryOutFortune` absent).
Run: `check_lua.sh games features tooling`.
Live: on a Halloween map (`tf_forced_holiday 2` on any map otherwise),
`lua_run` returns the holiday manager's mode and spells; `HalloweenSetUsingSpells 1`
through `ent_fire` gives players spellbooks; a fortune teller's `StartFortuneTelling`
runs its outputs (`dev_gamerules_harness` trace).

### 4.6 The rest, 4.7 npc

Each follows 4.1's shape: the family's model tests renamed into `games`, an
entity test per converted class through `T.LoadEntity` (for the `KeepText`
entities, a case per key: typed value parsed, empty or bad text gives the
entity's default), a ratchet line, the groups owning its sources
(`check_lua.sh --changed` lists them; npc also `nextsoldier war`), and a live
check that spawns or loads the entity and returns its state by `lua_run`.
For defuse and hostage, play one round on a `de_`/`cs_` map from a saved
scenario and compare `game_events` with a round played before the change.

### 4.8 capture and rounds

Acceptance is the SDK-ports plan's, plus: at its end `KeepText` appears in no
entity (`grep -rn KeepText addons/sandcastle/gamemodes` prints nothing) and
`entity_ownership_test` lists every Wetsands map entity that is not a stub.

## 5. What happens to the feature controllers and their tests

| Feature | After this plan |
|---|---|
| hazards | `sv.lua` gone; `sh.lua` (particles) only |
| wheel | `sv.lua` gone; `cl.lua`, `resources.lua` |
| arena | `sv.lua` gone; `cl.lua`, `resources.lua` |
| koth | `sv.lua` gone; `cl.lua` |
| holiday | `sv.lua` shrinks to the holiday manager; `fortune.lua`, `gift.lua` models move to `gameplay.holiday` |
| combat | loses `BindProjectile`, `BindWeaponMimic`, `FireWeaponMimic`; keeps `Explode`, `TeamOf`, `InRespawnRoom` |
| defuse, hostage | lose config parsing and per-site, per-hostage tables; keep the round's rule |
| spells | loses the per-shot table |
| npc | its per-entity table becomes a registry; spawner models go to `tf_zombie_spawner` |
| capture, rounds | per the SDK-ports plan |

The tests: of the `tests/features_*` tests for these families, none drives a
controller today (counted: the ones that load `sv.lua`, `FeatureTree` or
`T.Wiring` are graveyard, aiwar, world, builder, payload and
`features_capture_rebuild`). They test the pure models, so they move with the
models to `tests/games_gameplay_<model>*_test.lua` and the `games` group,
unchanged but for the module names. The controllers' glue, which no LuaJIT
test covers today (koth_test re-implements it in the test), gets its first
coverage as the entity tests above. `capture_controller_load_test`,
`rounds_controller_load_test` and `features_capture_rebuild_test` belong to
the SDK-ports plan.

## 6. Judgment calls

1. **Models go to `includes/gameplay/`, not the entity's folder** as Sandcastle
   does (`team_train_watcher/model.lua`): `Defer` keeps them off maps that do
   not use them, and a folder's `include` at top level would load them on
   every map. The alternative is a folder `model.lua` included from
   `Initialize`; it keeps a family in one folder at the cost of a load
   mechanism of our own.
2. **Capture and rounds are left to the SDK-ports plan** rather than converted
   in place, because that plan deletes those bindings. It needs the
   operator's approval to proceed; §3.8 says what happens if not.
3. **Features shrink to views and resources instead of disappearing**: a
   folder entity's `cl_init.lua` runs on every client on every map, so a
   per-map view stays behind `WS.Feature`.
4. **Every converted entity becomes a folder**, even a short one, so the
   shape is one; accept-and-ignore stubs (`tf_logic_robot_destruction`) stay
   single files.
5. **The round reaches an entity through the rounds manager's listeners**
   (plus a new `RemoveRoundListener`) until the SDK-ports slice 3 sends
   `RoundSpawn`/`RoundActivate` as inputs, rather than making Wetsands' round
   send those inputs now, which would double-run the capture bindings'
   handlers before they go.
6. **A base entity, `base_hazard_bomb`, for the two bombs**, rather than each
   carrying its copy of the blast; TF2 has them as separate classes.
7. **The RAM threshold** of 50 KB per family on a map without its entities is
   a guess to be replaced by the template's measurement.
8. **The wheel's effects end with the wheel** (TF2's behaviour, by reading
   `CWheelOfDoom`); today they outlive it.
9. **Entity tests fake GMod's surface** (`ents`, `util`, outputs) and the
   managers' public methods, as `flag_test.lua` does; they never fake the
   entity's own model.
