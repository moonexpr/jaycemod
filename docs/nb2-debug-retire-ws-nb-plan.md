# Retiring Wetsands' ws_nb_* for NextBot2's nb2_debug

**Carried out (noted 2026-12-24):** `ws_nb_*` is retired. The war's overlay landed as `cl_war_overlay.lua`
and `sh_war_overlay.lua`, not as the `features/war_overlay` planned here. Kept as the record of what
was weighed.

Wetsands' debug layer (`includes/nbdebug`, `sv_nbdebug.lua`, `cl_nb_menu.lua`: `ws_nb_select`,
`ws_nb_debug`, `ws_nb_debug_filter`, `ws_nb_dump`, `ws_nb_behavior_print`) is a copy of NextBot2's
(`addons/nextsoldier/lua/nextbot2/debug`: `nb2_debug_select`, `nb2_debug`, `nb2_debug_filter`,
`nb2_dump`, `nb2_behavior_print`). The copy goes and NextBot2's serves every bot. The operator's
calls (2026-12-02): teach nb2 bot players first; drop the old `includes/npc` NPCs' debug view.

## Done

- **nb2 sees bot players** (nextsoldier 658640a, eb48e27; sandcastle 88108b9). A bot's debug view
  goes through a subject (`nextbot2.debug.subjects`' `SUBJECT`: `Stack`, `Watch`, `PathWatch`,
  `Vision`, `GetVisionParameters`, `Look`). base_nextbot2's bots and NextBotPlayers answer from their entities.
  A host offers the bots the engine knows only as players through
  `hook.Run ("NextBot2DebugBots", found)`. The war offers each bot soldier (`battle_brawlers/sv_bots.lua`),
  so `nb2_debug VISION` draws a war soldier's sight cone, sightings and enemy. Checked live on
  cp_gravelpit: all the war's bot players collected, each with its stack and vision.
- **nb2's context menu** shows on bot players, publishes `nextbot2.debug.menu` (`SelectOption`,
  `DebugMenu`) and runs `NextBot2DebugMenu (menu, index)` for a host's own entries.
- `tests/nextbot2_debug_subjects_test.lua` holds the subjects.

## Left: the Wetsands side

A draft is saved, not committed: `.workbench/artifacts/nb2-debug-retire/wetsands-wip.patch`
(`git apply` it in `addons/sandcastle`), with `war_overlay_sv.lua` beside it (a new file the patch
names: `features/war_overlay/sv.lua`). It does steps 1, 2 and 5 below; the rest is still to do.

1. **The war's overlay becomes its own feature, `features/war_overlay`.** It takes `cl_rooms.lua`,
   `aiwar_overlay.lua` (as `layout.lua`) and `ns_overlay.lua` (as `parts.lua`). `sh.lua` keeps the
   `game_aiwar_rooms` and `game_aiwar_debug` events and adds `game_aiwar_overlay { shown }`.
   `sv.lua`'s `Toggle (ply)` sets `ply.wsAiwarDebug` and tells the viewer. `cl.lua` keeps only the
   war's drawing: soldiers, squads, contacts, lanes, battle lines, rooms, and the soldiers' boxes.
2. **Delete** `includes/nbdebug/{sv,model,cl_marks}.lua`, `sv_nbdebug.lua` and `cl_nb_menu.lua`,
   and their `Include`/`Load`/`AddCSLuaFile` lines. Repoint `cl_aiwar_slots.lua` at
   `nextbot2.debug.menu` and `nextbot2.debug.wire.Allowed`.
3. **Repoint the readers of `includes.nbdebug.model` at `nextbot2.debug.model`**, a superset
   (checked live: every constant and function they read is there, the same):
   - `battle_brawlers/ns_behaviors.lua`, `sv_soldier.lua`, `sv_posts.lua`, `sv_obstacles.lua`;
   - `includes/npc_manager/sv_profile.lua`;
   - `sh_nextsoldier_host.lua` (`Host:PathDebug`);
   - `entities/entities/ws_bot_navigator.lua`.
4. **Hooks:**
   - `sv_soldier.lua`'s `NPCMark` becomes `NextBot2DebugMark`.
   - `ws_bot_navigator`'s `NPCPathComputed` becomes `OnPathComputed`, which nb2 hears.
   - The war's subject `PathWatch` sets `ent.DebugPathWatch`, which the navigator reads, so PATH and
     COST come back for bot soldiers.
   - Drop the `NBDebugNpcs` answerers: `includes/npc_manager/sv.lua` and `battle_brawlers/sv_commands.lua`.
   - `sv_next_soldiers.lua` offers its soldiers through `NextBot2DebugBots`, a subject on its
     `soldier.debug`.
5. **`ws_aiwar_debug`** (`battle_brawlers/sv_commands.lua`) calls
   `WS.Feature ("war_overlay"):Toggle (ply)`. Comments in `sv_report.lua`, `sv_rooms.lua` and
   `sv_classes.lua` name `features/war_overlay`.
6. **`cl_ns_debug.lua`** (the Debug NextSoldier panel):
   - create the overlay parts' client convars (they were `cl_nb_menu.lua`'s);
   - make the overlay box `ws_aiwar_debug`, kept to `WSWarOverlayState`;
   - make the layer boxes and Show/Clear All run `nb2_debug` and `nb2_debug_select`, and add VISION;
   - add the war's entries to nb2's menu through `NextBot2DebugMenu`: "Trace bridge"
     (`ws_aiwar_trace`) and the overlay's parts.
7. **Tests:**
   - `features_nbdebug_model_test.lua` → `nextbot2_debug_model_test.lua`, against `nextbot2.debug.model`;
   - `features_nbdebug_aiwar_overlay_test.lua` → `features_war_overlay_layout_test.lua`;
   - `features_nbdebug_ns_overlay_test.lua` → `features_war_overlay_parts_test.lua`;
   - `cfg_defaults_test.lua:59` → `features.war_overlay.parts`;
   - `nbdebug_contract_test.lua`: keep its path-generator and bot-steering cases, and test the war
     overlay's events (aiwar fires, `war_overlay/sh.lua` defines, `war_overlay/cl.lua` hears);
   - `ns_debug_panel_test.lua` to the new commands;
   - `tests/suites.lua`'s features group.
8. **Docs:** `docs/ns-debugging.md` names `ws_nb_select`.

## Known gaps after it

- LOOK_AT for bot players: the old layer showed `engine.LookLines`. The war's subject's `Look` is
  nil until a bot player has a networked look.
- Two box overlays above a war soldier when both are on: nb2's and the war overlay's.
- `includes/npc`'s NPCs have no debug view (the operator's call).
