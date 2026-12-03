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

**Status:** open.
