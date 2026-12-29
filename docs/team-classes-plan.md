# Team classes and team-owned entities: plan

> Since 2026-12-24 the current design is `docs/universes-plan.md`: a team class becomes a universe
> that owns its roster, weapons and soldiers. This document is kept as the history of the mechanism.

> Since 2026-12-18 (the features retirement, wave 2b) the team classes and their games are
> Sandcastle's (`sandcastle/gamemode/team_class/`, `gamerules/game_{team_class,hl2,cstrike,blackmesa}.lua`),
> their sides naming `player_sandcastle`; `WS.SetTeamClasses` is `GM:SetTeamClasses`, which
> Wetsands overrides to put its Soldier first. Paths below are as they were when written.

Status: proposed, for the operator's review. Nothing below is built.

The goal, in the operator's words: move the team rules into Sandcastle so the
two copies become one, "as well as an extension to support team-owned entities.
Set up three classes for now: HL2, cstrike, and black mesa." The classes go in
Wetsands.

Paths are under `addons/sandcastle/gamemodes/` unless they start with `tests/`
or `docs/`. `S/` is `sandcastle/gamemode/`, `W/` is `wetsands/gamemode/`, `WE/`
is `wetsands/entities/entities/`.

## 0. Decisions taken

| Question | Answer |
|---|---|
| What a class is | A team class: a game's two sides, registered with a manager as gamerules are with `game_manager` |
| Where the classes live | Wetsands; the mechanism lives in Sandcastle |
| Ownership | One ownership API in Sandcastle, replacing Wetsands' four; each class names the entity classes its sides own |
| Team numbers | The gamemode keeps RED (2) and BLU (3); a class assigns its sides to them |
| How a map picks its class | The gamerules decide: a game names its team class among its rules |

What the history says: `docs/foundation-simplification-plan.md` and
`docs/research/foundation-admission-rule.md` (Amendment 2) already planned to
"split team identity from TF2's team numbers when a CS:S mode becomes a real
consumer". This is that split: team identity (the classes, ownership) goes to
Sandcastle, and TF2's team rules stay in Wetsands' `gameplay.teams`.
`docs/entity-ownership-plan.md` is a different subject (entities owning their
own state); "team-owned" is used here to keep the two apart.

## 1. What is duplicated today

| Rule | Wetsands (`W/includes/gameplay/teams.lua`) | Sandcastle |
|---|---|---|
| Auto-assign (GetAutoTeam) | `AutoTeam(red, blue)` | `logic_sc_teamrules`' `AutoTeam` |
| Unbalance limit | `WouldUnbalance(counts, ...)` | `logic_sc_teamrules:WouldUnbalance`, on `team.NumPlayers` |
| Scramble | `Scramble(players, first)`: best first, alternating | `logic_sc_teamrules:Scramble`: best first, to the lighter team, a tie at random (the same deal with a random first) |
| Friendly fire | `FriendlySpared` | `logic_sc_teamrules:PlayerShouldTakeDamage` |
| The menu as data | `TeamMenu` | `S/hud/cl_team_menu.lua`'s `Build` |
| Balancing | `Unbalanced`, `SwitchesRequired`, `BalanceScore`, `PickBalanceSwitches` | not ported |

Not duplicated, and staying in Wetsands because they are TF2's and read
Wetsands' round states: `ParseJoinTeam`, `ResolveJoin`, `Humiliated`,
`BonusCrits`, `LastStandCrits`, `FilterPasses`, `VisualizerBlocks`,
`VisualizerVisible`, `RegenerateAllowed`, `HearsBroadcast`, `TeamMenuAllowed`,
`TeamPlay`, `MayPickTeam`, `TeamMenuReaction`.

## 2. Design

