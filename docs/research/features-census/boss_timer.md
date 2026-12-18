# boss_timer

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). `G/` is `gamemodes/wetsands/gamemode/`,
`E/` is `gamemodes/wetsands/entities/entities/`, `S/` and `SE/` are Sandcastle's `gamemode/` and
`entities/entities/`. Unchanged between `main` and `indev`. No main-era record existed.

**What it is:** TF2's Halloween boss timer as CTFGameRules runs it (`m_halloweenBossTimer`,
`StartHalloweenBossTimer`, `SpawnHalloweenBoss`): while a Halloween boss is about the countdown
keeps starting over; once it runs out (or `tf_halloween_force_boss_spawn` asks) the boss spawns on
the point BLU must take next, or a `spawn_boss`, or a large nav area outside the spawn rooms, and
the next countdown begins (`G/features/boss_timer/model.lua:1-34`). The map's boss scenario is
read from what it places: the relay the boss triggers as he arrives (`boss_enter_relay`) and no
boss of the map's own (`model.lua:44-60`). Only Merasmus has a scenario.

**Size:** 329 lines in 2 files: sv 168 (`sv.lua`), pure module 161 (`model.lua`). No cl, sh or
`resources.lua`. Top-level locals 15 and 11.

## State it holds
- Controller (`sv.lua:23-27`): `npcs` (the npc controller) and `runs`, variant name →
  `{ timer, world }`, one per boss whose scenario the map runs.
- Each timer (`model.lua:65-73`): `boss` (the variant module), `timestamp` (when the countdown
  ends, `-1` unstarted), `forcing`, `mapSpawns` (the map's own logic spawned the boss: no timer
  for him on this map). The level a spawned boss starts at is not here: it is the npc
  controller's `Shared (variant).level`.

## Wiring
- Hooks: `Think` `ws_boss_timer` (`sv.lua:143`), each tick each run's `Update`; `RoundSpawn`
  `ws_boss_timer` (`:146-148`), every countdown forgotten (SetupOnRoundStart). `RoundSpawn` is
  Wetsands' round hook.
- Console commands (cheats): `tf_halloween_force_boss_spawn` (`:156`),
  `cc_spawn_merasmus_at_level <level>` (`:158-166`, sets the npc controller's shared level).
- Convars: the boss's own, by `npcs:BossConvars (variant.CONVARS)`, with
  `tf_halloween_bot_min_player_count`.
- No net, no events, no timers.
- Loaded only by the holiday controller's `InitPostEntity` scan (`holiday/sv.lua:82`).

## Inbound: who uses it
- `G/features/holiday/sv.lua:68-82`: the model's `SCENARIOS`, `Runs`, and the controller's
  `Run (variant)`. Through the controller (service shape) and into the model (the list).
- `E/merasmus.lua:53-54`: `MapSpawned (self.Variant)` when the map's logic spawned him (not
  `timerSpawned`), and `:270-271` `Start (self.Variant, seconds, variation)` (Merasmus's own
  `StartHalloweenBossTimer` as he leaves); both behind `WS.FeatureLoaded ("boss_timer")`, so a map
  that runs no timer loads nothing.
- Tests: `boss_timer_test.lua` (353 lines, 20 tests, group `features`), which `T.require`s the
  model, `features.haunting.merasmus` and `features.haunting.halloween_boss`;
  `games_system_features_test.lua:391` (a part path as a fixture string).

## Outbound: what it uses
- **haunting:** `features.haunting.halloween_boss` (`SpawnAt`, `KIND`), the scenario's variant
  `features.haunting.merasmus` (`BOSS_TYPE`, `SpawnInterval`, `SharedLevel`, `CONVARS`,
  `NEUTRALIZES_POINT`, `WAITS_FOR_WHEEL`), required by name from the scenario's string
  (`sv.lua:103`).
- **holiday:** `features.holiday.model.HALLOWEEN`, `WS.Feature ("holiday"):HolidayActive`
  (`sv.lua:76`).
