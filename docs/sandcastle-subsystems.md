# Sandcastle's subsystems and interfaces

The shape of what Wetsands' code becomes as it goes up to Sandcastle
(`docs/wetsands-features-retirement-plan.md`, decision 0: Wetsands is NextBot2, Battle Brawlers and
foundation; everything else is Sandcastle's). The decisions below are the operator's
(2026-12-18); the subsystems, the services and the name-by-name table are the proposal they settle, read on
`indev`.

## The operator's decisions

1. **The interface rule.** State that belongs to one entity is a method on its metatable
   (`ent:Team ()`, `ply:AddCondition (...)`). What many systems act through is a named global module,
   a service, as `round_manager` is. The rules of one game are its game class's. A derived gamemode
   customises Sandcastle through `GM` methods it overrides (`GM:SetTeamClasses`), and replaces a
   game class, a player class or an entity by registering its own under the same name.
2. **Battle Brawlers reaches Sandcastle directly.** The war calls Sandcastle's globals and metatable
   methods as any code does; no port or facade stands between them. `WS` shrinks to the war's own
   names. Tests fake the globals, as the harness does today.
3. **One event system: `game_events` absorbs `WS.Events`.** Sandcastle's `game_events` grows what
   Wetsands' registry has that it lacks (request and reply transactions, the client's copy of the
   registry checked against the server's); the `system_`/`game_` name kinds go, per Sandcastle's
   convention of a name made up where it is used. The 54 files outside the war that use `WS.Events`
   move to it as they go up.
4. **TF2's conditions are a Player extension**, in `includes/extensions/player/`, as `resupply.lua`
   is: `ply:AddCondition`, `ply:InCondition`, `ply:Stun`. A soldier answers the same names on its
   own entity, as it answers the combatant port's `InCond` and `AddCond` today.
5. **Sandcastle gains a green and a yellow team; Halloween takes yellow** (the operator,
   2026-12-18: "sandcastle gains a new green and yellow team. halloween takes the yellow team.
   both teams are unavailable by default"). `TEAM_GREEN = 4`, `TEAM_YELLOW = 5` beside
   `TEAM_RED`, `TEAM_BLUE`: yellow is the number Wetsands' Halloween team already has
   (`games.gameplay.teams`' `HALLOWEEN = 5`, TF2's `TF_TEAM_HALLOWEEN`), so no saved number moves.
   Both are set up (`team.SetUp`, a name and a colour) and not joinable: no player joins either,
   and nothing opens them, (the operator, 2026-12-18: "players still cannot join yellow or green
   though, we have no plan for this yet. we do not have game design for teams greater than 2 for
   players"). Base's `PlayerRequestTeam` refuses a team set up not
   joinable before anything else, and Wetsands' `jointeam` names neither. Halloween's bosses and
   skeletons stand on yellow, set there by code, not by joining. The colours are placeholders.

## Subsystems

A subsystem is a self-managing system that earns a tick method (the operator, 2026-12-18: "for
subsystems: let's stick to battle_brawlers, respawn_system, and economy. I'm looking for
self-managing systems that earn a tick method"). There are three. Each is one named global module
that holds its own state and runs its own lifecycle, and is advanced by one `Tick (now)`.

**Proposed: who calls the ticks.** The gamemode's `GM:Think` calls each subsystem's `Tick` in a
fixed order, in one place, as Sandcastle's `GM:Think` already advances the game clock, the round
and the active games (`sandcastle/gamemode/shared.lua:129-131`). No subsystem adds a `Think` hook
of its own: the order they tick in is then written down once, and a reload replaces a tick rather
than stacking a second hook. `respawn_system` and `economy` are Sandcastle's and tick from its
`GM:Think`; `battle_brawlers` is Wetsands' and ticks from Wetsands' `GM:Think`, after
`BaseClass.Think`.

### battle_brawlers

The AI war (the operator, 2026-12-18: "battlebrawlers easily earns its own subsystem though some
of its parts can still be re-expressed with services and utils"). It overlays whatever game a map
plays, so it is no game class; it reads Sandcastle's services directly (decision 2), and nothing of
Sandcastle reads it (`tests/ws_sandcastle_stands_alone_test.lua`).

**Its tick, today a `Think` hook** (`features/aiwar/sv_bots.lua:143`): while a war runs, the bot
quota and the stray soldiers every `QUOTA_INTERVAL`; then the war's `list.calendar` (its recurring
jobs: bots' looks, slots, marks and the rest) for `CALENDAR_SECONDS`, and its plans for
`PLAN_SECONDS`. Beside it, the slow lane `WS.SlowTransactions` is run by `sh_events.lua:171` for
everyone. `battle_brawlers.Tick (now)` is the first, and takes the war's share of the second as a
`list.schedule` of its own.

**Its interface is the service `war_director` today:** `RegisterDirector`, `LoadDirector`,
`FindDirector`, `IsRunning`, `PORT` (what a soldier asks and tells the director), `FIELDS` (what a
soldier reads). Whether it is renamed `battle_brawlers` or `battle_brawlers` is a second global
beside it is open. `LoadDirector` stops asking the feature loader and includes the war's library
itself.

**Its size, on `indev`:** `features/aiwar/` 52 files, 12,502 lines; the soldier's actions
(`entities/soldier/`) 8, 2,563; its bodies, `npc_nextsoldier/` 8, 1,066, `player_beachbot/` 5, 942,
`base_nextsoldier_npc` and `_combat` 567; `war_director` 69. About 17,700 lines in Wetsands, beside
wartactics (24 files, 4,118 lines, its own addon).

**Its interface is one service, `war_director`,** as today: `RegisterDirector`, `LoadDirector`,
`FindDirector`, `IsRunning`, `PORT` (what a soldier asks and tells the director), `FIELDS` (what a
soldier reads). `LoadDirector` stops asking the feature loader and includes the war's library
itself. Everything else of the war is reached through it or is a soldier's own (its entity's
methods, its actions).

**What it keeps, as its own libraries** (the census's pieces 2-4, `docs/research/features-census/aiwar.md`):
`aiwar` (the running war, root plus parts, loaded by `war_director`), `aiwar_scenarios` (how
soldiers play each mode), `aiwar_rules` (factions, kinds, roles, slots, profiles); the soldier's
folder and bodies; the bot quota (`sv_bot_quota` over `wartactics.bot_quota`: only the war makes bot
players today); relations and difficulty (`sv_relations`); its commands, reports and probes; its
scheduler (`WS.SlowTransactions`, `WS.Deadline`), which becomes an instance of foundation's
`list.schedule` the war owns, not a global (its 2 readers outside the war, `sh_events` and rounds'
gamerules, take their own clocks as they go up); a soldier's last team, its kind and the soldiers
switch.

**What is re-expressed with services and utilities.** Counted on `indev` (readers outside the war,
then in it):

| Part | Today | Becomes | Why | Readers |
|---|---|---|---|---|
| Kill feed and kill icons | `features/aiwar/kill_feed.lua`, `games.gameplay.kill_icons` | Sandcastle library `kill_feed` (client) | Every death notice uses it, the capture HUD and kill credit included; the war only adds a soldier's team colour | 8, 1 |
| Handicap and capabilities | `games.gameplay.handicap`, `.capabilities`, `sv_handicap.lua` | Sandcastle library `handicap` | Rounds read it for a helped team's respawn wave (`gameplay/rounds.lua:608`): a team rule, which the war reads | 3, 1 |
| Map data | `WS.MapData` | `map_data` (above) | A map's saved sections; the war's lanes, posts, hazards and hints are sections in it | |
| Nav helpers | `ClipMasks`, `NavLinkCrossable`, `NavHullClearance`, `NavMeshUsable` | `navgenplus.mesh`, NextBot2's own | NavGen+'s already; `WS` only forwards them | 6, 10 |
| Weapon profiles | `features/aiwar/arms.lua` | `nextsoldier.body.weapons` | A soldier's weapons are NextSoldier's (census piece 10) | |
| Gestures | `sv_gestures.lua` | the soldier's entity code, on `nextsoldier.body.gestures` | Each soldier's memory of its gestures is per-entity state (decision 1) | |
| The cart's concepts | `sv_responserules.lua` | the cart's `game_events` event, which the war listens to and speaks by NextSoldier's response rules | The watcher raises the concept; who speaks it is the war's | |
| The war's overlay | `sv_report.lua`'s debug drawing | a `nextbot2.debug` slot (`GAME1`), claimed by the war | NextBot2's debug layer already has the slot for it | |
| Retreat health, sniper rules, VInput commands | `health`, `sniper`, `vinput_commands` | the soldier's actions and `player_beachbot` | One reader each (census pieces 6-8) | |

**Bot names and personalities stay the war's** (`games.system.names`, `.personalities`, the
census's `bot_persona`). They describe bot players in general, but nothing outside the war reads
them (2 readers, 2 or 3 in the war, the rest their own index): they fail the global test. They go
up only if Sandcastle grows bot players of its own.

**NextBot2 keeps** its addon whole: the base, the bot player classes, the engine binding. Its
Wetsands host (`sh_nextsoldier_host.lua`) is the one place of wiring, and stays.


### respawn_system

Who comes back, and when. It earns its tick by TF2's `CheckRespawnWaves`: each team's dead come
back together when the team's wave comes round.

**Its tick, today written twice:**
- Sandcastle's `logic_sc_respawn` (`ENT:Think`, `sandcastle/entities/entities/logic_sc_respawn.lua:56`):
  waves by the map's wave time or `mp_respawnwavetime`, a game's `RespawnWaves` and
  `RespawnTeams` (MvM's invaders left to the populator), spawn selection. No scaling by team size.
- Wetsands' round model (`games.gameplay.rounds`, `CheckRespawnWaves` at `rounds.lua:991`), run
  by `ws_gamerules`: TF2's `GetRespawnTimeScalar`, the map's `Set`/`AddRed`/`BlueTeamRespawnWaveTime`
  inputs, the round's respawn freeze and halted respawns, the handicap's wave share; and the
  respawn modifiers (`games.gameplay.respawn_modifiers`, `sv_respawn_modifiers.lua`,
  `WS.RespawnAdjust`), which move one player's respawn by what they did since their last spawn.

**It becomes one:** `respawn_system`, Sandcastle's, holding each team's next wave and each dead
player's adjustment, ticking the waves; the gamerules entities' wave-time inputs call it, and a game
says through its rules which teams it leaves to something else. Wetsands' model is the fuller of
the two and the one to lift; `logic_sc_respawn` is retired into it.

### economy

Money: an account for every player and every NPC on a team, earned, spent (on credit where
allowed), given and refunded (`games.gameplay.economy`, `sv_economy.lua`; 13 readers, none in the
war). It goes up to Sandcastle: CS:S's modes need it as much as TF2's.

**Its tick: none today.** Every change to an account is an event (a join, a kill, a purchase, an
entity leaving), and nothing in it runs on a clock. By the definition above it has not yet earned
one; what would earn it is open (below).

## Services, libraries and extensions

What is not a subsystem: it has no clock of its own, or it is advanced as part of another. A
service is one of few globals; a library is `includes/<name>.lua` behind `GAMEMODE:Include`; an
extension is metatable methods. "Readers" counts files outside the war, then in it, that use what
Wetsands has for it today.

| Part | Kind and home | Interface | Wetsands today | Readers |
|---|---|---|---|---|
| Games | service, `game_manager` (exists) | `RegisterClass`, `Active`, `GetCurrentScenario ():GetRules ()`; game classes in `gamerules/` | features' modes, `WS.Rules` | |
| Rounds | service, `round_manager` (exists) | `State`, `InSetup`, `SetWaiting`, `EndRound`, `WinningTeam`; grows overtime, freeze, stalemate as the round, a timer's win (the SDK plan's slice 3) | `WS.State`, `STATE`, `Active`, `InSetup`, `InOvertime`, `features/rounds` | 26, 5 |
| Teams | service, `team_manager` (exists); extension `Entity:Team`/`SetTeam` (exists) | `EnemyOf`, `SideOf`, `RegisterClass`; grows `Members (team)`; green and yellow no player's (decision 5) | `WS.TeamOf`, `TeamNumber`, `SetTeamMember`, `SetPlayerTeam`, `EnemyOf`, `TeamMembers`, `TEAM_*` | 35, 11 |
| Conditions | extension, Player (decision 4) | `AddCondition`, `InCondition`, `RemoveCondition`, `Stun`, `IsLoser` | `sv_teams_conditions.lua`, `gameplay.players`' conditions | 17, 1 |
| Events | service, `game_events` (exists) | as now, plus transactions (decision 3) | `WS.Events`, `sh_events.lua` | 54, 3 |
| Objectives | service, the capture points' (`tf_objective_resource` or `control_points`) | who holds which point, a point's progress | `features/capture` | |
| Holiday | service, `holiday` | `IsActive`, `AllowsHaunting`, the spell switches | `features/holiday` | |
| HUD | service, `hud` (on foundation's `list.drawlist`) | `Add`, `HideElements`, `ShowElements` | `WS.HUD` | 17, 0 |
| Permissions | service, `permissions` | `Can (ply, privilege)` | `WS.Can`, `system.permissions` | |
| Map data | service, `map_data` | `Read (section)`, `Write (section, data)`, a map's file once a map | `WS.MapData` | |
| Notices | service, `announcer` | `Notify (notices)`, `Broadcast (text)` | `WS.Notify`, `WS.BroadcastText`, `Announce` | 6, 2 |
| Combat | library and `util` extension | `util.TFBlastDamage`, `util.IsCombatant`, the hit trace, bullet steps, crits, kill credit | `util_gameplay.lua`, `sv_hits.lua`, `gameplay.combat` | |
| Map I/O | library | a map entity's keyvalues and output connections, what its constraints tie to it, the map file's lumps | `WS.KeyValues`, `TiedTo`, `MapFile`, `world.io` | |
| Map rotation | library | the next map, change to it | `WS.ChangeToNextMap`, rounds' `map_rotation` | |
| Spawns | library, and the spawn entities' own state | a spawn's TF2 state on the entity, a team's spawn points | `WS.SpawnState`, `SpawnPoints` | |
| Loadout, player models, voices | libraries | each its own | root glue | |

## The war's seam, name by name

What the war's 78 files read of `WS` today, and what each reads once Sandcastle has its subsystems
(decision 2: directly).

| Today | Becomes |
|---|---|
| `Feature`, `FeatureLoaded`, `FeatureLoader`, `FeatureParts` | gone with the loader |
| `TEAM_RED`, `TEAM_BLUE`, `TEAM_UNASSIGNED`, `TEAM_HALLOWEEN` | Sandcastle's team constants (`TEAM_RED`, `TEAM_BLUE`, `TF_TEAM_UNASSIGNED`; `TEAM_YELLOW` for Halloween, decision 5) |
| `TeamOf`, `TeamNumber`, `SetTeamMember`, `SetPlayerTeam` | `ent:Team ()`, `ent:SetTeam ()`, `ply:SetTeam ()` through `team_manager` |
| `TeamName`, `EnemyOf`, `TeamMembers` | `team.GetName`, `team_manager.EnemyOf`, `team_manager.Members` |
| `State`, `STATE`, `Active`, `InSetup`, `InOvertime` | `round_manager`'s |
| `IsLoser` | `ent:IsLoser ()`, a Player extension and the soldier's own |
| `Rules` | `game_manager.GetCurrentScenario ():GetRules ()` |
| `AddCondition`, `InCondition`, `StunPlayer` | `ply:AddCondition`, `ply:InCondition`, `ply:Stun` |
| `IsAliveInGame` | `ply:IsAliveInGame ()`, a Player extension |
| `Events` | `game_events` |
| `Can` | `permissions.Can` |
| `MapData` | `map_data` |
| `Notify`, `BroadcastText` | `announcer` |
| `Combatant`, `TraceHit`, `BulletSteps` | the combat library (`util.IsCombatant`) |
| `KeyValues`, `TiedTo`, `MapFile` | the map I/O library |
| `SpawnPoints`, `SpawnState` | the spawns library, a spawn entity's own state |
| `ChangeToNextMap` | the map rotation library |
| `PlayerModels`, `PlayDeath`, `SendClientRagdoll` | the player models and voices libraries, the NPC ragdolls glue |
| `CompleteOptions` | a console helper in Sandcastle's root glue |
| `ServerIdle` | `game_manager` or the idle glue (open) |
| `GazeUpdate` | NextBot2's gaze (`nextbot2.body.gaze`) |
| `SlowTransactions`, `Deadline` | the war's own scheduler, a `list.schedule` it owns |
| `LastTeamNumber`, `SoldierKind`, `SoldiersEnabled` | the war's own |
| `ClipMasks`, `NavLinkCrossable`, `NavHullClearance`, `NavMeshUsable` | NavGen+'s `navgenplus.mesh` |

The war also reads 14 `games.*` modules (`gameplay.teams` 25 times, `npc.nextbot` 9) and 10
features (`npc` 18 times): those go as their owners do, by the retirement plan's waves.

## Open

- **What earns the economy its tick.** Nothing in it runs on a clock today. Candidates: CS:S's buy
  time (`mp_buytime`: purchases close a while into the round), income paid out on a schedule, or
  MvM's dropped currency expiring. Without one of these it is a service, not a subsystem.
- **The round ticks too.** `GM:Think` already advances the game clock and `GM:RoundThink`; by the
  definition alone the round would qualify. It stays `round_manager`, a manager, per the operator's
  list of three.
- **`war_director` and `battle_brawlers`:** one global renamed, or two.
- **The new services each pass the global test when they move.** `permissions`, `map_data`,
  `announcer`, `hud`, `holiday` and the objectives service are proposals: each becomes a global only
  if its readers, counted then, show many systems acting through it; otherwise it is a library.
- `ServerIdle`'s home.
- The green and yellow teams' colours.
