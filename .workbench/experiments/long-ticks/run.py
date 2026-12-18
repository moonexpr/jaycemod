#!/usr/bin/env python3
"""Runs legs of an AI war of bot players on the dev server and keeps each leg's long ticks.

    run.py --follow 0 1 1 0 --seconds 150 --name baseline
    run.py --follow 1 --team-size 12 --seconds 180 --name stress

A leg: the war started at `--team-size` a side with `ns_bots_follow_engine` as given, left
`--settle` seconds (0: watched from before its start, the hooks it adds as it starts unwrapped),
watched `--seconds` by catch.lua's LongTicks, then ended and its bots kicked. Each leg's window is
written to results/<name>-<n>-follow<v>.json and summed up in a line. The server is instance 1, already up on its map; it is left idle with the switch at 0.
`--lua FILE` runs a chunk before each leg's window (a counter's source, a trial's setting).
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
RESULTS = HERE / "results"
MOST_BOTS = 24
MOST_STRESS_SECONDS = 180
FOLLOW_DEFAULT = 1  # ns_bots_follow_engine as sandcastle_defaults.cfg has it: what a leg leaves behind
WINDOW_WAIT, WINDOW_WAITS = 5, 12


@dataclass(frozen=True)
class Leg:
    follow: int
    team_size: int
    settle: float
    seconds: float
    threshold_ms: float

    @classmethod
    def of(cls, follow: int, args: argparse.Namespace) -> "Leg":
        if args.team_size * 2 > MOST_BOTS:
            raise SystemExit(f"never more than {MOST_BOTS} bots")
        if args.team_size > 8 and args.seconds > MOST_STRESS_SECONDS:
            raise SystemExit(f"a run over 8v8 is held to {MOST_STRESS_SECONDS} s")
        return cls(follow, args.team_size, args.settle, args.seconds, args.threshold_ms)


@dataclass(frozen=True)
class Server:
    """A dev server, through the gmod plugin's tools."""
    instance: int = 1

    def _run(self, *command: str, timeout: float = 60) -> str:
        done = subprocess.run(["dt", command[0], "--instance", str(self.instance), *command[1:]], capture_output=True, text=True, timeout=timeout, cwd=HERE)
        if done.returncode != 0:
            raise RuntimeError(f"dt {' '.join(command)[:120]}: {done.stdout}{done.stderr}")
        return done.stdout

    def lua(self, code: str) -> str:
        # luadev's own word on the chunk comes back too where its console does (the Linux server's)
        lines = [line for line in self._run("gmod/lua", "--timeout", "30", code).splitlines()
                 if line != "server_lua running on server"]
        return "\n".join(line[3:] if line.startswith("=> ") else line for line in lines)

    def lua_file(self, path: Path) -> str:
        return self._run("gmod/lua", "--timeout", "30", "-f", str(path))

    def rcon(self, command: str) -> str:
        return self._run("gmod/rcon", command)


def end_war(server: Server) -> None:
    server.rcon("mp_aiwar_end")
    server.rcon("tf_bot_quota 0")
    server.lua("for _, bot in ipairs (player.GetBots ()) do bot:Kick ('leg over') end")
    # back to its default (sandcastle_defaults.cfg: the engine's follower), not the leg's
    server.rcon(f"ns_bots_follow_engine {FOLLOW_DEFAULT}")
    server.lua("if nextbot2.engine.FreePathClocks then nextbot2.engine.FreePathClocks (false) end")


def window(server: Server) -> dict:
    """The window's data once it has closed: it closes by the game's clock, which long ticks hold back."""
    for _ in range(WINDOW_WAITS):
        data = json.loads(server.lua("return LongTicks.Data ()"))
        if "error" not in data:
            return data
        time.sleep(WINDOW_WAIT)
    raise RuntimeError(f"the window never closed: {data['error']}")


def run_leg(server: Server, leg: Leg, before: Path | None) -> dict:
    server.lua_file(HERE / "catch.lua")
    server.rcon(f"ns_bots_follow_engine {leg.follow}")
    server.lua("battle_brawlers.LoadDirector ()")
    server.rcon(f"ns_soldiers_actor bot; mp_aiwar_team_size {leg.team_size}; tf_bot_quota {leg.team_size * 2}")
    server.rcon("mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0")
    watch = f"return LongTicks.Start ({leg.seconds}, {leg.threshold_ms / 1000})"
    if before:
        server.lua_file(before)
    if leg.settle == 0:
        print(server.lua(watch), flush=True)
    server.rcon("mp_aiwar_start")
    try:
        if leg.settle > 0:
            time.sleep(leg.settle)
            print(server.lua(watch), flush=True)
        time.sleep(leg.seconds + 3)
        data = window(server)
        data["bots"] = int(float(server.lua("return #player.GetBots ()")))
    finally:
        end_war(server)
    data["follow"], data["teamSize"] = leg.follow, leg.team_size
    return data


def summary(data: dict) -> str:
    longs = sorted(data.get("long", []), key=lambda record: -record["ms"])
    worst = ", ".join(f"{record['ms']:.0f} (lua {record['luaMs']:.0f})" for record in longs[:5])
    return (
        f"follow {data['follow']}, {data['teamSize']}v{data['teamSize']}: {data['ticks']} ticks in "
        f"{data['elapsed']:.0f} s, worst {data['worstMs']:.0f} ms, p99 {data['p99Ms']:.1f} ms, "
        f"{data['over']} over {data['thresholdMs']:.0f} ms: {worst}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--follow", type=int, nargs="+", choices=(0, 1), required=True)
    parser.add_argument("--team-size", type=int, default=8)
    parser.add_argument("--settle", type=float, default=40)
    parser.add_argument("--seconds", type=float, default=150)
    parser.add_argument("--threshold-ms", type=float, default=100)
    parser.add_argument("--name", default="leg")
    parser.add_argument("--lua", type=Path, help="a chunk run before each leg's window")
    args = parser.parse_args()
    legs = [Leg.of(follow, args) for follow in args.follow]
    RESULTS.mkdir(exist_ok=True)
    server = Server()
    for number, leg in enumerate(legs, 1):
        data = run_leg(server, leg, args.lua.resolve() if args.lua else None)
        (RESULTS / f"{args.name}-{number}-follow{leg.follow}.json").write_text(json.dumps(data, indent=1))
        print(summary(data), flush=True)
        time.sleep(5)
    return 0


if __name__ == "__main__":
    sys.exit(main())
