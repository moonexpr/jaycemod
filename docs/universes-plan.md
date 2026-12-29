# Universes: a roster, weapons and soldiers of its own for each game's side: plan

Status: proposed, 2026-12-24. The decisions in §0 are the operator's, taken in conversation that
day; the design in §3 and the phases in §4 are a proposal for review. Phase 1 (§4) is built, 2026-12-24: universes carry rosters, `mixed` holds the nine and
every universe offers it, and §3.5's rename is done for the files it touched; §1 describes the code
before it. Provisional rosters for HL2, CS:S and Black Mesa exist too, 2026-12-24 (§5.1): the operator
asked for them ahead of phase 6's order, to be reworked. Phase 2 (§3.4) is partly built, 2026-12-24,
uncommitted and run in LuaJIT only: the module is `nextbot2.body.acts` (`NB/nextbot2/body/acts.lua`,
`tests/nextbot2_body_acts_test.lua`), the server's alone until a client's file reads it; `sv_jump.lua`
and `sv_body.lua` build their names through it, HL2MP's unchanged. What remains: `sv_weapons.lua`'s
two gestures and Wetsands' callers still ask `GetHoldAct` by a prefix, which reads it as a move of the
module's (a method that takes a move is a new one on the body, not yet designed); its TF2 scheme names
only `STAND`, `RUN` and the three jump phases in the primary, secondary and melee slots; and no body
plays TF2's scheme yet (phase 5). Nothing else below is built.

This is also the hand-off for the session that starts the work. It was written from a session
with no checkout of this repository's `indev` to run: every path and line was read from
`origin/indev` (the parent at `bc6914b4`, Sandcastle at `6513b7e`, NextSoldier at `b8b022b`),
and nothing was run, in LuaJIT or in game. §6 lists what was not verified.

Paths are under `addons/sandcastle/gamemodes/` unless they name another root. `S/` is
`sandcastle/gamemode/`, `W/` is `wetsands/gamemode/`, `NB/` is `addons/nextsoldier/lua/`.

## 0. Decisions taken

| Question | Answer (the operator, 2026-12-24) |
|---|---|
| What keeps each game's identity | A game's characters, weapons and animations stay together. No class is dressed from one game and armed from another |
| The name | A team class becomes a **universe** (`team_class/` and its names: §3.5) |
| What a universe owns | Its sides, spawns and NPCs, as a team class does today, and now its **roster** (the player classes a side may pick), their weapons, and its soldiers |
| How many classes | TF2 has its nine. Every other universe has its own set, of whatever size suits it |
| Teams | One team is one universe, for visual clarity |
| Today's nine mixed roles | Retired from the universes, but kept: a roster of their own for Deathmatch or arena games |
| NextSoldier's soldiers | They follow: a soldier on a side wears that universe's body and weapons |
| TF2's bodies | Played natively, on TF2's own skeleton and animations. Not recompiled to ValveBiped (§2.3) |

It follows the operator's framing of 2026-12-22 (`CLAUDE.md`): "Sandcastle is kind of a Super
Smash Bros of the Source Engine, many worlds coming together to experience the gameplay housed
in one universe". That sentence calls the games *worlds* and Sandcastle the *universe*; this
plan uses *universe* for a game, as the operator chose two days later. Ask before writing the
name into code if the two should agree.

**Assumed, not yet confirmed:** "one team is one universe" lets RED and BLU be different
universes (TF2 against the Combine). The operator was told of this reading and did not object.
Today one team class supplies both sides (§1). Phase 1 does not depend on the answer; phase 4
does. Ask before building phase 4.

## 1. What exists today

