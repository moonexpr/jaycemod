#!/usr/bin/env python3
"""Rewrite a branch without Claude attribution, following a submodule whose commits were rewritten."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from dataclasses import replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "bin"))
import strip_attribution as strip  # noqa: E402


def gitlink(git: strip.Git, tree: str, path: str) -> str | None:
    """The commit a tree pins at path, or None where it pins nothing there."""
    line = git.run("ls-tree", tree, path).strip()
    return line.split()[2] if line.startswith("160000") else None


def repinned(git: strip.Git, tree: str, path: str, commit: str) -> str:
    """The tree with its gitlink at path pointing at commit."""
    with tempfile.TemporaryDirectory() as scratch:
        env = dict(os.environ, GIT_INDEX_FILE=str(Path(scratch) / "index"))
        git.run("read-tree", tree, env=env)
        git.run("update-index", "--cacheinfo", f"160000,{commit},{path}", env=env)
        return git.run("write-tree", env=env).strip()


def rewrite(git: strip.Git, oldest: str, tip: str, path: str, moved: dict[str, str]) -> str:
    mapped: dict[str, str] = {}
    for sha in git.commits(oldest, tip):
        c = git.read(sha)
        parents = tuple(mapped.get(p, p) for p in c.parents)
        message = strip.stripped(c.message)
        author, committer = strip.owned(c.author), strip.owned(c.committer)
        pinned = gitlink(git, c.tree, path)
        tree = repinned(git, c.tree, path, moved[pinned]) if pinned in moved else c.tree
        if (parents, message, author, committer, tree) == (c.parents, c.message, c.author, c.committer, c.tree):
            mapped[sha] = sha
            continue
        mapped[sha] = git.write(replace(c, author=author, committer=committer, tree=tree), parents, message)
    return mapped[git.run("rev-parse", tip).strip()]


def main() -> None:
    oldest, tip, path, map_file = sys.argv[1:5]
    moved = dict(line.split() for line in Path(map_file).read_text().splitlines() if line.strip())
    print(rewrite(strip.Git(Path.cwd(), sign=True), oldest, tip, path, moved))


if __name__ == "__main__":
    main()
