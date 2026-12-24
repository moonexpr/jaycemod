# NextSoldier's vision: Lua configures and responds, Rust decides

**Carried out (noted 2026-12-24):** all six steps are done in every column of the status table, and
`LuaOpinion` and `NativeOpinion` no longer exist. Kept as the record of how the work was divided.

This file is the shared plan and status board for the two sessions on this work. The
**Status** table is the source of truth: update your own column when you land something,
commit the doc alone, then message the other session with the commit. A message should point
here, not restate it.

## Why

A NextBot's vision (`CLuaNextBotVision`, `addons/nextsoldier/native/src/nb_vision/nextbot_vision.rs`)
asked Lua in the middle of its own work: its `opinion` port (`Disposition`, `MoreDangerous`,
`Urgency`, `Looked`) is a Lua table called while a look runs. That makes Lua part of the
plumbing: each answer is a crossing, a Lua bug becomes a quiet default (`Neutral`, `false`),
and Lua asking the vision back mid-look was answered "unknown" until NextSoldier `fb7143f`.

The aim, as the operator put it (2026-12-01): **Lua takes a configuration and event responder
role; Rust handles the NextBot plumbing.** In the terms of `rules/code-style.md` and the
`/python` skill:

- **Parse, don't validate.** A host's sight is parsed once, at `engine.SetupVision`
  (`nextbot/sight_host.rs`), into typed values; a bad key or value is a Lua error naming it
  (the caller's fault), never a value silently not taken.
- **Models hold the rules.** Who is an enemy, which threat is the worse and how often to look
  are decided in Rust from what Lua *set*: relations, a pinned target, an urgency.
- **One port, to I/O.** `World` (the engine's bodies, traces, PVS) stays the vision's only
  port, faked in its tests. `Opinion` stops being a port Lua answers.
- **Lua hears events, after.** What changed (sight, contact, a look's cost, the head's focus)
  is queued during the look and handed over by `vision:Events()`, never asked during it.

## Status

Owners: **Rust** `jaycemod-0c`; **Lua** and **Live** `jaycemod-bf`. A step is done when all
three columns are done and the opinion method it replaces is gone (step 6).

| Step | Rust (native) | Lua (callers) | Live (dev server) |
|---|---|---|---|
| 1. No borrow across Lua; values | done `fb7143f` | nothing to do | checked: the NPC war on cp_dustbowl, no Lua errors |
| 2. Host parsed once | done `95116ce` | checked: every host passes; a host is now every key of its sight (`9bcbabf`), so a class's unknown `ENT.Vision` key reaches Rust | checked: `fieldOfView` 400, `range` 0, `reaction` -1 refused by name; 0 reaction and 120° spawn |
| 3. Relations in Rust | done `ab5c2e7`; `opinion.Disposition`, its cache and hostility `"opinion"` removed `7bbc452` | done `9bcbabf`: base_nextbot2's relations methods ask the vision (`hostility = "relations"`), the vision interface and the blind stand-in gain them, sight puts others' factions in the book. `Behavior.Relations` and `NativeOpinion.Disposition` gone `1834a85` | checked: a soldier hates its foe and likes its mate at the war's priority 99, and finds enemies |
| 4. Ranked threats, pin | done `9363924` | done `1834a85` (NextSoldier), `5e80fd6` (wartactics), `57cfee5` (Wetsands): every host `threats = "ranked"`; a NextSoldier query, `ThreatToKeep` (Chase: its target; SquadMember: its leader's enemy), asked once a think before the look and pinned (`VisionPin`, the war's `KeepThreat`); `OnFetchEnemy`, `IsMoreDangerous`, `intention.Better`, `SelectMoreDangerousThreat`, `soldier.better` and `BotOpinion.MoreDangerous` gone | checked on `7bbc452`+: the NPC war fights (37 deaths in 3 min, soldiers pinned to their chase), bot players find enemies (34 of 405 samples) and die; no Lua errors |
| 5. Urgency set, looks as events | done `6f02efa` | done `b9e87e8` (NextSoldier), `a10d5e6` (Wetsands): every host `pacing = "set"`; a NextBot2 sets its urgency once a think (`VisionPace`) and spends its battery on `OnLooked`; the war's bot players set `BotSoldier.URGENCY` once and pass `OnLooked` over. `NativeOpinion.Urgency`/`Looked` and `BotOpinion` stay only as the opinion host step 6 removes | checked with step 4 |
| 6. Opinion port gone | done `15df9a5`: the `Opinion` trait and `LuaOpinion` gone with the threats and pacing modes; `opinion`, `threats`, `pacing` refused as unknown keys, hostility `"opinion"` by name | done in the same change: `15df9a5` (NextSoldier: `Sight.Vision(bot, sight)`, `NativeOpinion` gone), `fa33707` (Wetsands: `BotOpinion` gone), the tests here | checked on `15df9a5`: bot players found enemies in 93 of 413 samples and fought (6 deaths a minute); the NPC war then fought (9 deaths in 2.5 min); no Lua errors |

The native module loads only when srcds starts; restarting the dev server is the operator's
call (cleared for steps 4–6 on 2026-12-01). Instance 2 runs `1834a85` (Rust `7bbc452`); step 6 needs another restart.

## The contract (what Lua calls)

Methods on the vision handle `engine.SetupVision` returns, unless named on `engine`. Every
argument is parsed where it comes in; a bad one is a Lua error naming it.

| Step | Host keys (`engine.SetupVision(bot, host)`) | Calls | Replaces |
|---|---|---|---|
| 2 | `track`, `cullByPVS` (`world` and `opinion` until steps 6 and after); `reaction`, `memory` (seconds, 0 or more), `range` (units, more than 0), `noticeNear` (units, 0 or more), `fieldOfView` (degrees, more than 0 up to 360). Absent is the base's; any other key is refused | | `Settings::with` dropping what sight cannot be |
| 3 | `hostility = "relations"`; `defaultDisposition`, `allyDisposition` (D_ numbers; D_NU and D_LI when absent) | `vision:SetRelation(ent, D_x \| nil[, priority])`, `vision:SetFactionRelation(faction, D_x \| nil[, priority])` (a whole priority, 0 when absent; nil clears), `vision:Join(faction)`, `vision:Leave(faction)`, `vision:Factions()` (sorted), `vision:Disposition(ent)` → D_x, priority; `engine.SetFactions(ent, { faction, ... } \| nil)` | `opinion.Disposition`, `Dispositions`, `FactionsOf` |
| 4 | `threats = "ranked"` | `vision:Pin(ent \| nil)`: the threat its orders keep to. The worse of two is the pinned, then the higher relation priority, then the nearer (one with no body is the farthest) | `opinion.MoreDangerous`, `SelectMoreDangerousThreat`'s "keep this one" |
| 5 | `pacing = "set"` | `vision:SetUrgency{ hurry, stress, adherence[, exhausted] }` (finite numbers, held to 0..1 where read; at ease until set); `vision:Events()` starts with `{ kind = "OnLooked", interval, quickness }` for each look taken | `opinion.Urgency`, `opinion.Looked` |
| 6 | `opinion` refused; `hostility` is `"relations"` or `"teams"` only; `threats`, `pacing` keys go (ranked and set always) | | the `opinion` port, `LuaOpinion` |

Rules the Rust keeps, so Lua need not:

- Factions are one book for every vision: a soldier's own come from its `Join`/`Leave`, anyone
  else's from `engine.SetFactions`. An entity's factions, every vision's relation toward it,
  and a pin on it are all dropped when the entity is removed.
- A disposition by relations: the entity's own relation; else, of its factions, the highest
  priority relation (a tie to the first name); else the ally disposition if it shares a faction
  with the bot; else the default. The same rules as `nextsoldier.behavior`'s `Dispositions`.

## The Lua work, by step

Each a task for the Lua side. Where a step's contract cannot express what a caller needs,
say so to the Rust side and the contract changes; do not work around it in Lua.

**Step 3, relations.**

- `base_nextsoldier/sv_intention.lua`: `Intention.New` joins its factions and sets its faction
  enemies on the vision (`vision:Join`, `vision:SetFactionRelation`) in place of
  `Behavior.Relations`; `ENT:GetDisposition`, `GetFactions`, `AddEntityRelationship`,
  `SetFactionRelationship`, `JoinFaction`, `LeaveFaction` forward to the vision; `FactionsOf`
  goes.
- `base_nextbot2/vision/sv_vision.lua` (its `Setup`): `hostility = "relations"`,
  `defaultDisposition = DefaultRelationship`, `allyDisposition = D_LI`, for the classes that
  use relations.
- Factions of non-soldiers, pushed where they change: players in WetSands' host
  (`sh_nextsoldier_host.lua`, `PlayerFactions`: on spawn and `PlayerChangedTeam`); DrGBase NPCs
  and gadgets in `sh_factions.lua`'s `Join`/`Leave`.
- `battle_brawlers/sv_relations.lua`: relations per gadget and monster through
  `vision:SetRelation`.
- The war's bot players keep `hostility = "teams"`.

**Step 4, ranked threats.**

- `battle_brawlers/ns_behaviors.lua`: `Chase` pins its target (`vision:Pin(self.target)` on
  start, `vision:Pin(nil)` on end) in place of `SelectMoreDangerousThreat`.
- `battle_brawlers/sv_bots.lua`: `soldier.better` and `BotOpinion.MoreDangerous` go (the
  ranking is the query's pick, then the nearer).
- `base_nextbot2/vision/sv_vision.lua`: `IsMoreDangerous` and `NativeOpinion.MoreDangerous`
  go; `threats = "ranked"` in every host.
- Open: classes overriding `OnFetchEnemy` (`base_nextbot2/init.lua`,
  `player/base_nextbot_player.lua`, `sh_war_soldier.lua`). If one decides more than "keep this
  one", tell the Rust side what, and the ranking grows a rule for it.

**Step 5, urgency.**

- `base_nextbot2/vision/sv_vision.lua` and `base_nextsoldier/init.lua` (`ShouldWorry`):
  `vision:SetUrgency{...}` where hurry, stress, adherence or exhaustion change (once a think
  if they cannot be followed by change: still no call inside a look); `OnLooked` in the events
  loop spends the battery (`SpendBattery("ScanCost", quickness ^ ScanCurve)`), in place of
  `NativeOpinion.Looked`.
- `battle_brawlers/sv_bots.lua`: `BotOpinion.Urgency`/`Looked` go; `SetUrgency(URGENCY)` once.
- `pacing = "set"` in every host.

**Step 6, the port gone (both halves in one change, `15df9a5`).** `host.opinion` is refused, the
`"opinion"` modes and `LuaOpinion` removed; `sight.lua`'s `Vision` takes no opinion and
`NativeOpinion` and `BotOpinion` are gone. No test is needed to hold that the vision never
calls Lua for its decisions: it has no port to do so through, which the types hold.

After it, the PVS cull went the same way (NextSoldier `791a920`): `engine.SetCullByPVS`, one
setting for every bot, told by `nextbot2_vision_pvs` as `sv_vision.lua` loads and from its
change callback, so no look asks Lua. The world host had nothing left to answer, and its `world`
key is refused. The bodies a vision looks at are the engine's roster, which Lua keeps as
entities come and go (`engine.AddVisibleBody`).
Checked live on `791a920` (instance 2, 2026-12-01): `nextbot2_vision_pvs` set to 0 then 1 mid-war told
the engine `false` then `true`, and the NPC war fought on (18 deaths in 2 minutes) with no Lua errors.

## Checks

- Rust: `cargo test --lib` and `cargo clippy --lib -- -D warnings` in
  `addons/nextsoldier/native`, and the clippy again with `--target x86_64-pc-windows-msvc`
  (the binding is Windows-only).
- Lua: `.workbench/bin/check/check_lua.sh --changed`.
- Live, per step once the server runs the new binary: a round on the dev server with NextBot
  soldiers and the AI war's bot players, no Lua errors (`lua_errors`), and the step's own
  behaviour checked as data (`lua_run` returning the vision's `Disposition`, `Factions`,
  enemy and events).
