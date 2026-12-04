#!/usr/bin/env python3
"""Dumps a class's vtables from a stripped linux64 server.so by its RTTI, each slot's code disassembled.

    vt.py SERVER_SO MANGLED [--table N] [--slots A-B] [--insns K]
    vt.py SERVER_SO --dis ADDRESS [--insns K]
"""
import argparse
import os
import sys

import capstone

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "bin"))
import source_tools  # noqa: F401,E402
import elf_vtables  # noqa: E402

MD = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)


def dis(elf, address, count):
    out = []
    for insn in MD.disasm(elf.code(address, 16 * count), address):
        out.append(f"    {insn.address:#x}: {insn.mnemonic} {insn.op_str}")
        if len(out) >= count or insn.mnemonic in ("ret", "jmp", "ud2"):
            break
    return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("binary")
    p.add_argument("mangled", nargs="?")
    p.add_argument("--table", type=int)
    p.add_argument("--slots")
    p.add_argument("--insns", type=int, default=8)
    p.add_argument("--dis")
    a = p.parse_args()
    with open(a.binary, "rb") as f:
        elf = elf_vtables.Elf(f.read())
    if a.dis:
        print("\n".join(dis(elf, int(a.dis, 0), a.insns)))
        return
    typeinfo, tables = elf_vtables.rtti_vtable(elf, a.mangled)
    lo, hi = (0, 10**6)
    if a.slots:
        lo, hi = (int(x) for x in a.slots.split("-"))
    for n, table in enumerate(tables):
        print(f"table {n}: offset {table.offset:#x} slots {len(table.slots)}")
        if a.table is None or a.table != n:
            continue
        for i, (target, name) in enumerate(table.slots):
            if lo <= i <= hi:
                print(f"  [{i}] {target:#x} {name or ''}")
                if target:
                    print("\n".join(dis(elf, target, a.insns)))


main()
