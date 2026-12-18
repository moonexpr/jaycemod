# combat

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). Paths under `gamemode/` are
`addons/sandcastle/gamemodes/wetsands/gamemode/`, under `entities/` its `entities/entities/`;
Sandcastle's under `addons/sandcastle/gamemodes/sandcastle/`. No `main`-era draft existed.

**What it is:** a stateless server helper with three verbs (`features/combat/sv.lua`, 102 lines):
- `TeamOf (ent)`: a player's `Team ()`, else the entity's own `GetTeamNumber ()`, else
  `WS.TeamNumber (ent)`, which is `ent:Team ()` (`sv_world.lua:255-257`) (`sv.lua:25-29`).
- `InRespawnRoom (ent)`: whether the entity's centre is inside an active `func_respawnroom`
  (`sv.lua:34-40`), standing in for TF2's spawn-room nav attributes.
- `Explode (config)`: TF2's `CTFGameRules::RadiusDamage`: every entity in the sphere whose nearest
  point is in reach, traced with `MASK_RADIUS_DAMAGE`, dealt what `gameplay.combat`'s
  `Explosion:DamageTo` answers as `DMG_BLAST` (+ `DMG_ACID` for a crit), crits dropped under
  `tf_weapon_criticals 0` (`WS.CritsEnabled`), every blast made friendly-fire under
  `mp_friendlyfire 1` (`WS.FriendlyFire`) (`sv.lua:72-100`).
The rules are the model's: `gameplay.combat`'s root, `includes/gameplay/combat.lua` (66 lines,
`Explosion`, `CRIT_MULTIPLIER`, `HALF_FALLOFF`), which the census folds into its owner here.

**Size:** 102 lines, 1 file, server only. With the `Explosion` model it serves: 168.

## State it holds

None.

## Wiring

Loaded on first `WS.Feature ("combat")`. No hooks, events, timers or commands.

## Inbound: who uses it

Searched across the gamemode, the linked addons, the workbench and the tests. Eleven files in four
families:
- **AI soldiers:** `base_nextsoldier_combat.lua:43,55,85,99` (`TeamOf`, `InRespawnRoom`, `Explode`,
  as the combatant port's methods). `InRespawnRoom` has no other reader.
- **Weapons' projectiles:** `ent_projectile_rocket.lua:70`, `ent_projectile_pipe.lua:51` (`Explode`;
  both on `ws_projectile`; named by `obj_sentrygun`, `player_beachbot/sv_legs.lua`,
  `haunting/{eyeball_boss,merasmus}.lua`, `gameplay/combat/weapon_mimic.lua`, `kill_icons.lua`).
- **Halloween hazards:** `halloween_zapper/init.lua:47,72`, `func_croc/init.lua:51,65` (`TeamOf` of a
  player), `base_hazard_bomb/init.lua:43,70,87,136` (`TeamOf` of the attacker, `Explode`).
- **Spells:** `features/spells/sv.lua:18,89,172,180,245` (`TeamOf`, `Explode`),
  `ws_spell_projectile.lua:27,45,49` (`TeamOf`), `pickup_spell_base.lua:32` (`TeamOf` into
  `AllowsTeam`).
- Readers of the `Explosion` model apart from this feature: `features/haunting/merasmus.lua:543`.
- Entities: all of the above are entity code but `spells/sv.lua`.

`TeamOf`'s middle branch matters only for entities with `GetTeamNumber`:
`base_nextsoldier_combat.lua:53` (which also overrides `ENT:Team`, `:54`, so it agrees),
`ws_spell_projectile.lua:36` (its config's team), `base_hazard_bomb/init.lua:56` (its model's),
`tf_projectile_spellspawnzombie.lua:60`, `tf_point_weapon_mimic/init.lua:89`,
`tf_spell_meteorshowerspawner/init.lua:17`. Those keep their team apart from `Entity:Team`.

## Outbound: what it uses

`gameplay.combat` (`Explosion`; it reads `gameplay.teams.UNASSIGNED`), `WS.CritsEnabled`,
`WS.FriendlyFire` (`sh_toggles.lua:47-53`), `WS.TeamNumber`; GMod's `ents.FindInSphere`,
`util.TraceLine`, `DamageInfo`, `ents.FindByClass ("func_respawnroom")` and that entity's `active`
field and `PointIsWithin`.

## Client side

None.

## Tests

- No test loads `features/combat/sv.lua`. `tests/games_gameplay_combat_test.lua` holds the
  `Explosion` model (15 cases name it) and lints that no entity file loads `WS.Feature` at top
  level (`:244-255`); `tests/fake_combatant.lua` fakes the combatant port.
