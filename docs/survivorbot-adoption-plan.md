# What NextSoldier takes from L4D2's survivor bot

**Carried out (noted 2026-12-24):** all eight rows of its table are done and the modules they name
exist. Kept as the record of what was taken from the survivor bot and why.

The survivor bot (`reference/terror/survivorbot`, Booth 2005-2008) is the
NextBot that runs two trees, which NextSoldier already copies (NextLegs,
`docs/nextsoldier-engine-behaviors.md`). This plan takes the rest of what it
does well, in order of value, each piece a module with its test first. The
assessment behind it is the conversation of 2026-12-06; the survivor bot's
own files are named by each item.

Already adopted, left alone: the two trees, the legs' modes (stationary,
patrol, wander, evacuate, stay close, regroup), the fall back on heavy
casualties, behaviour throttling (`engine.SetManualUpdate`), route scatter
(`wetsands.path.scatter`), reaction time and memory in the vision
(`nb_vision/known.rs`).

## Order and ownership

| # | Piece | Lands in | Realm | Status |
| --- | --- | --- | --- | --- |
| 1 | Exposure set and look-around | `nextbot2.body.area_exposure` (new) | Lua | done |
| 2 | Pace from exposure and the group | `nextsoldier.behavior.pace` (new), read by `gib_behaviors` | Lua | done |
| 3 | Danger tiers for self and teammates, the availability gate | `nextsoldier.behavior.danger` (new) | Lua | done (the war's bot port, `entities/soldier/bot_threats.lua`, gates its fire by it) |
| 4 | Orphan ownership and coverage count | `nextsoldier.behavior.group_identity`, read by `gib_behaviors` from `LegsTeammates()` | Lua | done (orphan ownership awaits a host with squads) |
| 5 | Near-threat target by head turn | `nb_vision/closest.rs` (the contact pick) | Rust | done |
| 6 | Heard threats in the known set | `nb_vision/known.rs`, `nextbot_vision.rs` (`HeardDraws`) | Rust | done |
| 7 | Retreat as a danger-weighted search | `nextbot2.locomotion.retreat_search` (`PlanRetreat`) | Lua | done (docs/nextlegs-war-bots-plan.md) |
| 8 | The hindrance query | the binding's `IsHindrance` slot, `wartactics.monitors`' `TacticalMonitor`, the soldier port's `BlockerKind` | Rust + Lua | done; the slot's place in GMod's vtable awaits the live probe |

Lua pieces first: they run in the LuaJIT harness and on the dev server by
`dev.reload`. Each Rust piece is a session of its own on the binary.

## 1. Exposure set and look-around

`survivorbot.cpp`: `OnNavAreaChanged`, `LookAround`, `GetPace`.

On every area change the bot adds the areas completely visible from its new
area to its exposure set, newest last, and remembers the farthest ahead and
behind along its route. Idle looking is spent on the set: it aims at the
newest, and an area is cleared when within `NEAR` (100) of the eyes or in a
view cone (dot above `CONE`, 0.8) with the head steady for
`0.005 * sqrt(sizeX * sizeY)` seconds, held to 1. Every `PRUNE` (1 s) the
areas no longer potentially visible from where it stands are dropped. With
nothing exposed it looks at a random spot. The total exposed area is what
pace reads.

Module `nextbot2.body.area_exposure`, pure Lua, time passed in:

    New() -> exposure
    exposure:Enter(areas)                 areas visible from the area entered: { id, center, size }
    exposure:Prune(now, visible(id))      drops those visible(id) refuses, PRUNE apart
    exposure:Look(now, eye, view, steady) -> the spot to look at (newest), nil for none; clears
                                          what is near or in view with the head steady long enough
    exposure:Exposed() -> total area;  Size (__len);  Clear

Wiring: `base_nextbot2`'s vision strategy (`sv_vision.lua`'s `Notice`)
feeds `Look` as its idle request and `OnNavAreaChanged` feeds `Enter`,
through the nav area's visible set (GMod's `CNavArea:GetVisibleAreas`,
`IsPotentiallyVisible`, `IsCompletelyVisible`). A mesh without visibility
data gives an empty set, so nothing changes for it. The war's defenders at
their posts are the first users (the idle-at-post problem).

Test: `tests/nextbot2_area_exposure_test.lua`.

## 2. Pace

`survivorbot.cpp`: `GetPace`. The legs ask for a pace, STOP, WALK or RUN,
before they head anywhere:

