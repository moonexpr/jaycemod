# Sandcastle's subsystems and interfaces

The shape of what Wetsands' code becomes as it goes up to Sandcastle
(`docs/wetsands-features-retirement-plan.md`, decision 0: Wetsands is NextBot2, Battle Brawlers and
foundation; everything else is Sandcastle's). The four decisions below are the operator's
(2026-12-18); the subsystem map and the name-by-name table are the proposal they settle, read on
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

## The subsystems

A service is one of few globals; a library is `includes/<name>.lua` behind `GAMEMODE:Include`; an
extension is metatable methods. "Readers" counts files outside the war, then in it, that use what
Wetsands has for it today.

| Subsystem | Kind and home | Interface | Wetsands today | Readers |
|---|---|---|---|---|
| Games | service, `game_manager` (exists) | `RegisterClass`, `Active`, `GetCurrentScenario ():GetRules ()`; game classes in `gamerules/` | features' modes, `WS.Rules` | |
| Rounds | service, `round_manager` (exists) | `State`, `InSetup`, `SetWaiting`, `EndRound`, `WinningTeam`; grows overtime, freeze, stalemate as the round, a timer's win (the SDK plan's slice 3) | `WS.State`, `STATE`, `Active`, `InSetup`, `InOvertime`, `features/rounds` | 26, 5 |
| Teams | service, `team_manager` (exists); extension `Entity:Team`/`SetTeam` (exists) | `EnemyOf`, `SideOf`, `RegisterClass`; grows `Members (team)` | `WS.TeamOf`, `TeamNumber`, `SetTeamMember`, `SetPlayerTeam`, `EnemyOf`, `TeamMembers`, `TEAM_*` | 35, 11 |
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
| Economy, loadout, player models, voices | libraries | each its own | root glue | |

**Battle Brawlers and NextBot2 keep:** the war director and what it directs; the war's scheduler
(`WS.SlowTransactions`, `WS.Deadline`: 5 war files, 2 others, which move to their own clocks as they
go up); a soldier's last team (`LastTeamNumber`), its kind and the soldiers switch; and the nav
helpers (`ClipMasks`, `NavLinkCrossable`, `NavHullClearance`, `NavMeshUsable`: 10 war files, 6
others), which are NavGen+'s (`navgenplus.mesh`) and NextBot2's to call by their own names.

## The war's seam, name by name

What the war's 78 files read of `WS` today, and what each reads once Sandcastle has its subsystems
(decision 2: directly).

| Today | Becomes |
|---|---|
| `Feature`, `FeatureLoaded`, `FeatureLoader`, `FeatureParts` | gone with the loader |
| `TEAM_RED`, `TEAM_BLUE`, `TEAM_UNASSIGNED`, `TEAM_HALLOWEEN` | Sandcastle's team constants (`TEAM_RED`, `TEAM_BLUE`, `TF_TEAM_UNASSIGNED`; a Halloween team added) |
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
| `SlowTransactions`, `Deadline`, `LastTeamNumber`, `SoldierKind`, `SoldiersEnabled` | the war's own |
| `ClipMasks`, `NavLinkCrossable`, `NavHullClearance`, `NavMeshUsable` | NavGen+'s `navgenplus.mesh` |

The war also reads 14 `games.*` modules (`gameplay.teams` 25 times, `npc.nextbot` 9) and 10
features (`npc` 18 times): those go as their owners do, by the retirement plan's waves.

## Open

- **The new services each pass the global test when they move.** `permissions`, `map_data`,
  `announcer`, `hud`, `holiday` and the objectives service are proposals: each becomes a global only
  if its readers, counted then, show many systems acting through it; otherwise it is a library.
- `ServerIdle`'s home.
- The Halloween team constant: Sandcastle has none today.
