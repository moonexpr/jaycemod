# indev-nextsoldier: does nextsoldier indev (b8b022b) pass review for merge into main under the indev-merge rubric?

**Status:** parked · **Asked by:** author · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-nextsoldier-does-nextsoldier-indev-b8b022b`

## What would answer it

Each rubric criterion checked against the artifact (commands run in the indev worktree, diffs read), with no merge-blocking defect left open.

## Evidence

1. file `.workbench/artifacts/indev-merge/nextsoldier-rubric.md`: `evidence/01-nextsoldier-rubric.md`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native && git -C /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier rev-parse HEAD && git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation rev-parse HEAD && rustc --version && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo check --workspace --all-targets --locked 2>&1 | tail -3 && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo check --workspace --locked --target x86_64-pc-windows-msvc 2>&1 | tail -2`, exit 0: `evidence/02-run.txt`
3. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo test --workspace --locked 2>&1 | grep -E '^test result|FAILED|panicked'`, exit 0: `evidence/03-run.txt`
4. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native && CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo clippy --workspace --locked -- -D warnings 2>&1 | tail -2; echo '--- all-targets:'; CARGO_TARGET_DIR=/tmp/claude-0/s/013360677536/scratchpad/target-ns cargo clippy --workspace --all-targets --locked -- -D warnings 2>&1 | grep -A3 '^error' | head -12; echo '--- fmt (files with diffs):'; cargo fmt --all --check 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep '^Diff in' | awk '{print $3}' | sed 's/:[0-9]*:$//' | sed 's#.*/indev/##' | awk -F/ '{print $1}' | sort | uniq -c`, exit 0: `evidence/04-run.txt`
5. ran `python3 .workbench/experiments/indev-nextsoldier-unsafe-audit/audit.py /tmp/claude-0/s/013360677536/scratchpad/ns-main-native/native --list | grep -E 'TOTAL|:block'; echo INDEV; python3 .workbench/experiments/indev-nextsoldier-unsafe-audit/audit.py /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native --list | grep -E 'TOTAL|:block|^  '`, exit 0: `evidence/05-run.txt`
6. ran `cd /home/user/nextsoldier && git diff origin/main...origin/indev -- native/api/src/engine/interface.rs native/api/src/nb_locomotion native/api/src/utils/types.rs native/api/src/memory/action.rs | grep -E '^[+-]'; echo '--- foundation key:'; git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation diff origin/main...HEAD -M -- native/src/meshsearch/pricer.rs native/src/wetsands/pricer.rs | grep -E '^[+-]'`, exit 0: `evidence/06-run.txt`
7. ran `cd /tmp/claude-0/s/013360677536/scratchpad/compose && echo 'composed tree: jaycemod fd8acfd + foundation f6d204e + nextsoldier b8b022b + sandcastle 6513b7e + wartactics c475c1a (git archive of each indev head)' && .workbench/bin/check/check_lua.sh nextsoldier 2>&1 | tail -8`, exit 0: `evidence/07-run.txt`
8. ran `cd /tmp/claude-0/s/013360677536/scratchpad/compose/addons/nextsoldier && for t in tests/lua/*.lua; do luajit $t 2>&1 | tail -2; echo "$t exit $?"; done; cd .workbench/bin && for t in test_reference_*.py test_comment_only.py; do python3 $t 2>&1 | tail -3 | tr '\n' ' '; echo " <- $t"; done; cd ../.. && python3 .workbench/bin/reference_check.py 2>&1 | tail -4; echo "reference_check exit $?"; python3 .workbench/bin/reference_prose.py 2>&1 | tail -4; echo "reference_prose exit $?"`, exit 0: `evidence/08-run.txt`
9. ran `cd /tmp/claude-0/s/013360677536/scratchpad/compose/addons/nextsoldier && luajit tests/lua/architecture_test.lua; echo "indev b8b022b exit $?"; cd /tmp/claude-0/s/013360677536/scratchpad/ns-main-full && luajit tests/lua/architecture_test.lua | tail -1; echo "main exit $?"; echo 'first failing commit on first-parent history (manual bisect over git archive of lua tests native/src native/api/src): 6e6d66e 2026-12-17 base_nextbot2: locomotion keeps a move and tells its behaviours how it ended'`, exit 0: `evidence/09-run.txt`

## Links

- depends-on `2026-12-24-indev-nextsoldier-tests-lua-architecture-test`: the review cannot pass until the author decides this
- depends-on `2026-12-24-indev-nextsoldier-eight-indev-commits-carry`: the review cannot pass until the author decides this
- depends-on `2026-12-24-indev-nextsoldier-is-the-new-lua`: the review cannot pass until the author decides this
- depends-on `2026-12-24-indev-nextsoldier-does-indev-head-b8b022b`: live behaviour of the native binding is unverified by this review
- refines `2026-12-24-indev-nextsoldier-does-nextsoldier-indev-build`: the build and ordering criterion, settled
- refines `2026-12-24-indev-nextsoldier-what-happens-to-open`: the open PRs criterion
- refines `2026-12-24-indev-nextsoldier-which-design-notes-are`: docs to archive, outside the pass/fail criteria

## Where it stopped

Round 1 of 1, single reviewer (architect), escalated not passed. Criteria 1-5, 7 pass on evidence 2-8 (build on linux64 and win64 against foundation indev, 801 crate tests, clippy as CLAUDE.md states it, no new uncommented unsafe block, Interface001 and PathPricers001 unchanged, jaycemod's nextsoldier group 2372/0). Criterion 6 fails: tests/lua/architecture_test.lua regressed (evidence 9). Open choices: attribution in history, test coverage under the pause. Live server behaviour not verified.

**Needs:** The author's answers in the linked questions (architecture test, attribution, coverage waiver); a live run for the parked one.
