#!/usr/bin/env python3
"""Compares the Lua and the native clearance measurers over the map a dev server is on.

    compare.py --name ctf_2fort        results/<name>.json, a line a body on the console
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "long-ticks"))

from run import Server  # noqa: E402  (the long-ticks experiment's server)

BODIES = (
    {"name": "war bot", "half": 24, "height": 82, "crouch": 62},
    {"name": "war bot, no crouch", "half": 24, "height": 82},
    {"name": "player", "half": 16, "height": 72, "crouch": 36},
    {"name": "climber", "half": 16, "height": 72, "crouch": 36, "climb": 64},
    {"name": "wide", "half": 40, "height": 100},
    {"name": "small", "half": 8, "height": 30},
)


def lua_table(body: dict) -> str:
    return "{ " + ", ".join(f"{key} = {json.dumps(value)}" for key, value in body.items()) + " }"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--name", required=True)
    args = parser.parse_args()
    server = Server()
    server.lua_file(HERE / "compare.lua")
    found = [json.loads(server.lua(f"return ClearanceCompare.Run ({lua_table(body)})")) for body in BODIES]
    results = HERE / "results"
    results.mkdir(exist_ok=True)
    (results / f"{args.name}.json").write_text(json.dumps(found, indent=1))
    for body in found:
        print(
            f"{body['body']}: {body['areas']} areas, {body['links']} links, "
            f"{body['blockedAreas']}/{body['blockedLinks']} blocked, {body['differing']} differ, "
            f"{body['unmeasured']} unmeasured; Lua {body['luaMs']:.0f} ms, native {body['nativeMs']:.0f} ms, "
            f"read {body['readMs']:.1f} ms"
        )


if __name__ == "__main__":
    main()