- `games_system_features_test.lua` uses the name `combat` only as a loader fixture.

## Sandcastle counterpart

- **Teams:** Sandcastle's `Entity:Team`/`SetTeam` (`includes/extensions/entity/team.lua`, NW2
  `TeamNum`) and `trait_teamplay.TeamOf (ent)` (`includes/trait_teamplay.lua:17`): its own team,
  else its owner's. That is `TeamOf` with an owner fallback in place of `GetTeamNumber`.
- **Friendly fire:** `mp_friendlyfire` is Sandcastle's (`logic_sc_teamrules.lua:39`), applied to
  every hit by `team_manager.FriendlySpared` (`team_manager.lua:160-164`).
- **Respawn rooms:** `func_respawnroom` is Sandcastle's entity (`active`, `SetActive`); no "is this
  point in an active room" helper (TF2's `PointInRespawnRoom`).
- **Radius damage:** none. Only GMod's `util.BlastDamage` (`gmod_dynamite.lua:97`); no TF2 falloff,
  crits or line-of-blast trace.

## Proposed destination

1. **`TeamOf`** → **delete**. Callers use `ent:Team ()` (players, and anything without its own team)
   or `trait_teamplay.TeamOf` (what may be owned: a projectile, a bomb). Before that, the five
   entities that answer `GetTeamNumber` from a field of their own keep it on `Entity:Team` too
   (`SetTeam` at `Initialize`, as `trait_teamplay`'s `InitTeam` does), the Sandcastle way. Reason:
   `WS.TeamNumber` already is `Entity:Team`; the only difference left is those five.
2. **`InRespawnRoom`** → **entity code** of `base_nextsoldier_combat` (its one reader, Wetsands').
   Contestable: a function on Sandcastle's `func_respawnroom` file (TF2's `PointInRespawnRoom` lives
   beside `CFuncRespawnRoom`), e.g. `func_respawnroom`'s `ENT.Contains (point)` read through
   `scripted_ents.Get`; cost: a second reader is needed to justify it, and none exists.
3. **`Explode` and the `Explosion` model** (about 150 lines merged) → **Sandcastle utility global**,
   extending GMod's `util` beside `util.BlastDamage`: `util.TFRadiusDamage (config)` (name
   contestable), in `includes/extensions/util/radius_damage.lua` beside Sandcastle's `entity` and
   `player` extensions. What it serves: TF2's radius damage with falloff, crits, self-damage and the
   blast's trace. Verbs: the one call, plus `CRIT_MULTIPLIER`, `HALF_FALLOFF`. Callers in both
   gamemodes: Halloween hazards and spells (upstream to Sandcastle with the Halloween family), the
   projectiles, Merasmus, the AI soldiers (Wetsands). Reason: widely used, stateless, an engine
   helper TF2 itself has as one function.
   - Contestable: a **Sandcastle plain library** (`GAMEMODE:Include ("radius_damage")`); cost: every
     entity reaches it by `GAMEMODE:Include` at use, and the Wetsands callers too.
   - `tf_weapon_criticals` (`WS.CritsEnabled`) must become Sandcastle's convar, or a crit flag the
     caller decides; the friendly-fire copy (`sv.lua:75-80`) may become redundant, since Sandcastle's
     `team_manager` already spares teammates on every hit (inferred; whether a blast reaches
     `FriendlySpared` was not traced).
4. **The feature** → **delete** once 1-3 hold. The rest of `gameplay.combat` (9 parts, 823 lines:
   bullet steps, weapon balance, crit effects, hit sound...) is read by root glue (`sh_bullets.lua`,
   `sh_weapon_balance.lua`, `sv_loadout.lua`, `sh_crit_effects.lua`, `cl_hits.lua`) and two
   entities, not by this feature; it is outside this record.

## Blockers and risks

- **Halloween first, or both at once.** Most callers (hazards, spells) are the Halloween family's,
  moving to Sandcastle; until they move, a Sandcastle `util` extension is read from Wetsands, which
  works (Wetsands derives from Sandcastle).
- **Team semantics change** at the five `GetTeamNumber` entities and wherever `trait_teamplay.TeamOf`'s
  owner fallback replaces "no team": a projectile with an owner and no team of its own becomes its
  owner's team. Check `base_hazard_bomb`'s `TeamOf (attacker)`, which credits by attacker.
- **No test covers the controller** (the sphere query, the trace, the friendly-fire and crit rules):
  a test is to be written before it moves.
- `Explosion` reads `gameplay.teams.UNASSIGNED`; Sandcastle's name is `TF_TEAM_UNASSIGNED`.
