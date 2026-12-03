# gravgun-probe

**Question:** Does a prop punted or thrown by GMod's stock gravity gun (`weapon_physcannon`)
damage a NextBot, by how much and by what damage type; do GMod's gravity gun constants match
Source SDK 2013's; which gravity gun hooks fire and with what arguments; and can the stock gravity
gun pick up a NextBot? And the operator's suspicion (2026-12-03): do thrown props collide with a
plain NextBot at all, or pass through it, and does a physics shadow on it change that? (Phase 1 of `addons/nextsoldier/docs/research/prop-affordance-patch.md`,
in moonexpr/nextsoldier.)

**How:** `probe.lua` is a server autorun for a plain GMod dedicated server (sandbox,
`gm_flatgrass`): no Sandcastle, no NextBot2, so it answers for the stock engine alone. Copy it to
`garrysmod/lua/autorun/server/`, start the map, then run `gg_probe` in the server console. A bot
player is given the gravity gun and driven through `StartCommand`: it punts a drum at a target
NextBot, picks up and throws another, and tries to pick up the NextBot itself; then drums are
launched straight at the target at set speeds, and at a second target with a VPhysics shadow
the size of its hull, each drum's travel recorded to say whether it stopped or passed through. Every `hook.Call` whose name mentions the gravity
gun or the physgun is logged with its arguments. The report is written to
`data/ggprobe.json` and printed; copy it to `results/`.

**Limits:** no client, so nothing about what a player's screen shows against the server (the
lag question), and the physgun's hammer (phase 2) is not driven.

Each probe sets its targets on the floor traced under each, out on the open floor: `gm_flatgrass`
is at -12800 but for a raised spawn platform round the origin.

**Running it in a cloud container:** `run.sh` starts `srcds_linux` with `-insecure` (no Steam
game-server login is reachable there), drives it over RCON (`rcon.py`; without a terminal the
server reads no console input), and sets `sv_hibernate_think 1` (an empty server stops ticking).
The server needs 32-bit glibc and libstdc++.

**Status:** answered for impact damage on base_nextbot2 too; partly answered (2026-12-03, GMod 2026.09.17, `gm_flatgrass`, 30 kg oil drums); the
the shadow gives impact damage when made as an NPC's and kept on the body each tick.

**Findings:**

- **Thrown props pass through a plain NextBot.** Drums launched at 300-2000 u/s at a stock
  `base_nextbot` flew on as if it were not there (their speed after 0.5 s matches free flight)
  and did it no damage at any speed. The operator's suspicion holds.
- **A VPhysics shadow stops them, but does no damage either.** The same NextBot with a box
  shadow the size of its hull (`PhysicsInitBox`, `MakePhysicsObjectAShadow`) stopped every drum
  dead (15-83 units travelled, against 144-757 for the plain one), yet `OnInjured` never ran:
  collision comes from the shadow, damage from a prop's impact does not. Impact damage would
  have to be computed by the NextBot itself (a `PhysicsCollide` callback).
- **The gravity gun cannot hold a NextBot.** It asks `GravGunPickupAllowed` about it every tick
  it is in the cone, but nothing moves and `GravGunOnPickedUp` never fires: there is no physics
  object to grab. Punting it directly fires `GravGunPunt` and deals **1** damage of type
  `DMG_PHYSGUN | DMG_CRUSH` (8388609), the gun as inflictor.
- **Constants match the SDK's:** `physcannon_maxmass` 250, `tracelength` 250, `minforce` 700,
  `maxforce` 1500, `pullforce` 4000, `cone` 0.97, `chargetime` 2, `player_throwforce` 1000.
  `physcannon_punt_cone` is absent in GMod's build. `physgun_maxrange` is 4096; `sv_gravity` 600.
  A punted 30 kg drum left at 1050 u/s.
- **Hooks seen:** `GravGunPickupAllowed(ply, ent)` every tick while something is in the cone
  (a poll, not an event), `GravGunPunt(ply, ent)` once a punt. A punt needs no pickup.

**Shadow probe** (`shadow_probe.lua`, `gg_shadow_probe`, report `ggshadow.json`; run with
`run.sh DS shadow_probe.lua gg_shadow_probe ggshadow.json`). Question: does a prop striking a
NextBot's physics shadow reach Source's impact damage (`CBaseCombatCharacter::
VPhysicsShadowCollision`, the NPC impact table), as it does a classic NPC's? Drums at 600, 1200,
2000 u/s, health lost:

| Target | Shadow | Mass | 600 | 1200 | 2000 |
|---|---|---|---|---|---|
| `npc_citizen` (control) | its own (`SetupVPhysicsHull`) | 70 | 5 | 60 | 170 |
| NextBot | Lua box, `MakePhysicsObjectAShadow (false, false)` | 50000 | 0 | 0 | 0 |
| NextBot | `PhysicsInitShadow (false, false)` | 50000 | 0 | 0 | 0 |
| NextBot | `PhysicsInitShadow (false, false)`, one-convex model | 50000 | 0 | 0 | 0 |
| NextBot | `PhysicsInitShadow (true, false)` | 12.8 | 30 | 385 | 1750 |
| NextBot | `PhysicsInitShadow (true, false)`, `SetMass (85)` | 85 | 5 | 25 | 175 |