- **npc:** `SpawnRoomTeam` (spawn areas), `All (HalloweenBoss.KIND)`, `Shared`, `BossConvars`,
  `Spawn` (`sv.lua:62,77-79,126,164`).
- **capture:** `Points`, `IsInRound`, `Owner`, `TeamMayCapture`, `ForceOwner` (`sv.lua:43-51,128`),
  only where a `team_control_point_master` exists.
- **rounds:** `TeamClock`, `TimerInput (clock, "pause")` (KOTH's clocks stop when the boss takes
  the point, `sv.lua:129-133`); `WS.InSetup`, `WS.State () == WS.STATE.PREGAME`.
- **The wheel**, as an entity found by class: `wheel_of_doom:IsBusy ()` (`sv.lua:93-96`), as the
  entity-ownership plan's rule 4 has it.
- **games.\*:** `gameplay.teams` (`BLUE`, `HALLOWEEN`; `model.lua:37`).
- GMod: `navmesh.GetAllNavAreas`, `ents.FindByClass ("spawn_boss")`, `team.GetPlayers`.

## Client side
None.

## Sandcastle counterpart
None. What the model asks of the world maps onto the SDK ports Sandcastle has: the master's
`GetControlPoints` (`SE/team_control_point_master.lua:71`) for the capture feature's points,
`team_round_timer`'s inputs for the rounds feature's team clocks, `round_manager`'s state for
`InSetup` and `WaitingForPlayers`.

## Proposed destination
1. **Model and controller → the Halloween game class `game_halloween`** (Sandcastle,
   `holiday.md` piece 2). The timer is one of CTFGameRules' Halloween duties; it reads the holiday
   and the wheel, and the haunting reads its scenario, so it changes with them. The model stays a
   pure part of the file with its world port (its tests drive it with a fake world, which does not
   change), the controller's world becomes the game's, `Think` and `RoundStart` are the game's
   hooks (`RoundStart` in place of Wetsands' `RoundSpawn`), and the two cheat commands live in the
   file's server half. About 330 lines of the class's 540.
   - Merasmus's entity reaches it through GM methods, TF2's names:
     `GAMEMODE:StartHalloweenBossTimer (class, seconds, variation)` and
     `GAMEMODE:HalloweenBossMapSpawned (class)`, keyed by the boss's class, not a module name.
   - The scenario list names the boss's class (`merasmus`) and reads his interval and level from
     his entity class (`scripted_ents.Get`), not `WS.require` of a variant name.
   - **Contestable:** Merasmus's own code. Cost: the timer must exist before any Merasmus does (it
     is what spawns him), so it cannot live on his entity.
2. **Not a global:** one reader (Merasmus) and one starter (the scan).

## Blockers and risks
- **The world it reads rides the SDK ports plan:** points (`capture`, slice 6), team clocks
  (`rounds`' timer, slice 4), setup and pregame (`WS.InSetup`, `WS.State`, slice 3). Until then
  an upstream timer reads none of Wetsands' answers, which Sandcastle may not name.
- **The bosses must be reachable from Sandcastle** (`haunting.md` blocker 1-3): it spawns
  `merasmus` by class and asks the npc registry for `All (KIND)`, `Shared`, `BossConvars`.
- **`RoundSpawn` versus `RoundStart`:** Wetsands' rounds feature runs `game_manager`'s
  `RoundStart` (`G/features/rounds/sv.lua:322`), so the hook keeps firing under Wetsands; the
  timing against `RoundSpawn` (map reset) is to check live.
- **Behaviour change:** today the timer runs on a scenario map whatever the holiday; its `Update`
  returns at once off Halloween (`model.lua:130`). As a game class it does not run at all off
  Halloween: the same outcome, nothing ticking.
- `cc_spawn_merasmus_at_level` writes the npc controller's shared table (`sv.lua:164`): it moves
  with wherever the npc record puts `Shared`.
