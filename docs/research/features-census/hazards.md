# hazards

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). `G/` is `gamemodes/wetsands/gamemode/`,
`E/` is `gamemodes/wetsands/entities/entities/`, `S/` and `SE/` are Sandcastle's. Unchanged between
`main` and `indev`. No main-era record existed.

**What it is:** a particle loader. The hazards themselves are their entities' since the
entity-ownership plan: each of `base_hazard_bomb`'s bombs (`tf_pumpkin_bomb`, `tf_generic_bomb`),
`func_croc` and `halloween_zapper` holds a `gameplay.hazards` model with its variant, and
`trigger_ignite` an `IgniteModel` (`G/features/hazards/sv.lua:1-4`). The feature loads
`item_fx.pcf`, `halloween.pcf` and `scary_ghost.pcf` on the server and its clients, and precaches
the pumpkin's three systems, as the first hazard on a map asks.

**Size:** 25 lines in 2 files: sh 20, sv 5 (returns `{}`). The models it is named for,
`G/includes/gameplay/hazards.lua` and its parts, are 690 lines: the base 145 (4 top-level
locals), `croc` 85, `zapper` 96, `pumpkin_bomb` 140, `generic_bomb` 100, `ignite` 124 (4 to 9
locals each). The entities: `base_hazard_bomb` 180, `tf_pumpkin_bomb` 32, `tf_generic_bomb` 94,
`func_croc` 127, `halloween_zapper` 148, `trigger_ignite.lua` (single file).

## State it holds
None. Each hazard's state is its entity's `self.hazard` (or `self.ignite`).

## Wiring
- `sh.lua:16-20`: `game.AddParticles` for the three files; `PrecacheParticleSystem` for
  `Pumpkin.EXPLODE_PARTICLE`, `GOOP_RED`, `GOOP_BLUE`.
- Loaded by `base_hazard_bomb/init.lua:42`, `func_croc/init.lua:50`,
  `halloween_zapper/init.lua:46` (`WS.Feature ("hazards")`). `trigger_ignite` does not load it.
- No hooks, net, timers, convars or resources.

## Inbound: who uses it
- The feature: only those three entities' `Initialize`, to be loaded.
- `gameplay.hazards` (the base): `base_hazard_bomb/init.lua:23,44,165` and `shared.lua`,
  `func_croc/init.lua:52,121`, `halloween_zapper/init.lua:49,123` (`New`, `ZAP`, the outcome
  kinds), and the four variants (`require ("games.gameplay.hazards")`).
- The variants: each by its own entity, by name (`ENT.Variant = "games.gameplay.hazards.<name>"`
  at `tf_pumpkin_bomb/init.lua:8`, `tf_generic_bomb/init.lua:6`; `VARIANT` at
  `func_croc/init.lua:13`, `halloween_zapper/init.lua:10`), and `pumpkin_bomb` by the feature's
  `sh.lua:7`. The spells' MIRV spawns `tf_pumpkin_bomb` by class (`G/includes/spells/mirv.lua:32`),
