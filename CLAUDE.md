# CLAUDE.md

Two Garry's Mod gamemodes. Sandcastle (`addons/sandcastle/gamemodes/sandcastle/`)
is a remaster of Sandbox: GMod's own Sandbox code, forked and changed in place,
with a gameplay mode (`sandcastle_gameplay`: teams, rounds, a match) on GMod's
own systems. Wetsands (`addons/sandcastle/gamemodes/wetsands/`, `base`
`sandcastle`) is the game built on it: TF2 (and later CS:S) modes, with
NextSoldier, the AI-war's NextBot soldiers. Below, `gamemode/` is
`addons/sandcastle/gamemodes/wetsands/gamemode/`.

## Layout

| Path | What |
|---|---|
| `gamemode/shared_loader.lua` | Runs first: the gamemode's `WS.require`, then the game's own indexes, each named by hand (foundation has loaded itself already: `foundation/sh_init.lua`) |
| `addons/foundation/` | foundation, its own addon (moonexpr/foundation): its Lua in `lua/foundation/`, loaded on any gamemode by its autorun (`lua/autorun/foundation.lua` sends clients the tree, `foundation/sh_init.lua` defines `foundation.Require` and runs each namespace's index, once however often it is included), which the gamemode's loader also reads as an addon tree (`shared_loader.lua`'s `ADDON_TREES`, the harness's `T.ADDON_TREES`), so the addons on it stand on no gamemode |
| `addons/foundation/lua/foundation/<namespace>/` | The generic base: data structures, algorithms, codecs, maths, classes, loaded at start and published as globals (`list.queue`) by `sh_index.lua` (index below) |
| `gamemode/includes/{gameplay,npc,system}/` | Gamemode models built on foundation: pure Lua systems, no GMod globals, I/O through ports; published as globals by `sh_init.lua` and loaded on first read (index below) |
| `gamemode/includes/extensions/{list,world}/` | Gamemode extensions to GMod/Lua global tables, published by their `sh_init.lua` indexes |
| `gamemode/includes/*.lua` | Gamemode glue models, required by their stable module names |
| `addons/nextsoldier/` | NextBot2, the NextBot base, and NextSoldier, the soldier itself on it, their own addon: NextBot2's collections in `lua/nextbot2/` (`world`, `body`, `locomotion`, `vision`, `behavior`, `components`, `npc`, `player`, `debug`), reading nothing of NextSoldier; NextSoldier's in `lua/nextsoldier/` (`body`, `locomotion`, `behavior`, `squad`), on foundation and sharing nothing with the gamemode but what its `host` port hands it (index below); its base entity `base_nextsoldier` in `lua/entities/` (the gamemode's `base_nextsoldier_npc` and `_combat` extend it in the gamemode's `entities/`); the response rules it speaks by, their GMod modules, autorun and `scripts/responserules/` (`docs/ns-response-rules.md`); its binary modules in `native/` (a workspace: `gmsv_nextbot2`, the engine binding running behaviours as the engine's own `Action<CLuaNextBot>`s, and `nextbot2.engine.CreateBotPlayer`; `nextbot2_api`, the C interface it publishes; `gmsv_nextsoldier` in `native/nextsoldier`, the soldier's kinds registered through it: `docs/nextsoldier-engine-behaviors.md`, `addons/nextsoldier/docs/nextbot2-split-plan.md`), on foundation's crate (`addons/foundation/native`) by path, which `check_lua.sh` builds, `server_root.py` links and `tests/harness.lua`'s `T.native` loads; its crates laid out by category, so a module's place says what it is about: `nb_intention` (IIntention > Behavior > Action: the stacks, named `main_X` for a behaviour stack and `monitor_X_Y` for the high-level controller Y within stack X: `main_nextbotplayer`, the intention `nextbot2.engine.CreateBotPlayer` gives a bot player in place of its default one, `main_nextbot`, a CLuaNextBot's intention with legs, `root`, the root a NextBot adopts, `kinds`, the registry of native kinds; NextSoldier's `main_nextlegs`, NextLegs, `monitor_nextsoldier_tactical` and `monitor_nextsoldier_scenario` in `native/nextsoldier/src/nb_intention/`), `nb_body` (`look`, `reach`, `attention`, a CLuaNextBot's body), `nb_locomotion` (path cost and compute, a computed path laid where a bot player's body fits: `path_fit` over `path_segments`, the path pricers other binaries register, a group's spacing; NextSoldier's `path_walker`, a strategy's walker as one, in `native/nextsoldier/src/nb_locomotion/`), `nb_vision` (a CLuaNextBot's vision, what it knows, its relations), `nb_player` (a bot player's input and keys, its `PlayerLocomotion` and body answering the engine by its `measures`, the path the engine's `PathFollower` walks it along and what owns it (`follow`), components from Lua), `memory` (layouts, the PE/RTTI reader, x86, the hook kit), `engine` (the binding to server.dll and Lua, `actor_bind`: `actor.body`, `actor.vision`, `actor.intention`, the engine's `CLuaBody`, `CLuaVision`, `CLuaIntention`, set by `engine.Components`; the interface and the lift in `nextbot2_api`), `utils` and `debug` (the probe) |
| `addons/navgenplus/` | NavGen+, its own addon: GMod's nav mesh generation, improved, for any gamemode, on foundation alone (rank 4 beside nextbot2, neither reading the other), server only, its modules in `lua/navgenplus/` (index below). WetSands' host for it is `gamemode/sv_nav.lua`, which keeps the `WS.Nav*` names and `mp_nav_generate`/`mp_nav_ladders` |
| `addons/vfs/` | vfs, its own addon: named mounts over GMod's file system, for any gamemode, on foundation alone (its `core` and `cache` namespaces), both realms. A virtual path is `<mount>/<rest>` (`A/sv_lanes.lua`, `NB/lua/nextbot2/player.lua`), a mount's name upper case, which no real path is. The global library `vfs` (`lua/includes/modules/vfs.lua`, `module ("vfs")`), its default mount table set by its autorun (index below). Wetsands' mounts are `gamemode/sh_mounts.lua`; the workbench's (`W`) its own. For tools and for naming a file one way: no loader finds its modules by it (`docs/vfs-plan.md`) |
| `addons/wartactics/` | The tactics engine, its own addon: the strategy soldiers are organised by (fire teams, squads, lanes, posts, scenarios, the tactical, squad and scenario monitors), apart from NextSoldier but for one bridge module, its modules in `lua/wartactics/`, published as `wartactics.<module>` (index below) |
| `addons/foundation/lua/foundation/` | Nothing but its namespaces and three plain globals at its root (`transaction`, `configstore`, `nodegraph`): foundation is copied to the globals, so it stays small and generic. A library's or mode's model is the library's `model.lua` and its parts (`docs/foundation-game-split-plan.md`) |
| `gamemodes/sandcastle/gamemode/` | Sandbox's own files, changed where the gameplay mode needs it, plus `rounds.lua` (rounds, match) and `includes/modules/game_manager.lua`. Traits an entity of either gamemode mixes in are `includes/trait_<name>.lua`, plain files returning their table (no `module`, no global), taken with `include ("sandcastle/gamemode/includes/trait_<name>.lua").Apply (ENT)`: `trait_teamplay` (its team on `Entity:Team`, `InitTeam`, `AllowsTeam`, `Admits`). It needs the foundation addon (its rounds, capture, payload, wheel, hostage and MvM libraries read foundation's globals) and no Wetsands library. Sandcastle is a base other gamemodes derive from (Wetsands, Club Random), so nothing in its tree reaches Wetsands: no `WS`, no `gameplay`/`npc`/`system` namespace, no `games.*` module named for `WS.require` (`tests/ws_sandcastle_stands_alone_test.lua`). A map entity that needs them lives in Wetsands' `entities/` |
| `gamemode/includes/modules/<name>.lua` (either gamemode) | Libraries and managers only, and as few as can be: what must be a global (`game_manager`, `round_manager`, `privileges`: who may run the admin controls, CAMI's answer by privileges named `sandcastle_<domain><Permission>`, `Register`, `GetAll`, `HasAccess(ply, name)`, on the CAMI Sandcastle bundles as `sh_cami.lua`, `net2`: the net library taken further, `game_events`: events on it, `conditions`: TF2's player conditions, their vocabulary (`COND`, `STUN`), rules over a holder's ends (`InCond`, `Stun`, `CritBoosted`) and client effects (`EFFECTS`, `NETWORKED`), held by any entity through the Entity extension (`ent:AddCondition`, `:InCondition`, `:RemoveCondition`, `:RemoveAllConditions`, `:Stun`, `:InflictCondition`, `:Conditions`, `:ConditionEnds`) and ticked by the gameplay unit (`gameplay/`, door `gameplay_system`), `tf_hud`: TF2's HUD layouts, which `hud/cl_tf_hud.lua`'s global `TFHud` draws with, for either gamemode's views, `keyvalues`: Valve's KeyValues, `Read(text, visit)` and `Tree(text)`, foundation's `encoding.keyvalues` itself where foundation has loaded and Sandcastle's embedded copy of it where not), never a gameplay model: each a global library declared with a named `module("<name>")`, never `module(...)`, loaded by `include` from `shared.lua` (GMod's `require` searches only `lua/includes/modules/`, which a gamemode's folder is not). Wetsands' own is `battle_brawlers`, the server's alone (a line of its `init.lua`): Battle Brawlers' door, the AI war's subsystem (`docs/sandcastle-subsystems.md`), reached by name as rounds are by `round_manager`, its orchestrator the war director: `PORT` (`core.port`: the `METHODS` a soldier asks and tells the director, which is the port itself), `FIELDS` (its objects a soldier reads: `behaviors`, `carts`, `doors`, `plans`, `war`), `RegisterDirector(director)` (the war's root, each time it runs), `LoadDirector()` (the one place that runs the war's root, `battle_brawlers/sv.lua`: for what starts a war or edits its slots), `FindDirector()` and `IsRunning()` (which load nothing: what a soldier's body, a probe or a capture asks), `Tick(now)` (the war's tick, which Wetsands' `GM:Think` calls after Sandcastle's); nothing outside `battle_brawlers/` reaches the war but through it (`tests/aiwar_director_test.lua`, `docs/aiwar-soldier-entities-plan.md` §4.4). What needs no global is a plain file in `includes/` returning its table, taken with `GAMEMODE:Include ("<name>")` once the gamemode has loaded (an entity, a game: `includes/libraries.lua`, each library run once and kept in a private table, the running gamemode's `includes/` searched first, then each base's, so Wetsands' library of a name stands in for Sandcastle's) or `include ("sandcastle/gamemode/includes/<name>.lua")` where it has not: `game_timer` (the clocks, handed out as `game_manager.Timer ()`), `cart_hud`, `hit_audit` (clients' bullet hits against the server's, `docs/net2.md`; `shared.lua` includes it and it installs itself), `popfile` (TF2's population files read into waves, wave spawns, spawners and missions: `Parse(text, readBase, readTree)`, `readTree` being `keyvalues.Tree`, `IsRefusal`; MvM's, `docs/mvm-plan.md`), `population` (a popfile's waves run over a clock passed in, TF2's CWave and CWaveSpawnPopulator, and the invader slots its spawns go to, human or bot: `New(population, random)` → `Join`/`Leave(slot)`, `Begin(now)`, `Advance(now)` → `{ spawns, outputs, sounds, culled, waveDone, over }`, `Died(id)`, `Restart()`, `State`, `Wave`, `Remaining`, `Waiting`; `Advance(now, placeable)` holds back a wave spawn with nowhere to spawn), `populator` (what stands between a population and the game, over a world port: `New(model, world)`, `WORLD`, `Think(now)`, `Died(slot)`, `ObjectDied(id)`, `Holds(slot)`; its world in the game is the entity `tf_populator`, which reads `scripts/population/<map>.pop`), `round_rules` (+ `round_rules/timer`: what TF2's round-based gamerules are written in, a library that programs nothing: the states, the constants, the pure rules, the Mode strategies a game type fills in and the round effects, `AddRoundEffect`, `EntityOutput`, `Hook`, `RoundCommand`, its states' machine `RoundStates`; the programming, CTeamplayRoundBasedRules' state machine with CTFGameRules' wins, sudden death, limits, respawn waves, setup and overtime, each method returning round effects for a controller to carry out, is the gamemode's `sv_teamplay_round_rules.lua`, a plain file returning `New (settings)`, which makes the `mp_*` convars a round is set by and reads each from its convar every time it is asked (`mp_respawn_wave_suspended`: any value but 0 suspends the respawn waves and says why, `RESPAWN_SUSPENSION`), which the rounds controller includes as it begins and a test takes as `T.TeamplayRoundRules ()`; on foundation; its modes `round_rules/control_points` and `round_rules/destruction`, the round HUD's wording `round_rules/text`), the gameplay unit's part `Rounds` (`gameplay/rounds.lua` and its `rounds_*` files: the server's controller, which runs `round_rules` and carries out its effects, bound to the map's gamerules `sc_gamerules`, or a map's `tf_gamerules`/`cs_gamerules` deriving from them, and its `team_round_timer`s; a client's view, `cl_rounds.lua` and `cl_rounds_limits.lua`, the global `round_view`; the global `round_manager` its interface for the gamemode, its games and map entities), `round_host` (what the rounds and their view ask of the gamemode running them: teams, what players hear and read, the HUD, events, spawning, patching the map, doors, outputs, the facts it watches; Sandcastle's answers from GMod and `team_manager`, Wetsands' own `includes/round_host.lua` from its WS services), `hazards` (+ `hazards/croc`, `zapper`, `pumpkin_bomb`, `generic_bomb`, `ignite`: the rules of the hazard entities, `base_hazard_bomb`'s bombs, `func_croc`, `halloween_zapper` and `trigger_ignite`, each holding its model and carrying out what it answers; the entities are Sandcastle's), `attributes` (TF2's custom player attributes, `trigger_add_or_remove_tf_player_attributes` and the Wheel of Fate's: the Player extension's `ply:AddAttribute (name, value[, duration])`, `:RemoveAttribute`, `:ClearAttributes`, `:Attributes`, applied again by the gameplay unit's clock), `reports` (players' reports of one another, whose count starts a kick vote) and `vote_hud` (the vote card's layout), `sound_paths` and `tf_materials` (TF2's sounds and materials where HL2's files hide them, read by `sh_soundscripts.lua` and `cl_tf_content.lua`, which include them by path: a file that loads with Sandcastle never calls `GAMEMODE:Include`, which made as the base loads would search Sandcastle's folders alone), the `trait_*`s. `includes/extensions/util_gameplay.lua` extends `util` with gameplay's utilities (`util.IsAliveInGame`, `util.PlayersInside`, `util.CanTakeObjectives`: a player whose class says `TakesObjectives = false` captures and carries nothing, `util.ObjectivePlayersInside`) and TF2's blast (`util.TFExplosion`, its rules, on both realms; `util.TFBlastDamage`, the server's, it run against the world) |
| `gamerules/game_*.lua` (either gamemode) | The games a map can play (payload and the like), classes registered with `game_manager` as `player_class/` files are with `player_manager`, each included by hand in `shared.lua` (Sandcastle's `game_mvm`: Mann vs. Machine where a map has a `tf_logic_mann_vs_machine`, few defenders against `tf_populator`'s invaders, humans on BLU and bots on grey (`TEAM_GREY`, 6, BLU's side by `team_manager.Side`/`Allied`, which every team comparison reads), by its rules `TeamCaps`, `TeamFill`, `RespawnTeams`, `PopulationTeam`; `docs/mvm-plan.md`); a class of the same name registered by a derived gamemode replaces it. Universes (Sandcastle's `universes/<name>.lua`: `hl2`, `cstrike`, `blackmesa`) say what RED and BLU are on a map, registered with `team_manager.RegisterUniverse (name, { sides })`, a side its spawn classes, the entity classes it owns and its player class; `game_universe` is the base of the games that name one in their rules (`universe`), each played where the map has a spawn of either side (`Played (name, universe)`), and `team_manager.CurrentUniverse ()`, `SideOf (team)` and `OwnerByClass (class)` read it. A side's roster, the player classes it may pick, is the derived gamemode's to set (`SetRoster (universe, team, classes)`, kept through a universe registered again; `GetRoster`, `RosterOf (team)` the current universe's, `RosterClasses ()` every roster's): Wetsands' `sh_universes.lua` registers `mixed`, TF2's nine `player_combatant_<role>`, and sets provisional rosters of their own for `hl2`, `cstrike` and `blackmesa` (`player_class/player_<universe>_<class>.lua`, a class's body and weapons its universe's alone, but for HL2 BLU's creature, the headcrab, whose one weapon is its own leap and whose victim's body it takes as `player_headcrab_host`, a class on no roster: `docs/headcrab-class-plan.md`, `tests/sand_universe_rosters_test.lua`); `GM:GetTeamRoster (team)` is the team's side's roster or else `mixed`'s (a map of no universe, a TF2 map), which `GM:SetTeamClasses` gives `team.SetClass`, its first play class the Soldier where the roster has him and else the roster's own first. The server sets them as the map loads (`game_universe`); a client, which hears of the map's games only by `game_manager.Enable`'s globals, in Sandcastle's Think (`GM:FollowUniverse`). What is still written in TF2's nine roles (the bots' preset rosters, the war's medics and snipers) asks a class's role of `gameplay.class_roster` (`RoleOf (name, class)`, `ByRole (classes, GetClass)`): mixed's by its name, a universe's class by the `Role` it names, or none (`docs/universes-plan.md`, `tests/sand_universes_test.lua`). A game may produce models for its own internal use; they are non-binding. Map entities stand on their own, alike in sandbox and gameplay, rely on no game's model and name no game: they reach the games through `game_manager` (`GetCurrentScenario():GetRules()`, every key optional with the entity's own default) and `round_manager` (`AddTeamScore`, `RoundOutcome`) |
| `gamemode/gameplay/` (either gamemode) | The gameplay unit, the server's: what runs the game, each a part, a file returning its table, added by a line written by hand in the folder's `init.lua` (`Add ("Capture", include ("capture.lua"))`) and reached through the one door, the global `gameplay_system` (`gameplay_system.Capture`), never by a library's name. Sandcastle's parts: `Rounds` (+ `rounds_*`, which `round_manager` fronts), `Capture` (+ `capture_*`), `Flag`, `Payload`, `Defuse`, `Mvm`, `Tag`, `Hostage`, `Tampering`, `MatchStart`, `Editors`, `Holiday`, `Graveyard`, `Builder`, `SpawnManager` (the gate every player spawn goes through, on the library `spawn_manager`: `Lock`/`Unlock (lock)`, `Respawn (players)`, `IsOpen`, `MayChooseTeam (ply)`, `SetStatus`, and the respawn timer's modifiers, what a player did since their last spawn moving their respawn: `ShiftRespawn (ply, deathTime, wave)`, `GetRespawnShift (ply)`, the library's `NewFacts`, `ListModifiers (facts)`, `SumSeconds (modifiers, wave)`, `DescribeReason`, `FormatSeconds`, told by the event `sand_respawn_modifiers`, and the respawn waves, the library's `NewRespawnWaves (round)`, a round's as `round.waves`: `SetWaveTime`, `AddWaveTime`, `SetAdminWaveTime`, `GetWaveTime`, `GetWaveLength (team, teamSize, scale)`, `SetWaveScale`, `FindNextRespawn`, `GetRespawnStatus`, `GetRespawnTime`, `IsRunning`, `IsSuspended`, `AdvanceWave (team, now, teamSize)`, `ResetWaveTimes`, `RestartWaves`, `Snapshot`/`Restore`, which ask the round only `RespawnPhase ()` (one of the library's `PHASE`), `DefaultWaveTime ()` and `RespawnSuspension ()`; `sh_spawn_manager.lua` words why a player is not spawning, `GM:GetSpawnMessage (ply, now)`, `GM:GetSpawnHoldReason`, `GM:IsTeamPlay`, and `cl_spawn_manager.lua` draws it; Wetsands' `WS.LockSpawns`, `WS.Respawn` and the like are its old names), beside its clocks `conditions.lua` and `attributes.lua`; Wetsands', loaded after its `sv_` files: `Doors`, `BossTimer`, `Haunting`, `Spells`, `Npcs` (+ `npcs_*`), and `holiday.lua`/`builder.lua` extending Sandcastle's parts in place. A part with a clock answers `Tick (now)`, run from `GM:Think` (`gameplay_system.Tick`, Wetsands' `gameplay_system.SandTick`): no Think hook, no timer loop. A part hears a gamemode hook by `gameplay_system.Hook (event, "sand_<part>", callback)`, which patches the gamemode's own function of that name and runs the callbacks before it (a non-nil answer ends the event); no part calls `hook.Add`. A part loads on every map, so it reads a library where it uses it and does nothing until started (`Start ()`, or its first use). No realm root, no `Controller` handed out by `GAMEMODE:Include`, no part runner, nothing told to clients: a part's client side is root glue (`cl_<name>.lua`, `sh_<name>.lua`) loaded by hand and drawing nothing until the server's state arrives; its models are plain libraries (`GAMEMODE:Include ("capture/master")`) or sit beside the entity they rule (`entities/entities/<class>/model.lua`). The unit is a staging ground: by the mission below a part folds into the entity that owns its rules (`docs/wetsands-features-retirement-plan.md`, "The controllers retired") |
| `gamemode/battle_brawlers/` | Battle Brawlers, the AI war, a subsystem: its root `sv.lua` declares the war director, runs its parts and registers it with the library `battle_brawlers` (`includes/modules/battle_brawlers.lua`), whose `LoadDirector ()` runs the root once a map, only on a map that fights a war; its models `battle_brawlers.<file>` by `WS.require` |
| `gamemode/entities/weapons/` | Standard SWEPs: CS:S stats are grouped on terminal weapons; `base_cstrike`, `base_cstrike_melee` and `base_cstrike_grenade` own shared behavior |
| `gamemode/*.lua` | Always-loaded glue and its `sh_`, `cl_`, `sv_` realm modules, each loaded by a line written by hand, never a loop or a folder scan: `shared.lua` includes the `sh_` ones, `cl_init.lua` the `cl_` ones, `init.lua` the `sv_` ones and sends clients the rest (`tests/ws_root_modules_test.lua`) |
| `gamemode/entities/` | Map entity bindings |
| `gamemodes/sandcastle/entities/entities/vote_controller/` | Votes, Source's `CVoteController` (source-sdk-2013's `vote_controller.cpp`): the entity holds a vote's rules and networks its state (`TryCreateVote`, `TryCastVote`, `CancelCurrentVote`, `CheckForEarlyVoteClose`, `StartKick`, `StartChoices`; only connected humans vote, so a lone human's vote closes at once, with no card). The map's gamerules use the map's own controller or spawn one (`sc_gamerules`' `Wire`, `EnsureSystem`); `GM:VoteController ()` finds it. An issue is a table registered with it (`RegisterIssue`; `issues.lua` has Sandcastle's `Kick`, started only by reports, `NextLevel`, `RestartGame`, `ScrambleTeams`), and a derived gamemode adds its own by overriding `GM:RegisterVoteIssues` and calling the base first (Wetsands' `sv_vote_issues.lua`: `Support`, `Difficulty`). Clients call through the console commands `callvote`, `vote option<n>` and `listissues` (`sv_votes.lua`, rate limited) and hear the `sand_vote_*` game events; `sh_votes.lua` has the `mp_vote_*` convars, `cl_votes.lua` the card (`GM:LocalVote ()`, `GM:VoteIssues ()`), `cl_menu_server.lua` the spawn menu's Server tab, which lists the registered issues. The tab and other panels are built on `SandUI` (`cl_ui.lua`, a global; Wetsands' `WS.UI` is an alias of it) |
| `entities/soldier/` (Wetsands', `SO/` on vfs) | The soldier's folder, beside both its bodies (`entities/entities/npc_nextsoldier/`, `entities/nextbots/player_beachbot/`): the war's behaviours as the soldier's own, the server's alone, no file sent to clients. Modules named `entities.soldier.<file>`, loaded by `WS.require` (`T.require`), which hands each its table in `package.loaded` first so `module (...)` makes no global `entities`; read them by `require`, never by a global. A file requires only files before it: `doctrine` (what a scenario's doctrine is written in: gaits, roles, goal geometry, `PAYLOAD`, the tuner's constants, read through the module at each use; no action), `situation` (what several files' actions ask), `travel` (`Travel`, `BeachBotChase`, `BeachBotOpenDoor`), `objective` (`Objective` whole, its jobs `BeachBot<role or stage>` (`BeachBotPush`), `BeachBotIdle`), `retreat` (`BBotRetreatToCover`, `BeachBotFindHealth`, `BeachBotCallMedic`), `carnage` (`BeachBotHumiliated`, `BBotSeekAndDestroy`, `BeachBotWeakTravel`), `sniper` (`BeachBotSniperLurk`, `BeachBotSniperAttack`), `intention` (the tree's root: `BeachBotMonitor`, `BBotStrategyMonitor`, the sides, the monitors' `HOST`, the variant `KIND`/`NewState`/`InitialAction`; requiring it registers every action). Actions are registered by name in `action_registry`, a class whole in the file that extends it; a leaf class (one nothing extends) and the two monitors are named with the bots' prefix, `BeachBot` (`BBot` where the name runs long), and a base (`Travel`, `Objective`) keeps its name; neither body names an action's file (each names `intention`, as it makes its enlistment, and the bot class `doctrine`), and the war (`battle_brawlers`) names only `doctrine` and `intention` (`tests/aiwar_soldier_folder_test.lua`). `dev.reload` of any file of it reloads every one loaded (`docs/aiwar-soldier-entities-plan.md` §4.3) |
| `<gamemode>/entities/nextbots/`, an addon's `lua/nextbots/` | NextBot2's player classes: each a bot's input controller, the `BOT` table its file fills, not an entity. Server-side only: clients simulate no bot's input controller, so `nextbot2.player` and its parts load on the server and NextBot2 sends nothing of a class (one that draws something on clients sends its own files from its `init.lua`). A class is a file `<class>.lua` or a folder whose `init.lua` the server runs (a folder without one is refused). `nextbot2.player.LoadFolders` loads every root on the server at `Initialize` by a folder scan: the one exception to "never a folder scan", kept for GMod's own entity convention (`tests/nextbot2_player_folders_test.lua`). Each bot has its own input controller instance, and every input controller method takes the player as `me`. `dev.reload` reloads a class (its `nextbot` kind). Wetsands' is `player_beachbot/`, the AI war's bot, a folder of `init.lua` and the four files it includes by hand: its half of the soldier port (`sv_port.lua`, whose class is `BOT.warPort`, one table kept across a reload of the class and filled again in place, so a live bot's port takes the new methods at once) and what `sv_walk.lua`, `sv_legs.lua` and `sv_threats.lua` add to it. The folder loads on every map, so no file of it requires a `battle_brawlers.*` or `includes.<name>.*` model as it loads (`BOT.WarModels`, on first use). The class makes and ends its own enlistment as the war director enlists it (`CreateEnlistment(me, director, team, member)`: its port, `CreateSoldierPort`, its directed intention, its legs; `EndEnlistment`), as `npc_nextsoldier` does its (`ENT:CreateEnlistment(director, team, member)`, which `npc_ctfbot` and `npc_civilian` inherit), and arms itself (`EquipKit`): `battle_brawlers/` holds no per-soldier file (`tests/aiwar_bot_class_test.lua`, `docs/aiwar-soldier-entities-plan.md` §4.4) |
| `addons/sandcastle/sandcastle.fgd` | Hammer's FGD for the gamemode's own entities (`info_room`, `ent_room_alarm`) and the TF2 classes it implements that GMod's FGDs lack, loaded after `garrysmod.fgd`; `tests/fgd_sandcastle_test.lua` holds each class's keyvalues, inputs and outputs to what its Lua reads and fires |
| `addons/teamtint/` | Team Tint, its own addon: RED/BLU NPCs in TF2's shading, a tuning tool and debug views; pure modules in `lua/includes/modules/`, textures baked by `.workbench/bin/teamtint_bake.py` (`docs/team-theming-plan.md`) |
| `addons/ulx_luadev/` | ULX luadev, its own repository ([moonexpr/ulx_luadev](https://github.com/moonexpr/ulx_luadev)) checked out here, ignored by this one (commit and push it there); `tests/server_luadev*_test.lua` need the checkout. ULX variants of luadev's chat commands (`!l`, `!ls`, `!lm`, `!print`...) and of its console-only features (`!lfile`, `!lent`, `!lwep`, `!leffect`, `!lwatch`, `!lunwatch`, `!lcopy`, `!lspawn`); a run on the server tells its caller in chat and with a sound cue, tuned by each caller's `cl_luadev_output_*` preferences; `!print` of easylua's relative names (`this`, `we`, `there`, `trace`...) draws them for the caller a moment (`ULXLuaDevDescribe` adds lines, NextSoldier's stacks from the workbench); its library in `lua/includes/modules/` (`luadev_output`, `luadev_overlay`) |
| `addons/model_viewer/` | Model Viewer, its own addon: a client's window on a model, to click through its acts and watch each animation (`cl_model_viewer <model>`, a model's right-click menu in the spawn menu, the C menu's icon); its values in `lua/includes/modules/model_viewer_catalog.lua` |
| `tests/*_test.lua` | LuaJIT tests, `tests/harness.lua`; `tests/foundation_layers_test.lua` guards foundation's layers |
| `native/` | `ws_profile`, the sampling profiler, a Rust binary module. The other binary modules are their addons' `native/`, each a drop-in that a server's `require` installs over the globals its Lua twins publish: foundation's (`addons/foundation/native`: its structures and algorithms, one crate, naming no Source SDK value) and NextSoldier's, whose soldier crate (`addons/nextsoldier/native/nextsoldier`) holds `vendor/source-sdk-2013`, the raw Source SDK headers its build reads Source's values from as `source::<header>::<name>` (`docs/native-foundation-plan.md`) |
| `docs/` | Design notes; `docs/research/foundation-admission-rule.md` decides what belongs in foundation |
| `.workbench/bin/` | Project tools, each listed with its first line in `.workbench/README.md` (written by `dt devtools/index`; `test_devtools_index.py` fails while it is stale or a tool has no line); `.workbench/experiments/<name>/` the benches and trials, each with its question; `.workbench/artifacts/` generated output. The dedicated server's tools (srcds, RCON, luadev, Watch, the gmod MCP) are the gmod plugin's, in claude-config2's `plugins/gmod`, run as `dt gmod/...`; a tool here that imports them imports `gmod_plugin` first |
| `.workbench/gmod.toml` | What this repo's dedicated server runs, for the gmod plugin: the gamemode, its launcher (`[server]`: hostname, map, slots, address, port, an `exec` cfg, and `[server.convars]` on the command line, where `sandcastle_dev 1` has `addons/sandcastle_dev`'s autorun load `DEBUG`, the hot swap and the dev workbench), the legacy addons and persisted data linked into its root, Workshop items and maps, native modules, TF2's sound scripts |
| `.workbench/docker/` | `native-linux`: the image that builds the binary modules for Linux (`native_linux.py`); the Linux server's own image is the plugin's |

**What Sandcastle is for** (the operator, 2026-12-22): a gameplay successor to Sandbox, in which
players enjoy a game of Team Fortress 2, Counter-Strike: Source, later Left 4 Dead 2, and which
commutes between Sandbox and Gameplay mode (`sandcastle_gameplay`), so gameplay elements
reconfigured in Sandbox are playtested at once in Gameplay. Wetsands is our own game on
Sandcastle's components, always in Gameplay mode, and is to add nothing but `battle_brawlers`:
what else it holds moves up. A tenant is a gameplay scenario, not the game it came from: payload sits beside
Mann vs. Machine and bomb defusal, each with its own seam ("Sandcastle is kind of a Super Smash
Bros of the Source Engine, many worlds coming together to experience the gameplay housed in one
universe": the games supply the cast and the stages, the scenarios are the peers). A game, a map entity and an editor reshape play through one surface,
`round_manager` and `game_manager` (restart the round, add a point, add time, an announcer's line,
a player bot), listed with what it lacks in `docs/sandcastle-game-utilities.md`; new game code is
written against it, and a utility a game needs is added there, never reached for inside a
gameplay-unit part.

**Entities first** (the operator, 2026-12-22: "the mission of our retirement is to actually use
the technology Source Engine and Garry's Mod already provides to us in what I am calling
appropriate. Putting entities first, emphasizing the input/output system, and limiting our
footprint on the global table for strategically chosen components"). Rules live in the entity
that owns them; a part tells an entity by its inputs (`ent:Input ("Name", activator, caller)`,
answered in the class's `AcceptInput`, its handler named `Handle<What>`) or a method, and an
entity tells a part by calling it. No new `hook.Add` in a file under `entities/` or in a
gameplay-unit part, no new `hook.Run` event for an entity to listen to ("it fills up an already
crowded hook table, we have other methods of communication for entities"), and no new global
without a reason written beside it.

**Wetsands is "sand", never "ws"** (the operator, 2026-12-18: "please dont use ws for wetsands
anymore, use sand instead"; its scope, chosen the same day: new names and prose only). A name
written from now on (a hook, timer, net message, file, console variable, test, doc, commit) says
`sand`/`SAND`; the existing `WS` global and `ws_` names change only as their code moves up or is
rewritten, never by a mass rename.

Sandcastle's messages between server and clients are `net2`'s, and its
events `game_events`', built on it (`docs/net2.md`): no kinds, a name made
up where it is used, names beginning `net2_` the library's own.
Wetsands' game events (`WS.Events`: v1's registry, carried on net2 by
`sh_events.lua`, `docs/game-events.md`, its definitions in net2's registries,
which compare a client's copy with the server's) are namespaced by kind, and
the registry refuses any other name: `system_` for the gamemode core's own
(`system_client_ready`, `system_transaction_settled`,
`system_server_convars`), a contract within a major release, so kept as few
as possible; `game_` for every other.

Check the systems a change touches, never all of them:
`.workbench/bin/check/check_lua.sh --changed` runs the groups of the suites your
changes touch, `check_lua.sh GROUP...` named ones (`--list` shows the
groups: foundation, games, nextsoldier, navgenplus, vfs, war, rounds, features, ws, addons,
tooling). Each compiles its group's files and runs its tests in both passes
(Lua, then native twins). `tests/suites.lua` assigns every test to exactly
one group and every source file to one (`tests/suites_test.lua`); a new
test goes in its system's group. A change to a lower layer's interface
(foundation, games, nextsoldier) also runs the groups above it that use
what changed. The whole suite (`check_lua.sh all`) is the operator's: the
project's hook (`.workbench/bin/check/check_lua_gate.py`) refuses it to an agent
unless the operator asks, with `CHECK_LUA_ALL=1`.

## The live server: gmod MCP and the dev workbench

Test a change on the running dev server, and find your way around the code
by asking it, through the `gmod` MCP (the gmod plugin's, tools
`mcp__plugin_gmod_gmod__*`; `dt gmod/mcp TOOL name=value` from a shell) and the dev
workbench (`addons/sandcastle_dev`): load the change with
`dev.reload({ files = { ... } })`, never a restart, then check it as
returned data. The steps, the navigation tricks and the indexed dev library
(every function and console command) are the rule
`.claude/rules/live-server.md`, which `tests/dev_library_index_test.lua`
holds to the workbench's code.

To keep the server on one map while you work (the map rotation moves it
on when a round's win conditions or the time limit are met), turn them off
over RCON: `mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0`, or
`exec gameplay_no_change` (the dev server's own `garrysmod/cfg/`;
`exec gameplay_extended_rounds` sets longer limits instead). Each map sets
them again as it loads (`sandcastle_defaults.cfg`, the rounds feature), so
set them again after any `changelevel`, and a `changelevel` puts the
rotation back: the MCP's `change_map` with `after="mp_timelimit 0;
mp_winlimit 0; mp_maxrounds 0"` does both. Others share the dev server: the
status line ending every MCP answer says which map is up, and `servers` who
is on which instance.

## History search

The commit messages and `docs/` hold why the code is the way it is. Before
acting on an instruction that changes existing behaviour, write the one or two
questions it implies, in the project's words ("what decides whether a soldier
walks or runs?"), and search each:

    dt rag/history search "QUESTION"

Show the questions and what they turned up in a line or two, so the operator
can correct a question. Search always returns its best eight and has no score
for "nothing found": judge relevance from the snippets, and say so when nothing
bears on the task. Before editing a file, `dt rag/history files PATH` lists the
commits that touched it. Skip both for work with no history behind it (a new
asset, a config value).

Searches are logged to `.workbench/artifacts/rag/questions.jsonl`; a question
that found what mattered, or one the operator corrected, becomes a case in
`.workbench/rag/eval.jsonl` (`dt rag/history eval`).

## Lua style

Write Lua by the `glua-style` skill (`.claude/skills/glua-style/`): its
naming, GLua practices, comments and realms. Its layout gives way to
notcake's, from [gcompute](https://github.com/notcake/gcompute) and
[glib](https://github.com/notcake/glib), which
`.workbench/bin/check/lua_format.py` writes:

- Tabs indent, one per open block or bracket, counted from the line that
  opened it: `hook.Add ("Think", "id", function ()` indents its body once.
- A space between a callee and its parentheses, and before an index, in
  calls and definitions alike: `self:Foo (x)`, `function self:Init ()`,
  `foo ()`, `self.Map [key]`. No space inside `()` or `[]`.
- Tables padded on one line, `{ a, b }`, and `{}` empty. A multiline table
  opens on a line of its own, its last element without a comma, its `)`
  on a line of its own:

      GLib.Enum (
          {
              Local  = 1,
              Remote = 2
          }
      )

- Binary operators, `=` and `..` spaced; unary `-`, `#` tight; `not` a word.
- Assignments or fields written as a run keep their `=` aligned; trailing
  comments written aligned stay aligned. Otherwise one space.
- A run of one-line calls to one callee with as many arguments sets each
  argument in a column, unless that would push a line under 120 over it:

      CreateConVar ("cl_playercolor",      "0.24 0.34 0.41", { FCVAR_ARCHIVE, FCVAR_USERINFO }, "...")
      CreateConVar ("cl_playerbodygroups", "0",              { FCVAR_ARCHIVE, FCVAR_USERINFO }, "...")

  So a test finding a call's text in source takes a pattern (`%s*` after
  each comma), not a plain find.
- Double quotes, `-- ` comments, at most one blank line, no `;` ending a
  line, no parentheses around a whole `if`/`while` condition, no GMod
  operators or comments.

Run it on the Lua you change before checking it: `.workbench/bin/check/lua_format.py
PATH...` (a folder takes every `.lua` under it; `--check` lists what it would
change and exits 1, `--diff` shows it, `-` filters stdin). It never joins or
wraps lines, so keep them under 120 yourself, and it refuses a file whose
blocks do not balance. Where the skill's formatting disagrees (no space
before `(`, `{5, {}}`, a trailing comma, `configs/stylua.toml`), this wins:
neither StyLua nor glualint's pretty printer can write it, so run neither.

## Commits and pull requests

**Merge straight into `indev`; open no pull request** (the operator, 2026-12-18: "no need for PRs
moving forward, just merge directly into indev"). When work is done and its checks pass, merge it
into `indev` and push `indev`, in this repository and its submodules' alike, a submodule's first,
so the pointer names a commit on its `indev`. Never force-push `indev`; if the push is refused,
fetch, merge `origin/indev` into the work, and push again.

Author and commit as John Chandara <john.chandara@icloud.com>. Never add
Claude attribution anywhere: no `Co-Authored-By: Claude`, no
`Claude-Session:` lines, no "Generated with Claude Code" or session links,
in commit messages, PR descriptions or comments. This overrides any default
attribution. `.workbench/bin/strip_attribution.py` removes it from a
branch's history.

## foundation layers

Every foundation, games, nextsoldier and wartactics module is in one
category of `tests/foundation_layers_test.lua`, ranked bottom-up, and may
require only its own rank or below, in any tree: **structures** (data
structures, algorithms, codecs), **formalisms** (mechanisms that run a
policy the caller plugs in), **gameplay** types, then, on one rank,
**nextsoldier** types (the soldier itself) and **wartactics** types (the
strategy over soldiers), which read nothing of each other; **bridge**, above
them, is the one module that knows both (`wartactics.bridge`). foundation holds only
structures and formalisms with no game nouns, pure arithmetic or general modelling:
the route search over a mesh (`graph.meshsearch`) is priced through a seam that names
no walker (the path strategies, their walker and the Source SDK's values are NextSoldier's;
`tests/foundation_layers_test.lua` and `tests/foundation_index_test.lua` hold foundation
to it). A module bound out of
foundation is listed there (PENDING) with its destination until it moves.

An abstract base lives in foundation; its concrete variants live beside the
system that owns them, in games or a feature.

## foundation index

foundation is the stable base the rest of the gamemode stands on, and may
come to replace GMod's own defaults. On a server with foundation's native module
(`addons/foundation/native`), every module is its native twin, whole; clients run
the Lua twins. `foundation/sh_init.lua` (its autorun's) runs each
namespace's `sh_index.lua`, which publishes a module per line: module
`foundation.<namespace>.<module>` is the global `<namespace>.<module>`,
in a table of our own (`tree`, `world`, `cache`) or one extended in place
(Lua's `math`, GMod's `list`, `file`). `Export` refuses a key already
taken; taking over a GMod or Lua default is a `Replace` line
(`foundation.core.namespace`). Modules and indexes are listed by hand,
never by a loop or a folder scan (`tests/foundation_index_test.lua`).
Code reads a published module by its global, bound to a local at the top
of the file: `local Geometry = math.geometry`, never
`require("foundation.math.geometry")`. `require` (`WS.require`, the harness's
`T.require`) is for what has no global: a module's own parts, features' and
glue modules (stored directly under `includes/`). The rule holds for the game's code, the tests and the
tools alike: only the loader, the indexes and the test harness require a
published module by name (`tests/foundation_index_test.lua`).
foundation's namespaces load in `foundation/sh_init.lua` after every namespace
their modules read. The harness publishes the globals before any test, as
the game does.
Tests are `tests/<namespace>_<module>_test.lua`.

### core: classes, interfaces, namespaces

| Module | API |
|---|---|
| `core.class` | `Extend(parent, fields)` (a subclass carries its parent's metamethods and `__index` function), `New(class, fields)`, `IsA(value, class)`, `Guard(class, check)` (refuses new keys on subclasses and their instances), `Construct(class, ...)` (each own `Init`, base first), `Destroy(instance, ...)` (each own `Destroy`, derived first) |
| `core.port` | `New(name, methods)` → an interface: `Check(value)`, `Facade(value)`, `Methods`, `Name`; `Is(value)` |
| `core.constants` | `New(name, constants)` → a `ConstantSet`: upper-case names read as fields at plain-table speed; an unknown name read, or a new one set, is refused naming the set; `set(token)` parses a name from outside (or nil; `Has`); `pairs` gives only the constants; `Names` (sorted), `tostring`/`Name`, `__len`. Values may repeat (layout sizes, colours) |
| `core.enum` | `New(name, first, names)` → an `Enum` (a `ConstantSet`) numbering names from `first`: `enum[value]` → its name (`NameOf`), `enum(token)` parses a value or a name (or nil; `Valid`), `Check`, `tostring` → "0 Default, 1 Electro" for a convar's help (`Describe`), `First`, `Last`, `Count` (`__len`), `Names` (value order) |
| `core.namespace` | What an index runs: `Namespace(globals, name)` (the global table, made if absent), `Export(ns, key, value)` (refuses a key something else holds), `Replace(ns, key, value)` (takes a default over on purpose), `Twin(ns, key, lua)` (the native twin a binary put there, only whole), `Defer(ns, key, load)` (loaded on first read), `Environment(globals, require)`. A key once set is the namespace's own, so a reload sets it again |

### list: lists, queues, slots

| Module | API |
|---|---|
| `list.queue` | `New()` → double-ended queue: `PushBack`, `PushFront`, `PopFront`, `PopBack`, `Front`, `Back`, `Size`, `Values` |
| `list.ring` | `New(capacity)` → the last values pushed: `Push`, `Size`, `Ordered` (oldest first), `Newest` (a table pushed is given back, to change in place) |
| `list.slots` | `New()` → whole-number slots for arrays kept by slot: `pool()` (`Alloc`; a freed one first), `Free` (refuses one not in use), `InUse`, `Size` (`__len`), `High`, `Clear`, `tostring` |
| `list.chain` | `New()` → slots in an order, linked by two arrays: `PushFront`, `PushBack`, `Unlink`, `MoveFront`, `Front`, `Back`, `After`, `Before`, `Has`, `for slot in chain()` (`Ordered`), `Size` (`__len`), `Clear`, `tostring` |
| `list.select` | Which item a score or an order picks; lower is better and a tie goes to the earlier item: `Lowest(list, score[, keep])` and `Highest` → item, score, place; `Nearest(list, from[, position[, keep]])` → item, distance, place; `TopK(list, k, before)` (the first k in order, n log k); `Order(list, before)` (places, stable); `Ranks(list, before)` (from 1) |
| `list.window` | `New(span)` → numbers added with their time, summed over the last `span` seconds: `Add(at, value)` (in time order), `Sum(now)`, `Count(now)` (an entry exactly `span` old counts; older ones let go), `Size`, `Clear`; the sum is kept running |
| `list.schedule` | `New(clock)` → cooperative tasks in a time slice: `Spawn(fn, ...)`, `Run(seconds)`, `CheckYield` (in a task: yield once the slice is spent), `Yield`, `Wait(ready)` (park until ready), `Limit(task, countdown, onExpire)` (a task unfinished when its countdown elapses is ended at its next turn and onExpire told), `Count`. `WS.Transactions` is each realm's, run every tick |
| `list.calendar` | `New(clock, timer)` → recurring jobs run a budget at a time (`clock` the time they are due by, `timer` what they spend): `System(name, weight)`, `Every(system, period, fn[, at])` → a job (`fn(job, now)` returns nil: a period after it was due, missed periods skipped; seconds: due that long after now; false: leaves), `Wake(job[, at])` (sooner only), `Cancel`, `Run(seconds[, count])` → jobs run (the system with a job due and the lowest standing, spent over weight, first; within it the earliest due), `Report([reset])` → by system `{ weight, jobs, runs, spent, late, lateMax, behind }`, `Job(job)`, `Size` (`__len`) |

### tree

| Module | API |
|---|---|
| `tree.heap` | `Heap()` (`New`) → values keyed by numbers: `Push(key, value)`, `Pop`/`Peek` → value, key (lowest key first, ties in push order), `Size`, `Clear` |
| `tree.avl` | `Avl()` (`New`) → ordered map of number keys on an AVL tree: `Insert`, `Get`, `Remove`, `Min`, `Max`, `Floor`, `Ceiling`, `Pairs` (in order), `Size`, `Height` |

### world: lookups (beside games' world I/O)

| Module | API |
|---|---|
| `world.pairmap` | `New()` → values by an ordered pair of whole numbers (0..`MAX_KEY`, a link's two area ids) under one number a pair, no key built: `Get(a, b)` (unchecked, for hot paths), `Set(a, b, value)` (nil removes; refuses a bad key), `Size`, `Clear`; `Unordered()` → the same where (a, b) and (b, a) are one pair |
| `world.bucket` | `New(capacity, seconds, now)` → a token bucket, full at `now`, refilled at `capacity` per `seconds`: `Take(now)` (spends one or is refused; a refusal spends nothing), `Tokens(now)`. Time is the caller's and does not go back. The events' rate limits (`games.system.events`) are one per sender and event |
| `world.lease` | `New()` → keys held by one holder for a term: `Holder`, `FreeFor`, `Take`, `Release`, `ReleaseAll` |
| `world.grid` | `New(size)` → spatial hash on number keys: `Put`, `PutBox`, `Near` (3×3 cells), `Buckets`; `Thin(points, size)` keeps one point per cube; `Spread(items, spacing[, limit[, position]])` keeps each item, in order, not within `spacing` (3D) of one already kept; `Isolated(...)` the same but against every earlier item, kept or not (TF2's SelectSeparatedShuffleSet) |
| `world.sets` | `Named(name, members)` → a named set, a closed vocabulary parsed once: `Has`, `Check` (an unknown member is our bug, blamed on the caller), `Match` (case-free prefix), `Members`, `Name`. Plain `value → true` sets: `Of`, `Copy`, `Union`, `Intersect`, `Subtract`, `Count`, `Sorted` |

### cache

| Module | API |
|---|---|
| `cache.base` | Base class (`core.class`) of the caches, on slots and a chain; alone, first in first out. `New{ capacity, release(key, value, reason) }` → `cache[key]` (`Get`; a key named like a method needs `Get`), `cache[key] = v` (`Put`; nil: `Remove`), `for key, value in cache()` (newest first; `Keys`), `tostring`, `Size` (`__len`), `Peek`, `Take` (ownership to the caller, unreleased), `Clear`; `Class.Destroy(cache)`. Each value leaving is released once: `EVICTED`, `EXPIRED`, `REPLACED`, `REMOVED`, `CLEARED`, `DESTROYED`. Subclasses fill `Touch`, `Rewrite`, `Admitting`, `Admitted`, `Stale`, `Dropped`, their fields in `State(cache)` |
| `cache.lru` | `New{ capacity, release }` → a cache evicting the least recently used (reads and writes are uses, `Peek` is not) |
| `cache.expiring` | `New{ clock, term, release }` → a cache whose entries last `term` seconds from their last write: `Prune`; reads and walks skip the expired |
| `cache.memo` | `New{ [capacity], release }` → a cache of computed values: `Fetch(key, stamp, compute)` recomputes when the stamp changes |

### graph

| Module | API |
|---|---|
| `graph.search` | `Flood(starts, neighbors, admit, limit[, stop])` → reached, cut; `Components(nodes, neighbors)` → node → group number; `Distances(starts, edges, limit)` → node → cheapest walk from the nearest start (Dijkstra; `edges(node)` → `{ node, cost }`s) |
| `graph.paths` | Weighted directed graphs and the paths across them, native only (the Lua twin a `TODO(Claude)` stub that refuses; its tests run in the native pass): `New(count)` → nodes 1..n, `Step(from, to, cost)` one way, `Nodes` (`__len`); `Tree(starts)` → the shortest-path walk (ties to the earlier start, then push): `Path`, `Distance`, `Distances`, `Parents`, `Branches(floor)` → `{ children, weight, roots }`, `Forks(floor, share)`; `Alternatives(starts, target, k, detour, penalty)` (the penalty method), `Near(reach)`, `Cover(tree, floor, share[, reach])` (maximum coverage by paths along the tree). The incursion's (`docs/incursion-native-plan.md`) |
| `graph.pathfinder` | NavAreaBuildPath's A* over a graph port (`Neighbors`, `Cost`, `Estimate`): `New(graph, start, goal[, maxExpanded])` → a search (`status`, `expanded`, `maxExpanded`, `start`, `goal`, `closest`, `parent`, `Step(budget)`, `Route([last])`, `CostSoFar(node)`), `Find`; `RUNNING`, `FOUND`, `FAILED`, `MAX_EXPANDED`, `NAN_COST`. `graph.meshsearch`'s searches answer as its search does; no NPC's routes are searched by it (a soldier's are NextBot2's, by the engine's search) |
| `graph.meshsearch` | Route searches on a mesh snapshot (areas, and the links between them, each crossed one of `TRAVERSE_TYPES` ways: a side, a ladder up or down, a jump, an elevator), priced by a pricer the caller gives (the search names no walker and no game; what priced it for the game, the path strategies, the walker, spawn rooms and the attribute bits' meaning, is NextSoldier's, `nextsoldier.locomotion`); the Lua twin the oracle and what runs without the binary (`src/meshsearch/`, `docs/native-foundation-plan.md`): `Mesh()` (`Area`, `Link`, `Ladder`, `Seal`), `New(mesh, pricer, start, goal, goalPos, maxExpanded[, told[, rules[, ends]]])` → `graph.pathfinder`'s search; told: closed areas, uncrossable links, marks (a whole number an area, its meaning the pricer's), estimates, parts, or a held `Told` of the mesh (read no table a search); rules (`traversable`, `crossable`, `mark`) asked once an area or link. A pricer is called with a step (`traversable`, `mark`, `attributes`, `distance`, `rise`, `soFar`, `areaId`, `ladder`) and answers its total cost or `IMPASSABLE`: a function in the Lua twin; natively a handle, called the same way, which the search prices by link by link with no Lua (a function is refused): `LengthPricer(limits)` (a step's distance within the limits), or one another binary registered through foundation's pricers (`FoundationMeshPricers001` in the registry, `src/meshsearch/pricer.rs`: NextSoldier's walker). `Distances(mesh, starts, limit, limits[, told])`: graph.search's walks on the mesh (walkable rises, `told.uncrossable`); `IsWalkable(rise, limits)` (up less than the jump, down no further than the death drop), `NO_MARK`. `Told(mesh, told)` → what a team's computations know, held; `Calculator(known, pricer)` → the cost `Path:Compute` takes, the pricer's price over a Told (the engine asked only area ids, the cost so far and a ladder's length) |

### math, in Lua's math table

| Module | API |
|---|---|
| `math.geometry` | On `{ x, y, z }` points (missing z is 0): `Distance`, `Distance2D` (across the ground), `Toward`, `Add`, `Sub`, `Scale`, `Dot`, `Cross`, `Length`, `Normalize` (nil for the zero vector), `DistanceSquared`; across the ground, height left out of the direction and a point's own z kept: `Normalize2D`, `Left2D`, `Offset2D(p, from, along, across)` (p moved away from `from` and to the left of that way), `ClosestOnSegment(p, a, b)`, `Polar(center, radius, angle)`, `Circle(center, radius, count, start)`; points to look toward: `Sphere(center, radius, count)` (spread over it, a Fibonacci lattice, top down), `Frustum(eye, forward, hfov, vfov, range, cols, rows)` (a view's far plane, top row first, radians) |
| `math.scalar` | `Clamp(value, low, high)` (an empty range is the caller's mistake), `Saturate(value)` (0..1), `Lerp(a, b, t)` (t unheld), `InverseLerp(a, b, value)` and `Remap(value, a, b, c, d)` (held to the span; a span with no length is the caller's mistake) |
| `math.interval` | Ranges [low, high] of one number line: `Overlaps(alo, ahi, blo, bhi)` (touching counts), `Intersect(...)` → low, high (low above high when apart) |
| `math.box` | Axis-aligned boxes by their corners (missing z is 0): `Overlaps(aMins, aMaxs, bMins, bMaxs)`, `Contains(mins, maxs, p)`, `Extent(points)` → mins, maxs (nil for none), `LongestAxis2D(mins, maxs)` → "x" or "y"; a hull's bounds: `Centered(size)` (a cube about a point), `Standing(width, height)` (a body on its feet) |
| `math.choice` | Shuffling and drawing with a random source the caller gives, `randomInt(low, high)`: `Shuffle(list, randomInt)` (a new list; the last place swaps with a draw from those before it), `Draw(list, count, randomInt)` (up to `count` drawn without replacement, the last filling the place of the one drawn); a source answering outside the range is refused |
| `math.stats` | `Mean(list)`, `Percentile(list, p)` (nearest rank) |
| `math.weighted` | `PickWeighted(items, weight, r)`, `r` drawn by the caller |
| `math.polynomial` | Coefficients from the constant up: `Evaluate`, `Derivative`, `Roots` (real, ascending, up to a cubic) |
| `math.matrix` | `New(rows)`, `Identity(n)` → `Rows`, `Cols`, `Get`, `Transpose`, `Multiply`, `Determinant`, `Inverse` (nil if singular), `Solve(b)` |
| `math.polyline` | `New(points)` → a path measured along its length: `Length`, `Leg`, `PointAt`, `Offset`, `DistanceOf` |
| `math.curve` | A map from t in [0, 1] to points, t held to its ends: `New(at)` → `At(t)`, `Length([pieces])`; the shapes a walker is moved along: `Arc(from, lip, clearance, over)` (onto a ledge: up first, across after halfway), `Vault(from, top, land, clearance, over, rise, cross)` (over an obstacle onto the floor beyond) |
| `math.trajectory` | A body's flight under constant gravity: `Flight(from, to, speed, launch, gravity)` → `{ duration, across, up }` (the least upward speed; nil where it falls short), `New(from, to, flight, gravity)` → a `math.curve`, `Reach(speed, launch, gravity, rise)` (nil above its apex) |

### file and encoding: binary values and text formats

| Module | API |
|---|---|
| `file.buffer` | Values as bytes, written and read back. Writers: `Byte`, `Int16`, `Int32`, `Float32` (little-endian, IEEE 754), `Varint` (ULEB128), `String` (varint length + bytes), `Utf8(code)`, `Crc32(s)`; `Writer()` gathers them (`Bytes`, `Size`). `Reader(data)` → `Byte`, `Int16`, `UInt16`, `Int32`, `Float32`, `Varint`, `String`, `Consumed` |
| `encoding.gma` | GMod's addon archive: `Write(name, files)` → bytes (`files`: `{ path, data }`s), `Read(bytes)` → `{ name, files }` |
| `encoding.cursor` | `New(text)` → a parser's position: `Literal(s[, ignoreCase])`, `Pattern`, `Peek`, `Whitespace`, `Save`/`Restore`/`Commit`, `Position`, `AtEnd`, `Rest` |
| `encoding.utf16` | `Decode(raw)`: UTF-16LE → UTF-8 |
| `encoding.keyvalues` | Valve KeyValues: `Read(text, visit(path, key, value))`, each pair in order; `Tree(text)` → the text as a block, its entries `{ key, value, line }` in order, a value a string or a block (an empty block and two blocks of one key kept apart), or nil and why with its line |
| `encoding.consolecfg` | `Commands(text)`: cfg text → console commands, chained `;` refused |
| `encoding.cvarfile` | `Write(names, values)` → cfg text, a `name "value"` a line; `Read(text, names)` → name → value for only those names. Client settings saved in data/ (`WS.PersistClientConVars`) |

### generator, timer, analysis, and the root

| Module | API |
|---|---|
| `generator.state_machine` | Flat state machine: `Define(spec)` → `New(initial)`: `Transition`, `Enter`, `Think`, `Can`, `State`, `Is` |
| `generator.state_chart` | Hierarchical statechart, NextBot's Action/Behavior engine: `Chart{ name, port, events, queries, initial }` → `State(name)` (hooks `Init`, `InitialContainedAction`, `OnStart`, `Update`, `OnEnd`; results `Continue`, `ChangeTo`, `Done`, `Try*`; `QueryBelow`), `Owns`, `New(actor, states)` → a machine: `Update`, `Event`, `Query`, `Describe`, `Stack`, `Watch`, `Destroy`. `Chart`'s states are `Action`s, with NextBot's stacks: `SuspendFor`/`TrySuspendFor`, `OnSuspend`/`OnResume`, buried actions hearing events and queries after the one covering them; `Behavior`; NextBot's timers as `CountdownTimer`, `IntervalTimer`. `State` and `Root` are its base, without stacks; an engine with more extends them and `transitions` and makes charts with `ChartsOf{ state, root, lifecycle }` |
| `timer.countdown` | NextBot's CountdownTimer on a clock port (`Now()`): `New(clock)` → `Start(duration)`, `Reset`, `Invalidate`, `HasStarted`, `IsElapsed` (an unstarted one has), `GetElapsedTime`, `GetRemainingTime`, `GetCountdownDuration`. `generator.state_chart` hands it on as `CountdownTimer` |
| `timer.interval` | NextBot's IntervalTimer: `New(clock)` → `Start`, `Reset`, `Invalidate`, `HasStarted`, `GetElapsedTime` (`INTERVAL_UNSTARTED` when unstarted), `IsLessThen`, `IsGreaterThen`. `generator.state_chart` hands it on as `IntervalTimer` |
| `timer.cooldowns` | Named deadlines on a clock port: `New(clock)` → `Start(name, seconds)` (outright), `Extend(name, seconds)` (the later), `Active(name)` (until its deadline), `Until(name)` (its deadline or nil), `Clear(name)`; names are strings |
| `analysis.analytics` | Timers, counters, tick pressure, memory samples; clock and memory are ports |
| `analysis.memory` | `Measure(roots)` → estimated bytes per named root (each object once); `Format(report, rows)`. `ws_analytics_memory` runs it over the loaded foundation modules |
| `transaction` | Exchanges between user and system or between modules, settling once as committed (value), declined (a refusal: the caller's mistake) or failed (our bug). Refusals: `Refuse(kind, detail)`, `IsRefusal(err, kinds)`, `Message`, `Explain`, `Detail`. `New()` → `Commit`/`Decline`/`Fail`, `State`, `Value`, `Refusal`, `Error`, `OnSettle`, `Await(scheduler)` (in a task); `Run(fn, ...)`, `Spawn(scheduler, fn, ...)` with `fn(work, ...)` and `work:Undo(fn)` compensations; `All(list)`. A spawned transaction is a coroutine object: `tx:Within(countdown)` gives it a deadline, a started `timer.countdown`, and one unfinished when it elapses is ended at its next turn, its steps undone, and declined as `TIMED_OUT`; `tx:Remaining()`; its work yields (`work:Yield`, `CheckYield`, `Wait`, `WaitFor(countdown)`, `Await(tx)`, `Remaining`), so systems that need not run every tick (admin operations, the gamerules, the tactics engine, anti-cheat) run on `WS.SlowTransactions` with a `WS.Deadline(seconds)` and leave the tick to combat, pathfinding and feedback. The scheduler's `Limit(task, countdown, onExpire)` is what ends a task out of time. Wire: `Ledger()` (`Open`, `Settle`, `Expire`, `Count`), `Reply(tx[, kinds])`. Over the network: `WS.Events.Transact` (client) and `WS.Events.Serve` (server), events defined with `transaction = true` |
| `configstore` | Named whole-number values, each held to a range and guarded by what the caller names: `New(name)` → `Range(key, min, max, guard)`, `Switch(key, guard)`, `store[key]` (`Get`; read-only `min`, `max`, `guard`), `Has`, `for key, entry in store()` (key order; `Keys`), `Size` (`__len`), `tostring`, `Allowed(key, holds)`, `Parse(key, text)` → text or nil and why. The menus' settings are one (`ws.settings`, guards are privileges) |
| `nodegraph` | An HL2 AI node graph made from the nav mesh: picks nodes, proposes links, assigns zones, reads and writes `maps/graphs/<map>.ain`. Ground nodes and air nodes (`NODE_GROUND`, `NODE_AIR`), links walked or flown per hull (`CAP_MOVE_GROUND`, `CAP_MOVE_FLY`); the nodegraph feature lays air nodes over the ground ones for HL2's flyers. `PickNodes`, `Candidates`, `Bridges` break ties by index |

## games index

`gamemode/includes/<namespace>/<module>.lua` (or
`gamemode/includes/extensions/<namespace>/<module>.lua` for `list` and
`world`): the specialised code built on foundation. Its
logical module names still start with `games.` (not `game.`: GMod has a
`game` library, and `module(...)` builds a module's dotted path in the globals).
`shared_loader.lua` runs each namespace's `sh_init.lua`, which `Defer`s a
module a line: module `games.<namespace>.<module>` is the global
`<namespace>.<module>`, loaded the first time it is read, so a map pays only
for what it uses. A module's parts (`gameplay/rounds/state`) load through it
and are not published. A namespace may be foundation's (`list`,
`world`) or GMod's (`system`). games may require foundation,
never features or ws; a published foundation module never requires games;
`tests/foundation_layers_test.lua` ranks every tree. Tests are
`tests/games_<namespace>_<module>_test.lua`.

| Namespace | Modules |
|---|---|
| `system` | The gamemode core: `events` (the game event registry, `WS.Events`), `realms` (a file's realm by its name, what clients are sent), `permissions`, `play_mode`, `match` (what the game is running, `WS.Match`: `Subscribe(name, running)`, `Running()` → a transaction asking each subscriber in its own, a broken one reported and not running, `IsRunning(name)`), `idle`, `names` (bot players' names after Undertale, Deltarune, Steven Universe, TF2, L4D2, Stardew Valley and Code Lyoko: `FRANCHISES`, `BOT_NAMES`, `Pick(taken, randomInt)` → one no player has, or nil), `personalities` (each name's: `skills` spread over one budget, `SKILL_BUDGET` across `SKILLS` (reflexes, tracking, awareness, composure, evasion, teamwork), 0 to `SKILL_MAX`, `SKILL_EVEN` the difficulty's own and `LevelShift(points)` a point's shift of it, so none is the best player; `tempers`, `TEMPERS` (aggression, patience, independence, range, targeting, voice) from -`TEMPER_LIMIT` to `TEMPER_LIMIT`, neither end better; `NewProfile(skills, tempers)` (refused off budget or out of range), `ProfileFor(name)` (`EVEN_PROFILE` for a name with no character), `HasCharacter`, `CharacterNames`; `battle_brawlers.marksmanship`'s `MarksmanshipFor(level, skills)` and `SightFor(base, awareness)` read them) |
| `gameplay` | `rounds` (+ `state`, `timer`, `limits`; `rounds` and `timer` are Sandcastle's `round_rules` and `round_rules/timer`, read here by their old names), `teams`, `players` (TF2's conditions are Sandcastle's `conditions` library and Entity extension, its custom player attributes Sandcastle's `attributes` library and Player extension), `spawn`, `spectate`, `arrivals`, `loadout`, `economy`, `kill_credit`, `kill_icons`, `player_analytics`, `capture` (+ `area`, `master`, `point_timer`), `combat`'s 9 parts (required by name; its blast is Sandcastle's `util.TFExplosion`), `projectile` (+ 4 parts), `tactics`, `movement` (TF2's player movement, the standard), `standing` (which team is nearer to completing its objective), `handicap`, `capabilities`, `buildings` (what a support unit builds, the rules of `base_obj`'s `obj_sentrygun`, `obj_teleporter` and `obj_door`: health, construction, a sentry's target and turn, a teleporter's charge, who a door lets through), `wheel` (the Wheel of Fate's rules, `wheel_of_doom`'s model, the entity its world; Sandcastle's library `wheel/model`, read here by its old name), `fortune` (`halloween_fortune_teller`'s timeline) |
| `npc` | `nextbot` (the NextBot NPC system), `actor`, `combatant`, `targeting` |

| Module | API |
|---|---|
| `world.snapshot` | A model's state as plain data and back: `Spec{ name, skip, times, machines }`, `Take(model, spec, now[, refs])`, `Apply(model, snapshot, spec, now[, refs])`. Times kept as seconds from now, state_machine machines as their state (`Machine:Restore`), entities and other non-data through `refs` (`Encode`, `Decode`), weak tables as data; Apply writes raw and clears what the snapshot lacks. The models' `Snapshot`/`Restore` (the dev workbench's capture) |
| `world.io` | A map's entity lookups and output connections, through a world port |
| `world.trace` | Source's traces by shape over an engine port (`Hull`, `Line`, `Vector`, `mask`, `group`): `New(engine)` → `Cube(origin, size)`, `Player(origin, scale)`, `Sphere(origin, radius)` (rays, the nearest hit and all), `Frustum(origin, view)` (`view`: `forward`, `fov`, `vfov`, `range`, `cols`, `rows`), each then `(mask, group, filter)`; with no origin a preset, callable, whose `:Each(origins[, fn])` is a generator. `sh_traces.lua` publishes them as the globals `TraceCube`, `TracePlayer`, `TraceSphere`, `TraceFrustum` over `util` |
| `gameplay.tactics` | The tactics engine interface: `ENGINE` (a port), `Check(engine)` |
| `list.drawlist` | `New()` → draw callbacks named by dotted paths, run in order (by order, a tie by path): `Add(path, order, draw[, when])` (a path again replaces it), `HideElements(path)`/`ShowElements(path)` (the code's: a path hides all under it), `SetHidden(paths)` (the player's, apart), `Draw(...)`, `Entries()`; `ParseNames(text)`. The HUD's (`WS.HUD`, `cl_hud_hidden`) |

Rationale, what stays out of foundation's namespaces, and what to evaluate
next (native backing): `docs/foundation-core.md`. The split into
foundation and game: `docs/foundation-game-split-plan.md`.

## nextbot2 and nextsoldier index

`addons/nextsoldier/lua/`: two libraries in one addon beside the gamemode on
foundation, which run without the war's tactics engine (`docs/ns-split.md`,
issue #8). **NextBot2** (`lua/nextbot2/`, the globals `nextbot2.*`) is the
NextBot base: `base_nextbot2` and what it reads (the engine, components, host,
behaviour contract, actions, battery, vision, the walker's world, the
CLuaNextBotPlayer, the `nb2_*` debug layer, whose custom slots `GAME1`, the gamemode's, and
`ADDON1` to `ADDON3`, the addons', draw nothing until a library above claims one with a drawer and
a label `nb2_debug HELP` lists: `nextbot2.debug.model`'s `Claim (slot, holder, label, draw)`,
`IsVacant`, `FirstVacant (kind[, holder])`, `Release`), reading nothing of NextSoldier, so a
plain NextBot2 runs without it (`tests/nextbot2_stands_alone_test.lua`;
`addons/nextsoldier/docs/nextbot2-split-plan.md`). **NextSoldier**
(`lua/nextsoldier/`, `nextsoldier.*`) is the soldier on it: `base_nextsoldier`,
its gestures, weapons and response rules, NextLegs and the squad. Neither shares
structure with the gamemode: no `WS`, no `WS.require`, no `Defer`, no read of
games (`tests/addons_nextsoldier_test.lua` holds all of it). The addon's autorun
(`lua/autorun/nextsoldier.lua`) loads them on any gamemode, before it: foundation, then
`nextbot2/sh_init.lua` and `nextsoldier/sh_init.lua`, each loading every file by a line written
by hand: `LoadServer` for most, since clients simulate no bot's input controller, and `Load` (sent to
clients and run there) only for what a client's own files read: the hosts, gaze, noise,
`nextbot2.behavior`'s queries, the nb2_* view's model and wire, and NextSoldier's layer of it
(`nextsoldier.squad.overlay`, whose view `squad/cl_overlay.lua` only clients run), `action_registry` the
server's alone (`tests/nextbot2_client_files_test.lua`); then it installs GMod's own answers as their
host (`nextsoldier.host.DEFAULT`), which a mode replaces with its own as it loads (Wetsands'
`sh_nextsoldier_host.lua`), so a NextBot2 runs on plain Sandcastle too.
A file names its module (`module("nextbot2.world.doors")`), which builds its
table at that path. Natively, two binaries from one workspace (`native/`): `gmsv_nextbot2`
(the root crate, `nextbot2`) publishes `nextbot2.engine`, `nextbot2.body.attention`,
`nextbot2.locomotion.path_cost` and `player.CreateNextBot2`, and two versioned C interfaces in
Lua's registry (the `nextbot2_api` crate): `NextBot2Interface001`, the engine's, on a server it
binds, and `NextBot2PathPricers001`, the path pricers' registration, on every build;
`gmsv_nextsoldier` (`native/nextsoldier`, on `nextbot2_api` and foundation alone) registers
`TacticalMonitor`, `ScenarioMonitor` and `NextLegs` through the first and publishes their
constructors at `nextsoldier.engine`, and through the second `nextsoldier.engine.CreatePathWalker
(model)`: a strategy's `WalkerModel` read once (malformed: refused by the field's name) and registered
as a pricer, its handle a path spec's `pricer`, the walker NextBot2's to free, once; `CreateSearchWalker
(model)` registers the same walker (its own, `nb_locomotion::walker`) with foundation's pricers
(`FoundationMeshPricers001`), its handle `graph.meshsearch`'s pricer, foundation's to free, once. `nextbot2/sh_init.lua` requires the first, `nextsoldier/sh_init.lua` the
second (`addons/nextsoldier/docs/nextbot2-split-plan.md` §4, §8).
Its entities are folder entities: `base_nextbot2` (`lua/entities/base_nextbot2/`), a NextBot
base on the binary's engine (its root an action of ours, `ENT.Behavior`; no legs of its own, which a bot
equips itself with `engine.InsertGroup`; locomotion, vision, body, a battery), and `base_nextsoldier` on it, the soldier; and
`nextbot_cscanner` (`lua/entities/nextbot_cscanner/`: `shared.lua`, `init.lua`, and `behavior.lua`,
its actions: the `Scanner` family, whose responders `ShouldFollow`, `ShouldEvacuate` and
`ShouldAttack` each of `ScannerPatrol`, `ScannerFollow`, `ScannerAttack` and `ScannerEvacuate`
answers itself, under a `ScannerMonitor` that asks them and suspends for the most urgent), HL2's
city scanner on `base_nextbot2`, the test subject of NextBot2's aerial locomotion and routes:
its locomotion is NextBot2's flyer (`nextbot2.locomotion.flight`) by HL2's scanner's measures.
Jumping is
`base_nextbot2`'s (`Hop(p)`, `PerformVault(dir | plan)` and `PerformSprintJump(point | area)` command one,
the last two answering false and why where none can be made; a path's climbs, gaps and laid sprint jumps ask for
one when the class sets `ClimbLedges`/`SprintJumps`), so any class on it can. The actions an
engine runs are registered by name in `action_registry` (`lua/includes/modules/`, a global
as `player_manager` is: `Register(name, class, base)`, `Get`, `New`, `Exists`, `GetAll`,
`BaseOf`, `Pending`; `Responders(name, events)` the events and queries every action deriving
from name must answer, by a hook of a class in that family, beyond `nextbot2.behavior.EVENTS`
(the legs' `OnLegsHold`, `OnLegsRelease`), each file's list its own; `Unanswered`,
`Check([name])`: an action leaving one is refused as it is made, and by
`nextsoldier/sh_init.lua` at load), which `nextbot2.behavior.action`'s `Extend` goes through.
What a NextBot needs of the mode hosting it comes through `nextbot2.host`, and a
soldier's more through `nextsoldier.host`, which installs both;
the gamemode's host is `gamemode/sh_nextsoldier_host.lua`, its one place of
wiring. The gamemode may read both libraries' modules; never the reverse.
nextbot2 and nextsoldier may require foundation, never wartactics, features or
ws; nextbot2 never nextsoldier; neither foundation nor games requires them
(`tests/foundation_layers_test.lua`). Tests are `tests/nextbot2_<part>_test.lua`
and `tests/nextsoldier_<part>_test.lua`.

The modules the two libraries publish, a line each with the names it exports, are generated
from NextSoldier's reference by `.workbench/bin/check/nextsoldier_index.py`, which runs
`reference_tool.py --index` in the `addons/nextsoldier` checkout. The marker names the commit
`addons/nextsoldier` is pinned at, so the tool is run again after a bump, and its `--check` exits 1
while the block or the commit is stale. What each name does is on its page of the reference,
`addons/nextsoldier/docs/reference/`.

<!-- nextsoldier-index: begin 9a50803ce27031fdd3f0b1992d5b7ad62191e58f -->
```text
action_registry: ROOT, Register, Pending, Get, Responders, Unanswered, Check, New, Exists, BaseOf, GetAll
nav_notes: KINDS, FILTER_KEYS, AVOID_FACTOR, PREFER_FACTOR, FIND_RADIUS, New, Parted, FindAt, Iterator, Annotator
nextbot2: npc, Iterator
nextbot2.behavior: EVENTS, QUERIES, YES_NO_QUERIES, Responder
nextbot2.behavior.action: CONTINUE, CHANGE_TO, SUSPEND_FOR, DONE, SUSTAIN, RESULT_TRY, RESULT_IMPORTANT, RESULT_CRITICAL, ANSWER_NO, ANSWER_YES, ANSWER_UNDEFINED, INHERITED_HOOKS, Extend, Monitor, Passthrough, Registered, LEGS_HOLD, LEGS_RELEASE, HoldsLegs, DebugNpc, Paths, PathsOf, EngineBehavior, EngineBehaviorFor
nextbot2.behavior.battery: Enable, Enabled, New
nextbot2.behavior.intention: CHASE, AVOID, HOLD, MELEE, RANGED, Ranges, Stage, Attack
nextbot2.body.acts: HL2MP, TF2, PLAIN_HOLD, UNKNOWN, Moves, Slots, SlotOf, Name, PlainName, Names, ParsePrefix
nextbot2.body.area_exposure: NEAR_RANGE, VIEW_CONE, PRUNE_INTERVAL, CLEAR_RATE, CLEAR_MAX, New, ClearTime
nextbot2.body.attention: SIGNIFICANCE, New
nextbot2.body.gaze: YAW_LIMIT, PITCH_LIMIT, LOOK_RANGE, HINT_SECONDS, TURN_RATE, Toward, Goal, Step, Approach, Turn
nextbot2.body.melee_interval: INVALID, MAX_HIT_ANGLE, CLOSE_SHARE, New
nextbot2.body.noise: WALK_SPEED, RUN_SPEED, CROUCH_WALK_SPEED, CROUCH_RUN_SPEED, Played, Step, MIN_BOUNCE_SPEED, MAX_SAFE_FALL_SPEED, FATAL_FALL_SPEED, HARD_LANDING_SPEED, JUMP_LANDING_VOLUME, RAPPEL_SOUNDS, RAPPEL_RUN_EVERY, Landing, HardLanding, HIDDEN_HEARING, HearingRange, Hears
nextbot2.body.player_body: TURN_RATE, ARRIVE, STUCK_SPEED, STUCK_TIME, CROUCH_JUMP_TIME, BACKOFF_TIME, FIRE_CONE, MELEE_CONE, USE_INTERVAL, New, Turn, Hand, AngularRate, Pan, Aimed
nextbot2.body.sentences: UNKNOWN_GROUP, Parse, Draw
nextbot2.body.watching: New
nextbot2.components: BEHAVIOR, LOCOMOTION, BODY, VISION, NAMES, INTERFACES, Conforms, Parts
nextbot2.components.standins: BLIND, HEADLESS, Still, SPECS
nextbot2.contract: CORE, FIELDS
nextbot2.debug.model: PATH, COST, BEHAVIOR, LOOK_AT, VISION, NAV, MARKS, NOTES, GAME1, ADDON1, ADDON2, ADDON3, SLOTS, SLOT_KINDS, LAYERS, ALL_TOKEN, ALL_SHORTHAND, OFF_TOKEN, HELP_TOKEN, ParseLayers, LayerNames, DescribeLayers, Slots, NewSlots, Shared, Claim, IsVacant, FirstVacant, Release, Claims, Help, CommandHelp, NewFilter, ParseFilter, FilterMatches, DescribeFilter, ParseIndex, BotAt, BotNamed, SELECT_MIN_DOT, Pick, Subscription, NewSubscription, MARK_RECOVERED, MARK_HOP, MARK_SIDESTEP, MARK_REPATH, MARK_PASS, MARK_DETOUR, MARK_GAVE_UP, MARK_DOOR, MARK_CART, MARK_KINDS, MARK_SECONDS, MarkLabel, MarkLine, MarkAlpha, PathWatch, WatchesLookAt, WatchesVision, WatchesBehavior, FIELD_OF_VIEW, NOTICE_NEAR, CONE_LENGTH, SIGHTINGS_RADIUS, GetVisionCone, ConeEdges, CostRecorder, NewCostRecorder, INDEX_BITS, NO_SELECTION, LAYER_COUNT_BITS, POINT_COUNT_BITS, MOVE_BITS, AREA_COUNT_BITS, TOTAL_BITS, AREA_ID_BITS, NPC_COUNT_BITS, LINE_COUNT_BITS, ATTRIBUTE_COUNT_BITS, CORNER_COUNT_BITS, MAX_POINTS, MAX_NPCS, MAX_LINES, NET_BUDGET_BYTES, COST_AREA_BYTES, MAX_COST_AREAS, Decimate, COST_RAMP, IMPASSABLE_COLOR, CostRange, CostColor, SOURCE_ENGINE, SOURCE_ROUTE, SEGMENT_ON_GROUND, SEGMENT_DROP_DOWN, SEGMENT_CLIMB_UP, SEGMENT_JUMP_OVER_GAP, SEGMENT_LADDER_UP, SEGMENT_LADDER_DOWN, MOVE_GROUND, MOVE_DROP, MOVE_CLIMB, MOVE_JUMP, MOVE_LADDER, MOVE_NAMES, MOVE_COLORS, MoveOfSegment, IsVector, NewPathReport, PathLines, BEHAVIOR_LOG_SIZE, RESULT_NAMES, BehaviorLog, NewBehaviorLog, BehaviorLines, EMPTY_STACK, Obn, Tdbn, UNWATCHED, BehaviorReport, NAV_RADIUS, MAX_NAV_AREAS, NearestFirst, NavLabel, NOTES_RADIUS, MAX_NOTES, MAX_BRIEFED_AREAS, BRIEF_CLOSED, BRIEF_FACTOR, BRIEF_PARTS, NOTE_COLORS, BRIEF_COLORS, Annotations, NoteLabel, BriefLabel, DUMP_DIR, DumpPath, DumpDocument
nextbot2.debug.route_record: FORMAT, VERSION, New, Add, NewSearch, Area, Price, RouteOf, Finish, Write, Read, Replay, Matches
nextbot2.debug.subjects: SUBJECT, Of, Collect
nextbot2.debug.trace: COMPONENTS, STEP_CAP, RECENT, ANY, ParseSelection, Selects, DescribeSelection, PROBE_USAGE, ParseProbe, ParseComponents, ParseWatch, Matches, ParseStatePath, StackSteps, ObservedStep, Session, NewSession, REPORT_KEY, Report, ReportJson
nextbot2.engine: SetManualUpdate, Update, InsertGroup, EndGroup, GroupStack, GroupPush, GroupSpacing, Separation, SetupLook, LookWatch, LookClock, LookLines, Insert, SetupNextBot2, IsNextBot2, IsNextBotPlayer, Command, Event, End, Query, Stack, ShouldHurry, GetActionCount, DrainPanicPool, SetDefaultHooks, SetActionObserver, OverrideComponent, RestoreComponent, SetupVision, SetupBody, SetupFlight, NodeRoutes, SetFactions, SetCullByPVS, AddVisibleBody, RemoveVisibleBody, TraceLine, InPVS, OverriddenComponents, DispatchVInputs, StopDispatchingVInputs, SetBodyMeasures, VInputsReport, PathOutcome, VInputCmd, LettingGoOfLadder, SetButtonScale, ProbeResponder, ProbeQuery, ProbeComponent, ProbeComponentTally, ProbeComponentsRelease, DispatchVInputsPathRefused, PressFireButton, ReleaseFireButton, PressAltFireButton, ReleaseAltFireButton, PressMeleeButton, ReleaseMeleeButton, PressUseButton, ReleaseUseButton, PressReloadButton, ReleaseReloadButton, PressForwardButton, ReleaseForwardButton, PressBackwardButton, ReleaseBackwardButton, PressLeftButton, ReleaseLeftButton, PressRightButton, ReleaseRightButton, PressJumpButton, ReleaseJumpButton, PressCrouchButton, ReleaseCrouchButton, PressWalkButton, ReleaseWalkButton, refused, OverrideComponentRefused, ComputePath, PathStartRefused, ComputePathRefused, Travel, TravelRefused, FreePathClocks, Components, ComponentsRefused
nextbot2.extensions.pursuit: LEAD_MAX, FAIL_WAIT, FAIL_WAIT_MAX, SEARCH_SPAN, SEARCH_MIN, SEARCH_LINKS, GOAL_SNAP, AGE_JITTER, MODES, Mode, Lead, Away, FailWait, SearchBound, Decide, PATH_BUDGET, NewBudget, AgeScale, Direct
nextbot2.host: NEXTBOT, Install, current
nextbot2.locomotion.clearance: OfBody, RereadMesh, ForgetVerdicts
nextbot2.locomotion.flight: Routes, New
nextbot2.locomotion.move: CHASE, FOLLOW, PRECISE, DEFAULT_ROUTE, SUCCESS, FAILURE, FAIL_NO_PATH_EXISTS, FAIL_STUCK, Mover, Arrived
nextbot2.locomotion.path_cost: New, DirectRefused
nextbot2.locomotion.retreat_search: MESH, DANGER_RANGE, DANGER_WEIGHT, CLIMB_WEIGHT, PlanRetreat
nextbot2.locomotion.straight_walk: RADIUS, FOOTING_SPACING, FOOTING_MAX, Trivial, Footing
nextbot2.player: SERVICES, HOOK_ID, ROOT_CLASS, FOLDER, GAMEMODE_FOLDER, INIT, GLOBAL, LOADER, Register, IsRegistered, Get, Roots, LoadClass, LoadFolders, Of, InputController, Driven, Iterator, NextBots, Attach, Refresh, NO_SLOT, Refused, Create, Install, current, Locomotion, Body, Vision, COMPONENTS
nextbot2.player.commands: Parse, Hold
nextbot2.player.vinputcmd: DEGREES_PER_COUNT, SENSITIVITY, BUTTONS, Buttons, Has, Press, Release, New, With, Steer, Mouse, AnglesTo, Apply
nextbot2.vision: HEARING_RANGE, HEARING_AIM_REACH, HeardLookAt, Factions, Vision
nextbot2.world: CLIP_PLAYER, CLIP_NPC, ClipFor, BrushSweep
nextbot2.world.doors: TS_AT_TOP, TS_AT_BOTTOM, TS_GOING_UP, TS_GOING_DOWN, ANY, FLOOR_THICKNESS, FLOOR_WIDTH, IsFloor, SF_USE_OPENS, SF_NO_NPCS, SF_TOUCH_OPENS, TouchOpens, IsClosed, StaysShut, BlockedTeam, IsWall, Blocks, Changed, Opens
nextbot2.world.navmesh_port: MeshPort
nextbot2.world.portal: NORTH, EAST, SOUTH, WEST, MARGIN, ClosestPointInPortal, MiddleOfPortal, Past, INSET, Inside, Exit, Entry
nextbot2.world.travel: PORTS, New, AREA_REACH, Default
nextsoldier.behavior: METHODS, PORT
nextsoldier.behavior.ctfbot: TAUNT_SECONDS, Taunt, TendBuildings, DeliverFlag, FetchFlag, MONITORS, Choose, InitialAction
nextsoldier.behavior.danger: TIER, VERY_CLOSE, MEDIUM_RANGE, FAR_RANGE, VERY_FAR, PACK_RANGE, PACK_SIZE, HIT_GRACE, Rate, Worst, MoreDangerous, Available
nextsoldier.behavior.gib_behaviors: GAIT, PATROL_RADIUS, PATROL_REST, WANDER_RADIUS, WANDER_REST, EVACUATE_DISTANCE, EXIT_CLEARANCE, HIDE_APART, REST_RADIUS, STAY_CLOSE_RANGE, STAY_CLOSE_RADIUS, REGROUP_RANGE, REGROUP_NEAR, FALL_BACK_LINE, STAGE_REACH, STACK_PATIENCE, ENTER_REACH, SIGNAL_LINE, CLEAR_GRACE, CLEAR_LINE, DECOY_PATIENCE, HOP_PAUSE, TIMER_SPREAD, RETREAT_CLEAR, RETREAT_UNSEEN, RETREAT_MOVED, RETREAT_REACH, FAIL_NO_PATH_EXISTS, FAIL_STUCK, Legs, LegsWait, LegsAtEase, LegsMuster, LegsFallBack, LegsStationary, LegsPatrol, LegsWander, LegsEvacuate, LegsStayClose, LegsRegroup, LegsAssault, LegsStage, LegsEnter, LegsClear, LegsDecoy, LegsRetreat, MODE_ACTIONS, DangerRetreat
nextsoldier.behavior.group_identity: MODE, CASUALTY_SHARE, ROOM_INSET, STACK_REACH, STACK_COVER, BREACH_REACH, BREACH_FUNNEL, ENCIRCLE_RADIUS, ENCIRCLE_BAND, ENCIRCLE_MIN, ENCIRCLE_STEP, SHOW_OUT, SQUAD_BATTERY, CASUALTY_COST, Hidden, Muster, FallBack, Assault, InitialAction, Give, NEIGHBOR_RANGE, WORRY_TIME, Coverage, Orphans, OwnedOrphan, OutOfTouch
nextsoldier.behavior.pace: PACE, EXPOSURE_WALK, SEPARATION_RANGE, SEPARATION_DANGER, GaitOf, Choose
nextsoldier.body.gestures: AGREE, CELEBRATE, GREET, GRENADE_ROLL, GRENADE_THROW, SIGNAL_FORWARD, SIGNAL_GROUP, SIGNAL_HALT, FAST, MODERATE_COOLDOWN, LONG_COOLDOWN, GESTURES, SQUAD_KILLS, DOWNTIME, Memory, Still, Name, ROLL_RANGE, Throw, DEATHS, Death
nextsoldier.body.responserules: OFFENSE, DEFENSE, CONCEPT_BATTLE_STANCE, CONCEPT_PLAYER_PASSING, CONCEPT_ENEMY_SPOTTED, CONCEPT_CALL_MEDIC, CONCEPT_RETREAT_TO_COVER, CONCEPT_GET_HEALTH, CONCEPT_MOVE_OUT, CONCEPT_REGROUP, CONCEPT_TAUNT, CONCEPT_GESTURE, CONCEPT_ENEMY_KILLED, CONCEPT_ALLY_DOWN, CONCEPT_CONTACT_LOST, CONCEPT_IDLE, CONCEPT_PAIN, CONCEPT_DEATH, CONCEPT_WARN, ALLY_DOWN_RANGE, IDLE_INTERVAL, WitnessesFall, GREET_RANGE, PASS_SPEED, Passes, Criteria
nextsoldier.body.weapons: Stat, Stats, STATS, Lead, Magazine
nextsoldier.engine: refused, CreatePathWalkerRefused, CreateSearchWalkerRefused, CreateSearchWalker, CreatePathWalker, NextLegs, ScenarioMonitor, TacticalMonitor
nextsoldier.host: SOLDIER, PORT, Install, Soldier, DEFAULT
nextsoldier.locomotion.path_ground: JUMP_PENALTY, WeightedCost, StepCost, WalkerModel
nextsoldier.locomotion.path_hl2: NAV_MESH_CROUCH, NAV_MESH_JUMP, LIMITS, SOLDIER_DROP_HEIGHT, SOLDIER_JUMP_HEIGHT, SOLDIER_LIMITS, MustCrouch, StepCost, WalkerModel
nextsoldier.locomotion.path_scatter: AreaPreference, StepCost, WalkerModel
nextsoldier.locomotion.path_tfbot: DEFAULT_ROUTE, FASTEST_ROUTE, SAFEST_ROUTE, RETREAT_ROUTE, StepCost, WalkerModel
nextsoldier.locomotion.path_walker: IMPASSABLE, LimitsModel, Price, New, NewPricer
nextsoldier.squad.behaviors.ambush: AMBUSH_REACH, SPRING_RANGE, AMBUSH_REWARD, Ambush, LegsAmbush
nextsoldier.squad.behaviors.assault
nextsoldier.squad.behaviors.fortify: SENTRY, DISPENSER, ENTRANCE, EXIT, BUILD_STANDOFF, BUILD_CLEARANCE, BUILD_RETRY, BUILD_REACH, TELEPORT_MIN, EXIT_BESIDE, DISPENSER_BESIDE, EXIT_REACH, ENTRANCE_REACH, SENTRIES_MAX, SENTRY_SPREAD, SENTRY_CLEAR, SENTRY_SPOTS, Fortify, LegsFortify
nextsoldier.squad.behaviors.legs: Speak, OnOrders, Evacuating, Floor, Nearest, Assign, Hidden
nextsoldier.squad.behaviors.member: SquadMember, SquadMemberListen, SquadMemberCombat
nextsoldier.squad.behaviors.occupy: PATROL_OUT, GUARD_SPAN, PATROL_STOP, CHECK_INTERVAL, CHECK_TIMEOUT, Occupy, LegsOccupy, LegsGuard, LegsHold, LegsStackUp
nextsoldier.squad.behaviors.snipe: PATIENCE, ROAM_PATIENCE, HOME_REACH, NEAR_SPOT, FLEE_RANGE, FLEE_CLEAR, CLAIM_TERM, MISSIONS, Draw, Pick, Snipe, LegsSnipe
nextsoldier.squad.comms.radio: DIRECTOR, SQUAD, CALLS, Calls, Say, Line
nextsoldier.squad.interactions.command: Casualty, Abandon
nextsoldier.squad.interactions.director: PORT, ANSWERS, ADHERENCE_GRACE, MET_REWARD, FAILED_COST, Set, Request, Answer, Directive, Requested, Forget, Met, Adherence
nextsoldier.squad.orders: Register, Action, Awaiting, Underway, Kind, New
nextsoldier.squad.overlay: HOLDER, LABEL, Squads
responserules: CONCEPT_WEIGHT, KINDS, SOUND_LEVELS, SoundLevel, Criterion, Context, ContextList, Contexts, Memory, System
responserules_script: DEFAULT_DELAY, Load
```
<!-- nextsoldier-index: end -->

`nextbot2.contract`'s `CORE` is the contract both bodies answer, `ENT` and `BOT` (whose every
method takes the player first, `me`), so a behaviour written to it runs on either;
`tests/nextbot2_body_contract_test.lua` holds both bodies to it. `nextsoldier.behavior`'s `PORT`
is the soldier port, which `tests/fake_soldier.lua` fakes. The bot player classes,
`base_nextbot_player` and `player_walker/`, are in `lua/nextbots/` and are not modules.

## navgenplus index

`addons/navgenplus/lua/navgenplus/<module>.lua`, published as `navgenplus.<module>` by
`navgenplus/sh_init.lua` (a `Load` line each for the planners, pure Lua a harness runs; a
`LoadGMod` line each for what stands on GMod's navmesh, hooks, convars and traces, the server's
alone, which a harness loads with fakes through `T.LoadServerInit`). Each file builds its table
by hand (`local Walker = {}` … `navgenplus.mesh.walker = Walker`), not `module (...)`. What it
needs of a gamemode comes through `navgenplus.host`; its tunables are the convars `mp_nav_*`
(`navgenplus.convars`) and its commands `mp_nav_generate`, `mp_nav_ladders`, `mp_nav_smooth`,
`mp_nav_stairs`, `mp_nav_bridge`, `mp_nav_status` (`navgenplus.commands`, gated by the host's
`Allowed`); a repair that changes the links runs the hook `NavGenPlusLinked` (WetSands passes it
on as `NavLinked`). Tests are `tests/navgenplus_<module>_test.lua`.

| Module | API |
|---|---|
| `navgenplus.host` | `METHODS` (`Allowed(ply)`, `Begin(ply, idle)` → true, resume or false, why, `Finish(resume)`, `Progress(stage, areas)`, `MapFile(lumps)`, `Masks()`, `Body()` → `{ hullMin, hullMax, jump }`, `IsFloor(size)`); `Install(host)` (held to `METHODS` whole), `Current()` |
| `navgenplus.gaps` | The seams between areas and the sprint jumps across gaps: `Candidates`, `SprintCandidates`, `CrossingLine(s)`, `FitLines`, `SideToward`, `FallsAway`, `STEP_HEIGHT` |
| `navgenplus.stairs` | A map's slanted player clips read as stairs, and the ramp replacing what the generator left of one: `Slopes(brushes)`, `Plan(slope, areas)`, `END_REACH` |
| `navgenplus.clearance` | Whether an agent's hull fits somewhere along an opening, traced: `FitsLines(lines, mins, maxs, mask, traceHull, vector)`, which the links NavGen+ lays and walks are judged by (a bot's own hull over the whole mesh is `nextbot2.locomotion.clearance`'s) |
| `navgenplus.cells` | Grids of floor cells, a value: `New(lo, cols, rows, step, sample(x, y, c, r))` → a grid (each cell the floor's height at its centre, or nil; refused with no columns, rows or step): `Get`, `Centre`, `Each` (column by column), `Count`, `Flood(starts)` → the grid joined side to side to the starts, `Largest` → c0, r0, c1, r1, `Plane(c0, r0, c1, r1)` → at(x, y), stray (a full rectangle only), `Rectangles(spike)` → `{ lo, hi, at }`s, taken the largest first, each split while a cell strays past spike, its pieces in its place. `holes` cuts its fills from one |
| `navgenplus.obstruction` | An area's free floor against the props on it, in centre-space (`docs/navgenplus-obstacles-plan.md` §3): `Cover(grid, polygons)` → the grid less the cells whose centre a convex polygon covers (an edge is free); `Link(neighbour, how)` → a link's key, a whole number (`how` Source's NavTraverseType); `Judge(area, free, links)` (`links`: Link → `{ from, to }`, its side) → `components` (numbered column by column), `links` (Link → its components, `{}` where covered), `width` (the narrowest between two joined links, a cell's the shorter of its free runs along its row and column, the area's edge ending one, capped at twice its distance to the nearest covered cell: a neck between corners within two steps), `:At(x, y)` (nil where covered), `:Nearest(x, y)`; `Parts(judgements)` → `told.parts`, plain data |
| `navgenplus.corners` | A corner raised off its area's plane (a seed in the air), the floor traced under it on that plane, put back down: `Plan(areas, floorAt)` → `{ id, z }`s; `SPIKE`, `NAV_MESH_STAIRS` (stairs left alone) |
| `navgenplus.notches` | A flat area's side grown a step at a time into floor no area covers, up to a wall, a pillar or another area, linked both ways to those it comes to touch: `Plan(areas, clear)` → `{ id, lo, hi, z, links }`s; `STEP`, `MAX_GROW` |
| `navgenplus.holes` | Floor the generator's 25-unit grid missed between two areas (a strip beside a pillar a walker fits by less than a sample), found by stretch: a pair on one level at most `GAP` apart whose route, no climb over the walker's, is missing or over `STRETCH` times the straight line; the gap sampled every `STEP` by the walker's standing traces, the uncovered floor cut into the largest rectangles (`navgenplus.cells`), each held off the areas it would overlap and on its floor's plane (split past `SPIKE`), linked; a fill leaving the pair as far apart is not kept: `Plan(areas, standable, climb)` → `{ lo, hi, z, links, joins }`s (`docs/research/navmesh-hole-repair.md`) |
| `navgenplus.merge` | Linked slivers sharing a whole edge, on one plane, of the same attributes and with no ladder, joined greedily into one rectangle: `Plan(areas)` → `{ keep, absorb, lo, hi, z, links }`s; `MAX_EDGE` |
| `navgenplus.convars` | The pipeline's tunables, each a `mp_nav_*` convar (archived, ranged, read as it runs): `DOOR_WAIT`, `LOAD_WAIT`, `BATCH`, `SPRINT_RUN`, `SPRINT_DROP`, `REPAIR` (the repairs as the mesh loads), `SMOOTH`; `ALL` |
| `navgenplus.mesh` | The pipeline's face on GMod's navmesh, its parts put together (a part reloaded live is bound here by its table: reload `mesh.lua` after it): `Generate(ply)`, `Idle()`, `RebuildLadders(ply)`, `BuildLadders()`, `RepairStairs(done)`, `Bridge()`, `Smooth(done[, again])`, `Smoothed()`, `Repair()` (what a loaded mesh gets, when `mp_nav_repair`: ladders, smoothing when `mp_nav_smooth`, stairs, bridging), `LinkCrossable(a, b[, mins, maxs])`, `Masks`, `Usable`, `UnderWay`, `Allowed(ply, what)`, `Tell(ply, text)`; `OPENING`, `GENERATING`, `DONE`; the hooks `RELINKING` (`NavGenPlusRelinking`, before `Bridge` lays the links again: what was measured of the mesh no longer holds) and `LINKED` (some were laid) |
| `navgenplus.mesh.walker` | The standard walker as the traces measure it, shared by the parts: `Body()` (the host's hull as the boxes swept), `Masks`, `Usable`, `Point`/`ToVector`, `Crosses`, `BodyFits`, `ArcClear`, `FloorReach`, `STEP`, `REMOVED_WAIT` (what a removed area or ladder is waited for: it leaves the mesh after the frame's timers) |
| `navgenplus.mesh.links` | `Crossable(a, b[, mins, maxs])` (kept by link and by hull), `Bridge()` (seams, then sprint jumps on NextBot2's registry, `navmesh.LaySprintJump`, `mp_nav_batch` a tick); `LINKED`, `GAP_TIMER`, `SPRINT_TIMER` |
| `navgenplus.mesh.ladders` | The map's ladders as nav ladders (map-file ladders and `func_simpleladder`, its `Open` read as the map's keyvalues arrive): `Marks()`, `Create(ladders)`, `Build()` (as the mesh loads, the ones it lacks, saved: GMod's generator changes level once it has saved, so a run's work after it is lost), `Rebuild(say)`, `Reconnect()` (each ladder listed by the areas at its ends where they lack it, its foot's up and its top's down, as a loaded mesh is repaired: a search takes a ladder down only from a top area that lists it); `REBUILD_TIMER` |
| `navgenplus.mesh.ramps` | `Repair(done)`: the stairs the generator broke made ramps (`navgenplus.stairs`), saved |
| `navgenplus.mesh.smooth` | `Smooth(done[, again])` (once a nav file: corners, notches, holes, merge, saved and marked in `data/navgenplus/<map>.txt`), `Smoothed()` |
| `navgenplus.mesh.generate` | `Run(ply, idle, say, done)`: seeds, doors opened (bridges laid), GMod's generator, the ladders built, the map reset, then `done`; `UnderWay()`; `OPENING`, `GENERATING`, `DONE`, `POLL` |
| `navgenplus.commands` | The console commands, `mp_nav_*`: `sh_commands.lua` their `CATALOG` (`{ name, help }`s) and `ALL`, both realms'; `commands.lua` what each does on the server, through `navgenplus.mesh` alone, and the `FORWARD` net message running a client's as that player (held `FORWARD_SPACING` apart); `cl_commands.lua` a client's copy of each, so its console autocompletes them, sent over `FORWARD` when typed |

## vfs index

`addons/vfs/lua/includes/modules/vfs.lua`: the global `vfs`, loaded by its autorun after
foundation, on both realms. `vfs.New (port, clock[, policy])` makes a mount table over a file port
(`vfs.FILE_PORT`: `Find`, `Read`, `Exists`, `IsDir`, `Time`, `Include`, `AddCSLuaFile`, each a
real path and its path ID) and a clock port (`vfs.CLOCK_PORT`: `Now`); `vfs.CreateGModPort ()` and
`vfs.CreateGModClock ()` are GMod's own. The library's functions (`vfs.Read (p)`) are
`vfs.DefaultMounts`' methods: the autorun's table in the game, the harness's in the tests
(`T.CreateFilePort`, over the repo). The functions named as GMod's `file` library's and globals
(`Read`, `Find`, `Exists`, `IsDir`, `Time`, `Include`, `AddCSLuaFile`) are those operations on a
virtual path. Tests are `tests/vfs_test.lua`, group `vfs`.

| Method | API |
|---|---|
| `AddMount (name, target)` | `target`: `{ PATH_ID = root }` (each root `""` or ending in `/`), or a virtual folder (`"G/battle_brawlers/"`), an alias flattened as it is mounted. The same target again does nothing; another is refused |
| `RemoveMount (name)` | Refused while an alias was made from it |
| `ListMounts ()` | `for name, roots in`, by name |
| `ResolvePath (vpath[, pathId])` | → real path, path ID: the longest mounted prefix's root, under `pathId` or the first it has in `PATH_ORDER` (`LUA`, `GAME`, `MOD`). Refused, naming the path and why: no mount, a `.` or `..` segment, a leading `/`, a `\`, a mount with no root for the path ID |
| `FindVirtualPath (realPath, pathId)` | → the shortest virtual path naming it, or nil |
| `IsVirtualPath (path)` | Whether it begins upper case, as a mount's name does |
| `Read`, `Exists`, `IsDir`, `Time (vpath[, pathId])`, `Find (vpattern[, pathId])` | `ResolvePath`, then the port; `Find` → files, folders, fresh lists |
| `WalkFiles (vdir[, pathId])` | `for vpath in`: every file below, a folder's files sorted, then its folders sorted |
| `Include (vpath)`, `AddCSLuaFile (vpath)` | On the `LUA` path |
| `ClearCache ()` | Every cache dropped (the dev workbench's reload calls it) |
| `CountLookups ()` | → `{ resolve, virtual, lookup }`, each `{ hits, misses, size }` |

Its caches are foundation's, by a policy (`vfs.DEFAULT_POLICY`: `resolveCapacity`,
`lookupCapacity`, `lookupTerm`, `missingTerm`). The table has a version, raised by every change of
its mounts. Resolutions and virtual paths found are each a `cache.memo` stamped with it (a refusal
kept as one). `Exists`, `IsDir` and `Find`'s listings are kept in a `cache.expiring` for
`lookupTerm` seconds, and what was not there in a second one for `missingTerm`, never longer
(`New` refuses a policy where it is); both are dropped with the version. `Read` and `Time` always
ask the port.

## wartactics index

`addons/wartactics/lua/wartactics/<module>.lua`: the tactics engine, the
high-level strategy soldiers are organised by, its own addon beside the
gamemode. The gamemode's loader reads it from the LUA path's `wartactics/` and runs
`wartactics/sh_init.lua` after NextSoldier loads; it publishes
`wartactics.<module>` and loads each on first read. wartactics may require foundation and games, never nextsoldier, features
or ws, and loads with NextSoldier out of reach (`tests/addons_wartactics_test.lua`);
they meet in `wartactics.bridge` alone, read by a mode hosting soldiers, which
wires them once at load so a soldier's tick passes through nothing between.
Tests are `tests/wartactics_<module>_test.lua`.

| Modules | |
|---|---|
| Fire teams and squads | `fireteam` (a fire team's doctrine in a fight, the engine `gameplay.tactics` names), `squad`, `mission` (a squad's mission, the wait for its members by the waves, when it must regroup: `docs/squad-missions-plan.md`) |
| The field | `lanes`, `posts` (where a line is established), `zone` (the ground behind the setup gates), `explore`, `hunt` (post-round carnage), `rooms` (the map's rooms, indoors and outdoors, as big blocks on its levels, with the corridors, seams (the threshold under a door, as near a plane as the mesh lays it: a spawn's shutter onto the wilds), stairwells, doors and windows joining them; `IsPassage(space)` for a corridor or seam; found from the mesh's shape and the BSP's areaportals; `.workbench/bin/rooms/rooms_view.py` draws them from a dump), `incursion` (how each team walks in from its spawns over the room graph, breakable windows included, on `graph.paths`: its walk, highways and other routes, the front, traffic, its tree and the fewest breaching paths; tested in the native pass, `docs/incursion-native-plan.md`), `classes` (what each room is for when a round starts: restricted and highways, each team's spanning tree over the rooms and corridors, buildings and their owners, strongholds and commons as a gradient between them, junctions carved at the tree's forks), `ambush` (hiding spots beside the entrances an enemy squad comes through, out of the frustum through the doorway), `intel` (what a team knows of the enemy by room: how strongly held, traffic, support bases) |
| The monitors | `monitors` (`TacticalMonitor`, `SquadMonitor` and its roles, `ScenarioMonitor`, under a mode's strategy, built on the monitor kind given them), `bridge` (those built as NextSoldier's actions and registered by name) |
| The war | `room_hints` (a mapper's word on the rooms the war finds, from `info_room`: `Hint{ name, pos, label?, class?, team?, point? }`, `Place(hints, roomAt)`, `Override(classed, placed, ownerOf)`, a room tied to a control point held by its owner; `CLASSES`), `overwatch` (a squad's director's policy: `Decide(situation)` → vacate, defend, attack or stand by; `VACATE_FLOOR`, `ATTACK_AFTER`), `scenario` (the `Scenario` class), `scenarios`, `bot_quota` (tf_bot_quota's rules, `docs/aiwar-bots.md`), `tuning` (live tuning of fireteam, lanes and squad), `hazards` (nav areas that keep forcing soldiers to respawn, disabled and saved until inspected) |

| Module | API |
|---|---|
| `wartactics.scenario` | The class a scenario extends: `Scenario` (`Extend(name)`, `New`, `Reset`, `Command(war, field, now)`, a template method over what a variant fills in: `Brief`, `Stances`, `Front`, `SetupAttacks`; `NEEDS`, `AWAITS`, `SQUAD_SIZE`, `MapLacks`, `Lacks`, `TeamSizes`, `Kit`, `Damp`, `Allocate`), the field's `PARTS` (`POINTS`, `BASES`, `CLOCKS`, `WAYPOINTS`, `FLAGS`, `BOMB`, `HOSTAGES`), `ALLOCATION_HOLD`. The war it commands answers `Members` and `AssignStances` |
| `wartactics.scenarios` | The scenarios soldiers play, which any script registers while the game loads: `New()` → a registry (`Shared` is the war's), `FREEFORM_PRIORITY`, `MODE_PRIORITY`: `Register{ name, priority, mode?, active?(context), scenario (a Scenario class or its module, required when chosen), monitor? (the name of a behaviour soldiers were given, which ScenarioMonitor runs in place of the doctrine's sides), behaviors? (the names of those it relies on) }` (a name again replaces it); an addon registers in its `Initialize` hook (its autorun runs before the gamemode's loader publishes the module); `Compile(behaviors)` at the game's beginning, against what answers `Has(name)` for the behaviours soldiers were given (`nextbot2.behavior.action.Registered()`) (an entry naming one not among them is refused) → an immutable structure, entries by priority and indexed by mode, all a decision mid-game reads: `Choose(context)` → the active entry of highest priority (context: `mode`, `field`; never the map's name), `Class(entry)`, `Behaviors(entry)`, `Entries()`. The AI war's own register at `MODE_PRIORITY` and compile when it starts (`battle_brawlers.scenario`) |
| `wartactics.monitors` | The tree's levels a soldier runs under its mode's strategy: `Build(kit)` (`kit.Monitor`, `kit.Passthrough`: monitor constructors, NextSoldier's `Action.Monitor`) → `TacticalMonitor` > `SquadMonitor` > `SquadLeader`, `SquadMember` or `Solo` > `ScenarioMonitor` > the scenario's monitor or the mode's side. A mode gives what they suspend for under names of its own, enters at `TacticalMonitor` and puts a `HOST` (`Sides`, `Hunting`, `Treated`, `Scenario`, `DetourName(purpose)`: the name it gave the behaviour for `"humiliated"`, `"hunt"`, `"retreat"`, `"call medic"` or `"open door"`) on the soldier's state as `state.host`; `HealthShare(me)`, `RETREAT_HEALTH`, `RETREAT_BURST`, `RETREAT_WINDOW`, `CALL_MEDIC_HEALTH` |
| `wartactics.bridge` | Where the tactics engine meets NextSoldier, the one module reading both: `TacticalMonitor`, `SquadMonitor`, `ScenarioMonitor` built once as NextSoldier's actions (`Action.Monitor`) and registered by name (`action_registry`); `Overwatch{ target }`, a squad's director on `wartactics.overwatch` (`nextsoldier.squad.interactions.director`'s port). After a live reload of `wartactics.monitors`, reload this too |

## Adding to foundation

A structure or algorithm goes in the namespace that fits it
(`addons/foundation/lua/foundation/<namespace>/<module>.lua`: a list in `list/`, a format reader
in `encoding/`, maths in `math/`, a metatable mechanism in `core/`), with
its test written first, an entry in `tests/foundation_layers_test.lua`, a
line in its namespace's `sh_index.lua`, and a line in the index above. A
new namespace is a line in `foundation/sh_init.lua`. foundation names no mode,
feature or game noun.

New data structures and algorithms use or extend foundation. A server
runs foundation in Rust and a client in Lua, never a module part one and
part the other: a new module gets its Lua twin (what clients run, and the
oracle) and a whole native twin in `addons/foundation/native`, held by the same tests in both passes, and its index
line is a `Twin` (`docs/native-foundation-plan.md`). The twins answer to
one interface, both ways: the same module keys, classes, constants and
metamethods, and what their constructors make the same methods
(`tests/foundation_twin_parity_test.lua`, where a new `Twin` gets a recipe
or a `LIBRARIES` line; a native-only test seam is a `NATIVE_ONLY` line).

A structure's behaviour goes in its metamethods first (indexing, assigning,
calling to walk or parse, `tostring`), with named methods as proxies
(the `glua-style` skill's `references/lua-metamethods.md`); the structures are to become userdata
handles in a binary module, which honour all of them. LuaJIT ignores
`__len`, `__pairs` and `__gc` on plain tables, so define `__len` and keep
`Size` working today. Build a structure from the smaller ones (`cache` on
`slots` and `chain`), its entries in arrays by slot rather than a table
each, and give every value it owns back exactly once (a `release` callback,
`Class.Destroy`).
