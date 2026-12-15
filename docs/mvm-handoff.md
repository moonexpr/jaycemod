# Mann vs. Machine: handoff

Written 2026-12-13 for the session that takes this on. The plan, its decisions
and what each slice built are `docs/mvm-plan.md`: read it first. This file is
only what comes next and what the last session knows that the plan does not say.

**The work, in order:** fix the three defects the first run in the game found
(§2), then slice 4, Wetsands' CTF defense (§3).

**Done since (sandcastle#14, this PR), each checked on instance 2, Sandcastle on
`mvm_decoy`:**

- §2.1: `tf_populator` claims a spawn point a player fits at (TF2's
  `IsSpaceToSpawnHere`, players counted) for each invader, one a place; a group
  spawns as far as there are places. No overlapping invaders over waves 1 to 4.
- Found on the way: dead invaders were respawned by GMod outside an active round
  and put down again every 2 s. They now never respawn by themselves
  (`PlayerDeathThink`), and a round reset leaves a team the game's
  `RespawnTeams` gives away (23 stray spawns per reset before, 0 after).
- §2.2, the PROMPTER's call: a game's rules may name a robot's player class
  (`InvaderClass(class)`); where none is named, as in Sandcastle, the robot has
  its TF2 class's health and speed (`tf_populator`'s `CLASSES`). Wetsands'
  `game_mvm` (slice 4) answers `InvaderClass`.
- §2.3: `tank_boss` drives the path_tracks, sounds TF2's alerts, shows its
  damage and deploys its bomb; the map's `boss_deploy_relay` then gives BLU the
  round, and the wave restarts. Killed, its wave ends. The waves run only while
  a round is played. It drives itself, on the world's ground: GMod's NextBot
  locomotion stopped at the spawn's forcefield.
- The PROMPTER's rules from this work: an entity's rules and data live in the
  entity; `includes/` is for libraries only, `includes/modules/` for global
  ones. So the waves are `game_mvm`'s (its model and director, TF2's
  CPopulationManager), `popfile` a global library, `tf_populator` the map's side.

