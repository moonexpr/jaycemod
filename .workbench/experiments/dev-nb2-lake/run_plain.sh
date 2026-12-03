#!/usr/bin/env bash
# dev_nb2_lake on a plain NextBot2 server (nb2_plain) under Wine in Docker: assembles SERVER's
# addons from NextBot2's own files alone (foundation's Lua, lua/nextbot2, base_nextbot2,
# info_annotator, func_nav_prerequisite, action_registry, the response rules' engine; the dev workbench's test kit;
# NavGen+ for the mesh; no NextSoldier), installs gmsv_nextbot2_win64.dll, the gamemode, the map and the bench, runs the
# map for SECONDS (default 600), and prints data/nb2_plain_bench.txt.
#
#   run_plain.sh SERVER NEXTSOLDIER FOUNDATION [SECONDS]
# FRESH_NAV=1 removes the map's saved mesh first, so NavGen+ generates it (and its ladders) anew.
# BENCH_CASES="case_a case_b" runs those cases alone, in that order.
set -euo pipefail
server="$(cd "$1" && pwd)"; nextsoldier="$(cd "$2" && pwd)"; foundation="$(cd "$3" && pwd)"; seconds="${4:-600}"
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(cd "$here/../../.." && pwd)"
gmod="$server/garrysmod"
rm -rf "$gmod/addons/nb2_plain_"*
mkdir -p "$gmod/addons/nb2_plain_foundation/lua" "$gmod/addons/nb2_plain_nextbot2/lua/entities" \
	"$gmod/addons/nb2_plain_nextbot2/lua/includes/modules" "$gmod/addons/nb2_plain_kit/lua/entities" \
	"$gmod/addons/nb2_plain_bench/lua/autorun/server" "$gmod/addons/nb2_plain_navgenplus/lua" "$gmod/lua/bin" "$gmod/gamemodes" "$gmod/maps"
cp -r "$foundation/lua/foundation" "$gmod/addons/nb2_plain_foundation/lua/"
cp -r "$nextsoldier/lua/nextbot2" "$gmod/addons/nb2_plain_nextbot2/lua/"
cp -r "$nextsoldier/lua/entities/base_nextbot2" "$nextsoldier/lua/entities/info_annotator.lua" \
	"$nextsoldier/lua/entities/func_nav_prerequisite.lua" \
	"$gmod/addons/nb2_plain_nextbot2/lua/entities/"
cp "$nextsoldier/lua/includes/modules/action_registry.lua" "$nextsoldier/lua/includes/modules/responserules.lua" \
	"$nextsoldier/lua/includes/modules/responserules_script.lua" "$gmod/addons/nb2_plain_nextbot2/lua/includes/modules/"
# the response rules' engine is NextBot2's (a bot's speech); its scripts are NextSoldier's, not copied
mkdir -p "$gmod/addons/nb2_plain_nextbot2/lua/autorun/server"
cp "$nextsoldier/lua/autorun/server/responserules.lua" "$gmod/addons/nb2_plain_nextbot2/lua/autorun/server/"
cp "$repo/addons/sandcastle_dev/lua/entities/info_test_"*.lua "$repo/addons/sandcastle_dev/lua/entities/nb2_case_walker.lua" \
	"$gmod/addons/nb2_plain_kit/lua/entities/"
cp -r "$repo/addons/navgenplus/lua/navgenplus" "$gmod/addons/nb2_plain_navgenplus/lua/"
cp "$here/plain_bench.lua" "$gmod/addons/nb2_plain_bench/lua/autorun/server/"
rm -rf "$gmod/gamemodes/nb2_plain"; cp -r "$here/nb2_plain" "$gmod/gamemodes/"
cp "$nextsoldier/native/target/x86_64-pc-windows-msvc/release/nextbot2.dll" "$gmod/lua/bin/gmsv_nextbot2_win64.dll"
rm -f "$gmod/lua/bin/gmsv_nextsoldier_win64.dll"
cp "$here/results/dev_nb2_lake.bsp" "$gmod/maps/"
[ "${FRESH_NAV:-0}" = 1 ] && rm -f "$gmod/maps/dev_nb2_lake.nav"
rm -f "$gmod/data/nb2_plain_bench.txt" "$gmod/data/nb2_plain_cases.txt"
[ -n "${BENCH_CASES:-}" ] && echo "$BENCH_CASES" > "$gmod/data/nb2_plain_cases.txt"
# twice: the first run makes the nav mesh (the map reloads), the second runs the cases
for run in 1 2; do
	docker run --rm --network host -v "$server:/gmod" nextsoldier-srcds-wine bash -c \
		"timeout $seconds script -qfc 'wine srcds_console_win64.exe -console -game garrysmod +gamemode nb2_plain +map dev_nb2_lake +maxplayers 4 -nocrashdialog +sv_lan 1 +sv_hibernate_think 1 +sv_cheats 1' /dev/null" \
		> "$here/results/srcds_run$run.log" 2>&1 || true
	[ -f "$gmod/data/nb2_plain_bench.txt" ] && break
done
cat "$gmod/data/nb2_plain_bench.txt" 2>/dev/null || echo "no data/nb2_plain_bench.txt: the bench never ran"
