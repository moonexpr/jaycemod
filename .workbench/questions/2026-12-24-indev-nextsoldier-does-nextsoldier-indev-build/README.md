# indev-nextsoldier: does nextsoldier indev build against foundation indev, and in what order must the two merge?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-does-nextsoldier-indev-build`

## What would answer it

cargo check/test of nextsoldier's workspace against foundation indev, and which foundation module each branch names.

## Evidence

1. ran `cd /home/user/nextsoldier && echo 'main names:'; git grep -n 'use foundation::' origin/main -- native/nextsoldier | cut -c1-140; echo 'indev names:'; git grep -n 'use foundation::\(wetsands\|meshsearch\)' origin/indev -- native | cut -c1-140; echo 'foundation main tree:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation ls-tree -d --name-only origin/main native/src/ | grep -E 'wetsands|meshsearch'; echo 'foundation indev tree:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation ls-tree -d --name-only HEAD native/src/ | grep -E 'wetsands|meshsearch'; echo 'registry key:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation grep -n 'pub const KEY' origin/main -- native/src/wetsands/pricer.rs; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation grep -n 'pub const KEY' HEAD -- native/src/meshsearch/pricer.rs; echo 'lua:'; git grep -c 'wetsands.navsearch' origin/main -- lua | wc -l; git grep -c 'graph.meshsearch' origin/indev -- lua | wc -l; echo 'pins in jaycemod indev:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod ls-tree HEAD addons/foundation addons/nextsoldier addons/wartactics addons/sandcastle; echo 'SDK headers:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation ls-tree -r --name-only HEAD | grep -c source-sdk-2013; git ls-tree -r --name-only origin/indev | grep -c 'native/nextsoldier/vendor/source-sdk-2013'`, exit 0: `evidence/01-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo check --workspace --all-targets --locked 2>&1 | tail -2 && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo check --workspace --locked --target x86_64-pc-windows-msvc 2>&1 | tail -1 && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo test --workspace --locked 2>&1 | grep -E '^test result'`, exit 0: `evidence/02-run.txt`

## Verdict

Yes, and only against foundation indev. nextsoldier indev names foundation::meshsearch (main names foundation::wetsands, which foundation indev deletes), its Lua reads graph.meshsearch, and the pricers' registry key is FoundationMeshPricers001 in foundation indev; cargo check (linux64 host and x86_64-pc-windows-msvc) and 801 crate tests pass against foundation f6d204e. Neither repo's indev works with the other's main, so foundation and nextsoldier merge together (foundation first), then jaycemod's pin. The SDK headers foundation indev deletes are in nextsoldier indev at native/nextsoldier/vendor: moved, not lost.

Cites evidence 1, 2.
