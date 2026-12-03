"""disasm: disassemble functions from zz_dump's JSON (name@rva -> hex bytes), up to the first ret or N instructions.

Usage: disasm.py DUMP_JSON NAME[@RVA]... [--n 40]
"""
import json
import sys

import capstone


def main():
    args = sys.argv[1:]
    n = 40
    if "--n" in args:
        i = args.index("--n")
        n = int(args[i + 1])
        del args[i:i + 2]
    dump = json.load(open(args[0]))
    md = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
    for want in args[1:]:
        for key, code in dump["methods"].items():
            if key == want or key.split("@")[0] == want:
                rva = int(key.split("@")[1], 16)
                print(f"== {key}")
                for count, ins in enumerate(md.disasm(bytes.fromhex(code), rva)):
                    print(f"  {ins.address:x}: {ins.mnemonic} {ins.op_str}")
                    if ins.mnemonic == "int3" or count >= n:
                        break


if __name__ == "__main__":
    main()
