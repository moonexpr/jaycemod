#!/usr/bin/env python3
"""Count `unsafe` blocks/fns/impls in a Rust tree lacking a SAFETY statement nearby.

Usage: audit.py ROOT [--list] [--tests]
A block passes when a `SAFETY` comment (or `# Safety` doc section for an unsafe fn)
appears on the same line or in the contiguous comment/attribute/statement-prefix lines
within WINDOW lines above it. Heuristic: reports candidates, not proof.
"""
import re, sys, pathlib

WINDOW = 12
root = pathlib.Path(sys.argv[1])
show = "--list" in sys.argv
pat = re.compile(r"\bunsafe\b")
tot = miss = 0
per = {}
for p in sorted(root.rglob("*.rs")):
    if "vendor" in p.parts or "target" in p.parts:
        continue
    lines = p.read_text(errors="replace").splitlines()
    # find start of #[cfg(test)] mod to label test code
    test_from = next((i for i, l in enumerate(lines) if l.strip().startswith("#[cfg(test)]")), len(lines))
    for i, l in enumerate(lines):
        s = l.strip()
        if s.startswith("//") or not pat.search(l):
            continue
        code = l.split("//")[0]
        if not pat.search(code):
            continue
        kind = "fn" if re.search(r"unsafe\s+(extern\s+\"[^\"]*\"\s+)?fn", code) else \
               "impl" if re.search(r"unsafe\s+impl", code) else \
               "block" if re.search(r"unsafe\s*\{", code) or code.rstrip().endswith("unsafe") else "other"
        if kind == "other":
            continue
        # fn pointer types like `unsafe extern "C" fn(` inside type position: skip (no body)
        if kind == "fn" and not re.search(r"\bfn\s+\w+", code):
            continue
        tot += 1
        ctx = "\n".join(lines[max(0, i - WINDOW): i + 1])
        ok = "SAFETY" in ctx or (kind == "fn" and re.search(r"#\s*Safety", ctx))
        if not ok:
            miss += 1
            key = (str(p.relative_to(root)), "test" if i >= test_from else "lib", kind)
            per[key] = per.get(key, 0) + 1
            if show:
                print(f"{p.relative_to(root)}:{i+1}: [{'test' if i >= test_from else 'lib'}:{kind}] {s[:100]}")
print(f"TOTAL unsafe sites: {tot}; without SAFETY within {WINDOW} lines: {miss}")
agg = {}
for (f, where, kind), n in per.items():
    agg[(where, kind)] = agg.get((where, kind), 0) + n
for k, n in sorted(agg.items()):
    print(f"  {k[0]}:{k[1]} = {n}")
if "--files" in sys.argv:
    byf = {}
    for (f, where, kind), n in per.items():
        byf[f] = byf.get(f, 0) + n
    for f, n in sorted(byf.items(), key=lambda x: -x[1])[:40]:
        print(f"  {n:4d} {f}")
