#!/usr/bin/env bash
# gravgun-probe: start a plain GMod dedicated server, run gg_probe over RCON, keep its report in results/.
# Usage: run.sh GMOD_DS_DIR [SCRIPT COMMAND REPORT]   (GMOD_DS_DIR: a steamcmd install of app 4020)
#   default: probe.lua gg_probe ggprobe.json; the shadow probe: shadow_probe.lua gg_shadow_probe ggshadow.json
set -euo pipefail
ds=${1:?usage: run.sh GMOD_DS_DIR [SCRIPT COMMAND REPORT]}
script=${2:-probe.lua}
command=${3:-gg_probe}
report=${4:-ggprobe.json}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/results" "$ds/garrysmod/lua/autorun/server"
rm -f "$ds/garrysmod/lua/autorun/server/"gg_*.lua
cp "$here/$script" "$ds/garrysmod/lua/autorun/server/gg_$script"
rm -f "$ds/garrysmod/data/$report" "$ds/garrysmod/console.log"

cd "$ds"
export LD_LIBRARY_PATH=".:bin:${LD_LIBRARY_PATH:-}"
# -insecure: no VAC; the server runs offline, as a Steam login is not needed for the probe
./srcds_linux -game garrysmod -insecure -nohltv -condebug +ip 127.0.0.1 +rcon_password probe \
	+sv_lan 1 +sv_hibernate_think 1 +maxplayers 4 +map gm_flatgrass </dev/null >"$here/results/srcds.out" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT

rcon () { python3 -I "$here/rcon.py" probe "$@"; }
for _ in $(seq 1 60); do
	rcon status >/dev/null 2>&1 && break
	sleep 1
done
rcon "sv_hibernate_think 1" "$command"
for _ in $(seq 1 90); do
	[ -f "$ds/garrysmod/data/$report" ] && break
	sleep 1
done
sleep 1
cp "$ds/garrysmod/data/$report" "$here/results/" 2>/dev/null || echo "no report: see results/"
cp "$ds/garrysmod/console.log" "$here/results/console.log" 2>/dev/null || true
