#!/usr/bin/env bash
# Runs the gate on each map at 40 and 150 props for one seed, a fresh map a run: run_seed.sh SEED [MAP...]
set -euo pipefail
cd "$(dirname "$0")"
seed="$1"; shift
maps=("${@:-cp_dustbowl ctf_2fort gm_construct}")
read -ra maps <<< "${maps[*]}"
for map in "${maps[@]}"; do
	for props in 40 150; do
		echo "== $map seed $seed props $props"
		dt gmod/mcp change_map map="$map" after="mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0" > /dev/null
		dt gmod/mcp lua_wait condition="CurTime () > 25" timeout=120 > /dev/null
		dt gmod/lua "NAVGENPLUS_GATE_ARGS = { seed = $seed, props = $props, pairs = 200, cutPairs = 100, unblock = true }"
		dt gmod/lua -f bench.lua
		dt gmod/mcp lua_wait condition="NAVGENPLUS_GATE and NAVGENPLUS_GATE.status == \"done\"" every=5 timeout=600 \
			> /dev/null
		dt gmod/lua -f summary.lua
	done
done
docker cp sandcastle-srcds:/srv/root/garrysmod/data/navgenplus_gate/. results/
