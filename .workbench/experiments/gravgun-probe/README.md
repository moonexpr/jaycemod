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

**Running it in a cloud container:** `run.sh` starts `srcds_linux` with `-insecure` (no Steam
game-server login is reachable there), drives it over RCON (`rcon.py`; without a terminal the
server reads no console input), and sets `sv_hibernate_think 1` (an empty server stops ticking).
The server needs 32-bit glibc and libstdc++.

**Status:** partly answered (2026-12-03, GMod 2026.09.17, `gm_flatgrass`, 30 kg oil drums).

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

**Not answered:** the bot's pickup and throw failed (no `GravGunOnPickedUp` fired; the drum was
pulled from 80 units and flew past), so the held distance and `GravGunOnPickedUp`/
`GravGunOnDropped` are unobserved; the driven bot needs to hold attack2 with the drum inside
the gun's reach and facing it. Nothing about a client's view.
