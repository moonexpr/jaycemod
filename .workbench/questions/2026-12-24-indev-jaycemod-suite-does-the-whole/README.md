# indev-jaycemod-suite: does the whole suite (check_lua.sh all, both passes) pass on fd8acfd with the submodules at their pins?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-suite-does-the-whole`

## What would answer it

The operator's run of check_lua.sh all on fd8acfd, its TOTAL line and any FAIL lines.

## Seats

- author: empty

## Evidence

1. ran `git show -s --format='%h %ad%n%B' --date=short bc6914b; echo 'pins differing between bc6914b and fd8acfd:'; git diff bc6914b origin/indev --stat -- addons | tail -3; echo 'code changed after bc6914b:'; git diff --name-only bc6914b origin/indev | grep -v -E '^(docs|\.workbench/questions)/' | head; cat .workbench/questions/2026-12-24-indev-jaycemod-is-origin-indev-fd8acfd/evidence/03-run.txt | head -5; cat .workbench/questions/2026-12-24-indev-jaycemod-is-origin-indev-fd8acfd/evidence/09-run.txt | head -8`, exit 0: `evidence/01-run.txt`

## Waiting on

author: The only whole-suite result is bc6914b's commit message (12,657 passed, 10 failed, all server_luadev_test without the gmod plugin); no run is recorded, and an agent is refused check_lua.sh all. I ran three groups of eleven on fd8acfd with both native modules built at the pins: tooling 284, navgenplus 162, vfs 33, each 0 failed in both passes. Please run CHECK_LUA_ALL=1 .workbench/bin/check/check_lua.sh all on indev with the gmod plugin present, or authorise an agent to, and say whether its totals gate the merge.