and `entity_spawn_manager.lua` names the class; neither reads the model.
- `ignite`: `trigger_ignite.lua:35,69`.
- Tests (group `features`): `features_hazards_model_test.lua` (521 lines, 21 tests; its
  `:444-513` are the holiday's gift model, not a hazard), `croc_test.lua` (178, 12),
  `trigger_ignite_test.lua` (165, 9). `wartactics_hazards_test.lua` is the war's nav hazards,
  unrelated.

## Outbound: what it uses
- The feature: `WS.require ("games.gameplay.hazards.pumpkin_bomb")` (`sh.lua:7`).
- The models: `gameplay.teams` (`croc.lua:28-29` RED/BLUE outputs; `pumpkin_bomb.lua:19,51`
  `Teams.HALLOWEEN`, team 5), `gameplay.players` (`ignite.lua:22,33-41,72`: `COND.BURNING` and four
  invulnerabilities). Nothing of foundation.
- The entities: the combat feature (`TeamOf` at `base_hazard_bomb/init.lua:70`,
  `func_croc/init.lua:65`, `halloween_zapper/init.lua:72`; `Explode` at
  `base_hazard_bomb/init.lua:136`), `WS.FindByName`, `WS.PlayersInside`
  (`halloween_zapper/init.lua:51,64`), `WS.InCondition`, `WS.AddCondition`,
  `WS.PlayerRules.COND.BURNING` (`trigger_ignite.lua:40,51`).

## Client side
Only `sh.lua`'s particles: what lets clients draw `pumpkin_explode`, the goop, the zaps and
`ghost_appearation`. The bombs' `cl_init.lua` files only include `shared.lua`.

## Sandcastle counterpart
None. Sandcastle has no hazard entities, no conditions and no Halloween team.

## Proposed destination
1. **The base `gameplay.hazards` (145) → a Sandcastle plain library `includes/hazards.lua`**,
   returning its table, taken with `GAMEMODE:Include ("hazards")` by the three entity families
   that share it (`base_hazard_bomb`, `func_croc`, `halloween_zapper`). Three readers sharing one
   template (`New`, `Hazard:*`, `Explode`, `Fizzle`, `Zap`, `Hurt`, `TakeHealth`): a library, not
   a global; no shared resource behind it. It names no Wetsands noun. **Contestable:** a trait
   (`trait_hazard`) mixed into each entity. Cost: the model is a value the entity holds, not
   methods on the entity, so a trait would turn it inside out and its fake-world tests with it.
2. **Each variant → its entity's own code**: `croc` → `func_croc/`, `zapper` →
   `halloween_zapper/`, `pumpkin_bomb` → `tf_pumpkin_bomb/`, `generic_bomb` →
   `tf_generic_bomb/`, each a file of the folder entity requiring the library. One reader each
   (the feature's precache aside, which moves with the particles).
   **Contestable:** one library with the variants in it (~566 lines, ~32 top-level locals, inside
   LuaJIT's limits). Cost: a reader pays for every variant, and the variants change with their
   entities, not with each other.
3. **`ignite` → `trigger_ignite`'s own code.** It shares nothing of the base (a standalone
   `IgniteModel`), one reader.
4. **`sh.lua`'s particles → each entity's `shared.lua`** (the pumpkin's precache with
   `tf_pumpkin_bomb`, the zaps with `halloween_zapper`, `scary_ghost.pcf` with
   `tf_generic_bomb`, whose map keyvalue names `ghost_appearation`), or `game_halloween`'s
   client half where they are Halloween's (`holiday.md` piece 2).
5. **`sv.lua`:** deleted.
6. **Not a global.**

Where the entities live follows what they need: the library can be Sandcastle's at once (it reads
only `gameplay.teams`' numbers through its variants); the entities wait for combat's `TeamOf` and
`Explode`, the conditions and the Halloween team.

## Blockers and risks
- **Combat** (`TeamOf`, `Explode`): every hazard entity asks the combat feature. Sandcastle has
  no counterpart; a port or combat's own move comes first.
- **Conditions:** `trigger_ignite` and the `ignite` model read `COND.BURNING` and the
  invulnerabilities (Wetsands' `gameplay.players`, `WS.AddCondition`).
- **The Halloween team:** `pumpkin_bomb.TEAM = Teams.HALLOWEEN` (5). Sandcastle's teams are
  RED and BLU only (`S/shared.lua:48`).
- **`WS.FindByName`, `WS.PlayersInside`** (the zapper): Wetsands helpers with GMod equivalents
  (`ents.FindByName`, a box search), to replace as it moves.
- **Client particles without the loader:** today `system_feature_load` takes `sh.lua` to
  clients as the first hazard spawns. Moved into an entity's `shared.lua`, they load on clients
  as GMod registers the class, for every map (inferred from GMod's entity loading). `func_croc`
  and `trigger_ignite` are brush entities, and `halloween_zapper` a point entity sending nothing
  (`TRANSMIT_NEVER`, `halloween_zapper/init.lua:37-38`), so none of their code runs on a client
  but what a client-side file loads; `func_croc` and the zapper are single-file or `init.lua`-only
  today, so their particles need a file clients run (a `shared.lua` they gain, or
  `game_halloween`'s client half).
- **Tests to split:** the gift tests in `features_hazards_model_test.lua:444-513` go with the
  gift (`holiday.md` piece 3), and the file's variant tests with each entity.
