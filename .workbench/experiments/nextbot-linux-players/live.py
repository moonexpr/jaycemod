#!/usr/bin/env python3
"""Reads the running srcds's server.so from /proc: GMod's Lua method entries ({ name, "", function })
that static init wrote into .bss, each function disassembled, past its argument-checking wrapper.

    live.py PID method NAME [--insns K]
    live.py PID dis ADDRESS_RVA [--insns K]
"""
import argparse
import struct

import capstone

MD = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)


class Process:
    def __init__(self, pid):
        self.mem = open(f"/proc/{pid}/mem", "rb")
        self.maps = []
        lines = open(f"/proc/{pid}/maps").read().splitlines()
        first = None
        for n, line in enumerate(lines):
            parts = line.split()
            lo, hi = (int(x, 16) for x in parts[0].split("-"))
            path = parts[5] if len(parts) > 5 else ""
            if path.endswith("/server.so"):
                first = first if first is not None else lo
                self.maps.append((lo, hi, parts[1], path))
            elif first is not None and self.maps and self.maps[-1][3].endswith("server.so") and path == "":
                self.maps.append((lo, hi, parts[1], "[bss]"))  # the .bss after it
        self.base = first

    def read(self, address, size):
        self.mem.seek(address)
        return self.mem.read(size)

    def find(self, needle, writable=None):
        for lo, hi, perms, _ in self.maps:
            if "r" not in perms or (writable is not None and ("w" in perms) != writable):
                continue
            blob = self.read(lo, hi - lo)
            at = blob.find(needle)
            while at >= 0:
                yield lo + at
                at = blob.find(needle, at + 1)

    def dis(self, address, count):
        out = []
        for i in MD.disasm(self.read(address, 16 * count), address):
            out.append((i.address, i.mnemonic, i.op_str))
            if len(out) >= count or i.mnemonic in ("ret", "jmp"):
                break
        return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("pid", type=int)
    p.add_argument("command", choices=["method", "dis"])
    p.add_argument("arg")
    p.add_argument("--insns", type=int, default=60)
    a = p.parse_args()
    proc = Process(a.pid)
    rva = lambda x: x - proc.base
    if a.command == "dis":
        for at, m, o in proc.dis(proc.base + int(a.arg, 0), a.insns):
            print(f"  {rva(at):#x}: {m} {o}")
        return
    for name in proc.find(a.arg.encode() + b"\0", writable=False):
        for entry in proc.find(struct.pack("<Q", name), writable=True):
            empty, function = struct.unpack("<QQ", proc.read(entry + 8, 16))
            if proc.read(empty, 1) != b"\0":
                continue
            print(f"entry {rva(entry):#x} name {rva(name):#x} function {rva(function):#x}")
            body = proc.dis(function, a.insns)
            for at, m, o in body:
                print(f"  {rva(at):#x}: {m} {o}")
            last = body[-1]
            if last[1] == "jmp" and last[2].startswith("0x"):
                target = int(last[2], 16)
                print(f"  -> body {rva(target):#x}")
                for at, m, o in proc.dis(target, a.insns):
                    print(f"    {rva(at):#x}: {m} {o}")


main()
