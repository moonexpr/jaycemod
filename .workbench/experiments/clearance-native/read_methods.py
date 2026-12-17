# /// script
# requires-python = ">=3.11"
# dependencies = ["capstone"]
# ///
"""Disassembles GMod's Lua methods by name, out of a win64 server.dll or a linux64 server.so.

    uv run read_methods.py BINARY NAME[@SKIP][:BYTES] ...    a method's code (every class's of that name)
    uv run read_methods.py BINARY 0xRVA[:BYTES] ...          the code at an address
"""
import struct
import sys

import capstone

FUNCTION_AFTER_NAME = 16


class Binary:
    """A binary laid out as loaded, its addresses relative to its base."""

    def __init__(self, path):
        data = open(path, "rb").read()
        self.elf = data[:4] == b"\x7fELF"
        (self._map_elf if self.elf else self._map_pe)(data)

    def _map_pe(self, data):
        pe = struct.unpack_from("<I", data, 0x3C)[0]
        count, optional = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
        self.base = struct.unpack_from("<Q", data, pe + 24 + 24)[0]
        size = struct.unpack_from("<I", data, pe + 24 + 56)[0]
        self.memory, self.code = bytearray(size), []
        for i in range(count):
            at = pe + 24 + optional + 40 * i
            virtual, rva, raw, start = struct.unpack_from("<IIII", data, at + 8)
            flags = struct.unpack_from("<I", data, at + 36)[0]
            n = min(raw, virtual)
            self.memory[rva:rva + n] = data[start:start + n]
            if flags & 0x20000000:
                self.code.append((rva, rva + n))

    def _map_elf(self, data):
        self.base = 0
        table, size, count = struct.unpack_from("<Q", data, 32)[0], *struct.unpack_from("<HH", data, 54)
        loads = []
        for i in range(count):
            kind, flags, offset, rva, _, filesz, memsz = struct.unpack_from("<IIQQQQQ", data, table + size * i)
            if kind == 1:
                loads.append((flags, offset, rva, filesz, memsz))
        self.memory = bytearray(max(rva + memsz for _, _, rva, _, memsz in loads))
        self.code = []
        for flags, offset, rva, filesz, _ in loads:
            self.memory[rva:rva + filesz] = data[offset:offset + filesz]
            if flags & 1:
                self.code.append((rva, rva + filesz))

    def is_code(self, rva):
        return any(a <= rva < b for a, b in self.code)

    def strings(self, text):
        needle, at = text.encode() + b"\0", -1
        while (at := self.memory.find(needle, at + 1)) >= 0:
            if self.elf or self.memory[at - 1] == 0:
                yield at

    def methods(self, name):
        return self._elf_methods(name) if self.elf else self._pe_methods(name)

    def _pe_methods(self, name):
        for string in self.strings(name):
            pointer, at = struct.pack("<Q", self.base + string), -1
            while (at := self.memory.find(pointer, at + 1)) >= 0:
                rva = struct.unpack_from("<Q", self.memory, at + FUNCTION_AFTER_NAME)[0] - self.base
                if self.is_code(rva):
                    yield rva

    def _elf_methods(self, name):
        """GCC fills the method tables as the library loads: the constructor takes the name's address and
        the function's close together."""
        strings = set(self.strings(name))
        for start, end in self.code:
            at = start
            while 0 <= (at := self.memory.find(b"\x48\x8d", at + 1, end)):
                if self.memory[at + 2] & 0xC7 != 5:
                    continue
                target = at + 7 + struct.unpack_from("<i", self.memory, at + 3)[0]
                if target in strings:
                    near = []
                    for other in range(at - 48, at + 64):
                        if self.memory[other] == 0x48 and self.memory[other + 1] == 0x8D and self.memory[other + 2] & 0xC7 == 5:
                            code = other + 7 + struct.unpack_from("<i", self.memory, other + 3)[0]
                            if self.is_code(code):
                                near.append(hex(code))
                    print(f"; {name} named at {at:#x}, code near: {near}")


def show(binary, rva, size):
    engine = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
    for i in engine.disasm(bytes(binary.memory[rva:rva + size]), rva):
        print(f"{i.address:#x}  {i.bytes.hex():<24} {i.mnemonic} {i.op_str}")
        if i.mnemonic == "int3":
            break


def main(path, wanted):
    binary = Binary(path)
    for want in wanted:
        name, _, size = want.partition(":")
        size = int(size or "0x100", 0)
        for rva in [int(name, 16)] if name.startswith("0x") else list(binary.methods(name) or []):
            print(f"== {name} at {rva:#x}")
            show(binary, rva, size)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
