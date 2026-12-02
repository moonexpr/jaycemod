# NextSoldier's vision: Lua configures and responds, Rust decides

## Why

A NextBot's vision (`CLuaNextBotVision`, `addons/nextsoldier/native/src/nextbot/vision.rs`)
asks Lua in the middle of its own work: its `opinion` port (`Disposition`, `MoreDangerous`,
`Urgency`, `Looked`) is a Lua table called while a look runs. That makes Lua part of the
plumbing: each answer is a crossing, a Lua bug is turned into a quiet default (`Neutral`,
`false`), and Lua asking the vision back mid-look was answered "unknown" until `fb7143f`
(NextSoldier) stopped holding the vision's state across the call.

The aim, as the operator put it (2026-12-01): Lua takes a configuration and event responder
role; Rust handles the NextBot plumbing. In the terms of `rules/code-style.md`:

- **Parse, don't validate.** A host's sight is parsed once, at `engine.NextBotVision`, into
  typed values (`FieldOfView` is the first); a bad field is a Lua error naming it (the
  caller's fault), never a value silently not taken (`Settings::with` today).
- **Models hold the rules.** Who is an enemy, which threat is the worse and how often to look
  are decided in Rust, from what Lua *set*: relations, a pinned target, urgency factors.
- **One port, to I/O.** `World` (the engine's bodies, traces, PVS) stays the vision's port,
  faked in its tests. `Opinion` stops being a port Lua answers: by the last step no method of
  it calls Lua.
- **Lua hears events, after.** What changed (`OnSpotted`, `OnLost`, `OnNewEnemy`,
  `OnLastEnemy`, and a look's cost) is queued during the look and delivered once it is done
  (`vision:Events`), never asked during it.

## The contract (what Lua calls)

Each is a method on the vision handle `engine.NextBotVision` returns, unless named on
`engine`. Added in the step shown; the opinion method it replaces goes in the step after
Lua has moved.

| Step | Lua sets | Replaces |
|---|---|---|
| 2 | `engine.NextBotVision(bot, host)`: `reaction`, `memory` (seconds, 0 or more), `range` (units, more than 0), `noticeNear` (units, 0 or more), `fieldOfView` (degrees, more than 0 up to 360), `hostility` (`"opinion"`, `"teams"`), `track`, `cullByPVS`; any other key, or a bad value, is an error naming it | `Settings::with` dropping what sight cannot be |
| 3 | host `hostility = "relations"`, `defaultDisposition`, `allyDisposition` (D_ numbers; D_NU and D_LI when none); `vision:SetRelation(ent, disposition \| nil[, priority])`, `vision:SetFactionRelation(faction, disposition \| nil[, priority])` (a whole priority, 0 when none), `vision:Join(faction)`, `vision:Leave(faction)`, `vision:Factions()`, `vision:Disposition(ent)` -> disposition, priority; `engine.SetFactions(ent, { faction, ... } \| nil)` (whose factions a non-soldier is in; a soldier's are its `Join`/`Leave`; every vision's one book; an entity's relations and factions forgotten when it is removed) | `opinion.Disposition` (`nextsoldier.behavior`'s `Dispositions` and its `FactionsOf`) |
| 4 | host `threats = "ranked"` (`"opinion"` when none, until step 6); `vision:Pin(ent)` / `vision:Pin(nil)`: the threat its orders keep to, let go when it is removed; the worse of two is the pinned, then the higher priority (step 3's relations), then the nearer (one with no body the farthest) | `opinion.MoreDangerous` (`SelectMoreDangerousThreat`'s answers: `Chase` keeps its target) |
| 5 | host `pacing = "set"` (`"opinion"` when none, until step 6); `vision:SetUrgency{ hurry, violence, adherence[, exhausted] }` when they change (finite numbers, held to 0..1 where read; at ease until set); each look's cost an event in `vision:Events()`, `{ kind = "OnLooked", interval, quickness }`, first of the events, which the battery spends on | `opinion.Urgency`, `opinion.Looked` |
| 6 | nothing new: `host.opinion` is refused; a test holds that no vision path calls Lua | the `opinion` port |

## Who does what

The two sessions on this work split by side, against the contract above:

- **Rust (`jaycemod-0c`):** each step's binding and model in `addons/nextsoldier/native`
  (`nextbot/vision.rs`, `nextbot/known.rs`, `nextbot_bind.rs`), its tests first, and the
  removal of the opinion method once Lua has moved.
- **Lua (`jaycemod-bf`):** each step's callers: `nextsoldier/senses/sight.lua` (the host),
  `entities/base_nextbot2/vision/sv_vision.lua` (`NativeOpinion`), `nextsoldier/behavior.lua`
  (`Dispositions` setting the vision), the war's `features/aiwar/sv_bots.lua` (`BotOpinion`)
  and `sv_relations.lua`, `ns_behaviors.lua` (`Chase` pinning); LuaJIT tests, and each step
  checked on the dev server.

A step is done when the Rust binding is pushed, Lua uses it, the opinion method is gone, and
a round has run on the dev server with no Lua errors.

## Order

1. **Done (NextSoldier `fb7143f`).** No borrow held while Lua is asked; `Estimate`,
   `Sighting`, `FieldOfView` as values.
2. **Done (NextSoldier `95116ce`).** The host's sight parsed once (`nextbot/sight_host.rs`).
3. **Rust done (NextSoldier `ab5c2e7`).** Relations in Rust.
4. **Rust done (NextSoldier `9363924`).** Threat ranking in Rust, a pinned target.
5. Urgency set, a look's cost as an event.
6. The opinion port gone.
