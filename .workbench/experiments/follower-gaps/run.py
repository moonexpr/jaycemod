#!/usr/bin/env python3
"""Runs the follower-gaps experiment's legs on the dev server (instance 1, already up on its map).

    run.py tour --follow 0 1 --seed 7 --routes 64 --name sweep     the route sweep, a leg a follower
    run.py war --follow 0 1 1 0 --seconds 150 --name war           a watched 8v8 war a follower

Each leg starts a war of bot players at 8v8 with `ns_bots_follow_engine` as given, and ends it:
the server is left idle with the switch at its default. A leg is written to
results/<name>-<n>-follow<v>.json.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "long-ticks"))

from run import Server, end_war  # noqa: E402  (the long-ticks experiment's server and war's end)

FOLLOW_DEFAULT = 1

RESULTS = HERE / "results"
TEAM_SIZE = 8
REPORT_CHUNK = 6
POLL_SECONDS = 5


@dataclass(frozen=True)
class WarLeg:
    follow: int
    settle: float


def end_leg(server: Server) -> None:
    """The war ended, its bots gone, the switch back at its default (long-ticks' end leaves it at 0)."""
    end_war(server)
    server.rcon(f"ns_bots_follow_engine {FOLLOW_DEFAULT}")


def start_war(server: Server, leg: WarLeg) -> None:
    server.rcon(f"ns_bots_follow_engine {leg.follow}")
    server.lua("war_director.LoadDirector ()")
    server.rcon(f"ns_soldiers_actor bot; mp_aiwar_team_size {TEAM_SIZE}; tf_bot_quota {TEAM_SIZE * 2}")
    server.rcon("mp_timelimit 0; mp_winlimit 0; mp_maxrounds 0")
    server.rcon("mp_aiwar_start")
    time.sleep(leg.settle)


def run_tour(server: Server, leg: WarLeg, seed: int, routes: int) -> dict:
    start_war(server, leg)
    try:
        server.lua_file(HERE / "tour.lua")
        print(server.lua(f"return FollowerTour.Start ({seed}, {routes})"), flush=True)
        while server.lua("return FollowerTour.Phase ()").strip() == "touring":
            time.sleep(POLL_SECONDS)
        count = int(float(server.lua("return FollowerTour.Count ()")))
        legs: list[dict] = []
        for first in range(1, count + 1, REPORT_CHUNK):
            legs.extend(json.loads(server.lua(f"return FollowerTour.Report ({first}, {first + REPORT_CHUNK - 1})")))
    finally:
        server.lua("if FollowerTour then FollowerTour.Stop () end")
        end_leg(server)
    return {"follow": leg.follow, "seed": seed, "legs": legs}


def run_war(server: Server, leg: WarLeg, seconds: float) -> dict:
    start_war(server, leg)
    try:
        server.lua_file(HERE / "war_watch.lua")
        server.lua_file(HERE.parent / "long-ticks" / "follower.lua")
        print(server.lua(f"return WarWatch.Start ({seconds})"), flush=True)
        server.lua(f"return FollowerWatch.Start ({seconds})")
        time.sleep(seconds + 3)
        data = read_window(server, "WarWatch")
        data["ticks"] = read_window(server, "FollowerWatch")
    finally:
        server.lua("if WarWatch then WarWatch.Stop () end")
        end_leg(server)
    return data


def read_window(server: Server, watch: str) -> dict:
    for _ in range(12):
        data = json.loads(server.lua(f"return {watch}.Data ()"))
        if "error" not in data:
            return data
        time.sleep(POLL_SECONDS)
    raise RuntimeError(f"{watch}'s window never closed")


def summarize_tour(data: dict) -> str:
    legs = data["legs"]
    arrived = [leg for leg in legs if leg["arrived"]]
    ended: dict[str, int] = {}
    for leg in legs:
        ended[leg["ended"]] = ended.get(leg["ended"], 0) + 1
    return (
        f"follow {data['follow']}: {len(legs)} legs, {ended}, "
        f"{sum(leg['seconds'] for leg in arrived):.0f} s over the arrived, "
        f"{sum(leg['stalls'] for leg in legs)} stalls, {sum(leg['walkStalled'] for leg in legs)} walks stalled"
    )


def summarize_war(data: dict) -> str:
    counts = data["counts"]
    causes: dict[str, int] = {}
    for death in data["deaths"]:
        causes[death["by"]] = causes.get(death["by"], 0) + 1
    tick, travel = data["ticks"]["tick"], data["ticks"]["travel"]
    return (
        f"follow {data['follow']}: {len(data['recoveries'])} recoveries, {data['walkStalled']} walks stalled, "
        f"{data['routeFailed']} routes failed, {len(data['spells'])} stuck spells "
        f"({sum(spell['seconds'] for spell in data['spells']):.0f} s), deaths {causes}, "
        f"enlisted {min(c['enlisted'] for c in counts)}..{max(c['enlisted'] for c in counts)}, "
        f"moving {travel['movingShare'] * 100:.0f} % at {travel['movingSpeed']:.0f} u/s, "
        f"tick p99 {tick['p99Ms']:.1f} worst {tick['worstMs']:.0f} ms"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("kind", choices=("tour", "war"))
    parser.add_argument("--follow", type=int, nargs="+", choices=(0, 1), required=True)
    parser.add_argument("--settle", type=float, default=40)
    parser.add_argument("--seconds", type=float, default=150)
    parser.add_argument("--seed", type=int, default=7)
    parser.add_argument("--routes", type=int, default=64)
    parser.add_argument("--name", default="leg")
    args = parser.parse_args()
    RESULTS.mkdir(exist_ok=True)
    server = Server()
    for number, follow in enumerate(args.follow, 1):
        leg = WarLeg(follow, args.settle)
        if args.kind == "tour":
            data = run_tour(server, leg, args.seed, args.routes)
            line = summarize_tour(data)
        else:
            data = run_war(server, leg, args.seconds)
            line = summarize_war(data)
        (RESULTS / f"{args.name}-{number}-follow{follow}.json").write_text(json.dumps(data, indent=1))
        print(line, flush=True)
        time.sleep(5)
    return 0


if __name__ == "__main__":
    sys.exit(main())
