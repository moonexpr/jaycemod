#!/usr/bin/env python3
"""Runs the experiment's legs on the dev server (instance 1, ctf_2fort) and keeps what each measured.

    run.py [--legs delegate engine_native] [--routes mid stairs door] [--repeat 3] [--instance 1]

Each run is one fresh bot player walking a route out of BLU's spawn by one follower (follow.lua),
one run at a time. A run's measurements go to results/<route>-<leg>-<n>.json and a line of them is
printed. The
server must be up, on this checkout, with the native module built from it (README.md).
"""
import argparse
import json
import os
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2]
RESULTS = HERE / "results"
LEGS = ("delegate", "engine_walker", "engine_lua", "engine_native")
ROUTES = ("mid", "stairs", "door", "hall_stairs", "hall_mid")
POLL_SECONDS = 2.0
RUN_LIMIT_SECONDS = 200.0


class ServerError(Exception):
    """The server refused, or answered what was not asked."""


@dataclass(frozen=True)
class Server:
    instance: int

    def _lua(self, *args: str) -> list:
        env = dict(os.environ, GMOD_PROJECT=str(PROJECT))
        env.setdefault("GMOD_GAMEMODE_DIR", str(PROJECT / "addons/sandcastle/gamemodes/wetsands"))
        done = subprocess.run(
            ["dt", "gmod/lua", "--instance", str(self.instance), *args],
            capture_output=True, text=True, env=env, check=False,
        )
        lines = done.stdout.splitlines()
        errors = [line for line in lines if line.startswith("ERROR")]
        if done.returncode != 0 or errors:
            raise ServerError((done.stdout + done.stderr).strip())
        return [line[3:] for line in lines if line.startswith("=> ")]

    def load(self, script: Path) -> None:
        self._lua("-f", str(script))

    def ask(self, code: str) -> str:
        answers = self._lua(code)
        if not answers:
            raise ServerError(f"no answer to: {code}")
        return answers[0]


def run_leg(server: Server, leg: str, route: str, count_lua: bool) -> dict:
    count = "true" if count_lua else "false"
    server.ask(f'return PathFollowerExperiment.StartRun ("{leg}", "{route}", {count})')
    deadline = time.monotonic() + RUN_LIMIT_SECONDS
    while server.ask(f'return PathFollowerExperiment.RunPhase ("{leg}")') != "done":
        if time.monotonic() > deadline:
            raise ServerError(f"{leg}: the run did not end")
        time.sleep(POLL_SECONDS)
    return json.loads(server.ask(f'return PathFollowerExperiment.RunReport ("{leg}")'))


def summary(result: dict) -> str:
    counts = result.get("counts") or {}
    asked = ", ".join(f"{name} {int(count)}" for name, count in sorted(counts.items()))
    keys = result.get("keys") or {}
    return (
        f"{result.get('route')} {result['leg']}: {result['ended']}, arrived={result.get('arrived')}, "
        f"{result.get('seconds', 0):.1f} s, {result.get('distanceLeft', 0):.0f} left, "
        f"stalls {result.get('stalls')} ({result.get('stalledSeconds', 0):.1f} s), "
        f"stuck events {result.get('stuckEvents')}, jumps {keys.get('jump')}, "
        f"follower {result.get('followerStatus')}, updates {result.get('updates')}, "
        f"fitted {result.get('fitted')}, ticks {result.get('ticks')}, "
        f"follower Lua calls {result.get('luaCalls')}, by engine {result.get('followedByEngine')}\n    {asked}"
    )


def next_number(stem: str) -> int:
    taken = [int(path.stem.rsplit("-", 1)[1]) for path in RESULTS.glob(f"{stem}-*.json")]
    return max(taken, default=0) + 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--legs", nargs="+", choices=LEGS, default=list(LEGS))
    parser.add_argument("--routes", nargs="+", choices=ROUTES, default=list(ROUTES))
    parser.add_argument("--repeat", type=int, default=1)
    parser.add_argument("--instance", type=int, default=1)
    parser.add_argument("--count-lua", action="store_true",
                        help="count the Lua calls into the followers' files (slows the run)")
    args = parser.parse_args()
    server = Server(args.instance)
    RESULTS.mkdir(exist_ok=True)
    server.load(HERE / "follow.lua")
    for _ in range(args.repeat):
        for route in args.routes:
            for leg in args.legs:
                result = run_leg(server, leg, route, args.count_lua)
                stem = f"{route}-{leg}"
                path = RESULTS / f"{stem}-{next_number(stem)}.json"
                path.write_text(json.dumps(result, indent=1, sort_keys=True) + "\n")
                print(summary(result), flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except ServerError as error:
        print(f"run.py: {error}", file=sys.stderr)
        sys.exit(1)