- **The shadow must allow physics movement**, as an NPC's does (`VPhysicsInitShadow (true,
  false)` in `CAI_BaseNPC::SetupVPhysicsHull`). Every shadow made with `(false, false)` collided
  (the Lua `PhysicsCollide` callback ran, the drums stopped) but took no damage: such a shadow
  is created at 50000 kg and evidently never takes the shadow-collision path. The SDK calls
  `VPhysicsShadowCollision` only for an object flagged `CALLBACK_SHADOW_COLLISION`, which no
  game code sets for NPCs (players set it, `player.cpp:8220`), so vphysics sets it, closed
  source; that it does so for movable shadows alone is inferred, not read.
- **The mass must be a body's.** At the player model's own 12.8 kg the drum knocks the shadow
  about and strikes it again and again, ten times the damage; at 85 kg it matches the citizen
  within the table's steps. NPCs set it from the model (`Studio_GetMass`).
- Damage arrives as `DMG_CRUSH` with the prop as attacker and inflictor, through `OnInjured`
  and `EntityTakeDamage`; nothing in Lua computes it.
- These numbers hold with every target on the open floor (rerun 2026-12-03; an earlier run had
  set targets past the spawn platform's edge, in the air).

**Shove probe** (`shove_probe.lua`, `gg_shove_probe`, report `ggshove.json`). Question: does a
movable shadow move the NextBot, at rest, struck, or walking; does the shadow keep up with the
body? Body and shadow sampled every third tick; each target on the open floor at x 3000.

- **The shadow does not move the body.** Struck at 1200 u/s at rest, every NextBot, plain or
  shadowed, moved at most 2 units; walking, none strayed from its line.
- **Nothing keeps the shadow on the body.** At rest they coincide (0-2 units); walking, the
  shadow is left where it was made, 214 units behind after 2 s and 429-467 by the end.
  `PhysObj:UpdateShadow (pos, angles, FrameTime ())` each tick holds it within 12.8 units at
  120 u/s. Syncing is the NextBot's own job, as `CAI_BaseNPC` does it for NPCs.
- **A physics object does not make a NextBot fall** (`fall_probe.lua`, `gg_fall_probe`): with a
  shadow, with its collisions off, or made and destroyed, a NextBot stands on the floor, its
  ground trace clean, its collision group, solid, solid flags, solid mask and move type unchanged.
  The fall seen earlier was the probe's: `gm_flatgrass`'s floor is at -12800 but for a raised
  spawn platform (-12288) about 2000 units across round the origin, and targets set at the
  platform's height past its edge dropped 512 units to the floor.

**base_nextbot2 probe** (`nb2_probe.lua`, `gg_nb2_probe`, report `ggnb2.json`; `run_wine.sh DS nb2_probe.lua
gg_nb2_probe ggnb2.json`). Question: the shadow probe's answer, on base_nextbot2 itself
(`npc_pathfollower`, a tool's, walking its path on the native locomotion), at rest and walking,
against `npc_citizen`. Run 2026-12-03 on GMod 2026.12.03 (x86-64), the Windows server under Wine,
with NextBot2's binding ported to that build (moonexpr/nextsoldier, same branch). Health lost to
a 30 kg drum:

| Target | 600 | 1200 | 2000 | walking 600 | walking 1200 | walking 2000 |
|---|---|---|---|---|---|---|
| `npc_citizen` | 5 | 55 | 155 | | | |
| base_nextbot2, plain | 0 | 0 | 0 | 0 | 0 | 0 |
| base_nextbot2, shadow `(true, false)`, 85 kg, `UpdateShadow` each `Think` | 5 | 55 | 110 | 5 | 55 | 110 |

- Plain, the drums fly through (243, 516, 808 units in 0.6 s, free flight); shadowed, they stop
  (12-73 units) or bounce back. Damage is `DMG_CRUSH`, the drum as attacker.
- Walking at 90 u/s, the shadow trails the body by at most 11 units.
- Not measured: stray when struck, running, climbing, `SetPos`.

**Running base_nextbot2 here.** It runs on no Linux server: `gmsv_nextbot2` binds win64's
`server.dll` alone and refuses itself elsewhere (Wetsands itself loads cleanly on the Linux x86-64
server). So the Windows x86-64 server (steamcmd with `+@sSteamCmdForcePlatformType windows`) runs
under Wine 9.0, the modules cross-built with `cargo build --release --target
x86_64-pc-windows-gnu` (mingw-w64). What it took (`run_wine.sh` does all of it):

- `/run/user/0` must exist: without it Wine aborts at start ("double free or corruption").
- `-console` needs `wineconsole` under `xvfb-run`: from a pipe or a pty srcds exits on
  `CTextConsoleWin32::GetLine: !GetNumberOfConsoleInputEvents`, and without `-console` it waits at
  its Start Server dialog, ignoring the command line.
- RCON only once the map has loaded, and never a command that answers nothing
  (`sv_hibernate_think 1`): the server drops that connection and bans the address for the rest of
  its run ("tried to get banned using the HTTP(S) request to RCON"). Start a probe through
  `lua_run ... RunConsoleCommand (...)`, which answers.
- `npc_pathfollower` must be a tool's (`ToolManaged = true` before `Spawn`) to take `SetGoal`; a
  console's runs `PathTask` and waits for `GiveTask`.
- GMod 2026.12.03 moved the classes under NextBot2's binding, which refused it ("CLuaNextBot no
  longer holds its INextBot at +0x2240"). `rtti_offsets.py` reads a class's subobject offsets from
  the DLL; `../nextbot2-layout-port/` holds the disassembly tools the port used. The port itself
  is in moonexpr/nextsoldier (`native/src/memory/layout.rs` and four readers).

**Not answered:** the bot's pickup and throw failed (no `GravGunOnPickedUp` fired; the drum was
pulled from 80 units and flew past), so the held distance and `GravGunOnPickedUp`/
`GravGunOnDropped` are unobserved; the driven bot needs to hold attack2 with the drum inside
the gun's reach and facing it. Nothing about a client's view.
