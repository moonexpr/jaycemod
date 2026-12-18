# wheel

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). `G/` is `gamemodes/wetsands/gamemode/`,
`E/` is `gamemodes/wetsands/entities/entities/`, `S/` and `SE/` are Sandcastle's. Unchanged between
`main` and `indev`. No main-era record existed.

**What it is:** the Wheel of Fate's HUD icon and loading shim. Since the entity-ownership plan's
§3.2 (`docs/entity-ownership-plan.md:219-229`) the wheel itself is `wheel_of_doom`'s: the entity
holds its `gameplay.wheel` model, is its world, thinks it, reapplies effects on spawn and networks
the effect (`E/wheel_of_doom/init.lua:1-5,205-299`). What is left of the feature is what loads
with the first wheel: `halloween.pcf`, the spin music to preload, and the client's icon of the
effect running (TF2's PlayerStatus_WheelOfDoom).

**Size:** 56 lines in 4 files: cl 40, sh 3, sv 4 (returns `{}`), resources 9. The model it is
named for, `gameplay.wheel` (`G/includes/gameplay/wheel.lua`), is 644 lines, 33 top-level locals;
the entity 307 (init 299, shared 6, cl_init 2); `merasmus_dancer` 60.

## State it holds
- Client: the icon `Material`s by name (`cl.lua:15-24`).
- Server: none. The wheel's state is its entity's (`self.wheel`, `self.world`); the gravity
  multiplier a file local of `wheel_of_doom/init.lua:25`; the HUD effect on Global2
  (`ws_wheel_effect`, `_start`, `_duration`).

## Wiring
- Loaded by `E/wheel_of_doom/init.lua:211` (`WS.Feature ("wheel")`), on the server and, through
  `system_feature_load`, its clients.
- `cl.lua:36`: `WS.HUD:Add ("game.notices.wheel", WS.HUD_ORDER.NOTICES, ...)`.
- `sh.lua:3`: `game.AddParticles ("particles/halloween.pcf")`.
- `resources.lua`: the soundscape `Halloween.WheelofFate`.
- No hooks, net, timers or convars of its own. (The entity has the `PlayerSpawn` hook
  `wheel_of_doom`, `init.lua:243`.)

## Inbound: who uses it
- The feature: only `wheel_of_doom`'s `Initialize`, to be loaded. Nothing calls into it.
- `gameplay.wheel` (the model): `wheel_of_doom/init.lua:80,209` (by its global), the feature's
  `cl.lua:4` (`HudIcon`, `HudVisible`, by `WS.require ("games.gameplay.wheel")`), and
  `merasmus_dancer` (below). The boss timer reads the wheel through the entity
  (`G/features/boss_timer/sv.lua:93-96`, `wheel:IsBusy ()`), as the ownership plan's rule 4 asks.
- Tests: `wheel_test.lua` (608 lines, 21 tests, group `features`): the model with a fake world,
  and the entity's files loading; `games_system_features_test.lua` uses the feature as a fixture.

## Outbound: what it uses
- The feature: `WS.HUD`, `WS.HUD_ORDER`, `WS.require`, Global2.
- The model: `gameplay.players` (`COND.INVULNERABLE`, `CRITBOOSTED_PUMPKIN`, `BURNING`,
  `HALLOWEEN_THRILLER`, `PERMANENT`), `games.gameplay.players.attributes` (`MOVE_SPEED_BONUS`,
  `JUMP_HEIGHT_BONUS`, `CANCEL_FALL_DAMAGE`, `VOICE_PITCH_SCALE`, `HEAD_SCALE`), `gameplay.teams`,
  foundation's `core.class` (`wheel.lua:42-46`).
- The entity's world: `WS.AddCondition`, `WS.RemoveCondition`, the attributes feature's `Give` and
  `Take` (`init.lua:98-101,220`), `WS.BroadcastSoundscape`, `WS.TEAM_UNASSIGNED`
  (`:134,142`), `tf_projectile_jar` (the Jarate effect), `merasmus_dancer`, and the haunting
  through `WS.Feature ("haunting"):BeginHaunting` (`:198-199`, the Ghosts effect).

## Client side
`cl.lua` is the whole of it: the icon at 2 % / 72 % of the screen, by skin, blinking in its last
`HUD_WARN_TIME` seconds. The entity's `cl_init.lua` only includes `shared.lua`; the wheel's screen
is drawn by the engine (its model's skin).

## Sandcastle counterpart
None: no `wheel_of_doom`, no Halloween HUD notice. Sandcastle has `tf_hud`
(`S/includes/modules/tf_hud.lua`) and Sandbox's `HUDPaint`, not `WS.HUD`.

## Proposed destination
1. **`gameplay.wheel` → `wheel_of_doom`'s own code**, a file of the folder entity
   (`wheel_of_doom/wheel.lua`, included by `shared.lua` so the client half can read `HudIcon` and
   `HudVisible`), returning its table. One reader (the entity) plus its dancer and its icon: an
   internal model. Its world port and fake-world tests stay as they are; the test loads the
   file by path.
   - **Contestable:** a Sandcastle plain library `includes/wheel.lua` taken by
     `GAMEMODE:Include`. Cost: a library for one entity.
2. **`DANCER_*` constants → `merasmus_dancer`'s own code.** Six constants read by the dancer
   alone. This also mends the dancer's broken require (below).
3. **`cl.lua`'s icon → `wheel_of_doom/cl_init.lua`**, drawn from a `HUDPaint` hook the entity
   file adds once (the effect is map-wide, on Global2, so a hook, not the entity's `Draw`).
   **Contestable:** Sandcastle's HUD glue, beside `tf_hud`'s boss meter. Cost: a HUD file naming a
   Halloween entity.
4. **`sh.lua`'s particles → `wheel_of_doom/shared.lua`** (and `merasmus_dancer`'s, whose puff it
   is), or `game_halloween`'s client half (`holiday.md` piece 2).
5. **`resources.lua`'s soundscape → the entity's own precache** (`init.lua`'s `Initialize`
   already precaches its particle), or `game_halloween`'s client half.
6. **`sv.lua`:** deleted. (The ownership plan kept `cl.lua` and `resources.lua` as the
   feature, `entity-ownership-plan.md:229`; with the feature model retired, pieces 3 and 5 are
   where they go.)
7. **`BeginHaunting` in the world** → `GAMEMODE:BeginHaunting`, the forwarder `holiday.md`
   proposes for `game_halloween`.
8. **Not a global:** one owner, no service to give.

Where the folder lives follows what it needs: Sandcastle's `entities/` once conditions and player
attributes are Sandcastle's (or reached through a port), Wetsands' until then.

## Blockers and risks
- **`merasmus_dancer` cannot load its model.** `E/merasmus_dancer.lua:15` names
  `"features.wheel.model"`, which has not existed since the model moved to `gameplay.wheel`
  (commit `78a02d0`); `WS.require` of it fails in the dancer's `Initialize` (`:19`), so the Dance
  effect's dancer errors as it spawns. `wheel_test.lua:598-606` only loads the entity files'
  top levels, so no test sees it. On `main` and `indev` alike. (Inferred from the code; not run
  on the server.)
- **`features/wheel/cl.lua:4` is the known `foundation_index_test` failure**
  (`docs/indev-review.md:731,791,831`): a published module required by name. Moving the icon
  into the entity and reading the model as a file removes it.
- **Conditions** (`WS.AddCondition`, `COND.*`) and **player attributes** (the attributes
  feature, another agent's) are Wetsands'. Both must reach Sandcastle, or reach the entity by a
  port, before the entity moves.
- **`WS.BroadcastSoundscape`** has no Sandcastle counterpart.
- **Client resources without the loader:** today the feature's `system_feature_load` gets the
  particles and the music to clients as the first wheel spawns. Entity-side, `shared.lua` runs on
  every client at load: the same reach, earlier, for every map.
- **Effects end with the entity:** an effect running when a wheel is removed is never
  deactivated (`entity-ownership-plan.md` §3.2's own note); unchanged by the move.
