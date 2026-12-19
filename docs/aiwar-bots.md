# AI war: bot players as soldiers

NextSoldier's orders can drive bot players (`player.CreateNextBot`) as well
as the DrGBase NextBot soldiers. Being players, the bots pass every map
trigger and filter written for players (TF2's maps filter most of theirs
for clients: spawn doors, teleports, kill triggers, `filter_activator_class
player`), move by player movement, and press keys as TF2's own bots do.
The DrGBase soldiers stay: the war's NPCs fill the slots the bots leave.

## Running it

While the war runs (`mp_aiwar_start`), TF2's quota convars keep the bots:

| Convar | Default | What |
|---|---|---|
| `tf_bot_quota` | `0` | How many bots, counted as the mode says |
| `tf_bot_quota_mode` | `normal` | `normal`: that many bots; `fill`: players on the game teams topped up to it; `match`: that many bots for each human |
| `tf_bot_join_after_player` | `1` | No bots until a human is on a game team (set `0` on a server with no humans) |
| `tf_bot_difficulty` | `1` | Their reaction time, aim error and spread, as the NPC soldiers' (`battle_brawlers.marksmanship`) |

A bot joins the team a player would be auto-assigned to, spawns in its
team's respawn waves, and is enlisted as it spawns; one is added or kicked
a second (TF2's `MaintainBotQuota`), never taking the last free slot. The
war ending kicks them. An idle server (no humans for `sv_idle_delay`)
pauses the war, bots included.

Check it in game: `python3 .workbench/bin/ingame_one.py aiwar_bots` (on a
second server: `--instance 2`); it is in `ingame_tests.py`'s plan on
`pl_badwater`. `dt lua -f .workbench/bin/bot_status.lua` prints each bot's
role, weapon, target, speed and contact.

## How it is built

| Piece | Where | Job |
|---|---|---|
| `wartactics.bot_quota` | `wartactics/bot_quota.lua` | TF2's quota rules: bots wanted, add or kick one, the team to kick from |
| `nextbot2.vision` | `nextbot2/vision.lua`, the binary's `nextbot/vision.rs` | The engine's CLuaNextBotVision, which `base_nextbot2`'s NextBots see by too (`engine.SetupVision`, given a bot player): TF2's IVision, an enemy seen at once, recognized after the difficulty's reaction time, remembered for `MEMORY`; the most dangerous recognized one is the contact. The war says its range, field of view and notice (`BotSoldier.New`), and answers who is an enemy and which is the worse (`BotOpinion`, `sv_bots.lua`). Its events are the orders' (`OnSight`, `OnLostSight`, `OnContact`, `OnContactLost`) |
| `nextbot2.body.player_body` | `nextbot2/body/player_body.lua` | TF2's PlayerBody and PlayerLocomotion: from target, gait, look, aim and weapon to a command (move yaw, eye angles turned at `TURN_RATE`, walk, duck, jump, use, attack, reload); crouch jumps when stuck, jumps a low obstacle, ducks under a high one, uses a door ahead (GLambda Players' checks); sent nowhere, closes on or backs off its enemy to its weapon's chase and avoid ranges (DrGBase's own fighting) |
| `nextbot2.locomotion.route_walk` | `nextbot2/locomotion/route_walk.lua` | A route walked waypoint by waypoint, as the orders walk theirs: a waypoint passed within `RADIUS` when the next is in a clear line, one round a corner only within `ON`, and the farthest of the next `LOOKAHEAD` in a clear line made for |
| `BotSoldier` (`BOT.warPort`) | `entities/nextbots/player_beachbot/sv_port.lua`, with `sv_walk.lua`, `sv_legs.lua` and `sv_threats.lua` beside it | The soldier port over a bot player, its class's own (the shared half the soldier trait's, copied in), kept across a reload of the class so a live bot's port takes the new methods. It plans its own way, as DrGBase does (`PlansRoutes` true: the orders give it the goal): its route is asked of the engine's own search on the bot itself (NextBot2's, below) and cleaned up for its body off the look, priced as TF2's bots are (blocked and shut areas, enemy spawn rooms, a player's step, crouch jump, safe drop and ladders, its body's fit), planned again on a timer and when the orders ask (`Repath`). Hops only where a crouch jump clears, no seats or poses |
| The bot's class | `entities/nextbots/player_beachbot/init.lua` | Each bot's own, on its input controller: its enlistment made and ended as the war director enlists and discharges it (`CreateEnlistment`, `EndEnlistment`: its port, its directed intention, its legs), its kit (`EquipKit`: model, loadout), its look around, its keys each tick (`StartCommand`), what it hears of its life |
| Controller part | `battle_brawlers/sv_bots.lua` | What spans the bots: keeps the quota, enlists bots as they spawn and discharges them as they die (each bot's class making its own enlistment), looks every 0.2 s (each look the class's `LookAround`, a job of the war's calendar), the bots' looks spread over the ticks (field of view, line of sight, attackers and anyone within earshot), asks the orders `ShouldAttack` and `SelectMoreDangerousThreat`, and writes each bot's keys in `StartCommand` |

The rest of the controller treats a bot as a player: the engine and
DrGBase relate to it by its team, so the relationship passes, factions,
`SetAIDisabled` and the team-member registry skip it; the rounds' rules
(freezes, stuns, humiliation) reach its keys through `GM:StartCommand`.
Bots pass through their teammates (`SetNoCollideWithTeammates`), as TF2's
teammates do: one held up behind another in a doorway crouch-jumped onto
its head and stayed there.

Freeform squads explore their lanes and waypoints without waiting for or
following any player.

How the bots plan (since 2026-12-13, `docs/aiwar-routes-plan.md`): a bot's route
is the engine's own search on the bot player itself (`nextbot2.engine.ComputePath`,
through its base's `ComputePath`), priced natively by a spec that is all data
(`BotSoldier:RouteSpec`: TF2's bots' cost as a walker at its body's limits, the
spawn rooms, the links no body crosses, its body's clearance; the blockers and
the doors shut to its team bind it as annotations). The search runs in the war's
planning time (`Controller.plans`), not in the look that asked, under the budget
every bot's searches share in a tick (`nextbot2_path_budget_ms`): refused, it
waits a tick. The path is laid by the binary where its body fits (`spec.fit`) and
followed by the engine's own `PathFollower` (`engine.DispatchVInputs`' `commands.path`); its
keys, its virtual inputs (VInputs), are made natively. No Lua runs a link, lays a
point or follows the path, no navigator NextBot stands in for it, and it needs the
binary: on a server without it, or one whose binary follows no path, no bot player
is made (`nextbot2.player.Refused`, which the quota prints once).

Before that (2026-11-11, `docs/wartactics-engine-plan.md`) a bot asked the war's
own asynchronous search (`MeshSearch`, the npc controller's `RequestRoute`), and
before that the engine's `Path:Compute` through a hidden `ws_bot_navigator`
NextBot; both are gone, with `ns_bots_routes_engine`.

Why they planned with the engine until then: the orders' own route walking
(`PlansRoutes` false, `Travel:FollowRoute`) asked the war's Lua route search
of the time, whose queue the lane planning kept 20 to 30 deep on `pl_upward`;
a trip the orders restart (a fire team's contact ends it) asked afresh and
dropped the search in flight, so bots stood for minutes. The searches are
native now, and a bot gives up one that has not had its turn in 5 s and asks again.

## What a bot player can be made to do

Measured on the dev server (`.workbench/bin/bot_probe.lua`):

- `StartCommand` runs for each bot every tick, and `SetupMove`, `Move`,
  `FinishMove`, `PlayerTick` too.
- A bot's command view angles are its **move** angles only; its eyes are
  `SetEyeAngles`, and its bullets follow its eyes. Walking one way and
  shooting another needs nothing more.
- Forward, side, walk, sprint, duck, jump, fire, reload, `SelectWeapon`,
  impulses (the flashlight) and +use all work. Mouse deltas do nothing, and
  `ConCommand` does not run for a bot (it has no client).
- The engine's own command for a bot holds `IN_DUCK` every tick: clear the
  buttons first.
- Just after `SetPos` a bot is not on the ground yet, and a jump is lost.
- A clients-only `trigger_teleport` sent the bot across the map; an
  `npc_citizen` put in the same trigger stayed.

## Cost

`Drive` (one bot's keys, per tick) on the dev server under CrossOver:
about 32 µs with `ws_jit_enabled 0`, about 126 µs with the JIT on, where the
JIT's default capacity thrashes (`docs/ns-performance-baseline.md`, H12):
about 1 ms a tick for 30 bots with the JIT off. The look (every 0.2 s, its
route planning included) averaged 0.25 ms a tick for six bots on
`pl_upward` with the JIT on, but a long route planned in one call took up
to 19 ms: the engine's search runs whole, its cost callback in Lua.
Spreading the plans out (one bot's a tick), or caching routes between
nearby starts and goals, is the next step if that hitch shows.

## Not yet

- Bots have no voice lines (the speech reads a DrGBase soldier's
  `VoiceLines`), so they call nothing out.
- They do not sit on the cart, strike poses, or follow it; the kit's
  `damage` and `runSpeed` (DrGBase's) are not applied.
- A Resistance medic's kit (the vortigaunt's) has no arms: a bot given that
  role keeps what it carried.
- Their route cost is a plain distance with a jump penalty; TF2's bots'
  (`path/tfbot`: spread over routes, the safest route when retreating) is
  not used yet.
- Names come from `system.names` (Undertale, Deltarune, Steven Universe,
  TF2, L4D2, Stardew Valley, Code Lyoko), one no player has; only once
  every one is taken is a bot named for its faction at join time, and
  then after the sides trade a bot called Combine fights for the Resistance.
- TF NextBot monsters are not in their sight.
- Ladders and doors that open by +use alone are untested.
- `Drive` allocates a few tables a tick: a weapon record per weapon and a
  reused command would cut it.
