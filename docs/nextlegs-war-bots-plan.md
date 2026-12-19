# NextLegs on the AI war's bot players: plan

The war's bot players already carry a NextLegs tree (`sv_bots.lua`'s `ReadyBot`
gives it each life), told `me = ply`, the player entity, which answers none of the
legs' port. So the tree runs `LegsWait` and nothing else. This plan makes the legs
live on the war's bots, taking from L4D2's `survivorlegs` (`reference/terror/
survivorbot/survivorlegs/`) what ours lacked: failure recovery, desynchronised
timers, and the retreat search.

## What changes

1. **`nextbot2.locomotion.retreat_search`** (pure, on `nav_route`'s mesh port): L4D2's
   `RetreatPathBuilder` as `PlanRetreat(mesh, from, threat, range, limits)` -> the point of the
   reachable area farthest from the threat within `range` of `from`, or nil. Dijkstra
   over the mesh refusing the threat's area, areas beyond the threat (the far side of
   it from the walker), rises over `limits.climb` and falls over `limits.drop`; a step
   priced by its length, `CLIMB_WEIGHT` a unit of height, and a danger
   `DANGER_WEIGHT * (1 - r / DANGER_RANGE)` by the step's nearest point to the threat.
2. **The legs' family answers failure** (`nextsoldier.behavior.gib_behaviors`):
   `OnStuck` and `OnMoveToFailure` are `Legs`' responders (as hold and release are).
   The base asks its port for a fresh route (`LegsRepath`) when stuck and on resume,
   as L4D2 invalidates its path; a moving action gives up what it cannot reach:
   `LegsRegroup` done, `LegsEnter` to its place, `LegsRetreat` another spot then done,
   `LegsEvacuate` another way out, `LegsStationary` its place, `LegsPatrol`/`LegsWander`
   another draw, `LegsStayClose` another spot. Every legs action releases the body on its
   end (`LegsRelease`), so the main tree's orders move it again.
3. **Timers drawn, not fixed**: a rest, patience or pause is drawn about its constant
   (`DrawnTimer`, `TIMER_SPREAD`), from the port's `LegsDraw`, so a squad never moves in
   lockstep (L4D2's `RandomFloat` everywhere).
4. **`LegsRetreat(threat)`**, L4D2's `SurvivorLegsRetreat`: suspended for by the order's
   action or ease when the port reports a threat near (`LegsThreat()` ->
   `{ at, range }`), it heads for the spot the port's search gives (`LegsWayFrom(at,
   range)`, the retreat search) or straight away; done past `RETREAT_CLEAR` times the
   range, the threat gone, or unseen `RETREAT_UNSEEN`; the spot drawn again when the
   threat moves `RETREAT_MOVED`. `LegsEvacuate` with no way out known takes the search
   before its straight line.
5. **The war's bot soldier implements the port** (`battle_brawlers/sv_bot_legs.lua`, a
   part of `BotSoldier`): `LegsAt`, `LegsHeadFor` (a goal of the legs' own, over the
   orders' `MoveTo` and under a bench's pin), `LegsRelease`, `LegsRepath`, `LegsAdmit`
   (the mesh's word), `LegsSeats` (the area's hiding spots), `LegsDraw`, `LegsThreat`
   (an enemy pipe near), `LegsWayFrom` (the retreat search over GMod's mesh),
   `LegsContact`, `LegsEnemyAt`, `LegsHurt`, `LegsSay`, `LegsNameOf`; `LegsOrder`,
   `LegsPlace`, `LegsSense` answer the order the war gives (none yet: the squad work
   that gives them is `docs/squad-missions-plan.md`'s). `Steer` fires `OnStuck` and
   `OnMoveToFailure` to the trees when the legs' walk stalls or finds no route.
   `ReadyBot` tells the legs `me = soldier`.
6. **`nextbot2.world.navmesh`**: GMod's navmesh as `nav_route`'s port, one home for
   what `nextbot_walker` and the bot soldier both build.

## Out of scope

Orders for the war's squads (who musters, assaults, falls back) stay with the
squad plan; L4D2's human-following (`MoveOn`, flow distance, checkpoints),
battlestations and the rescue vehicle have no counterpart in the war.
