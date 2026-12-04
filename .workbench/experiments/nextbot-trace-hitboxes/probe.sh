#!/usr/bin/env bash
# The live probe of nextbot-trace-hitboxes: loads probe.lua, spawns the targets on gm_construct's
# open ground, places the bot player once it has spawned, waits for all to settle, and prints
# TP.Report (both masks). Usage: probe.sh [SOLID SHOT]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
masks=${*:-SOLID SHOT}
list=$(printf '"%s", ' $masks)
dt gmod/mcp rcon command='mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0' >/dev/null
dt gmod/mcp lua_run code="$(cat "$here/probe.lua")
return TP.Spawn (Vector (640, 512, -100))" | grep '^=>'
sleep 4
dt gmod/mcp lua_run code='return TP.PlaceBot ()' | grep '^=>'
sleep 3
dt gmod/mcp lua_run code="return TP.Report ({ ${list%, } })" | sed -n '/^=>/,/^\[instance/p'
