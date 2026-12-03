"""rtti_offsets: where each base of an MSVC class sits in a win64 DLL, read from its RTTI complete object locators.

Usage: rtti_offsets.py SERVER_DLL CLASS_NAME...   (CLASS_NAME as MSVC decorates it, e.g. .?AVCLuaNextBot@@)
Prints, per class, each vtable's RVA and its offset in the object (NextBot2's layout.rs INEXTBOT_OFFSET is
CLuaNextBot's second).
"""
import struct
import sys


def sections(data):
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    count = struct.unpack_from("<H", data, pe + 6)[0]
    optional = struct.unpack_from("<H", data, pe + 20)[0]
    table = pe + 24 + optional
    out = []
    for i in range(count):
        name, vsize, va, rsize, raw = struct.unpack_from("<8sIIII", data, table + 40 * i)
        out.append((name.rstrip(b"\0").decode(), va, vsize, raw, rsize))
    return out


def rva_to_off(secs, rva):
    for _, va, vsize, raw, rsize in secs:
        if va <= rva < va + max(vsize, rsize):
            return raw + rva - va
    return None


def off_to_rva(secs, off):
    for _, va, _, raw, rsize in secs:
        if raw <= off < raw + rsize:
            return va + off - raw
    return None


def locators(data, secs, name):
    at = data.find(name.encode() + b"\0")
    if at < 0:
        return None
    descriptor = off_to_rva(secs, at - 0x10)
    found = []
    for sec_name, va, vsize, raw, rsize in secs:
        if sec_name != ".rdata":
            continue
        for off in range(raw, raw + rsize - 24, 4):
            sig, offset, _cd, td, _chd, me = struct.unpack_from("<IIIIII", data, off)
            if sig == 1 and td == descriptor and me == off_to_rva(secs, off):
                found.append((me, offset))
    return found


def main():
    path, names = sys.argv[1], sys.argv[2:]
    data = open(path, "rb").read()
    secs = sections(data)
    for name in names:
        found = locators(data, secs, name)
        if found is None:
            print(f"{name}: not in the image")
            continue
        print(name, " ".join(f"col=0x{rva:x}:+0x{offset:x}" for rva, offset in sorted(found, key=lambda f: f[1])))


if __name__ == "__main__":
    main()
