# .workbench

<!-- Written by `dt devtools/index`: edit the tools' first lines, not this file. -->

## Tools (34)

| Tool | What |
|---|---|
| `bin/check/check_engine_names.sh` | Whether Garry's Mod already defines a console name: searches the strings of |
| `bin/check/check_lua.sh` | Check groups of the test suites (tests/suites.lua, one group a major |
| `bin/check/check_lua_gate.py` | A PreToolUse hook (.claude/settings.json) that keeps an agent's Lua checks |
| `bin/check/check_names.py` | Check Sandcastle's own names in Lua: no TF2 in them, and every hook and networked var has both ends. |
| `bin/check/check_totals.sh` | check_totals.sh BASE: the LuaJIT test total never drops, commit by commit. |
| `bin/check/lua_format.py` | Format Lua (GLua) the way notcake formats gcompute and glib. |
| `bin/check/run_lua_tests.sh` | Run the given test files (tests/*_test.lua) under LuaJIT from the repo |
| `bin/check/suites.lua` | The test suites grouped by major system: tests/suites.lua names each |
| `bin/gamemode_art.py` | Render the gamemode's menu art from its SVG master. |
| `bin/gmod_plugin.py` | Puts the gmod plugin's tools on sys.path, for this repo's benches and probes |
| `bin/kill_icons_art.py` | Draw HL2's weapons as TF2 kill icons, in PhotoCraft. |
| `bin/map_census.py` | Census of the entity classes TF2 maps use that Sandcastle does not provide. |
| `bin/map_view.py` | Render a view of a .vmf to a PNG, through hammer-mcp's render_vmf_view. |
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
| `bin/sdk_layout.py` | The Source SDK's NextBot classes laid out by a compiler, for both of GMod's ABIs, to |
| `bin/sound_pack.py` | Install a sound replacement pack's .wav files under a content sound/ folder, |
| `bin/source_tools.py` | Puts claude-config2's Source and GMod format readers on sys.path (its |
| `bin/strip_attribution.py` | Rewrite a branch's history without Claude or Copilot attribution. |
| `bin/teamtint_bake.py` | Bake Team Tint's team textures, and the addon's own (addons/teamtint). |
| `bin/tf2_server_content.py` | Extract the TF2 models a dedicated GMod server needs, for the in-game harness. |
| `bin/vendor_source_sdk.sh` | Copies the Source SDK 2013 files foundation's crate builds against from a local clone |

## Experiments (16)

Each folder holds its scripts, a README and its results (`results/`, ignored by git).

| Experiment | Question | Status |
|---|---|---|
| `experiments/aiwar-bench/` | what does a change cost or gain the AI war, measured on the same fight: native foundation against the Lua twins, NPC soldiers against bot players, before against after, and how much the soldiers actually fight. | open |
| `experiments/dev-3house/` | do squads carry out room operations (muster, stage, assault, clear, evacuate) on a small known map, a stage at a time, and how do armed assaults on a held building go? | open |
| `experiments/dev-nb2-lake/` | does NextBot2 walk what TF2's bots walk: sprint jumps, tight corners, ladders from non-standing states (crouched, jumping, swimming), swimming, and an obstacle its nav mesh does not know, crouch-jumped? | ? |
| `experiments/devtools-audit/` | what lives in `.workbench/bin` and `.claude`, how the harness came to be this way, and whether it earns its keep. The answer is the report of 2026-11-13 (`.workbench/artifacts/devtools-report-2026-11-13.pdf`; a copy in iCloud), whose Section 10 the cleanup follows. | answered; kept until the cleanup it ordered is done, then deleted |
| `experiments/dustbowl-stage2/` | on cp_dustbowl's second stage, does BLU take its second point on its own? | open; likely answered, so close it when you agree |
| `experiments/foundation-bench/` | are the foundation modules the hand-rolled-code epic (#12) built faster than the code they replaced, as Lua twins and as native twins? | open |
| `experiments/hostage-survey/` | how does the AI war's hostage rescue play on each CS:S map, and where do the maps need hotfixes? | open |
| `experiments/ingame/` | do Sandcastle's features work in game, map by map? | open |
| `experiments/nav-seeds/` | does seeding the nav generator at a spawn's origin, rather than at the floor under it, leave the spikes and holes seen at TF2 spawns, and does dropping the seed to the floor (`sv_nav.lua`'s `SeedGround`) remove them? | answered |
| `experiments/nextbot-linux-paths/` | can NextBot2's native path cost (`nextbot2.locomotion.path_cost`, Direct) and `engine.ComputePath` (slice 6 of `addons/nextsoldier/docs/nextbot2-linux-plan.md`) bind on GMod's linux64 `server.so` as they bind on win64? | answered |
| `experiments/nextbot-linux-players/` | do NextBot2's bot players (slice 5 of `addons/nextsoldier/docs/nextbot2-linux-plan.md`) work on the Linux server's server.so: `player.CreateNextBot2`, the stacks, `Pace`/`Update`, the components from Lua, the buttons, the legs and `GroupPush`, `Drive`, the reads a soldier makes, and kicks and level changes? | ? |
| `experiments/nextbot-trace-hitboxes/` | why does NextBot2's Linux trace (`nextbot2.engine.TraceLine`) stop at a NextBot's collision box where `util.TraceLine` stops at its hitboxes, and what makes the two equal? | answered |
| `experiments/ns-bench/` | where do soldiers fail to walk on real geometry? | open |
| `experiments/routes/` | what do the server's route searches cost, and do they answer the same when told the blockers and spawn rooms as data up front instead of asking Lua rules area by area? | open, but `record_routes |
| `experiments/stranding-ab/` | how often do the AI war's soldiers get stuck, one checkout's gamemode against another's? | open |
| `experiments/vbsp-build/` | can a dev map be compiled with no Hammer, no Steam login and no Windows machine: Valve's vbsp built from the public Source SDK 2013 on Linux and run under Wine? | answered, yes |
