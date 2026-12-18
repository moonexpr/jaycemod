# holiday

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). `G/` is `gamemodes/wetsands/gamemode/`,
`E/` is `gamemodes/wetsands/entities/entities/`, `S/` and `SE/` are Sandcastle's `gamemode/` and
`entities/entities/`. No file of the feature, nor `gameplay.fortune`, changed between `main` and
`indev`; the proposal changed with the placement rule (the operator's "is it Halloween?" service).

**What it is:** CTFGameRules' holiday state as a controller: which holiday is on (the map's
`tf_logic_holiday`, the `tf_forced_holiday` convar), whether spells are in use, and the spell drop;
the Halloween mode's gift schedule and its gifts; and, once the map's entities are in, the boss
scenario scan that starts the boss timer (`G/features/holiday/sv.lua:1-4,63-87`). It also stands in
for the fortune teller's client resources, whose rules are the games model `gameplay.fortune`,
covered here.

**Size:** 506 lines in 7 files.
- sv 162 (`sv.lua`); sh 13 (`sh.lua`: `particles/halloween.pcf`, precache of
  `duck_collect_green`); cl none; `resources.lua` 9 (soundscape `Halloween.WheelofFateQuiet`, the
  fortune teller's).
- Pure modules 322: `model` 150, `gift` 64, `halloween` 55, `on_holiday` 53.
- Related outside it: `G/includes/gameplay/fortune.lua` 230; entities `halloween_fortune_teller/`
  115, `tf_spell_pickup` 88, `tf_logic_holiday` 72, `tf_halloween_gift_pickup` 61,
  `tf_logic_on_holiday` 47, `tf_halloween_gift_spawn_location` 21.

## State it holds
Controller, per map (`sv.lua:23-36`):
- `holiday`: a `features.holiday.model` instance: `mapHoliday`, `forced`, `spellsForced`,
  `modes`, `usingSpells`, `spellPickupPlaced`.
- `mode` (the active mode module, `features.holiday.halloween` or nil), `gifts` (its schedule,
  with `nextAt`), `giftLocations`, `allowHaunting` (from `tf_logic_holiday`), `bossScenario`
  (true once a boss scenario runs).

The convars are read once, as the feature loads (`sv.lua:28-29`): changing `tf_forced_holiday`
mid-map does nothing until the next map. Nothing is per round or per player; each gift's state is
on its `tf_halloween_gift_pickup`. `gameplay.fortune`'s state (its timers) is per teller entity.

## Wiring
- Convars (server, `FCVAR_NOTIFY`, not replicated): `tf_forced_holiday`, `tf_spells_enabled`
  (`sv.lua:19-21`).
- Timer `ws_holiday_gifts`, every 1 s (`sv.lua:152-154`); `timer.Simple (0)` loads the spells
  feature when `tf_spells_enabled` (`sv.lua:158-160`).
- Hook `InitPostEntity` `ws_holiday_boss_scenarios` (`sv.lua:87`): scans `ents.GetAll ()` and
  runs `WS.Feature ("boss_timer"):Run (variant)` for each scenario the map places (`:67-85`).
  Added when the feature loads, so it runs only where something asked for the holiday before
  `InitPostEntity` (on lakeside `tf_logic_holiday` does; inferred: a map whose first ask comes
  later never scans).
- Loads `WS.Feature ("spells")` when spells turn on (`:98-100`).
- No net messages, no game events.

## Inbound: who uses it
Entities (all through the controller's methods, a service in shape):
- `E/tf_logic_holiday.lua:42-52`: `BindHoliday (ent, { holidayType, tauntInHell, allowHaunting })`,
  `SetUsingSpells (on)` (input `HalloweenSetUsingSpells`).
- `E/tf_logic_on_holiday.lua:31,36`: `OnHolidayOutputs ()`.
- `E/tf_spell_pickup.lua:67`: `SpellPickupPlaced ()` (a placed pickup turns spells on).
- `E/tf_halloween_gift_spawn_location.lua:13-18`: `HolidayActive (Gift.HOLIDAY)`,
  `AddGiftLocation (pos)`; reaches into `features.holiday.gift` for `HOLIDAY`.
- `E/tf_halloween_gift_pickup.lua:24`: `WS.require ("features.holiday.gift")` (its model; the
  controller creates it with `Configure { player, lifetime }`, `sv.lua:133-143`).
- `E/base_nextsoldier_combat.lua:44,99-100`: `DropSpellPickup (v, tier)` (the skeletons' drop,
  `zombie.lua:415`) and `HolidayActive (h)` for the combatant port. No variant calls
  `me:HolidayActive` on indev (grep of `features/`, `includes/`): the port method has no reader
  but the fake. The main-era draft's "the hatman's Halloween check" goes through tag, below.
- `E/halloween_fortune_teller/init.lua:46`: `WS.Feature ("holiday")`, only so the server tells
  clients to preload `Halloween.WheelofFateQuiet`. Its rules are `gameplay.fortune`, read by
  `WS.require ("games.gameplay.fortune")` (`:8,42,65`), a published module required by name
  through a constant.

Features:
- `haunting/sv.lua:13,42`: `HauntingAllowed ()`.
- `boss_timer/sv.lua:13,76`: `HolidayActive (Holiday.HALLOWEEN)`, and the model's constants.
- `spells/sv.lua:17,353`: `UsingSpells ()` each tick (another agent's).
- `tag/sv.lua:8,15-16`: `HolidayActive`, `Mode`; `tag/model.lua:16,52`: `features.holiday.model`'s
  `HALLOWEEN` and the mode's `ANNOUNCES_IT` (another agent's).
- Tooling: `.workbench/experiments/ingame/ingame/checks/gifts.lua:7,13`,
  `halloween_entities.lua:16,19`.

## Outbound: what it uses
- **Other features:** `haunting` (`ghost.HauntingAllowed`, required on demand, `sv.lua:57`),
  `boss_timer` (its model's `SCENARIOS` and `Runs`, its controller's `Run`), `spells` (loads it).
- **Entities it makes:** `tf_spell_pickup` (`Configure { tier, dropped, velocity }`),
  `tf_halloween_gift_pickup`.
- **games.\*, foundation, addons, Sandcastle managers:** none. The pure modules require only each
  other. `gameplay.fortune` reads `gameplay.teams`.

## Client side
- `sh.lua` adds `particles/halloween.pcf` and precaches `duck_collect_green` (the gift's take).
- `resources.lua` has clients preload `Halloween.WheelofFateQuiet` for the fortune teller.
- No view. Clients get these on a map where something asked for the holiday; today that is any map
  with a Halloween NPC, because `base_nextsoldier_combat:Initialize` asks.

## Tests
Group `features` (`tests/suites.lua:108-117`).
- `features_holiday_model_test.lua` (220 lines, 17 tests): model and the Halloween mode: `Active`,
  `Mode`, `UsingSpells`, `SpellDrop`, the gift schedule.
- `holiday_on_holiday_test.lua` (55, 5): `on_holiday.Outputs`.
- `features_hazards_model_test.lua:446-513`: the gift model and gift locations, in the hazards'
  file.
- `fortune_test.lua` (235, 12): `gameplay.fortune` by its global.
- `tag_test.lua:4-22`, `headless_hatman_test.lua:8-9`: a real holiday model behind a port.
- `games_system_features_test.lua:136,230-231`: "holiday" as a loader fixture name.
- No test loads `sv.lua`.

## Sandcastle counterpart
None: no holiday, spells, gifts or fortune teller. `SE/tf_halloween_minigame.lua` and
`SE/tf_logic_minigames.lua` stub the minigames (on `point_stub`). Sandcastle's `tf_gamerules` is
`sc_gamerules` under TF2's name (`SE/tf_gamerules.lua`); in TF2 CTFGameRules owns all of this.
Sandcastle's own vocabulary has two fits: a service in `includes/modules/` (as `round_manager`),
and a game class with `PRIORITY` below 0 that never decides a round but gets `Think`,
`RoundStart` and the rest (`S/gamerules/game_teamplay.lua:6`, `game_manager.RunActive ("Think")`
at `S/shared.lua:125`).

## Proposed destination
1. **Service global `holiday`, Sandcastle** (`S/includes/modules/holiday.lua`, `module ("holiday")`,
   both realms). It serves the map's holiday, which many entities and systems ask about: TF2's
   `TF_IsHolidayActive`, the operator's own example of a service.
   - Verbs: `IsActive (h)`, `SetMapHoliday (h, allowHaunting)` (`tf_logic_holiday`),
     `AllowsHaunting ()`, `UsingSpells ()`, `SetUsingSpells (on)` (`HalloweenSetUsingSpells`),
     `SpellPickupPlaced ()`, `DropSpellPickup (pos, tier)`; EHoliday constants (`NONE`,
     `HALLOWEEN`, ...).
   - Contents: `model.lua` (150) less the modes registry, the two convars (read at each ask,
     `tf_forced_holiday` made `FCVAR_REPLICATED`), the map holiday on a Global2 so clients answer
     `IsActive` too, and the drop (about 15 lines of `sv.lua:113-126`). About 170 lines.
   - Callers: `tf_logic_holiday`, `tf_logic_on_holiday`, `tf_spell_pickup`,
     `base_nextsoldier_combat`, the Halloween game class, spells, tag: 7 files, entities and
     systems both.
   - "Spells turned on" loads nothing any more: spells already reads `UsingSpells ()` each tick
     (`spells/sv.lua:353`); if spells stays lazy, a hook (`HolidaySpellsChanged`) tells it.
   - The modes registry goes: one mode exists, and its only outside reader (tag's
     `ANNOUNCES_IT`) becomes `holiday.IsActive (holiday.HALLOWEEN)`.
   - **Contestable:** the spells switch and `DropSpellPickup` could be the spells library's
     (another agent's). Cost: `tf_logic_holiday`'s input then reaches into spells, and every NPC's
     drop names spells; TF2 keeps both on CTFGameRules. **Contestable:** GM methods
     (`GAMEMODE:IsHolidayActive`, the main-era draft's choice); cost: no new name, but entities
     and clients must wait for `GAMEMODE`, and the operator's test names a holiday service.
2. **Game class `game_halloween`, Sandcastle** (`S/gamerules/game_halloween.lua`,
   `PRIORITY = -1`: never decides a round). `Applies` is `holiday.IsActive (holiday.HALLOWEEN)`.
   It is CTFGameRules' Halloween duties, merged: the gift schedule (`halloween.lua` 55) and its
   spawning and locations (`sv.lua:128-154`, about 30), the boss scenario scan (`sv.lua:63-87`),
   the boss timer (`boss_timer.md`, about 330) and the haunting (`haunting.md` piece 4, about
   100). About 540 lines; top-level locals about 45 after merging, far from LuaJIT's 200.
   - Its hooks: `Think` (the gifts each second, the boss timers each tick, the scan on its first
     think, since `PatchMap` does not run under Wetsands: no `sc_gamerules` is made there,
     `docs/wetsands-sdk-ports-plan.md:44-58`), `RoundStart` (the boss timers forget,
     SetupOnRoundStart).
   - Entities reach it as TF2's reach `TFGameRules()`: GM methods in Sandcastle's root
     (`GAMEMODE:AddGiftLocation`, `:BeginHaunting`, `:StartHalloweenBossTimer`,
     `:HalloweenBossMapSpawned`) forwarding to the class while it is played. Four forwarders, no
     global; the gift spawn location then needs no holiday call of its own.
   - Client half: where the feature loader told clients to load resources, the game's client side
     (`game_manager.UpdatePanels` asks each active game on clients, `S/shared.lua:127`) loads the
     Halloween particle files and soundscapes once, which needs `IsActive` on clients (piece 1).
   - **Contestable:** root glue `sv_halloween.lua` (the main-era draft). Cost: its timer, Think and
     scan run on every map; a game class runs only where Halloween applies.
3. **`gift.lua` (64) → `tf_halloween_gift_pickup`'s own code**, its only rule reader; the take
   particle's precache and `halloween.pcf` go to the entity file (both realms: it is
   `AddCSLuaFile`d and sent to its target, `:6,40`).
4. **`on_holiday.lua` (53) → `tf_logic_on_holiday`'s own code**, over `holiday.IsActive`.
5. **`gameplay.fortune` (230) → `halloween_fortune_teller/`'s own code** (`fortune.lua` beside
   `init.lua`), its only reader besides its test. `resources.lua`'s soundscape → the teller's
   `cl_init` (a model entity, so clients run it). A `games.*` global goes.
6. **`sh.lua`, `resources.lua`, `sv.lua` → delete**, absorbed above.

## Blockers and risks
- **Client resources without the loader.** Three of the family's resource sets reach clients only
  by the loader's word (`system_feature_load`): this one, the wheel's and the hazards'. Point and
  brush entities (`tf_halloween_gift_spawn_location`, `func_croc`, `halloween_zapper`,
  `trigger_ignite`) never reach a client, so their own `cl_init` cannot stand in. Piece 2's client
  half is the proposed replacement; it holds only where Halloween is on (inferred risk: a hazard on
  a map with no Halloween holiday would draw no particles).
- **The scan and the timer move from "where asked" to "where Halloween applies".** Today a map with
  no holiday entity but an NPC loads the controller; after, a map whose holiday is off runs none of
  it. That matches TF2 (the timer and gifts check Halloween first), but it is a behaviour change.
- **A bonus round pauses it:** while a bonus round runs, `game_manager.Active`
  returns that round's game alone (`S/includes/modules/game_manager.lua:61-65`), so `game_halloween` would
  not think: no gifts, no boss timer, through it.
- **Coupling to other agents' features:** `spells` (reads `UsingSpells`, is loaded from here),
  `tag` (reads the model and the controller), the npc record (`base_nextsoldier_combat` asks for
  the holiday to drop spells).
- **Tests to rewrite:** two holiday tests, the gift half of the hazards test, `tag_test`,
  `headless_hatman_test`, `fortune_test`, and the loader fixtures.
- **Rename-only temptation:** `features/holiday/` to `includes/holiday/` with `module (...)` kept
  would leave four modules where one service, one game class and three entity files suffice.
- `docs/entity-ownership-plan.md:128` says the holiday manager "stays": a description of that plan,
  which this census revises.
