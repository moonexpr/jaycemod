# nbdebug

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`, nextsoldier `b8b022b`, wartactics
`c475c1a`). Paths under `gamemode/` are `addons/sandcastle/gamemodes/wetsands/gamemode/`. No
`main`-era draft existed for this feature.

**What it is:** Wetsands' copy of the NextBot debug layer (`ws_nb_select`, `ws_nb_debug`,
`ws_nb_debug_filter`, `ws_nb_dump`, `ws_nb_behavior_print`: PATH, COST, BEHAVIOR, LOOK_AT, NAV,
MARKS for each NPC an admin selects), which NextBot2 now carries itself as `nb2_*`
(`addons/nextsoldier/lua/nextbot2/debug/`), plus one thing NextBot2 does not have: the **AI war's
overlay** (the AIWAR layer and `ws_aiwar_debug`: soldiers' boxes, squads, contacts, lanes, battle
lines, rooms), which it also draws in nb2_debug's custom slot `GAME1`. The retirement plan
(`docs/nb2-debug-retire-ws-nb-plan.md`) deletes the copy and keeps the overlay; on `indev` none of
its Wetsands steps have landed (the folder, `sv_nbdebug.lua` and `cl_nb_menu.lua` are all present;
the WIP patch it names, `.workbench/artifacts/nb2-debug-retire/`, is not in this checkout).

**Size:** 2,516 lines in 9 files, plus 304 lines of root glue that exists only for it.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` (one Subscription per admin, watches, sends) | 513 |
| sh | `sh.lua`: 7 `game_nb_debug_*` events (lines 1-115) and the war overlay's `game_aiwar_rooms`, `game_aiwar_debug` (116-220) | 220 |
| cl | `cl.lua` 616 (one pass for every layer and the war overlay), `cl_marks.lua` 70, `cl_rooms.lua` 102 (the war's rooms) | 788 |
| pure modules | `model.lua` 897, `ns_overlay.lua` 45 (the war overlay's parts and convars), `aiwar_overlay.lua` 36 (box layout), `war_slot.lua` 17 (the GAME1 claim) | 995 |
| root glue | `sv_nbdebug.lua` 61 (the five `ws_nb_*` commands; the GAME1 claim on the server; `init.lua:147`), `cl_nb_menu.lua` 154 (the NPC context menu, `WS.NpcDebugMenu`, `WS.NpcDebugAllowed`, the overlay's client convars; `cl_init.lua:43`), `cl_ns_debug.lua` 89 (the Debug NextSoldier panel; `cl_init.lua:46`) | 304 |

## State it holds

- Server controller (`sv.lua`): per admin a `Subscription` (layers, selection, filter), the bots and
  NPCs of the last `Collect`, path watches, the last path report per entity, behaviour logs. Lives
  for the map; per entity until `EntityRemoved`.
- `ply.wsAiwarDebug` (`sv.lua:386`) and `ply.wsWarOverlay` (`sv_nbdebug.lua:59`): who sees the war
  overlay, read by the AI war's `sv_report.lua:295`.
- `ent.DebugPathWatch` on NextSoldier NPCs and bot players (`sv.lua:118`).
- Client view: received layers by entity index, marks (`cl_marks.lua`), rooms (`cl_rooms.lua`).

## Wiring

- Commands: `ws_nb_select`, `ws_nb_debug`, `ws_nb_debug_filter`, `ws_nb_dump`,
  `ws_nb_behavior_print` (`sv_nbdebug.lua:5-48`), gated by the `NPC_DEBUG` permission; a command
  loads the feature (`sv_nbdebug.lua:44`), as does a viewer of the war's GAME1 slot (`:60`).
- Server hooks: `Think ws_nbdebug` (0.25 s tick, 0.5 s NAV), `NPCPathComputed` and `OnPathComputed`
  `ws_nbdebug`, `EntityRemoved ws_nbdebug`, `NPCMark ws_nbdebug` (`sv.lua:348-376`).
  Runs `NBDebugNpcs (found)` (`sv.lua:92`), answered by `npc/sv.lua:162`,
  `aiwar/sv_commands.lua:210`, `sv_next_soldiers.lua:376`; also walks `nextbot2.npc.Iterator`.
- Events (`sh.lua`): `game_nb_debug_state`, `_path`, `_cost`, `_behavior`, `_nav`,
  `_npc_removed`, `_mark`; the war's `game_aiwar_rooms`, `game_aiwar_debug`.
- NextBot2: claims `nextbot2.debug.model.GAME1` with the war overlay on both realms
  (`war_slot.lua`, `sv_nbdebug.lua:56`, `cl.lua:428`).
- Client: `PostDrawTranslucentRenderables ws_nbdebug`, `WS.HUD:Add ("debug.nbdebug")`
  (`cl.lua:413,611`); runs `NBDebugState` (`cl.lua:108,180`), heard by `cl_nb_menu.lua:42`,
  `cl_ns_debug.lua:26`; `cl_nb_menu.lua` creates the `ns_<part>_debug` client convars.
- Calls into npc: `WatchPaths` (`sv.lua:117,163`).

## Inbound: who uses it

- Its model, `includes.nbdebug.model`: every name it publishes is also in `nextbot2.debug.model`
  (1,665 lines) but the layer `AIWAR` (`model.lua:28`); `DUMP_DIR` is `ws_nb` here, `nb2` there.
  Checked by name on `indev`; not checked value by value. Readers:
  - `entities/soldier/travel.lua:10` (`MARK_DETOUR`, `_GAVE_UP`, `_HOP`, `_PASS`, `_REPATH`,
    `_SIDESTEP`), `includes/trait_soldier.lua:31,280` (`MARK_DOOR`, lazily),
    `aiwar/sv_posts.lua:6` (`MARK_RECOVERED`), `aiwar/sv_obstacles.lua:8` (`MARK_CART`),
    `npc/sv_profile.lua:79` (`NewCostRecorder`, `NewPathReport`, `MoveOfSegment`).
  - `sh_nextsoldier_host.lua:38`: `Host:PathDebug ()` answers Wetsands' copy, so NextBot2's own
    path recording (`nextsoldier/lua/nextbots/base_nextbot_player.lua:1090`,
    `entities/base_nextbot2/locomotion/sv_locomotion.lua:378,407`) runs on it under Wetsands. The
    addon's default host answers `nextbot2.debug.model` (`nextsoldier/host.lua:149`).
  - `cl_nb_menu.lua`, `cl_ns_debug.lua` (layer names).
- The controller: `aiwar/sv_commands.lua:205` (`ws_aiwar_debug` → `ToggleLayer (ply, AIWAR)`),
  `sv_nbdebug.lua:44,60`.
- `WS.NpcDebugMenu`, `WS.NpcDebugAllowed` (from `cl_nb_menu.lua`): `cl_aiwar_slots.lua:243,248`.
- The war overlay's events are fired by the AI war (`sv_report.lua:310`, `sv_rooms.lua:346`,
  `sv_classes.lua:281`) and drawn here.
- Hooks it hears are run by `trait_soldier.lua:320` (`NPCMark`) and `npc/sv_profile.lua:97`
  (`NPCPathComputed`).
- Entities: none call it; NextSoldier NPCs and bot players are read through `DebugStack`,
  `DebugWatch`, `DebugPathWatch` (`sv.lua:29-40,118`).
- The addons name it only in comments (NextBot2's `debug/{model,sv,cl}.lua:2`, foundation's
  `state_chart.lua:484`): nothing in them reads it.

## Outbound: what it uses

- NextSoldier addon: `nextbot2.debug.model` (`Claim`, `GAME1`), `nextbot2.npc.Iterator`.
- games: `npc.nextbot` (Npc's `Stack`, `Watch`, `Describe`) through what `NBDebugNpcs` hands it.
- features: `npc` (`WatchPaths`); the AI war through `ply.wsAiwarDebug` and its events.
- WS: `WS.Events`, `WS.HUD`, `WS.Can`, `WS.CompleteOptions`; foundation through the model.

## Client side

`cl.lua` is the one view: the six NextBot layers for each NPC and the AI war overlay, lines and areas
after the translucent renderables, then one box per NPC over its head (laid out by
`aiwar_overlay.lua`), labels, marks (`cl_marks.lua`) and the war's rooms (`cl_rooms.lua`). Sent to
clients when the server loads the feature. `cl_nb_menu.lua` and `cl_ns_debug.lua` load always.

## Tests

- `features_nbdebug_model_test.lua` (the model), `features_nbdebug_war_slot_test.lua`,
  `features_nbdebug_aiwar_overlay_test.lua`, `features_nbdebug_ns_overlay_test.lua`.
- `nbdebug_contract_test.lua` (reads `sv.lua`; holds the events' three ends and the path generator
  and bot-steering cases), `ns_debug_panel_test.lua`, `cfg_defaults_test.lua:69`.
- Readers' tests that require the model: `aiwar_soldier_behaviors_test.lua`,
  `aiwar_points_test.lua`, `aiwar_soldier_trait_test.lua`, `aiwar_soldier_folder_test.lua`;
  `nextsoldier_bot_players_test.lua` (`NBDebugNpcs`); `npc_controller_load_test.lua`.

## Sandcastle counterpart

None in Sandcastle. The counterpart is NextBot2's own layer in the NextSoldier addon,
`nextbot2/debug/` (`model`, `sv`, `cl`, `cl_menu`, `wire`, `subjects`, `trace`, `route_record`):
`nb2_debug_select`, `nb2_debug`, `nb2_debug_filter`, `nb2_dump`, `nb2_behavior_print`, its context
menu (`nextbot2.debug.menu`: `SelectOption`, `DebugMenu`, `cl_menu.lua:95`), its permission
(`wire.lua:20`, `Allowed`), the hooks `NextBot2DebugBots`, `NextBot2DebugMark`,
`NextBot2DebugState`, `OnPathComputed`, and four custom slots a host claims (`GAME1`, `ADDON1-3`).
It already sees the war's bot players: the war answers `NextBot2DebugBots`
(`aiwar/sv_bots.lua:37`). The dev workbench (`addons/sandcastle_dev`) holds nothing of it and needs
nothing of it: every `ws_nb_*` command has its `nb2_*` twin.

## Proposed destination

1. **The copy of the NextBot layer** → **delete**: `sv.lua`, `model.lua`, `cl_marks.lua`, `cl.lua`
   but for the war's drawing, `sh.lua`'s seven `game_nb_debug_*` events, `sv_nbdebug.lua`,
   `cl_nb_menu.lua` (about 1,900 lines). Reason: NextBot2's model covers every name but `AIWAR`,
   and nb2's layer serves every NextBot2 bot and bot player. What readers do instead:
   - the six `MARK_*` readers and `npc/sv_profile.lua` read `nextbot2.debug.model` (same names);
   - `sh_nextsoldier_host.lua`'s `PathDebug` override goes, leaving the addon's default;
   - `trait_soldier.lua`'s `NPCMark` becomes `NextBot2DebugMark`; `NPCPathComputed` goes with
     npc's path watch (npc record, piece 5);
   - the three `NBDebugNpcs` answerers go; `sv_next_soldiers.lua` answers `NextBot2DebugBots`;
   - `cl_aiwar_slots.lua` reads `nextbot2.debug.menu` and `wire.Allowed`.
   This is the retirement plan's steps 2-4 and 7, unchanged.
2. **The AI war's overlay** (`aiwar_overlay.lua` 36, `ns_overlay.lua` 45, `war_slot.lua` 17,
   `cl_rooms.lua` 102, `cl.lua`'s war drawing (the war, battle lines, soldiers' boxes and labels,
   about 300 lines, inferred from the function bounds), `sh.lua`'s two war events (105), and the
   overlay half of `cl_ns_debug.lua`) → **Wetsands, the AI war's presentation**: its client view,
   drawn in the `GAME1` slot it claims. About 600 lines, one reader (the war), so not a global: a
   part of the war's own tree. The plan names it `features/war_overlay`; with features retired it
   is the war's, so where it lands is the aiwar record's call. Contestable: keep `ns_overlay`'s
   parts as the `ns_<part>_debug` convars' owner in root glue (`cl_ns_debug.lua`), since the panel
   and the menu both read them; cost: the overlay's vocabulary in two places.
3. **`cl_ns_debug.lua`** (the Debug NextSoldier panel) → **Wetsands root glue**, kept, its layer
   boxes running `nb2_debug`/`nb2_debug_select` and the overlay's toggle `ws_aiwar_debug` (plan
   step 6). It is presentation of the war's tools, which Wetsands keeps.
