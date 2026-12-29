# The headcrab: a player class that burrows out, latches from behind and possesses its victim: plan

Status: built in LuaJIT, phases 1 to 5, 2026-12-24; **nothing of it has run in the game.** The
decisions in §3 are the operator's, taken in conversation that day, the two marked assumed approved
with the build. What was built, where it departs from the phases below, and what a session with a
server must run first are in §7. The kill icon (phase 4) is not built: §7. The reach, the spawn pick,
the burrow's end and the ducked host were rebuilt the same day after an adversary's review: §7 says
each as it now stands.

**No dev server is available to the building session** (the gmod MCP reports no instances). So every
engine name in §2 (model paths, sequence names, attachment and bone names, sound scripts) is
unverified: none of them is in this tree, and each is written from memory of Half-Life 2. The code
keeps all of them in one table of constants, each marked unverified, so a session with a server
corrects them in one place. Nothing else in the code names a model, a sequence, an attachment or a
sound for the headcrab.

**What belongs to a universe** (the operator's working test, said of GMod's medkit in HL2's kit:
"medkit is okay, it uses an hl2 model"): a thing is a universe's own when its model is that game's.
By it the headcrab is HL2's throughout: the crab's model, the rebel bodies it takes, and the HL2
weapons those bodies carry.

The request, verbatim: "please create a new headcrab class where a player spawns by borrowing out of
the ground in a hiding spot and attacks by sneaking up behind someone and latching onto their head.
the headcrab then possess the original player while staying on the original headcrab team. the new
playermodel shows a headcrab at the top of its head."

Paths are under `addons/sandcastle/gamemodes/` unless they name another root. `S/` is
`sandcastle/gamemode/`, `W/` is `wetsands/gamemode/`. Line numbers were read on 2026-12-24 and move.

Not done before writing this: the history search (`dt rag/history search`), which was skipped while
the planning session could write nothing. Run "what decides where a player spawns?" and "what may a
roster class lack (kit, body, role)?" before phase 1.

## 0. The design in one paragraph

Two player classes are the two bodies; there is no state kept on the victim.

