# indev-nextsoldier: does indev head b8b022b run on a live win64 and linux64 server (binds, bots walk, unload restores)?

**Status:** parked · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-does-indev-head-b8b022b`

## What would answer it

A srcds run of b8b022b's binaries on each platform with the smoke scripts' output, including a module unload.

## Evidence

1. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier && echo 'what the tree itself says is unchecked live:'; grep -rnE 'not yet checked live|Neither has been run|a live check next|owed|not run live|unchecked live' docs/*.md .workbench/README.md 2>/dev/null | cut -c1-230 | head -20; echo; echo 'smoke scripts (need srcds):'; ls .workbench/bin/srcds_smoke .workbench/bin/run_*smoke*.sh; echo; echo 'this session: '; which srcds srcds_run wine docker 2>&1 | head -4; echo 'installed rust targets:'; rustup target list --installed; echo 'CI on indev head (docs only, no cargo, no game):'; grep -nE 'cargo|srcds' .github/workflows/static.yml | head -3; echo '(none above = CI builds no native code)'`, exit 0: `evidence/01-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier && echo 'the crates tests that read the real server binary, and what they do without it:'; grep -rn 'NEXTSOLDIER_SERVER' native --include=*.rs | cut -c1-170 | head -12; echo; echo "set in this session: NEXTSOLDIER_SERVER_DLL='${NEXTSOLDIER_SERVER_DLL:-}' NEXTSOLDIER_SERVER_SO='${NEXTSOLDIER_SERVER_SO:-}'"; echo; echo 'so these passed here without reading a binary:'; grep -E 'binary' /tmp/claude-0/s/013360677536/scratchpad/test.log | cut -c1-150; echo; echo 'the plan own list of live checks owed (docs/api-authoring-plan.md:448, :319, :469):'; sed -n '448p;319p;469p' docs/api-authoring-plan.md | cut -c1-900; sed -n 1,5p docs/example-live-checks.md`, exit 0: `evidence/02-run.txt`

## Where it stopped

Not run: this session has no srcds and no server.dll/server.so (the crates' binary-layout tests pass without reading one when NEXTSOLDIER_SERVER_DLL/SO are unset). Build, clippy and unit tests pass on both targets; the plan's own list (docs/api-authoring-plan.md:448) still owes win64 ShouldAttack/ShouldPickUp, the parts gate end to end, and an 8v8 player_nextsoldier match.

**Needs:** A dev server per platform with b8b022b's binaries: run_srcds_smoke.sh and run_srcds_smoke_linux.sh, cargo test with NEXTSOLDIER_SERVER_DLL and NEXTSOLDIER_SERVER_SO set, and a module unload on a populated server.
