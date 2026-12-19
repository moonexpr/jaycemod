# payload

**What it is:** TF2's payload and payload race under Wetsands' round. It holds:
- the payload `Mode` (the round's HUD type, the win lines);
- the cart rules it answers for Sandcastle's `team_train_watcher` (`CartRules`, with the speed scale the editor sets);
- the cart's events, turned into announcer lines, admin notices and capture calls;
- the round clock, held while a cart is pushed;
- a copy of Sandcastle's cart HUD, published and drawn under `ws_cart_*` names.

Sandcastle's own `team_train_watcher` drives the cart itself.
Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`).

**Size:** 738 lines in 7 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 244 |
| cl | `cl.lua` | 312 |
| sh | none | 0 |
| pure modules | `model.lua` 19 (speed clamp 0.1-4, `AUDIENCE_*`, `CAPPERS_BLOCKED`), `race.lua` 54 (`Leader`, `OutcomeLines`, `Sounds`), `round.lua` 19 (Mode `payload`, `PRIORITY` 2, `HUD_PAYLOAD`, `RoundWinLines`), `hud.lua` 80 (the HUD's encoding) | 172 |
| resources.lua | soundscapes `Announcer.Cart.Warning`, `Announcer.Cart.FinalWarning` | 10 |

## State it holds

Controller (`sv.lua:31-42`), kept for the map:
- `rounds` and `capture`, the two controllers it calls;
- the watchers seen, through `GAMEMODE:GetControllers ("cart")` (`:43`);
- whether there are multiple trains (`BindEscort`, `:62`);
- the speed scale (`:72-80`);
- the cart proxies (`KeepProxies`, `:117`).

Client: each cart's alarm and announcer state.

## Wiring

**Hooks.** All are added under `"ws_payload"`.

| Hook | Line | What it does |
|---|---|---|
| `Think` | `:178` | publishes every 0.1 s |
| `CartRules` | `:188` | the speed scale |
| `CartPointOwner` | `:197` | asks capture's `Owner` |
| `CartMayBeMoved` | `:200` | admin or sandbox only |
| `CartEvent` | `:224` | by the event's kind (below) |
| `RoundTimeAdjusted` | `:227` | `cart_retract` → `AddTimerSeconds` on the HUD timer |
| `RoundActive` | `:234` | `watcher:RoundActivate` |
| `RoundOvertime` | `:238` | the watcher's `OnOvertime` |

`CartEvent` by kind:
- `link` → `capture:SetHudHidden`;
- `alert` → `Cart.Warning`, or `Cart.FinalWarning` when `capture:FinalPointInMap`;
- `retract` → `capture:ForceOwner` to the default owner (`Set ():DefaultOwner`), and a `WS.Notify` admin notice;
- `advance` → an admin notice.

**Rounds.** `AddTimerHold ("payload", HoldsTimer, false)` (`:242`), and `SetMode (PayloadMode)` from `ChooseMode`.

**Globals it publishes** (`:94-175`, all `SetGlobal2`):
- per cart: `ws_cart_<i>_{team, progress, speed, cappers, recede_time, can_recede, alarm, cps, owners, hills}`;
- once: `ws_cart_count`, `ws_cart_race`, `ws_cart_race_leader`.

**Loading.** `init.lua`'s `OnControllerAdded` loads it for the kinds `cart` and `cart_race` (`init.lua:244-266`).

It has no convars, net messages, commands or timers of its own.

## Inbound: who uses it

Code:
- `init.lua:244-266`: `OnControllerAdded` loads it.
- `includes/editors/sv.lua:124-134`: `CartSpeedScale`, `SetCartSpeedScale`, through the controller.
- `includes/builder/sv.lua:202`: sets the payload mode when building, through the controller and the module.
- `battle_brawlers/sv_responserules.lua:17`: requires `includes.payload.model` for its constants. This reaches into the model.
- `cl_objectives.lua`: `WS.Feature ("payload").Draw`, over `game_payload:CreatePanel`.

Entities:
- `entities/edit_gamerules.lua:18`: copies the clamp's two values. A comment names `includes.payload.model`; the file does not require it.
- `ws_proxy`: the proxies the controller keeps.
- Sandcastle's `team_train_watcher`, through the hooks above.
- `tf_logic_multiple_escort`, through `BindEscort`.

## Outbound: what it uses

- capture: `Owner`, `SetHudHidden`, `FinalPointInMap`, `ForceOwner`, `Set ():DefaultOwner`.
- rounds: `SetMode`, `AddTimerHold`, `HudTimer`, `AddTimerSeconds`.
- Wetsands' root: `includes.admin_notices`, `WS.Logger`, `WS.Notify`, `WS.BroadcastSoundscape`, `WS.Proxy`.
- Sandcastle: `GAMEMODE:GetControllers ("cart")`, and the watcher's methods (`RoundActivate`, `OnOvertime`, its cart state).
- Client: `WS.TFHud`, `WS.HUD`, and capture's view (loaded only, `cl.lua:16`).

## Client side

`cl.lua` draws TF2's escort HUD from `ws_cart_*`: the track, the cart, its pushers, the points' owners, the hills, the recede bar, and race's two tracks. It also registers the race announcer's sounds.

It is Sandcastle's `hud/cl_payload.lua` (291 lines) renamed. Python's `difflib` finds 268 identical lines. The rest differ only in:
- `ws_cart_` against `sc_cart_`;
- `WS.TFHud` against `TFHud`;
- the header;
- the race announcer's `sound.Add`.

`hud.lua` against Sandcastle's `includes/cart_hud.lua` (96 lines): 66 identical lines.

## Tests

- `features_payload_model_test` (603)
- `features_payload_race_test` (45)
- `payload_mode_test` (448, using `T.RealmSource` for sv and cl)
- `features_payload_hand_test` (377)
- `features_team_train_watcher_hud_test` (55)
- The mode also appears in `rounds_wetsands_games_test`, `features_aiwar_scenario_test` and `aiwar_controller_test`.

## Sandcastle counterpart

- `game_payload` (64 lines): `Rules` through `CartRules`, `GetRules`, `Standing` (each team's furthest cart), and `CreatePanel` with `CartView`.
- `team_train_watcher` (888 server, 424 shared): publishes `sc_cart_*` itself (`init.lua:721-740`), plays the `Cart.Warning` alarm, fires `CartEvent`.
- `sc_gamerules:CartRules` gives a speed scale of 1.
- `tf_logic_multiple_escort` exists.

| | |
|---|---|
| Only Wetsands does | the payload round Mode (HUD type, win lines); race lines and the leader; the announcer's warning and final warning; retract notices and the owner reset on retract; the round clock held while pushing; the admin speed scale; cart proxies for the AI war |
| Only Sandcastle does | `Standing`; the watcher publishing its own state |
| Duplicated outright | `cl.lua` and `hud.lua` (above); `ws_cart_*` published beside the watcher's `sc_cart_*`, the same values twice a tick |

## Proposed destination

Upstream into `game_payload`. Nothing is global.

1. **Sandcastle game class `game_payload`** (existing, about +90 lines). It takes:
   - the race lines and leader (`race.lua`);
   - the round's win lines and HUD type (`round.lua`);
   - the announcer's alert lines;
   - the owner reset on retract, through the point's `SetOwner` input once capture is entities;
   - the timer hold, as `round_manager`'s (slice 4).

   Reason: each is a payload rule `game_payload` should own. `model.lua`'s clamp joins `sc_gamerules:CartRules`, and `edit_gamerules` reads it from there.
2. **Delete:** `cl.lua`, `hud.lua`, `PublishCart`/`PublishCarts` (the duplicates), and `cl_objectives`' override of `game_payload:CreatePanel`. The race announcer's `sound.Add` moves to Sandcastle's `hud/cl_payload.lua`.
3. **Wetsands root glue** (about 50 lines): the editor's speed scale as a `CartRules` answer, and the admin notices. The cart proxies for the AI war stay here too, or the war's own field reads the watcher instead.
4. **The model's constants** that the AI war's response rules read move into the war's own response-rule module. Inferred: that file is their only reader in code.

## Blockers and risks

- **Top blocker: capture.** Half the cart events call capture (`ForceOwner`, `SetHudHidden`, `FinalPointInMap`), so payload moves with slice 6 or after it.
- The timer hold and `RoundTimeAdjusted` ride Wetsands' rounds controller (slices 3-4).
- The AI war reads values shaped like `ws_cart_*` through its proxies, so switching to `sc_cart_*` touches it.
- Otherwise the risk is low: the HUD already exists upstream.
