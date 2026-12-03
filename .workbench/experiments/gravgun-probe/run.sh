#!/usr/bin/env bash
# gravgun-probe: start a plain GMod dedicated server, run gg_probe, keep its report in results/.
# Usage: run.sh GMOD_DS_DIR   (a steamcmd install of app 4020)
set -euo pipefail
ds=${1:?usage: run.sh GMOD_DS_DIR}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/results" "$ds/garrysmod/lua/autorun/server"
cp "$here/probe.lua" "$ds/garrysmod/lua/autorun/server/gg_probe.lua"
rm -f "$ds/garrysmod/data/ggprobe.json" "$ds/garrysmod/console.log"

fifo=$(mktemp -u)
mkfifo "$fifo"
cd "$ds"
./srcds_run -game garrysmod -norestart -condebug +maxplayers 4 +sv_lan 1 +map gm_flatgrass <"$fifo" \
	>"$here/results/srcds.out" 2>&1 &
pid=$!
exec 3>"$fifo"

log="$ds/garrysmod/console.log"
for _ in $(seq 1 180); do
	grep -qs "gm_flatgrass" "$log" && grep -qs -i "VAC secure\|Connection to Steam servers\|activated" "$log" && break
	sleep 1
done
sleep 5
echo "gg_probe" >&3
for _ in $(seq 1 60); do
	grep -qs "\[gg_probe\] done" "$log" && break
	sleep 1
done
echo "quit" >&3
exec 3>&-
wait "$pid" || true
rm -f "$fifo"
cp "$ds/garrysmod/data/ggprobe.json" "$here/results/" 2>/dev/null || echo "no report: see results/srcds.out"
cp "$log" "$here/results/console.log" 2>/dev/null || true
