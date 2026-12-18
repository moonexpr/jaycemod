# attributes

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). Paths under `gamemode/` are
`addons/sandcastle/gamemodes/wetsands/gamemode/`, under `entities/` its `entities/entities/`;
Sandcastle's under `addons/sandcastle/gamemodes/sandcastle/`. No `main`-era draft existed.

**What it is:** TF2's custom player attributes (`CTFPlayer::AddCustomAttribute`,
`RemoveCustomAttribute`) as far as GMod can honour them. It owns each player's attributes, gives and
takes them as map triggers and the Wheel of Fate ask, and applies the five that have an effect: "dmg
taken from fire reduced" (scales fire damage taken), "major move speed bonus" (top speed, through
the NW2 float `ws_speed_scale`), "major increased jump height" (jump power), "cancel falling damage",
"head scale" (the head bone). All are cleared at spawn and death (`features/attributes/sv.lua:1-9`;
the model, `includes/gameplay/players/attributes.lua:1-12`). Loaded only by the two entities that
use it, "so other maps never run these hooks".

**Size:** 94 lines, 1 file, server only; with its model, `games.gameplay.players.attributes` (114
lines, pure), 208.

## State it holds

`byPlayer` (player → attrs, `name → { value, expireAt }`) and `jumpBase` (player → jump power before
a bonus), both weak-keyed (`sv.lua:16-20`). Per player, until spawn or death.

## Wiring

- Hooks (`sv.lua:74-92`): `EntityTakeDamage ws_attributes_damage_taken`, `GetFallDamage
  ws_attributes_fall_damage`, `PlayerSpawn ws_attributes_spawn_clear`, `PostPlayerDeath
  ws_attributes_death_clear`; timer `ws_attributes_sync` every 0.1 s (timed attributes run out).
- Writes the NW2 float `ws_speed_scale`, read on both realms by `sh_core.lua:384`'s `SetupMove
  ws_conditions` (Wetsands' TF2 movement: `WS.PlayerRules.MaxSpeed`).
- No events or commands.

## Inbound: who uses it

Searched across the gamemode, the linked addons, the workbench and the tests.
- `trigger_add_or_remove_tf_player_attributes/init.lua:47,67,69,78`: `GiveFor`, `Take` (and the
  model's `Supported`, `StartTouchAction`, `EndTouchRemoves`, `REMOVE`, `:56-78`). Its base,
  `trigger_occupancy`, is already Sandcastle's.
- `wheel_of_doom/init.lua:100-101,220`: `Give`, `Take` behind the wheel model's world port
  (`SetAttribute`, `RemoveAttribute`).
- The model's attribute names: `includes/gameplay/wheel.lua:44` (the Wheel of Fate's rules).
- `Of`, `Sync` and `Clear` have no caller outside the file.
- Entities: both callers are entity code. No service shape: two entity readers, one per family
  (TF2 map triggers, Halloween).

## Outbound: what it uses

The model (`games.gameplay.players.attributes`, which reads `npc.actor.DMG_BURN`, 8, GMod's own
`DMG_BURN`); GMod's `SetNW2Float`, `SetJumpPower`, `ManipulateBoneScale`, `DamageInfo:ScaleDamage`.

## Client side

None of its own. Clients read `ws_speed_scale` in Wetsands' `SetupMove` (`sh_core.lua:379-390`),
which predicts the speed on both realms.

## Tests

- `player_attributes_test.lua` (the model), `wheel_test.lua` (the wheel's use of its names).
- **No test of the controller** (the hooks, the sync, the jump power restore, the head scale).

## Sandcastle counterpart

None. Sandcastle's Player extensions (`includes/extensions/player/`: `shared.lua`, `init.lua`,
`cl_init.lua`, `resupply.lua`, 71 lines) have no attributes. `popfile.lua` parses MvM's
`CharacterAttributes` and `ItemAttributes` (`:229-273`) into the population's bots, and
`tf_populator` hands them to the gamemode by the `PopulationSpawned` hook (`tf_populator.lua:17,106`)
for it "to give"; nothing applies them yet (`characterAttributes` is read only by `popfile_test`).
Sandcastle runs no `SetupMove` speed scale and no fall-damage hook of its own.

## Proposed destination

1. **The controller and its model** (about 200 lines merged) → **Sandcastle Player extension**,
   `includes/extensions/player/attributes.lua` (a line in that folder's `init.lua`/`shared.lua`),
   mirroring `CTFPlayer`'s own methods: `ply:AddCustomAttribute (name, value[, duration])`,
   `ply:RemoveCustomAttribute (name)`, `ply:GetCustomAttribute (name)`, the names as constants on
   the extension's table, its hooks and sync timer installed by the extension. Reason: attributes are
   the player's (TF2 keeps them on `CTFPlayer`'s attribute manager); readers are TF2 map triggers
   (`trigger_occupancy`'s family, already Sandcastle's), the Wheel of Fate (Halloween, upstream to
   Sandcastle), and MvM's popfile bots (`PopulationSpawned`), all Sandcastle's.
   - The trigger's touch rules (`StartTouchAction`, `EndTouchRemoves`, 15 lines) → **entity code**
     of `trigger_add_or_remove_tf_player_attributes`, which also moves to Sandcastle (its base is
     there).
   - Contestable: **Sandcastle plain library** `player_attributes` (`GAMEMODE:Include`), the hooks
     installed on first take; cost: what every player has becomes something each caller loads, and
     MvM's bots, which may carry many, reach it by name. The extension's hooks cost nothing when no
     one has an attribute (one table read).
   - Contestable: keep the feature's lazy hooks ("other maps never run these hooks"); the extension
     can install them on its first `Add` to keep that.
2. **The feature** (`features/attributes/`) → **delete** once 1 holds.

## Blockers and risks

- **Speed has no Sandcastle reader.** `ws_speed_scale` works only through Wetsands' `SetupMove`
  (`sh_core.lua:384`). In Sandcastle the move speed bonus needs its own `SetupMove` (or the player
  class's speed), or it does nothing; move it with the TF2 movement standard (`gameplay.movement`),
  not before.
- **Damage scaling order.** `EntityTakeDamage` scales fire damage; Sandcastle's `init.lua:283` scales
  for crits and `team_manager` spares friendly fire: the order of those hooks under Sandcastle is
  unchecked.
- `npc.actor.DMG_BURN` → GMod's `DMG_BURN` (same value, 8).
- **No controller test** to carry: one must be written before it moves.
- The Wheel of Fate's move is the haunting/holiday records' (Halloween family); this follows it or
  goes first (a Sandcastle extension is readable from Wetsands).