- **`player_hl2_headcrab`** (on `player_combatant`, last on HL2 BLU's roster): the crab. HL2's
  headcrab model, a tiny hull, one SWEP, no guns.
- **`player_headcrab_host`** (on `player_combatant`, on no roster): the possessed body. The crab's
  player is switched to it mid-life with `player_manager.SetPlayerClass`. It wears the victim's
  model, skin and bodygroups, carries the victim's weapons, and has an HL2 headcrab prop on its head.
- The player's team never changes, so friendly fire, scoring and spawns follow the headcrab's team
  with no code.
- Death ends it: `SelectSpawnClass` (`W/player_class/player_spectator.lua:281-289`) sets the class
  from the player's pick at every spawn, so the next life is a crab again.
- The victim dies an ordinary, credited death and respawns as usual.
- The attack is a SWEP, `weapon_sand_headcrab`: the rule lives in the entity that owns it, the
  knife's backstab is the precedent, and the kill feed reads the active weapon's class
  (`W/sv_kill_credit.lua:129-136`).
- The pure rules are one library, `W/includes/headcrab.lua`, tested first in LuaJIT.

## 1. Existing facilities

| Need | Covered by | Use |
|---|---|---|
| Roster entry | `team_manager.SetRoster`, `W/sh_universes.lua:42-76` | used |
| Class fields, model by team | `W/player_class/player_combatant.lua:35-43, 94-100` | used; the host overrides `SetModel` |
| "Behind" | `addons/cstrike_weapons/lua/weapons/base_cstrike_melee.lua:71-76` (a flat dot over `BackstabDot`) | the same rule as a pure function on `math.geometry`: the knife's is inline in a SWEP on engine vectors |
| A skill shot | `WS.SkillShot`, `W/sv_hits.lua:48` | used |
| Kill credit, assists, the feed | `W/sv_kill_credit.lua` (the attacker on the DamageInfo is enough) | used unchanged |
| Kill icon | `W/includes/kill_icons_sheet.lua` (weapon class lists, :65, :396) | the SWEP's class added |
| No ragdoll for the victim | `PLAYER:DoDeath` returning true (`player_combatant.lua:85-92`, `S/init.lua:308`) | used |
| Hiding spots | `CNavArea:GetHidingSpots` (`W/includes/trait_soldier.lua:379`, `W/battle_brawlers/sv_posts.lua:140`) | used directly: `wartactics.ambush` and `battle_brawlers/sv_map.lua:40-91` need a running war, which an HL2 map may not have |
| Spawn fallback | `WS.PickSpawn`, `W/sv_teams_spawn.lua:204`, through `GM:PlayerSelectSpawn`, `W/init.lua:221` | unchanged; the crab is moved after it |
| Hull and eyes by body | `gameplay.movement`'s bodies, `W/sh_movement.lua:17-48` | extended: a player class may name its body |
| Class animation hooks | `GM:RunPlayerClass`, `S/shared.lua:396-436` | extended with `CalcMainActivity`, as :407 does `TranslateActivity` |
| A prop on a bone | `ENT:AttachProp`, `W/entities/entities/base_nextsoldier_npc.lua:366-377`; the head bone `ValveBiped.Bip01_Head1` (`S/includes/extensions/player/attributes.lua:15`, `W/cl_bosses.lua:81`) | the same pattern, parented to an attachment, not bonemerged (the crab shares no bones) |
| Networked per-player state | NW2 on the player (`ws_chosen_class`, `player_spectator.lua:233, 274`; `ws_assists`, `sv_kill_credit.lua:21`) | used: `sand_headcrab_state`, an NW2Int |
| State machine | `generator.state_machine` | used for the crab: BURROWING, LOOSE, LEAPING |
| Allies | `team_manager.Allied`, `S/includes/modules/team_manager.lua:43` | used |
| A bot's class | `WS.BotClass`, `W/sv_classes.lua:89-104` | extended with a filter |

New code, and why nothing existing serves: the SWEP (no weapon leaps), the two classes, the pure
library (its tests call no GMod global), and one root glue file.

## 2. Engine facts not verified

None of these is in the tree: a search for `ACT_HEADCRAB_`, `headcrabclassic`, `zombie_classic` and
`burrow` finds nothing but `npc_headcrab` in `S/commands.lua:709`. Each is settled by one `lua_run`
on a dev server, on an HL2 map. Until then each lives in the one constants table (`UNVERIFIED`, in
`W/includes/headcrab.lua`), marked unverified.

| Leaned on | Settle it with | If false |
|---|---|---|
| The crab's model, `models/headcrabclassic.mdl` | `return util.IsValidModel ("models/headcrabclassic.mdl")` | try `models/headcrab.mdl`; with neither the class cannot ship |
| Its sequences (from memory: `burrowout`, `burrowin`, `burrowidle`, `idle01`, `run1`, `jumpattack_broadcast`) and the burrow's duration | `local e = ents.Create ("prop_dynamic") e:SetModel (M) e:Spawn () local t = e:GetSequenceList () e:Remove () return t`, then `SequenceDuration` | no burrow sequence: the crab rises out of the floor by a render offset over a fixed time, its idle playing |
| A model that is not ValveBiped works as a player's, animated by a `CalcMainActivity` sequence override | on a bot: `b:SetModel (M) return b:GetSequenceName (b:GetSequence ()), b:GetHitBoxCount (0)`, and a look from a client | the player keeps an undrawn human model (`SetNoDraw`) and carries a parented `prop_dynamic` crab animated on the server (the `AttachProp` pattern); hits then land on the hull |
| A hull 24 tall and eyes at 14 hold for a player: not stuck, the view not under the floor | `return b:GetHull ()` after a spawn, on both realms; walk it under a 32-unit gap | the duck hull's 36, and a taller crab |
| A head attachment on every body a crab can take (from memory: `eyes`; the bone `ValveBiped.Bip01_Head1` is in the tree) | for each roster model: `return e:LookupAttachment ("eyes"), e:LookupBone ("ValveBiped.Bip01_Head1")` | `FollowBone` on the head bone with a fixed offset; last, GMod's `models/player/zombie_classic.mdl` (from memory) as the host's body, which loses the victim's face |
| A prop parented to a player's head is hidden from that player by `SetPreventTransmit` and seen by everyone else | latch, then ask a client | a client's `RenderOverride` that skips the local player in first person (a small `cl_headcrab.lua`) |
| The headcrab's sound scripts (from memory: `NPC_HeadCrab.Pain`, `.Die`, `.Attack`, `.BurrowOut`) | `return sound.GetProperties ("NPC_HeadCrab.Die")` | wav paths read from `sound.GetTable ()` |
| HL2 maps' nav meshes carry hiding spots | `local n = 0 for _, a in ipairs (navmesh.GetAllNavAreas ()) do n = n + #a:GetHidingSpots (1) end return n` | designed for: the team's ordinary spawn |
| The class menu's `DModelPanel` frames a 16-unit model | open the menu on a client | the class names a `PreviewCamera`, or the menu shows no preview for it, as for `random` (`W/cl_classes.lua:173-175`) |
| `PLAYER:DoDeath` returning true leaves no ragdoll when the kill is a SWEP's `TakeDamageInfo` | phase 4's acceptance run | the ragdoll removed in `PostPlayerDeath` |

## 3. Decisions taken (the operator, 2026-12-24)

| Question | Answer |
|---|---|
| A class on a side, or a team that is all headcrabs | A class on HL2's BLU, the Combine. Not a headcrab team: "staying on the original headcrab team" is the team the headcrab's player was already on |
| What the possessed body is and can do | The victim's own: its model, weapons, ammo, pace and full health |
| How many headcrabs a team may field | No cap |
| A leap that lands on an enemy's front or side | A 10-damage bite |

No cap means a whole side may pick a class that kills at once from behind and takes an armed body
for it. That is accepted, stated in §6, not mitigated by a limit.

**Assumed, not yet confirmed** (the planner's recommendations, not put to the operator):

- **The roster test's `Creature` exception.** `tests/sand_universe_rosters_test.lua` holds every
  roster class to an HL2 player body, three to six guns, health no less than the Scout's 125 and an
  even spread of bots. A headcrab breaks each by design, so a class naming `Creature = true` is held
  to rules of its own (phase 2). This changes a checked criterion; it is the operator's to accept.
- **`BotPlayable = false`.** The class is never handed to a bot: the bots' input controller knows
  guns, not stalking. A bot is still a victim like any player, and a bot that were a host would play
  its guns as usual.

## 4. Phases (each a commit, tests first)

Run the groups touched, never all: `check_lua.sh rounds features ws games`, as each phase names.

### Phase 1: the pure rules

**Test first:** `tests/headcrab_test.lua`. In `tests/suites.lua` add `"headcrab"` to the `features`
group's tests and `G .. "includes/headcrab.lua"` to its sources (:115-127, beside
`zombie_spawner.lua`).

**Add** `W/includes/headcrab.lua`: a plain file returning its table, no GMod global, on
`math.geometry` and `generator.state_machine`, loaded as `includes/zombie_spawner.lua` is (confirm
the convention against that file).

- `UNVERIFIED`: the one table of engine names (§2): the model, each sequence, the attachment and the
  bone, each sound, each with a comment saying it is unverified and how to check it.
- `Behind (victimPos, victimForward, crabPos, minDot)` → boolean. Across the ground, height left
  out: the dot of the victim's facing with the way from the crab to the victim is over `minDot`.
  `BEHIND_DOT = 0.5`, sixty degrees either side of dead astern (the knife's 0.8 is too tight for a
  jump).
- `Reaches (crabPos, headPos, range)` → boolean, in three dimensions. `LATCH_RANGE = 32`.
- `MayLatch { state, allied, victimAlive, victimIsPlayer, victimIsCrab, behind, reaches }` → true,
  or false and one of `REFUSALS`: `NOT_LOOSE`, `ALLY`, `DEAD`, `NOT_A_PLAYER`, `CRAB`, `FRONT`, `FAR`.
- `States`: `BURROWING → LOOSE ⇄ LEAPING`, a `generator.state_machine` spec. `BURROW_SECONDS` (the
  sequence's own duration in game), `LEAP_SECONDS`, `LEAP_COOLDOWN`, `LEAP_SPEED`, `LEAP_UP`,
  `BITE_DAMAGE = 10`.
- `PickSpawn (spots, enemies, rules, randomInt)` → a spot or nil.
  - nil while `rules.fieldOpen` is false (setup, waiting, humiliation), so no crab appears past the
    setup gates;
  - a spot is dropped within `MIN_ENEMY_DISTANCE` (800) of an enemy, where `rules.Sees (enemy, spot)`
    (a port), or where `rules.Barred (spot)` (a port: an enemy's respawn room, a hull that does not
    fit);
  - of the rest, one drawn with `math.choice.Draw` from the `NEAR_COUNT` (4) nearest to any enemy;
    with no enemy, from them all.
- `Possession (victim)` → the record, never changed once made: `{ class, model, skin, bodygroups,
  weapons = { { class, clip1, clip2 } }, ammo = { [type] = count }, walk, run, maxHealth, pos, yaw }`,
  from plain fields. Refused without a model or a class.
- `HEADCRAB_BODY` in `W/includes/gameplay/movement.lua`, beside `TF2` (:17): a hull 12 either way
  and 24 tall (HL2's `HULL_TINY`), `view = 14`, `duckView = 14`, the duck hull the same,
  `stepHeight = 18`, TF2's jump and convars. Tested in the existing movement test (group `games`).

**Accept:** the test fails before the file exists and passes after, with a case for each refusal,
the dot exactly at its threshold, height ignored by `Behind`, `PickSpawn` nil with the field shut and
with no spots, a draw fixed by a fake `randomInt`, and a transition the states do not allow refused.

### Phase 2: the class as a body, with no attack

**Tests first, and here the criteria change** (§3, assumed). In
`tests/sand_universe_rosters_test.lua`:

- a class naming `Creature = true` is held to its own rules: its body in a new `HL2_CREATURES` set,
  its `Kit` exactly `{ "weapon_sand_headcrab" }`, health over 0 and under the Scout's, pace no
  faster than the Scout's;
- new: `WS.BotClass` never answers a class whose `BotPlayable` is false, and the spread test counts
  only the classes bots may play;
- "arms from empty hands with its own kit" (:245) holds for it as it stands;
- :300-313 wants every `player_hl2_*` file on a roster, which is why the host is not named so.

In `tests/cl_classes_test.lua`: the preview of a class naming `PreviewSequence` plays it in place of
`idle_all_01` (`W/cl_classes.lua:32, 180-181`).

**Change:**

- `W/player_class/player_hl2_headcrab.lua`, new:
  - `DisplayName = "Headcrab"`, `Creature = true`, `BotPlayable = false`, no `Role` (none is allowed:
    `W/includes/gameplay/class_roster.lua:17`);
  - `TeamModels = { [WS.TEAM_BLUE] = { the crab's model } }`, `Kit = { "weapon_sand_headcrab" }`, the
    universes' `Loadout`;
  - `MaxHealth` and `StartHealth` 40, pace `GM.CombatantPace.Of (380)`;
  - `Body = gameplay.movement.HEADCRAB_BODY`;
  - `Voice` its own (else a citizen's screams: `S/player_class/player_expressive_base.lua:93-97`);
  - `DoDeath` answering nothing, so the engine ragdolls the crab and no human death is played
    (`player_combatant.lua:90`);
  - `CalcMainActivity` answering a sequence by its state and speed: burrowing out, idle, run, leap;
  - `PreviewSequence`.
- `W/sh_universes.lua:48-54`: `"player_hl2_headcrab"` appended to HL2's BLU, five classes (the test
  allows three to six). Last, so it is never the side's default (`PlayClassOf`,
  `player_spectator.lua:240`).
- `W/shared.lua`: its `Include` and `AddCSLuaFile` lines (the test, :291).
- `S/shared.lua`: `GM:CalcMainActivity (ply, velocity)` asks `RunPlayerClass (ply,
  "CalcMainActivity", velocity)`, then `BaseClass`, as `TranslateActivity` does at :407-417. A
  sequence override is the only way a model without HL2MP's acts animates as a player, and it wins
  over the loser state's hook (`W/sh_core.lua:339`). Its Sandcastle test goes with
  `player_expressive_base` or `player_classes` (group `rounds`).
- `W/sh_movement.lua:34-48`: the body is the player's class's `Body`, or else `Movement.For (...)`,
  in `SetupMove` and in `WS.ApplyMovement` alike. The hook sets the hull again every move on both
  realms, so a hull set anywhere else is undone at once. Tested in a `ws_*` test (group `ws`).
- `W/sv_classes.lua:91`: `WS.BotClass` leaves out classes whose `BotPlayable` is false before
  `ByRole` and `LeastPlayed`. Its precache (:149-151) takes the crab's model with no change.
- `W/sh_footsteps.lua:13`: a class whose `Footsteps` is false answers true and plays nothing. A
  silent crab is what makes sneaking up possible: players' steps are played twice as loud today.
- `W/sv_headcrab.lua`, new root glue, included by hand in `W/init.lua`: `PlayerCanPickupWeapon`
  refuses a crab everything but its SWEP.

**Accept:** the suites pass. On a server, `joinclass player_hl2_headcrab` on BLU of an HL2 map:
`ply:GetModel ()` is the crab's; `ply:GetHull ()`'s maxs z is 24 on the server and the client;
`ply:GetViewOffset ().z == 14`; `ply:GetSequenceName (ply:GetSequence ())` is an idle or a run, not
the reference pose; `WS.BotClass (bot)` is never the crab over sixteen bots.

### Phase 3: spawning by burrowing out

**Tests first:** `headcrab_test` extended for the rules object the class builds; a class test in
`player_classes` (group `rounds`) with a fake player: `PLAYER:Spawn` moves it to the picked spot,
starts BURROWING and ends it after the duration; with no spot it stays at its team spawn and burrows
out there all the same.

**Change** `player_hl2_headcrab.lua`. `PLAYER:Spawn`, after `BaseClass.Spawn`:

- gathers `area:GetHidingSpots (1)` over `navmesh.GetAllNavAreas ()`, once a map, kept on the class
  and dropped at `PostCleanupMap` (`sv_headcrab.lua`);
- builds the ports: `Sees` a trace from an enemy's eyes; `Barred` an enemy's `func_respawnroom`
  (`PointIsWithin`, as `sv_classes.lua:10-16`) or a hull trace that hits; `fieldOpen` from the
  round's state;
- `SetPos`, a random yaw, then BURROWING: frozen, taking no damage, `FL_NOTARGET`, the burrow-out
  sequence, dirt and its sound;
- LOOSE when the sequence ends, told by the class's or the SWEP's `Think`, not a timer loop.

Where the map has no nav mesh or no hiding spots, the field is shut, or every spot is barred, the
crab stays at its team's ordinary spawn and burrows out there.

**Accept:** the tests. On a server with a mesh, twenty spawns: each `GetPos ()` is a hiding spot,
none within 800 of a living enemy, none in a respawn room. On a map with no mesh each is a team
spawn. During setup each is a team spawn.

### Phase 4: the leap and the latch

**Tests first:** `tests/headcrab_weapon_test.lua` (group `features`, whose sources cover
`entities/`), the SWEP's file under a fake engine: a leap sets the velocity and LEAPING; a touch
from behind and in reach deals a lethal `DamageInfo`, the attacker its owner and the inflictor the
weapon; a touch from the front deals `BITE_DAMAGE`; an ally, a crab and what is no player are
refused; a second leap within the cooldown is refused. The kill icons' test, where there is one, for
the new class.

**Add** `W/entities/weapons/weapon_sand_headcrab.lua`, beside `weapon_wrench.lua`: no view model and
no world model; `PrimaryAttack` leaps (shared, predicted). While LEAPING its server `Think` sweeps a
small hull ahead, and the first enemy fighter it meets ends the leap. For a living enemy player
`MayLatch` passes: `WS.SkillShot (victim)`, the `Possession` record made, then
`victim:TakeDamageInfo` of its health and armour (as `base_cstrike_melee.lua:82-89`), so the
friendly-fire rules, invulnerability and kill credit all apply. The possession follows only if the
victim is dead afterwards. Anything else is bitten for `BITE_DAMAGE`.

**Change:**

- `player_combatant.lua:90`: `DoDeath` answers true (no ragdoll, no gibs) when the inflictor is the
  SWEP and the death was a latch, which the latch marks on the victim for that tick.
- `W/includes/kill_icons_sheet.lua`: its icon's line.

**Accept:** the tests. On a server against a bot: from behind, `victim:Alive ()` is false,
`game_events` shows the kill the crab's with the SWEP its inflictor, and there is no ragdoll of the
victim; from the front the victim has 10 less health and lives.

### Phase 5: possession

**Tests first:** in `player_classes` (group `rounds`), over the real class files with a fake player:

- after `Possess (crab, record)` its class is `player_headcrab_host`; its model, skin and bodygroups
  the record's; its place and yaw the record's; its hull the standard body's; its weapons and ammo
  the record's; its pace the record's and its health the record's full health; its team as it was;
- `RunClass "SetModel"` and `"Loadout"` again leave it so. A bot's `EquipKit` runs both
  (`W/entities/nextbots/player_beachbot/init.lua:139-141`), and `player_combatant`'s `SetModel`
  would put the player's own `cl_playermodel` back;
- `SelectSpawnClass` after its death gives the crab's class again;
- the host's class is on no roster, and `PlayClassesOf` never lists it.

**Add** `W/player_class/player_headcrab_host.lua`, included in `W/shared.lua`:

- `SetModel` and `Loadout` read `ply.sandPossession`: the state is on the player entity, so a
  `dev.reload` keeps it, and no file keeps a table of its own;
- its `Spawn` is never reached;
- `EnsureCrab`: a server `prop_dynamic` of the crab's model, parented at the head attachment,
  `DeleteOnRemove`, `SetPreventTransmit (ply, true)` so it does not fill the host's own view, made
  again by `SetModel` where it is missing.

**Change** `W/sv_headcrab.lua`:

- `Possess`: `SetPlayerClass`, the record applied, the crab's SWEP and state cleared;
- `PostPlayerDeath` and `PlayerSpawn` clear the record and remove the prop (as
  `sv_kill_credit.lua:155`);
- `PostCleanupMap` runs `EnsureCrab` for the hosts alive;
- the bots' class timer (`sv_classes.lua:108-122`) skips a host, which it would otherwise respawn
  as the class its team needs.

**Accept:** the tests. On a server after a latch: the crab's player's `GetModel ()` is the victim's,
its `Team ()` unchanged, its `GetPos ()` within a unit of where the victim stood; a `prop_dynamic`
child of the crab's model exists; a teammate's bullet does it no damage and an enemy's does; after
it dies and respawns its model is the crab's and no prop is left over (`#ents.FindByModel` of the
crab's model equals the crabs alive and the hosts alive).

## 5. Judgment calls

Decided by the planner; each could have gone another way.

- Possession as a second player class, not a flag on the crab's class: what reads a player's class
  (the hull, animation, a bot's `EquipKit`, the role lookups) then follows with no special case.
- Who can be taken, at first: players, human and bot. An `npc_nextsoldier` is bitten: it has no
  player class to take over. A host can be latched by an enemy crab as anyone can; a teammate never
  (`team_manager.Allied`).
- The crab's view is first person at 14 units, with no chase camera.
- `BEHIND_DOT` 0.5, health 40, pace 380, `MIN_ENEMY_DISTANCE` 800: placeholders, in the spirit of
  the provisional rosters (`docs/universes-plan.md` §5.1).
- The riskiest step is phase 2, a headcrab as a player's model. With no server, phases 3 to 5 are
  built on it unverified; the first session with a server runs phase 2's checks before anything else.

## 6. Risks

- **Griefing and balance, accepted.** A latch from behind kills at once and gives a free armed body,
  and there is no cap on the class (§3). What stands against it: 40 health, the leap's sound and
  cooldown, a frontal leap worth 10 damage, no spawn in or in sight of enemies.
- **Spawn camping.** A crab coming up near a spawn's exit. `Barred` covers respawn rooms only;
  consider barring spots within `MIN_ENEMY_DISTANCE` of an enemy's spawn point too.
- **Setup time.** A spawn at a hiding spot would put BLU past the setup gates, so `fieldOpen` sends
  crabs to their team spawn until the round is active. Read the exact predicate (`WS.State`,
  `WS.SpawnsOpen`) before phase 3.
- **Objectives: the seam is not found.** Where capture, payload and the flag admit a player was not
  read. A crab 24 units tall hiding on a point is a way to grief. Recommended: a crab captures
  nothing and a host captures as anyone. Find that filter before phase 3, or bring it back to this
  plan.
- **Reading the teams.** A rebel's body on BLU goes against "one team is one universe, for visual
  clarity" (`docs/universes-plan.md` §0). The headcrab on its head is the only tell, and nothing in
  the tree colours a player's model by team (`cl_playercolor` alone, `player_sandcastle.lua:39`).
  Taken as the point of the class.
- **Spectating.** A victim's death camera may show its own body walking off; a spectator in a
  crab's eyes sees from 14 units. Nothing is planned for either.
- **The class menu.** Five buttons on BLU, which `RowScale` fits (`cl_classes.lua:195`). The
  preview is one of §2's unknowns.
- **The kill feed.** Right through the DamageInfo. The victim also drops an ammo pack
  (`W/init.lua:238-241`) while the host keeps its weapons: a small doubling, left alone.
- **A team switch mid-possession.** `sv_teams.lua:37` kills the player, and the death clears the
  record and the prop.
- **A round restart, a map reset.** `game.CleanUpMap` removes the head prop; `PostCleanupMap` makes
  it again, and a respawn clears everything anyway.
- **Dev reload.** The state is on the player entity and NW2, so reloading `sv_headcrab.lua`, the
  classes or the SWEP keeps the crabs and hosts alive. Reload the two class files together.
- **What else assumes a human body.** Voices by model (`sv_voices.lua`), the carry gesture, pickups
  and health kits. Phase 2 covers the voice, footsteps and weapon pickup; anything more that turns
  up comes back to this plan, not a patch where it is found.

## 7. As built (2026-12-24), and what is not verified

Built by tests under LuaJIT with fake engines. No line of it has run on a server: every engine
name is still `Headcrab.UNVERIFIED`'s, from memory.

**Files.** The rules: `W/includes/headcrab.lua` (`tests/headcrab_test.lua`). The classes:
`W/player_class/player_hl2_headcrab.lua`, `player_headcrab_host.lua`
(`tests/sand_headcrab_classes_test.lua`). The weapon: `wetsands/entities/weapons/weapon_sand_headcrab.lua`
(`tests/headcrab_weapon_test.lua`). The server's glue: `W/sv_headcrab.lua` (`WS.Headcrab`: `IsCrab`,
`PickBurrow`, `StartBurrow`, `StartLeap`, `EndLeap`, `AdvanceLeap`, `DescribeVictim`, `Possess`,
`EnsureCrab`). The seams, each generic and asked of the player's class: `Body` (`W/sh_movement.lua`),
`Footsteps` (`W/sh_footsteps.lua`), `SandVoice` (`W/sv_voices.lua`), `PreviewSequence`
(`W/cl_classes.lua`), `BotPlayable` (`W/sv_classes.lua`), `CalcMainActivity` (`S/shared.lua`),
`TakesObjectives` (`S/includes/extensions/util_gameplay.lua`'s `util.CanTakeObjectives`, read by the
capture areas and the flag) (`tests/sand_headcrab_glue_test.lua`; the capture areas by what they
do, `tests/capture_areas_takers_test.lua`).

**Where it departs from the phases above.**

- The hull's numbers are `UNVERIFIED`'s, and the body is `Headcrab.BODY`, made by
  `gameplay.movement.CreateCreatureBody`; `movement.lua` holds no `HEADCRAB_BODY` literal.
- Names follow the style rule: `IsBehind`, `ApproachPoint`, `CreatePossession`, `IsBarred`.
- `MayLatch` passes a crab LOOSE or LEAPING (the latch happens mid-leap); `StrikeOf` says latch,
  bite or pass; `NextState`, `LeapVelocity`, `SequenceFor`, `CanMoveState`, `MoveState` were added.
- The crab's voice is the class field `SandVoice`: Wetsands' combatants do not derive from
  `player_expressive_base`, whose `Voice` is read by something else.
- The class's and the host's tests are `tests/sand_headcrab_classes_test.lua`, not
  `tests/player_classes_test.lua`.
- The world's side of the class (spots, ports, the burrow, the prop, `Possess`) is
  `W/sv_headcrab.lua`'s, reached as `WS.Headcrab`, not kept on the class.
- The burrow's time is the table's constant; `SequenceDuration` is not asked. One thing ends each
  state: the burrow its own one-shot timer (below), a leap the weapon's `Think`.
- A burrowing crab is not frozen (phase 3 said `Freeze`): **The burrow**, below.
- The latch is not "within `LATCH_RANGE` of the head" (phases 1 and 4): **Reach**, below.
- The spawn is not "one of the nearest few" (phases 1 and 3): **Where it comes up**, below.
- A burrow sequence the model lacks plays its idle (the crab still held for the burrow's time). The
  render-offset rise of §2 is not built.
- The no-ragdoll mark is `victim.sandBodyTaken`, the tick of the blow; `player_combatant`'s
  `DoDeath` reads it and does not ask what the inflictor was.
- A crab takes no objective (`TakesObjectives = false`); a host takes them as any player.
- The field is open (§6, setup time) when `WS.Active ()`, not `WS.InSetup ()`, and `WS.State ()` is
  `RND_RUNNING` or `STALEMATE`.
- **Not built: the kill icon.** `W/includes/kill_icons_sheet.lua` is written by
  `.workbench/bin/kill_icons_art.py`, which draws through `photocraft-cli`; the building session had
  none. A headcrab's kill shows TF2's skull until an icon is designed there.

**Fallbacks of §2: built, or only described.**

| Fact | If false |
|---|---|
| The model's path, the sequences' names, the sounds, the hull, the burrow's time and effect | built as a change to `UNVERIFIED` alone |
| A sequence missing | built: its idle; with no idle, the gamemode's own animation |
| The head attachment | built: `FollowBone` on the head bone (`FindHeadMount`); a model with neither shows no crab |
| HL2's meshes carry hiding spots | built: the team's spawn |
| The class menu's preview | `PreviewSequence` built; `PreviewCamera` only described |
| A model that is not ValveBiped as a player's | only described (the undrawn body and parented prop) |
| `SetPreventTransmit` hides the prop from its host | only described (`cl_headcrab.lua`) |
| `DoDeath` true leaves no ragdoll | only described (removal in `PostPlayerDeath`) |
| No burrow sequence at all | only described (the render-offset rise) |

**Leaned on beyond §2, as unverified:** the base gamemode's `GM:Move` asks the player's class
(`player_manager.RunClass (ply, "Move", mv)`) and runs no movement where it answers true, on the
server and in the client's prediction (neither gamemode overrides `GM:Move`; if false a burrowing
crab can walk, and still cannot leap or be hurt); `PostPlayerDeath` runs for a silent death too;
`AddFlags (FL_DUCKING)` with the save value `m_bDucked` holds a player ducked with no key down until
it can stand (`UNVERIFIED.DUCKED_FIELD`); a hull trace meets a player's hull as it would a box, and
`MASK_SHOT_HULL` meets players; a SWEP's `Think` runs every tick of a leap; `Player:SetVelocity` of the
leap lifts a player standing on the ground; `SetLocalVelocity` stops a player; `SetParent (ply,
attachment)` places a prop at an attachment with no offset; `SetupHands` mid-life gives the host hands;
the effect `ThumperDust`; a hull grown from 24 to 72 where the victim stood is not stuck; nothing
puts a host's pace back to its class's.

**Reach** (rebuilt). The first build swept a 24-unit box 32 units ahead of the crab's eyes and
asked for 32 units eye to eye at that first touch. It said here that two hulls side by side are 28
apart: that is GMod's body (half-width 16). The live game's is TF2's (`gameplay.movement.TF2`:
half-width 24, 82 tall, eyes at 72; 62 and 45 crouched), so the hulls' centres are 36 apart at
their nearest, the sweep touched from further still, and a leap from dead astern latched 0.25% of
the time. As built now:

- Each tick of a leap the weapon sweeps the crab's own hull (`Headcrab.BODY`, 24 by 24 by 24, from
  its feet) from where it is, the way it flies, `LATCH_RANGE` = 12 units: a little over one tick's
  flight (450 a second over 66 ticks is 6.8), so contact is contact. The first fighter met ends
  the leap.
