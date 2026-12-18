#!/usr/bin/env python3
"""Compares the two followers of the AI war's bot players, leg by leg, from outside the war's hooks.

    compare.py --follow 0 1 1 0 --name clean             whole ticks, travel, the server's CPU
    compare.py --follow 0 1 --probe --name probed        and the war's time by hook and method

A leg is run.py's (8v8, `--settle` seconds, then `--seconds` watched). A clean leg wraps nothing:
follower.lua's FollowerWatch keeps each tick's length, how the bots travel and the binary's path
timers, and the server process's CPU time is read before and after (all of a tick's work, the
engine's own included, which no hook sees). A probed leg also opens the dev workbench's WarProbe
(`aiwar_tick_probe`) with every method wrapped: what the war's time goes to, inflated by the
wrappers, so its ticks and CPU are not for comparing. Each leg is written to
results/<name>-<n>-follow<v>.json and summed up in a line.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

from run import HERE, RESULTS, WINDOW_WAIT, WINDOW_WAITS, Leg, Server, end_war

SERVER_PORT = 27025
METHODS_KEPT = 60


def server_pid() -> int:
    """The server's own process: the Windows program, not what launched it."""
    listed = subprocess.run(
        ["pgrep", "-fl", f"srcds_win64.exe.*-port {SERVER_PORT}"], capture_output=True, text=True
    ).stdout.splitlines()
    found = [line.split()[0] for line in listed if line.split(None, 1)[1].startswith("C:\\")]
    if len(found) != 1:
        raise RuntimeError(f"expected one server on port {SERVER_PORT}, found {found}")
    return int(found[0])


def cpu_seconds(pid: int) -> float:
    """The process's CPU time so far, from ps ([[dd-]hh:]mm:ss.cc)."""
    text = subprocess.run(["ps", "-o", "cputime=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    days, _, clock = text.rpartition("-")
    seconds = 0.0
    for part in clock.split(":"):
        seconds = seconds * 60 + float(part)
    return seconds + (int(days) * 86400 if days else 0)


def closed(server: Server, watch: str) -> dict:
    """A watch's data once its window has closed: it closes by the game's clock, which may run behind."""
    for _ in range(WINDOW_WAITS):
        time.sleep(WINDOW_WAIT)
        data = json.loads(server.lua(f"return {watch}.Data ()"))
        if "error" not in data:
            return data
    raise RuntimeError(f"{watch}'s window never closed: {data['error']}")


def run_leg(server: Server, leg: Leg, probe: bool) -> dict:
    pid = server_pid()
    server.lua_file(HERE / "follower.lua")
    server.rcon(f"ns_bots_follow_engine {leg.follow}")
    server.lua("battle_brawlers.LoadDirector ()")
    server.rcon(f"ns_soldiers_actor bot; mp_aiwar_team_size {leg.team_size}; tf_bot_quota {leg.team_size * 2}")
    server.rcon("mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0")
    server.rcon("mp_aiwar_start")
    try:
        time.sleep(leg.settle)
        if probe:
            server.lua('return dev.probe ("aiwar_tick_probe")')
            print(server.lua(f"return WarProbe.Start ({leg.seconds})"), flush=True)
        print(server.lua(f"return FollowerWatch.Start ({leg.seconds})"), flush=True)
        cpu_before, wall_before = cpu_seconds(pid), time.monotonic()
        time.sleep(leg.seconds)
        cpu, wall = cpu_seconds(pid) - cpu_before, time.monotonic() - wall_before
        data = closed(server, "FollowerWatch")
        if probe:
            data["war"] = closed(server, "WarProbe")
            data["warSummary"] = server.lua("return WarProbe.Summary ()")
            data["warHooks"] = server.lua("return WarProbe.Hooks ()")
            data["warMethods"] = server.lua(f"return WarProbe.Methods ({METHODS_KEPT})")
    finally:
        end_war(server)
    data.update(follow=leg.follow, teamSize=leg.team_size, probed=probe, cpuMsPerSecond=cpu / wall * 1000)
    return data


def summary(data: dict) -> str:
    tick, travel, path = data["tick"], data["travel"], data.get("path") or {}
    spans = ", ".join(f"{name} {read['ms'] / data['elapsed']:.1f}" for name, read in sorted(path.items()))
    war = f", war {data['war']['war']['rate'] * 1000:.0f} ms/s" if "war" in data else ""
    return (
        f"follow {data['follow']}{' probed' if data['probed'] else ''}: cpu {data['cpuMsPerSecond']:.0f} ms/s{war}; "
        f"tick mean {tick['meanMs']:.2f} p50 {tick['p50Ms']:.2f} p95 {tick['p95Ms']:.2f} p99 {tick['p99Ms']:.1f} "
        f"worst {tick['worstMs']:.0f} ms, {tick['late']} late, {tick['long']} over 100; "
        f"travel {travel['groundSpeed']:.0f} u/s alive, moving {travel['movingShare'] * 100:.0f} % at "
        f"{travel['movingSpeed']:.0f} u/s, {travel['deaths']} deaths; path ms/s: {spans}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--follow", type=int, nargs="+", choices=(0, 1), required=True)
    parser.add_argument("--team-size", type=int, default=8)
    parser.add_argument("--settle", type=float, default=40)
    parser.add_argument("--seconds", type=float, default=150)
    parser.add_argument("--threshold-ms", type=float, default=100)
    parser.add_argument("--probe", action="store_true", help="open WarProbe too, every method wrapped")
    parser.add_argument("--name", default="compare")
    args = parser.parse_args()
    legs = [Leg.of(follow, args) for follow in args.follow]
    RESULTS.mkdir(exist_ok=True)
    server = Server()
    for number, leg in enumerate(legs, 1):
        data = run_leg(server, leg, args.probe)
        Path(RESULTS / f"{args.name}-{number}-follow{leg.follow}.json").write_text(json.dumps(data, indent=1))
        print(summary(data), flush=True)
        time.sleep(5)
    return 0


if __name__ == "__main__":
    sys.exit(main())
