#!/usr/bin/env python3
"""Reads a linux64 ELF (GMod's server.so, engine.so) by its load segments: strings, the code
that refers to an address (rip-relative), and functions disassembled with capstone.

    elfdis.py BINARY strings TEXT            addresses of the zero-terminated string TEXT
    elfdis.py BINARY xrefs ADDRESS           instructions whose rip-relative operand is ADDRESS
    elfdis.py BINARY dis ADDRESS [BYTES]     disassembly from ADDRESS
    elfdis.py BINARY words ADDRESS [COUNT]   64-bit words at ADDRESS (a vtable's slots)
    elfdis.py BINARY sym NAME_REGEX          dynamic/static symbols matching (demangled)
"""
import argparse
import re
import struct
import subprocess
import sys

import capstone

PT_LOAD = 1


class Elf:
    def __init__(self, path):
        with open(path, "rb") as f:
            self.data = f.read()
        phoff = struct.unpack_from("<Q", self.data, 0x20)[0]
        phentsize, phnum = struct.unpack_from("<HH", self.data, 0x36)
        self.loads = []
        for i in range(phnum):
            kind, flags, off, vaddr, _, filesz, memsz, _ = struct.unpack_from(
                "<IIQQQQQQ", self.data, phoff + i * phentsize
            )
            if kind == PT_LOAD:
                self.loads.append((vaddr, off, filesz, flags))
        self.path = path

    def at(self, vaddr, size):
        for base, off, filesz, _ in self.loads:
            if base <= vaddr < base + filesz:
                return self.data[off + vaddr - base : off + vaddr - base + size]
        raise KeyError(hex(vaddr))

    def code_segments(self):
        return [(b, o, s) for b, o, s, fl in self.loads if fl & 1]

    def strings(self, text):
        wanted = b"\0" + text.encode() + b"\0"
        for base, off, filesz, _ in self.loads:
            chunk = self.data[off : off + filesz]
            at = chunk.find(wanted)
            while at >= 0:
                yield base + at + 1
                at = chunk.find(wanted, at + 1)

    def xrefs(self, target):
        """(address, length) of instructions with a disp32 relative to their end equal target:
        scanned for any 4-byte window whose rip-relative sum is target, then decoded."""
        md = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
        for base, off, size in self.code_segments():
            code = self.data[off : off + size]
            for at in range(len(code) - 4):
                disp = struct.unpack_from("<i", code, at)[0]
                # the instruction ends 4 bytes after the displacement, or later (an immediate)
                for tail in (0, 1, 4):
                    if base + at + 4 + tail + disp == target:
                        for back in range(1, 5):
                            start = at - back
                            insns = list(md.disasm(code[start : start + 15], base + start, 1))
                            if insns and insns[0].size == back + 4 + tail:
                                yield insns[0]
                                break

    def dis(self, address, size):
        md = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
        return md.disasm(self.at(address, size), address)

    def words(self, address, count):
        return struct.unpack_from(f"<{count}Q", self.at(address, 8 * count))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("binary")
    p.add_argument("command", choices=["strings", "xrefs", "dis", "words", "sym"])
    p.add_argument("arg")
    p.add_argument("count", nargs="?", type=lambda s: int(s, 0), default=None)
    a = p.parse_args()
    elf = Elf(a.binary)
    if a.command == "strings":
        for s in elf.strings(a.arg):
            print(hex(s))
    elif a.command == "xrefs":
        for i in elf.xrefs(int(a.arg, 0)):
            print(f"{i.address:#x}: {i.mnemonic} {i.op_str}")
    elif a.command == "dis":
        for i in elf.dis(int(a.arg, 0), a.count or 0x200):
            print(f"{i.address:#x}: {i.mnemonic} {i.op_str}")
            if i.mnemonic in ("ret", "jmp") and a.count is None:
                pass
    elif a.command == "words":
        for n, w in enumerate(elf.words(int(a.arg, 0), a.count or 8)):
            print(f"{n:3d} {w:#x}")
    elif a.command == "sym":
        out = subprocess.run(["nm", "-C", a.binary], capture_output=True, text=True).stdout
        out += subprocess.run(["nm", "-DC", a.binary], capture_output=True, text=True).stdout
        for line in out.splitlines():
            if re.search(a.arg, line):
                print(line)


if __name__ == "__main__":
    sys.exit(main())
