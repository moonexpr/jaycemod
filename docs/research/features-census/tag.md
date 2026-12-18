# tag

**What it is:** TF2's IT (`CTFGameRules::SetIT`/`IsIT`): the one player the Horseless Headless
Horsemann chases, passed by a melee hit on an enemy or to whoever kills IT, with the Halloween
warnings and the chat line that names a tag (`model.lua:1-14`). Read on `indev` (jaycemod
`102b75d`, sandcastle `d4d85f7`); the feature is unchanged from `main`.

**Size:** 190 lines in 2 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 61 |
| cl | none | 0 |
| sh | none | 0 |
| pure modules | `model.lua` | 129 |
| resources.lua | none | 0 |

## State it holds

- `Controller.model`: one `TagModel` (`sv.lua:36-39`), its only field `it` (the player who is IT,
  or nil). Lifetime: the map, from the first `WS.Feature ("tag")` (the Horsemann's first `Tag ()`);
  IT lasts until the Horsemann clears it (`features/haunting/headless_hatman.lua:219,226`) or it
  passes.
- The model's `world` port is a static table over the holiday and the player (`sv.lua:11-15`).

## Wiring

- `hook.Add ("EntityTakeDamage", "ws_tag_melee_hit")` (`sv.lua:48`): player-on-player melee
  (DMG_CLUB|DMG_SLASH).
- `hook.Add ("PlayerDeath", "ws_tag_player_death")` (`sv.lua:55`).
- At load: `WS.Feature ("holiday")` (`sv.lua:8`).
- Output: `WS.PlaySoundTo`, `EmitSound`, `PrintMessage` (HUD_PRINTCENTER, HUD_PRINTTALK, the global
  chat line); sounds `Player.YouAreIT`, `Halloween.PlayerScream`, `Player.TaggedOtherIT`.
- No net/net2, game_events, convars, concommands or timers. Both hooks stay for the rest of the map
  once loaded and do nothing while nobody is IT.

## Inbound: who uses it

Entities:
- `entities/entities/base_nextsoldier_combat.lua:101`: `function ENT:Tag () return WS.Feature
  ("tag") end`, the combatant port's door to it, on the base every combat soldier and every
  Halloween boss shares (`halloween_base_boss.lua:13` derives from it). Only the Horsemann calls it.

Other features:
- `features/haunting/headless_hatman.lua` (the Horsemann's behaviour, the bosses' record's), through
  `me:Tag ()`: `Set (nil)` (`:219`, `:226`), `Get` and `Set (newVictim)` (`:247-295`), `Warn (it)`
  (`:372`), `Get` (`:399`). The one reader. It reaches the controller, a facade over the model.

Gamemode files: none. Tooling: none.

## Outbound: what it uses

- The `holiday` controller (`HolidayActive`, `Mode ()`, the mode's `ANNOUNCES_IT`); the model reads
  `features.holiday.model`'s `HALLOWEEN` (pure).
- WS root: `WS.Feature`, `WS.require`, `WS.PlaySoundTo`.
- No games namespaces, foundation, addons or Sandcastle managers.

## Client side

None. What it shows goes out by `PrintMessage` and sounds. `tests/client_shipping_test.lua:80`
lists `features/tag/model.lua` among the files clients are sent (pure modules ship), though no
client code reads it.

## Tests

- `tests/tag_test.lua` (152): the model over a fake world (`T.require ("features.tag.model")` and
  `features.holiday.model`): Set, Warn, OnMeleeHit, OnDeath, announcing.
- `tests/headless_hatman_test.lua:7,18-43`: the Horsemann's behaviour with a tag controller built
  over the real model, behind a fake combatant.
- `tests/games_gameplay_combat_test.lua:254`: quotes `ENT:Tag ()` as a parsing fixture only.
- No test drives `sv.lua`.

## Sandcastle counterpart

None. Sandcastle has no IT and no Horsemann.

## Proposed destination

Upstream with the Halloween bosses. **Not global**: one reader, no shared resource beyond one
value, and the hooks matter only while a Horsemann lives.

1. **Entity code: the Horsemann** (`headless_hatman`, the model's rules and the two hooks merged
   into the boss, about 150 lines once the controller's facade goes). IT means nothing without a
   Horsemann (`sv.lua:4-5`); the hooks then stand only while one lives, where today they stand for
   the rest of the map. IT stays one value per map (a class-level table on the entity, as TF2 keeps
   it on the gamerules) so two Horsemen share it. The `ENT:Tag ()` port line on
   `base_nextsoldier_combat` goes: the behaviour asks its own boss.
2. Contestable alternative: **the Halloween game class** (if the holiday becomes one), since TF2
   holds IT on `CTFGameRules` and the warnings read the holiday's mode. That fits TF2's shape but
   makes a game own state one boss reads; choose it only if the holiday becomes a game class anyway.
3. **`model.lua`**: merged into piece 1 (no library: one reader). The message constants
   (`model.lua:20-33`) go with it.

## Blockers and risks

- Its one reader is the Horsemann's behaviour in `features/haunting/` (the bosses' record): tag
  moves with it, not before. Top blocker.
- It reads the holiday controller (`HolidayActive`, `Mode ().ANNOUNCES_IT`): the holiday's new home
  decides how the Horsemann reaches it.
- `tests/headless_hatman_test.lua` builds a tag controller over the real model (`:18-43`): it is
  rewritten with the merge.
- Small enough that a rename (`features/tag/` to a library) is tempting; it would make a library
  with one reader.
