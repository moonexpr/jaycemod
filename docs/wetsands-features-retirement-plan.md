# Retiring Wetsands' feature model: plan

Status: waves 0 to 2b done, and the loader is gone (below, "The loader retired"); waves 3 and 4
(the modes and the Halloween family up into Sandcastle) next. Decision 0 (what
Wetsands is) widened the end state after wave 0. The census this plan acts on is
`docs/research/features-census/` (one record per feature, `loader.md`, and the README's table),
read on `indev`.

## What is retired

`wetsands/gamemode/includes/system/features.lua` and what stands on it: `WS.Feature`,
`WS.FeatureParts`, `WS.FeatureLoaded`, `WS.FeatureLoader`, the `system_feature_load` event,
`features/<name>/`, the `features.<name>.<module>` names, and the harness's `T.FeatureTree` and
`T.FeatureParts`. With them go the `games.*` models (`gameplay.*`, `npc.*`, `system.*`) that are a
system's own model rather than a service: each folds into its owner as its readers move.
foundation is untouched.

## The operator's decisions

0. **What Wetsands is:** "the only thing that is truly wetsands is nextbot2 and the aiwar (called
   battle brawlers)", and foundation. Read here as: NextBot2 and the soldier on it (the
   `nextsoldier` addon, NextSoldier included), Battle Brawlers (the AI war: `battle_brawlers/`,
   `war_director`, the soldier entities and `entities/soldier/`, and the tactics engine
   `wartactics`), and foundation. Everything else is Sandcastle's. Sandcastle may stand on
   foundation (the operator: "I will permit foundation in sandcastle since we have a lua twin"):
   its modules with a whole Lua twin, which clients and a server without the binary run, never a
   native-only one (`graph.paths`, whose Lua twin refuses). Sandcastle then needs the foundation
   addon wherever it runs. NavGen+, vfs, Team Tint and the rest stay addons of their own, neither
   gamemode's.
1. **A destination per feature**, no blanket default, within decision 0.
2. **Upstream directly:** TF2's and CS:S's game modes, the HL2 and Black Mesa games and the
   Halloween family go into Sandcastle as they are dissolved, never first into a Wetsands home:
   Sandcastle holds every game a map plays, not TF2's alone. Sandcastle's existing games (`game_payload`, `game_ctf`, `game_mvm`,
   `game_control_points`, `game_elimination`) take what duplicates them. For CS:S that is the modes
   (defuse, hostage), the sides (`game_cstrike`, `universes/cstrike.lua`, on `game_universe`)
   and the map entities they need (`func_bomb_target`,
   `cs_defuse_logic`, `cs_gamerules`, `cs_logic_hostage`, `func_hostage_rescue`,
   `hostage_entity`); the `base_cstrike` weapons stay where they are for now.
3. **Halloween's bosses and CS:S's hostages on GMod's own NextBot** when they go up, not on
   NextBot2 or NextSoldier, which are Wetsands' (decision 0). Wetsands replaces
   Sandcastle's hostage with its AI-war soldier (`npc_civilian`), so the war's hostage scenario
   still plays.
4. **Leaves first**; rounds and capture move with `docs/wetsands-sdk-ports-plan.md`'s slices 3-6.
5. **The global table holds only widely used services and utilities.** A service is an interface many
   systems act through onto a shared resource (`nav_notes`, `war_director`, `round_manager`); a
   utility is stateless helpers. A system's model of its own rules or state is not global.
6. **Libraries are few and self-contained**, grouped by what changes and is used together; never
   many modules each doing one operation.
7. The defects the census found are left recorded, not fixed here.

## The end state, in Sandcastle's words

The subsystems and their interfaces, and what each `WS` name the war reads becomes, are
`docs/sandcastle-subsystems.md`.

| What a feature held | Where it goes |
|---|---|
| A game a map plays | `gamerules/game_<name>.lua`, `game_manager` |
| The round, its timers, its states | `round_manager`, `sc_gamerules`, the SDK entity ports |
| A map entity's rules | the entity's own code (a folder entity where it is large) |
| What many systems act through | a service global in `includes/modules/<name>.lua` |
| Stateless helpers many read | a utility global, an extension of GMod's table where one fits (`util`) |
| A system's model, shared by a few files | a library, `includes/<name>.lua`, `GAMEMODE:Include` |
| What entities mix in | a trait, `includes/trait_<name>.lua` |
| A HUD, a menu, a console command | root glue (`sh_`/`sv_`/`cl_` files), or the game's `CreatePanel` |

## The loader retired

The shim (a closed loader shrinking a feature at a time) was cut short: every remaining feature
became a Wetsands library in one step, and the loader went with it.

- `features/<name>/` is `includes/<name>/`, with a root `includes/<name>.lua` that includes its
  `sh.lua` and returns its `sv.lua` or `cl.lua` (or `{}`), and preloads its `resources.lua`.
  `WS.Feature (name)` is `GAMEMODE:Include (name)`, `WS.FeatureLoaded` is `GAMEMODE:IsIncluded`,
  `WS.FeatureParts` is `WS.IncludeParts (getfenv (1), "includes/<name>/")`, and
  `features.<name>.<module>` is `includes.<name>.<module>`. The npc feature is `npc_manager`, so
  as not to share `includes/npc/` with games' `npc` namespace.
- The AI war is the unit `battle_brawlers/` (modules `battle_brawlers.<file>`); the library
  `battle_brawlers` runs its root once a map (`LoadDirector`).
- Sandcastle's `GM:Include` runs the hook `LibraryIncluded`; Wetsands tells clients each library
  with a client half (`system_library_load`, which replaces `system_feature_load`), and a joining
  client the whole list once ready.
- `system.features` is `system.realms`: a file's realm, what clients are sent, a root's parts.
  The harness's `T.FeatureTree` is `T.LibraryTree`/`T.LibraryFolder`, and tests fake a library
  with `T.FakeGamemode (include)`.
- The dev workbench reloads a library's server files by running its server root again, adopting
  the live table (`dev.reload`), and hot swap is `sand_hotswap_library`.

What this leaves for the waves below: the libraries are still Wetsands', and each mode still moves
up into Sandcastle as its wave says.

## Waves

Each wave's work is test first (`check_lua.sh` for the groups touched), then checked on the dev
server with `dev.reload` where the change runs in game.

### Wave 0: the freeze and the free leaves (this session)

- **The freeze**: `REMAINING`, as above.
- **nodegraph**: deleted with `sh_nodegraph.lua`, its settings line, its test and its `OFF` entry.
  foundation's `nodegraph` stays (NextBot2's flyer reads `.ain` files with it).
- **system**: the `con_spew` completion into `logging.lua`, its root glue; `init.lua`'s
  `WS.Feature ("system")` goes.
- **combat**: `TeamOf` deleted: every caller reads `Entity:Team`, which the five entities that
  worked their team out in `GetTeamNumber` now answer instead (`base_nextsoldier_combat` already
  did; `tests/ws_entities_team_test.lua` holds the rest to it). The combatant and spell caster
  ports keep their `TeamOf`, answering `t:Team ()`. `InRespawnRoom` is `base_nextsoldier_combat`'s.
  `Explode` is `util.TFBlastDamage`, Sandcastle's (`includes/extensions/util_gameplay.lua`,
  `tests/games_util_gameplay_test.lua`), moved up in wave 4 with `gameplay.combat`'s `Explosion`,
  which is `util.TFExplosion` beside it (Merasmus reads it; the harness publishes it as a client
  loads it). `gameplay.combat`'s root is gone; its nine parts are required by name.

