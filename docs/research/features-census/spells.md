# spells

**What it is:** TF2's Halloween spellbook (CTFSpellBook): a book per caster (a player, or any
entity granted one) that rolls a spell from a pickup and casts it on `+use_action_slot_item`;
twelve spell strategies acting through a caster port (`caster.lua`); the spell HUD
(CHudSpellMenu); and the spells' particles. Read on `indev` (jaycemod `102b75d`, sandcastle
`d4d85f7`); the feature's files are byte-identical to `main`'s (`git diff main HEAD` over
`features/spells/` is empty).

**Size:** 2,227 lines in 19 files.

| Realm | Files | Lines |
|---|---|---|
| sv | `sv.lua` | 491 |
| cl | `cl.lua` | 134 |
| sh | `sh.lua` (particles only) | 53 |
| pure modules | `model.lua` 292, `halloween.lua` 253, `caster.lua` 83 (the port's contract), 12 strategies (`athletic` 32, `bats` 80, `blastjump` 51, `fireball` 62, `lightning` 115, `meteor` 128, `mirv` 111, `overheal` 53, `skeleton_horde` 61, `spawn_boss` 86, `stealth` 28, `teleport` 90), `orb.lua` 24 (a projectile flight variant, not a spell) | 1,549 |
| resources.lua | none | 0 |

Beside it, the spell entities (about 560 lines): `weapons/tf_weapon_spellbook` (66),
`ws_spell_projectile` (64, the spell projectiles' base, on `ws_projectile`), nine
`tf_projectile_spell*` and `tf_projectile_lightningorb`, `tf_spell_meteorshowerspawner`,
`pickup_spell_base` (43), `tf_spell_pickup` (88).

## State it holds

- `Controller.library`: one `Spells.Library` over the Halloween set (`sv.lua:292`), a `SpellBook`
  per caster entity (selected spell, charges, roll deadline, cast and deny cooldowns:
  `model.lua:54-64`). Lifetime: the map; a book from grant or arm to revoke, disarm or
  `EntityRemoved`. A player's book starts over at each `PlayerLoadout` (`Respawned`, `sv.lua:362`).
- A `Shot` per spell projectile or spawner, held by the entity (`self.shot`), made through
  `Controller:Shot` (`sv.lua:393`). Lifetime: the entity's.
- Per caster: `ent.wsSpellTiny`, `ent.wsSpellHidden` (the shown state of HALLOWEEN_TINY and
  STEALTHED_USER_BUFF).
- On the weapon: NW2 `ws_spell_selected`, `ws_spell_charges`, `ws_spell_rolling_until`
  (`Publish`, `sv.lua:309`).
- Client view: roll animation, material cache (`cl.lua`); lifetime the client's map.

## Wiring

Server (`sv.lua`):
- `hook.Add ("PlayerLoadout", "ws_spells_loadout")` (`:466`), `("EntityRemoved", "ws_spells_forget")`
  (`:471`), `("EntityTakeDamage", "ws_spells_invulnerable")` (`:476`: cancels all damage to a
  character in INVULNERABLE_USER_BUFF, a gamemode-wide damage rule living in a feature).
- `concommand.Add ("+use_action_slot_item")`, `("-use_action_slot_item")` (`:480`, `:483`): TF2's
  action-slot key, claimed by spells alone.
- `timer.Create ("ws_spells_think", 0.1, 0)` (`:485`): `Sync` of every player's book against
  `holiday:UsingSpells ()`, roll ticks, conditions shown; `timer.Simple (0, Sync)` at load (`:489`).
- At load (`sv.lua:17-18`) it loads two features: `holiday` and `combat`.

Client (`cl.lua`): `surface.CreateFont` (`:42`); `WS.HUD:Add ("player.spells",
WS.HUD_ORDER.NOTICES)` (`:125`). Shared (`sh.lua:52-53`): `game.AddParticles` for 8 `.pcf` files,
`PrecacheParticleSystem` for 32 names.

No net/net2 messages, no game_events, no convars of its own (`tf_spells_enabled` is the
holiday's, `features/holiday/sv.lua:20`).

## Inbound: who uses it

Entities:
- `weapons/tf_weapon_spellbook.lua:42,47,62`: `WS.Feature ("spells"):Arm`, `:Disarm`, `:Cast`.
- `entities/ws_spell_projectile.lua:26`: `:Shot`, `:ThinkShot`, `:Impact` (every
  `tf_projectile_spell*` derives from it and names its strategy only in a comment).
- `entities/tf_spell_meteorshowerspawner/init.lua:13`: `:Shot`, `:ThinkShot`.
- `entities/pickup_spell_base.lua:22-23`: `WS.require ("features.spells.halloween")` (the tiers)
  and `:Pickup`.
- `entities/tf_projectile_lightningorb.lua:10`: `ENT.Variant = "features.spells.orb"`.

All of these reach the controller (a facade) or a pure module by name; none goes through a
service. Every reader is a spell entity.

Other features:
- `features/holiday/sv.lua:99,159`: `WS.Feature ("spells")`, load only (spells turned on, or on at
  map start). The holiday decides spells are on; the controller reads it back each tick
  (`holiday:UsingSpells ()`, `sv.lua:353,363`).

`Controller:Grant` and `:Revoke` (`sv.lua:325,331`) have no caller outside the feature (searched
the gamemodes, the addons' Lua, the tests); the header's "an NPC an AI layer grants one to" is
unrealised.

Tooling: `.workbench/experiments/ingame/ingame/checks/spells.lua` (the September harness) names no
feature.

## Outbound: what it uses

- Features: `holiday` (`UsingSpells`), `combat` (`TeamOf`, `Explode`: `sv.lua:89,172,245`), `npc`
  (`Spawn`, `sv.lua:268`, for MONOCULUS). Pure modules of the Halloween bosses (another record's):
  `features.haunting.zombie` (`skeleton_horde.lua:8`), `features.haunting.halloween_boss` and
  `features.haunting.eyeball_boss` (`spawn_boss.lua:10-11`).
- Entities made by class: `tf_pumpkin_bomb` (the hazards family's), `tf_projectile_spellspawnzombie`
  and its skeleton, `eyeball_boss`.
- games models: `gameplay.teams` (every strategy and `model.lua`), `gameplay.players` (`COND`,
  `halloween.lua:10,253`: TF2's condition numbers), `gameplay.projectile` (`orb.lua:5`);
  `caster.lua:26` names `games.gameplay.combat`'s Explosion config as the port's `Explode` argument.
- WS root: `WS.PlayerRules` (`COND`, `STUN`), `WS.InCondition` (5), `WS.AddCondition`,
  `WS.StunPlayer`, `WS.IsAliveInGame`, `WS.PlaySoundTo`, `WS.HUD`, `WS.require`.
- foundation: none directly. Sandcastle managers: none.

## Client side

`cl.lua` is TF2's spell HUD, drawn from the weapon's NW2 values; it requires
`features.spells.model` (EMPTY, UNKNOWN) and `features.spells.halloween` (COUNT, `Definition`,
icons), so those ship to clients. `sh.lua` registers the particles on both realms. The HUD is
needed whenever a `tf_weapon_spellbook` can exist: the holiday loads the feature, but `Arm`
(`sv.lua:339`) also serves a spellbook from the spawn menu (inferred from `Arm`'s comment).

## Tests

- `tests/features_spells_model_test.lua` (398): SpellBook pickup, roll, cast, cooldown; Library;
  `orb`. `T.require` of pure modules only.
- `tests/features_spells_halloween_test.lua` (139): the set's tables, rolls, each spell's `USE`.
- `tests/spells_cast_test.lua` (810): all twelve strategies over `tests/fake_caster.lua` (the
  in-memory caster port), each strategy `T.require`d by name (`:6-26`).
- `tests/features_pickup_spell_base_test.lua` (140): the pickup entity over a fake `spells`
  feature (`T.LoadEntity`, a stub `WS.Feature`).
- `tests/games_system_features_test.lua:153,176`: `spells` as the loader's example name.
- No test drives `sv.lua` or `cl.lua`.

## Sandcastle counterpart

None for the spells. Sandcastle's `pickup_base` (`entities/pickup_base/init.lua:5`) already names
Wetsands' `pickup_spell_base` as one of its powerups; `tf_halloween_minigame` and `point_stub`
stub the rest of Halloween. Sandcastle has no TF2 conditions system
(`entities/mapobj_cart_dispenser.lua:122` says so), which every self spell needs.

## Proposed destination

Upstream into Sandcastle with the Halloween family. **Nothing global.** By the global-table test:
the spellbook has a shared resource (the books) and many entities act on it, but every one of them
is a spell entity; it is one family's internal model, not widely used. A `spellbook` service
becomes arguable only if NPC casters (the unrealised `Grant`) arrive from other systems.

1. **Sandcastle library `spells`** (`includes/spells.lua`, `GAMEMODE:Include ("spells")`, an
   `AddCSLuaFile` line in `init.lua` since the HUD reads it). Purpose: TF2's spellbook and the
   Halloween spell set as pure rules over a caster port. Merges `model.lua`, `halloween.lua`,
   `caster.lua` and the twelve strategies, each strategy a table in the library
   (`Spells.FIREBALL = { USE, Cast, Impact, ... }`) instead of a module found by name
   (`SpellBook:Strategy` → `require (self.set.Strategy (index))`, `model.lua:67-68,283`, the names
   built from `STRATEGY_PREFIX`, `halloween.lua:59`). About 1,500 lines. Readers: the server glue
   (piece 3), the HUD (piece 4), `pickup_spell_base`, `ws_spell_projectile`,
   `tf_spell_meteorshowerspawner`, the three spell tests. Limits (counted): the pure files declare
   98 top-level locals, 40 distinct names, so a merge sits well under 200 before the repeated
   `Spells`/`SpellSet`/`Teams` lines collapse; constants are module fields today and stay table
   fields. It must read no `gameplay.*` (Sandcastle stands alone): `Teams.RED` becomes `TEAM_RED`,
   and `COND` comes from wherever conditions land (blocker). Contestable: the set is a plug-in
   already (`Library.New (SpellSet)`), so a split along that seam (`spells`, engine and port, about
   380; `halloween_spells`, set and strategies, about 1,150) is cohesive too; with one set in
   existence, one library is the smaller design.
2. **`orb.lua`: the entity's own code**, `tf_projectile_lightningorb` (its flight variant,
   `ENT.Variant`, not a spell; it follows `gameplay.projectile`'s home, another record's).
3. **Sandcastle root glue `sv_spells.lua`** (from `sv.lua`, about 490): the caster port over
   entities, the hand-out by `UsingSpells`, the hooks, the action-slot command, the think timer.
   Contestable: the hand-out and its tick could be the Halloween game class's (the holiday record's
   call) through `game_manager`'s Think and a loadout hook; that keeps spells inert off Halloween
   without glue, but strands the spawn-menu spellbook on other maps, which `Arm` supports today.
   The `EntityTakeDamage` invulnerability rule (`:476`) goes with the conditions system, not spells.
4. **Sandcastle root glue `hud/cl_spells.lua`** (from `cl.lua`, 134), beside `hud/cl_payload.lua`.
5. **`sh.lua`: the entity's own code**, `tf_weapon_spellbook`'s shared part (the particles every
   spell plays are precached where the book is defined).

## Blockers and risks

- **TF2 conditions** (`WS.AddCondition`, `WS.InCondition`, `WS.PlayerRules.COND`,
  `WS.StunPlayer`, and `gameplay.players.COND`/`condition_effects`): Sandcastle has none, and
  overheal, stealth, athletic, bats and the tiny/stealth display need them. They go upstream first
  or with spells. This is the top blocker.
- **combat** (`TeamOf`, `Explode`) and **npc** (`Spawn`) are Wetsands features; the Halloween
  bosses (`features.haunting.*`, read by `spawn_boss.lua` and `skeleton_horde.lua` at their top) and
  `tf_pumpkin_bomb` (hazards) must reach Sandcastle with or before spells. Coupling to note for
  the bosses' record: two spell strategies require boss modules by name.
- **`ws_projectile`** is the base of every spell projectile; it is Wetsands' and goes up too.
- **holiday** decides whether spells are on and loads the feature; the two move together.
- A rename-only move (`features/spells/*.lua` to `includes/spells/*.lua`, `require` paths kept)
  would keep 16 module files and the by-name strategy lookup the principle retires.
- `Grant`/`Revoke` are API with no caller: keep or drop on purpose.
