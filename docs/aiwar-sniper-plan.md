# AI war snipers: a vantage point and targets far off

A bot player playing `player_combatant_sniper` finds a spot with a long line of
sight over where the fight will be, walks there, scopes in, and shoots enemies
far off. Close enemies drive it back. The reference is TF2's own sniper bot
(`game/server/tf/bot/` in `~/Repositories/tf2-nextbot-vscript/deps/hl2sdk-tf2`;
the Source SDK checkout at `~/Repositories/source-sdk-2013` has no TFBot):

| TF2 | What it does |
| --- | --- |
| `behavior/sniper/tf_bot_sniper_lurk.cpp` | Walk home by the safest route; at home, scope in and wait; bored after `tf_bot_sniper_patience_duration` (10 s, ±10 %) without a target: pick a new home. Prefers `func_tfbot_hint` sniper hints (one owner each; "hot" hints that see an enemy first; after a kill nearby a hint within 500). Opportunistic: stops on the way to snipe what it sees. Melee within `tf_bot_sniper_melee_range` (200). |
| `behavior/sniper/tf_bot_sniper_attack.cpp` | Scoped on a seen threat; retreat to cover within `tf_bot_sniper_flee_range` (400) or when hurt in the last second; lingers 5 s after losing it. Aims head, else chest, else feet (`SelectTargetPoint`, three traces). Immediate threats first: an enemy sniper aiming at it (dot > 0.8), a sentry facing it, a medic. |
| `tf_bot.cpp` `SetupSniperSpotAccumulation`, `AccumulateSniperSpots` | Over the goal (the payload cart, the bot's control point): *theater* areas, those the enemy reaches no later than the goal (incursion distance); *vantage* areas, those it reaches no later than the goal + 750 when defending, − 750 when attacking. Each frame, 10 random vantage × theater samples; a pair at least 1000 apart with a clear line of fire at eye height (60) is a spot, its *advantage* the enemy's incursion distance to the vantage minus to the theater. Keeps the best 10. Recomputed when the cart moves 500. |
| `tf_bot_scenario_monitor.cpp` | A sniper runs `BeachBotSniperLurk` in place of the scenario's job, but in CTF, where snipers go after the flag. |
| `tf_bot.cpp` `GetThreatDanger`, `tf_bot_vision.cpp` | An enemy beyond 1000 is no danger to a sniper; bots see 6000. A sniper rifle's attack range is unbounded. Closer than 750 it takes its SMG. |

A defect in TF2's to avoid copying: the spot epsilon check (`tf_bot_sniper_spot_epsilon`)
is a `continue` inside the inner loop, so it never rejects a spot. Ours does.

## 1. What exists

- `player_combatant_sniper`: AWP, G3SG1, Scout, TMP, crossbow, knife. CS:S's
  `base_cstrike` scopes on `SecondaryAttack` (`GetZoom` 0 → 1 → 2 → 0); unscoped,
  the AWP is inaccurate, so scoping is not optional.
- Bot players in the war: `sv_bots.lua` (looks, keys), `sv_bot_soldier.lua` (the
  soldier port; `SIGHT_RANGE` 4000, `FIELD_OF_VIEW` 90), `arms.lua` (weapon by
  distance), `marksmanship.lua` (reaction, tracking, pan by difficulty).
- The tree: `TacticalMonitor > SquadMonitor > Leader|Member|Solo > ScenarioMonitor > side`,
  the side from the host's `Sides` (`behaviors.lua`'s `SideFor`).
- Incursion distances: `wartactics.incursion.Fields`, per team, in the
  controller's `Classes ()` (`sv_classes.lua`), on the native `graph.paths`.
- `bot_hint_sniper_spot` and `func_tfbot_hint` exist as inert entities.
- `world.lease` (one holder per key) for hint ownership; `list.calendar` for the
  search's budget.
- Not there: any class-specific behaviour for bot players (a bot's class arms it
  and nothing more; `Enlist` gives a bot no fixed role).

## 2. Design

### Who snipes

A bot player whose class is `player_combatant_sniper` is enlisted with a fixed
role, `AiWar.SNIPER`, outside the stance's shares and in no fire team, as a
medic's is fixed. NPC soldiers have no class and do not snipe.

### The tree

