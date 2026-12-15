# bot-player-pathfollower

**Question:** does the engine's `PathFollower::Update`, called on a CLuaNextBotPlayer's INextBot,
drive the bot player along a computed `Path` through its `ILocomotion`'s `Approach` and
`FaceTowards`, once those slots are answered natively? The answer decides whether the war's bot
players can stop steering in Lua every tick (`path_delegate`, `StandOnRoute`, `RoundCorners`,
`Steer`, `Lean`): decision D3 of `docs/aiwar-routes-plan.md` (§5).

Status: **answered 2026-12-14: yes, with conditions.** Results: `results/` (ignored by git).

## The answer

The engine's follower does drive a bot player, with no Lua in the tick. Run from the bot's Upkeep
with its `ILocomotion` answered in Rust, it called `Approach` and `FaceTowards` once an update
each, and the bot walked a 2600-unit route down the base's stairs in the same time as today's
`path_delegate` (RESULTS below). No crash, no assertion, no Lua error, in 32 runs.

It does not replace the Lua steering as it stands. On two of the three things the route out of
BLU's spawn on ctf_2fort asks, the engine's follower fails where `path_delegate` passes:

1. **A doorway the mesh crosses at a jamb.** The spawn room's door is 110 units wide
   (y -1495 to -1385). The mesh's area along the door line (3437, 25 by 325) runs through both
   frames, which are `func_brush`es, so the engine lays the path's crossing at (-1568, -1375),
   10 units inside the frame. The bot presses on the frame and slides 12 units back and forth
   along it. `PathFollower::Avoid` does not get it round: with the plain `ILocomotion`'s
   `GetGroundNormal` (the zero vector) its two feelers have no side to be on (as the SDK's
   source has it), and with the normal answered straight up (`engine_native_up`) it traced six times as often
   (`IsEntityTraversable` 10218 to 64734 calls in a minute) and the bot still did not pass.
   Answered from Lua (`engine_lua`) the same follower got through after about 2.5 s of the
   same scraping, by the swing of its own turn, not by a rule.
2. **A drop the mesh links from an area's side.** On the way to mid the path has one
   `DROP_DOWN` segment, at (-100, -1270, 252) onto the floor 188 below. The floor goes on
   north of that point; the opening is to the east. The follower sends the bot to the point
   and waits for it to fall, which it never does. `path_delegate`'s route takes the drop at
   (0, -1350), through the opening.

Stairs, a flat hall, corners in the open: the same as today. So the product step is not "answer
`Approach` and `FaceTowards`": it is those plus what `sv_model`'s steering does for a walker the
mesh misleads, natively, or a path whose points are laid where a body fits.

## What `Update` called

Slots called on the bot's `ILocomotion` over one native run (hall to the stairs' foot, 784
updates, the path's own `Compute` included), per update:

