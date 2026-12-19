# haunting

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`, nextsoldier `b8b022b`, wartactics
`c475c1a`). `G/` is `gamemodes/wetsands/gamemode/`, `E/` is `gamemodes/wetsands/entities/entities/`,
`S/` and `SE/` are Sandcastle's `gamemode/` and `entities/entities/`. No file of this feature changed
between `main` and `indev`; what changed is around it (the soldier's folder, `battle_brawlers`, the
placement rule).

**What it is:** TF2's Halloween NPCs as `npc.nextbot` variants: MONOCULUS (`eyeball_boss`), the
Horseless Headless Horsemann (`headless_hatman`), Merasmus, the skeletons (`zombie`), the ghost;
their shared boss template (`halloween_boss`) and the hover locomotion MONOCULUS and Merasmus fly by
(`hover`). Plus a 57-line controller that is `CTFGameRules::BeginHaunting`: it keeps the ghosts
about and spawns more (`G/includes/haunting/sv.lua:1-5`). In the loader's sense the feature is only
that controller; the 4.1k lines of variants are pure modules the entities `WS.require` by name
(`ENT.Variant = "includes.haunting.merasmus"`), and none needs the feature loaded.

**Size:** 4,183 lines in 8 files. sv 57 (`sv.lua`); no cl, sh or `resources.lua`. Pure modules
4,126: `merasmus` 1,614, `eyeball_boss` 900, `zombie` 630, `headless_hatman` 528, `ghost` 189,
`halloween_boss` 185, `hover` 80. Top-level locals (counted by script): merasmus 81, eyeball 45,
zombie 29, hatman 26, halloween_boss 9, ghost 8, hover 5: **203 together**.

Its entities add 954 lines (`merasmus` 278, `teleport_vortex` 153, `tf_zombie_spawner/` 82, `tf_zombie`
79, `tf_merasmus_trick_or_treat_prop` 78, `eyeball_boss` 75, `tf_projectile_spellspawnzombie` 74,
`halloween_base_boss` 65, `ghost` 36, `headless_hatman` 34), and the two binding bases they stand on
another 559 (`base_nextsoldier_npc` 451, `base_nextsoldier_combat` 108). Those two bases have **no
subclass outside this family**: `base_nextsoldier_combat`'s are `halloween_base_boss`, `tf_zombie`,
`ghost`; `base_nextsoldier_npc`'s only one is `base_nextsoldier_combat` (every other mention on
indev is a comment: `npc_civilian.lua:57`, `features/combat/sv.lua:23`, `aiwar/sv_relations.lua:145`).

## State it holds
- Controller (`sv.lua:10-15`): `npcs` (the npc controller), `holiday` (the holiday controller),
  `ghosts`, the ghost entities about, oldest first. Lives for the map; dead entries are dropped at
  each `BeginHaunting` (`sv.lua:43-46`).
- The variants keep no module state. Each NPC's state is the table its variant's `NewState`
  builds, held by the npc controller's `Npc` for that entity (`G/includes/npc_manager/sv.lua:91-101`).
  What all NPCs of one variant share (Merasmus's and MONOCULUS's level) is the npc controller's
  `Shared (variantName)` (`npc/sv.lua:118`).

## Wiring
- The controller registers nothing: no hooks, timers, net messages or convars.
- The variants reach the engine only through ports: the actor port (`npc.actor.METHODS`), the
  combatant port (`npc.combatant.METHODS`, implemented by `E/base_nextsoldier_combat.lua:52-108`),
  the boss port `halloween_boss.METHODS` (`Break`, `FireGameEvent`), and each variant's own
  `METHODS` (the ghost's `FeelerHit`, Merasmus's ~25, the hatman's `ControlPoints`).
- Game events: the bosses fire the npc feature's `boss_events` (`game_eyeball_boss_*`,
  `game_merasmus_*`, `game_pumpkin_lord_*`) through `halloween_base_boss:FireGameEvent` →
  `WS.Events.Fire` (`E/halloween_base_boss.lua:62-65`): Wetsands' v1 registry, not Sandcastle's
  `game_events`.
- Convars: each boss's `CONVARS` (TF2's names and defaults), made as cheats on first ask by the
  npc controller's `BossConvars` (`npc/sv.lua:135`), from `halloween_base_boss.lua:32`.
- Locomotion: `base_nextsoldier_npc` turns a variant's `PATH` into a pricer from
  `nextsoldier.locomotion [variant.PATH]` (`base_nextsoldier_npc.lua:177-179`): the hatman and
  Merasmus `path_ground`, the skeletons `path_scatter` (`headless_hatman.lua:26`, `merasmus.lua:78`,
  `zombie.lua:28`). A variant with `HOVER` is flown by `WS.require ("includes.haunting.hover")`
  named in the base (`base_nextsoldier_npc.lua:88`).

## Inbound: who uses it
Entities:
- `E/wheel_of_doom/init.lua:198-200`: `WS.Feature ("haunting"):BeginHaunting (count, min, max)`,
  the wheel's Ghosts whammy. The only loader of the feature.
- `E/ghost.lua:10`, `eyeball_boss.lua:12`, `headless_hatman.lua:10`, `merasmus.lua:14`,
  `tf_zombie.lua:15`: `ENT.Variant = "includes.haunting.<x>"`, bound by
  `base_nextsoldier_npc:Initialize` (`WS.require (self.Variant)`, `npcs:Bind`, `:166-168`). They
  reach into the model by module name.
- `E/base_nextsoldier_npc.lua:88`: `hover.New (cfg, Vector)` for a variant with `HOVER` (only
  MONOCULUS). `E/merasmus.lua:179`: `hover.New (Merasmus.FLYING, Vector)`.
- `E/teleport_vortex.lua:51-68`: `eyeball_boss`'s `Vortex`, `VORTEX_BOOK_MODEL`,
  `VORTEX_HALF_WIDTH`.
- `E/tf_merasmus_trick_or_treat_prop.lua:29-61`: `merasmus`'s `PROP_PARTICLE`, `PROP_SOUND`,
  `PROP_LOOT_MODEL_SCALE`, `BLOOD_PARTICLE`, `PropDamage`.
- `E/tf_zombie_spawner/init.lua:41-42`: `zombie.SpawnerConfig`.
- `E/tf_projectile_spellspawnzombie.lua:32-72`: `zombie`'s `SkullThrow`, `HatchConfig`,
  `ZOMBIE_CLASS`, `GoopParticle`, `GOOP_*`, `SKULL_SOUND`.

Gamemode files and other features (all reach into the model by name):
- `G/includes/boss_timer/model.lua:36,50` and `sv.lua:14,20`: `halloween_boss` (`SpawnAt`, `KIND`),
  `merasmus` (as the scenario's variant: `SpawnInterval`, `SharedLevel`, `CONVARS`, `BOSS_TYPE`,
  `NEUTRALIZES_POINT`, `WAITS_FOR_WHEEL`).
- `G/includes/holiday/sv.lua:57-58`: `ghost.HauntingAllowed`.
- `G/includes/spells/spawn_boss.lua:10-11`: `halloween_boss`, `eyeball_boss`;
  `spells/skeleton_horde.lua:8,40,44`: `zombie` (`SKULL_CLASS`, `SKELETON_NORMAL`). Another
  agent's (spells).
- `G/includes/npc_manager/sv.lua` binds any variant generically; `npc/boss_events.lua:5` names
  `halloween_boss` in a comment.

## Outbound: what it uses
- **Other features:** `npc` (controller: `Bind`, `Unbind`, `Spawn`, `Shared`, `BossConvars`,
  `All (kind)`, `SpawnRoomTeam`, `SetBossHealth`, `EnginePathCost`; client: `UpdateMerasmus`;
  module `includes.npc_manager.boss_events`, required by hatman, eyeball and Merasmus); `holiday`
  (`HauntingAllowed`); `tag` (the hatman's IT: `me:Tag ():Get/Set/Warn`,
  `headless_hatman.lua:219-399`, via `base_nextsoldier_combat:Tag` → `WS.Feature ("tag")`, `:101`);
  `capture` (the hatman entity's `ControlPoints`, `E/headless_hatman.lua:20-33`); `boss_timer`
  (the `merasmus` entity: `Start`, `MapSpawned`, behind `WS.FeatureLoaded`, `merasmus.lua:53-54,270-271`);
  `combat` (`TeamOf`, `Explode`, through `base_nextsoldier_combat`).
- **games.\*:** `npc.nextbot` (`Npc`, `Action`, constants, timers: every variant), `npc.actor`
  (port and `DMG_*`: hatman, eyeball, zombie, Merasmus), `npc.targeting` (eyeball, zombie),
  `gameplay.players` (`COND`, `STUN`: ghost, hatman, eyeball, Merasmus), `gameplay.teams` (`RED`,
  `BLUE`, `HALLOWEEN`), `gameplay.combat` (`Combat.Explosion`, Merasmus).
- **foundation:** `cache.lru`, `list.window` (halloween_boss); `list.select` (hatman, Merasmus);
  `world.grid`, `math.choice`, `math.scalar` (Merasmus); `generator.state_chart` through
  `npc.nextbot`.
- **Addons:** NextSoldier (`base_nextsoldier`, the entities' root base; `nextsoldier.locomotion`'s
  `path_ground`, `path_scatter` and `path_walker`); NextBot2 (`npcs:Bind` builds the engine
  behaviour with `nextbot2.behavior.action.EngineBehaviorFor (ent, ent, nextbot2.engine)`,
  `npc/sv.lua:95`; the blockers and routes behind `EnginePathCost`).
- **Wetsands helpers:** `WS.Events`, `WS.BroadcastSoundscape`, `WS.EndStun`, `WS.RemoveCondition`,
  `WS.AddCondition`, `WS.InCondition`, `WS.StunPlayer`, `WS.TeamMembers`, `WS.State`,
  `WS.FeatureLoaded`, `WS.TEAM_*`.
- **The AI war, through ports only:** the hatman, the eyeball and the skeletons hit "the AI war's
  soldiers" through `me:CollectMembers (team)` (`headless_hatman.lua:280`, `eyeball_boss.lua:218`,
  `zombie.lua:183,223,273`), which `base_nextsoldier_combat.lua:73` answers with `WS.TeamMembers`.
- **Sandcastle managers:** none.

## Client side
haunting has none of its own. The bosses' client side is the **npc** feature's (another agent's
record): `includes/npc_manager/cl.lua` (168: the boss health bar from `ws_boss_health`, each boss event's
cue, Merasmus's bomb heads and body effects, `View:UpdateMerasmus` called each Think by
`E/merasmus.lua:24-31`), `npc/sh.lua` (62: particle files, the event definitions) and
`npc/boss_events.lua` (211). Any NPC entity loads the npc feature, so clients get it on any map
with one. About 440 lines that move with the bosses but are counted in `npc.md`.

## Tests
All load a variant by `T.require ("includes.haunting.<x>")` and drive its Behavior against fakes
(`tests/fake_actor.lua`, `tests/fake_combatant.lua`); group `features` (`tests/suites.lua:108-117`):
- `merasmus_test.lua` (1,527 lines, 45 tests), `eyeball_boss_test.lua` (1,090, 44),
  `zombie_test.lua` (914, 27), `headless_hatman_test.lua` (827, 25; a real holiday model and its
  Halloween mode behind the tag port), `halloween_boss_test.lua` (357, 17), `ghost_test.lua` (232,
  9), `features_haunting_hover_test.lua` (94, 7). 5,041 lines, 174 tests.
- By name elsewhere: `boss_timer_test.lua`, `spells_cast_test.lua` (zombie, halloween_boss,
  eyeball), `cfg_defaults_test.lua:62-66` (each boss's `CONVARS`, `MAX_ACTIVE_DEFAULT`; a test
  that already fails on indev, `docs/indev-review.md:731`), `games_npc_nextbot_test.lua:767,829`,
  `features_nbdebug_model_test.lua:26,576` (a variant name as a string),
  `aiwar_director_test.lua:67` (the folder in a scan list).
- No test loads `includes/haunting/sv.lua`.

## Sandcastle counterpart
- None for the bosses or the haunting. Sandcastle reads no foundation, NextBot2 or NextSoldier
  global anywhere (checked by grep of `gamemodes/sandcastle/`), has no TF2 conditions, no
  Halloween team (its teams are `TEAM_RED, TEAM_BLUE = 2, 3`, `S/shared.lua:48`; Wetsands' 5 is
  `G/includes/gameplay/teams.lua:18`) and no sound-broadcast helper (`WS.BroadcastSoundscape` has
  none).
- What it has: `tf_hud.BossMeter` and the bar's layout (`S/includes/modules/tf_hud.lua:345-385`),
  whose frame `S/hud/cl_tf_hud.lua:93-105` draws; nothing reads a boss's health to draw the bar in
  Sandcastle. `SE/tf_halloween_minigame.lua` stubs `EnableSpawnBoss`/`DisableSpawnBoss`.
  `point_stub`'s subclasses are the minigame and medieval stubs only, no boss entity (the main-era
  draft said it stubbed Merasmus's entities: only its comment names him).
- The standing precedent for NPC behaviour in its own entity is NextBot2's `nextbot_cscanner`
  (`addons/nextsoldier/lua/entities/nextbot_cscanner/behavior.lua`): actions registered through
  `nextbot2.behavior.action`, no `npc.*`.

## Proposed destination
The operator sends the Halloween family upstream. By the global-table test nothing here is a
service or a utility: each variant is one NPC's rules, the template is one family's base, the
controller is one gamerules duty. So no globals; each piece goes to the entity that owns it, and
the one gamerules duty to the Halloween game class (`holiday.md`).

1. **Each boss's rules → its folder entity's own `behavior.lua`** (Sandcastle entities, gated by
   blocker 1). `merasmus/`, `eyeball_boss/`, `headless_hatman/`, `tf_zombie/`, `ghost/`, as
   `nextbot_cscanner/` holds its actions. Each file returns its table (no `module (...)`); the
   entity includes it by path. Reason: each variant's readers are its entity and that entity's
   helpers, and it changes with its entity.
   - `eyeball_boss`'s vortex (`Vortex`, `VORTEX_METHODS`, `VORTEX_*`, `eyeball_boss.lua:759-900`,
     about 140 lines) → `teleport_vortex`'s own code, its only other reader.
   - `zombie`'s spawner half (`SpawnerTeam`, `SpawnerConfig`, `zombie.lua:133`, `:554`) →
     `tf_zombie_spawner`; its skull half (`SkullThrow`, `HatchConfig`, `GOOP_*`, `GoopParticle` (`:139`),
     `SKULL_SOUND`, `:602-630`) → `tf_projectile_spellspawnzombie` (spells' `skeleton_horde` reads
     the projectile's class and `SKELETON_NORMAL`).
   - Merasmus's prop rules (`PROP_*`, `PropDamage`, `BLOOD_PARTICLE`) → `tf_merasmus_trick_or_treat_prop`.
   - `ghost`'s `Haunt` and `HauntingAllowed` (`ghost.lua:147-189`, about 40) → the Halloween game
     class (piece 4).
   - Rewrite, not move: a variant's `module (...)` names, which `WS.require` resolves from
     `ENT.Variant`, go; each `T.require ("includes.haunting.x")` in the 9 test files becomes
     `T.LoadEntity` (`tests/harness.lua:243`).
   - **Not one library.** All seven modules together have 203 top-level locals, past LuaJIT's
     200 per function, and four NPCs that share nothing but the template.
2. **The boss template (`halloween_boss`, 185) → `halloween_base_boss/`'s own code**
   (`behavior.lua`): `BossBehavior`, `RememberAttacker`, `UpdateDamagePerSecond`, `IsSpell`,
   `METHODS`. Its spawning helpers (`SpawnAt`, `CLASSES`, `KIND`, `SPAWN_HEIGHT`, about 25) are
   read by the boss timer and spells' `spawn_boss`: keep them as the base entity's class fields,
   read with `scripted_ents.Get ("halloween_base_boss")`. Contestable: a Sandcastle plain library
   `halloween_boss` instead; it buys nothing while its readers are two and both can read the
   entity class.
3. **`hover` (80, CEyeballBossLocomotion) → the binding's own locomotion**, the file of
   `base_nextsoldier_npc` that already flies a `HOVER` variant (`HoverMotion`, `:55-100`), named by the variant's
   `HOVER` config, not by module (`base_nextsoldier_npc.lua:88` and `merasmus.lua:179` stop naming
   `includes.haunting.hover`). Readers: the base (MONOCULUS) and `merasmus`. Contestable:
   `nextbot2.locomotion` beside `flight` (a NextBot2 module, generic); cost: it is a TF2 boss's
   altitude keeper with two readers, not NextBot2 tech.
4. **The controller (`BeginHaunting`, 57) → the Halloween game class `game_halloween`**
   (`holiday.md`, piece 2), with `Haunt` and `HauntingAllowed`. The wheel reaches it as TF2's does
   `TFGameRules()->BeginHaunting`: `GAMEMODE:BeginHaunting (count, min, max)`, a GM method
   forwarding to the game class when Halloween is played (no new global). It spawns `ghost` by
   class name, so it costs nothing where the entity is absent.
5. **The bases `base_nextsoldier_npc` and `base_nextsoldier_combat` move with the family**: they
   bind nothing else. Their port (combatant) stays the entities' own. They are the npc record's to
   place (its piece 1, a Sandcastle `halloween_npcs` library for the registry); this record only
   notes that nothing outside the family stands on them.
6. **Where the entities live (contestable, the operator's call):**
   - (a) **Sandcastle's `entities/`**, the operator's direction. Sandcastle then requires the
     NextSoldier and foundation addons to be installed for these classes; the stand-alone test
     (`tests/ws_sandcastle_stands_alone_test.lua:11-18`) forbids `WS`, `gameplay`, `npc`, `system`
     and `games.*` names, not foundation or NextBot2 globals, so it would pass; the CLAUDE.md line
     "No foundation" is a description that would be rewritten. Recommended, if the variants drop
     `npc.nextbot` for `nextbot2.behavior.action` (the scanner's way; inferred feasible: the
     variants use `Action`, the result constants and the timers, which NextBot2 and
     `generator.state_chart` already hand out).
   - (b) **NextSoldier's addon `lua/entities/`**, beside `nextbot_cscanner`. Sandcastle names
     the classes only (the boss timer and the wheel spawn by class name) and stays free of
     foundation; cost: TF2 Halloween nouns in the soldier's addon.
   - (c) **Stay Wetsands' entities.** Cost: Sandcastle's Halloween maps get the holiday, wheel,
     hazards, fortune teller and boss timer but no boss; the timer spawns `merasmus` by name and
     finds nothing.

## Blockers and risks
1. **TF2 conditions and stuns.** Every boss reads `gameplay.players.COND`/`STUN` and acts through
   `WS.AddCondition`, `InCondition`, `RemoveCondition`, `StunPlayer`, `EndStun` (`HALLOWEEN_GHOST_MODE`,
   `HALLOWEEN_BOMB_HEAD`, `PURGATORY`, `INVULNERABLE*`, `URINE`, `BURNING`, `SPEED_BOOST`...).
   Sandcastle has none: a conditions service must go up first, or the bosses reach it through a
   port (their combatant port already wraps every call, so the port is in place; the values are
   not). Shared with spells, wheel and graveyard.
2. **`npc.nextbot` cannot follow them.** Its readers on indev include the soldier's folder
   (`E/../soldier/{carnage,objective,retreat,situation,sniper,travel}.lua`), `player_beachbot`,
   `npc_nextsoldier`'s intention and `wartactics/monitors.lua:37` (the main-era draft listed aiwar
   and `nextbot2/debug/model.lua`; the second no longer reads it). Either the bosses move to
   NextBot2's actions (piece 6a) or Sandcastle reads a Wetsands model, which the stand-alone test
   forbids. `npc.targeting` (also `tf_projectile_jar`) and `npc.actor`'s `DMG_*` (also
   `gameplay.combat`, `players.attributes`, `hazards.croc`) are small and copyable; `DMG_*` are
   GMod's own globals.
3. **The npc feature's registry and routes.** `Bind`, `Shared`, `BossConvars`, `SetBossHealth`,
   `Spawn`, `All`, `SpawnRoomTeam`, `EnginePathCost` and the client view are the npc record's;
   the bosses cannot land before it.
4. **Other agents' features in the bosses' loops:** `tag` (the hatman's IT), `spells` (reads
   `zombie`, `eyeball_boss`, `halloween_boss`), `combat` (`TeamOf`, `Explode`), `capture` (the
   hatman's home points: rides the SDK ports plan's slice 6).
5. **Boss events on `WS.Events`** (`game_` kind) must become `game_events` names upstream.
6. **The AI war's soldiers as targets** come through `CollectMembers` → `WS.TeamMembers`; upstream
   that answer is a port the war fills, or bosses ignore soldiers on Sandcastle.
7. **Rename-only temptation:** moving `includes/haunting/*.lua` to `includes/halloween/*.lua` with
   `module (...)` kept would look done and keep the by-name variant lookup that is the thing to
   retire.
