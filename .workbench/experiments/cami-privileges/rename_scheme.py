#!/usr/bin/env python3
"""Renames the privileges from sc_<domain>_<permission> to sandcastle_<domain><Permission> in the files given."""
import re
import sys

KNOWN_DOMAINS = ("gameplay", "players", "server", "sandbox", "nextsoldier", "test")
NAME = re.compile(r"\bsc_(%s)_([a-z])([A-Za-z0-9]*)\b" % "|".join(KNOWN_DOMAINS))
PHRASES = (
    ("sc_<domain>_<permissionInCamelCase>", "sandcastle_<domain><PermissionInPascalCase>"),
    ("sc_<domain>_<permission>", "sandcastle_<domain><Permission>"),
    ("^sc_[a-z]+_[a-z][A-Za-z0-9]*$", "^sandcastle_[a-z]+[A-Z][A-Za-z0-9]*$"),
)


def renamed(text: str) -> str:
    for old, new in PHRASES:
        text = text.replace(old, new)
    return NAME.sub(lambda m: f"sandcastle_{m.group(1)}{m.group(2).upper()}{m.group(3)}", text)


def main(paths: list[str]) -> None:
    for path in paths:
        with open(path, encoding="utf-8") as handle:
            before = handle.read()
        after = renamed(before)
        if after != before:
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(after)
            print(path)


if __name__ == "__main__":
    main(sys.argv[1:])
