# indev-foundation: is foundation origin/indev (f6d204e, 2 commits over main) fit to merge into main?

**Status:** answered · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-foundation-is-foundation-origin-indev`

## What would answer it

Every deleted file accounted for (moved or gone), no consumer on any sibling indev reading a deleted module/global/crate item, the native crate building and its tests passing at f6d204e, and the cross-repo merge order stated.

## Evidence

1. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/foundation/native && git rev-parse HEAD && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-foundation cargo check --all-targets --locked 2>&1 | tail -15`, exit 0: `evidence/01-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/foundation/native && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-foundation cargo test --locked 2>&1 | grep -E 'test result|error|FAILED|failed|warning: unused|Running|panicked' | head -30; CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-foundation cargo clippy --all-targets --locked -- -D warnings 2>&1 | tail -8; CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-foundation cargo check --locked --no-default-features 2>&1 | tail -3`, exit 0: `evidence/02-run.txt`
3. ran `/tmp/claude-0/s/013360677536/scratchpad/fw-arch-run-group.sh foundation`, exit 0: `evidence/03-run.txt`
4. file `../../../tmp/claude-0/s/013360677536/scratchpad/fw-arch-run-group.sh`: `evidence/04-fw-arch-run-group.sh`
5. ran `THINK_IN_CODE_DISABLE=1 /home/user/jaycemod/.workbench/experiments/indev-foundation-wartactics-merge/account.sh`, exit 0: `evidence/05-run.txt`
6. ran `gh api 'repos/moonexpr/foundation/pulls?state=open' --jq length; git -C /home/user/foundation log --format='%h %an <%ae> %ad %s' --date=short origin/main..origin/indev; git -C /home/user/foundation rev-list --count origin/indev..origin/main; git -C /home/user/foundation diff --shortstat -M origin/main...origin/indev; cd /tmp/claude-0/s/013360677536/scratchpad/indev/foundation/native && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-foundation cargo check --locked --target x86_64-pc-windows-msvc 2>&1 | tail -2; cd /tmp/claude-0/s/013360677536/scratchpad/fw-arch-foundation-wartactics/jaycemod/addons/nextsoldier/native && cargo build --release --workspace --quiet 2>&1 | tail -3; ls target/release/libnextbot2.so target/release/libnextsoldier.so`, exit 0: `evidence/06-run.txt`

## Links

- depends-on `2026-12-24-indev-foundation-indev-wartactics-will-the`: foundation's merge is safe only as part of the set this decides

## Verdict

MERGE WITH CONDITIONS (single reviewer; no second verdict was run). The code at f6d204e passes: cargo check --all-targets, clippy -D warnings, 82 unit tests, a windows-msvc check; jaycemod indev's foundation group 1357 passed / 0 failed over both passes on a composed indev tree; nextsoldier indev's native workspace builds against it. Every deleted file is accounted for: the 9 vendored SDK files are identical blobs under nextsoldier indev's native/nextsoldier/vendor, build.rs and build/headers.rs are there reformatted, wetsands/sh_index.lua is gone with its namespace; no code on any sibling indev reads a retired name. Conditions: (1) it lands only as part of the five-PR set, by merge commit or fast-forward (the linked question, the author's to decide): the mains of wartactics, nextsoldier, sandcastle and jaycemod all still read wetsands.navsearch / foundation::wetsands, with no alias left; (2) both binaries are rebuilt and deployed together, the pricers' registry key having changed to FoundationMeshPricers001. Not established here: that f6d204e's calendar fix works on the Windows server it was written for (parked question).

Cites evidence 1, 2, 3, 5, 6.
