#!/usr/bin/env python3
"""Rebuilds the Lua method tables GMod's linux64 server.so writes into .bss at static init, from
its file: each .init_array function decoded, its `lea r64, [rip+x]` values followed into the
`mov [rip+y], r64` stores (caller-saved registers forgotten at calls), so `{ name, "", function }`
entries can be read offline, as the running process holds them.

    bss.py SERVER_SO method NAME [--insns K]   each entry naming NAME, its function and the body
                                               its wrapper jumps to, disassembled
    bss.py SERVER_SO dis RVA [--insns K]       disassembly from RVA
"""
import argparse
import os
import struct
import sys

import capstone

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "nextbot-trace-hitboxes"))
from elfdis import Elf  # noqa: E402

MD = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
MD.detail = True
CALLER_SAVED = {"rax", "rcx", "rdx", "rsi", "rdi", "r8", "r9", "r10", "r11"}
R_X86_64_RELATIVE = 8


def section(path, name):
    import subprocess

    for line in subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout.splitlines():
        parts = line.replace("[ ", "[").split()
        if len(parts) > 5 and parts[1] == name:
            return int(parts[3], 16), int(parts[4], 16), int(parts[5], 16)
    raise KeyError(name)


def relocations(elf, path):
    off, _, size = section(path, ".rela.dyn")[1], 0, section(path, ".rela.dyn")[2]
    out = {}
    for i in range(0, size, 24):
        at, info, addend = struct.unpack_from("<QQq", elf.data, off + i)
        if info & 0xFFFFFFFF == R_X86_64_RELATIVE:
            out[at] = addend
    return out


def stores(elf, path):
    rel = relocations(elf, path)
    addr, _, size = section(path, ".init_array")
    words = {}
    for n in range(size // 8):
        fn = rel.get(addr + 8 * n)
        if not fn:
            continue
        regs = {}
        for i in MD.disasm(elf.at(fn, 0x10000), fn):
            ops = i.operands
            if i.mnemonic == "lea" and ops[1].mem.base == capstone.x86.X86_REG_RIP:
                regs[i.reg_name(ops[0].reg)] = i.address + i.size + ops[1].mem.disp
            elif i.mnemonic == "call":
                for r in CALLER_SAVED:
                    regs.pop(r, None)
            elif i.mnemonic == "mov" and len(ops) == 2 and ops[0].type == capstone.x86.X86_OP_MEM \
                    and ops[0].mem.base == capstone.x86.X86_REG_RIP and ops[0].size == 8:
                at = i.address + i.size + ops[0].mem.disp
                if ops[1].type == capstone.x86.X86_OP_REG and i.reg_name(ops[1].reg) in regs:
                    words[at] = regs[i.reg_name(ops[1].reg)]
                elif ops[1].type == capstone.x86.X86_OP_IMM:
                    words[at] = ops[1].imm
            elif len(ops) and ops[0].type == capstone.x86.X86_OP_REG:
                regs.pop(i.reg_name(ops[0].reg), None)
            if i.mnemonic in ("ret", "jmp"):
                break
    return words


def suffixes(elf, text):
    """Where `text` ends a string: whole, or the tail the linker merged into a longer one."""
    wanted, found = text.encode() + b"\0", []
    for base, off, filesz, _ in elf.loads:
        chunk = elf.data[off : off + filesz]
        at = chunk.find(wanted)
        while at >= 0:
            found.append(base + at)
            at = chunk.find(wanted, at + 1)
    return found


def dis(elf, rva, count):
    out = []
    for i in MD.disasm(elf.at(rva, 16 * count), rva):
        out.append(f"{i.address:#x}: {i.mnemonic} {i.op_str}")
        if len(out) >= count:
            break
    return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("binary")
    p.add_argument("command", choices=["method", "dis"])
    p.add_argument("arg")
    p.add_argument("--insns", type=int, default=60)
    a = p.parse_args()
    elf = Elf(a.binary)
    if a.command == "dis":
        print("\n".join(dis(elf, int(a.arg, 0), a.insns)))
        return
    words = stores(elf, a.binary)
    names = suffixes(elf, a.arg)
    for entry, value in sorted(words.items()):
        if value not in names:
            continue
        fn = words.get(entry + 16)
        print(f"entry {entry:#x} name {value:#x} empty {words.get(entry + 8, 0):#x} function {fn and hex(fn)}")
        if not fn:
            continue
        body = fn
        for i in MD.disasm(elf.at(fn, 0x100), fn):
            if i.mnemonic == "jmp" and i.operands[0].type == capstone.x86.X86_OP_IMM:
                body = i.operands[0].imm
                break
            if i.mnemonic == "ret":
                break
        print(f"  body {body:#x}")
        print("    " + "\n    ".join(dis(elf, body, a.insns)))


if __name__ == "__main__":
    sys.exit(main())
