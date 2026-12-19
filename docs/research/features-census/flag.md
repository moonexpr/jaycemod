# flag

**What it is:** TF2's capture the flag under Wetsands' round. It holds:
- the ctf `Mode` (score by captures, a time-limit win);
- the flag rules it answers for Sandcastle's `item_teamflag` (`FlagRules`, `FlagTeam`);
- the flag events, turned into announcer lines, the CTF crit bonus and a `FlagCaptured` hook;
- TF2's flag panel on the HUD;
- a soldier mixin (`soldier.lua`) that gives NextSoldier's bots the flag questions.

Sandcastle's `item_teamflag`, `func_capturezone` and `game_ctf` do the flag itself.
Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`).

**Size:** 592 lines in 4 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 179 |
| cl | `cl.lua` | 221 |
| sh | none | 0 |
| pure modules | `model.lua` 136 (the states, event kinds, `MayBeCapped`, snapshots, the Mode `ctf` with `PRIORITY` 1.5, panel helpers), `soldier.lua` 56 | 192 |
| resources.lua | none | 0 |

## State it holds

- The controller holds `tally = Game.tally`: Sandcastle's `game_ctf` tally, shared rather than copied. It also holds the mode.
- Flags and zones live on their entities.
- Client: the panel's animation state.
- Everything lasts for the map.

## Wiring

- Convar: `tf_ctf_bonus_time`.
- At load: `rounds:SetMode (Flag.Mode)`.
- Hooks:
  - `FlagRules`: answered from the mode's `FLAG_*` fields, so MvM's mode can change who carries;
  - `FlagTeam`: `WS.TeamNumber`;
  - `FlagEvent`: logs; runs `hook.Run ("FlagCaptured")`; plays announcer lines through `WS.BroadcastSoundscape`; gives `CRITBOOSTED_CTF_CAPTURE` to the capping team's players and soldiers; plays MvM's `InvadeLines`.
- Overrides Sandcastle's `Game.AnnounceCapture` (a `PrintMessage` center line, `game_ctf.lua:158-160`) with nothing, because the feature announces captures itself.
- `Snapshot`/`Restore`, for the workbench.
- API: `Flags`, `Zones`, `CapLimit`, `FlagAt`, `ZoneTeam`, `Give`, `Rules`.
- Loading: `init.lua:254` (`OnControllerAdded`).

## Inbound: who uses it

Code:
- `init.lua:254`: loads it.
- `sv_next_soldiers.lua:58`: applies `soldier.lua`'s `Apply` to the bot class.
- `battle_brawlers/sv_field.lua:151`: `FlagsSnapshot` reads `Flags`, `Zones`, `tally` and `CapLimit`.
- Listeners on the `FlagCaptured` hook: `battle_brawlers/sv_gestures.lua:83` and `sv_player_analytics.lua:89`.
- `includes/mvm/sv.lua`: `Give` (the bomb).
- `includes/defuse/sv.lua` and `defuse/cl.lua`: the bomb is a flag.
- `cl_objectives.lua`: draws over `game_ctf:CreatePanel`.
- `sandcastle_dev/sv_state.lua:583,720`: snapshots.

Entities:
- `ent_gameplay_zone:20`: `tally:Captures`.
- `ent_gameplay_flag:23`: `FlagAt`.
- `npc_ctfbot.lua:42`: `soldier.lua`'s `Apply`.

## Outbound: what it uses

- Sandcastle:
  - `game_ctf`: `tally`, `Lines`, `InvadeLines`, `AnnounceCapture`;
  - `item_teamflag`: its NW2 `flag_*` (`init.lua:161-176`);
  - `func_capturezone`: `flag_zone_<t>` (`func_capturezone.lua:64`);
  - the globals `flag_caps_*`, `flag_caplimit`, `flag_scores`.
- Wetsands: rounds (`SetMode`), `WS.TeamNumber`, `WS.BroadcastSoundscape`, the condition `CRITBOOSTED_CTF_CAPTURE`, and `ws_mvm`.

## Client side

`cl.lua` is TF2's flag panel: each flag's status icon, the carried image, a compass to the flag, and the caps slots. When `ws_mvm` is set it shows MvM's bomb image instead.

It reads only Sandcastle's networked values and `ws_mvm`, so it would run on Sandcastle once `ws_mvm` is replaced.

## Tests

- `flag_test` (1037)
- `aiwar_ctf_test` (301)
- `rounds_game_test` (1785; ctf among other games)
- `nextsoldier_bot_players_test`, `dev_reload_trait_test`, `dev_run_test`, `cfg_defaults_test`

## Sandcastle counterpart

- `game_ctf` (195 lines):
  - `Lines` and `InvadeLines` (`:40`, `:55`), defined but played by nothing in Sandcastle's tree (checked by grep on `indev`);
  - the tally and `tf_flag_caplimit`;
  - `TeamScored` → `AnnounceCapture`, then `round_manager.EndRound` at the limit;
  - `Standing`;
  - no `CreatePanel`.
- `item_teamflag` (460 server, 141 shared; `state.lua` holds HOME, CARRIED and DROPPED) and `func_capturezone`.
- Under Wetsands, `AddTeamScore` runs `game_manager.RunActive ("TeamScored")` (`sv_round_manager.lua:48-51`), so `game_ctf`'s tally already works there.

| | |
|---|---|
| Only Wetsands does | plays the lines; the crit bonus; `FlagCaptured`; the flag panel; the soldier mixin; MvM's carrier rules; snapshots |
| Only Sandcastle does | the flag entity, zones, the tally, the cap limit, the round's end |
| Duplicated outright | `model.lua`'s HOME, CARRIED and DROPPED and its event kinds (`item_teamflag/state.lua:9-10`); the Mode's win by capture count beside `game_ctf`'s `TeamScored` |

## Proposed destination

1. **Sandcastle game class `game_ctf`** (existing, about +60 lines). It takes:
   - playing its own `Lines` and `InvadeLines` from `AnnounceCapture` and a `FlagEvent` answer;
   - the crit bonus, as a rule key so that a gamemode without TF2 conditions can turn it off;
   - the `FlagCaptured` hook, unless its listeners move to `FlagEvent` instead;
   - `tf_ctf_bonus_time`;
   - `CreatePanel`.

   Reason: the lines are already there, unplayed, and the rest is ctf's own rule.
2. **Sandcastle root glue `hud/cl_flags.lua`** (from `cl.lua`, about 220 lines), drawn by `game_ctf:CreatePanel`. `ws_mvm` becomes the active game's name.
3. **Trait `trait_flag_carrier`** (`includes/trait_flag_carrier.lua`, from `soldier.lua`'s 56 lines), working on the values of Sandcastle's `item_teamflag`.
   *Contestable:* it uses `WS.TeamNumber`. As a Sandcastle trait it must use `Entity:Team` (`trait_teamplay`) instead. The alternative is to keep it a Wetsands module in the soldier's folder `entities/soldier/`; that costs nothing but keeps it Wetsands-only. Its two readers are both soldiers (`npc_ctfbot`, the bot class), so the soldier's folder is the cheaper home unless a Sandcastle bot needs it.
4. **Wetsands root glue:**
   - the workbench snapshot, or delete it with the feature-controller model;
   - `FlagTeam`'s `WS.TeamNumber` answer, if Wetsands' team numbers still differ from Sandcastle's.
5. **Delete:** `model.lua`'s duplicate constants, the Mode (it moves into `game_ctf`), `sv.lua`, and the `AnnounceCapture` override.

## Blockers and risks

- **Top blocker:** the Mode is a Wetsands round Mode (`PRIORITY`, `TimelimitWin`, `FLAG_CAPS_SCORE`). Its win rule needs Sandcastle's round (slice 3) to carry the time-limit win by captures.
- MvM's carrier rules ride the same `FlagRules` answer. MvM must move with flag, or leave `FlagRules` to Sandcastle's `game_mvm`, which already answers it.
- The crit bonus touches Wetsands' conditions (`gameplay.players.condition_effects`), which Sandcastle lacks. It needs a hook or a rule key, not a direct call.
- The AI war's field reads `Flags`, `Zones` and `tally`; it must read the entities and `game_ctf` instead.
- Defuse builds its bomb as an `item_teamflag` and reads flag fields.
