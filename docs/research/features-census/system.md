# system

Read on `indev` (jaycemod `102b75d`, sandcastle `d4d85f7`). Paths under `gamemode/` are
`addons/sandcastle/gamemodes/wetsands/gamemode/`. No `main`-era draft existed. Not to be confused
with the games namespace `system` (`includes/system/`: the loader, events, permissions, match...),
which this feature does not hold.

**What it is:** the console completion for `con_spew`, the convar naming which logging subsystems
print. 17 lines: a `concommand.Add ("con_spew", function () end, Complete, ...)` whose completion
offers `WS.LOGGING_SUBSYSTEMS`, and `return { Logger = WS.Logger }` (`features/system/sv.lua`).
The logger itself is not the feature's: it is root glue, `logging.lua` (79 lines, both realms,
included first by `shared.lua:13`), which creates the convar `con_spew` (`logging.lua:31`) and
`WS.Logger`.

**Size:** 17 lines, 1 file, server only.

## State it holds

None.

## Wiring

`init.lua:116`: `WS.Feature ("system")`, loaded on every map. Registers the console command
`con_spew` with completion. No hooks, events or timers.

## Inbound: who uses it

- Nothing reads what it returns: `WS.Feature ("system")` appears once, at `init.lua:116`, which
  drops the value (searched across the gamemode, the linked addons, the workbench and the tests).
- The players: an admin typing `con_spew ` in the server console gets the subsystem names.
- `logging.lua:4-5` names it in a comment.

## Outbound: what it uses

`WS.CompleteOptions`, `WS.LOGGING_SUBSYSTEMS`, `WS.Logger` (`logging.lua`).

## Client side

None. (`logging.lua` runs on clients; the completion does not.)

## Tests

`tests/ws_logging_test.lua:39` runs `features/system/sv.lua` by `loadfile` after `logging.lua` and
holds the completion (`:63`, "con_spew completes remaining subsystem names as a quoted value").

## Sandcastle counterpart

None. Sandcastle has no logger, no `con_spew` and no `developer`-gated boot trace.

## Proposed destination

1. **The completion** → **Wetsands root glue**: the server half of `logging.lua` (an
   `if SERVER then ... end` beside the convar it completes), or an `sv_logging.lua` line in
   `init.lua`. 15 lines; the test's `loadfile` path changes. Reason: it is the logger's own console
   face and has no state; a feature for it costs a loader entry on every map for nothing.
2. **The feature** (`features/system/`, the `init.lua:116` line, its `{ Logger }` return) →
   **delete**.
3. Not this feature's, but it decides where the above lands: **`logging.lua` itself.** Its
   subsystems are `capture`, `flag`, `payload`, `rounds`, `gamerules` (TF2 modes and rounds, which
   the operator sends upstream to Sandcastle) and `hostage`, `defuse` (CS:S, which Wetsands keeps),
   plus `boot`. When the TF2 games move, their `WS.Logger` calls need a Sandcastle logger. Proposed:
   a **Sandcastle utility global** (e.g. `includes/modules/game_log.lua`, `module ("game_log")`;
   name contestable), stateless but for the parsed `con_spew` set: verbs `Logger (subsystem)`,
   `Subsystems ()`, `Register (subsystem, colour)` (a derived gamemode adds `hostage`, `defuse`);
   readers: Sandcastle's games and rounds, Wetsands' CS:S modes and its boot trace. The completion
   (piece 1) then moves with it. Contestable: keep logging Wetsands-only and have the moved games log
   with `print`/`MsgC` behind their own convars; cost: the subsystem filter and the one `con_spew`
   lost, eight loggers rewritten.

## Blockers and risks

- None to removing the feature: nothing reads it.
- **A command and a convar of one name.** `logging.lua:31` creates the convar `con_spew` and this
  feature registers a console command `con_spew` (inferred from reading; not checked on the server).
  The test exercises completion in the harness only; whether the engine keeps both, and which one
  `con_spew rounds` reaches, should be checked in game before the completion is moved, since the
  harness fakes `concommand` and `CreateConVar` apart.
- The `boot` subsystem is read by `shared.lua:14`, `shared_loader.lua:17`, `sh_core.lua:134`,
  `init.lua:121`, `cl_init.lua:12`: whatever replaces the logger must load before the gamemode's
  first line, as `logging.lua` does now.
