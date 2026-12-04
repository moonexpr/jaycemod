#!/usr/bin/env python3
"""Write foundation's globals as LuaLS sees them, so the editor knows list.queue and the rest.

  luals_meta.py            write .workbench/artifacts/luals/foundation.lua from foundation's indexes

foundation publishes its modules at run time (an index's Twin lines), which LuaLS cannot follow;
this reads the indexes and writes a ---@meta file assigning each global its module's require,
which jaycemod.code-workspace's Lua.workspace.library names. Run it again when an index changes.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FOUNDATION = ROOT / "addons/foundation/lua/foundation"
OUT = ROOT / ".workbench/artifacts/luals/foundation.lua"

NAMESPACE = re.compile(r'^local (\w+) = Namespace \("(\w+)"\)$')
TWIN = re.compile(r'^Twin \((\w+), *"(\w+)", *require \("([\w.]+)"\)\)$')

Globals = tuple[list[str], list[tuple[str, str]]]


def globals_of(index: str) -> Globals:
    """An index's namespaces and its (global, module) pairs; a Twin line of another shape is refused."""
    namespaces: dict[str, str] = {}
    modules: list[tuple[str, str]] = []
    for line in index.splitlines():
        if match := NAMESPACE.match(line):
            namespaces[match[1]] = match[2]
        elif match := TWIN.match(line):
            local, key, module = match.groups()
            modules.append((key if local == "_G" else f"{namespaces[local]}.{key}", module))
        elif line.startswith("Twin"):
            raise ValueError(f"an index line this tool cannot read: {line}")
    return list(namespaces.values()), modules


def meta(indexes: list[Globals]) -> str:
    lines = ["---@meta", "-- Written by .workbench/bin/luals_meta.py from foundation's indexes: do not edit."]
    for namespaces, modules in indexes:
        lines += [f"{name} = {name} or {{}}" for name in namespaces]
        lines += [f'{name} = require ("{module}")' for name, module in modules]
    return "\n".join(lines) + "\n"


def main() -> None:
    indexes = sorted(FOUNDATION.glob("*/sh_index.lua")) + [FOUNDATION / "sh_index.lua"]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(meta([globals_of(path.read_text()) for path in indexes]))
    print(OUT.relative_to(ROOT))


if __name__ == "__main__":
    sys.exit(main())
