# Mann vs. Machine: plan

Status: slices 1 to 3 are built, held by LuaJIT tests, and have had a first
run in the game (§4). Slice 4 is sketched.

The goal, in the operator's words: "implementing TF2's MvM gamemode properly,
starting with a rough PvE game rules scenario in Sandcastle, and then expanding
said scenario into a full CTF defense scenario in wetsands. We will avoid using
the controller feature architecture here but can use existing machinery from the
now deprecated bomb scenario in wetsands."

Paths are under `addons/sandcastle/gamemodes/` unless they start with `tests/`,
`docs/` or `addons/`. `S/` is `sandcastle/gamemode/`, `W/` is `wetsands/gamemode/`.

## 0. Decisions (2026-12-12)

- **PvP or PvE, one code path.** The operator: "The vision is that we can have a
  PvP or PvE ... a server of 32 can still run as a 6v26 game using population
  file specifications." The populator's unit is an invader slot: any player on
  the invading team, human or bot. A bot is a slot no human holds.
- **A human invader plays the popfile's next spawn.** The wave issues them a
  spawn as it would a bot: class, health, scale, items, attributes. On death they
  wait for the next one. Invaders choose no class.
- **No `nextbot_manager`.** It was asked for first and dropped the same day:
  class, team and footsteps belong to the spawn a player is issued, human or bot,
  so they are the populator's. Filling the invader slots no human holds is a
  quota in the MvM game rules. Holding a bot still is one function there.
- **Invader bots are inert in Sandcastle.** Sandcastle has no AI and loads
  neither NextBot2 nor foundation. In plain Sandcastle a bot invader spawns as
  its popfile spawn and stands there; a derived gamemode gives it a brain
  (Wetsands: NextSoldier). Sandcastle stays free of the nextsoldier addon.
- **Rounds.** RED wins when the last wave is dead. BLU wins when its bomb
  reaches a capture zone (`game_ctf`'s invader rules). A map with no bomb can
  only be won by RED.
- **Waves come from TF2's popfiles from the start**, not a format of our own.
- **No feature controller.** MvM is a `gamerules/game_mvm.lua` class, map
  entities and plain `includes/` files, as `docs/aiwar-soldier-entities-plan.md`
  moves the AI war.

Assumed, to be corrected if wrong: "the deprecated bomb scenario" is
`W/includes/mvm/` with `W/battle_brawlers/scenario/mvm.lua`. Nothing in the code
marks either deprecated.

## 1. Where it stands

- `W/includes/mvm/` (model, controller) and `wetsands/entities/entities/tf_logic_mann_vs_machine`
  play one wave with no population: setup stands in for the ready-up, its end
  fires `wave_start_relay`, a bomb at home goes to the invader nearest it in its
  spawn room, invaders in their spawn room are ubered. BLU's soldiers are the AI
  war's (`W/battle_brawlers/scenario/mvm.lua`: fetch, deliver, escort, attack the
  defenders).
