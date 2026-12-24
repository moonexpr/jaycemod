#!/bin/sh
# Runs one test group of the composed indev tree (jaycemod fd8acfd + foundation f6d204e + wartactics c475c1a
# + nextsoldier b8b022b + sandcastle 6513b7e + cstrike_weapons 5c81684) in both passes; prints failures and totals.
C=/tmp/claude-0/s/013360677536/scratchpad/fw-arch-foundation-wartactics/jaycemod
cd "$C" || exit 2
out=$(.workbench/bin/check/run_lua_tests.sh $(luajit .workbench/bin/check/suites.lua tests "$1") 2>&1); status=$?
echo "group $1: run_lua_tests.sh exit $status; test files run (Lua + native passes): $(echo "$out" | grep -cE '^== ')"
echo "$out" | grep -E '^FAIL|^luajit:' | cut -c1-300
echo "$out" | awk '/passed, [0-9]+ failed/{p+=$1; f+=$3} END{print "passed",p,"failed",f}'
exit $status