### Wave 1: what the first library and the first upstream piece need

- ~~`GAMEMODE:Include` searches the deriving gamemode's `includes/` before Sandcastle's
  (`sandcastle/gamemode/includes/libraries.lua`), so a Wetsands library can be one.~~ Done:
  `Libraries.Folders (GAMEMODE)` walks `BaseClass` from the running gamemode down, and the
  first folder whose `includes/<name>.lua` exists on the LUA path wins. `tests/sandcastle_libraries_test.lua`
  holds the order (the operator permitted that test while creation is paused).
- ~~`dev.reload` reloads a library `GAMEMODE:Include` holds, in place.~~ Done: the reload's kind
  `included` calls `GAMEMODE:ReloadLibrary (name)`, which runs the file again and refills the held
  table (new fields set, gone ones cleared, its metatable taken). Instances it built keep theirs.
- ~~What the loader did for clients, done without it~~ Done as a convention each move applies: a
  client part loads from the game's `CreatePanel`, an entity's `cl_init`, or root glue;
  `resources.lua` becomes the game class's `GAME.Resources` (`models`, `sounds`, `materials`),
  which `game_manager.PrecacheActive` preloads once per realm the first time the game is played
  (`GAME:Precache`, which a Wetsands override extends with its soundscapes through
  `WS.PrecacheSoundscape`), or an entity's own precache where no game owns it.
- Done (2026-12-18): the 14 experiments that asked for the war as `WS.Feature ("aiwar")` ask
  `battle_brawlers.LoadDirector ()` (or `FindDirector ()`, where they only read a loaded war). The
  test that would hold them to it waits for test creation to resume.

### Wave 2: what Sandcastle lacks, before anything goes up into it

- **`PatchMap` under Wetsands** waits on the round swap (slice 3 steps 2-3), not the other way
  round: Wetsands' stand-apart `game_teamplay` and `game_control_points` exist because its own
  rounds and capture bindings would fight Sandcastle's proxies. It lands with wave 3's rounds.