- Sandcastle already holds what a bomb needs: `item_teamflag`, `func_capturezone`,
  `func_respawnflag`, `func_respawnroom`, and `game_ctf` with the invaders' rules
  (`FlagRules`'s `invaders`, `InvadeLines`).
- Sandcastle's games are `game_manager` classes; the round is `round_manager`'s;
  team rules are `team_manager`'s, which today would refuse a 6v26 split
  (`AutoTeam`, `WouldUnbalance`).
- TF2's own population code is the reference: `tf_population_manager.cpp`,
  `tf_populators.cpp`, `tf_populator_spawners.cpp` (Valve's source-sdk-2013).

## 2. Objections and risks

1. **Popfiles describe expendable bots.** `TotalCount`, `MaxActive`, `SpawnCount`
   and the waits pace a stream of robots that each die once. With humans in the
   slots, lifetimes change and the wave's pacing and economy drift from what the
   popfile's author tuned.
2. **Much of a `TFBot` block instructs an AI.** `Skill`, `WeaponRestrictions`,
   `MaxVisionRange`, `Tag`, and flags such as `HoldFireUntilFullReload`,
   `IgnoreEnemies` or `SuppressFire` mean nothing to a human. Each needs a ruling:
   ignored for humans, or enforced as a rule (`MeleeOnly` strips the other
   weapons). §5 lists them.
3. **Missions are behaviours.** Sentry busters, spies, snipers and engineers come
   from `Mission` blocks and are defined by what the bot does. A human sentry
   buster is a design problem of its own. Bots only until decided.
4. **Slots.** 6v26 leaves no slot for a spectator or a joiner on a 32-slot
   server; TF2 keeps 22 invaders. The AI war's bot quota (`W/battle_brawlers/sv_slots.lua`)
   draws on the same slots, so in Wetsands one of them must own the invaders.
5. **Sandcastle's MvM is not playable alone.** With inert bots it is rules, a
   populator and standing robots until humans take the slots or Wetsands gives
   them a brain. That is accepted (§0), and it means the Sandcastle slices are
   proven by tests and by humans in the slots, not by a bot war.
6. **Sandcastle has no TF2 classes.** A popfile's `Class Scout` names a class
   only Wetsands has (`player_combatant_scout`). Sandcastle maps a spawn's class
   to a player class through a rule the derived gamemode answers.
7. **Tanks, sentry guns, currency and upgrades have nothing behind them yet.**
   The reader keeps them; the populator must refuse or skip what it cannot spawn,
   loudly.
8. **The reader has met no real popfile.** Its keys and defaults are TF2's
   source's, but TF2's popfiles are game content and were not in reach when it
   was written. The first live step is to read every `scripts/population/*.pop`
   the server mounts and fix what it refuses.
9. **Strictness.** TF2 warns of an unknown key and plays on; the reader refuses
   the file. Community popfiles written against forks (rafradek's extensions) will
   be refused until their keys are added.

## 3. Slices

### Slice 1: the popfile reader (built)

`S/includes/popfile.lua`, a plain file returning its table, pure Lua, no GMod
globals. `Parse(text, readBase, readTree)` gives the population as plain data: the
schedule's settings, `waves` of `spawns` (wave spawns), each with its `spawner`
(`TFBot`, `Tank`, `SentryGun`, `Squad`, `Mob`, `RandomChoice`), and `missions`.
Templates and `#base` files are applied as it reads. A bad file is refused with
the block and key at fault (`IsRefusal`). `tests/popfile_test.lua`, group
`rounds`.

It reads KeyValues through a tree reader it is handed (`readTree`), which is
`S/includes/modules/keyvalues.lua`'s `Tree` (the global `keyvalues`): foundation's `encoding.keyvalues` embedded
in Sandcastle (its tokenizer and `Read`, held pair for pair to foundation's by
`tests/sandcastle_keyvalues_test.lua`), with `Tree(text)` beside it. `Read`'s
contract cannot carry a popfile: it visits pairs by path, so an empty block
(`Tank { }`) is never seen and two `Wave` blocks in a row are one path. foundation's
`encoding.keyvalues` has the same `Tree` in both twins (foundation#3), and
`tests/sandcastle_keyvalues_test.lua` holds Sandcastle's copy to it, trees and
refusals alike, so Wetsands may hand the reader foundation's.

### Slice 2: the population model (built)

`S/includes/population.lua`, pure: a popfile's waves run as TF2's `CWave` and
`CWaveSpawnPopulator` run them, over a clock the caller passes in.
`tests/population_test.lua`, group `rounds`.

- A wave spawn's states, TF2's: pending, pre-spawn delay, spawning, waiting for
  all dead, done; `WaitForAllSpawned` and `WaitForAllDead` hold one back;
  `MaxActive`, `SpawnCount`, `WaitBetweenSpawns` and its after-death form pace it.
- `Advance(now)` answers a report: the spawns to issue (`{ id, slot, spawn,
  spawner, squad, leader }`), the outputs to fire, the sounds, the invaders
  culled, the wave that ended. A wave spawn issues one group an advance, as TF2
  spawns one a tick. `Squad`, `Mob` and `RandomChoice` are drawn to their
  `TFBot`s, `Tank`s and `SentryGun`s, the random source passed in.
- The invader slots: `Join(slot)`, `Leave(slot)`. A spawn goes to the slot
  longest waiting, humans and bots alike; `Died(id)` puts its slot at the back.
  A group spawns whole, and one waiting for slots holds them from the wave
  spawns after it (TF2's reserved slots). A tank takes no slot.
- A wave ends as TF2's does: when each wave spawn that is not support is done,
  everyone left alive culled. (`enemyCount` is the HUD's number, `Remaining()`,
  not the test of the end.) `Restart()` for a wave lost.

Left out, on purpose: missions (sentry busters, snipers, spies), currency,
`SpawnUntil*`, TF2's teleporter spawns, and the 1 second retry after a spawn
with no place found, which is the entity's to answer in slice 3 (the model
has no way yet to be told an order failed).

### Slice 3: Sandcastle's game and its entity (built)

- `S/includes/populator.lua`: the director between a population model and the
  game, pure Lua over a world port (`WORLD`: `Invaders`, `Placeable`, `Spawn`,
  `SpawnObject`, `Fire`, `Sound`, `Kill`). It keeps the model's slots to the
  invaders the world has and remembers the order each holds. The model's
  `Advance(now, placeable)` asks it whether a wave spawn has somewhere to spawn,
  each advance, as TF2 looks each tick; one with nowhere waits.
- `tf_populator` (the operator's name; TF2's is `info_populator`,
  `CPopulationManager`): the director's world. It reads
  `scripts/population/<popfile>.pop` (the map's name where its `popfile`
  keyvalue is empty) from the GAME path, `#base` files from beside it. A spawn goes to the `Where` entities by
  name (a disabled team spawn left out), or to the invaders' team spawns where a
  wave spawn names none; the player is spawned, moved there, and given the
  spawner's health and scale; `PopulationSpawned(ply, order)` is for a gamemode
  to dress and arm. Outputs fire on the map by targetname, sounds play from the
  world at level 0. An invader who spawns holding no order is put down again.
  Real MvM maps carry no such entity, so `game_mvm`'s `PatchMap` makes it. A
  map with no file, or one refused, says so on the console and the entity
  removes itself, so a live populator always has a population.
- `S/gamerules/game_mvm.lua` (priority 2, beside `game_ctf`, not derived from
  it): applies where a map has a `tf_logic_mann_vs_machine`, Sandcastle's own a
  few lines adding the `mvm` controller. Its rules: `TeamCaps` (defenders
  `tf_mvm_defenders_team_size`, 6; invaders `tf_mvm_max_invaders`, 0 for every
  place the defenders leave: 6v26 on 32), `TeamFill` (defenders first),
  `RespawnTeams` (no respawn waves for the invaders), `PopulationTeam`. A bot a
  second fills the invaders' empty places and one is kicked, an idle one first,
  when a human takes a place. A bot is inert (`StartCommand` cleared) unless
  `SetBotThinking(bot, true)`, when the hook `PopulationBotCommand(bot, cmd)`
  drives it. The first wave begins with the round, each next
  `mp_mvm_wave_break` (15) seconds after the last; the defenders win on the
  last wave (reason 4), the invaders on a flag capture (reason 3), which loses
  the wave so the next round begins it again.
- Team rules: `team_manager` takes caps (`Full`, `Capped`, `TeamChoice` and
  `TeamMenu` with caps), counted over humans alone, a cap in place of the
  unbalance limit; `logic_sc_teamrules` and the team menu read `TeamCaps`;
  `logic_sc_respawn` reads `RespawnTeams`.
- `sandcastle.fgd`: `tf_populator` and `tf_logic_mann_vs_machine`.

Left out, on purpose, and each a gap in play:

- What is no player (a `Tank`, a `SentryGun`): said once, dead at once.
- A spawn placed by the bomb (`Where Ahead`/`Behind`/`Anywhere`): the team's
  spawns instead.
- A bot's class, name, items and attributes: the popfile's are on the order,
  and nothing here acts on them but health and scale.
- `game_ctf` still applies beside `game_mvm` on a map with a flag and announces
  a capture in its own words.
- A full server (the defenders' cap of humans, bots in every other place) has
  no slot for a human to connect to: the quota does not hold one back.
- Wetsands has its own `tf_logic_mann_vs_machine`, which replaces Sandcastle's
  there, so `game_mvm` does not apply in Wetsands until slice 4 moves it.

### Slice 4: Wetsands' CTF defense

- The invaders' brain: NextSoldier behaviours for bot slots, the tree
  `W/battle_brawlers/scenario/mvm.lua` describes (fetch, deliver, escort, attack
  the defenders), as the soldier's own actions.
- From the old feature, moved into the game class and entities: the bomb handed
  to an invader in its spawn room, spawn-room protection, the wave started at
  setup's end. Then `W/includes/mvm/` and the AI war's MvM scenario go.
- TF2's classes for spawns (`player_combatant_*`), items and attributes, giants'
  footsteps (`W/sh_footsteps.lua` gives way to a spawn's own), tanks, missions,
  currency and upgrades, each its own slice when reached.

## 4. Checks

`check_lua.sh rounds` for slices 1 to 3. On this container the `rounds` group
fails 8 tests in each pass before any of this work (`player_classes`,
`player_spectator`, `sv_teams`, and two foundation guards), so "green" here
means no new failure.

In the game, 2026-12-13, on a second server instance running Sandcastle on
`mvm_decoy` with TF2's own `mvm_decoy.pop` and no one playing:

- Held: foundation loads before the gamemode, so `keyvalues` is foundation's
  native reader; `game_mvm` applies; the populator reads the file; 26 bots fill
  the invaders (32 less the defenders' 6); waves 1 to 5 spawned at the map's
  `spawnbot` points, each ending when its invaders had died and the next
  beginning 15 seconds on; no Lua error but the Tank's notice.
- Found: two invaders spawn on one point inside each other (nothing asks
  whether a place is clear, as TF2 does); wave 5, a Tank's, is over in seconds;
  every bot has 100 health (no class is applied).
- Not yet seen: the last wave and the defenders' win, a flag capture, a human
  joining either team under the caps, a bot kicked for a human, the team menu.

The reader against real files is `.workbench/experiments/popfile-corpus/`: as
merged it refused 410 of a server's 734, one of Valve's among them; made as
strict as TF2 and no stricter it reads 450, every one of Valve's. The rest
need KeyValues conditionals (`[$SIGSEGV]`) or the rafmod plugin's own keys.

## 5. Open questions

Answered by a default in slice 3, for the operator to overrule:

- Popfiles come from the GAME path's `scripts/population/` (TF2's, mounted).
- A human invader may carry the bomb (`FlagRules` makes no difference between
  invaders).
- The invaders' slots are `game_mvm`'s quota's in Sandcastle.

Still open:

- A `TFBot`'s AI keys for a human invader, one by one (§2.2).
- Missions with humans in the slots (§2.3).
- Who owns the invader slots in Wetsands: `game_mvm`'s quota or the AI war's
  (§2.4).
