# nextbot-linux-players

**Question:** do NextBot2's bot players (slice 5 of `addons/nextsoldier/docs/nextbot2-linux-plan.md`)
work on the Linux server's server.so: `player.CreateNextBot2`, the stacks, `Pace`/`Update`, the
components from Lua, the buttons, the legs and `GroupPush`, `Drive`, the reads a soldier makes, and
kicks and level changes?

## How to run

On the Linux dev server with the native modules built by `.workbench/bin/native_linux.py`
(`reads.lua` needs `--features probe`, for `_ReadEntity` and `_Teammates`), each script sent as
one `lua_run`, from the repo root:

    dt gmod/mcp lua_run code="$(cat .workbench/experiments/nextbot-linux-players/create.lua)"

`create.lua`, `actor.lua`, `rates.lua`, `buttons.lua` then `buttons_report.lua`, `legs.lua` then
`legs_report.lua`, `drive.lua`, `teardown.lua`, `reads.lua`: each states its acceptance on its
first line and leaves its numbers in a global (`NB5`, `NB5P`, ...). Kick the bots after.
`vt.py` dumps a class's vtables from server.so by RTTI; `live.py` reads the running server's Lua
method entries from `/proc` (how the eye setter, `SetEyeAngles`' third call, was found). Both need
`capstone`.

## Status

Answered (2026-12-04), yes, on the release build and gm_construct:

- A bot's stack runs, about 19 updates in 2 s (one every 0.105 s). `Pace` holds the count, and
  `Update(ply, 0.25)` advances it one per call.
- Components from Lua over 67 ticks: body.Update 67 (one a tick), locomotion and vision 10 each.
- Buttons: fire, jump and use show in `KeyDown` and clear on release. The hold changes only on
  NextBot update ticks (SDK `NextBotPlayer::PhysicsSimulate`).
- Legs: a Lua probe and native `NextLegs` run in bot players' group trees. `GroupPush` of two
  teammates 31.6 apart: (-0.532, -0.177) and (0.532, 0.177).
- `Drive` moved a bot 291 units and turned its eyes to the look point. `Undrive` cleaned up.
- Reads (probe build): 201 ticks, 137 airborne. On-ground mismatches 0 over 3 bots,
  the largest velocity difference 0, teammates' eyes matched every tick.
- Kicks and `changelevel` with stacks and legs: the server stays up, no panics, no Lua errors.
- `Look`: the head's clock moves once a tick.

`results/` holds the reads and Look numbers. The rest are in the plan's Status paragraph.