- ~~**TF2's conditions**, which spells, the wheel, hazards, attributes and the bosses read.~~ Done
  (2026-12-18): Sandcastle's `conditions` library (`includes/modules/conditions.lua`: the vocabulary,
  the rules and the client effects, from `games.gameplay.players` and its `condition_effects`), the
  Entity extension (`includes/extensions/entity/conditions.lua`: on Entity, not Player, since
  soldiers and bosses hold conditions too; a player inherits it) and the clock in the gameplay
  unit (`gameplay/`, door `gameplay_system`, ticked from Sandcastle's `GM:Think`). The `WS.*Condition`
  functions are gone; their 45 callers call the entity. The NW2 names are `sc_cond_<n>`,
  `sc_stun_flags`, `sc_stun_speed_reduction`, `sc_speed_boosted`. Wetsands keeps the round's bonus and
  last-stand crits and the losers' weapons (`WS.ThinkRoundConditions`, from its `GM:Think`) until
  its round goes up. The extension and the unit have no test of their own (test creation paused).
- **`PatchMap` under Wetsands** (the SDK plan's slice 5, see above): no game's runs while `ws_gamerules` replaces
  `sc_gamerules`, so no game class moved up works under Wetsands before it.
- ~~**The round's missing states**~~ Done (2026-12-18, unchecked in game; the SDK plan's slice 3 step 1): intermission, TF2's sudden death,
  switching teams, the round hooks Wetsands' features listen on. The rounds record's caller map is
  the list: 12 callers with no home after slices 3-6, 12 more in part.

### Wave 4 (begun): hazards, up

Done (2026-12-19): the hazards' models are Sandcastle's libraries (`includes/hazards.lua` and
`includes/hazards/<name>.lua`, plain files returning their table, read by `GAMEMODE:Include`;
converted from `module (...)` by `.workbench/bin/unmodule.py`), their entities
(`base_hazard_bomb`, `tf_pumpkin_bomb`, `tf_generic_bomb`, `func_croc`, `halloween_zapper`,
`trigger_ignite`) Sandcastle's, the feature gone. The pumpkin is on `TEAM_YELLOW`. The particles
are registered by `base_hazard_bomb/shared.lua` on every map (they were loaded by the first hazard
on one). `util.PlayersInside` and `util.IsAliveInGame` are Sandcastle's (`util_gameplay.lua`);
Wetsands' `WS.*` names alias them. The harness gives tests `T.GAMEMODE:Include`, on Sandcastle's
`libraries.lua`. Unchecked in game.

Attributes, done (2026-12-19): the model is Sandcastle's library `attributes`, the Player extension
(`includes/extensions/player/attributes.lua`) gives, takes and clears them and scales damage and falls,
and the gameplay unit's clock (`gameplay/attributes.lua`) applies them again every 0.1 s. The trigger
is Sandcastle's; the wheel calls the player. The NW2 name is `sc_speed_scale`. Unchecked in game.

The wheel is not a leaf: it calls haunting (`BeginHaunting`) and spawns Wetsands' `merasmus_dancer`
and `tf_projectile_jar`. It goes up with haunting, or across a seam (a hook) haunting answers.

### Wave 2b: the team-class games, up

Since renamed (2026-12-24, `docs/universes-plan.md` phase 1): a team class is a universe
(`universes/`, `game_universe`, `team_manager.RegisterUniverse`), and Wetsands' override reads its
nine from the side's roster (`sh_universes.lua`) where it read `WS.COMBAT_CLASSES`. The names below
are the wave's own.

Done (2026-12-18): the seven files and Black Mesa's two spawn entities are Sandcastle's, sent from
its `init.lua`; the sides name `player_sandcastle`; `GM:SetTeamClasses` is Sandcastle's (each team the
side's player class) and Wetsands' override puts `WS.FIRST_COMBAT_CLASS`, the Soldier, before its
nine combat classes. Sandcastle's `CreateTeams` takes its spawns from `team_manager.SpawnClasses`.

`game_team_class` with its three games, `game_hl2`, `game_cstrike` and `game_blackmesa`, and
their classes (`team_class/hl2.lua`, `cstrike.lua`, `blackmesa.lua`), 163 lines, go up whole: they
are `game_manager` and `team_manager` code already and need nothing of the round. Two ties to
Wetsands are cut on the way:

- `game_team_class` calls `WS.SetTeamClasses ()` once the map's entities exist. That becomes a
  gamemode method Sandcastle defines (each team's classes from its side's `player_class`) and
  Wetsands overrides (its combat classes after the side's).
- Every side names Wetsands' `player_combatant_soldier`. In Sandcastle a side names Sandcastle's
  player class, and Wetsands' override puts its Soldier first, as `WS.SetTeamClasses` does now.

They have no feature to retire, so they can go up as soon as wave 1's `Include` search lands, and
CS:S's modes in wave 3 then stand on them.

### Wave 3: the round, the TF2 modes and the CS:S modes (with the SDK plan's slices 3-6)

**The round goes up whole** (the operator, 2026-12-19, in place of porting each feature into
Sandcastle's round coroutine): Wetsands' TF2 round engine becomes Sandcastle's round, its model,
controller and entities moved up and untangled from `WS` as they go, so the code that runs today
keeps running; Sandcastle alone then plays TF2's flow. First moved: the model and its timer,
Sandcastle's `round_rules` and `round_rules/timer` (`GR_STATE_*` now in Sandcastle's `shared.lua`,
both realms), which Wetsands reads by the old names (`games.gameplay.rounds`, `.timer`) until its
readers move. Then `round_rules/limits`, and the control points and destruction modes and the
round HUD's wording (`round_rules/control_points`, `destruction`, `text`), each read by its old
name too. Then the controller's server half (`includes/rounds/sv.lua` and its `sv_*` parts),
Sandcastle's now, which asks the gamemode running it what it needs through the library
`round_host`: Sandcastle's answers from GMod and `team_manager`, Wetsands' own (`includes/round_host.lua`)
from its WS services, the AI war's fact watch among them. Then the client half: `rounds/cl.lua`
and `cl_limits.lua` are Sandcastle's, and the library `rounds` is Sandcastle's root
(`includes/rounds.lua`), Wetsands' root deleted so the name finds it; the view asks the round host
for its events (`Listen`, Sandcastle's on `game_events`, Wetsands' on `WS.Events`, whose definitions
of the round's two events moved to `sh_announcer.lua`), team names and colours, `Localize`,
`PlaySoundscape` and the HUD it draws on (Sandcastle's: `HUDPaint` hooks, unordered; Wetsands':
`WS.HUD`). Wetsands' `system_library_load` finds a library's client half in any gamemode's
`includes/`. Then the round's interface: Sandcastle's coroutine round is deleted (its Match and
Command in `round_manager.lua`, `logic_sc_roundrules`, `logic_sc_timer_proxy`, the old
`team_round_timer`, the gamemode's `PaintRound`, `SandcastleRoundState`), and `round_manager` is
Wetsands' delegating one, now Sandcastle's. One gamerules entity: `sc_gamerules` is Wetsands'
`ws_gamerules` (bound to the controller, its inputs forwarded) with sc_gamerules' TF2 answers (the
control points' capture rules, the carts' rules, its round outputs to the games' systems), and
`tf_gamerules` derives from it, Wetsands' copies deleted; `team_round_timer` is Wetsands' controller-
bound one. `ROUND_*` are `GR_STATE_*` by other names, read from `ws_round_state`. Sandcastle's map
setup is the controller's (`SetUpMap` at `InitPostEntity`, which Wetsands had); the games patch the
map and every entity hears RoundSpawn and RoundActivate through the round host (`PatchMap`,
`RoundInput`), which Wetsands answers with nothing (its libraries do both). Recorded gaps: a map's
`logic_sc_roundrules`-style waiting, limits and restarts are the controller's now
(`round_manager.SetWaiting` refuses); Sandcastle's auto scramble may run twice (the controller's and
`logic_sc_teamrules`'); Sandcastle's HUD elements are unordered; none of it run in a game.

rounds, capture, gamemode, world, editors; with them payload, flag, mvm, koth, arena and builder
into Sandcastle's games and ports. capture's "who holds which point" becomes a service
(`tf_objective_resource`, or a `control_points` global).

Then CS:S, after capture and flag, since a plant is a capture of `func_bomb_target`'s point and the
bomb is an `item_teamflag`: on the team-class games (wave 2b), defuse and hostage
as Sandcastle's `game_defuse` and `game_hostage` on `game_elimination`, their HUD one Sandcastle
CS:S HUD file, and Sandcastle's `hostage_entity` a GMod NextBot that follows and is rescued.
Wetsands keeps what is the war's: hostage's `groups.lua` and its `AIWarFighters` answer go to
`battle_brawlers/`, `models.lua` to `npc_civilian`, and Wetsands replaces Sandcastle's hostage
with `npc_civilian`. Both games need the round states Sandcastle's `round_manager` lacks
(freeze time, the stalemate played as the round, a timer expiry that wins for a team, elimination
overridden by an objective): slice 3. hostage's per-map nav hotfixes stay Wetsands' root glue
beside `sv_nav.lua` unless they become NavGen+'s.

### Wave 4: Halloween, up

holiday (a `holiday` service, and a game class only for what is a game), boss_timer, wheel,
hazards, spells, tag, graveyard, and the bosses rewritten on GMod's NextBot. Done first:
`gameplay.combat`'s `Explosion` and `util.TFBlastDamage` are Sandcastle's (`util.TFExplosion`,
`util.TFBlastDamage` in its `includes/extensions/util_gameplay.lua`), reading
`tf_weapon_criticals` and `mp_friendlyfire` as `logic_sc_teamrules` reads the latter (`GetConVar`
or `CreateConVar`); this also gave Sandcastle's own `base_hazard_bomb` the utility it called and
only Wetsands defined. Open: during a bonus
round `game_manager.Active` runs only that round's game, so a `game_halloween` would stop; what
must run beside every game belongs to the service and the entities.

Halloween's team is Sandcastle's yellow (`docs/sandcastle-subsystems.md`, decision 5): green (4)
and yellow (5) are in Sandcastle's `shared.lua` beside RED and BLU, no player's, and `games.gameplay.teams`' `HALLOWEEN` becomes `TEAM_YELLOW` as the Halloween family
goes up (same number, so maps and saved data keep theirs). One reader to rewrite rather than
rename: `sh_nextsoldier_host.lua:57` puts every NPC and NextBot with no team of its own on
Halloween's, which would put them all on yellow.

### Wave 5: what stays Wetsands', Battle Brawlers and NextBot2

aiwar after the BeachBot plan's step 14 (the director becomes the `battle_brawlers` unit, `wetsands/gamemode/battle_brawlers/`, its door `war_director` renamed),
as its own subsystem: its parts that are not the war's go up first, as Sandcastle libraries or
into NextSoldier (kill feed, handicap, weapon profiles, gestures; `docs/sandcastle-subsystems.md`,
`battle_brawlers`);
npc's route searches a service of the war's (`nav_routes`, name open); nbdebug by
`docs/nb2-debug-retire-ws-nb-plan.md`, the war's overlay to the war; hostage's `groups.lua` and
flag's soldier mixin to the war (wave 3).

### After the features: the rest of Wetsands, up

Retiring the feature loader moves only `features/`. By decision 0 the rest of Wetsands that is
not Battle Brawlers or NextBot2 goes up too: the `games.*` models in `includes/` (about 16,000
lines in 96 files: rounds, players, conditions, combat, projectiles, economy, capture...), most of
the 114 root glue files (about 14,000 lines: HUD, menus, loadout, economy, teams, spawns), the
`player_combatant` classes, and the entities that are not the war's. Rounds' `map_rotation` and
`round_text`, the census's Wetsands libraries, and gamemode's leftovers go up with them
(Wetsands' `includes/extensions/util_gameplay.lua` went first, in wave 4). Each is re-expressed in Sandcastle's
terms (decisions 5 and 6: no `module (...)` forward design, globals only for services and
utilities) and keeps reading foundation where it does today (63 Wetsands files outside the war
read a foundation global), so its data structures move with it rather than being rewritten.
`games.*` itself goes: its models fold into their owners, and the `Defer` index Wetsands' loader
runs for them goes with the last. Sandcastle's embedded `keyvalues` copy, kept for where
foundation had not loaded, can read foundation's alone once Sandcastle requires the addon.

### The end

The loader, `WS.Feature` and its kin, `features/`, the `system_feature_load` event,
`T.FeatureTree` and `T.FeatureParts` deleted; the `games.*` namespaces with no module left
deleted; CLAUDE.md's layout and indexes rewritten to match.

## Risks

- **Decision 0 makes the retirement the smaller half.** `features/` outside the war is about 23,700
  lines; the `games.*` models and root glue above are about 30,000 more. With foundation allowed in
  Sandcastle they move rather than being rewritten, but the tests that load them by `games.*` name
  (`T.require`) change with each one. The waves above are ordered for the loader; the rest needs
  its own plan once wave 3 shows what Sandcastle's round and games can carry.
- **Sandcastle now needs the foundation addon.** A gamemode deriving from Sandcastle (Club Random)
  needs it too, and a client runs foundation's Lua twins, so a module a Sandcastle system leans on
  in a hot path is as fast as its Lua twin there.

- **Upstream directly ties most of the retirement to the SDK plan.** Waves 3 and 4 cannot start
  before wave 2, and wave 2 is the SDK plan's unbuilt work. The shim may live long; the freeze keeps
  it from growing meanwhile.
- **A rename passing for a retirement.** A feature moved to a library with its controller's tables
  intact, still reached by name from entities, retires nothing. Each move is judged by its callers:
  do they act through a service, or still reach into a model?
- **Team semantics in combat:** settled for wave 0 by keeping them exactly: a victim's or a
  toucher's team is its own `Team ()`, never its owner's (`trait_teamplay`'s owner rule was not
  taken up), and `base_hazard_bomb` still credits by attacker.

**Progress after the round (2026-12-19).** Up into Sandcastle: KOTH's mode (`round_rules/koth`) and
view (`koth`; `tf_logic_koth` stays Wetsands' while it reads the capture library); the Wheel of
Fate's model (`wheel/model`) and library (`wheel`; `wheel_of_doom` stays Wetsands' while it reads
`haunting`); the holiday library whole (`holiday`, `holiday/model`, `gift`, `halloween`,
`on_holiday`), which Wetsands' `includes/holiday.lua` extends with what stays Wetsands' (spells,
the boss scenarios, the haunting's permission). Readers were moved to `GAMEMODE:Include
("holiday/<part>")` rather than aliased: an alias at `includes/holiday/model.lua` would find itself
first and recurse. None of it has run in game.
Then tag (`tag`, `tag/model`: TF2's IT) and the graveyard (`graveyard`, `graveyard/model`, with
`logic_script`, which plays it), on `round_host` in place of `WS.*`.

**Where it stops, and why.** What is left is not a leaf. `world` reads `nextbot2.world.doors` and
`WS.MapIO`; `boss_timer` reads `capture` and `haunting`; `mvm` reads `flag`; `tf_logic_koth` reads
`capture`; `editors` reads `WS.Active`, `WS.Rules`, `WS.Notify`. Each waits on one of three
reconciliations, none of them a move: Wetsands' capture library against Sandcastle's
`logic_sc_control_point`/`trigger_capture_area`; Wetsands' flag library against Sandcastle's
`item_teamflag`/`game_ctf`; and `games.world.io` (`WS.MapIO`) against what Sandcastle reads of a map's
I/O. Two implementations of one TF2 entity have to be merged by choosing what each keeps, which
wants the game running to judge.

## After the round, unchecked (2026-12-19)

The operator's word for this stretch: "no tests or validation right now. indev can be broken and
this is okay. If there is anything you are unsure about, just write it in the plan." From here each
move is syntax-checked with `luajit -bl` and nothing else: no test was run or changed, so the
tests that name the old paths (`includes.capture.*`, `games.gameplay.capture.*`, Wetsands'
entities) fail until they are retargeted. What follows is what to look at closely.

The rewrites are mechanical first: `.workbench/bin/sand_migrate.py` turns a moved file's `WS.*`
services into `round_host`'s (`Host.*`), team numbers into GMod's globals, `WS.STATE.X` into
`GR_STATE_X`, `gameplay.teams` into `team_manager`, `gameplay.rounds` into `round_rules`,
`module (...)` into a plain library, and named `WS.require`s into `Include`s. Its rules are worth
reading once, since every moved file went through them.

### round_host grew into the gamemode's port

`round_host` now answers what the libraries ask, not only the rounds: `Active`, `State`,
`InOvertime`, `InSetup`, `TeamNumber`, `Rules`, `FindByName`, `KeyValues`, `MembersInside`,
`TeamMembers`, `Proxy`, `ProxyBodies`, `TiedTo`, `BroadcastSoundscapeToOthers`, `PlaySoundTo`,
`Notify`, `ExpectedPlayersIn`, `AutoTeam`, `SpawnPoints`, `KillFeedObjective` (and Wetsands'
`SpawnState`, `MapIO`). Wetsands' answers are its WS services; Sandcastle's are new and unchecked:

- `KeyValues`: an `EntityKeyValue` hook records every entity's keyvalues, an `On*` key as an
  output split on ESC or comma. It is only as good as that split, and keeps no order across keys.
  Wetsands' `MapIO` does more (lookups by class, observers); Sandcastle has no `MapIO`, and
  `Host.MapIO` is Wetsands' alone.
- `MembersInside`, `TeamMembers`: none (Sandcastle has no non-player members). `Proxy`: none, so on
  Sandcastle alone a team_control_point has no stand-in bots see.
- `SpawnPoints`: a team's `info_player_teamspawn`s, else `info_player_start`; no spawn state.
- `Notify`: announces each notice; Wetsands' spaces the spoken lines (`admin_notices`).
- The name may want to change (`game_host`?) now that it is the port for everything.

### Capture: Wetsands' wins

Sandcastle had its own capture (`logic_sc_control_point`, `trigger_capture_area`,
`team_control_point_master`) beside Wetsands' library and bindings, which stood in for it under
Wetsands. Wetsands' moved up whole and Sandcastle's was deleted:

- `includes/capture.lua` and `capture/` (controller, parts, view, `hud`), the models from games
  (`capture/model`, `area`, `master`, `point_timer`; Wetsands keeps aliases at
  `includes/gameplay/capture*.lua` for `gameplay.capture`'s readers);
- the entities `trigger_capture_area`, `team_control_point_master`, `team_control_point_round`
  (Wetsands' bindings), in Sandcastle's `entities/`;
- `logic_sc_control_point` deleted; Sandcastle's `game_control_points` patches nothing and reads its
  standing from the library; Wetsands' `game_control_points` deleted.

To check:

- `sc_gamerules`' `TeamMayCapturePoint` and `ShouldScorePerRound` now forward to the library; its
  `BaseControlPointForTeam` and `GetFarthestOwnedControlPoint` were deleted (only the deleted
  entities called them). Anything outside Lua (a map's VScript, a probe) that called them breaks.
- The capture events' definitions (`game_teamplay_point_captured`, `_capture_blocked`) moved to
  Wetsands' `sh_announcer.lua`: Sandcastle's `game_events` needs none. Check Sandcastle alone fires
  them through `game_events` with tables it can send.
- The kill feed's kinds are passed as the strings `"captured"`/`"defended"`, which are
  `battle_brawlers.kill_feed`'s values today.
- `world.snapshot` (games') is read by `capture/*` as it already was by `round_rules`: Sandcastle
  alone has no such global. It belongs in foundation or Sandcastle.
- The parts runner is `libraries.lua`'s new `Libraries.Parts (env, folder)`.
- `tf_caplinear` is created by the capture library alone now (sc_gamerules created it too).

### tf_logic_koth and the flag library

`tf_logic_koth` moved into Sandcastle's `entities/` now that capture is there; it reaches
`round_host` lazily (`Host ()`), as an entity file must (`sand_migrate.py --lazy`).

The flag library was never a second copy: it was Wetsands' answers on Sandcastle's `game_ctf` and
`item_teamflag` (team members carrying, the mode deciding captures, CTF's announcer and crits). It
moved up whole as Sandcastle's (`flag`, `flag/model`, `flag/sv`, `flag/cl`), and the hook that
includes it as a map adds a flag moved from Wetsands' `init.lua` to Sandcastle's
(`sand_flag_library`). `flag/soldier.lua` (what a soldier's behaviours ask of the flags) stays
Wetsands' at `includes/flag/soldier.lua`, which `Include ("flag/model")` passes over to reach
Sandcastle's. To check:

- Sandcastle alone now runs the library on every flag map: its crits (`tf_ctf_bonus_time`),
  announcer and mode rules apply to plain Sandcastle too. Is that wanted, or should the library be
  Sandcastle's but only a TF2 mode's?
- `flag/cl.lua` reads `TFHud.ObjectiveSpan`/`ObjectiveLift` (the TF2 HUD moved up earlier) and NW2
  `ws_mvm`.
- `flag/model.lua` reads `world.snapshot` (see capture).

### MvM

The mvm library (`mvm`, `mvm/model`, `mvm/sv`) moved up, and Wetsands' `tf_logic_mann_vs_machine`
(a folder entity that set the round's MvM mode, `ws_mvm` and loaded the library) was merged into
Sandcastle's one-file entity of that name, which only added the `mvm` controller for `game_mvm`.
To check: Sandcastle now has both `game_mvm` (teams, fill, respawn: `docs/mvm-plan.md`) and the
mvm library (the round's mode, the bombs, the spawn rooms) running on an MvM map; they were written
apart and may both decide the same thing (who is an invader, respawns). `mvm/sv.lua` keeps the
convar `ws_mvm_setup_time` and the NW `ws_mvm` under their old names.

### Payload and admin_notices

The payload library moved up whole (`payload`, `payload/model`, `race`, `round`, `hud`, `sv`,
`cl`), and the hook that hands it a map's carts (`sand_payload_library`) moved to Sandcastle's
`init.lua`. `admin_notices` (pure: what an admin's change tells each side) moved to Sandcastle's
`includes/` too; Wetsands' `sv_world.lua` reads it by `include` (it runs as the gamemode loads),
the rest by `GAMEMODE:Include`. To check:

- Sandcastle had its own cart HUD (`hud/cl_payload.lua`, on `cart_hud`) and `game_payload`; the
  library's TF2 cart HUD (`payload/cl.lua`) now runs beside them on Sandcastle. Two HUDs may
  draw the cart; one should go, or the library's view should be Wetsands' (the TF2 HUD) alone.
- On Sandcastle alone no client includes a library's client half: Wetsands' `system_library_load`
  does that, and Sandcastle has nothing like it (as for arena and koth). The views of capture,
  flag, payload, graveyard and the rest draw nothing there until it does.

### Sandcastle's own client-half library load (2026-12-19, unchecked)

Sandcastle alone had no way to tell clients to include a library's client half: only Wetsands'
`system_library_load` did. `shared.lua` now does it on `game_events`: `LibraryIncluded` fires
`sand_library_load { names }` for a library with `includes/<name>/cl.lua` or `sh.lua` in the
running gamemode or a base, and a client's `InitPostEntity` fires `sand_library_ready`, answered
with every such library held so far. Doubts:

- On Wetsands, its `LibraryIncluded` hook of the same id (`sand_library_load`) replaces
  Sandcastle's, but Sandcastle's `sand_library_ready` round trip still runs beside Wetsands'
  `system_client_ready` one: each client is told its libraries twice. `Include` is idempotent, so
  this is traffic, not a bug. Retire Wetsands' `system_library_load` and keep Sandcastle's?
- `HasClientHalf` walks `GAMEMODE`/`BaseClass` by `FolderName`, as Wetsands' does; a library whose
  root lives in a base but whose client half lives only in the derived gamemode is found, the
  reverse too. Neither checked in game.
- The client's `game_events.Listen` takes `fields.names` on trust from the server: fine, it is the
  server's message, but a name with no file errors in `Include` on the client.

### Defuse (2026-12-19, unchecked)

The defuse library and its entities, `func_bomb_target` and `cs_defuse_logic`, are Sandcastle's
(CS:S is Sandcastle's). `round_host` grew `RecordKeyValue (ent, key, value)`: Wetsands' goes
through `WS.MapIO`, Sandcastle's is the body its `EntityKeyValue` hook now calls. Doubt: GMod may run
`EntityKeyValue` for `ent:SetKeyValue` too, in which case Sandcastle records `func_bomb_target`'s
made areas twice (harmless for plain keys, which overwrite; an `On...` output would be listed twice).
Its tests (`features_defuse_*`) still read Wetsands' paths.

### Editors, and what stays (2026-12-19, unchecked)

The `editors` library (what Game Rules and Round Timer change) is Sandcastle's; it reads only the
host. Its entities (`edit_gamerules`, `edit_roundtimer`, `ws_editor`, `ws_gameplay_settings`) and
their framework (`sh_editors*.lua`, `WS.EditorAction`, `sh_admin_properties.lua`) stay Wetsands':
they gate every action on Wetsands' permissions (`WS.Can`, `system.permissions`, `WS.ADMIN_*`).
**Decide:** does Sandcastle take the permissions system (games' `system.permissions`), or a plain
`ply:IsAdmin ()` host method, so the editors can follow?

`gamemode` (the ready-up, tournament panel, the sandbox/warm-up/gameplay state machine,
`games.system.gamemode`) stays too, for now: it is a second answer to what Sandcastle's
`sandcastle_gameplay` mode already decides ("Wetsands is always in Gameplay mode": it refuses
Sandbox), and `gamemode/gameplay.lua` reads `gameplay.economy`, a Wetsands subsystem. Moving it is
reconciling two state machines, not a move. **Decide:** which one Sandcastle keeps.

### Builder (2026-12-19, unchecked)

The builder is Sandcastle's whole: the library, its pieces (`base_gameplay_piece`, the
`ent_gameplay_*` entities), the `build_*` tools, and the map's availability (`sv_builder.lua`, now a
hook in Sandcastle's `init.lua`, `sand_builder_available`). The AI war's part (build for a war,
take it back if refused, clear the director's `baseCache`) is Wetsands' `includes/builder.lua`,
which extends Sandcastle's root as holiday's does, through `Controller.Start`/`Controller.Stop`.
`round_host` grew a Sandcastle `SpawnState (ent)` (`{ team }` from the map's `TeamNum` only;
Wetsands' keeps its inputs' changes). Doubts:

- The pieces and tools read `(GAMEMODE or GM):Include ("builder/model")` at their files' top level.
  Entities and tools load after the gamemode, so GAMEMODE should be set, but nothing checked it.
- The global `ws_builder_available` kept its old name (its readers are many and a rename is a
  change of the wire, not of a file).
- `edit_scenario` (Wetsands') still reads it; it stays with the editor framework.

### Where the move stops: Halloween, hostage, world (2026-12-19)

Not moved, because each stands on something that has not moved or must be rewritten first.
Moving a slice of these would leave entities in Sandcastle that cannot load without Wetsands.

- **Halloween bosses** (`halloween_base_boss`, `eyeball_boss`, `headless_hatman`, `merasmus`,
  `ghost`, `tf_zombie`) derive from `base_nextsoldier_combat`, the war's soldier. "Bosses are normal
  NextBots" means rebasing each onto GMod's `base_nextbot` and writing its AI there: a rewrite,
  which needs the game to check it. The `haunting` library (their models), `boss_timer` (reads
  `haunting.halloween_boss`), `teleport_vortex` and `tf_merasmus_trick_or_treat_prop` (read
  `haunting.*`) and `tf_zombie_spawner` (also `npc_manager.spawner`) wait on that.
- **Spells**: every spell projectile derives from `ws_spell_projectile` → `ws_projectile`, which runs
  `games.gameplay.projectile` (and `WS.CritsEnabled`). They move with the games namespace (wave 5),
  or `ws_projectile` is rewritten on Sandcastle's own. `spawn_boss` and `skeleton_horde` make the
  bosses by class name, so on Sandcastle alone they would make nothing until the bosses move.
- **Wheel of doom's entity, `merasmus_dancer`, `halloween_fortune_teller`**: the wheel's library is
  Sandcastle's already; the entities read `WS.Respawn`, `WS.BroadcastSoundscape` and `haunting`.
  They can follow the bosses.
- **Hostage**: its pistol fires as the soldiers do (`nextsoldier.body.weapons`); its groups are the
  war's fire teams. Stays Wetsands' unless the CS:S hostage mode is split from the war's.
- **World** (`world/doors.lua`): its door kinds are `nextbot2.world.doors`. Stays Wetsands'; Sandcastle's
  `round_host` answers doors from GMod's own.
- **gamemode** and the **editor framework**: decisions above.

Order, when it resumes: decide gamemode and permissions; move `games.gameplay.projectile` (wave 5)
and `ws_projectile`; rebase the bosses onto `base_nextbot` (needs the game); then haunting,
boss_timer, spells and the Halloween entities follow as libraries did, by
`.workbench/bin/sand_move_library.py`.

### Tests left broken by this pass

Not run and knowingly stale: every test reading the moved libraries or entities by their Wetsands
paths (capture, flag, mvm, payload, admin_notices, defuse, editors, builder and their entities),
`tests/library_parts_test.lua` (capture's root moved), `tests/suites.lua`'s claims on the moved files,
`client_shipping_test`'s sample.

### Grey, the fifth team: MvM's bots (2026-12-19, unchecked)

The operator: "add a fifth team called grey too", "mvm bots will use grey", and, asked whether the
human invaders go grey too: "Bots grey, humans BLU". `TEAM_GREY = 6` (Sandcastle's `shared.lua`,
`team_manager.GREY`, the harness), set up closed like green and yellow, coloured (128, 128, 128).
TF2 has no team 6, so no map's `TeamNum` names it.

Grey and BLU are one side: `team_manager.Side (team)` (grey → BLU, any other its own) and
`Allied (a, b)`; `EnemyOf` and `FriendlySpared` go through them. Readers changed to compare sides:
`trait_teamplay`'s `AllowsTeam` (so every teamplay entity: capture zones, resupply, pickups,
no-grenade zones), `filter_activator_tfteam`, `mapobj_cart_dispenser`, `util.TFBlastDamage`'s
teammates, `round_host`'s sound to others and spawn points, `item_teamflag`'s carrier team (the
bomb's whole model sees a grey carrier as BLU: carrying, the spawn-room drop, scoring, the zone),
`tf_populator`'s invaders and spawn check, `mvm/sv`'s invaders in spawn, `game_mvm` (bots made on
grey, the cap counting BLU's humans and grey's bots, the capture's team by side), and Wetsands'
`gameplay.teams` (filters, visualizers, resupply, broadcasts, humiliation, bonus crits, the menu).
Doubts:

- **Not covered**: any team test written as `a:Team () == b:Team ()` outside those (I searched for
  the common spellings only); NextBot relations and the war's factions (`WS.TeamOf`,
  `nextbot2.vision`'s `Factions`), which decide whom a bot shoots; the scoreboard, which may list
  grey's bots under a grey heading or not at all; HUD team colours, so the robots show grey, not
  BLU (TF2's robots are BLU's colour).
- `team.SetSpawnPoint` is set for RED and BLU only: a grey bot's `Spawn ()` may pick
  `info_player_start` before the populator moves it. Harmless if the populator always moves it.
- `GAME.Upkeep` now counts only bots it made (`robots`), not every `IsBot ()` on the team.
- Humans can now fill BLU to the invaders' whole cap (bots no longer count against BLU's
  `TeamCaps`), and the upkeep puts bots out as they do: the intended trade, but unchecked.
- A capture's score event carries the carrier's side (BLU), so the score is BLU's; grey's own score
  stays 0.

## The controllers retired (2026-12-22, unchecked)

No library of either gamemode keeps a realm root now. `includes/<name>.lua` choosing
`includes/<name>/{sv,cl,sh}.lua`, the `Controller` table `GAMEMODE:Include ("<name>")` handed out,
the `<realm>_<part>.lua` parts and their runner (`WS.IncludeParts`, `system.realms.Parts`,
Sandcastle's `Libraries.Parts`), and the messages that told clients to include a client half
(`system_library_load`, `sand_library_load`, `sand_library_ready`) are deleted. The sections above
describe the stages before this one; where they name `includes/<name>/sv.lua` or a library by
`GAMEMODE:Include`, read the table below. `GAMEMODE:Include` stays, for plain libraries (a file
returning its table: `round_host`, `round_rules`, `hostage/model`, `capture/master`).

Nothing here was run in the game or under a test: every file was held only to `luajit -bl` and
`lua_format.py`. indev is expected broken until a session with the game.

### The operator's words for this stage

- Done means all eight Wetsands controller libraries dissolved, the part runner and the client
  load messages deleted, the docs rewritten; unchecked in game, stale tests left stale.
- The bosses stay Wetsands', de-controllered; their rebase onto GMod's `base_nextbot` waits for
  the game.
- Editors: "Keep it simple, move it into Sandcastle and just check for IsAdmin (), whether the
  game is allowing non-admin gameplay tampering (sv_gameplay_tampering MODE=2). 0 is disabled, 1
  is superadmin only, 2 is admin only, 3 is everyone. Use the ConVar
  sv_gameplay_tampering_notification NOTIFY_FIELD. 0 is server console only, 0b001 adds HUD
  notifications (with sound), 0b010 adds chat notifications (no sound), 0b100 is client console
  replicated notifications."
  Reversed 2026-12-24 (the operator: "Go with CAMI HasAccess"): who may act is CAMI's answer again,
  through the `privileges` library, by privileges named `sandcastle_<domain><Permission>`;
  `sv_gameplay_tampering` and `GM:MayTamper` are gone, `mp_tampering_enabled` is the switch, and
  `sv_gameplay_tampering_notification` stays. The lines below that speak of `MayTamper` predate it.
- Hostage: split, the CS:S mode up into Sandcastle, the war's pieces to Battle Brawlers.
- "some of the includes files also still uses the controller machinery such as boss_timer/sv.lua.
  a better home for this is in a 'gameplay' subsystem, next to battle_brawlers".
- "let's avoid using hook.Add. patch using the GM function directly"; "subsystems get direct
  access to these hooks by registering a callback".
- Of an entity file's hooks: "trade these hooks for entity io", "or some other proxy"; "my concern
  with entity hooks is that it fills up an already crowded hook table, we have other methods of
  communication for entities".
- The mission: "to actually use the technology Source Engine and Garry's Mod already provides to
  us in what I am calling appropriate. Putting entities first, emphasizing the input/output
  system, and limiting our footprint on the global table for strategically chosen components.
  We're creating a more homogenous substance that can be reshaped and reformed to suite game
  names."

### The gameplay unit, and what it is not

What ran the game from a server controller is a part of the gameplay unit: a file of
`sandcastle/gamemode/gameplay/` or `wetsands/gamemode/gameplay/`, added by a line written by hand
in that folder's `init.lua` (`Add ("Capture", include ("capture.lua"))`) and reached as
`gameplay_system.<Part>`. A part with a clock answers `Tick (now)`, run from `GM:Think`
(`gameplay_system.Tick`, and Wetsands' `gameplay_system.SandTick`); none has a Think hook or a
timer loop. A part hears a gamemode hook by `gameplay_system.Hook (event, "sand_<part>", callback)`,
which patches the gamemode's own function of that name on the gamemode being loaded or running
and runs the callbacks before it; no part calls `hook.Add`. Wetsands' unit loads after its `sv_`
files, so a function they write is patched, not lost; the unit sees to every hooked event again
at its first tick.

Held against the mission, the unit is a staging ground and not the destination. It is one global
holding some twenty singletons that entities call into, and `gameplay_system.Hook` is a second
hook table GMod's tools cannot see. Each part below either folds into the entity that owns its
rules, speaking by inputs and outputs, or is given a reason to stay a global. That is its own
piece of work and needs the game; only the hostage round's outbound half was done this way
(`Hostage:Tell` sends `HostagesTaken`, `HostageThink`, `HostageKilled`, `HostagesObserved` as
inputs to the `hostage_entity` observers, whose `AcceptInput` hands them to
`Armed:HandleAcceptInput`).

| Part | Was | Folds into (proposed) |
|---|---|---|
| Sandcastle `Rounds` (+ `rounds_*`) | `includes/rounds/sv.lua` and parts | `sc_gamerules` and `team_round_timer`; `round_manager` stays the global |
| `Capture` (+ `capture_*`) | `includes/capture/sv.lua` and parts | `team_control_point_master`, the points and areas |
| `Flag`, `Payload`, `Defuse`, `Mvm`, `Tag` | `includes/<name>/sv.lua` | `item_teamflag`, `team_train_watcher`, `func_bomb_target`, `tf_logic_mann_vs_machine`, a tag logic entity |
| `Hostage` | Wetsands' `includes/hostage/sv.lua` | `cs_logic_hostage` |
| `Holiday`, `Graveyard`, `Builder` | `includes/<name>/sv.lua` | `tf_logic_holiday`, `logic_script`, the builder's pieces |
| `Editors`, `Tampering`, `MatchStart` | `includes/editors/sv.lua`; Wetsands' editors framework; Wetsands' `gamemode` library | `base_gameplay_editor`; stays (convars and notices); `gameplay_settings` |
| Wetsands `Doors` (+ `door_kinds`) | `includes/world/` | stays, or a logic entity of the map's doors |
| `BossTimer`, `Haunting`, `Spells` | `includes/{boss_timer,haunting,spells}/sv.lua` | the boss entities, `tf_weapon_spellbook` |
| `Npcs` (+ `npcs_*`) | `includes/npc_manager/sv.lua` and parts | stays (the mesh snapshot, blockers, the search slice), or NextBot2's |
| Wetsands `holiday.lua`, `builder.lua` | `includes/holiday.lua`, `includes/builder.lua` | extend the Sandcastle part in place |

### Where the rest went

- Models beside their entities: a boss's rules are `entities/entities/<class>/model.lua`
  (`entities.entities.<class>.model`, also its `ENT.Variant`), a thrown spell's strategy
  `spell.lua` in its projectile's folder, the spellbook's models in
  `entities/weapons/tf_weapon_spellbook/`. The hostage's pistol and its round wiring are
  `hostage_entity/pistol.lua` and `armed.lua`; the civilian models are inline in `npc_civilian`.
- To Battle Brawlers: `hostage_groups`, the fighters answer (`sv_fighters.lua`), `nav_routes`
  (the war's route requests), the war overlay (`overlay_layout`, `overlay_parts`).
- nbdebug is gone for `nextbot2.debug.model`: readers name it, the war's overlay claims `GAME1`
  (`sh_war_overlay.lua`, `cl_war_overlay.lua`), `ws_nb_select` and the old NPCs' debug view are
  dropped (`docs/nb2-debug-retire-ws-nb-plan.md`).
- Client and shared halves are root glue, loaded by hand on every map and drawing nothing until
  the server's state arrives: Sandcastle's `cl_rounds.lua` (the global `round_view`),
  `cl_rounds_limits.lua`, `cl_capture.lua`, `cl_koth.lua`, `cl_arena.lua`, `cl_payload.lua`,
  `cl_flag.lua`, `cl_defuse.lua` (`PayloadView`, `FlagView`, `DefuseView`), `cl_hostage.lua`,
  `cl_match_start.lua`, `sh_holiday.lua`, `sh_wheel.lua`, `cl_wheel.lua`, `cl_graveyard.lua`;
  Wetsands' `sh_spells.lua`, `cl_spells.lua`, `sh_bosses.lua`, `cl_bosses.lua` (`WS.BossView`),
  `sh_war_overlay.lua`, `cl_war_overlay.lua`, `sv_nav_hotfixes.lua`.
- Up into Sandcastle: the editors behind `GAMEMODE:MayTamper (ply)` (`tampering.lua`,
  `editor_actions.lua`, `properties.AddEditorAction`, `properties.AddAdminAction`), the entities
  `base_gameplay_editor` (was `ws_editor`), `gameplay_settings` (was `ws_gameplay_settings`),
  `cs_logic_hostage`, `func_hostage_rescue`, `cs_gamerules`; the match start as the library
  `match_start` and its part; `GM:IsAlwaysGameplay ()` (Wetsands answers true).
- Wetsands' `includes/flag/soldier.lua` is `includes/trait_flag_carrier.lua`.

### Doubts, each to settle in the game

1. Callback order. A part's callback runs as the gamemode function: after every `hook.Add`
   listener, where before it ran among them in no order. An addon hook answering
   `EntityTakeDamage` ends it before spells' invulnerability; `sc_gamerules`' `CartRules` hook
   always answers, so Payload's never wins; `game_mvm`'s `FlagRules` always wins over Flag's.
2. A gamemode function written after a unit loads takes the patch's place until the first tick
   patches it again; a callback wanted before the first tick (`InitPostEntity`) on such an event
   is lost. Sandcastle's unit loads at `init.lua:100`, before `GM:PlayerSpawn` and
   `GM:EntityTakeDamage` there.
3. Lazy starts differ by part. Rounds and Capture begin on the first read of a missing key
   (`__index`); the others by `Start ()` or a local `Begin ()`. One rule should be chosen. Every
   map still begins rounds at `InitPostEntity`.
4. The rounds think after `game_manager.RunActive ("Think")` now, not before; `GM:RoundThink` is
   gone, so a derived gamemode overriding it (Club Random?) loses that point.
5. Sandcastle alone: `sandcastle_gameplay 0` halts the rounds on a map that has them, `1` goes
   through the countdown; how this sits with `round_manager.StartMatch` is unverified. Wetsands
   still fakes `sandcastle_gameplay` off.
6. A suspected defect kept as found: the match start's wait tick checks `START_TRANSITION` while
   the model's `Players` answers `START_LOAD_COUNTDOWN`, so a wait that ends may never open the
   countdown.
7. `sv_gameplay_tampering_notification` defaults to 3 (HUD and chat): the default was not the
   operator's. Reset Round lost its own privilege (now `MayTamper`); `mp_gameplay_begin` is under
   `MayTamper` too. `system.permissions.NPC_DEBUG` is unused; nb2's commands are superadmin's.
8. Entities converted to folders (the bosses, the spell projectiles, the spellbook SWEP) load
   from `shared.lua` alone: whether GMod loads each and clients get what they read is unchecked.
   `ENT.Variant` strings changed, and `npcs:Shared (variant)` keys with them.
9. Always-loaded glue: particle files, soundscapes, fonts and HUD spans now load on every map and
   both realms; `+use_action_slot_item` exists on every map. Glue that adds HUD elements does so
   in `Initialize`, relying on `WS.HUD` existing by then.
10. Hostage: `cs_logic_hostage` no longer defaults the body class (Wetsands' `hostage_entity`
    does); the civilian models are listed and precached at the first `npc_civilian`; the nav
    hotfixes apply at `InitPostEntity` or the first `HostageThink`, no longer before the war's
    snapshot; `hostage_entity` now accepts every input; the lying pistol is a `prop_physics` of
    the pistol's model, so no pickup hook. Sandcastle has no `hostage_entity` of its own: alone,
    a hostage map plays as a plain map.
11. Wetsands' boss-scenario scan and the builder's war-start callback are guarded by "already
    started", to keep the old load moment; unguarded may be what was meant.
12. Cart and point editor entries match Wetsands' `ws_proxy` class by name, so are inert on
    Sandcastle alone; Switch Team's Spectator uses `TF_TEAM_SPECTATOR`.
13. Globals this pass added, against the mission: `round_view`, `PayloadView`, `FlagView`,
    `DefuseView`, `WS.BossView`, `WS.EnsureHostageNavHotfixes`.
14. Seventeen entity files still call `hook.Add` (`sc_gamerules.lua` ten of them); none was
    added, none converted.

### The workbench

`dev.reload`'s controller kind and `sand_hotswap_library` adopt only Battle Brawlers' root now
and say so for any other name: a gameplay-unit part is not reloaded in place yet (a fresh table
would lose its state, and a lazily begun one its start). `sv_state.lua` reads the rounds, capture
and flag sections from `gameplay_system`. `probes/hotswap_listing.lua` still stubs `IncludeParts`.

### Tests left broken by this stage

Not run, not edited. By the workers' greps: `tests/suites.lua`, `tests/harness.lua`,
`library_parts_test`, `client_shipping_test`, `games_system_realms_test`, `ws_root_modules_test`,
`ws_sandcastle_stands_alone_test`, `server_hotswap_test`, `foundation_layers_test`,
`local_before_use_test`, `cfg_defaults_test`, `ws_logging_test`, `ws_replicated_test`, `vfs_test`;
the Halloween tests (`boss_timer`, `eyeball_boss`, `ghost`, `halloween_boss`, `headless_hatman`,
`merasmus`, `zombie`, `boss_events`, `features_haunting_hover`, `features_spells_*`, `spells_cast`,
`fake_caster.lua`); the hostage tests (`features_hostage_*`, `aiwar_hostage`); the npc and nbdebug
tests (`npc_*`, `features_npc_*`, `games_npc_nextbot`, `features_nbdebug_*`, `nbdebug_contract`,
`ns_debug_panel`, `dev_route_parity`, `nextsoldier_bot_players`); the war's (`aiwar_controller`,
`aiwar_director`, `aiwar_points`, `aiwar_npc_soldier`, `aiwar_soldier_*`, `features_aiwar_*`);
the editors' and match start's (`admin_properties`, `editor_actions`, `editor_point`,
`gameplay_settings`, `gameplay`, `gamemode_*`, `games_system_gamemode`, `proxy`, `match_control`,
`nav_generate`); the rounds' and modes' (`rounds_*`, `features_rounds_*`,
`games_gameplay_rounds_limits`, `capture_controller_load`, `features_capture_*`,
`games_gameplay_capture_*`, `koth`, `features_arena_round`, `flag`, `payload_mode`, `mvm`, `tag`,
`votes_controller`, `entity_ownership`); the holiday family's (`features_graveyard*`,
`features_builder_piece`, `fake_builder.lua`, `features_holiday_model`, `holiday_on_holiday`,
`ws_scoreboard`); `dev_reload_trait`, `dev_run`, `dev_library_index`. Docs naming old paths:
`docs/hostage-rescue-plan.md`, `docs/ns-debugging.md`, `docs/sandcastle-subsystems.md`,
`.workbench/experiments/ingame`.

### What the retirement is for (2026-12-22)

"We are retiring the features controller so Sandcastle can complete its mission of standing as a
Sandbox successor." The goal, the surface a game reshapes play through and what it lacks are
`docs/sandcastle-game-utilities.md`. The operator's choices that day: the utility seam first,
before more of Wetsands moves up; Wetsands stays always in Gameplay mode while Sandcastle
commutes.

### Checked in game (2026-12-22, a dedicated server in Docker, no client)

Wetsands, with the native modules built, on `cp_dustbowl`, `pl_badwater`, `ctf_2fort` and
`koth_viaduct`. What the first boot found and what was fixed:

- A file read while Wetsands loads asked `(GAMEMODE or GM):Include` before the gamemode had derived
  from Sandcastle: `sv_teams_spawn.lua` and all after it failed. `shared.lua` binds the base and
  its library methods after `DeriveGamemode`.
- The boss and spell entities made folders had `shared.lua` alone, which a server does not load
  (doubt 9 above, confirmed): each has an `init.lua` and `cl_init.lua`.
- Older than the retirement, met on the way: the workbench's `PLAYER:AddCondition` called itself;
  `base_cstrike` called the removed `WS.Inflict`.

Seen working, as returned values: every part on `gameplay_system`; each map in its rounds mode
with its points, cart or flag found; a round restarted, won by `round_manager.EndRound` and begun
again; `round_manager.AddTime`, `SetTimeLeft`, `AddTeamScore`, `Announce` (no error; unheard),
`game_manager.CreateBot`; the editors' clock through them; the AI war started, twelve bot players
enlisted, armed and fighting, BLU scoring on dustbowl with time added to the clock.

Not checked: anything a client draws or hears (every `cl_` glue file, the HUDs, `round_view`, the
boss bar), Sandcastle alone and its switch between Sandbox and Gameplay, Mann vs. Machine, bomb
defusal, hostages, the Halloween bosses and spells in play, the editors' entities, the workbench's
reload. A new entity file is not seen by a running server: it took a restart.
