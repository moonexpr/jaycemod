# Bots that surf: an approach

**Question:** can NextBot2's bots surf a surf map, and what would it take?

**Status:** researched, nothing built (2026-12-03). Players surf on `surf_` maps through the
engine's own movement, with the surf body's air acceleration (`games.gameplay.movement`'s
`TF2_SURF`, `GMOD_SURF`).

## What surfing is in Source

Surfing is the engine's player movement doing what it always does. It isn't a mode:

- **No ground on a ramp.** `CGameMovement::CategorizePosition` takes a surface as ground only
  when its normal's z is at least 0.7 (about 45.6°). A player on a steeper face stays in the air.
- **The ramp slides it.** In the air, `TryPlayerMove` clips the velocity against what it hits
  (`ClipVelocity`). Gravity pulls the player down the face, the face holds it, and what's left
  of the velocity runs along the ramp.
- **Strafing steers it.** `AirAccelerate` caps the wished speed at 30 (`GetAirSpeedCap`) and
  scales it by `sv_airaccelerate`. A player holding the strafe key *toward* the ramp,
  looking along it, pushes into the face, and the clip turns that push into a line along the
  ramp. Between ramps, air strafing (turning while holding the strafe key that matches the
  turn) bends the flight and can gain speed. At TF2's air acceleration of 10 that barely
  works; surf servers run 150.

So a surfing bot has to be a **bot player**. Only players run `CGameMovement`. NextBot2's
`CLuaNextBot` NPCs move through `ILocomotion`, which has no air control, no clipping slide
and no ramps. They could only fake a surf, as a scripted motion along a curve we integrate
ourselves (as `PerformClimb` does for a vault). It would look like surfing without being it.

## The strongest objection: replay, don't plan

The surf community already has surf bots, and they don't think. Every serious surf server
(KSF and its kind) records a human's best run, its user commands or its positions tick by
tick, and plays it back as a bot. A replay never falls, handles any ramp a human handled,
including ramp bugs, and costs almost nothing to build. `nextbot2.player` already turns a
`usercmd` value into a bot player's keys (`usercmd.Apply`), so a recorder and player is a
few hundred lines.

A planning surf AI, a bot that reads an unseen map and finds its own line, is a research
project. There's no prior art for it in Source that I know of, and its payoff is uncertain:
a bot that surfs worse than a replay and costs far more. Build the replay first, and plan
only if there's a reason a replay can't serve (bots that surf *with* a fight going on, or
maps nobody has run).

## If planning: the parts

1. **Ramps from the map.** The nav mesh has no areas on ramps: the generator stands only on
   floors of normal z ≥ 0.7. Ramps are brush faces with 0 < normal z < 0.7. Read them from the
   BSP's brushes the way `navgenplus.stairs` reads slanted player clips (`Slopes`, the same
   0.7 `STANDABLE`, the host's `MapFile` lumps) into convex polygons with their planes.
2. **A surf graph.** Nodes are ramps; edges are flights between them: `math.trajectory`'s
   ballistic `Flight`, widened by how much air strafing can bend a flight at the server's air
   acceleration. A route is a search over (ramp, speed in) states, since a ramp entered too
   slow drops you and too fast overshoots the next. Surf maps are mostly linear stages joined
   by `trigger_teleport`s, with a teleport back to the stage's start on a fall, so the stages'
   order is in the map's triggers, and the search per stage is small.
3. **A ramp-hold controller.** Each tick on a ramp: the eye yawed along the line, the strafe
   key toward the face, no forward key. This is analytic: from the ramp's normal and the
   wished direction, which side to press and how far to look. A `usercmd` per tick through
   `base_nextbot_player`'s `ComposeUserCmd` (`lua/nextbots/`).
4. **An air-strafe controller** between ramps: the yaw rate and key per tick that turn the
   velocity toward the next ramp's entry. The optimal angle is known: wish direction about
   `acos((30 - airaccelerate·30·dt) / |v|)` off the velocity. Steering it onto a target is
   ordinary feedback control.
5. **Recovery.** A fall is a teleport to the stage's start, as for a player; the bot plans
   again from there.

The work runs in that order of risk. Parts 1 and 3 are days. Parts 2 and 4 are where it could
fail: a flight's reach under air strafing is the hard sum, and a line that works on paper but
rides a ramp's edge loses the bot on a ramp bug.

## The ramp bug

Players, bots and replays all meet it: on some ramps, often at brush seams, the player's
speed drops to near zero for no visible reason. It's a fault in `TryPlayerMove`'s clipping
against two planes at once. CS:GO and CS:S servers fix it natively (rampbug fixes in
SourceMod extensions). A Lua fix in GMod's `Move`/`FinishMove` hooks is possible: trace the
move again, and restore the velocity when the clip was against a plane the player only
grazed. But client prediction has to make the same call or players rubber-band. Leave it
until a map in play shows the bug.

## Next step, if wanted

A replay bot: record a player's `usercmd`s on a surf map (`StartCommand` on the server),
store them per map and stage, and play them back through a `nextbot2.player` class. Then try
it on a real surf map with the surf body in play.
