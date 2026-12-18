#!/usr/bin/env python3
"""Write NextSoldier's module index into CLAUDE.md from its reference_tool.py --index, at the pinned commit.

  nextsoldier_index.py           write the block between the markers
  nextsoldier_index.py --check   exit 1 when the block differs from the tool's output or its
                                 COMMIT is not the gitlink of addons/nextsoldier

The block sits between `<!-- nextsoldier-index: begin COMMIT -->` and
`<!-- nextsoldier-index: end -->` in CLAUDE.md, the tool's lines fenced as text.
The tool is run from the addons/nextsoldier checkout, so the block is what the
checkout publishes; COMMIT is what the gitlink pins. Missing markers, a missing
tool and a tool that fails are named and exit 2.
"""
import argparse
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CLAUDE = ROOT / "CLAUDE.md"
ADDON = "addons/nextsoldier"
TOOL = ".workbench/bin/reference_tool.py"
BLOCK = re.compile(r"<!-- nextsoldier-index: begin (\S*) -->\n.*?<!-- nextsoldier-index: end -->\n", re.DOTALL)


class IndexFault(Exception):
    """What keeps the index from being made or read: a missing marker, tool or gitlink."""


@dataclass(frozen=True)
class Index:
    """The block as written: the commit it names and the tool's lines."""

    commit: str
    lines: str

    def render_block(self) -> str:
        return "<!-- nextsoldier-index: begin %s -->\n```text\n%s```\n<!-- nextsoldier-index: end -->\n" % (
            self.commit, self.lines)


def read_gitlink(root: Path) -> str:
    """The commit the repository pins addons/nextsoldier at."""
    staged = subprocess.run(["git", "ls-files", "-s", ADDON], cwd=root, capture_output=True, text=True, check=True)
    fields = staged.stdout.split()
    if len(fields) < 2 or fields[0] != "160000":
        raise IndexFault("%s is no gitlink in %s" % (ADDON, root))
    return fields[1]


def run_index_tool(root: Path) -> str:
    """The tool's output, run from the addons/nextsoldier checkout."""
    tool = root / ADDON / TOOL
    if not tool.is_file():
        raise IndexFault("no %s in %s" % (TOOL, root / ADDON))
    ran = subprocess.run([sys.executable, str(tool), "--index"], cwd=root / ADDON, capture_output=True, text=True)
    if ran.returncode != 0:
        raise IndexFault("%s --index failed: %s" % (TOOL, ran.stderr.strip()))
    return ran.stdout


def find_block(text: str) -> re.Match:
    found = BLOCK.search(text)
    if found is None:
        raise IndexFault("no nextsoldier-index block in %s" % CLAUDE)
    return found


def main(argv) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true")
    options = parser.parse_args(argv)
    try:
        index = Index(read_gitlink(ROOT), run_index_tool(ROOT))
        wanted = index.render_block()
        text = CLAUDE.read_text(encoding="utf-8")
        found = find_block(text)
    except IndexFault as fault:
        print("nextsoldier_index: %s" % fault, file=sys.stderr)
        return 2
    if found.group(0) == wanted:
        return 0
    if options.check:
        named = found.group(1)
        why = "names %s, the gitlink is %s" % (named, index.commit) if named != index.commit else (
            "differs from %s --index" % TOOL)
        print("nextsoldier_index: CLAUDE.md's block %s (run nextsoldier_index.py)" % why, file=sys.stderr)
        return 1
    CLAUDE.write_text(text[:found.start()] + wanted + text[found.end():], encoding="utf-8")
    print("wrote %s" % CLAUDE)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
