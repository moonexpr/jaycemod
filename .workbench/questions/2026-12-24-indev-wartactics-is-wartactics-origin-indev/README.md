# indev-wartactics: is wartactics origin/indev (c475c1a, 2 commits over main) fit to merge into main?

**Status:** answered · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-wartactics-is-wartactics-origin-indev`

## What would answer it

Each changed read (graph.meshsearch, HOST.DetourName) shown to be provided by foundation indev and by every host on the sibling indevs, with the wartactics tests in jaycemod indev agreeing, and the cross-repo merge order stated.

## Evidence

1. ran `/tmp/claude-0/s/013360677536/scratchpad/fw-arch-run-group.sh war`, exit 0: `evidence/01-run.txt`
2. file `../../../tmp/claude-0/s/013360677536/scratchpad/fw-arch-run-group.sh`: `evidence/02-fw-arch-run-group.sh`
3. file `.workbench/questions/2026-12-24-indev-foundation-is-foundation-origin-indev/evidence/05-run.txt`: `evidence/03-05-run.txt`
4. ran `gh api 'repos/moonexpr/wartactics/pulls?state=open' --jq length; git -C /home/user/wartactics log --format='%h %an <%ae> %ad %s' --date=short origin/main..origin/indev; git -C /home/user/wartactics rev-list --count origin/indev..origin/main; git -C /home/user/wartactics diff --shortstat origin/main...origin/indev; cd /tmp/claude-0/s/013360677536/scratchpad/fw-arch-foundation-wartactics/jaycemod && sed -n 204,222p addons/sandcastle/gamemodes/wetsands/entities/soldier/intention.lua; for n in BeachBotHumiliated BBotSeekAndDestroy BBotRetreatToCover BeachBotCallMedic BeachBotOpenDoor; do grep -rnE "Extend \(\"$n\"" addons/sandcastle/gamemodes/wetsands/entities/soldier | cut -c1-150; done; grep -n 'graph.meshsearch' addons/foundation/lua/foundation/graph/sh_index.lua; grep -n 'IMPASSABLE *=' addons/foundation/lua/foundation/graph/meshsearch.lua | head -2`, exit 0: `evidence/04-run.txt`

## Links

- depends-on `2026-12-24-indev-foundation-indev-wartactics-will-the`: wartactics' merge is safe only as part of the set this decides

## Verdict

MERGE WITH CONDITIONS (single reviewer; no second verdict was run). The two commits are a one-line rename of a read (lanes.lua: graph.meshsearch.IMPASSABLE, which foundation indev publishes) and HOST gaining DetourName(purpose), so monitors.lua names no mode's behaviours; jaycemod indev's war group passes 2134 / 0 failed over both passes on a composed indev tree, and sandcastle indev's host (wetsands/entities/soldier/intention.lua:213-222) provides DetourName with all five names registered. Condition: it lands only with foundation indev (lanes.lua reads graph.meshsearch at load) and sandcastle indev (HOST:Check refuses sandcastle main's host, which has no DetourName; and wartactics main asks for 'Humiliated', which sandcastle indev no longer registers): the linked question, the author's to decide.

Cites evidence 1, 3, 4.