| Slot | Calls | An update | Answered by |
|---|---|---|---|
| `GetStepHeight` | 14158 | 18.1 | the spike |
| `GetMaxJumpHeight` | 13924 | 17.8 | the spike |
| `IsOnGround` | 4322 | 5.5 | the spike (the player's `FL_ONGROUND`) |
| `GetRunSpeed` | 3086 | 3.9 | the spike (the player's `PhysicsSimulate` reads it too) |
| `IsClimbingOrJumping` | 2381 | 3.0 | the plain `ILocomotion` (false) |
| `IsStuck` | 896 | 1.1 | the plain one (its `StuckMonitor`) |
| `Approach` | 784 | 1.0 | the spike, then the plain one (its move request timer) |
| `FaceTowards` | 784 | 1.0 | the spike |
| `GetTraversableSlopeLimit`, `IsAbleToClimb`, `IsAbleToJumpAcrossGaps`, `IsUsingLadder`, `SetDesiredSpeed` | 784 each | 1.0 | the plain one |
| `GetWalkSpeed` | 734 | 0.9 | the plain one (0) |
| `GetDeathDropHeight` | 267 | 0.3 | the spike |
| `Update` (the component's own) | 112 | 0.14 | the plain one |
| `GetDesiredSpeed` | 90 | 0.1 | the spike |
| `IsRunning` | 29 | 0.04 | the spike |

Only the 36 slots an actor may take are counted (`nb_player/component.rs`). The follower also
calls slots that answer a reference or take more than a point, which no actor takes and the
count does not see: `GetFeet` (the plain one answers the player's origin: read back as
(-1560, -1369, 258) at the door, so it works), `GetGroundNormal` (the plain one answers
(0, 0, 0)), `IsPotentiallyTraversable`, `HasPotentialGap`, `IsGap`, and, were they reached,
`ClimbUpToLedge` and `JumpAcrossGap`.

- **Jumps, ledges, gaps:** `IsAbleToClimb` and `IsAbleToJumpAcrossGaps` were asked every update
  and the plain `ILocomotion` answered them; `Jump` was never called and the bot pressed no jump
  key in any run. Every path had one or two `JUMP_OVER_GAP` segments (two areas of one floor
  that do not touch, in the spawn's doorway among them); the follower walked across them, there
  being no gap in the floor. No route here has a `CLIMB_UP` segment, so ledges are not measured.
- **Doors:** the follower asks for none. `IsEntityTraversable` is asked of what its feelers hit
  (832 times on a route through the spawn door from Lua). The spawn's doors open on a trigger.
  The engine marks the area under a shut door blocked, and its search stops there: with the war
  not running, `Path:Compute` found no way out of the spawn until those marks were cleared by
  hand (areas 75, 1998, 2639; the war's blockers clear them, `features/npc/sv_blockers.lua`).
- **Stuck:** the plain `ILocomotion`'s stuck monitor works for a bot player once `Approach` is
  left to run on it and `GetDesiredSpeed` is answered: 55 `OnStuck` events in the minute at the
  door, none on a clean run. Nothing in the spike acts on them. The drive's own stuck rule
  (a jump when slower than 30 for 0.8 s) never fired either: no run pressed a jump key.

## Results

One bot a run, ctf_2fort, BLU, a `nextbot_walker`, run speed 400 (the game holds it to 213), a
60 s limit. `arrived`: within 64 units of the goal. Seconds, with the distance left where it did
not arrive:

| Route | `delegate` (today) | `engine_lua` | `engine_native` | `engine_native_up` |
|---|---|---|---|---|
| `hall_stairs` (2600 units, stairs) | 11.8, 11.8, 11.8 | 11.8, 11.8, 11.8 | 11.8 | 11.8, 11.8, 11.8 |
| `door` (spawn door, flat) | 8.2, 8.2, 8.2 | 10.6, 10.6, 10.6 | no: 1404 left | no: 1404 left, three times |
| `stairs` (spawn door, stairs) | 14.4 | 16.8 | no: 2112 left | no: 2112 left |
| `mid` (spawn door, drop) | 16.2 | no: 1064 left | no: 1942 left | no: 1942 left |
| `hall_mid` (drop) | 13.6 | no: 1063 left | no: 1073 left | no: 1073 left |

Every repeat gave the same time to the tenth of a second. No run stalled (slower than 20 for
0.5 s): a bot that failed kept sliding. `OnStuck` events: none in any run that arrived; 49 to 55
in each native run that did not. `delegate` and `engine_lua` cannot have any: the walker's Lua
actor answers `Approach` whole, so the plain `ILocomotion`'s stuck monitor never hears of a move.

The first probe, before any Rust: `Path:Update (bot)` from Lua on a bot player is not refused.
GMod's own method takes a player's INextBot where the entity is no NextBot (read from
`server.dll`, `lua_method_code.py Update`), and one call reached the walker's Lua actor's
`Approach`.

## The legs

- `delegate`: today's. `nav_route`'s route, `path_delegate` following it, keys made in Lua
  (`nextbot_walker`'s `WalkTo`). The war's port adds `StandOnRoute` and `RoundCorners` to this;
  the walker has `Steering`'s `Steer` only.
- `engine_lua`: the engine's `PathFollower`, run from a Lua Think hook, the bot's `ILocomotion`
  answered by its Lua actor (`nextbot2.player.actors`), keys made in Lua.
- `engine_native`: the engine's `PathFollower`, run from the bot's Upkeep, its `ILocomotion`
  answered in Rust, its keys made by the native drive. No Lua in the tick.
- `engine_native_up`: the same, `GetGroundNormal` answered straight up.

Each plans its own route: the engine legs with `Path ("follow")` and GMod's default cost.

## The spike

`addons/nextsoldier/native`, behind two entries named for what they are; nothing else calls them
and a bot never handed a path is driven as before:

- `nextbot2.engine.ExperimentFollowPath (ply, path, gait)` and `ExperimentFollowReport (ply)`
  (`src/nb_player/experiment_follow_bind.rs`): the bot's Upkeep calls `PathFollower::Update`
  by the path's own vtable, then hands what `Approach` and `FaceTowards` were told to the
  existing drive as its orders' target and look.
- `src/nb_player/experiment_follow.rs`: the locomotion, plain Rust, with its tests.
- `src/nb_locomotion/path_follow.rs`: where `Update` is in a path's vtable (0xF0), read from
  GMod's `Path:Update` at bind and held to the binary by a test. win64 only: refused on linux64.
- Shipped code touched: a `follow` field on the soldier and one call in its Upkeep
  (`main_nextbotplayer.rs`), `Driven::standing` and `direct` (`drive_bind.rs`), `path_at`
  (`path_compute_bind.rs`), the two entries and the read at bind (`binding.rs`).

**New unsafe, beyond the binding's existing patterns:**

- `actors_bind::experiment_override_slot` writes one slot of the vtable copy an adopted
  component answers from, from outside the code that composed it, for `GetGroundNormal`, whose
  hook answers a pointer to a static. The binding had no slot answering a reference before
  (`component.rs` leaves them out). Only `groundNormal = true` reaches it.
- The followed path is Lua's object, held by its address across ticks. It is kept from
  collection in `nextbot2.engine.ExperimentPaths` while followed; nothing guards a path Lua
  deletes by other means.

The existing patterns it does use: a call through an engine object's vtable slot read from the
binary, and a component's vtable swapped for a copy (`adopt_player`).

## To run it

    cd addons/nextsoldier/native && cargo xwin build --release --workspace --target x86_64-pc-windows-msvc
    GMOD_PROJECT=$PWD GMOD_GAMEMODE_DIR=$PWD/addons/sandcastle/gamemodes/wetsands \
        dt gmod/srcds --instance 1 start --map ctf_2fort
    dt gmod/rcon 'mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0'
    .workbench/experiments/bot-player-pathfollower/run.py [--routes hall_stairs door] [--legs delegate engine_native_up] [--repeat 3]

- `run.py`: starts each run, waits for it, writes `results/<route>-<leg>-<n>.json` (the path's
  points and segment types, the bot's track twice a second, the slot counts) and prints a line.
- `follow.lua`: the server's side: the routes, the legs, the measuring. The war must not be
  running: it clears the door areas' blocked marks itself and its bots are not walkers.
- `lua_method_code.py NAME`: disassembles a Lua method of `server.dll`, how `Path:Update`'s
  call was read.

## What the product step would need

1. NextBot2's native `PlayerLocomotion` answering, beyond `Approach` and `FaceTowards`:
   `IsOnGround`, `GetRunSpeed` and `GetDesiredSpeed`, `GetStepHeight`, `GetMaxJumpHeight`,
   `GetDeathDropHeight` (without them the follower faces nowhere, never arrives and the stuck
   monitor never fires), `GetGroundNormal` (a slot answering a reference: a shape the actors'
   table has not got), `IsAbleToClimb`, `ClimbUpToLedge`, `JumpAcrossGap` and `Jump`.
2. The door jamb and the side drop solved natively. Either the path's points laid where a body
   fits (the path's `ComputeAreaCrossing` is virtual; NavGen+'s crossing lines and the
   clearance the war's spec already prices by), or `sv_model`'s `Steer` and `StepOff` in Rust
   after the follower's goal. The second is the plan's own follow-on (NextBot2's native ground
   locomotion); D3 depends on one of them.
3. A rule for `OnStuck` (TF2's bots jump, then are moved along their path), and the war's
   blockers kept ahead of every `Compute`.
4. Then `engine.Drive` taking `orders.path`, the war's bots on it, and the 8v8 A/B.