### 2.1 Entities and who depends on whom

    Wetsands team_class/*.lua ──registers──> team_manager <──reads── game_manager (rules: team_class)
    Wetsands gamerules/game_{hl2,cstrike,blackmesa}.lua ──names──> a team class
    Wetsands gameplay.teams (TF2 rules) ──re-exports──> team_manager's rules
    wartactics, gameplay.rounds, friendly_id ──read──> gameplay.teams (unchanged)
    Sandcastle logic_sc_teamrules, cl_team_menu ──read──> team_manager
    Wetsands sv_teams, cl_teams, every WS.TeamNumber caller ──read──> team_manager

Nothing in Sandcastle reaches Wetsands (`tests/ws_sandcastle_stands_alone_test.lua`).
wartactics keeps reading the games tier, never a gamemode library.

### 2.2 `S/includes/modules/team_manager.lua` (new)

A global library, `module ("team_manager")`, included from `S/shared.lua`
beside `game_manager`: GMod's `team` library taken further, as `net2` is the
net library's. Three parts:

**Rules** (pure, moved from `gameplay.teams`; tests move with them):
`RED`, `BLUE`, `UNASSIGNED`, `FIRST_GAME_TEAM`; `EnemyOf`, `AutoTeam`,
`WouldUnbalance`, `Unbalanced`, `SwitchesRequired`, `BalanceScore`,
`PickBalanceSwitches`, `ScrambleDue`, `Scramble`, `FriendlySpared`, `TeamMenu`.
Two changes on the way:

- `PickBalanceSwitches` sorts with a stable index tie-break in place of
  foundation's `list.select.TopK` (Sandcastle has no foundation). Same order:
  TopK breaks a tie toward the earlier item.
- `TeamMenu`'s cancel is offered when the player's team is one of the menu's
  choices, in place of "not UNASSIGNED". That means the same thing for Wetsands
  (0, RED, BLU, 1) and makes it right for Sandcastle, whose unassigned players
  are GMod's 1001 and spectators GMod's 1002.

**Team classes** (registry, as `game_manager`'s):
`RegisterClass(name, class)` refuses a class whose sides are not exactly RED
and BLUE, or one naming an entity class on both sides; `GetClass(name)`;
`Current()` → the class named by `game_manager.GetCurrentScenario():GetRules ().team_class`,
or nil (no class: nothing is owned by its class). A class:

    {
        [team_manager.RED]  = { label = "Rebels",  spawns = { ... }, owns = { "npc_citizen", ... } },
        [team_manager.BLUE] = { label = "Combine", spawns = { ... }, owns = { "npc_combine_s", ... } }
    }

**Ownership** (the extension):

| Function | Realm | Does |
|---|---|---|
| `SetOwner(ent, team)` | server | Records the team (nil lets go), networks it (`NW2Int`), remembers the last, runs hook `TeamOwnerChanged(ent, team, old)` |
| `OwnerOf(ent)` | shared | A player's `Team()`; else the entity's own `GetTeamNumber()` when it defines one (TF2's name for it); else the recorded owner; else `UNASSIGNED` |
| `LastOwnerOf(ent)` | server | The team it last fought for (a soldier let go as it dies, before its killer is credited) |
| `Owned(team)` | server | The living entities a team owns, players aside |
| `Claim(ent)` | server | Gives the entity to the side of the current class that owns its entity class |

`OnEntityCreated` claims on the next tick (a class's keyvalues have arrived by
then), and `InitPostEntity` and `PostCleanupMap` claim every entity, so the map's
own NPCs are claimed once the gamerules have enabled their games. An entity
already given a team by `SetOwner` is never re-claimed.

### 2.3 What converges on it

| Today (Wetsands) | After |
|---|---|
| `WS.SetTeamMember(ent, team)` | `team_manager.SetOwner`; the faction join and the economy account move to a `TeamOwnerChanged` hook |
| `WS.TeamNumber`, `WS.LastTeamNumber` | `team_manager.OwnerOf`, `LastOwnerOf` |
| `WS.TeamMembers(team)` | `team_manager.Owned(team)` |
| `ent:GetNW2Int ("ws_team", ...)` (8 readers) | `team_manager.OwnerOf(ent)` |
| `base_obj`'s `GetObjTeam`, a piece's `GetTeamNum` | Each also answers `GetTeamNumber()`; the NetworkVars stay, since the editors and Hammer set them |
| `WS.TeamOf` | Stays, Wetsands' filter of `OwnerOf` down to the playing teams |

About 170 call sites across 60 files, renamed mechanically, one commit per row.

### 2.4 The three classes (Wetsands)

`W/team_class/{hl2,cstrike,blackmesa}.lua`, each included by hand from
`W/shared.lua` (as `player_class/` files are), each ending in
`team_manager.RegisterClass`. Sides follow Sandcastle's spawn mapping today
(rebels and terrorists on RED):

| Class | RED | BLU | Spawns | Owns |
|---|---|---|---|---|
| `hl2` | Rebels | Combine | `info_player_rebel` / `info_player_combine` | RED: `npc_citizen`, `npc_alyx`, `npc_barney`, `npc_eli`, `npc_kleiner`, `npc_magnusson`, `npc_monk`, `npc_mossman`, `npc_vortigaunt`, `npc_dog`, `npc_fisherman`. BLU: `npc_combine_s`, `npc_metropolice`, `npc_hunter`, `npc_strider`, `npc_helicopter`, `npc_combinegunship`, `npc_combinedropship`, `npc_manhack`, `npc_cscanner`, `npc_clawscanner`, `npc_rollermine`, `npc_stalker`, `npc_turret_floor`, `npc_turret_ceiling`, `npc_turret_ground`, `npc_combine_camera`, `npc_sniper`, `npc_breen` |
| `cstrike` | Terrorists | Counter-Terrorists | `info_player_terrorist` / `info_player_counterterrorist` | none: CS:S has no NPCs, and Wetsands' own bomb and hostage entities set their team themselves |
| `blackmesa` | HECU | Black Mesa staff | `info_player_marine` / `info_player_scientist` | RED: `npc_human_grunt`, `npc_human_commander`, `npc_human_medic`, `npc_human_grenadier`. BLU: `npc_human_scientist`, `npc_human_scientist_female`, `npc_human_security` |

Black Mesa's spawn and NPC class names are from the Valve Developer Community's
list of Black Mesa entities; `npc_human_grenadier` and
`npc_human_scientist_female` are still to verify there before they go in.
`npc_human_assassin` (Black Ops) is left out: it is hostile to both sides.

### 2.5 The gamerules that name them (Wetsands)

`W/gamerules/game_{hl2,cstrike,blackmesa}.lua`, included by hand in
`W/shared.lua`: `PRIORITY = -1` (never deciding a round, as `game_teamplay`),
`Applies` when the map has either of the class's spawn entities, and
`GetRules` returning `{ team_class = "<name>" }`. A TF2 map plays none of them,
so it has no class and owns nothing by class: its entities answer
`GetTeamNumber` as they do today.

## 3. Phases (each a commit, tests first)

1. **Rules down.** `tests/team_manager_test.lua` takes the moved rules' cases
   from `tests/players_teams_test.lua` and `tests/players_teams_menu_test.lua`
   (plus the stable tie-break and the cancel cases); `team_manager.lua` passes
   them; the harness loads it beside `game_manager`; `gameplay.teams`
   re-exports what it moved; `logic_sc_teamrules` and `cl_team_menu` call it.
2. **Ownership.** Tests on fake entities for `SetOwner`, `OwnerOf`'s order,
   `LastOwnerOf`, `Owned`, the hook; then the §2.3 renames, one row at a time.
3. **Classes.** Tests for `RegisterClass`' refusals and `Current`; the three
   classes; the gamerules that name them; `Claim` on creation and on cleanup.
4. **Check on the live server** on an HL2 map: an `npc_combine_s` spawned is
   BLU's (`team_manager.OwnerOf`), and a TF2 map's soldiers are unchanged.

Groups to check: `games`, `ws`, `rounds`, `features`, `war`, `tooling`.

## 4. Open, and risks

- **Black Mesa's entities don't exist in GMod.** GMod ships HL2DM's and CS:S's
  spawn entities but not Black Mesa's, so a Black Mesa map's
  `info_player_marine` is dropped as the map loads, and `game_blackmesa`
  could never apply. Wetsands needs point entities of those two names
  (`WE/info_player_marine.lua`, `WE/info_player_scientist.lua`), to verify on
  the server first. Black Mesa's NPCs exist only where an addon defines them
  under those class names.
- **Ownership isn't hostility.** An HL2 NPC owned by BLU still takes its
  dispositions from the engine's class relationships, not from its team, so
  a Combine soldier owned by BLU won't fire on RED players for that reason.
  Driving dispositions from ownership is a follow-up.
- **HL2 can flip a turret or a rollermine** (Alyx hacks them); the class gives
  them to the Combine at creation, and a hack would need a `SetOwner`.
- **Left as they are:** Sandcastle still has no automatic balancing; the two
  menus' drawing code stays duplicated; unassigned and spectator keep two
  numbers each (0/1001 and 1/1002).

## 5. As built

All three phases are in, then revised on the operator's review. The
operator stopped new tests after phase 1 ("no test for now"). Only
`ws_team_of_test` changed, so that it loads the real `Entity:Team`.

**An entity's team is the entity's own**, as Source's `CBaseEntity` keeps
it. TF2 holds `m_iTeamNum` on the entity, networked; it is set by
`ChangeTeam` (the `SetTeam` input), by the `teamnumber` keyvalue, and by
`TeamNum`, applied on Activate. Sandcastle's Entity extension
(`includes/extensions/entity/team.lua`) gives every entity:

- `Team()`, in both realms, and `SetTeam(team)` on the server, on a replicated
  NW2 int, `TeamNum`.
- The map's `TeamNum` and `teamnumber` keyvalues, applied the frame after
  spawn.
- The `SetTeam` input.
- `OnEntityChangedTeam(ent, oldTeam, newTeam)`, as a player's change runs
  `OnPlayerChangedTeam`.

A player's `Team`/`SetTeam` stay GMod's. A scripted entity may answer its
own: `base_obj` answers from its `ObjTeam`, and the soldiers answer from theirs.
`team_manager` keeps no ownership.

**Wetsands' fighters.** `WS.SetTeamMember(ent, team)` is
`ent:SetTeam(team or UNASSIGNED)`, and `WS.TeamNumber` is `ent:Team()`.
Wetsands' `OnEntityChangedTeam` hook does the rest:
- keeps its own weak set of members (for `TeamMembers` and
  `MembersInside`) and the last team (for `LastTeamNumber`);
- opens the account and joins the faction;
- mirrors the team into `ws_team` for NextSoldier's base, which runs on any
  gamemode.

A team class's claimed NPCs go through the same hook. A dead NPC leaves the
scoreboard by `ws_fallen`, keeping its team for the rest of the kill's hooks.

**GMod's team library is the interface.** There are only ever two teams, so
`CreateTeams` keeps its hard-coded `team.SetUp` (names, colours,
joinable). A class names no team and no colour. Spawns are
`team.SetSpawnPoint`: Wetsands gives each team `info_player_teamspawn` and
every registered class's side spawns (`team_manager.SpawnClasses`). Side
spawns are picked from `team.GetSpawnPoints`. Scores were already
`team.AddScore`/`SetScore`/`GetScore` throughout.

**Team classes** are `team_manager.RegisterClass` with sides of `spawns`,
`owns` and `player_class` (required: the side's default class). A game,
`game_team_class` (PRIORITY -1), picks one where the map has its spawns.

**A combat class dresses its players**, by team: its `TeamModels` (team →
paths), applied in `player_combatant`'s `SetModel` (the player's
`cl_playermodel` when the team's list has it, else one by `UserID`;
`ModelOn`, which the class menu's preview reads too), whatever the map: RED
the rebels' side of every game (HL2's resistance, CS:S's Terrorists, Black
Mesa's staff), BLU the order's (the Combine, the CTs, the HECU), as the
role table below gives them. Hands are player_manager's:
`player_default`'s `GetHandsModel` finds them from the model's name, so
Wetsands overrides neither `PlayerSetModel` nor `PlayerSetHandsModel`. HL2's
and CS:S's are GMod's models, registered with their hands. Black Mesa's are
BMCE's (2949422677, with 2949416975) and HECU - Remastered's (1855801445), in
`.workbench/gmod.toml`; `sh_blackmesa_models.lua` (`WS.BlackMesaModels`) registers each
model the addons left unregistered (`AddValidModel`, `AddValidHands`,
category "Black Mesa"), and one an addon registered keeps its name and hands.

**Players pick their class** (TF2's class menu, `cl_classes.lua`): every
combat class on every map (`WS.COMBAT_CLASSES`, the map's team class's
default first in RED's and BLU's `team.SetClass`), and random. The menu opens
as a player joins RED or BLU, on `changeclass` and on F3 (`gm_showspare1`,
but while the player may vote, when F3 is a vote's option), and shows each
class in the model it gives on the player's team, named by the faction it
makes them there (the class's `FactionNames`, read by `FactionOn`, else its
`DisplayName`: the roles are named for the role). It sends `joinclass`
(`sv_classes.lua`), which the server checks against the team's classes and
keeps as the player's pick (NW2 `ws_chosen_class`); a spawn plays as the
pick when the team offers it, else the team's default. As in TF2, a live
player in their own team's active respawn room respawns as it at once
(unless a spawn lock holds); anyone else alive is told "*You will respawn
as <faction>", and a dead player waits for their wave.

**The combat classes are TF2's nine roles** (`player_combatant_<role>`, on
`player_combatant`), each dressed from HL2, CS:S and Black Mesa, its `Kit`
given full by `SimpleWeaponLoadout.GiveKit`, its health TF2's and its pace
TF2's speed scaled so a medium class (300) walks and runs as Sandbox does
(`GM.CombatantPace`). Every team class's sides default to the Soldier; a
team offering none plays `player_combatant` (Sandbox's HL2 set, the tools).

| Role | RED | BLU | Kit | TF2 speed, health |
|---|---|---|---|---|
| Scout | Alyx | a Combine assassin (`police_fem` until the Workshop gives one) | HL2 shotgun, Alyx gun, crowbar | 400, 125 |
| Soldier | rebels (`group03`) | Combine soldier | RPG, shotgun, crowbar | 240, 200 |
| Pyro | BM cleansuit scientist | CS:S gas-mask CT | gluon gun, shotgun, crowbar | 300, 175 |
| Demoman | CS:S Phoenix, Leet | HECU marines | frags, satchels, tripmines, crowbar | 280, 175 |
| Heavy | CS:S Arctic Avenger | Combine Elite | M249, shotgun, fists | 230, 300 |
| Engineer | BM engineers, workers | Civil Protection | shotgun, pistol, crowbar | 300, 125 |
| Medic | rebel medics (`group03m`) | Dr. Mossman (until a HECU medic's model) | medkit, MP5, crowbar | 320, 150 |
| Sniper | CS:S Guerilla | CS:S SAS, SWAT | AWP, TMP, knife | 300, 125 |
| Spy | Barney | G-Man | .357, knife | 320, 125 |

Still to come: the roles' own abilities (a medigun's beam, building
`base_obj`'s objects, disguise and cloak, afterburn) and the gluon gun's
tuning, held meanwhile by `HIT_CAP`.

**CS:S and Black Mesa are untuned, for later.** No weapon should kill from
full health in one hit unless the shot takes high skill. `sv_hits.lua`
already holds every weapon to that as a last word: `Balance.Cap` keeps any
player's or soldier's hit on a fighter under `HIT_CAP` (80%) of its health,
but a skill shot's (a scoped sniper's, a backstab), and turns the rest into
knockback. So an unscoped AWP or a CS:S headshot leaves its victim alive, but
the damage under the cap is CS:S's own (`weapon_balance` leaves a CS:S hit
whole: no range falloff of ours, no crits) and the Black Mesa pack's is the
Workshop's as it ships. Their tuning is damage, range and rate by
`weapon_balance`'s measures, as HL2's has.

`WS.SetTeamClasses` gives RED and BLU every combat class in `team.SetClass`,
the side's class first: at `CreateTeams`, when no game has named a team
class, and on the server again once `game_team_class` has enabled the map's.
A spawn plays as the player's pick among its team's classes not deriving from
`player_spectator`, else the first (`WS.Spectator.PlayClassOf`), else HL2's:
GMod's own teams, outside team play, offer none.

**Each team observes in a player class of its own** (`team.SetClass` in
`GM:CreateTeams`; the class among a team's deriving from `player_spectator`,
marked `IsSpectator`):

| Team | Classes | Its camera |
|---|---|---|
| unassigned | `player_spectator_fixed` | held where it is; neutral points and unassigned players |
| spectator | `player_spectator` | free roam; every point and player |
| RED, BLU | `player_spectator_team`, every combat class (the side's `player_class` first) | its own players and points (an owned control point's), first person and chase, never free roam |

The rules are the classes' methods (`EnterMode`, `MayRoam`, `MayUsePoint`,
`MayWatch`, `WatchesOnDeath`, `PlayerSpawnAsSpectator`), run through
`player_manager.RunClass`; `WS.Spectator` only coordinates. A dead player is
put in its team's spectator class in team play only: outside it the dead wait
in the class they died in, as Sandbox's do. Spawning to observe as anything
but unassigned joins the spectator team, now Wetsands' (1), where the old code
set GMod's `TEAM_SPECTATOR` (1002).

**Not verified:**
- **No live-server run.** The dev server wasn't reachable from the session.
- **The engine's own `m_iTeamNum` is not written.** It is unknown whether
  GMod's `SetSaveValue` reaches it, and whether a client's Lua can read
  it. The NW2 int is the team Lua reads.
- **Two scripted classes answer their own `Team`.**
  `base_nextsoldier_combat` answers its configured team, which the war's
  let-go on death does not clear. `base_nextsoldier` answers from
  `ws_team`.
- **Entities that answer TF2's `GetTeamNumber`** (projectiles, spells,
  hazards) have not been moved onto `Team`.
- **The hostage's rescuers** were checked with `other.Team`. Every entity
  now has one, so an NPC on BLU (a claimed Combine) can rescue.
- **Black Mesa staff** use the refugee hands, unless BMCE registers its
  models itself, with its own hands.
- **The client's team classes** stay as `CreateTeams` set them: only the
  server sets them again once the map loads, so the menu may list the
  classes in another order than the server's, never other classes.
- **The class menu** has not been seen on a client: its layout, the
  preview's camera and the idle sequence are untried.
- **Whether the Workshop addons register their models** is unknown offline;
  either way a player's hands follow the model's registered name.
