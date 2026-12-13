#!/bin/sh
# Bisect the six rounds failures: at each jaycemod commit that touched the three
# tests, the harness or a submodule pointer, run the tests under LuaJIT with the
# submodules at that commit's pointers, and print each failing test's name.
#   bisect.sh [SINCE]    SINCE defaults to d22c95b^ (the tests' 11-11 rewrite)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
since=${1:-d22c95b^}
tree="$here/results/tree"
out="$here/results/bisect.txt"
tests="tests/player_classes_test.lua tests/player_spectator_test.lua tests/teams_controller_test.lua"
mkdir -p "$here/results"
[ -d "$tree" ] || git -C "$repo" worktree add -q --detach "$tree" "$since"
# each submodule a local clone of the main checkout's, moved to each commit's pointer
for s in $(git -C "$repo" config -f .gitmodules --get-regexp path | awk '{ print $2 }'); do
	[ -d "$tree/$s/.git" ] || { rm -rf "${tree:?}/$s"; git clone -q --no-checkout "$repo/$s" "$tree/$s"; }
done
: > "$out"
for c in $(git -C "$repo" rev-list --reverse "$since"..main -- $tests tests/harness.lua addons/); do
	git -C "$tree" checkout -q --force "$c"
	git -C "$tree" ls-tree "$c" addons/ | awk '$1 == "160000" { print $3, $4 }' | while read -r sha path; do
		git -C "$tree/$path" checkout -q --force "$sha" 2>/dev/null || echo "missing $path $sha" >&2
	done
	echo "== $(git -C "$repo" log -1 --format='%h %ad %s' --date=format:%m-%dT%H:%M "$c") [sandcastle $(git -C "$tree" rev-parse --short "$c:addons/sandcastle" 2>/dev/null || echo -)]" >> "$out"
	for t in $tests; do
		[ -f "$tree/$t" ] || continue
		(cd "$tree" && luajit "$t" 2>&1) | sed -n 's/^FAIL /  FAIL /p; s/^luajit: /  DIED /p' | cut -c1-200 >> "$out" || true
	done
done
echo "$out"
