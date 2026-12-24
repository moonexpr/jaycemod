# indev-jaycemod-suites: does tests/suites.lua on indev assign every test to one group and claim every source file?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-suites-does-tests-suites`

## What would answer it

tests/suites_test.lua run on indev's tree with every submodule at its pin.

## Evidence

1. ran `cd /tmp/claude-0/s/013360677536/scratchpad/jm-composite && luajit tests/suites_test.lua 2>&1 | tail -3; ls tests/*_test.lua | wc -l; luajit .workbench/bin/check/suites.lua list`, exit 0: `evidence/01-run.txt`

## Verdict

Yes: suites_test passes 7 of 7 on a tree assembled from origin/indev fd8acfd with all eight submodules exported at their pins (514 tests, each in one group; no unclaimed .lua or .rs; every claimed path names something).

Cites evidence 1.