**Team classes (Sandcastle's).** `S/team_class/{hl2,cstrike,blackmesa}.lua` each register with
`team_manager.RegisterClass (name, { sides = { [RED] = { spawns, player_class, owns }, [BLUE] =
... } })`. Every side names `player_class = "player_sandcastle"`.
`S/gamerules/game_team_class.lua` is the base of the games that name one
(`GetRules ().team_class`); `game_hl2`, `game_cstrike` and `game_blackmesa` register through its
`Played (name, teamClass)`, and each is enabled where the map has a spawn of either side.
`team_manager.Current ()` and `SideOf (team)` (`S/includes/modules/team_manager.lua`) read the
one class the games name: one universe for both sides. A TF2 map names none.

**The roster (Wetsands').** `W/shared.lua` holds `WS.COMBAT_CLASSES`, the nine
`player_combatant_<role>`, and overrides `GM:SetTeamClasses` to give RED and BLU all nine,
whatever the map's team class. The class menu (`W/cl_classes.lua`) and the server's pick
(`W/sv_classes.lua`) read `team.GetClass`. So the roster is one list for every map.

**The mixing.** Each role is TF2's in name, pace and health, and dressed and armed from several
games at once. The Scout (`W/player_class/player_combatant_scout.lua`) wears Alyx on RED and
`police_fem` on BLU, and carries `weapon_shotgun`, `weapon_xm1014`, `simple_hl2e_alyxgun`,
`weapon_fiveseven`, `weapon_mac10` and `weapon_crowbar`. A role names its bodies in `TeamModels`
(team -> paths) and its weapons in `Kit`; `player_combatant.lua`'s `ModelOn` and `SetModel` dress
the player.

**Player animation.** `S/shared.lua`'s `GM:TranslateActivity` (line 390) asks a running gesture,
then the player's class (`RunPlayerClass`), then the base gamemode; `GM:UpdateAnimation` (line
413) runs the base and then the class. `player_expressive_base` already has both methods (the
noclip swim). Two things answer before a class can: the hook `ws_loser_state`
(`W/sh_core.lua:339`, a `hook.Add`, so it runs ahead of the gamemode function) and the carry
gesture (`S/gestures/player_use.lua:437`). Both return HL2MP activities.

**Soldier animation.** `NB/entities/base_nextbot2/body/sv_body.lua` builds every act's name as
`ACT_HL2MP_<MOVE>_<HOLD>` (`HOLD_ACT_NAMES`, `GetHoldAct`, lines 27 to 302); `sv_jump.lua` and
`base_nextsoldier/sv_weapons.lua` do the same for jumps and attack and reload gestures. A soldier
takes its model from `WS.PlayerModels` (`W/sh_player_models.lua`, by category).

**TF2 weapons.** None on `indev` but `tf_weapon_spellbook`. Pull request 18
(`claude/tf2-hands-retarget-addon-pfii4e`, `addons/tf_weapons`, open, last pushed 2026-11-15)
has one, the Scattergun: §2.2.

## 2. What was studied

### 2.1 The Workshop addon (item 2762448732, "Team Fortress 2 Playermodels and Weapons")

Downloaded and read; none of it is copied here. It ships no model: 63 Lua files, sounds and HUD
materials. It needs TF2 mounted, and registers `models/player/<class>.mdl` straight from the
mount. What makes them play as player models:

- **Registration.** `player_manager.AddValidModel` and `AddValidHands`, the hands TF2's
  `models/weapons/c_models/c_<class>_arms.mdl`.
- **Activities.** GMod's base gamemode already asks for `ACT_MP_STAND_IDLE`, `ACT_MP_RUN` and
  the rest, which are TF2's own. A `TranslateActivity` hook maps each, by the weapon's hold type,
  to TF2's slot variant (`ACT_MP_RUN_SECONDARY`), or to a sequence looked up by name
  (`run_ITEM2`) and turned back into its activity.
- **Pose parameters.** An `UpdateAnimation` hook sets `body_pitch` and `body_yaw` (HL2MP models
  use `aim_pitch` and `aim_yaw`) and turns the body after the eyes with a lag, by
  `SetRenderAngles`.
- **The rest.** `SetupPhonemeMappings` by class for lip sync, and footstep, pain and death sounds.

Its weapons are SWEPs whose viewmodel is the class arms. It says of itself that it "does not
support weapons with ValveBiped bones": TF2's skeleton is `bip_*`, so an HL2 or CS:S world model
has nothing to bonemerge onto. Its code is a 4,200-line chain of model and hold-type
comparisons run for every player every frame; take the mechanism, not the code.

### 2.2 Pull request 18, `addons/tf_weapons`

It goes the other way: TF2 weapons in a Sandbox player's own ValveBiped hands, by retargeting
and then recompiling viewmodels. What it has that this plan uses:

- `tf_weapon_base` and `tf_weapon_scattergun`: the class arms as the viewmodel, the c_model
  bonemerged, the arms' sequences played by activity name.
- Each weapon names its third-person acts: `SWEP.TFPlayerModel` and `SWEP.TFPlayerAnimations =
  { stand = "ACT_MP_STAND_PRIMARY", run = "ACT_MP_RUN_PRIMARY", ... }`.
- `tf_weapons/activities.lua`: a model's activity names to ids, read once a model and cached.

Its unfinished part is the retarget: third person fails its gate in three places, the DynaBase
route is not started, `studiomdl` has not run, and nothing has run in GMod. A player on a
native TF2 body needs none of the retarget. The branch conflicts with `main`, targets `main`
where work now merges to `indev`, and keeps its tools in `.devtools/bin/`, which is now
`.workbench/bin/`.

### 2.3 Recompiling TF2's bodies to ValveBiped: considered, set aside

It would let TF2's characters hold any game's weapons and play any HL2MP animation with no seam
in code, at the price of TF2's own motion and of shipping reshaped Valve models. It buys the
intermixing §0 rules out, so it is not the plan. It would be the answer again if the operator
later wants TF2 bodies in the mixed roster.

## 3. Design

### 3.1 A universe names its roster

The mechanism stays Sandcastle's and the classes stay the derived gamemode's: Sandcastle cannot
name a Wetsands player class. So a side's roster is added from Wetsands, by universe name and
team, and `GM:SetTeamClasses` in `W/shared.lua` reads the side's roster where it reads
`WS.COMBAT_CLASSES` today. Whether that is a second registration call on the manager or a field
a Wetsands file adds to the registered sides is for the implementing session to decide against
`team_manager`'s code and `tests/team_manager_test.lua`.

A universe's roster also says what its soldiers wear, where they read `WS.PlayerModels` today.

### 3.2 The mixed roster

The nine `player_combatant_<role>` files stay as they are and become the roster of one more
universe, `mixed`. Until a universe has a roster of its own it offers `mixed`'s, so phase 1
changes nothing a player sees. A Deathmatch or arena game names `mixed` as `game_hl2` names
`hl2`. No such game exists yet; writing one is outside this plan.

### 3.3 TF2's universe: bodies played natively

- **Registration:** a new `W/sh_tf_models.lua`, included by hand in `W/shared.lua` beside
  `sh_blackmesa_models.lua`, which is the precedent (a named list, each registered with its
  hands). `sv_classes.lua` finds hands through `player_manager`, so precaching needs no change.
- **The seam:** `PLAYER:TranslateActivity` and `PLAYER:UpdateAnimation` on the TF2 classes'
  shared parent class. Each asks `BaseClass` first, since `player_expressive_base` has both.
- **The acts:** from the active weapon's `TFPlayerAnimations`, resolved by name once a model
  (pull request 18's `activities.lua`). No hold-type table: every weapon a TF2 class carries is
  a TF2 weapon and names its own acts.
- **The loser state and the carry gesture** must have TF2 answers (`ACT_MP_*_LOSER` exist in
  TF2's models) or step aside for a TF2 body, since both answer before the class (§1).
- **Without TF2 mounted** a client sees error models. Decide what such a client is shown before
  the TF2 universe ships; `IsMounted ("tf")` is the test.

### 3.4 One naming rule for players and soldiers

A body plays one of two schemes: HL2MP's `ACT_HL2MP_<MOVE>_<HOLD>` on ValveBiped, or TF2's
`ACT_MP_<MOVE>_<SLOT>` on a TF2 skeleton. Soldiers follow, and NextSoldier reads nothing of
Wetsands, so the rule lives where both reach it: a pure module in NextBot2's body collection
(`NB/nextbot2/body/`), holding names only, never `ACT_` globals, so LuaJIT tests it.
`base_nextbot2/body/sv_body.lua`, `sv_jump.lua` and `base_nextsoldier/sv_weapons.lua` ask it in
place of their own string building, and the TF2 player class asks the same module. Check the
rank this needs in `tests/foundation_layers_test.lua` before placing it.

### 3.5 The rename

Rename by meaning, as each file is rewritten, never as a pass of its own (the rule `CLAUDE.md`
gives for `ws` to `sand`). New names in Wetsands say `sand`, not `ws`.

| Today | Becomes |
|---|---|
| `S/team_class/` | `S/universes/` |
| `team_manager.RegisterClass`, `GetClass`, `Current`, `SideOf` (a team class's) | their universe names; whether universes stay in `team_manager` is the implementer's call |
| `game_team_class`, `GAME.TeamClass`, `GetRules ().team_class`, the hook `sc_team_class_games` | `game_universe`, `Universe`, `universe`, `sc_universe_games` |
| `docs/team-classes-plan.md` | kept as history; this document is the current design |

Not part of it: `GM:SetTeamClasses` and `team.SetClass` (GMod's name for a team's *player*
classes, which is the roster) and `Spawns.TeamClasses` in `W/battle_brawlers/` (entity classes).

## 4. Phases (each a commit, tests first, merged to `indev` as `CLAUDE.md` says)

1. **Roster per side, and the name.** Universes carry rosters; `mixed` holds today's nine and
   every universe offers it; `SetTeamClasses`, the class menu and the server's pick read the
   side's roster; the rename of §3.5 rides with the files touched. Behaviour is unchanged, and
   every check is LuaJIT's (`tests/team_manager_test.lua`, `cl_classes_test.lua`,
   `player_classes_test.lua`, `player_combatant_roles_test.lua`). **Start here: it needs no
   game, no TF2 and no answer still open.**
2. **The act-naming module** (§3.4) with its tests, and the soldier's three files moved onto it.
   Behaviour unchanged for HL2MP bodies; the TF2 scheme is tested by name only.
3. **TF2's weapons.** Bring `addons/tf_weapons` to `indev`: the base, the Scattergun and
   `activities.lua`, without the retarget tools unless they are wanted, `.devtools/` moved to
   `.workbench/`. Then the stock set, three a class (27 with the Spy's and Engineer's extras
   beyond that): the long pole of the whole plan.
4. **TF2's universe for players** (§3.3): `universes/tf.lua`, nine classes, the seam, the loser
   and carry answers. Needs a dedicated server with TF2 mounted and a client to look at it.
5. **TF2's soldiers:** a soldier on a TF2 side wears its universe's body and weapons.
6. **Each other universe's own roster,** one at a time, as the operator writes them (§5).

## 5. Open: the operator's to answer

Each open item here and in §6 that work depends on is a parked `discourse` record under
`.workbench/questions/` (`discourse list --all`): take one up with `discourse resume ID`.

- **The rosters of HL2, CS:S and Black Mesa.** Which classes each has, their bodies, kits, pace
  and health. Provisional ones now exist (§5.1), invented by an agent at the operator's request on
  2026-12-24 ("Please provide provisional rosters. We can always rework these ideas later"), which
  overruled this item's earlier "Nothing here invents them". They are to be reworked: every name
  and number in §5.1 is a placeholder the operator has not chosen. A map that names no universe (a
  TF2 map) still offers `mixed`.
- **May the two teams be different universes** (§0), and if so what decides each side's: the
  map's spawns as now, a vote, or the server.
- **Which universe a TF2 map plays** once `tf` exists: `tf` on both sides is the natural
  default, and it is a change in what every TF2 map looks like.
- **A client without TF2 mounted** (§3.3).
- **Worlds or universes** (§0).

### 5.1 The provisional rosters (2026-12-24)

`W/sh_universes.lua` sets them (`team_manager.SetRoster`), a class a file,
`W/player_class/player_<universe>_<class>.lua`, on `player_combatant`. The first of a side is the
class its players play until they pick. Pace is the TF2 speed given to `GM.CombatantPace.Of` (the
nine run from the Heavy's 230 to the Scout's 400); health from the Scout's 125 to the Heavy's 300.
Role is the one of TF2's nine the class stands in for where the nine are still asked for (the
bots' preset rosters, the war's medics and snipers: `gameplay.class_roster`), or none.
`tests/sand_universe_rosters_test.lua` holds every row to its universe's own bodies and weapons.

| Universe, side | Class (`player_...`) | Body | Kit | Pace | Health | Role | Why |
|---|---|---|---|---|---|---|---|
| HL2, RED | `hl2_rebel` "Rebel" | `group03/` (15) | `weapon_smg1`, `weapon_shotgun`, `weapon_pistol`, `weapon_frag`, `weapon_crowbar` | 300 | 150 | soldier | The resistance's rank and file: the side's default all-rounder |
| HL2, RED | `hl2_rebel_medic` "Rebel Medic" | `group03m/` (15) | `weapon_medkit`, `weapon_smg1`, `weapon_pistol`, `weapon_crowbar` | 320 | 125 | medic | HL2 has rebel medics and bodies for them; the medkit is GMod's on HL2's own model, which the operator allows (2026-12-24) |
| HL2, RED | `hl2_alyx` "Alyx" | `alyx` | `weapon_shotgun`, `weapon_pistol`, `weapon_357`, `weapon_crowbar` | 360 | 125 | scout | The one fast, frail rebel body; stock weapons only, her own gun being the Workshop's |
| HL2, RED | `hl2_barney` "Barney" | `barney` | `weapon_ar2`, `weapon_rpg`, `weapon_pistol`, `weapon_crowbar` | 280 | 175 | heavy | The last rebel body the tree names carries the side's heavy weapons |
| HL2, BLU | `hl2_combine_soldier` "Overwatch Soldier" | `combine_soldier` | `weapon_smg1`, `weapon_shotgun`, `weapon_pistol`, `weapon_frag`, `weapon_stunstick` | 280 | 175 | soldier | The Combine's rank and file: the side's default |
| HL2, BLU | `hl2_combine_elite` "Overwatch Elite" | `combine_super_soldier` | `weapon_ar2`, `weapon_pistol`, `weapon_frag`, `weapon_stunstick` | 250 | 225 | heavy | HL2's Elite: the pulse rifle, the side's most health and least pace |
| HL2, BLU | `hl2_combine_guard` "Prison Guard" | `combine_soldier_prisonguard` | `weapon_shotgun`, `weapon_pistol`, `weapon_slam`, `weapon_stunstick` | 280 | 175 | demoman | Nova Prospekt's guards carry shotguns; the SLAM gives the side laid explosives |
| HL2, BLU | `hl2_metrocop` "Civil Protection" | `police`, `police_fem` | `weapon_smg1`, `weapon_pistol`, `weapon_stunstick` | 340 | 125 | scout | The Combine's light, fast body |
| HL2, BLU | `hl2_headcrab` "Headcrab" | `headcrabclassic` (`models/`, not `models/player/`; unverified) | `weapon_sand_headcrab` (its own leap; no gun) | 380 | 40 | none | A creature, not a soldier (`Creature`): burrows out at a hiding spot, takes an enemy's body by a leap onto its head from behind. Last on the roster, never a bot's (`BotPlayable = false`). `docs/headcrab-class-plan.md` |
| CS:S, RED | `cstrike_t_rifleman` "Rifleman" | `phoenix`, `arctic` | `weapon_ak47`, `weapon_glock`, `weapon_hegrenade`, `weapon_knife` | 300 | 150 | soldier | The Terrorists' rifle and pistol: the side's default |
| CS:S, RED | `cstrike_t_rusher` "Rusher" | `leet` | `weapon_mac10`, `weapon_m3`, `weapon_elite`, `weapon_flashbang`, `weapon_knife` | 340 | 125 | scout | Close range on the Terrorists' own SMG and pistols |
| CS:S, RED | `cstrike_t_marksman` "Marksman" | `guerilla` | `weapon_g3sg1`, `weapon_scout`, `weapon_deagle`, `weapon_knife` | 290 | 125 | sniper | The Terrorists' own auto-sniper |
| CS:S, BLU | `cstrike_ct_rifleman` "Rifleman" | `urban` | `weapon_m4a1`, `weapon_usp`, `weapon_hegrenade`, `weapon_knife` | 300 | 150 | soldier | The Counter-Terrorists' rifle and pistol: the side's default |
| CS:S, BLU | `cstrike_ct_pointman` "Pointman" | `swat` | `weapon_tmp`, `weapon_m3`, `weapon_fiveseven`, `weapon_flashbang`, `weapon_knife` | 340 | 125 | scout | The Rusher's mirror on the Counter-Terrorists' own SMG and pistol |
| CS:S, BLU | `cstrike_ct_marksman` "Marksman" | `gasmask` | `weapon_sg550`, `weapon_scout`, `weapon_deagle`, `weapon_knife` | 290 | 125 | sniper | The Counter-Terrorists' own auto-sniper |
| Black Mesa, RED | `blackmesa_worker` "Construction Worker" | `cwork`, `cwork_female`, `construction_worker` | `weapon_bmesa_mp5`, `weapon_bmesa_glock`, `weapon_bmesa_satchel`, `weapon_bmesa_crowbar` | 280 | 175 | demoman | The staff's sturdiest bodies: the side's default, with satchels |
| Black Mesa, RED | `blackmesa_engineer` "Engineer" | `engineer`, `engineer_female` | `weapon_bmesa_shotgun`, `weapon_bmesa_glock`, `weapon_bmesa_tripmine`, `weapon_bmesa_crowbar` | 300 | 150 | engineer | Holds ground with tripmines, until anything can be built |
| Black Mesa, RED | `blackmesa_scientist` "Scientist" | `scientist_cleansuit` | `weapon_bmesa_tau`, `weapon_bmesa_357`, `weapon_bmesa_crowbar` | 300 | 125 | none | The lab's own weapon on the lab's own body; none of TF2's nine is it |
| Black Mesa, BLU | `blackmesa_marine` "Marine" | `marine`, `marine_old` | `weapon_bmesa_mp5`, `weapon_bmesa_glock`, `weapon_bmesa_frag`, `weapon_bmesa_crowbar` | 280 | 175 | soldier | The HECU's rank and file: the side's default |
| Black Mesa, BLU | `blackmesa_grenadier` "Grenadier" | `yukon/hecu/hecu_01_player`, `hecu_02_player` | `weapon_bmesa_rpg`, `weapon_bmesa_shotgun`, `weapon_bmesa_frag`, `weapon_bmesa_crowbar` | 250 | 200 | heavy | The HECU's heavy weapons on the second addon's bodies |
| Black Mesa, BLU | `blackmesa_sharpshooter` "Sharpshooter" | `marine_romka` | `weapon_bmesa_crossbow`, `weapon_bmesa_357`, `weapon_bmesa_glock`, `weapon_bmesa_crowbar` | 300 | 125 | sniper | The pack has no sniper rifle, so its crossbow |

**Bots' classes.** A bot takes the class filling the next place of TF2's preset roster its teammates
leave open, by Role; once they fill every place its side's classes can (three to six on these rosters,
twelve on mixed), it takes the offered class the fewest teammates play, the earlier offered on a tie, so
the answer is the same however often it is asked while its team stays as it is, and a side spreads evenly
over its roster. Known limits: beyond the preset places the spread is even, not weighted, so a three-class
CS:S side settles at a third marksmen, each of whom the war enlists as a sniper, where mixed gave one in
twelve; a human with no pick is counted as no class, though they play the side's first; and bots waiting
in their spawn room change class to rebalance when a teammate's pick changes.

**The headcrab's host.** The body a headcrab takes is a second class, `player_headcrab_host`, on no
roster: no one picks it or spawns as it, and it wears its victim's model and carries its victim's weapons
on the headcrab's own team, so on an HL2 map a BLU player can wear a RED body (the headcrab prop on its
head is the tell). The roster test holds the headcrab apart from the soldiers by its `Creature` field
(one weapon, a body outside `models/player/`, health under the Scout's) and loosens nothing for the rest.

Bodies are `models/player/<name>.mdl` for HL2 and CS:S (GMod's own) and `models/humans/pm/<name>.mdl`
or the path given for Black Mesa (the Workshop's, `W/sh_blackmesa_models.lua`).

What shaped them, and what to rework first:

- **Only what the tree already named.** A body or weapon was used only where a file here already
  names it. That is why CS:S has three classes a side (the tree names three Counter-Terrorist
  bodies; GMod's fourth, the GIGN's, is named nowhere here) and why HL2 has neither a sniper nor a
  Combine medic (no body left for one: no body is worn by two classes of a side).
- **Black Mesa is the weakest.** Its bodies and its weapons are both the Workshop's: named here
  from `sh_blackmesa_models.lua` and `player_class/simple_weapon_loadout.lua`, with no file of
  either in the tree to check a path or a class name against. Which HECU body is which class was
  chosen blind. The pack has no knife and no sniper rifle, so the HECU's melee is a crowbar and its
  sharpshooter carries a crossbow. The gluon gun is left out, as the loadout helper leaves it.
- **The sides are not balanced against each other,** nor against `mixed`. Nothing was played.
- **CS:S's side-exclusive guns** follow CS:S's buy menu as remembered, not a file in this tree.
- **NextSoldier's NPC soldiers do not follow a roster yet** (§0's "they follow" is phase 5 for TF2
  and unplanned for these): they still read `WS.PlayerModels` and the war's kits. Bot players do
  follow: they play their side's roster as players do.
- **The server precaches every roster's bodies on every map** (`sv_classes.lua`, as it did the
  nine's): one more model than before, the Combine's prison guard.

## 6. Not verified

- Nothing was run. No test, no server, no client.
- That TF2's player models carry `ACT_MP_*_LOSER` and every act §3.3 leans on: read them with
  Model Viewer (`cl_model_viewer models/player/scout.mdl`) or pull request 18's `mdl_rig.py`.
- That the carry gesture's acts are absent from a TF2 body (assumed from the skeleton).
- ~~That `team_manager` can take a roster from a derived gamemode without a change to its
  registration (§3.1).~~ Answered, 2026-12-24
  (`.workbench/questions/2026-12-24-can-a-derived-gamemode-add-a/`): registration keeps the caller's
  table, so a field added to it would be read, but it is lost when the universe is registered again
  and gives a map of no universe nothing. So a roster is a second call, `team_manager.SetRoster
  (universe, team, classes)`, kept apart from the registered table; `W/sh_universes.lua` sets
  `mixed`'s, and `GM:GetTeamRoster (team)` is the team's side's or else `mixed`'s.
- The provisional rosters (§5.1) in game: no server and no client ran them. That each body and
  weapon exists as named, that a kit's ammo fills, how a client's class menu looks with three or
  four classes, and that a client's team classes follow the universe in time (it asks each Think,
  `GM:FollowUniverse`, once `game_manager.Enable`'s globals arrive: a class menu already open as
  they arrive keeps the old row until it is opened again).
- Pull request 18's own list of what it has not verified still stands.
- The local checkout these notes began from was 42 commits behind in Sandcastle; everything
  above was re-read from `origin/indev`, but line numbers move.
