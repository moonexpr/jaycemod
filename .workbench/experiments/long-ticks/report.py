#!/usr/bin/env python3
"""Prints the long ticks run.py kept: report.py results/baseline-*.json [--detail N] [--lines] [--totals N]

A line a leg (its worst tick, how many ran over the threshold), then each of its N longest
ticks: Lua's hooks by time, the longest stretches between hooks, the binary's entries called
from Lua, and the binary's own path timers where counters.lua read them.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def leg_line(name: str, data: dict) -> str:
    return (
        f"{name}: follow {data['follow']}, {data['teamSize']}v{data['teamSize']}, {data['ticks']} ticks, "
        f"worst {data['worstMs']:.0f} ms, p99 {data['p99Ms']:.1f} ms, {data['over']} over {data['thresholdMs']:.0f} ms"
    )


def tick_lines(record: dict) -> list[str]:
    lines = [
        f"  {record['ms']:.0f} ms at {record['at']:.0f} s: lua {record['luaMs']:.0f} ms in {record['calls']} calls, "
        f"heap {record['heapBefore'] / 1024:.1f} -> {record['heapAfter'] / 1024:.1f} MB, {record['bots']} bots"
    ]
    for hook in record["hooks"][:3]:
        lines.append(f"    hook  {hook['ms']:7.1f} ms  n={hook['n']:<4} {hook['name']}")
    for gap in record["gaps"][:2]:
        lines.append(f"    gap   {gap['ms']:7.1f} ms  {gap['after']} -> {gap['before']}")
    for entry in record["entries"][:3]:
        lines.append(f"    entry {entry['ms']:7.1f} ms  n={entry['n']:<4} {entry['name']} (worst {entry['worst']:.1f})")
    for name, read in sorted((record.get("counters") or {}).get("path", {}).items()):
        if read["calls"]:
            lines.append(f"    path  {read['ms']:7.1f} ms  n={read['calls']:<4.0f} {name} (worst {read['worst']:.1f})")
    return lines


def tick_line(record: dict) -> str:
    """A long tick in one line: its length, Lua's share, and the most demanding of each kind."""
    hook, gap = record["hooks"][0], record["gaps"][0]
    entries = "; ".join(f"{entry['name']} {entry['ms']:.0f}" for entry in record["entries"][:2])
    path = (record.get("counters") or {}).get("path")
    asked = f" | clearance {path['clearance']['ms']:.0f} ms n={path['clearance']['calls']:.0f}" if path else ""
    return (
        f"  {record['at']:4.0f} s {record['ms']:6.0f} ms, lua {record['luaMs']:5.0f} | {hook['name']} {hook['ms']:.0f}"
        f" | gap {gap['ms']:.0f} {gap['after']} -> {gap['before']} | {entries}{asked}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("files", type=Path, nargs="+")
    parser.add_argument("--detail", type=int, default=3, help="how many of a leg's longest ticks to show")
    parser.add_argument("--lines", action="store_true", help="every long tick, a line each, in time order")
    parser.add_argument("--totals", type=int, default=0, help="how many of the window's entries to show")
    args = parser.parse_args()
    for path in args.files:
        data = json.loads(path.read_text())
        print(leg_line(path.stem, data))
        longest = sorted(data.get("long", []), key=lambda record: -record["ms"])
        for record in longest[: args.detail]:
            print("\n".join(tick_lines(record)))
        if args.lines:
            for record in sorted(data.get("long", []), key=lambda record: record["at"]):
                print(tick_line(record))
        for total in data.get("totals", [])[: args.totals]:
            print(f"  total {total['ms']:8.1f} ms  n={total['n']:<6} {total['name']} (worst {total['worst']:.1f})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
