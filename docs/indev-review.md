# What is on `indev`, for review

`indev` exists in the superproject and in each submodule changed; the superproject's `indev`
pins each at its `indev` commit. Each entry says what landed, where, and what was checked. Newest
first. Checked live means dev instance 1, ctf_2fort, 8v8 (16 soldiers), never more.

## 2026-12-25: Sandcastle alone, booted on Linux

Sandcastle `f1dc791`. The operator's word before the merge: boot Sandcastle alone first,
on Linux. A dedicated server in Docker (`srcds.py start --gamemode sandcastle`), no client, the
native modules linked.

- **It boots.** `GAMEMODE.FolderName` "sandcastle", no `WS`, the fourteen parts on
  `gameplay_system`, in Sandbox mode (`sandcastle_gameplay` 0), no Lua error.
- **It commutes.** `sandcastle_gameplay 1` on `cp_dustbowl` with a bot a side: the map reset, the
  round in setup and then play, six points found. A win by `round_manager.EndRound`, the next
  round begun. `sandcastle_gameplay 0`: the rounds halted (state 10), the clock back at its
  start. `1` again: a round again. No error through any of it.
- **Each scenario's map** loaded in Gameplay mode: `pl_badwater` (payload, four points, its
  cart), `ctf_2fort` (ctf, the flag part started), `koth_viaduct` (koth, one point).
- **The utilities** on Sandcastle's own host: `AddTime`, `AddTeamScore`, `Announce`,
  `game_manager.CreateBot`, the editors' clock, `CartRules`.
- **One defect, fixed.** On a payload map every round's cleanup raised "no control point ... in
  the set", once: `Payload:Watchers` listed the watchers the cleanup had removed that frame, still
  controllers until it ended, whose points the capture set no longer held. It skips them. Seen
  gone over a map load, three restarts and a win. Each part's `Tick` being called apart (the
  review's fix) is what kept this one error from stopping the parts after it.
- **Booted again on the merged tree** (Sandcastle `c8a9722`, with the universes, the privileges
  and the headcrab that reached `indev` meanwhile): the same run on `pl_badwater`, no Lua error.