- hurry says yes: RUN;
- moving against the view direction: WALK;
- the leader with exposed area above `EXPOSURE_WALK`: WALK;
- a buddy past `SEPARATION_DANGER` (200 as L4D2's; ours by squad spacing): RUN;
- a buddy within `SEPARATION` running longer than our reaction time: RUN;
  a buddy sneaking: WALK.

Module `nextsoldier.behavior.pace`: `Pace(situation) -> PACE`, a pure
function over a plain table, `PACE` an enum. `gib_behaviors`' `Head`
functions turn it into `GAIT` for `LegsHeadFor`. Test:
`tests/nextsoldier_pace_test.lua`.

## 3. Danger tiers and availability

`survivorintention.cpp`: `IsDangerousTo`, `IsImmediatelyDangerousTo`;
`survivorbot.cpp`: `IsAvailable`; `survivorattack.cpp`: `Update`.

Two tiers: DANGEROUS, it will reach us (alert or close, or far but with
`MANY` (3) others within `PACK` (250) of it), and IMMEDIATE, it attacks now
(within `VERY_CLOSE` (100), raging at us, line clear). Judged for the bot
and for each teammate: the attack fires only on a threat dangerous to any of
them. `Available(me, now)`: not hit in the last `HIT_GRACE` (1 s), no
immediate threat, able to move; every helping behaviour is gated by it.

Module `nextsoldier.behavior.danger`: `Rate(me, threat, teammates, now) ->
TIER`, `Available(me, now)`, over the soldier port (`EnemyPosition`,
`RangeTo`, `LineClear`, `LastHurtAt`). The monitors' `ShouldAttack` and
`BBotRetreatToCover`'s threat read it. Test: `tests/nextsoldier_danger_test.lua`.

## 4. Orphan and coverage

`survivorteamsituation.cpp`: `FindOrphan`, `GetCoverageCount`,
`GetTimeSinceAnyFriendVisible`.

A member alone is owned by the one teammate closest by travel distance;
the rest ignore it, so one breaks off. `Coverage(me)` counts teammates
within `NEIGHBOR` (300) with line of sight; a member with none is uncovered
and stays close. Out of sight of every teammate for `WORRY` (3 s): regroup.
`group_identity` gains `Orphan(order, me, travel)` and `Coverage(order, me,
sees)`; `LegsStayClose` and `LegsRegroup` read them. Test: in
`tests/nextsoldier_group_identity_test.lua`.

## 5. Near-threat target by head turn

`survivorattack.cpp`: `ThreatSelector`. Within `CLOSE_THREAT` (200) the
target is the visible threat needing the smallest turn (aim error from the
view vector, flat), not the most dangerous; beyond, the most dangerous with
a clear line. The contact pick in `nb_vision/closest.rs` takes it, its Lua
twin where the vision has one. Test in the crate.

## 6. Heard threats

`survivorintention.cpp`: `OnSound`, `UpdateThreats`. A sound within
`FAR_HEARING` is heard with a chance falling from 1 at `NEAR_HEARING`, then
recognized after 0.3 to 1.0 s. An entry never seen lives `AUDIBLE_MEMORY`
(5 s), a seen one `MEMORY` (30 s) after last sight. Damage adds the
attacker; a special dominating a teammate is forced in. `known.rs` gains the
audible set and the two memories; `Hear` already exists on the vision.

## 7. Retreat search

`survivorlegsretreat.cpp`: `RetreatPathBuilder`. A Dijkstra outward with
no goal, keeping the area farthest from the threat within range. Edge
danger is the distance from the threat to the closest point on the edge,
accumulated; the threat's area is never entered, areas past the threat are
refused, enemy density per area costs, ladders 100x, level changes 10 a
unit. No neighbour in range: straight away. A `retreat` strategy in
`foundation.wetsands.path` and `navsearch.Farthest`, Lua twin first, native
after (`docs/native-foundation-plan.md`). `BBotRetreatToCover` takes its end in
place of `Behind`.

## 8. Hindrance

`survivorbehavior.cpp`: `IsHindrance`. Wait for a blocker across the path
unless hurrying or near the goal; teammates never hinder (a knot of teammates
deadlocks); a visible enemy does. NextSoldier's intention walks queries
already; the binding answers `IsHindrance` from the main tree, and
`TacticalMonitor` answers it as above.

## Smaller, unplanned

Approach blending with a stop-and-wait against dither
(`survivorlocomotion.cpp`); a shared reachability cache
(`world.pairmap` + `cache.expiring`); an action with a continuation
(`SurvivorLiberateBesiegedFriend`); battle-station reselection only after
the leader has been still (`survivorlegsbattlestations.cpp`); speech with
priority and an eight-deep history (`SurvivorBot::Say`).