- At that contact with an enemy player, from behind is a latch, at any height: at the heels or
  on the head, the crab is on a back and climbs to the head. From the front or the side it is
  the bite. (A second build asked that the crab's eyes be a third of the way up the victim at
  contact, `IsOnBody`; a short hop from close behind does not rise that far, so the sneakiest
  approach bit. That rule, `LATCH_HEIGHT_SHARE` and the refusal `LOW` are gone, and nothing else
  read them.)
- Behind is `IsBehind`, unchanged (across the ground, within 60 degrees of dead astern:
  `BEHIND_DOT` 0.5), asked of where the crab came from, not of where it is: `ApproachPoint`, its
  position taken `APPROACH_BACK` = 48 units back along its flight across the ground. A crab that
  comes over a back and down on the head is past the victim's middle when it touches, and by its
  own position was in front. 48 is further than a crab can be past a victim's middle and still
  touch it (hull half-widths 24 and 12, and the sweep's 12).
- So, by `tests/headcrab_weapon_test.lua` (the real weapon and `LeapVelocity`, flown a tick at a
  time at 66 ticks under 800 gravity against boxes of the TF2 body): a level leap from dead astern
  latches at every distance from the hulls touching (36 units) to 292, standing and crouched
  alike, and falls short from 294; nowhere does it bite. Aimed anywhere from level to 88 degrees
  up, from 36 to 300 units, no leap from dead astern bites. At 30, 45 and 55 degrees off dead
  astern it latches; at 65, from the side and from the front it bites, and lobbed from the front
  it bites wherever it comes down.
- `.workbench/experiments/headcrab_reach/reach.lua` runs the adversary's grid (level ground, dead
  astern, from the hulls touching to 400 units every 2, aimed from -40 to 88 degrees every 2):
  47.7% latch against a standing TF2 body (5,679 of 11,895; the first build 0.25%) and 42.7%
  against a crouched one, with no bite; the rest fall short, pass over, or are still in the air
  when the leap is spent. From 100 to 200 units aimed between -10 and 20 degrees: 100% standing,
  88.5% crouched (the rest pass over the lower body).