- **Not a defect, though it looked like one:** a payload map showing the mode "deathmatch" after
  two forced wins. A win forced without a map reset scores nothing (TF2's rule), so
  `mp_maxrounds` 2 ended the match tied and the tie went to its deathmatch round, as written.
- **Not checked, still:** a client. Mann vs. Machine, bomb defusal, hostages. A game built in
  Sandbox and played. `mp_fraglimit` and the missing flag and point panels (below) stand.
- **The server's start** would not run as the plugin has it: Steam refused TF2's dedicated server
  an update (`App '232250' state is 0x6`), which the start asks for each time on a machine with
  no TF2 of its own. It was started on the TF2 content already installed, by giving the plugin
  the folder it looks for on the host. The plugin is not changed.

## 2026-12-22: the review before main: what it found, fixed and left

The gamemode Lua of `indev` over `main` (the sandcastle addon, 576 files, and the superproject's own:
the workbench, NavGen+), read by five reviewers, each finding checked against the code before it
was acted on; the whole suite run and its stale tests repaired. Not read: nextsoldier's Lua and
Rust, foundation, wartactics (their own entries below stand for them).

**The suite.** Before: 9,469 passed, 508 failed, over 121 test files. After: 12,657 passed, 10
failed, the ten all `tests/server_luadev_test.lua`, which wants the gmod plugin where this machine
has none (53 pass with `GMOD_PLUGIN` set). Four controller-load tests were deleted with their
subject (`capture_controller_load`, `rounds_controller_load`, `npc_controller_load`,
`features_npc_search_step`) and the cases on the part runner taken out of three more; the rest
were repointed at where the code went. Weaker than they were, and worth a second look:
`features_hostage_hotfixes_test` (no reason strings, its map list written into the test),
`features_hostage_models_test`, `features_npc_route_ladders_test` (one case of three: the others'
function is a local now), `nbdebug_contract_test` (the deleted debug controller's cases gone),
`features_nbdebug_war_slot_test` (rewritten). The `features_nbdebug_*` and `nbdebug_contract`
names no longer say what they test.

**Defects fixed**, each a real failure, none of which the server-only run in game could show:

- Sandcastle read Wetsands' `world.snapshot` in seven libraries: alone, its rounds, capture and
  flag loaded on neither realm. The library is Sandcastle's now (`includes/snapshot.lua`),
  Wetsands' old name a line returning it.
- Clients: `includes/attributes.lua` was never sent (the Wheel of Fate's view errored each frame);
  Sandcastle's `Hud:Add` called a condition two callers do not give (an error a frame on every
  map, Sandcastle alone); KOTH's clock read a convar the rounds view may not have made yet;
  Merasmus' client `Think` called `gameplay_system`, the server's (every client, each frame he
  lives).
- `gameplay_system.Hook`: the payload part's `CartRules` was never reached, `sc_gamerules`
  answering first by `hook.Add`, so the editors' cart speed did nothing; the entity asks the part
  now. Callbacks could run twice where a derived gamemode's function calls its base's: only an
  event's newest patch runs them. A part's `Tick` that errored stopped every part after it and
  the rest of `Think`: each is called apart.
- `logic_sc_teamrules` kept an auto scramble beside the rounds' own: two notices, two scrambles,
  the scores cleared under the rounds' counts. The entity's is gone.
- Match start: a wait for players that ended opened no clock, so the game never began (the plan's
  doubt 6, older than the retirement). It opens it and runs `GameStarting`; that it runs the event
  there is this review's choice, not seen in game.
- `OnMatchRestarted` never fired: nothing ran `MatchRestarted` since the round went up. The
  scores' reset runs it.
- `hostage_entity`'s `AcceptInput` answered true to any input; it has its four `Input*` methods
  and refuses the rest.
- The workbench: `PLAYER:AddCondition` bound the Entity extension's methods as it loaded, before
  the gamemode made them (this day's own fix, wrong on a fresh boot); a restore gave a permanent
  condition the string "permanent" for its seconds.
- NavGen+: `Ladders.Reconnect` counted an end the engine listed on its other side, and saved the
  mesh at every load.
- `cl_friendly_lower` was missing from `sandcastle_defaults.cfg`.

**Checked after the fixes**, a fresh boot on `pl_badwater` with a war of twelve: no Lua error, a
condition given a bot player, `CartRules` answering the editors' speed, the snapshot library
loaded from Sandcastle.

**Found, not changed:**

- Sandcastle alone draws no flag panel and no point icons on a CTF or control point map: only
  Wetsands' `cl_objectives.lua` calls `FlagView.Draw` and `DrawPoints`.
- Sandcastle alone never counts `mp_fraglimit` or `mp_creditlimit`: only Wetsands fires
  `TeamFrag` and `EntityEarnMoney`.
- The Rounds part begins as entity files load (`round_manager.Preserve` at the top of
  `logic_sc_teamrules.lua` and `tf_populator.lua`), on every map: it is not lazy.
- `.workbench/experiments/clearance-native/compare.lua` calls `navgenplus.clearance.New`, deleted.
- `.workbench/bin/sand_migrate.py` still matches `WS.IncludeParts`.

**Still not checked by anyone:** a client. Every finding above on the client realm came from
reading; none of the `cl_` files has drawn a frame since the move. Sandcastle alone has not been
booted. Mann vs. Machine, bomb defusal, hostages, the bosses and spells have not been played.

**To merge:** sandcastle, nextsoldier, wartactics and foundation each have a `main` that is an
ancestor of its `indev` and fast-forwards; move those first, or the superproject's `main` names
commits only their `indev` has. cstrike_weapons has no `indev`; its fix is on its `main`.

## 2026-12-22: the controllers retired; the gameplay unit; first run in game

Sandcastle `88ecb33`, `436ee4e`, `7585e61`; cstrike_weapons `5c81684` (on its `main`: it has no
`indev`); the superproject `1c980669` to `b6d2f36b`. 367 files of the sandcastle addon, about
10,600 lines in and 11,900 out. The whole account, its doubts and the stale tests are
`docs/wetsands-features-retirement-plan.md`, "The controllers retired"; this is what a reviewer
should look at first.

- **What went.** Every library root that chose `includes/<name>/{sv,cl,sh}.lua`, every
  `Controller` handed out by `GAMEMODE:Include`, the part runners (`WS.IncludeParts`,
  `system.realms.Parts`, `Libraries.Parts`) and the messages that told a client to load a half
  (`system_library_load`, `sand_library_load`, `sand_library_ready`), in both gamemodes.
  `GAMEMODE:Include` is left for plain libraries.
- **What stands in their place.** The gameplay unit (`gamemode/gameplay/init.lua` in each
  gamemode), one global, `gameplay_system`, its parts each a file added by a line: Sandcastle's
  fourteen and Wetsands' five. A part's clock is `Tick (now)` from `GM:Think`. Client sides are
  root glue loaded on every map.
- **Hooks.** A part hears a gamemode hook by `gameplay_system.Hook`, which patches the gamemode's
  function; no part calls `hook.Add`. **Look at this hardest**: it patches per owner (`GM` at load,
  `GAMEMODE` after), unwraps nested patches, and patches again at the unit's first tick. A callback
  now runs after every `hook.Add` listener, where a hook ran among them; a function written onto
  the gamemode after the first tick is not patched.
- **Entities told by input.** The hostage part tells `hostage_entity` by `ent:Input`
  (`HostagesTaken`, `HostageThink`, `HostageKilled`, `HostagesObserved`), answered in
  `AcceptInput` by `Armed:HandleAcceptInput`; four `hook.Run` events and their listeners are gone.
  Seventeen entity files still call `hook.Add`.
- **The utilities.** `round_manager.TimeLeft`, `AddTime`, `SetTimeLeft`, `Announce`;
  `game_manager.CreateBot` over `GM:CreateBotPlayer`. The surface and its gaps:
  `docs/sandcastle-game-utilities.md`. The editors moved up behind `sv_gameplay_tampering` and
  `sv_gameplay_tampering_notification` (its default, 3, was not the operator's choice).
  (Since, 2026-12-24: `sv_gameplay_tampering` is removed and the editors ask CAMI privileges,
  `sandcastle_<domain><Permission>`, through the `privileges` library.)
- **Checked: no test suite.** By the operator's word for this work, none was run and the tests the
  moves left stale are listed in the plan, not fixed. Every changed file compiles (`luajit -bl`;
  `sandcastle/gamemode/cl_init.lua` fails as before, on GMod's `continue`).
- **Checked in game**, a Linux dedicated server in Docker with the native modules built, no client:
  no Lua error at boot once four faults were fixed (a library asked for before Wetsands derived
  from Sandcastle; fourteen folder entities with no `init.lua`; the workbench's
  `PLAYER:AddCondition` calling itself; `base_cstrike` calling the removed `WS.Inflict`, the last
  two older than this work). `cp_dustbowl`, `pl_badwater`, `ctf_2fort` and `koth_viaduct` each in
  their rounds mode with points, cart or flag found; a round restarted, won and begun again; each
  new utility returning what it should; a war of twelve bot players enlisted, armed and fighting,
  BLU scoring on dustbowl. One war of a few minutes, not measured: no recoveries, routes or tick
  times were read, so it does not compare with the tables below.
- **Not checked:** anything a client draws or hears (every `cl_` glue file, the HUDs,
  `round_view`, the boss bar); Sandcastle alone and its switch between Sandbox and Gameplay; Mann
  vs. Machine, bomb defusal, hostages and their inputs, the Halloween bosses and spells in play,
  the editors' entities; win64; humans on the server. The workbench's reload and hot swap adopt
  only Battle Brawlers' root now: a gameplay part is not reloaded in place.
- **Suspected, not changed:** match start reads `START_TRANSITION` where `START_LOAD_COUNTDOWN`
  looks meant; Rounds and Capture start on first read (`__index`) and the other parts by
  `Start ()`, two rules for one thing.

## 2026-12-18 to 12-19: Wetsands' gameplay moves up into Sandcastle (no entry was written)

Sandcastle `f2901b5` to `2e315c6`, thirty-odd commits; the superproject `78b1ac8c` to `e0858a04`.
Written on 2026-12-22 from the commits' own titles, by no one who checked them: conditions,
attributes, hazards, the blast, the round rules, limits, modes and view, the TF2 HUD, arena, KOTH,
the wheel, holiday, tag, the graveyard, capture, flag, mvm, payload, defuse, the editors and the
builder each went up; `war_director` became `battle_brawlers`; grey became a fifth team. Several
say "(unchecked)" in their titles. What was run of them in game is only what the entry above ran.

## 2026-12-16: a bot's sight, a flyer's way and a path's fit stop at doors and brushes

Nextsoldier. The question the clearance work left open (its "Found, not changed").

- **It was wrong everywhere, not at one spot.** The filters of these three traces answered a virtual the
  SDK does not name (+0x10) yes, which adds a list to what the engine searches (`or ebx, 8`) and has it
  find no entity at all. On ctf_2fort a line through each of 29 solid `func_brush`es, 4 doors and 4 props
  stopped `util.TraceLine` and went through in the binary: a bot saw through a shut door. Static props
  and the world stopped it, as they do either way.
- **Now** the filters answer no, as the clearance's did (`engine/world.rs`), and all of them stop.
- **Bodies still hide no one.** A bot's sight passes every body its world holds
  (`EngineWorld::line_clear`), as NextBot's own filter passes every combat character: with the entities
  found again, a teammate in the way would otherwise have hidden the enemy behind him.
- **Checked:** the binary's 580 tests run as win64 under CrossOver (the new one seen failing). Live: no
  door, brush or prop missed; standing bots' sight against `util.TraceLine` in a war, 145 lines alike and
  2 apart (a dropped `tf_ammo_pack` each). A 150 s war: 0 recoveries, 7 failed routes, p99 27.5 ms (before:
  2 and 2, 16 and 7, 28.6 and 27.1). Not checked: a flyer's way round a door.
- **Scripts:** `.workbench/experiments/blockers-out/`.

## 2026-12-16: where a hull fits the mesh is measured and kept in the binary

Nextsoldier `22a58ad`, sandcastle `b79057c`. A bot player's path search (`engine.ComputePath`)
calls nothing in Lua now.

- **What it asked Lua before.** For every area and link it weighed, the hull's clearance: a raw
  read of the measurer's Lua tables, and where one had no verdict a call into
  `navgenplus.clearance`'s `Area` or `Link`, several traces each. The tables were warmed ahead by
  a Lua timer, so most searches made no call, but a cold one did. What is left in Lua is an NPC's
  alone: a `base_nextbot2` class that sprint jumps is asked once a laid jump whether it makes it
  (`spec.sprintJump`), and no bot player's spec has one.
- **Now** (`nb_locomotion/clearance.rs`, `clearance_bind.rs`): the mesh is copied out of the
  engine, each area and link swept by the engine's own traces against the world and its still
  brushes (`func_brush`, `func_wall`), and the verdicts kept in the binary, one memo a hull. Lua
  configures it: `nextbot2.locomotion.clearance`'s `OfBody (entity, mask[, climb])`, and
  `nextbot2_clearance_ms` (2) a tick, in place of `mp_nav_clearance_ms`.
- **A search never measures.** An area or link with no verdict yet is taken to fit, and is
  measured first in the next tick. The war's bots, and now `ns_soldier_add`'s, wait for their hull
  to be measured over the mesh before they search (about 0.4 s); `nextbot_walker` does not.
- **What drops the verdicts:** `nextbot2.locomotion.clearance.ForgetVerdicts ()`, the one call.
  Wetsands makes it on NavGen+'s new hook `NavGenPlusRelinking`, which `Bridge` runs before it lays
  a link: as the mesh loads, after a generation, and when `RefreshBlockers` sees the solid brushes
  change. `RereadMesh ()`, on `NavGenPlusLinked`, reads new links and keeps the verdicts of what is
  as it was. The mesh is also read again when its areas are more or fewer, and within a second of
  a search meeting a link it lacks. Whatever hears of a brush changing after `sv_blockers.lua`
  calls `ForgetVerdicts` itself.
- **Deleted:** the Lua measurer and its warm-up (`navgenplus.clearance`'s `New`, `WarmUp`,
  `WarmNext`, `Clear`; `navgenplus.mesh.HullClearance`). **Kept:** its `FitsLines`, which NavGen+
  judges the links it lays by, and NavGen+ stands on foundation alone.
- **Without the binary** an NPC's paths are priced as the mesh has them, no hull measured. A bot
  player is refused, with `engine.HullClearanceRefused`'s reason.
- **The same verdicts** as the Lua measurer, over the whole mesh, six bodies each
  (`.workbench/experiments/clearance-native/`): ctf_2fort 902 areas and 4,293 links, cp_dustbowl
  2,086 and 10,245, none differing. The war bot's hull took 45 ms against 459, and 87 against 884.
- **Live** (ctf_2fort): after a map start a war bot's hull was measured in 25 ticks (0.37 s). A
  `func_brush` made across an area had it refused once refreshed, and admitted again once disabled.
  Wars of 150 s, 8v8:

  | War | Recoveries | Walks stalled | Routes failed | Stuck spells | Moving | p99 / worst tick |
  |---|---|---|---|---|---|---|
  | before, 1 | 3 | 0 | 9 | 0 | 67 % | 25.5 / 849 ms |
  | before, 2 | 3 | 0 | 20 | 3 (30 s) | 79 % | 28.2 / 73 ms |
  | after, 1 | 4 | 1 | 12 | 3 (32 s) | 72 % | 26.0 / 67 ms |
  | after, 2 | 1 | 0 | 1 | 1 (14 s) | 76 % | 26.2 / 51 ms |

  All four ran with nav areas 37 and 3576 closed as hazards. Both were opened for good in instance
  1's save later that day (42 stays closed), so a later war's failed routes do not compare with these.

- **linux64** compiles and its tests hold the new reads to `server.so`; it was not linked into a
  module nor run on a Linux server.
- **Found, not changed:** the filters the binary's other traces use (a bot's sight, a flyer's way,
  a path's fit) answer the engine's third question (+0x10) yes. At the one spot tried on
  ctf_2fort such a trace went through a solid `func_brush`; the clearance's filter answers no, and
  stops there. Whether sight and the fit pass through brushes and doors elsewhere wants a look.
- **Club Random** gives its own host a Lua table as `PathClearance`. Once it takes this NextSoldier,
  that must be `nil`, which means the same: `engine.ComputePath` refuses a table, saying so.

## 2026-12-16: linux64 follows paths, checked on a live Linux server

Nextsoldier `892bddb`. The refusal below (`DrivePathRefused` on linux64) is lifted: GMod's Linux
server (4020, branch `x86-64`, 2026.04.29) was downloaded and run on the Mac under Docker.

- **Read from `server.so`** (`path_follow_linux64.rs`). `Path:Update` calls `PathFollower::Update`
  at 0xF8 of the path's vtable (win64 0xF0: Itanium has two destructor slots). The path's layout is
  `layout.toml`'s, held to the binary before a byte of a path is read: `GetAllSegments` hands each
  field to Lua by name, so `how`, `pos`, `ladder`, `type`, `forward`, `length`,
  `distanceFromStart`, `m_portalCenter` and `m_portalHalfWidth` are each checked where that code
  reads them, and the first segment (8), the stride (80) and the count (0x5008) where
  `FirstSegment`, `NextSegment` and `IsValid` have them. Not held: `PATH_SEGMENT_MOST` (256), which
  only fits between the first segment and the count. A test moves seven of them in a copy of the
  binary, and each is refused.
- **Live on linux64** (instance 5, Docker, ctf_2fort; no Lua error from the code):
  - `nextbot_walker`: mid 16.5 s, stairs 14.2 s, door 7.1 s (win64 16.6, 14.8, 8.5).
  - The fit moved 10, 6, 2 and 28 points of four paths. win64 moved 7, 6, 2 and 22. The stairs and
    door paths are the same length on both to the last digit; mid (3704 against 3668) and the
    enemy's spawn (8579 against 8347) are not, and why was not looked into.
  - One `ns_soldier_add` bot crossed to the enemy's base and was kicked with no error.
  - 8v8 wars of 150 s, beside win64's with the same code:

  | War | Recoveries | Walks stalled | Routes failed | Stuck spells | Deaths | Moving | p99 / worst tick |
  |---|---|---|---|---|---|---|---|
  | linux64, 1 | 3 | 0 | 29 | 0 | 14 | 72 % at 164 u/s | 24.9 / 49 ms |
  | linux64, 2 | 2 | 0 | 6 | 0 | 13 | 76 % at 169 u/s | 25.3 / 57 ms |
  | win64, 3 | 1 | 0 | 15 | 0 | 20 | 75 % at 164 u/s | 25.8 / 59 ms |

  (The entry below has win64's 1 and 2.)
  Linux ran under emulation, so its ticks say nothing of a real Linux host.
- **win64 after the deletion, the route sweep** (seed 11, 16 routes): 14 arrived, as fast as on
  2026-12-15 (251 s against 250 s), and the same two did not, in three runs. Neither is the
  follower's. `271>387` crosses nav areas 37 and 3576, which the war's saved hazards have closed
  since (`ns_hazards_print`: soldiers fell there), so the search finds no way and the bot ends
  under its goal. `304>96` starts in a spawn doorway, whose door took the bot. With the two areas
  opened by hand inside a running war, 16 of 16 arrived; the hazards were then put back. Whether
  37 and 3576 should stay closed is for whoever inspects them: closed, RED's upper front (area
  387) has no way in from below for a war bot. Cleared with no war running, they were still closed
  to the next war: not looked into.
- **Not checked on linux64:** other maps, ladders, a climb, a long run, a real (not emulated)
  host, a server with humans on it.
- **The plugin's docker route on an arm64 Mac** (claude-config2 is not changed). In
  `plugins/gmod/docker/srcds/Dockerfile`, at each of its three apt steps, replace

      sed -i 's|http://|https://|g' /etc/apt/sources.list \
   && ca=/etc/ssl/certs/ca-certificates.crt \
   && if [ -s /run/secrets/proxy_ca ]; then ca=/run/secrets/proxy_ca; fi \

  with

      ca=/etc/ssl/certs/ca-certificates.crt \
   && if [ -s /run/secrets/proxy_ca ]; then ca=/run/secrets/proxy_ca; sed -i 's|http://|https://|g' /etc/apt/sources.list; fi \

  and build with `--platform linux/amd64`. The image's steamcmd is 32-bit and crashes under
  emulation, and the plugin runs it at every start. The way round: install the server with the
  Mac's own steamcmd (`+@sSteamCmdForcePlatformType linux ... +app_update 4020 -beta x86-64
  validate`), copy it into the `sandcastle-srcds-gmod` volume, and add as the image's last step

      RUN printf '#!/bin/sh\n[ -x /srv/gmod/srcds_run_x64 ] && exit 0\nexec /usr/bin/steamcmd "$@"\n' > /usr/local/bin/steamcmd && chmod +x /usr/local/bin/steamcmd

## 2026-12-16: bot players need the binary; the Lua follower is deleted

The operator's decision on the entry below: a server without NextBot2's binary makes no bot
player, and nothing falls back to Lua.

- **Refused, with why.** `nextbot2.player.Refused ()` answers why this server runs no bot player
  (the engine not bound; it lacks `Insert`, `Drive` or `ComputePath`; `DrivePathRefused`), or nil.
  `Create` returns nil and the reason, `Attach` errors with it, and the war's bot quota prints it
  once. So `player_beachbot`, `nextbot_walker` and `ns_soldier_add`'s are refused alike.
- **Deleted:** `nextbot2.locomotion.path_delegate` and `nav_route`; the actors' `Steering`,
  `Steer`, `StandOnRoute` and `RoundCorners`; `BotSteering.Lean`; `UpdateUnbound`, `CreateBot`'s
  fallback to `player.CreateNextBot`, `IsBound`, `driven`, `DriveKeys`; `ns_bots_follow_engine`,
  `nb2_walker_follow_engine` and the cfg line. What was left of the delegate, `Footing` and
  `Trivial`, is `nextbot2.locomotion.straight_walk`.
- **Kept, with its reader.**
  - `retreat_search` stays in Lua: a retreat's goal is not known when it is asked, and the
    engine's search takes one. It owns its mesh port's list now.
  - `sv_model.lua` is untouched, as the NPC soldiers' rules. Its `Steering` and `RoundCorners`
    have no reader left but the tests.
  - `nextbot2.body.player_body` is read by `base_nextsoldier`, `base_nextbot_player` (`ARRIVE`)
    and `sv_next_soldiers` (`TURN_RATE`); its `New` and `Command` appear to have no bot player left.
- **Lua deciding at look rate, to move native with the look:** `sv_next_soldiers.lua`'s
  `EnemyAcross`, the step aside for an enemy head-on. The engine's `Avoid` holds its line when
  both feelers are hit alike, so two enemies meeting on 2fort's bridge stood still without it.
- **The kick error is fixed.** Kicking a bot raised `ReleaseLegs`: "player N was not made with
  player.CreateNextBot2", since its actions ended after it had left the binary's list. The
  binding now tells no event of a soldier it is releasing (`binding.rs`' `releasing`).
- **Coverage lost with the code:** Lua route planning over the mesh port, the delegate's
  following, lead-back and stall rules, the steering wrappers, `Lean`, bot players run unbound and
  their keys pressed from Lua, the route clean-up's time slicing, the follower's switch. The
  tests now hold the refusals, `straight_walk`, and the orders handed to the engine; the
  following itself is the engine's and is checked live only.
- **Checked.** `check_lua.sh nextsoldier war features ws tooling addons`: 7110 passed, 4 failed
  (`cfg_defaults` and `hook_names`, known, in both passes). win64 builds; `cargo test`: 534
  passed, the 4 tests pinned to an older `server.dll` failed. Live on win64: `nextbot_walker`
  reached mid (16.6 s), the stairs (14.8 s) and the door (8.5 s); two `ns_soldier_add` bots
  walked to the enemy's base and back for 100 s and were kicked with no error. Two 150 s wars at
  8v8:

  | War | Recoveries | Walks stalled | Routes failed | Stuck spells | World deaths | p99 / worst tick |
  |---|---|---|---|---|---|---|
  | 1 | 5 | 0 | 9 | 3 (28 s) | 1 | 28.3 / 60 ms |
  | 2 | 2 | 0 | 5 | 0 | 0 | 30.0 / 373 ms |

  The same follower had 1 and 1 recoveries and 2 and 0 stuck spells the day before. War 1 is
  worse and war 2 about level; two legs do not tell spread from a regression. The 373 ms tick is
  not explained.

## 2026-12-16: `ns_soldier_add`'s bots on engine path orders; the Lua follower stays

The last three readers of the Lua follower were to go, so it could be deleted. One went
(`sv_next_soldiers.lua`); the other two stay, and so does the follower. **Nothing was deleted.**

- **linux64: compiles, does not follow.** The whole native workspace builds for
  `x86_64-unknown-linux-gnu` with the project's own tool (`native_linux.py`: `ws_profile`,
  foundation, and NextSoldier's workspace, `libnextbot2.so` and `libnextsoldier.so`), once the
  builder was fixed for this Mac (below). Path following there is as it was: `Path:Update` is
  not read from `server.so`, a path's layout is unchecked, and `engine.DrivePathRefused` and
  `engine.FitPathRefused` say so. No Linux server ran here, so nothing was read or checked:
  - this machine holds no linux64 `server.so` (GMod's Linux server was never downloaded to it);
  - the gmod plugin's server image does not build on an arm64 host (its Dockerfile asks apt by
    https before the image has a CA bundle, and its Ubuntu stages build arm64): it built once
    from a patched copy, as x86-64, with the plugin untouched;
  - Docker Desktop was quit under the builds three times (an orderly quit in its own log, not
    this session's doing), each time taking the images with it. It was not started a fourth
    time. The build cache this left (2.7 GB) is pruned and Docker is closed again.
- **The builder** (`.workbench/docker/native-linux`, image tag `:4`): x86-64 whatever the host
  (`native_linux.PLATFORM`, on `docker build` and `docker run`: an arm64 host built an arm64
  image, whose gcc links no x86 module), and apt asks by https only where a proxy's CA is given
  (a fresh ubuntu has none to ask by https with).
- **`sv_next_soldiers.lua` on `orders.path`.** `ns_soldier_add`'s bots walk as the war's do:
  their route is the engine's search on the bot, laid where its body fits (`spec.fit`), followed
  by the engine's `PathFollower` (`engine.Drive`'s `orders.path`), their keys made natively.
  Orders go out from one timer, every 0.1 s (`Soldier:Look`); `StartCommand` only adds the
  attack key while a wrench swings. Gone from the file: the path delegate, `StandOnRoute`,
  `RoundCorners`, `Locomotion:Steer`, `BotSteering.Lean`, `player_body`'s command. It still
  reads `path_delegate`'s `Footing` and `Trivial` (plain geometry). No soldier is added where
  the binary follows no path (`DrivePathRefused`: linux64 today), and the command says why:
  there they walked by the Lua follower before, and now cannot be added.
  - *Two things the engine's follower brought out, both fixed in the file.* Two bots of
    opposite teams meeting head-on on ctf_2fort's bridge stood against each other for good
    (the engine's `Avoid` holds its line when both its feelers stop at a body square across
    them; Lua's follower got them past): an enemy player's body across its way is now stepped
    round to the right for 0.6 s (`EnemyAcross`), decided at a look. And the engine's stuck
    monitor now tells their legs `OnStuck`, which called `LegsRepath` on the player they were
    given as their actor (a Lua error twice a second while stuck): the legs are told the soldier,
    which answers `LegsRepath` and `LegsRelease`.
- **`nextbot_walker` unbound is a real case; its Lua branch stays.** With no binary a bot player
  is a plain one run from Lua (`nextbot2.player`'s `CreateBot` falls back to
  `player.CreateNextBot`, `base_nextbot_player`'s `UpdateUnbound`), and `gmod.toml`'s
  `[native.linux32]` links foundation alone ("NextBot2's engine binds no 32-bit server"). So on
  a 32-bit server, and wherever the binding refuses (a GMod update that moves a layout), the
  walker and the war's bots (`player_beachbot`'s `IsBound`, `DriveKeys`) walk by `nav_route`,
  `path_delegate`, `StandOnRoute`, `RoundCorners`, `Steer` and `Lean`.
- **Blocked: the deletion**, on two counts. linux64 does not follow (above). And if it did, the
  engine's follower still would not cover every server: an unbound bot has no engine to follow
  by. Deleting the Lua follower means dropping bot players on servers without the binary, which
  is the operator's call, not a clean-up.
- **The closed experiments.** `long-ticks`' `end_war` put `ns_bots_follow_engine` to 0 and
  `bot-player-pathfollower`'s walker legs put `nb2_walker_follow_engine` to false as they
  finished; they now put back the default and what the leg found. Both stay runnable: both
  followers still exist.
- **Checked live** (instance 1, ctf_2fort, win64, no new native build, the file run again with
  `dev.run`), one BLU and one RED `ns_soldier_add` bot:

  | | Lua follower (before) | Engine, no step aside | Engine, as landed |
  |---|---|---|---|
  | Met on the bridge at 16 s | passed | stood 25 s and on, hopping | passed |
  | Reached the enemy's intel | RED only; BLU stranded on the stair of area 399 from 36 s | neither | both, by 56 s |
  | Home with the flag | not seen in 65 s | no | both, by 110 s |
  | Lua errors | none while walking | `LegsRepath`, 51 in 25 s | none while walking |

  One bot alone by the engine's follower: bridge, stair 399, intel and back, no stop.
- **Not checked:** linux64, anything (compiled only); a wrench swing by a driven bot (the attack
  key added in `StartCommand` is tested in LuaJIT, not seen in game: no building was up); more
  than two of these bots; any map but ctf_2fort; an 8v8 war (nothing the war's bots run
  changed); the step aside against a human or an NPC soldier (players' bodies only).
  `LegsRepath`/`LegsRelease`'s test was written after the code; the others were seen failing
  first.
- **Found on the way, not fixed:** removing one of these bots (a kick) raises `player N was not
  made with player.CreateNextBot2` from `nextbot2/behavior/action.lua`'s `ReleaseLegs` (an
  action's `OnEnd` after the engine has let the player go), once a bot, as before this change.
  `test_native_linux.py`'s two linux32 tests fail in this worktree: its local `gmod.toml`
  (skip-worktree) has no `[native.linux32]`.
- **Where:** sandcastle `55a12b5`; the superproject's commit carrying this entry (tests,
  the builder, the experiments, `docs/aiwar-routes-plan.md` §5).
- **Checks:** `check_lua.sh nextsoldier tooling` (what `--changed` picked): 2506 passed; only
  `cfg_defaults` (`cl_friendly_lower`) and `hook_names` (`CalcViewModelView`) fail, as before.
  `pytest .workbench/tests/test_native_linux.py`: 18 pass, the two linux32 ones fail as above.
  No Rust changed.

## 2026-12-15: the war's bots follow by the engine's `PathFollower` by default

`.workbench/experiments/follower-gaps/` (its README has every number and how to run it) looked
for where the engine's follower fell short of Lua's `path_delegate`, closed what it found, and
the two switches are now 1 by default. The Lua follower is **not** deleted: see "Blocked".

- **The gaps.** None on 64 routes walked alone by the war's own bots (the engine's follower a
  tenth faster over the 53 both finished, 864 s against 960 s). Two in 8v8 wars:
  1. A `CLIMB_UP` onto a sliver of mesh 19 units over the floor of RED's upper spawn doorway
     (areas 2171 and 2172, nothing under them): the follower stood bots at the threshold, four
     at a time, 8 to 22 s each. 13 of the engine legs' 17 stuck spells and 11 of their 19
     recoveries.
  2. A path walked to its end was reported as a walk stalled: `OnStuck` to the trees and the
     route planned again, 189 and 254 times a 150 s leg (Lua's 10 and 12).
- **What landed.**
  - `nb_locomotion/path_fit.rs`' `level`, run before the legs are fitted: a climb whose top has
    floor within a step of its foot is laid as a walk, its top on that floor, and
    `path_segments::write` writes it back as a segment on the ground (one int a segment, in the
    path's own memory, as the fit's points are). The floor is looked for with a probe 16 wide
    (`Ground::floor_below`), so a top in a jamb is still read.
  - `engine.PathOutcome (ply)`: "arrived", "failed" or nil. The drive reads where a followed
    path ends before each run of the follower and, when the run let it go, judges it there and
    then (`nb_player/follow.rs`' `judge_outcome`: within 32 across the ground, within the
    body's height). Lua cannot tell by distance at its next look: by then the drive, sent
    nowhere, has moved the bot 50 to 100 units on.
  - `player_beachbot`'s `sv_port.lua`: a path let go is asked of the binary; arrived, the route
    is held as one walked (`walkedFor`, read by `Holds`), failed is a walk stalled, no word
    drops the path.
  - `ns_bots_follow_engine` and `nb2_walker_follow_engine` default to 1
    (`sandcastle_defaults.cfg` with the first).
  - Not ported, because no leg showed a need: `sv_model`'s `Steer`, `StepOff` and `Avoid`,
    retail's feelers, aim ahead and stuck monitor.
- **Checked live** (instance 1, ctf_2fort, 8v8, 150 s legs from 40 s in):

  | | Recoveries | Walks stalled | Stuck spells | Deaths by a hazard | Enlisted |
  |---|---|---|---|---|---|
  | Before, Lua | 5, 4 | 10, 12 | 3 (28 s), 0 | 0 | 16 |
  | Before, engine | 9, 10 | 189, 254 | 5 (72 s), 12 (166 s) | 0 | 16 |
  | After, Lua | 2, 5 | 19, 16 | 2 (16 s), 3 (26 s) | 0 | 16 |
  | After, engine | 1, 1 | 0, 0 | 2 (20 s), 0 | 0 | 16 |

  Ticks alike (p99 25.6 to 27.9 ms, worst 49 to 71 ms, either follower). The sweep after, 64
  other routes once each: the engine's follower 56 arrived and 1 timed out, Lua's 53 and 6. A
  fresh start reads both switches as 1; a 120 s war on the defaults: no recovery, no walk
  stalled, one stuck spell (10 s); `nextbot_walker`'s three routes by both followers within
  0.1 s of each other; no `lua_errors`.
- **Not checked:** 12v12; any map but ctf_2fort; a ladder or a real `CLIMB_UP`; linux64 (not
  compiled here). `path_segments`' `last_point` and the retyping `write` were written with
  their tests, not seen failing first; the fit's `level`, the outcome and the port's and the
  defaults' tests were.
- **Blocked: the Lua follower's deletion.** The binary follows paths on win64 only
  (`engine.DrivePathRefused`), so on a linux64 server `FollowsEngine` is false and the war's
  bots walk by `path_delegate`, `StandOnRoute`, `RoundCorners`, `Steer` and `Lean`: deleting the
  switch's 0 branch would leave them with no follower. Those modules are also read by
  `sv_next_soldiers.lua` (`ns_soldier_add`'s bot players, no switch) and `nextbot_walker`
  unbound, and `nav_route` by `retreat_search`. Needed first: the follower's slot and the
  path's layout read and checked on linux64, and `sv_next_soldiers.lua` on `orders.path`.
- **Found on the way, not fixed:** the stair of nav area 399 (RED's side, near 995 2264 165)
  strands bots with either follower (Lua's legs ended there on 5 routes of the sweep, the
  engine's on 3); the engine's own stuck monitor fired in no leg, so a wedged bot has only the
  drive's crouch jump and the observer; the phantom slivers themselves are still in the mesh
  (it was not touched; how NPC soldiers fare at that door was not looked at).
- **Where:** nextsoldier `10b8aac`; sandcastle `bd876a7`; the superproject's commit carrying
  this entry (tests, the experiment, CLAUDE.md, `docs/aiwar-routes-plan.md` §5).
- **Checks:** `check_lua.sh nextsoldier war tooling`: 4638 passed; only `cfg_defaults`
  (`cl_friendly_lower`) and `hook_names` (`CalcViewModelView`) fail, as before. `cargo test
  --workspace` in `addons/nextsoldier/native`: 534 pass, the 4 pinned to an older `server.dll`
  fail as before; `cargo xwin clippy` clean but for `memory/image.rs:252`, as before; `cargo fmt
  --check` clean.

## 2026-12-15: the class models load after the world is up, one a turn

Asked for in review of the entry below: the 57 class models were read with the map, which held
the server's start (and anyone joining) half a minute. They are now read from `InitPostEntity`
on, one a turn 0.5 s apart (`GM.PrecacheSpaced` in `player_combatant.lua`, its test written
first; `sv_classes.lua` starts it). A class spawned before its model's turn reads it then, as
before the fix.

- Checked live on a fresh start of instance 1 (ctf_2fort, no bots): up in 72 and 73 s (106 and
  108 s with the models read at load); then 21 ticks over 100 ms in the next 47 s, 32.5 s in
  all, the large models' 3 to 7 s each (worst 6.9 s). Not checked with a client joining.
- Each model still stalls its own tick: GMod reads a model on the main thread. A player who
  joins in that first minute is let in but feels it, and a war started then meets the stalls.
- A server that hibernates while empty (`sv_hibernate_think 0`, GMod's default; the dev server
  sets 1) runs no timers, so it would read them when its first player joins.
- Found on the way, not fixed: the dev server's root still links `garrysmod/gamemodes/wetsands`
  to the main checkout, so the old single-file `npc_nextsoldier.lua` there loads beside the
  worktree's and errors at every start (`WS.WarSoldier` a nil value).

## 2026-12-15: the long ticks: none is the engine follower's; three causes fixed

`.workbench/experiments/long-ticks/` (its README has every number and how to run it): each
tick over 100 ms of an 8v8 war of bot players on ctf_2fort caught with what ran in it (every
hook wrapped, the binary's entries, the engine's time between hooks), and timers in the binary
for the search, its asks of Lua, the fit and the follower (`engine.FreePathClocks`, off until
asked for). `ns_bots_follow_engine` stays 0 by default.

- **The answer to "the engine follower's worst ticks are longer":** they are not its own. The
  very long ticks came with either follower, in whichever leg first met their cause: 13.0 s
  and 918 ms with the Lua follower, 7.2 s with the engine's. In no leg did the engine
  follower's own work come near a long tick: over four engine legs the search's longest call
  was 8.0 ms, the fit's 1.6 ms (0.11 to 0.16 ms a path at the mean) and one follower update's
  37 ms (1 to 7 ms in the others; about 33 µs at the mean).
- **What a long tick was:**
  1. *A path search reading a hull's clearance with no verdicts*, 100 to 250 ms, several a war,
     either follower: `engine.ComputePath` asks Lua (`navgenplus.clearance`, hull traces) for
     each area and link its memo lacks. One search of 221 ms spent 214 in 2,642 asks; another
     147 of 151 in 2,157. The memo was forgotten at every war's start (3), and was kept by a
     player's collision bounds, so a bot asking while ducked filled a second one from nothing.
  2. *A class's player model first set in play*, 2 to 7 s, once a model a server run:
     `marine.mdl` 6.9 s, `scientist_cleansuit.mdl` 2.9 s, `engineer.mdl` 2.0 s, `cwork.mdl`
     1.1 s, hands 120 to 180 ms; three in one tick made 13 s. This is the size of the
     comparison's 922 ms and 695 ms, which fell 40 s or more into a war on a server whose
     earlier wars had loaded most models: not caught again as such, so a fit, not a proof.
  3. *The mesh bridged again at every war's start*: `WS.BridgeNavGaps` 360 to 380 ms, then its
     sprint jumps looked for in one call, 3.0 to 3.4 s. The npc feature bridges when the set of
     solid `func_brush`es changes and knew them by entity index; a war's start cleans the map
     up, which makes each again under another (the map's own ids and their solidity unchanged).
- **The fixes** (tests first, each seen failing: the classes' model list, a player's standing
  hull, the warm-up's three, its timer and convar, the route spec's wait, the brush made again
  by a clean-up; the timers' tests were written with their code):
  - The combat classes' 57 models and hands are loaded as the map loads (`sv_classes.lua`,
    `GM.CombatantModels`): the dev server's start 76 s without, 106 and 108 s with.
  - A clearance is warmed over the whole mesh before a search reads it (`WarmUp`, `IsWarm`,
    `WarmNext`; `navgenplus.mesh` runs it from when one is first asked for,
    `mp_nav_clearance_ms`, 2, a tick), a bot's `RouteSpec` is nil until its body's is warm, and
    a player's clearance is its standing hull's. After: 760 searches in a leg, the longest
    5.7 ms, no ask of Lua in any.
  - The solid brushes are known by the map's ids (`sv_blockers.lua`): a war's start bridges
    nothing and forgets nothing.
- **Before and after**, 150 s legs at 8v8, each tick's length from Tick hook to Tick hook:

  | | Lua follower: worst, ticks > 100 ms | Engine follower: worst, ticks > 100 ms |
  |---|---|---|
  | Before, from 40 s in | 196 ms, 2; 125 ms, 2 | 181 ms, 1; 133 ms, 2 |
  | Before, fresh server, from the war's start | 13,036 ms, 10 | 7,209 ms, 10 |
  | After, from 40 s in, machine quiet | 80 ms, 0; 72 ms, 0; 59 ms, 0 | 82 ms, 0; 66 ms, 0; 77 ms, 0 |
  | After, fresh server, from the war's start | not run | 504 ms, 4 |
  | After, the next morning, machine quiet | 56 ms, 0 (probed) | 60 ms, 0; 69 ms, 0 (probed) |
  | After, the next morning, nothing wrapped, machine loaded | 191 ms, 1; 183 ms, 9; 918 ms, 7 | 266 ms, 8; 140 ms, 4 |

  The last row is the next morning with the machine's load average at 12 to 23 and another
  agent's server (26 bots) in the same bottle until 09:53: long ticks with both followers, the
  longest with the Lua one. Those legs wrapped nothing, so what ran in them is **not known**;
  the binary's timers say it was not the search, the fit or the follower (above). As the load
  fell the next three legs and an idle control had none. Fourteen busy loops on ten cores for
  a minute gave one tick of 106 ms (7 ms of it Lua), so plain CPU contention does not explain
  918 ms: unexplained, and the first thing to catch again with `run.py` when a second server
  is up.
- **Where each follower's time goes** (a probed leg each, every method wrapped, so inflated):
  the war 182 ms/s with the Lua follower, 166 with the engine's. The Lua follower's own share
  was small: `Steer` 23.8 to 10.7 ms/s, `WalkClear` 14.1 to 1.1, `CanWalkTo` 8.4 to 1.4; the
  rest is the same either way (`LookAround` 83 and 75, the trees 39 and 41, the drive orders
  18 and 18). What replaced it runs outside the war's hooks: the engine's follower 19 to 22
  ms/s (about 660 updates a second), the fit 0.6 to 0.9, the search 1 ms/s more. So the two
  cost about the same in all, which is why the war's share fell only by a tenth: the server
  process's CPU was 701, 679, 678 ms/s with Lua and 692, 743, 626 with the engine's, and whole
  ticks alike (p50 14.6 and 14.6 ms, p95 22.0 and 21.8, p99 32.8 and 33.5 at the mean of
  three legs each).
- **Travel:** moving, bots cover ground alike (161 to 167 units a second with either); the
  engine follower's bots stood a little more (moving 72, 72 and 68 % of their time alive
  against 78, 71 and 79 %). Small beside the spread between legs; not chased.
- **The fit against retail CS:GO's placement** (`reference/cstrike15`,
  `cs_nav_path.cpp`'s `ComputePathPositions`: the portal's closest point, 5 units into the
  next area, a drop's top pushed 25 out and a node added at its foot, no traces): ours sweeps
  hulls, at most 16 sideways moves a blocked level leg and, for a drop that does not fall, its
  opening every 8 units by 11 pushes. Measured it is 0.11 to 0.16 ms a path and 1.6 ms at
  worst, under the shared budget with its search: not a cause, so left as it is.
- **What remains:** `Links.Bridge` is still two unbudgeted calls (0.4 s, then 3 s) once as a
  map's mesh loads and whenever a map really switches a brush (cp_dustbowl's stages): each
  takes callbacks a candidate, so could run as a coroutine giving way from them. A war's own
  start: `game.CleanUpMap` 360 to 380 ms (the engine's), 480 to 690 ms in
  `Think/ws_slow_transactions`. A Workshop weapon first given, 80 to 110 ms once a server run.
  The loaded machine's long ticks, above.
- **Where:** nextsoldier `98d9f91` (the timers); sandcastle `3bb3611`; superproject
  `586c7105` (navgenplus, the tests, the experiment) and the commit carrying this entry.
- **Checks:** `check_lua.sh --changed`: 6150 passed, 0 failed. `cargo test --workspace` in
  `addons/nextsoldier/native`: 520 pass, the 4 pinned to an older `server.dll` fail as before;
  `cargo xwin clippy` clean but for `memory/image.rs:252`, as before; `cargo fmt --check` clean.

## 2026-12-14: the two followers compared, 8v8 and a 12v12 stress run

`ns_bots_follow_engine` 0 (Lua's `path_delegate`) against 1 (the engine's `PathFollower` on
NextBot2's native player locomotion), ctf_2fort, bot players, one server, legs in the order
0, 1, 1, 0 at 8v8 (150 s each, measured from 40 s after the war's start), then 0 and 1 at 12v12
(180 s each: a stress run, time bounded, each war ended as its window closed). The default
stays 0: the switch is the operator's to flip in review.

| Leg | Ticks/s | War ms/s | p99 tick, war | Deaths | Recoveries | Worst tick | Ticks > 100 ms |
|---|---|---|---|---|---|---|---|
| 8v8, Lua | 66.6 | 261.2 ± 7.8 | 12.0 ms | 22 | 4 | 99 ms | 0 |
| 8v8, engine | 66.5 | 230.9 ± 7.0 | 10.3 ms | 19 | 4 | 922 ms | 3 |
| 8v8, engine | 66.7 | 227.5 ± 6.2 | 10.3 ms | 19 | 6 | 219 ms | 2 |
| 8v8, Lua | 66.7 | 265.4 ± 6.8 | 11.6 ms | 15 | 5 | 193 ms | 2 |
| 12v12, Lua | 60.1 | 341.7 ± 4.5 | 13.7 ms | 29 | 8 | 229 ms | 9 |
| 12v12, engine | 66.0 | 285.0 ± 5.3 | 10.4 ms | 32 | 7 | 695 ms | 1 |

- **Cost:** the engine's follower takes about 13 % less of the war's time at 8v8 (both pairs'
  intervals apart) and 17 % less at 12v12, where the Lua follower's server fell to 60 ticks a
  second and the engine's held 66.
- **Behaviour:** deaths and stuck recoveries alike; no capture in any leg (none in today's
  earlier runs either); no `lua_errors`.
- **Against it:** one very long tick in two of the three engine legs (922 ms, 695 ms), longer
  than any the Lua follower showed (99 to 229 ms). Unexplained; to find before the default
  changes. At the 12v12 engine leg's end 19 of 24 were enlisted (23 with Lua): the sample is
  one instant, with 32 deaths in the window, so it may be bots between lives; not chased.

## 2026-12-14: D3's product step: bot players on the engine's `PathFollower`, behind a switch

`docs/aiwar-routes-plan.md` §5, "As built". The switches are off: the war's bots keep
`path_delegate` until the 8v8 A/B. Nothing of the Lua follower was deleted.

- **What:**
  - NextBot2's native `PlayerLocomotion` (`nb_player/locomotion.rs`, after the SDK's): a bot
    player's `ILocomotion` answers its moves (`Approach`, `FaceTowards`, `Jump`,
    `JumpAcrossGap`, `ClimbUpToLedge`, kept each tick for its drive's keys), what it is
    (`IsOnGround`, `GetGroundNormal`, the step, jump and drop heights, its speeds, whether it
    climbs and jumps gaps) and a jump or climb under way; its `IBody` (`posture.rs`) a player's
    hull and solid mask. The values are `Measures` (`measures.rs`), parsed once at
    `engine.SetBodyMeasures`. The stuck monitor stays the engine's own.
  - `engine.ComputePath`'s `spec.fit`: the computed path laid where the body fits, natively
    (`nb_locomotion/path_fit.rs`, `path_segments.rs`, `path_fit_bind.rs`). This is what solved
    both of the experiment's failures (the jamb and the side drop): the engine lays a path's
    points by the mesh alone, and the mesh joins areas along more than a body can cross. No
    steering was ported from `sv_model`.
  - `engine.Drive`'s `orders.path`: the engine's follower run on the bot each tick of its
    upkeep (`nb_player/follow.rs`, `follow_bind.rs`); `engine.DriveReport`;
    `engine.DrivePathRefused` on a build that follows none. The experiment's
    `engine.ExperimentFollow*` entries and `experiment_override_slot` are gone.
  - `ns_bots_follow_engine` (the war's bots: `player_beachbot`'s `sv_port.lua`, `init.lua`,
    `drive_orders.lua`) and `nb2_walker_follow_engine` (`nextbot_walker`), both 0 by default.
- **Unsafe to look at, said plainly:**
  - *A path's segments read and written in the path's own memory* (`path_fit_bind::fit`): a
    slice over `m_path` by the SDK's layout (`layout.toml`'s [path]), which nothing in the
    binary names. New pattern. It is held by `path_segments::read` before anything is written
    (the count, each type and traverse, each length against the distance between its ends),
    and a path that does not read as one is left alone; checked live against
    `GetAllSegments` on win64, refused on linux64.
  - *A followed path run by its address* (`follow_bind::update`): Lua's object, as in the
    experiment, but owned now: kept in Lua's registry while followed, pinned on Lua's stack
    for each call, and called only if the registry still keeps that address for that bot.
    What is not covered: a soldier destroyed without `EntityRemoved` leaves its path in the
    registry until that entity index's next bot follows one or the state closes (the object
    outlives its follower; never the reverse).
  - *A trace filter passing a list of entities* (`world::trace_ray_passing`): the existing
    filter with a slice in place of one address, compared by address only (the engine hands a
    static prop to a filter too).
  - *An entity's flags and the plain `ILocomotion`'s own `IsEntityTraversable`* read and called
    on what a trace hit (`path_fit_bind::Body::passes`): the first native call of a base
    slot by the class's own table (`Actors::class_slot`), so no Lua actor answers it.
  - *Three slot shapes more* (`actors_bind`): one answering a reference to a fixed vector
    (`GetGroundNormal`), and the two taking two vectors. Same pattern as the sixteen there.
- **Where:** nextsoldier `33a25e3` (the locomotion), `098040e` (the fit), `0d688d4`
  (`orders.path`), `b3719d7` (the walker's switch); sandcastle `152be74` (the war's switch);
  superproject `551e91c8`, `ab452c0a`, `bb16d672`, `a7421f39` and the commit carrying this entry.
- **Checks:** `cargo test --workspace` in `addons/nextsoldier/native`: 515 pass (the new ones:
  the locomotion's jump and leap, the measures' parse, the fit's rule, the segments' layout
  check, the path's ownership), the 4 that pin offsets to an older `server.dll` fail as
  before; `cargo xwin clippy --workspace -- -D warnings` on the Windows target clean but for
  `memory/image.rs:252`, as before; `cargo fmt --check` clean. `check_lua.sh nextsoldier war
  tooling`: 4628 passed, only `cfg_defaults` (`cl_friendly_lower`) and `hook_names` fail, as
  before. Seen failing first: the locomotion's jump and leap tests, the fit's two moving
  tests, the leash's, the walker's and the war bot's switch tests, the drive orders' path.
  Written with their code and not seen failing: the segments' layout tests and the measures'.
- **Measured live** (instance 1, ctf_2fort, one walker a run; the experiment's README):
  the three routes, three of three each, `engine_walker` against `delegate`: stairs
  11.9, 11.9, 11.9 s against 11.8, 12.0, 11.8; the spawn doorway 8.2, 8.2, 8.2 against 8.2,
  8.2, 8.2; the doorway then the drop toward mid 16.3, 16.3, 16.3 against 16.3, 16.3, 16.3. No
  `OnStuck`, no stall. Lua calls into the followers' files over the door route: about 2280
  for `delegate`, none into `path_delegate`, `sv_model` or `nav_route` for the engine's (78
  into `actors.lua`: the walker's Lua vision actor). A map change mid-route, the bot kicked
  mid-route, its path recomputed, replaced and dropped mid-route: no crash, no `lua_errors`.
  The war once at 8v8 bot players with `ns_bots_follow_engine` 1, two minutes: 16 driven, 9 to
  12 following a path at each of three samples, 15 of 16 moved between samples, about 660
  follower updates a second, no `lua_errors`; ended with its bots mid-route, no crash. That is
  a smoke run, not the A/B: captures and stuck recoveries were not compared.
- **What to look at:** the fit moves points wherever its sweep says a level leg is blocked: on
  the stairs route it moved four points that the unfitted path also walked in the same time,
  so some of its moves are not needed (a sweep along a leg that rises a little). They cost
  nothing here; the A/B is where a bad move would show. `IsClimbPossible`'s wait for a stuck
  bot is not ported (a climb the path asks for is made at once), ladders are not, and no route
  measured has a `CLIMB_UP` segment or a real gap. linux64 was not compiled here (no target
  installed): the fit and the follower refuse there by `cfg`, and the rest is the same code.

## 2026-12-14: the gate of D3, bot players on the engine's `PathFollower`: yes, with conditions

The experiment `docs/aiwar-routes-plan.md` §5 asks for before any product work on D3:
`.workbench/experiments/bot-player-pathfollower/` (its README has the question, the numbers
and how to run it). No product work was started.

- **The answer:** the engine's `PathFollower::Update`, run on a bot player from its Upkeep with
  its `ILocomotion` answered in Rust, drives it: `Approach` and `FaceTowards` once an update,
  2600 units down ctf_2fort's stairs in 11.8 s against `path_delegate`'s 11.8 s, three of
  three. It does not get a bot out of BLU's spawn (the path crosses the doorway inside a door
  frame: none of three; `path_delegate` 8.2 s) and never takes the drop toward mid (the drop
  point's floor goes on; `path_delegate` 16.2 s). The switch needs the mesh's jambs and side
  drops solved natively first; the plan's D3 section says how the order changes.
- **What:**
  - NextSoldier, native: `engine.ExperimentFollowPath (ply, path, gait)` and
    `engine.ExperimentFollowReport (ply)`, named for what they are; nothing calls them, and a
    bot never handed a path is driven as before. `nb_player/experiment_follow.rs` (the
    locomotion, with tests), `experiment_follow_bind.rs`, `nb_locomotion/path_follow.rs`
    (where `Update` is in a path's vtable, read from GMod's `Path:Update` at bind, held to the
    binary by a test; win64 only). Shipped files touched: a `follow` field and one call in the
    soldier's Upkeep, `Driven::standing` and `direct`, `path_at`, the entries.
  - **New unsafe to look at:** `actors_bind::experiment_override_slot` writes one slot of an
    adopted component's vtable copy from outside the code that composed it, for
    `GetGroundNormal`, the first hook answering a reference; and the followed path is Lua's
    object held by address across ticks (kept from collection while followed).
  - The experiment: `follow.lua` (routes, legs, measuring), `run.py`, `lua_method_code.py`.
- **Where:** nextsoldier `ac92579`; superproject the commit carrying this entry.
- **Checks:** `cargo test --lib` in `addons/nextsoldier/native`: 481 pass (10 of them new), the 4 that pin
  offsets to an older `server.dll` fail as before (`area_layout`, `path_compute`, `reach`,
  `actor_layout`); clippy on the Windows target clean but for `memory/image.rs:252`, as before.
  `check_lua.sh nextsoldier tooling`: 2486 passed, only `cfg_defaults` and `hook_names` fail,
  as before. Live: instance 1, ctf_2fort, one bot at a time, 32 runs, no crash, no
  `lua_errors`. The war was not running; no A/B of the war's bots (that is D3's own).

## 2026-12-13: each soldier's body enlists itself; the bot's port in its class's folder

Slice 5b of `docs/aiwar-soldier-entities-plan.md` (§4.4.3; what was built and where it departs
from the plan, §4.4.4), steps 1 to 4, then checked live (below).

- **What:**
  - The bot's half of the soldier port is `entities/nextbots/player_beachbot/`'s: `sv_port.lua`
    (was `battle_brawlers/sv_bot_soldier.lua`), `sv_walk.lua` (`sv_bot_walk.lua`), `sv_legs.lua`
    and `sv_threats.lua` (`entities/soldier/bot_legs.lua`, `bot_threats.lua`), plain files
    `init.lua` includes by hand in that order, moved word for word. The port class is
    `BOT.warPort`, one table kept across a reload of the class and filled again in place.
  - The folder loads on every map, so the three feature models the port required at its top
    are read on first use (`BOT.WarModels`), and a sniper's sight is made with the first
    sniper's port.
  - The class makes what is a bot's own: `CreateSoldierPort` (was the war's `NewBotSoldier`),
    `EquipKit` (`KitBot`), `DebugSubject`, and its enlistment, `CreateEnlistment (me, director,
    team, member)` and `EndEnlistment (me, entry)`: its port, its directed intention, the entry
    kept and started, its legs, its senses, whether the engine drives its keys.
  - `npc_nextsoldier` makes its own too: `ENT:CreateEnlistment (director, team, member)` and
    `EndEnlistment (entry)` in `behavior/sv_intention.lua`, inherited by `npc_ctfbot` and
    `npc_civilian`; `ENT:SoldierPort` is `CreateSoldierPort`.
  - The war's `Enlist` keeps the war's side (the member, the slot, a sniper's mission, the
    roster, then the body's one call, a bot's look as a calendar job, an NPC's path spec and
    relations, the squad, the tree's schedule); `DischargeSoldier` calls the body's
    `EndEnlistment` where it destroyed the tree. `battle_brawlers/` has no per-soldier file, no
    `BotSoldier`, and makes no port and no tree. `director.behaviors` joined the port's
    `FIELDS`.
  - NextSoldier: `nextbot2.player.IsRegistered (name)`.
- **Where:** sandcastle `50ac7ba`, `254f164`, `1e7ff29`; nextsoldier `a363928`, `fd1f1d9`
  (docs); superproject `61354e52`, `086f71b8`, `cb383ea4` and the docs commit after them.
  Nothing in wartactics or foundation; no Rust.
- **Checks:** `check_lua.sh war tooling ws nextsoldier features` at each step, both passes:
  6884, 6890, then 6910 passed, and only `cfg_defaults` (`cl_friendly_lower`) and `hook_names`
  (`CalcViewModelView`) fail, as before. Cases added to `aiwar_bot_class_test` (13 to 24),
  `aiwar_npc_soldier_test` (27 to 31), `aiwar_controller_test` (64 to 66) and
  `nextsoldier_player_test`. Each was seen failing first but one: the record of an NPC's
  enlistment order through the war's real `Enlist`, written before the cut, passes on both
  sides of it. Ratchets: the war's feature and `entities/soldier/` holding nothing of a bot's
  port, `NewBotSoldier`, `KitBot`, `Npc.New`, `EngineBehaviorFor`, `EndGroup` or `ReadyBot`
  again; the class's five files requiring no `features.*` model as they load, nor on a map
  with no director (seen failing on a require planted at `sv_port.lua`'s top).
- **Assertions changed, each because what it read moved:** the class's folder "is `init.lua`
  alone" is now the five files; `aiwar_director_test`'s allowance for the bot port's parts
  reading `Map.RED` and `Map.BLUE` is "no file of the soldier's side reads a `Map`";
  `aiwar_soldier_folder_test`'s readers of the folder (the war's root none, `sv_enlist.lua`
  the doctrine alone, the NPC the intention, the bot class both); `aiwar_bot_class_test`
  reads the war calling `CreateEnlistment` and `EndEnlistment` where it read `Enlisted`. The
  moved tests (`aiwar_bot_soldier_test`, `aiwar_bot_legs_test`, `aiwar_bot_threats_test`)
  keep theirs.
- **Live, 2026-12-14, passed** (ctf_2fort, loaded by a map change):
  - No war: `FindDirector ()` nil, `player_beachbot` registered. Six of the war's pure models
    are loaded on every map (`battle_brawlers.arms`, `kill_feed`, `marksmanship`, `model`,
    `profiles`, `slots`), none of the director's parts or the soldier's folder: whether those
    six should load is for review (not measured before this slice).
  - 16 bots, 170 s: 20 deaths, respawns after each, 15 of 15 on the roster enlisted with a
    whole stack and their legs' group, 13 moving at the sample, 66.7 ticks a second.
  - `dev.reload` of `E/nextbots/player_beachbot/init.lua` (kind `nextbot`): a live bot's port
    kept its table and took new methods; 30 s on, nothing.
  - `mp_aiwar_end`: all 16 dropped, no `lua_errors`.
  - 16 NPCs, 140 s: all enlisted, every stack whole, 2 deaths, `aiwar_route_parity` 40 of 40;
    an `npc_ctfbot` made by hand has its stack. No `lua_errors` in any of it.
  - The server then ran an NPC war 2 h 36 m unattended before it was stopped: no crash.
  - Not run from the list below: the reload of each of the class's other files one by one.
- **To check live** (a map change first: the class's folder has files, and NextBot2 a
  function, that a running server has not loaded; ctf_2fort, 8v8, never more):
  - 16 bots: all enlist, die, respawn and enlist again with stack and legs whole at their
    second life; `RetreatToCover` or `OpenDoor` among the actions run; a sniper-class bot
    snipes (its legs' order its mission); no new `lua_errors`; the war within 5a's 181 to 261
    ms/s;
  - `mp_aiwar_end`: every bot is discharged and kicked with no error. This is the one place
    the engine is called where it was not: a kicked bot's legs are now ended (`EndGroup`) at
    its discharge, which the war skipped because its quota had already dropped the bot;
  - `dev.reload ({ files = { "E/nextbots/player_beachbot/sv_walk.lua" } })` with a changed
    `Hop`: a live bot's port runs the new one at once (`debug.getinfo`), its enlistment kept;
    the same for `sv_port.lua`, `sv_legs.lua`, `sv_threats.lua` and `init.lua`. It is the
    first folder class whose `init.lua` includes files beside it through NextBot2's loader;
  - a map with no war (`mp_aiwar_autostart 0` for one map change, put back after):
    `WS.FeatureLoaded ("aiwar")` false, and `package.loaded` has none of
    `battle_brawlers.marksmanship`, `battle_brawlers.sniper`, `includes.npc_manager.bot_steering`,
    `entities.soldier.intention`;
  - 16 NPCs (`ns_soldiers_actor npc`): as 5a's run (66 ticks, 24.7 to 30.9 ms/s, every stack
    whole, deaths and respawns, `aiwar_route_parity` 40 of 40); an `npc_ctfbot` enlists and
    dies with no error;
  - `ns_bots_goto` and `ns_bots_release`; `nb2_debug` on a bot (its subject is the class's
    now); `aiwar_tick_probe` (`BotSoldier.*` read off the class); `dev_quicksave` and
    `dev_quickload`; a forced round end.
- **To look at in review** (each a call made where the plan was silent, the operator away;
  §4.4.4 has the reasons):
  - `nextbot2.player.IsRegistered`, a function added to NextSoldier's library so the port's
    file can find its class's last load without a `pcall` round `Get`;
  - `BOT.WarModels`, how the port's files reach the class's lazy models;
  - whether the engine runs a bot is the class's `not state.unbound`, not the war's
    `player.CreateNextBot2 and self.bots [ply]`, and the class reaches the engine through
    NextBot2's installed services (`Player.current.Engine`) as its base does;
  - a sniper's mission goes on the member before the class is called, and the class reads
    from `member.snipe` that it snipes and makes it its legs' order;
  - the roster is set before the body's call (it was set after the port and tree were made),
    and a bot's look is scheduled after its legs and senses (it was between them);
  - `ENT:CreateEnlistment` lives in `behavior/sv_intention.lua`; `Controller:ScheduleLook` is
    what is left of `ReadyBot`;
  - no test reached `Enlist`'s bot branch before this: the cases the plan says "move" are new;
  - `sv_walk.lua`'s and `sv_port.lua`'s three lines over 120 columns moved as they were (D3
    rewrites those files);
  - docs that are plans or handoffs of work already done (`nextlegs-war-bots-plan.md`,
    `wartactics-engine-plan.md` and the like) still name the old files.

## 2026-12-13: the war director, `battle_brawlers`, and the port a soldier reaches it by

Slice 5a of `docs/aiwar-soldier-entities-plan.md` (§4.4; what was built and where it departs
from the plan, §4.4.4), steps 1 to 6. Slice 5b (the bot's port into its class's folder, each
body making its own enlistment) is not started.

- **What:**
  - The words: a soldier's entry holds its directed intention as `entry.intention` (was
    `npc`); a port holds the war's orchestrator as `director` (was `controller`);
    `npc_nextsoldier`'s bridge is `ENT.directedIntention` in `behavior/sv_intention.lua` (was
    `warOrders`, `sv_orders.lua`); a soldier's tree is made under the kind `WarDirectives`
    (was `aiwar`).
  - `battle_brawlers`, Wetsands' first library in `gamemode/includes/modules/`, the server's:
    `PORT`, `METHODS` (19), `FIELDS` (`carts`, `doors`, `plans`, `war`), `RegisterDirector`,
    `LoadDirector`, `FindDirector`, `IsRunning`. `battle_brawlers/sv.lua` registers its
    controller with it each time it runs. Nothing outside `battle_brawlers/` names the aiwar
    feature but the library.
  - On the director, renamed at every caller: `IsKitReachable`, `FindSetupZone`,
    `CountGadgets`, `MeasureReadyDistance`, `PlayGesture`, `ReportFallen`, `DischargeSoldier`;
    added: `IsSoldier`, `FindCart`, `FindSeats`, `IsPaused`, and `seats` in the root.
  - A body's facts about the map (`Point`, `ToVector`, `IsDoor`, `DoorOpenable`,
    `PassThrough`, `OnFloor`, `WALK_MINS`, `WALK_MAXS`, `WALK_LIFT`, `WALK_MAX_RISE`) are the
    soldier trait's exports; `battle_brawlers/sv_map.lua` takes them from it.
  - `dev.reload` reloads the gamemode's `includes/modules/<name>.lua` in place (kind
    `library`).
- **The one behaviour changed (decision P):** a soldier's body on a map with no war (an
  enlisted NPC dying, a bot's spawn, keys or death) no longer loads the war's feature to learn
  none is fought. The probes that only look no longer load it either.
- **Where:** sandcastle `3d72f11`, `514cec0`, `366c12b`, `352dfcb`, `4d000f7`; superproject
  `d5baa2fe`, `5bf8ef98`, `ce42403f`, `7cc6dc50`, `7296b795` and the docs commit after them.
  Nothing in wartactics, nextsoldier or foundation; no Rust.
- **Checks:** `check_lua.sh war tooling ws nextsoldier features` at each step, both passes
  (with `foundation` at step 2 and `games rounds addons foundation` at step 5): only
  `cfg_defaults` and `hook_names` fail (and `foundation_index` over `includes/wheel/cl.lua` in
  the foundation group), as before. New tests: `aiwar_director_test` (15 cases) and
  `dev_reload_library_test` (3); cases added to `aiwar_controller_test`,
  `aiwar_npc_soldier_test`, `aiwar_bot_class_test` and `foundation_layers_test`. Each was seen
  failing first. Fixtures followed the names in 15 existing test files; no assertion changed.
- **Live, 2026-12-13, passed** (ctf_2fort, loaded by a map change):
  - With no war: `battle_brawlers`'s four functions exist, `FindDirector ()` nil, `IsRunning ()`
    false; an `npc_nextsoldier` made and killed by hand left `FindDirector ()` nil (the feature
    not loaded), no `lua_errors`.
  - `LoadDirector ()` gave the aiwar feature's controller, and `FindDirector ()` it after.
  - 16 NPCs, 150 s: 66.5 ticks a second, the war 27.6 ± 0.9 ms/s (p99 a tick 5.33 ms), 6
    deaths, all enlisted, each entry with `intention` and no `npc`, the bridge
    `directedIntention` and no `warOrders`, every stack whole, `aiwar_route_parity` 40 of 40.
  - `dev.reload` of `A/sv_enlist.lua` and of `G/includes/modules/battle_brawlers.lua` (kind
    `library`): both reloaded, the director still registered and running.
  - `dev_quicksave` then `dev_quickload`: 16 soldiers kept, nothing missing.
  - 16 bots, 150 s: 14 deaths, all enlisted, `ws_aiwar_report` prints; no `lua_errors` in any
    of it.
  - Not checked live: pause, the slots commands.
- **To look at in review:**
  - decisions I to R of the plan's §5, taken as recommended, the operator away. Three are
    product calls to confirm: the name `battle_brawlers` (I), the director's parts staying in
    `battle_brawlers/` with `Controller` as their local (K), and `KIND = "WarDirectives"` (N);
  - the library is sent to clients as source, as `trait_soldier.lua` is, by `init.lua`'s scan
    of `includes/`, and run by none: should the scan leave `includes/modules/` and the traits
    out?
  - ten helpers moved to the trait, not the plan's eight (`OnFloor` and `WALK_MINS` too); the
    NPC's port reads the clip masks and the teams from `WS`;
  - the trait's top level now reads `gameplay.movement` (for the walk sweep's box), on every
    map, as the bodies' files include it; it still requires no feature;
  - `bot_legs.lua` reads the helpers off its `Map` argument until 5b moves it;
  - `IsSoldier` in the ports' trace filters is a method call where it was a table read;
  - `foundation_layers_test` ranks a gamemode library in no tree and holds it to
    foundation's structures and formalisms;
  - `dev.reload`'s `library` kind is the running gamemode's own `includes/modules/` only:
    Sandcastle's libraries keep state in file locals a rerun would lose;
  - who loads and who finds (§4.4.4): `sv_voices.lua`, `sh_toggles.lua` and
    `includes/builder` find where they loaded, each behind a war known to run;
  - the tests' locals named `npc` were left, and `docs/aiwar-command.md` got a note of the
    words rather than a rewrite.

## 2026-12-13: the war's behaviours in the soldier's own folder, `entities/soldier/`

Slice 4 of `docs/aiwar-soldier-entities-plan.md` (§4.3; what was built and where it departs
from the plan, §4.3.3), steps 1 to 7.

- **What:** `battle_brawlers/nextsoldier/` is gone. Its 2,322-line `behaviors.lua` is eight
  files of Wetsands' `entities/soldier/` (`doctrine`, `situation`, `travel`, `objective`,
  `retreat`, `carnage`, `sniper`, `intention`), with `bot_legs` and `bot_threats` beside them,
  cut word for word; the largest is `objective.lua`, 885 lines. The 15 registered action names
  are unchanged. The loader resolves a module named `entities.<...>` under the gamemode's
  `entities/`; `dev.reload` reloads the folder (kind `soldier`); the mount is `SO`.
- **No new global.** The modules are named `entities.soldier.<file>` in `package.loaded`
  alone: `WS.require` hands each its table before its chunk runs, and `module (...)` then
  builds no global. There is no global `entities`.
- **Where:** sandcastle `6900332`, `1722d50`, `d7b1cd8`, `700b223`, `b51d711`, `c504d45`;
  superproject `3d2c9d42`, `12052713`, `66cb0adc`, `fef2586a`, `0d4dc916`, `6518b272` and the
  docs commit after them. Nothing in wartactics, nextsoldier or foundation; no Rust.
- **Checks:** `check_lua.sh war tooling ws nextsoldier` at each step (`foundation war tooling`
  at the first), both passes: only `cfg_defaults` and `hook_names` fail (and `foundation_index`
  over `includes/wheel/cl.lua` in the foundation group), as before. New tests:
  `aiwar_soldier_folder_test` (17 cases) and `dev_reload_soldier_test` (6).
- **Live, 2026-12-13, passed** (loaded by a map change): no global `entities`; the actions'
  functions come from `travel.lua`, `objective.lua`, `retreat.lua`, `carnage.lua` and
  `sniper.lua`; `SO/travel.lua` resolves.
  - 16 NPCs, 150 s: 66.5 ticks a second, the war 28.2 ± 0.8 ms/s (p99 a tick 5.79 ms), 3
    deaths, all enlisted, every stack whole, `aiwar_route_parity` 40 of 40, no `lua_errors`.
  - `dev.reload ({ files = { "SO/travel.lua" } })` reloaded the folder's ten modules and
    `Travel` took new functions.
  - A forced round end (`mp_forcewin 2`): `Humiliated` and `SeekAndDestroy` ran, no
    `lua_errors`.
  - 16 bots, about 170 s: 19 deaths, all enlisted, `RetreatToCover`, `OpenDoor` and
    `FindHealth` among the actions run, no `lua_errors`;
    `dev.reload ({ files = { "SO/bot_legs.lua", "A/sv.lua" } })` reloaded both, nothing after.
  - Not checked live: a sniper's `SniperLurk` (none was drafted) and the tuner on
    `REGROUP_RANGE`.
- **To look at in review:**
  - the module naming: a table seeded in `package.loaded` rather than a name under an existing
    root (`features.`, `games.`) or plain files; the reasoning is §4.3.3's;
  - decisions E to H of the plan's §5 were taken as recommended, the operator away;
  - `client_shipping_test` now lets the war's `inspect.lua` and `scenario/*.lua` (sent to
    clients, run by none) name the folder clients are not sent: should those be sent at all?
  - `Hunting` is `situation.lua`'s, not `carnage.lua`'s, and `OwnCart` and `GOLDEN_ANGLE` are
    the doctrine's exports: the plan's own rules against its table;
  - the modules' locals `TravelModule`, `ObjectiveModule`, `RetreatModule`, `CarnageModule`;
  - a soldier reload runs the modules in name order, so `intention` before `retreat`: its host
    reads the others through their modules at each call, so nothing is stale;
  - the SO mount and the suite's claim landed with the files (step 2), not step 1;
  - eight lines wrapped past 120 characters, the only edits to the moved code besides the
    qualifiers and fourteen locals exported.

## 2026-12-13: `graph.meshsearch`, and Source's constants out of foundation

- **What:** `foundation.wetsands.navsearch` is `graph.meshsearch`, beside `graph.pathfinder` and
  `graph.search`; the `wetsands` namespace is gone. foundation's Source SDK constants (the
  generator, `build/headers.rs`, `vendor/source-sdk-2013`) moved to
  `addons/nextsoldier/native/nextsoldier`, their only reader.
- **Where:** foundation `2ecec23`, nextsoldier `dc610fb`, sandcastle `aa6288a`, wartactics
  `d6fc160`, superproject `c77dfe13`.
- **Checks:** `check_lua.sh foundation games nextsoldier navgenplus war features tooling`, both
  passes: only `cfg_defaults`, `hook_names` and `foundation_index` (`includes/wheel/cl.lua`)
  fail, as before. `cargo test`: foundation 81 pass, nextsoldier and the api crate pass,
  nextbot2's 4 server-binary-pinned failures as before. Clippy clean on foundation and
  nextsoldier's crate.
- **Live:** `graph.meshsearch.New` native, `wetsands` nil, `CreateSearchWalker` a function; 16
  NPCs enlisted; `aiwar_route_parity` 40 of 40; lanes planned for both teams; no `lua_errors`.
- **To look at in review:**
  - the name `graph.meshsearch`;
  - Source's `GO_*` traverse kinds stay in it, a contract shared with `navgenplus.obstruction`;
  - callers keep the local name `NavSearch`;
  - the moved Rust was not run through `cargo fmt` (the crates are not rustfmt-clean);
  - `.workbench/experiments/routes` is marked closed, not ported.

## Known and unresolved, across what is on `indev`

- `cargo clippy -D warnings` fails in nextbot2 files nothing here touched (`memory/image.rs`,
  `memory/elf.rs`, `nb_vision/nextbot_vision.rs`, `path_compute_linux64.rs`).
- The war's cost moves more between runs than between versions (NPCs 24.7 to 30.9 ms/s, bots
  181 to 261): a verdict needs the saved-fight bench (`aiwar_bench.py`) at 8v8.
- Single long ticks seen once or twice a run (150 to 449 ms), unexplained.
- Not checked live: a boss's paths and the setup gates' routes through the handed-in pricer.
