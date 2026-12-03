"""dll_disasm: disassemble a win64 DLL's code at an RVA, or read a pointer table there.

Usage: dll_disasm.py DLL RVA [--n 60]          disassemble from RVA
       dll_disasm.py DLL RVA --qwords N        N pointers (as RVAs from the image base) at RVA
"""
import struct
import sys

import capstone


def image(path):
    data = open(path, "rb").read()
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    count = struct.unpack_from("<H", data, pe + 6)[0]
    optional = struct.unpack_from("<H", data, pe + 20)[0]
    base = struct.unpack_from("<Q", data, pe + 24 + 24)[0]
    table = pe + 24 + optional
    secs = [struct.unpack_from("<8sIIII", data, table + 40 * i)[1:] for i in range(count)]
    return data, base, secs


def at(data, secs, rva):
    for vsize, va, rsize, raw in secs:
        if va <= rva < va + max(vsize, rsize):
            return raw + rva - va
    raise LookupError(hex(rva))


def main():
    args = sys.argv[1:]
    data, base, secs = image(args[0])
    rva = int(args[1], 16)
    if "--qwords" in args:
        n = int(args[args.index("--qwords") + 1])
        off = at(data, secs, rva)
        for i in range(n):
            print(f"  [{i}] 0x{struct.unpack_from('<Q', data, off + 8 * i)[0] - base:x}")
        return
    n = int(args[args.index("--n") + 1]) if "--n" in args else 60
    off = at(data, secs, rva)
    md = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
    for count, ins in enumerate(md.disasm(data[off:off + 16 * n], rva)):
        print(f"  {ins.address:x}: {ins.mnemonic} {ins.op_str}")
        if count >= n:
            break


if __name__ == "__main__":
    main()
