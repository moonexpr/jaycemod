#!/bin/sh
# Check groups of the test suites (tests/suites.lua, one group a major
# system): compile the groups' Lua files with LuaJIT, then run their tests
# under LuaJIT and again with the native twins (WS_NATIVE=1), and print the
# summed totals and how many contracted functions the type witness saw
# called (tests/witness.lua); nonzero if any file fails to compile or any
# test fails.
#
#   check_lua.sh GROUP...    the named groups
#   check_lua.sh --changed   the groups the changes touch (uncommitted,
#                            untracked, and committed since the upstream)
#   check_lua.sh --list      the groups
#   check_lua.sh all         every group (the operator's: an agent's hook
#                            refuses it unless the operator asks)
cd "$(dirname "$0")/../../.." || exit 2
SUITES=".workbench/bin/check/suites.lua"
usage() {
	echo "usage: check_lua.sh GROUP... | --changed | --list | all" >&2
	echo "the groups:" >&2
	luajit "$SUITES" list >&2
	exit 2
}
[ $# -gt 0 ] || usage
case "$1" in
--list) luajit "$SUITES" list; exit 0 ;;
--changed)
	groups=$(luajit "$SUITES" changed) || exit 2
	if [ -z "$groups" ]; then
		echo "no group claims the changed files: nothing to check (name a group to run one)"
		exit 0
	fi
	;;
all) groups=$(luajit "$SUITES" list | awk '{ print $1 }') ;;
-*) usage ;;
*) groups="$*" ;;
esac
# shellcheck disable=SC2086 # the groups are words
files=$(luajit "$SUITES" files $groups) || exit 2
# shellcheck disable=SC2086
tests=$(luajit "$SUITES" tests $groups) || exit 2
echo "groups: $(echo $groups)"
status=0
# the type witness (tests/witness.lua): the calls of NextSoldier's contracted reference sections,
# written by its reference_tool.py for this run alone, which the harness holds every call into them to
witness=$(mktemp) || exit 2
trap 'rm -f "$witness"' EXIT
contracted=$(python3 addons/nextsoldier/.workbench/bin/reference_tool.py --witness "$witness") || status=1
export WS_WITNESS="$witness"
count=0
for f in $files; do
	count=$((count + 1))
	luajit -b "$f" /dev/null || status=1
done
echo "compiled $count files"
# the native modules the tests check against their Lua oracles (T.native)
(cd addons/foundation/native && cargo build --release --quiet) || status=1
(cd addons/nextsoldier/native && cargo build --release --workspace --quiet) || status=1
# shellcheck disable=SC2086
out=$(.workbench/bin/check/run_lua_tests.sh $tests 2>&1) || status=1
echo "$out" | grep -E '^FAIL'
# a test file without its summary (it died, or never called T.finish) is missing from the totals: name it
echo "$out" | awk '/^== / { if (file && !summed) print "NO SUMMARY " file; file = substr($0, 4); summed = 0 } / passed, / { summed = 1 } END { if (file && !summed) print "NO SUMMARY " file }'
echo "$out" | awk '/passed/ { p += $1; f += $3 } END { print "TOTAL " p " passed, " f " failed" }'
# each function the witness saw called, in either pass, once
echo "$out" | awk -v of="$(echo "$contracted" | awk '{ print $(NF - 1) }')" '/^WITNESS / { if (!($2 in seen)) { seen[$2] = 1; n++ } }
	END { print "WITNESSED " n + 0 " functions of the " of " contracted" }'
exit $status
