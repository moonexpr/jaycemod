# indev-foundation / indev-wartactics: will the five indev PRs (foundation, wartactics, nextsoldier, sandcastle, jaycemod) land as one set, by merge commit or fast-forward, with jaycemod last?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-foundation-indev-wartactics-will-the`

## What would answer it

The author's choice of merge method and order for the five PRs.

## Seats

- author: empty

## Evidence

1. file `.workbench/questions/2026-12-24-indev-foundation-is-foundation-origin-indev/evidence/05-run.txt`: `evidence/01-05-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod && echo 'jaycemod indev pins:' && git ls-tree HEAD addons/ | grep -E 'foundation|wartactics|nextsoldier|sandcastle$' && echo 'jaycemod main pins:' && git -C /home/user/jaycemod ls-tree origin/main addons/ | grep -E 'foundation|wartactics|nextsoldier|sandcastle$' && for r in foundation wartactics nextsoldier sandcastle; do echo "$r: main $(git -C /home/user/$r rev-parse --short origin/main) indev $(git -C /tmp/claude-0/s/013360677536/scratchpad/indev/$r rev-parse --short HEAD) main-ahead-of-indev $(git -C /home/user/$r rev-list --count $(git -C /tmp/claude-0/s/013360677536/scratchpad/indev/$r rev-parse HEAD)..origin/main)"; done; git -C /home/user/foundation log --format='%h %p %s' -1 origin/main; git -C /home/user/wartactics log --format='%h %p %s' -1 origin/main; grep -n 'foundation' /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native/Cargo.toml /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native/nextsoldier/Cargo.toml`, exit 0: `evidence/02-run.txt`

## Waiting on

author: Decide how the five indev PRs land. Evidence: foundation indev retires wetsands.navsearch / foundation::wetsands / FoundationNavPricers001 with no alias, and the mains of wartactics (1 file), nextsoldier (11), sandcastle (8) and jaycemod (19) still read them; wartactics indev's HOST needs DetourName, which only sandcastle indev provides, and wartactics main names behaviours (Humiliated, ...) that sandcastle indev no longer registers. So no one of them is usable against another's main. Options: (A, recommended) merge all five in one sitting, each by merge commit or fast-forward so the shas jaycemod indev pins (foundation f6d204e, wartactics c475c1a, nextsoldier b8b022b, sandcastle 6513b7e) are on each main; order foundation, wartactics, nextsoldier, sandcastle, then jaycemod last. (B) squash or rebase the submodule PRs: then jaycemod's pins name commits that are on no main, and jaycemod indev must be re-pinned and re-tested before its PR merges. (C) merge foundation/wartactics now and the rest later: every standalone checkout of nextsoldier or sandcastle main beside foundation main is broken in between (cargo fails on foundation::wetsands; the Lua fails on wetsands.navsearch).
