#!/usr/bin/env python3
"""The gate bench's runs (results/<map>_<seed>_<props>.json) as one table: each run's counts and the totals."""

import json
import sys
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Stratum:
    counted: int
    wrong: int
    control_wrong: int
    rerouted: int

    @classmethod
    def parse(cls, raw: dict) -> "Stratum":
        return cls(raw["counted"], raw["wrong"], raw["controlWrong"], raw["rerouted"])


@dataclass(frozen=True)
class Run:
    map: str
    seed: int
    asked: int
    props: int
    judged: int
    cut: int
    disagreeing: int
    excluded: int
    unblocked: int
    rechecked: int
    broken_left: int
    unsound: int
    unplaced: int
    nav_ms: float
    engine_ms: float
    gate: Stratum
    cut_stratum: Stratum
    cells: dict[str, int] | None
    stale: int | None
    untracked: int | None

    @classmethod
    def parse(cls, raw: dict) -> "Run":
        return cls(
            raw["map"], raw["seed"], raw["props"], raw["crates"], raw["judged"], raw["cut"], len(raw.get("disagreeing", [])),
            raw["excluded"], raw.get("unblocked", 0), raw["rechecked"], raw["brokenLeft"], raw["unsound"],
            raw["unplaced"], raw["navMs"],
            raw["engineMs"], Stratum.parse(raw["strata"]["gate"]), Stratum.parse(raw["strata"]["cut"]),
            raw.get("cells"),
            raw["stale"]["under"] + raw["stale"]["over"] if "stale" in raw else None,
            raw.get("untracked"),
        )


def table(runs: list[Run]) -> str:
    head = (
        "| Map | Seed | Props placed | Judged | Cut | Disagree | Gate wrong / counted | Cut wrong / counted"
        " | Control wrong | Unsound | Broken left | Excluded | Unplaced | Rechecked | navsearch ms | engine ms |"
    )
    lines = [head, "|" + "---|" * 16]
    for r in runs:
        lines.append(
            f"| {r.map} | {r.seed} | {r.props} | {r.judged} | {r.cut} | {r.disagreeing}"
            f" | {r.gate.wrong} / {r.gate.counted} | {r.cut_stratum.wrong} / {r.cut_stratum.counted}"
            f" | {r.gate.control_wrong + r.cut_stratum.control_wrong} | {r.unsound} | {r.broken_left}"
            f" | {r.excluded} | {r.unplaced} | {r.rechecked}"
            f" | {r.nav_ms:.1f} | {r.engine_ms:.1f} |"
        )
    for asked in sorted({r.asked for r in runs}):
        group = [r for r in runs if r.asked == asked]
        gate = sum(r.gate.wrong for r in group), sum(r.gate.counted for r in group)
        cut = sum(r.cut_stratum.wrong for r in group), sum(r.cut_stratum.counted for r in group)
        lines.append(
            f"| **all, {asked} props asked** | | | | | | **{gate[0]} / {gate[1]}** ({100 * gate[0] / gate[1]:.2f} %)"
            f" | **{cut[0]} / {cut[1]}** ({100 * cut[0] / cut[1]:.2f} %) | | **{sum(r.unsound for r in group)}**"
            " | | | | | | |"
        )
    return "\n".join(lines)


def cell_table(runs: list[Run]) -> str:
    """The silhouette's raster against the traced one, cell by cell, for the runs that counted it."""
    lines = [
        "| Map | Seed | Props placed | Cells | Both free | Both covered"
        " | Over (silhouette alone) | Under (traces alone) | Stale (kept vs fresh) | Untracked (awake) |",
        "|" + "---|" * 10,
    ]
    for r in (r for r in runs if r.cells):
        c = r.cells
        total = c["free"] + c["covered"] + c["over"] + c["under"]
        lines.append(
            f"| {r.map} | {r.seed} | {r.props} | {total} | {c['free']} | {c['covered']}"
            f" | {c['over']} ({100 * c['over'] / total:.2f} %) | {c['under']} ({100 * c['under'] / total:.2f} %)"
            f" | {'' if r.stale is None else r.stale} | {'' if r.untracked is None else r.untracked} |"
        )
    return "\n".join(lines)


def main() -> None:
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent / "results"
    runs = sorted(
        (Run.parse(json.loads(p.read_text())) for p in folder.glob("*.json")), key=lambda r: (r.asked, r.map, r.seed)
    )
    print(table(runs))
    if any(r.cells for r in runs):
        print()
        print(cell_table(runs))


if __name__ == "__main__":
    main()