4. **Nothing goes to the dev workbench.** `ws_nb_dump` and `ws_nb_behavior_print` have nb2 twins.

## Blockers and risks

- **The retirement is unstarted on `indev`**, and its WIP patch is not in this checkout: the plan's
  steps must be done (or redone) before the feature can be removed. The handoff
  (`docs/nb2-debug-retire-handoff.md`) is written against `main`'s branches.
- **`Host:PathDebug` under Wetsands is the copy.** Deleting `model.lua` before repointing
  `sh_nextsoldier_host.lua:38` breaks NextBot2's own path recording for every bot on Wetsands.
- **`AIWAR` is a layer name the war's command and panel use** (`aiwar/sv_commands.lua:205`,
  `cl_ns_debug.lua`); nb2's model has no `AIWAR`, so the toggle must become the war's own
  (`ply.wsAiwarDebug`) or a `GAME1` subscription, as the plan's step 5 says.
- **Coverage lost** (plan's known gaps): LOOK_AT for bot players until they network a look; the
  Halloween NPCs' debug view (the operator's call). Inferred, not checked: `base_nextsoldier_npc` is
  on `base_nextbot2`, so nb2_debug may already show the bosses' stacks through their entities.
- **AI war coupling:** the war fires the overlay's events and reads `ply.wsAiwarDebug`; the overlay
  must move with the war's own migration, not before.
