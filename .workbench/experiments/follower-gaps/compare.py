#!/usr/bin/env python3
"""Sets the route sweep's legs side by side, a route a line, and names the gaps.

    compare.py results/sweep-*.json [--slower 1.25] [--all]

Each route's legs by follower (0 Lua's path delegate, 1 the engine's PathFollower), every run of
it: how it ended and in how long, its stalls. A gap is a route where the engine's follower failed
in a run where Lua's arrived in all of its, or took `--slower` times Lua's slowest. The totals
come last. `--all` lists every route, not only the gaps and the losses.
"""

from __future__ import annotations

import argparse
import json
import sys
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class RouteRuns:
    route: int
    lua: tuple[dict, ...]
    engine: tuple[dict, ...]

    @property
    def description(self) -> str:
        leg = (self.lua or self.engine)[0]
        return f"{leg['fromArea']}->{leg['toArea']} ({leg['range']} u)"

    def judge_gap(self, slower: float) -> str | None:
        """Why the engine's follower is behind on this route, or None."""
        if not self.lua or not self.engine:
            return None
        lua_always = all(leg["arrived"] for leg in self.lua)
        engine_failed = [leg for leg in self.engine if not leg["arrived"]]
        if lua_always and engine_failed:
            return f"engine {engine_failed[0]['ended']} in {len(engine_failed)} of {len(self.engine)}"
        if lua_always and not engine_failed:
            slowest = max(leg["seconds"] for leg in self.lua)
            worst = max(leg["seconds"] for leg in self.engine)
            if worst > slowest * slower and worst - slowest > 2:
                return f"engine {worst:.1f} s against {slowest:.1f} s"
        return None

    def judge_loss(self) -> str | None:
        """Why Lua's follower is behind on this route, or None."""
        if not self.lua or not self.engine:
            return None
        failed = [leg for leg in self.lua if not leg["arrived"]]
        if failed and all(leg["arrived"] for leg in self.engine):
            return f"lua {failed[0]['ended']} in {len(failed)} of {len(self.lua)}"
        return None


def describe_legs(legs: tuple[dict, ...]) -> str:
    return ", ".join(
        f"{leg['seconds']:.1f}" + ("" if leg["arrived"] else f" {leg['ended']} {leg['left']} u left")
        + (f" [{leg['stalls']} stalls {leg['stalledSeconds']:.1f} s]" if leg["stalls"] else "")
        for leg in legs
    )


def load_routes(paths: list[Path]) -> list[RouteRuns]:
    by_route: dict[int, dict[int, list[dict]]] = defaultdict(lambda: {0: [], 1: []})
    for path in paths:
        data = json.loads(path.read_text())
        for leg in data["legs"]:
            by_route[leg["route"]][data["follow"]].append(leg)
    return [RouteRuns(route, tuple(runs[0]), tuple(runs[1])) for route, runs in sorted(by_route.items())]


def total_legs(name: str, legs: list[dict]) -> str:
    arrived = [leg for leg in legs if leg["arrived"]]
    ended: dict[str, int] = defaultdict(int)
    for leg in legs:
        ended[leg["ended"]] += 1
    return (
        f"{name}: {len(legs)} legs, {dict(ended)}; stalls {sum(leg['stalls'] for leg in legs)} "
        f"({sum(leg['stalledSeconds'] for leg in legs):.0f} s), walks stalled "
        f"{sum(leg['walkStalled'] for leg in legs)}, routes failed {sum(leg['routeFailed'] for leg in legs)}, "
        f"jumps {sum(leg['jumps'] for leg in legs)}, {sum(leg['seconds'] for leg in arrived):.0f} s over the arrived"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("results", type=Path, nargs="+")
    parser.add_argument("--slower", type=float, default=1.25)
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()
    routes = load_routes(args.results)
    gaps = 0
    both: list[tuple[float, float]] = []
    for runs in routes:
        gap, loss = runs.judge_gap(args.slower), runs.judge_loss()
        gaps += gap is not None
        if all(leg["arrived"] for leg in runs.lua + runs.engine) and runs.lua and runs.engine:
            both.append((
                sum(leg["seconds"] for leg in runs.lua) / len(runs.lua),
                sum(leg["seconds"] for leg in runs.engine) / len(runs.engine),
            ))
        if gap or loss or args.all:
            print(f"route {runs.route} {runs.description}: {'GAP ' + gap if gap else loss or ''}")
            print(f"    lua    {describe_legs(runs.lua)}")
            print(f"    engine {describe_legs(runs.engine)}")
    print(total_legs("lua", [leg for runs in routes for leg in runs.lua]))
    print(total_legs("engine", [leg for runs in routes for leg in runs.engine]))
    if both:
        print(
            f"{len(both)} routes arrived at by both every run: lua {sum(a for a, _ in both):.0f} s, "
            f"engine {sum(b for _, b in both):.0f} s at the mean of each route's runs"
        )
    print(f"{gaps} gaps over {len(routes)} routes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
