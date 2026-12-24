# .workbench

<!-- Written by `dt devtools/index`: edit the tools' first lines, not this file. -->

## Tools (40)

| Tool | What |
|---|---|
| `bin/check/check_engine_names.sh` | Whether Garry's Mod already defines a console name: searches the strings of |
| `bin/check/check_lua.sh` | Check groups of the test suites (tests/suites.lua, one group a major |
| `bin/check/check_lua_gate.py` | A PreToolUse hook (.claude/settings.json) that keeps an agent's Lua checks |
| `bin/check/check_names.py` | Check Sandcastle's own names in Lua: no TF2 in them, and every networked var has both ends. |
| `bin/check/check_totals.sh` | check_totals.sh BASE: the LuaJIT test total never drops, commit by commit. |
| `bin/check/lua_format.py` | Format Lua (GLua) the way notcake formats gcompute and glib. |
| `bin/check/nextsoldier_index.py` | Write NextSoldier's module index into CLAUDE.md from its reference_tool.py --index, at the pinned commit. |
| `bin/check/run_lua_tests.sh` | Run the given test files (tests/*_test.lua) under LuaJIT from the repo |
| `bin/check/suites.lua` | The test suites grouped by major system: tests/suites.lua names each |
| `bin/gamemode_art.py` | Render the gamemode's menu art from its SVG master. |
| `bin/gmod_plugin.py` | Puts the gmod plugin's tools on sys.path, for this repo's benches and probes |
| `bin/kill_icons_art.py` | Draw HL2's, CS:S's and Black Mesa's weapons as TF2 kill icons, in PhotoCraft. |
| `bin/luals_meta.py` | Write foundation's globals as LuaLS sees them, so the editor knows list.queue and the rest. |
| `bin/map_census.py` | Census of the entity classes TF2 maps use that Sandcastle does not provide. |
| `bin/map_view.py` | Render a view of a .vmf to a PNG, through hammer-mcp's render_vmf_view. |
| `bin/merge_indev.sh` | Merges the work branch into indev and pushes it, Sandcastle first, then jaycemod's pointer to it. |
| `bin/native_linux.py` | Build the repo's binary modules for GMod's Linux server (srcds.py --runtime docker). |
| `bin/nextbot_layout.py` | NextSoldier's engine layout, read and checked offline: the vtable slots and field offsets |
| `bin/ns_fixture_map.py` | Build ns_fixture, the NextSoldier pathing fixture map, through hammer-mcp. |
| `bin/publish_public.sh` | Publishes main to the public mirror (moonexpr/sandcastle-public) without |
| `bin/rooms/ambush.py` | Ambush hints: hiding spots beside the entrances an enemy squad comes through. |
| `bin/rooms/assault_view.py` | Draw an assault's placements on dev_3house's bench, one panel for each enemy position. |
| `bin/rooms/classes.py` | Room classes from the incursion: what each room is for when a round starts (docs/places-plan.md §2.3). |
| `bin/rooms/classes_view.py` | Class a dumped map's rooms from the incursion (classes.py) and draw them from above. |
| `bin/rooms/incursion.py` | Incursion: how each team walks into the map from its spawns (docs/places-plan.md §2.1). |
| `bin/rooms/incursion_view.py` | Draw each team's incursion routes over a dumped map's rooms, the baseline traffic. |
| `bin/rooms/places.py` | What each room is for when a round starts (docs/places-plan.md §2.3). |
| `bin/rooms/places_diff.py` | The rooms whose starting class changes between a revision of places.py and the working tree's, on a dump: |
| `bin/rooms/rooms_dump.lua` | The running map's room graph and windows (the AI war controller's |
| `bin/rooms/rooms_view.py` | Partition a dumped room graph with wartactics.rooms and draw it from above. |
| `bin/sand_migrate.py` | Rewrites Wetsands library files moved into Sandcastle: WS services to round_host, team numbers, modules to plain libraries. |
| `bin/sand_move_library.py` | Moves a Wetsands library (includes/<name>.lua and includes/<name>/) up into Sandcastle and rewrites it. |
| `bin/sdk_layout.py` | The Source SDK's NextBot classes laid out by a compiler, for both of GMod's ABIs, to |
| `bin/sound_pack.py` | Install a sound replacement pack's .wav files under a content sound/ folder, |
| `bin/source_tools.py` | Puts claude-config2's Source and GMod format readers on sys.path (its |
| `bin/strip_attribution.py` | Rewrite a branch's history without Claude or Copilot attribution. |
| `bin/teamtint_bake.py` | Bake Team Tint's team textures, and the addon's own (addons/teamtint). |
| `bin/tf2_server_content.py` | Extract the TF2 models a dedicated GMod server needs, for the in-game harness. |
| `bin/unmodule.py` | Turns a Lua module (...) file into a plain file returning a local table: unmodule.py FILE NAME. |
| `bin/vendor_source_sdk.sh` | Copies the Source SDK 2013 files foundation's crate builds against from a local clone |

## Experiments (28)

Each folder holds its scripts, a README and its results (`results/`, ignored by git).

| Experiment | Question | Status |
|---|---|---|
| `experiments/aiwar-bench/` | what does a change cost or gain the AI war, measured on the same fight: native foundation against the Lua twins, NPC soldiers against bot players, before against after, and how much the soldiers actually fight. | open |
| `experiments/blockers-out/` | Do the binary's traces stop at what the engine's do, what does GMod tell Lua of a door, a brush or a nav area's blocked flag changing, and do NextBot2's own closures agree with the npc feature's blockers they replace? | ? |
| `experiments/bot-player-pathfollower/` | does the engine's `PathFollower::Update`, called on a CLuaNextBotPlayer's INextBot, drive the bot player along a computed `Path` through its `ILocomotion`'s `Approach` and `FaceTowards`, once those slots are answered natively? | **answered 2026-12-14: yes, with conditions; closed the same day by the product step** |
| `experiments/cami-privileges/` | With the editors' and the admin actions' authority put back on CAMI (privileges named `sandcastle_<domain><Permission>`), do the groups the change touches (`ws`, `games`, `rounds`, `features`, `tooling`) pass as they did on indev before it? | answered, 2026-12-24 (sandcastle 94f70b4): ws 858 -> 904 passed, games 1302 -> 1298, rounds 2108 and features 1436 unchanged, 0 failed; tooling 566 passed and 2 failed before and after |
| `experiments/clearance-native/` | Does NextBot2's binary find the same areas and links a hull fits as the Lua measurer it replaces, over a whole mesh, and what does it cost? | ** answered 2026-12-16: the same, every one, and ten times faster |
| `experiments/dev-3house/` | do squads carry out room operations (muster, stage, assault, clear, evacuate) on a small known map, a stage at a time, and how do armed assaults on a held building go? | open |
| `experiments/dev-nb2-lake/` | does NextBot2 walk what TF2's bots walk: sprint jumps, tight corners, ladders from non-standing states (crouched, jumping, swimming), swimming, and an obstacle its nav mesh does not know, crouch-jumped? | ? |
| `experiments/devtools-audit/` | what lives in `.workbench/bin` and `.claude`, how the harness came to be this way, and whether it earns its keep. The answer is the report of 2026-11-13 (`.workbench/artifacts/devtools-report-2026-11-13.pdf`; a copy in iCloud), whose Section 10 the cleanup follows. | answered; kept until the cleanup it ordered is done, then deleted |
| `experiments/dustbowl-stage2/` | on cp_dustbowl's second stage, does BLU take its second point on its own? | open; likely answered, so close it when you agree |
| `experiments/follower-gaps/` | where is the engine's `PathFollower` on NextBot2's native `PlayerLocomotion` (`ns_bots_follow_engine 1`) slower than, stalled against or failing against Lua's `path_delegate` (0) for the AI war's bot players, on single routes and in an 8v8 war? | **answered 2026-12-15 |
| `experiments/foundation-bench/` | are the foundation modules the hand-rolled-code epic (#12) built faster than the code they replaced, as Lua twins and as native twins? | open |
| `experiments/headcrab_reach/` | by the headcrab's reach rule as built (its own hull swept `LATCH_RANGE` ahead a tick; a first contact from behind, judged from where the crab came from, a latch at any height), which leaps from dead astern latch, bite or miss, against TF2's and GMod's standing and crouched bodies? | ** answered 2026-12-24, again after the height rule was removed |
| `experiments/hostage-survey/` | how does the AI war's hostage rescue play on each CS:S map, and where do the maps need hotfixes? | open |
| `experiments/indev-attribution-rewrite/` | Can jaycemod's `indev` be rewritten without Claude attribution when a submodule's `indev` was rewritten too, so that no commit pins a submodule commit that no longer exists? | ** answered, 2026-12-24: yes |
| `experiments/indev-foundation-wartactics-merge/` | Is every file foundation's indev deletes moved or gone, and does anything on the sibling indevs still read what it retires? | answered, 2026-12-24; the records are ` |
| `experiments/indev-nextsoldier-unsafe-audit/` | How many `unsafe` sites in nextsoldier's native crates lack a `SAFETY` statement, on main and on indev? | answered for the indev->main merge review of 2026-12-24 (see the discourse record `indev-nextsoldier-*`) |
| `experiments/indev-sandcastle-dangling/` | After Wetsands' features moved up into Sandcastle on indev, which names does the sandcastle addon's Lua still read that nothing on indev defines (WS.*, gameplay_system.*, the manager modules' functions, GAMEMODE:Include and WS.require targets)? | answered for the indev->main merge review of 2026-12-24 (` |
| `experiments/indev-sandcastle-deletions/` | Of the lines sandcastle's indev deletes against main, which survive somewhere in the indev trees (sandcastle, foundation, nextsoldier, wartactics, jaycemod) and which are gone? | answered for the indev->main merge review of 2026-12-24 (` |
| `experiments/ingame/` | do Sandcastle's features work in game, map by map? | open |
| `experiments/long-ticks/` | what makes a server tick run past 100 ms during an 8v8 AI war of bot players, and what makes it worse with `ns_bots_follow_engine 1`? | **answered 2026-12-15, but for one thing |
| `experiments/nav-seeds/` | does seeding the nav generator at a spawn's origin, rather than at the floor under it, leave the spikes and holes seen at TF2 spawns, and does dropping the seed to the floor (`sv_nav.lua`'s `SeedGround`) remove them? | answered |
| `experiments/navgenplus-obstacle-api/` | does GMod's Lua give NavGen+'s obstacles what phase 1 assumes (docs/navgenplus-obstacles-plan.md §3): a nav area blocked and unblocked from Lua, a block that outlasts the engine's own re-check, and a settled prop's collision convexes and sleep? | answered (2026-12-05; nav blockers 2026-12-06), GMod's Linux x64 server |
| `experiments/ns-bench/` | where do soldiers fail to walk on real geometry? | open |
| `experiments/popfile-corpus/` | How many of the population files a server can see does Sandcastle's popfile reader read, and why does it refuse the rest? | ** open |
| `experiments/rounds-six-bisect/` | which commit broke each of the six `rounds` failures of 2026-12-13 (player_classes 4, player_spectator 1, teams_controller 1), and was it the code or the test? | answered |
| `experiments/routes/` | what do the server's route searches cost, and do they answer the same when told the blockers and spawn rooms as data up front instead of asking Lua rules area by area? | closed 2026-12-13, unanswered by these |
| `experiments/stranding-ab/` | how often do the AI war's soldiers get stuck, one checkout's gamemode against another's? | open |
| `experiments/vbsp-build/` | can a dev map be compiled with no Hammer, no Steam login and no Windows machine: Valve's vbsp built from the public Source SDK 2013 on Linux and run under Wine? | answered, yes |
