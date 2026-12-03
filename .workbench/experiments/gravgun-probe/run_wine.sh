#!/usr/bin/env bash
# gravgun-probe: start the Windows x86-64 GMod server under Wine with Wetsands, run a probe over RCON, keep its report.
# Usage: run_wine.sh GMOD_WIN_DIR SCRIPT COMMAND REPORT [MAP]
#   GMOD_WIN_DIR: steamcmd's app 4020, branch x86-64, +@sSteamCmdForcePlatformType windows, its garrysmod/
#   holding Wetsands' addons and lua/bin/gmsv_{foundation,nextbot2,nextsoldier}_win64.dll (NextBot2's binary
#   binds win64's server.dll alone, so base_nextbot2 runs on no Linux server).
set -euo pipefail
ds=${1:?usage: run_wine.sh GMOD_WIN_DIR SCRIPT COMMAND REPORT [MAP]}
script=${2:?script}
command=${3:?command}
report=${4:?report}
map=${5:-gm_flatgrass}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/results" "$ds/garrysmod/lua/autorun/server"
rm -f "$ds/garrysmod/lua/autorun/server/"gg_*.lua
cp "$here/$script" "$ds/garrysmod/lua/autorun/server/gg_$script"
rm -f "$ds/garrysmod/data/$report" "$ds/garrysmod/console.log"

# Wine aborts at start ("double free or corruption") when its runtime directory is missing
mkdir -p /run/user/0 && chmod 700 /run/user/0
export XDG_RUNTIME_DIR=/run/user/0 WINEPREFIX=${WINEPREFIX:-/root/.wine64} WINEARCH=win64 WINEDEBUG=-all
cd "$ds"
# -console needs a Windows console: from a pipe or a pty srcds exits ("CTextConsoleWin32::GetLine:
# !GetNumberOfConsoleInputEvents"), and without -console it waits at its Start Server dialog. wineconsole
# gives it one, on a virtual display.
xvfb-run -a /usr/lib/wine/wine64 wineconsole ./srcds_win64.exe -console -game garrysmod -insecure -nohltv \
	-condebug +ip 127.0.0.1 +rcon_password probe +sv_lan 1 +sv_hibernate_think 1 +maxplayers 4 \
	+gamemode wetsands +map "$map" </dev/null >"$here/results/srcds_wine.out" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; pkill -f srcds_win64 || true; /usr/lib/wine/wineserver -k 2>/dev/null || true' EXIT

rcon () { python3 -I "$here/rcon.py" probe "$@"; }
# no RCON until the map has loaded: connections made while it loads are taken for an HTTP probe of
# RCON and the address banned ("tried to get banned using the HTTP(S) request to RCON")
for _ in $(seq 1 180); do
	grep -q "AI war:" "$ds/garrysmod/console.log" 2>/dev/null && break
	sleep 1
done
sleep 3
# the command alone: sv_hibernate_think is set on the command line, and sent over RCON the Windows
# server drops the connection and bans the address as an HTTP probe of RCON
rcon "$command" >/dev/null
for _ in $(seq 1 120); do
	[ -f "$ds/garrysmod/data/$report" ] && break
	sleep 1
done
sleep 1
cp "$ds/garrysmod/data/$report" "$here/results/" 2>/dev/null || echo "no report: see results/"
cp "$ds/garrysmod/console.log" "$here/results/console_wine.log" 2>/dev/null || true
