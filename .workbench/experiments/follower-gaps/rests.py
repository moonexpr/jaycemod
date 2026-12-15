#!/usr/bin/env python3
"""Where the bots of given routes stood still, from the sweep's tracks.

    rests.py results/sweep-*.json --routes 3 8 63

A rest: two seconds or more within 24 units, from a leg's track (a point every half second).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

SAMPLE_SECONDS = 0.5
REST_REACH = 24
REST_SAMPLES = 4


def find_rests(track: list[dict]) -> list[tuple[int, int, int, float]]:
    rests, first = [], 0
    while first < len(track):
        last = first
        while last + 1 < len(track) and (
            abs(track[last + 1]["x"] - track[first]["x"]) + abs(track[last + 1]["y"] - track[first]["y"]) < REST_REACH
        ):
            last += 1
        if last - first >= REST_SAMPLES:
            at = track[first]
            rests.append((at["x"], at["y"], at["z"], (last - first) * SAMPLE_SECONDS))
        first = last + 1
    return rests


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("results", type=Path, nargs="+")
    parser.add_argument("--routes", type=int, nargs="+", required=True)
    parser.add_argument("--track", action="store_true", help="print each leg's whole track")
    args = parser.parse_args()
    for path in args.results:
        data = json.loads(path.read_text())
        for leg in data["legs"]:
            if leg["route"] not in args.routes:
                continue
            start, goal = leg["from"], leg["to"]
            print(
                f"{path.name} route {leg['route']} follow {data['follow']}: {leg['ended']} {leg['seconds']:.1f} s, "
                f"({start['x']} {start['y']} {start['z']}) to ({goal['x']} {goal['y']} {goal['z']}), "
                f"routed after {leg.get('routedAfter')}, stalled walks {leg['walkStalled']}, routes failed "
                f"{leg['routeFailed']}, jumps {leg['jumps']}, fought {leg['fought']:.1f} s, rests {find_rests(leg['track'])}"
            )
            if args.track:
                print("   ", " ".join(f"{p['x']},{p['y']},{p['z']}" for p in leg["track"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
