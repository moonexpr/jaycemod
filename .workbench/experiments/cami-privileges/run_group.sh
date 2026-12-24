#!/bin/sh
# Runs check_lua.sh on one group of the composed tree (compose.sh), both passes; keeps the whole output as
# results/<LABEL>-<GROUP>.log and prints the failures, the files that did not compile and the totals.
SCRATCH=${SCRATCH:-/tmp/claude-0/s/013360677536/scratchpad}
C=$SCRATCH/cami/jm
HERE=$(cd "$(dirname "$0")" && pwd)
group=$1
label=${2:-run}
[ -n "$group" ] || { echo "usage: run_group.sh GROUP [LABEL]" >&2; exit 2; }
log="$HERE/results/$label-$group.log"
"$C/.workbench/bin/check/check_lua.sh" "$group" > "$log" 2>&1
status=$?
echo "group $group ($label): check_lua.sh exit $status"
grep -E '^FAIL|^NO SUMMARY|^luajit:|^TOTAL|^compiled' "$log" | cut -c1-260
exit $status
