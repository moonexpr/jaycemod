# Adversary on the jaycemod "merge with named conditions" verdict

Saved by the main session from the adversary's hand-back (the adversary writes no files). Head: jaycemod indev `fd8acfd`.

**Does the verdict survive?** Its direction does: no demonstrated breakage makes the branch unmergeable, and four more test groups run green. Its condition list does not: it misses a verified authority change, and its waiver clause reduces it to condition 1 alone.

## Objections, worst first

### 1. (verified by reading both sides) The merge changes who may run admin actions, and the review never mentions it
- On main: editor actions need the CAMI privilege `sandcastle.tamper` (or `.round`) and the switch `mp_tampering_enabled` (sandcastle 0f45582 `gamemodes/wetsands/gamemode/sh_editors.lua:15`, `includes/system/permissions.lua:111`). Bring, Go To, Respawn, Slay and Switch Team need `sandcastle.players` (`sh_admin_properties.lua:38`).
- On indev: all of them ask `GM:MayTamper`, which reads the new convar `sv_gameplay_tampering`, default 2 = `ply:IsAdmin ()` (`gamemodes/sandcastle/gamemode/tampering.lua:43-63`, `:76`, `:110-114`; `editor_actions.lua:132-184` give no `may`). Wetsands does not override `MayTamper`.
- What fails: `mp_tampering_enabled 0` no longer turns off the right-click cart, control point, reset round, round clock and conditions entries. A server whose admin mod withholds `sandcastle.players`, `.tamper` or `.round` from a group now gives those actions to every `IsAdmin` user. `sv_gameplay_tampering 3` gives Slay, Respawn and Switch Team on other players to everyone. The console commands for the same actions still ask CAMI (`wetsands/gamemode/sv_match_control.lua:118-128`), so two authorities disagree.
- The suite cannot catch it: `tests/editor_actions_test.lua` was rewritten to assert the new model; main's case "an action needs the tampering privilege unless it names another" is gone.
- The branch knows: `docs/wetsands-features-retirement-plan.md`, doubt 7.
- Cost: on a default setup the same people hold both; it bites an operator who customised privileges or turned tampering off. Still a product decision no condition asks for.

### 2. (argued, with evidence) The conditions, all met, would not catch a broken client realm
- Condition 2 cannot see a client: the tests run over fakes.
- Condition 3 is "the author decides", and the verdict lets 2 to 4 be waived, leaving condition 1, which `docs/indev-review.md` already states.
- Not cited by the review: the fourteen "Doubts, each to settle in the game" in `docs/wetsands-features-retirement-plan.md` (about lines 668-710). Doubt 8: entities converted to folders "load from `shared.lua` alone: whether GMod loads each and clients get what they read is unchecked". Doubt 9: always-loaded glue relies on `WS.HUD` existing by `Initialize`. Doubt 5: Sandcastle alone with `sandcastle_gameplay 0/1` is unverified.
- Not shown: an actual client fault. A static pass over Sandcastle's send list found every file `cl_init.lua` runs is sent (125 server files, 136 sent, 129 client-run, none missing).

### 3. (demonstrated) Condition 2 has no pass criterion, and the script is red on a clean tree
- On the assembled tree at the pins, `check_lua.sh ws` prints `TOTAL 846 passed, 0 failed` and exits 1; `check_lua.sh features` prints `TOTAL 1436 passed, 0 failed` and exits 1.
- Cause: 28 files using GMod's `continue`, `!` and `&` fail `luajit -b` (`spawnmenu/*`, `editor_player.lua`, `cl_search_models.lua`, `gui/iconeditor.lua`, `gmod_tool/*`, `vendor/jazztronauts/*`). Not a regression: same syntax at main's pin.
- Cost: a new syntax error in any Sandcastle file shows as one more `luajit:` line among 28; those files, mostly client files, get no check at all.
- The other direction: four groups the review skipped were run, both passes: rounds 2,088, ws 846, features 1,436, games 1,302, each 0 failed. With the architect's three, 7 of 11 groups are seen green. Still unrun here: foundation, nextsoldier, war, addons (the other architects ran foundation, war and nextsoldier green on their own composed trees).

### 4. (demonstrated in part) The hook patching has two concrete failure modes, and the dev reload cannot reload the code that depends on it
Probe: the real `gameplay/init.lua` under LuaJIT with its parts stubbed; GMod's `hook.Call` and gamemode inheritance are a model, not the game's.
- Re-running the unit's file doubles callbacks: `callbacks`, `patches` and `settled` are file locals (`init.lua:58-61`), so a second run wraps the old patch. One event ran its callback 2, 3, then 4 times after 1, 2, 3 re-runs. Whether anything on a server re-runs that file is unverified.
- A derived gamemode can lose an event before the first `Think` if it hooks an event and then writes its own `GM:<event>`. Latent, not live: Wetsands' only such event, `EntityTakeDamage`, is included at `wetsands/gamemode/init.lua:128`, before the unit at `:159`.
- Any `hook.Add` listener that answers silences every part's callback for that event; `game_mvm.lua:214`'s `FlagRules` is an instance, possibly intended.
- Reload (evidenced, not run): `addons/sandcastle_dev/lua/sandcastle_dev/sv_reload.lua:429-432` says a gameplay-unit part "this reload does not adopt yet". Rounds, capture, flag, payload, MvM, hostage, defuse and match start cannot be loaded with `dev.reload`; each change needs a changelevel.

### 5. (evidenced) Condition 1 forbids squashing the submodules but says nothing of jaycemod's own PR
- All five repositories allow merge, squash and rebase, and `main` is unprotected.
- A squash or rebase merge of jaycemod's PR leaves `indev` no descendant of `main`; every later indev-to-main merge then replays the 228 commits.

## Where the review is overstated
- R5 (`round_manager` lost its tests) is too heavy as merge-blocking: `TimeLeft`, `AddTime`, `SetTimeLeft` and `Announce` are four thin delegations (`includes/modules/round_manager.lua:66-95`), reached only from the admin editors.
- `aiwar_drive_orders_test` was renamed to `aiwar_vinput_commands_test` (38a2c81), not deleted.

## Attacked and found sound
- Repointed tests: 5,904 cases on main, 6,111 on indev; 224 names gone, 134 in deleted files; the sampled rest follow code that was removed or moved. The only loosening beyond the five the branch names is the privilege case in objection 1.
- All 54 `concommand.Add` in the indev gamemodes and the one `game_events.Accept`: every one that changes the game is gated.
- No code still names the retired modules; every `round_manager.*` call resolves.
- "Main is broken for the gmod plugin": true as a parse of `gmod.toml`; no server was started from it.
- No secrets in the added lines.

## Could not check
- Whether GMod's Lua autorefresh or anything on the dev server re-runs `gameplay/init.lua` (would make the doubling live).
- Whether the model of `hook.Call` matches the running game (one `lua_run` settles it).
- Whether doubts 8 and 9 are real client faults (only a client reading `lua_errors`).
- Whether the authority change in objection 1 was intended.