Seen since on the new structure (instance 2, `mvm_decoy`, invaders killed by
a test hook): the Tank delivered (BLU's round in 82 s, wave 3 again) and killed
(its wave ended); the last wave (8) ended in 54 s, RED given the round and the
schedule back at wave 1; an invader carrying the bomb onto the hatch gave BLU
the round in a second (the map's own I/O, reason 4) and the wave began again.

Left of §4: humans under the caps, a bot kicked for a human, the team menu
(each needs a client on the server); and whether `game_ctf`, still active
beside `game_mvm`, announces the bomb's capture in its own words.

## 1. Where it stands

Slices 1 to 3 and the reader's leniency fix are merged: sandcastle#11 and #12,
jaycemod#43 and #44. Both repos' `main` hold all of it; nothing is open.

Below, `S` is `addons/sandcastle/gamemodes/sandcastle`, `W` is
`addons/sandcastle/gamemodes/wetsands/gamemode`.

| Layer | File | Job |
|---|---|---|
| Reader | `S/gamemode/includes/modules/popfile.lua` | `popfile`, a global library beside `keyvalues`: a popfile's text into waves, wave spawns, spawners, missions; `pop.warnings` |
| Game | `S/gamemode/gamerules/game_mvm.lua` | TF2's CPopulationManager: the waves' model (`GAME.Population`) run on the invaders' slots, the orders they hold, begun and reset with the round, run only in a played round; caps, fill, bots, the put-down and held-dead rules |
| World | `S/entities/entities/tf_populator.lua` | The map's side, the game's `WORLD`: reads the popfile, spawn points, invaders spawned (TF2 class or the game's `InvaderClass`), a Tank made, events fired |
| Tank | `S/entities/entities/tank_boss.lua` | TF2's CTFTankBoss, its rules in the entity; its death is GMod's `OnNPCKilled` |

Sandcastle is a base and reaches nothing of Wetsands
(`tests/ws_sandcastle_stands_alone_test.lua`). That rule decides where two of
the three fixes can live.

## 2. The three defects

Each is a test first, watched failing, in the layer that owns the rule. None of
the three was looked into past what the run showed: the causes below marked
"read" were read in the source, the rest is inference to be checked.

### 2.1 Two invaders spawn inside each other

Read: `world:Spawn` in `tf_populator.lua` picks `places [math.random (#places)]`
and sets the position. Nothing asks whether the place is clear, and
`world:Placeable` only counts places.

TF2 asks. Its spawner fails when no place has room and the wave spawn tries
again on a later tick (`tf_populator_spawners.cpp`, `IsSpaceToSpawnHere`; the
source the last session read from is gone with its scratchpad, so fetch
Valve's again rather than trust this line). The model already has the
mechanism: `Advance (now, placeable)` holds back a wave spawn with nowhere to
spawn. So the fix is in the world alone: `FindSpawnPlaces` leaves out a place a
player's hull does not fit at now, and both `Placeable` and `Spawn` then see
the same list. `tests/tf_populator_test.lua` fakes the world's entities; the
hull trace needs a fake there.

Blind spot: 26 invaders on a map with a handful of `spawnbot` points will now
arrive slower than the popfile's `SpawnCount` asks. That is TF2's behaviour
too, but check a wave's length before and after rather than assume it.

### 2.2 Every bot has 100 health: no class is applied

Read: `world:Spawn` applies the spawner's `health` and `scale` and nothing
else, then runs the hook `PopulationSpawned (ply, order)`. The reader puts the
class on `order.spawner.class`. A popfile names `Health` only for giants and
bosses, so a common robot gets whatever `ply:Spawn ()` gave it.

The obstacle: the TF2 classes are Wetsands' (`W/player_class/player_combatant_*.lua`).
Sandcastle's `player_class/` has `player_sandcastle`, `player_sandbox`,
`player_builder` and no TF2 class, and may not name Wetsands'. So Sandcastle
cannot give a Scout 125 health without either a table of TF2's class healths
in the base gamemode or a seam the derived gamemode fills.

Recommended: a rule on the game, as its others are, `InvaderClass (className)`
→ a `player_manager` class name or nil; `tf_populator` sets it before
`ply:Spawn ()` when the rule answers. Sandcastle's `game_mvm` answers nil
(plain Sandcastle robots stay as they are, and the plan's slice 3 limits say
so); Wetsands' `game_mvm`, which slice 4 makes anyway, answers
`player_combatant_<class>`. This is a product call as much as a technical one
(should plain Sandcastle's robots differ by class at all?): put it to the
PROMPTER with AskUserQuestion before building it.

### 2.3 A Tank's wave is over in seconds

Read: `world:SpawnObject` says once that a Tank is not made here and returns
false, which the director counts as dead at once. Wave 5 of `mvm_decoy` is a
Tank's, so it ended about 16 seconds in. The notice goes through
`ErrorNoHalt`, so it counts as a Lua error with a stack: it is not one.

The reader already keeps what a Tank needs (`health` 50000, `speed` 75, `name`,
`skin`, `startingPathTrackNode`, its `OnKilledOutput` and
`OnBombDroppedOutput`). What is missing is the entity: a boss that follows the
map's `path_track`s from its starting node, takes damage, fires its outputs,
and tells the director `ObjectDied (id)` when it dies (`populator.lua` has
that method). Reaching the last track is the bomb delivered: the defenders
lose, through `round_manager` as a flag capture does.

This is the largest of the three and the plan called tanks "their own slice
when reached". Scope it as that: a new entity in `S/entities/entities/`, its
rules a pure model beside the others in `S/gamemode/includes/`, tested under
LuaJIT with a faked track. Whether it belongs in Sandcastle (a map entity that
names no game) or Wetsands is worth a question in `dt rag/history search`
("where does a boss entity live?") before choosing. The model, health bar and
sounds are TF2's mounted content; say so if the dev server lacks any.

## 3. Slice 4: Wetsands' CTF defense

The plan's own list (`docs/mvm-plan.md`, "Slice 4"), with what the last
session found around it:

- **Wetsands' game class.** Wetsands has its own `tf_logic_mann_vs_machine`
  (`addons/sandcastle/gamemodes/wetsands/entities/entities/tf_logic_mann_vs_machine/init.lua`), which replaces
  Sandcastle's there, so `game_mvm` does not apply in Wetsands today. Slice 4
  starts by making it apply: a `game_mvm` registered by Wetsands replaces
  Sandcastle's by name (`CLAUDE.md`, the `gamerules/` row).
- **The old feature goes.** `W/features/mvm/` (`model.lua`, `sv.lua`) and the
  AI war's `W/features/aiwar/scenario/mvm.lua` are what the PROMPTER called the
  deprecated bomb scenario: its machinery may be reused, its controller
  architecture may not. Moved into the game class and entities: the bomb handed
  to an invader in its spawn room, spawn-room protection, the wave started at
  setup's end. Then both are deleted, with their tests and `tests/suites.lua`
  lines.
- **The invaders' brain.** NextSoldier actions for bot slots: fetch, deliver,
  escort, attack the defenders. `nextsoldier.behavior.ctfbot` (`npc_ctfbot`,
  `docs/nextsoldier-engine-behaviors.md`) is MvM's bomb carrier already and the
  place to start. A human invader runs none of it.
- **Left for their own slices:** items and attributes, giants' footsteps,
  missions, currency and upgrades.

Open questions the plan lists and slice 4 must answer, each the PROMPTER's:
who owns the invader slots in Wetsands (`game_mvm`'s quota or the AI war's
`wartactics.bot_quota`), a `TFBot`'s AI keys for a human invader, missions with
humans in the slots.

Also unanswered from slice 3: `game_ctf` still applies beside `game_mvm` on a
map with a flag and announces a capture in its own words; a full server has no
slot for a human to connect to.

## 4. What the game has not shown yet

Seen on the Mac's instance 2 (Sandcastle, `mvm_decoy`, Valve's `mvm_decoy.pop`,
no defenders): waves 1 to 5, 720 spawned and 720 killed by a test timer, 26
bots on BLU under caps of 6 and 26.

Never seen, so not known to work: the last wave and the defenders' win, a flag
capture, a human joining either team under the caps, a bot kicked for a human,
the team menu. Any of these may hold a fourth defect. Check them before
building slice 4 on top.

The reader reads 450 of the Mac server's 734 popfiles and every one of Valve's
(`.workbench/experiments/popfile-corpus/`). Of the rest, 185 need KeyValues
conditionals (`[$SIGSEGV]`), which is a change to foundation's
`encoding.keyvalues` and Sandcastle's embedded copy of it, both twins.

## 5. Working rules that cost the last session time

- Branch `claude/dreamy-edison-02s998` in each repo, restarted from `main`
  after each merge. Sandcastle is its own repository at `addons/sandcastle`:
  commit and open its PR first, then the pointer in jaycemod. Merge Sandcastle
  first.
- `check_lua.sh rounds` and `tooling` are the groups. They fail before any of
  this work (`player_classes`, `player_spectator`, `sv_teams`, `cfg_defaults`,
  `hook_names`, two foundation guards), so green means no new failure: record
  the count before you start.
- A new Sandcastle entity needs a `KEYVALUES` table and lower-cased keys
  (`tests/entity_io_test.lua`), an FGD class (`tests/fgd_sandcastle_test.lua`),
  and a new convar a line in `cfg/sandcastle_defaults.cfg`.
- The PROMPTER's review of slice 3, to hold to: no guards for states that
  cannot be (`if ent.director then`), `ErrorNoHalt` called directly with no
  wrapper, no hook where a file read does, method names of two words or more
  (`FindSpawnPlaces`, not `Places`), libraries taken with `GAMEMODE:Include` at
  `Initialize`, never at file load.
- `keyvalues` is one global: foundation's native reader where foundation
  loaded, Sandcastle's embedded copy where not.
- The Mac (cosmicbook) holds a separate copy at an older commit with the
  operator's uncommitted work. Nothing reaches it but through git, and only
  after the operator has seen the commit id and both diffs. Instance 1 there is
  the shared dev server; instance 2 was this work's and may still be up on
  `mvm_decoy` (`dt gmod/srcds --instance 2 stop`).