Geometry, not play: the numbers are untuned and no server has run them. Bodies do not stop one
another in the test. What a contact from behind still does not latch: one on what is no player
or on another side's crab (a bite), and one by a crab falling straight down with no speed across
the ground, which is judged where it is (`ApproachPoint` has no way to take it back along). A crab
flying the way its victim faces that clips its side came from its rear quarter, and latches.

**Where it comes up** (rebuilt). `PickSpawn`, cheapest first:

1. By arithmetic alone, a hiding spot nearer than `MIN_ENEMY_DISTANCE` (800) to any enemy is
   dropped. The rest are in the band (no further than `MAX_ENEMY_DISTANCE`, 2400, from the nearest
   enemy) or beyond it.
2. Up to `SPAWN_TRIES` (12) spots are drawn at random, without replacement, from the band; from
   those beyond it where the band is empty; from every spot where there is no enemy.
3. The first of the drawn that is not barred (an enemy's respawn room, then a hull trace) and that
   no enemy sees (a line trace an enemy) is the spot. None of them: the team's spawn, though an
   undrawn spot might have passed.

The bound: at most 12 hull traces and 12 line traces an enemy for a spawn, whatever the mesh's
size (a 6,000-spot mesh and 12 enemies: at most 12 and 144), and `ents.FindByClass
("func_respawnroom")` once a pick. The arithmetic of step 1 is still every spot times every enemy,
with no trace. An enemy is a living player in the game or a living fighter that is no player
(`WS.TeamMembers`: a war's soldiers where one runs, none where none does) of any team not the
crab's side. Against a still enemy, 200 spawns over 500 open spots, 150 of them in the band, used
70 by the test's fixed random source (the first build used 4).

**The burrow** (rebuilt). `StartBurrow` records on the player what it set (`ply.sandBurrow`: god
mode and `FL_NOTARGET`, each only where the player had not got it already) and starts one
`timer.Simple (BURROW_SECONDS)`. That timer is the burrow's one owner: it undoes what the record
says and moves a crab still burrowing to loose. Nothing else ends a burrow by time (the weapon's
`Think` ends leaps only, and `Headcrab.NextState` answers for no other state), so a crab whose
weapon never thinks comes out all the same. The timer acts only if the player is valid and its
record is still the one it was started for, so the burrow of a later life is not ended early. A
death and a spawn (`PostPlayerDeath`, `PlayerSpawn`) and a body taken end the record at once,
whatever class or team the player now is; a class or team changed with neither is put right when
the timer comes, at most `BURROW_SECONDS` later. The crab is held by its class's `Move` answering
true while its state is the burrow's, never by `Freeze`, so the round's freeze
(`S/gameplay/rounds_effects.lua`) is neither given nor lifted by a burrow. What the record cannot
tell: god mode or no-target given by something else during the burrow is taken with the burrow's.

**A host under a low ceiling** (built). `DescribeVictim` records whether the victim was ducking.
`Possess`, once the host's hull is its new class's, starts it ducked (`StartDucked`) where the
victim was ducking and the standing hull (`ply:GetHull ()`, a hull trace in place, `MASK_PLAYERSOLID`)
does not fit. A victim taken standing is not traced: it stood there.

**First on a server, in the order that fails fastest** (an HL2 map; `M` the model):

1. `return util.IsValidModel ("models/headcrabclassic.mdl")`. False: try `models/headcrab.mdl`.
2. The sequence list of §2's second row against `UNVERIFIED.SEQUENCES`, and `SequenceDuration` of
   the burrow against `BURROW_SECONDS`.
3. `joinclass player_hl2_headcrab` as a human on BLU: is the model drawn and animated, `GetHull ()`
   12 by 24 on both realms, the view above the floor, the player not stuck, no footsteps.
4. Does it stay put in the ground (its class's `Move`) and become loose after `BURROW_SECONDS` (the
   timer)? `return Entity (1):GetNW2Int ("sand_headcrab_state")`: 1, then 2. Die and switch class
   during a burrow: `return Entity (1):HasGodMode (), Entity (1):IsFlagSet (FL_NOTARGET)`: false.
5. §2's hiding spots count; then respawn mid-round: is it at a spot, out of sight of the enemy?
6. A leap: does it leave the ground, read 3 in the air and 2 on landing?
7. Against a bot from the front: 10 less health. From behind, level, from touching it to 200 units: dead,
   the kill the crab's with `weapon_sand_headcrab`, no ragdoll. If it bites instead, print the crab's `GetPos ()` and `GetVelocity ()`
   and the victim's `GetPos ()` and yaw at the strike: `IsBehind` of `ApproachPoint` said no.
7a. Latch a bot crouched under a ceiling too low to stand: is the host ducked and free to move, and
   does it stand once in the open?
8. After the latch: §phase 5's acceptance (model, team, place, the prop, its `LookupAttachment`).
9. From a client: the prop on the head, unseen by the host; the sounds; the class menu's preview.
10. Die as a host and respawn: a crab again, no prop left over.
