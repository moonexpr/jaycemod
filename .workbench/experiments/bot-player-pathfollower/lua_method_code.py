#!/usr/bin/env python3
"""Disassembles a Lua method of GMod's win64 server.dll: every C function a class's method table
names NAME, each followed through its entry jump, so the engine call it makes can be read.

    lua_method_code.py NAME [--bytes N] [--dll PATH]

How `engine.ExperimentFollowPath` came to call PathFollower::Update by the path's own vtable:
`Path:Update` loads the path's vtable and calls the slot at 0xF0.
"""
import argparse
import os
import struct
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

DEFAULT_DLL = Path.home() / (
    "Library/Application Support/CrossOver/Bottles/GModServer/drive_c/Steam/steamapps/common/"
    "GarrysModServer/garrysmod/bin/win64/server.dll"
)
FUNCTION_AFTER_NAME = 16


@dataclass(frozen=True)
class Section:
    name: str
    rva: int
    size: int
    offset: int
    code: bool


@dataclass(frozen=True)
class Image:
    data: bytes
    base: int
    sections: tuple

    @classmethod
    def parse(cls, data: bytes) -> "Image":
        pe = struct.unpack_from("<I", data, 0x3C)[0]
        if data[pe:pe + 4] != b"PE\0\0":
            raise ValueError("not a PE image")
        count = struct.unpack_from("<H", data, pe + 6)[0]
        optional_size = struct.unpack_from("<H", data, pe + 20)[0]
        base = struct.unpack_from("<Q", data, pe + 24 + 24)[0]
        table = pe + 24 + optional_size
        sections = []
        for i in range(count):
            at = table + i * 40
            name = data[at:at + 8].rstrip(b"\0").decode()
            vsize, rva, rsize, offset = struct.unpack_from("<IIII", data, at + 8)
            flags = struct.unpack_from("<I", data, at + 36)[0]
            sections.append(Section(name, rva, min(vsize, rsize), offset, bool(flags & 0x20)))
        return cls(data, base, tuple(sections))

    def offset_of(self, rva: int) -> int:
        for s in self.sections:
            if s.rva <= rva < s.rva + s.size:
                return s.offset + rva - s.rva
        raise ValueError(f"rva {rva:#x} is in no section")

    def is_code(self, rva: int) -> bool:
        return any(s.code and s.rva <= rva < s.rva + s.size for s in self.sections)

    def lua_methods(self, name: str) -> list:
        wanted = b"\0" + name.encode() + b"\0"
        found = []
        for s in self.sections:
            if s.code:
                continue
            body = self.data[s.offset:s.offset + s.size]
            at = body.find(wanted)
            while at >= 0:
                value = struct.pack("<Q", self.base + s.rva + at + 1)
                for t in self.sections:
                    if t.code:
                        continue
                    table = self.data[t.offset:t.offset + t.size]
                    hit = table.find(value)
                    while hit >= 0:
                        if hit % 8 == 0 and hit + FUNCTION_AFTER_NAME + 8 <= len(table):
                            fn = struct.unpack_from("<Q", table, hit + FUNCTION_AFTER_NAME)[0] - self.base
                            if self.is_code(fn):
                                found.append(fn)
                        hit = table.find(value, hit + 1)
                at = body.find(wanted, at + 1)
        return found

    def body_of(self, rva: int) -> int:
        """Where the method's code is: its entry is often one jmp to it."""
        at = self.offset_of(rva)
        head = self.data[at:at + 0x40]
        jmp = head.find(b"\xE9")
        if 0 <= jmp < 0x20:
            rel = struct.unpack_from("<i", head, jmp + 1)[0]
            target = rva + jmp + 5 + rel
            if self.is_code(target):
                return target
        return rva


def disassemble(dll: Path, image: Image, rva: int, length: int) -> str:
    start = image.base + rva
    out = subprocess.run(
        [
            "objdump", "-d", "--no-show-raw-insn", "-M", "intel",
            f"--start-address={start:#x}", f"--stop-address={start + length:#x}", str(dll),
        ],
        check=True, capture_output=True, text=True,
    ).stdout
    return "\n".join(line for line in out.splitlines() if line.startswith(" ") or line.startswith("1"))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("name")
    parser.add_argument("--bytes", type=lambda text: int(text, 0), default=0x120)
    parser.add_argument("--dll", type=Path, default=Path(os.environ.get("NEXTSOLDIER_SERVER_DLL", DEFAULT_DLL)))
    args = parser.parse_args()
    image = Image.parse(args.dll.read_bytes())
    methods = image.lua_methods(args.name)
    if not methods:
        print(f"no Lua method {args.name}", file=sys.stderr)
        return 1
    for entry in methods:
        body = image.body_of(entry)
        print(f"== {args.name}: entry {entry:#x}, body {body:#x}")
        print(disassemble(args.dll, image, body, args.bytes))
    return 0


if __name__ == "__main__":
    sys.exit(main())