`ScenarioMonitor` asks the host's `Sides`; for a `SNIPER` member `SideFor`
answers `BeachBotSniperLurk`, except under the CTF doctrine, where a sniper takes a job
like anyone (TF2's choice).

```text
TacticalMonitor > SquadMonitor > Solo > ScenarioMonitor > BeachBotSniperLurk
                                                           └ SuspendFor BeachBotSniperAttack (a seen threat)
                                                              └ SuspendFor BBotRetreatToCover (within 400, or hurt < 1 s)
```

### Spots: `wartactics.sniper_spots` (pure, new)

A model with no GMod in it, its I/O through a port:

- `Setup(areas, goal, defending, incursion, tolerance)` → `{ vantage, theater }`;
  `incursion(area, team)` the distance; areas both teams reach only.
- `New(setup, limits)` → a spot set; `Sample(count, random, clear)` draws pairs,
  keeps those at least `MIN_RANGE` apart whose line is clear (`clear(from, to)`,
  the port: a trace at `EYE` height), apart by `EPSILON` from one already kept,
  the best `MAX_COUNT` by advantage; `Spots()` (a generator), `Pick(random)`.
- Constants from TF2: `MIN_RANGE` 1000, `MAX_COUNT` 10, `SEARCH_COUNT` 10,
  `POINT_TOLERANCE` 750, `EPSILON` 100, `GOAL_MOVE` 500.

One set per team and goal, not per bot as TF2 keeps it: two snipers on a side
share the search. The controller runs `Sample` as a calendar job
(`ns_sniper` system) while any sniper lurks, and rebuilds the set when the
goal moves `GOAL_MOVE` or the goal changes.

The goal comes from the doctrine: a new optional method
`SniperGoal(field, member)` → `pos, defending` (payload: the cart; control points:
the member's point). With none, TF2's fallback: a live point's area, else the
enemy spawn's threshold, sniping on the way.

### Hints

`func_tfbot_hint` with `hint 0` (sniper spot) and `bot_hint_sniper_spot` read
their team and `StartDisabled`, and answer `IsFor(team)`. Owned through a
`world.lease`. `FindHint` as TF2's: after a kill near the prior hint, another
within 500; otherwise a hot hint (an enemy has a line to it), else a free one,
else double up.

### BeachBotSniperLurk and BeachBotSniperAttack (`entities/soldier/sniper.lua`; first `battle_brawlers/nextsoldier/sniper.lua`)

Actions registered through `nextbot2.behavior.action`, on the soldier port:

- `BeachBotSniperLurk`: `OnStart` sets the bored timer; `Update` as TF2's (home within
  25, scope, bored → new home and a negative call-out, `Travel` to home by the
  safest route otherwise); `OnSuspend`/`OnEnd` unscope and release the hint;
  `OnResume` picks a new home. Answers `ShouldAttack` yes, `ShouldRetreat`
  undefined, `ThreatToKeep` the immediate threat if there is one.
- `BeachBotSniperAttack`: the linger timer (5 s, ±25 %), flee and hurt retreats, scoped.

Scoping is a port method, `Scope(level)`: the bot presses `IN_ATTACK2` until the
weapon's `GetZoom()` reads the level (one press a look, never held).

### Seeing and shooting far

- A sniper's vision range is 6000 (TF2's), the others' stay 4000.
- `Arms`: the AWP and G3SG1 have no reach limit while scoped; under 750 the
  sniper takes the TMP (TF2's `closeSniperRange`).
- The aim point: head, chest, feet, the first with a clear trace
  (`SelectTargetPoint`), given to `player_body` as its target point.
- It fires only once its pan has settled on the target (the shot waits for the
  aim, not a timer), so difficulty still sets how fast it is.
- `Danger`: an enemy beyond 1000 is no danger to a sniper (it does not retreat
  from a distant one).

### Debugging

`ns_sniper_spots_print` (each team's spots, advantage and range) and
`ns_sniper_spots_debug 1` (the vantage crosses and lines to the theater, as
TF2's `NDebugOverlay`), by the console naming rule.

## 3. Steps

Each step test first, then live on the dev server (`dev.reload`), then a commit.

1. `wartactics.sniper_spots` and `tests/wartactics_sniper_spots_test.lua`: setup's
   area sets by incursion and side, sampling's range, epsilon, keep-best, the
   clear-line port. Rank in `tests/foundation_layers_test.lua`, suite group.
2. `AiWar.SNIPER`: a sniper-class bot enlists with it; it takes no stance share
   and no fire team (`tests/features_aiwar_*`).
3. The doctrines' `SniperGoal` (payload, control points, koth) and the
   controller's search on the calendar; `ns_sniper_spots_print`.
4. `BeachBotSniperLurk` and `BeachBotSniperAttack`, statechart tests over `tests/fake_soldier.lua`
   (home, bored, scope, flee, resume, hint release); `SideFor`'s branch.
5. The port's `Scope`, the aim point, the vision range, `Arms`' close switch,
   `Danger`'s personal space.
6. Hints: `func_tfbot_hint`/`bot_hint_sniper_spot` read, leased.

## Status (2026-12-06)

Built and passing the LuaJIT suites (`wartactics_sniper_spots_test`, `features_aiwar_sniper_test`,
`aiwar_sniper_test`). Played on ctf_2fort (2026-12-07, 20 bots): spots found for both sides, the
snipers scoped on the AWP and killing across the map at 1580 to 1980 units, falling back from
close enemies. CTF snipes while `mp_allow_sniper_ai_on_ctf` (default 1), over the team's own
flag's home; 0 sends CTF snipers after the flag, as TF2 does.

- Spots: `wartactics.sniper_spots`; the controller's search in `battle_brawlers/sv_snipers.lua`
  (calendar system `snipers`), on the walks the room classes now keep (`Classes ().walks`).
- `AiWar.SNIPER`, in no fire team (`AiWar.LONE`); a `player_combatant_sniper` bot takes it at
  enlistment unless the doctrine says `SNIPES = false` (CTF).
- `BeachBotSniperLurk`, `BeachBotSniperAttack`, `SniperRetreat` (`entities/soldier/sniper.lua`); the goal
  and home picking in `battle_brawlers/sniper.lua`.
- The port's `Scope(level)`: a bot player steps its CS:S gun's zoom as the key does; an NPC has none.
- Vision 6000 for a sniper bot; an explicit `ShouldAttack` yes lets a bot fire on an enemy its
  danger tiers call no danger yet (so far: snipers, and `BBotSeekAndDestroy`'s hunters).
- `bot_hint_sniper_spot` hints come first.

Missions (2026-12-07, the operator: snipers too taken with the flag): a sniper's movement is its
legs' (NextLegs), a squad order of one, `Snipe` (`nextsoldier.squad.behaviors.snipe`, `LegsSnipe`),
its mission drawn with odds (`battle_brawlers.sniper`'s `Odds`): **dominate** an open zone of the
front (an area where the incursion walks meet, drawn with odds by its openness:
`wartactics.sniper_spots`' `Dominate`, `Zone`), **roam** it (on at a walk from spot to spot), or
lurk over the **objective**. It walks, never rushes, and runs only from an enemy within 400. Its main
tree only scopes, aims and fights, keeping to a trespasser in its zone (`ThreatToKeep`). The war's
main-tree actions that move the body (retreat, health, the round's end) hold the legs, which let the
body go while held. Played on ctf_2fort: zones on the bridge level, spots on the battlements, kills
at 1650 to 1930 units.

Not done:

- `func_tfbot_hint`'s sniper hints: the entity reads no `hint` keyvalue yet.
- The aim's feet fallback (TF2 tries head, chest, feet): ours aims at the head where it is clear,
  else the centre.
- `ns_sniper_spots_debug`, the spots drawn in game.

Done since: the head shot (the drive's `aimLift`, set each look from a trace to the head: 32 units
over the centre on 2fort), immediate threats first (`Immediate`: an enemy sniper aiming its way, a
medic), the zones and objective searches drawn again each round (the war's cleanup).

## 4. In-game checklist

On `pl_badwater` and `cp_dustbowl`, with `tf_bot_quota` and a sniper forced:

- `ns_sniper_spots_debug 1` draws spots overlooking the cart/point, none of them
  inside the enemy's half when attacking.
- The sniper walks to one, scopes in (zoom visible), and stays put.
- It kills an enemy across the map; it retreats from one within 400; it knifes
  one within 200.
- With no target for about 10 s it moves to another spot.
- Its tick cost (`ws_profile`) stays within the calendar's budget with two
  snipers a side.
