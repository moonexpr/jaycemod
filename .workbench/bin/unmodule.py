#!/usr/bin/env python3
"""Turns a Lua module (...) file into a plain file returning a local table: unmodule.py FILE NAME."""
import re
import sys

KEYWORDS = set("and break do else elseif end false for function goto if in local nil not or repeat return then true until while".split())


def tokens(src):
    """Yields (kind, text, start) over src: comment, string, name, space, other."""
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.index(close, i) + len(close)
            else:
                j = src.find("\n", i)
                j = n if j < 0 else j
            yield "comment", src[i:j], i
            i = j
        elif c in "\"'":
            j = i + 1
            while src[j] != c:
                j += 2 if src[j] == "\\" else 1
            yield "string", src[i:j + 1], i
            i = j + 1
        elif c == "[" and re.match(r"\[=*\[", src[i:]):
            m = re.match(r"\[(=*)\[", src[i:])
            close = "]" + m.group(1) + "]"
            j = src.index(close, i) + len(close)
            yield "string", src[i:j], i
            i = j
        elif c.isalpha() or c == "_":
            m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
            yield "name", m.group(0), i
            i += len(m.group(0))
        elif c.isspace():
            m = re.match(r"\s+", src[i:])
            yield "space", m.group(0), i
            i += len(m.group(0))
        else:
            yield "other", c, i
            i += 1


def convert(src, table):
    head, sep, body = src.partition("module (...)\n")
    if not sep:
        raise SystemExit("no module (...) line")
    defined = set()
    for line in body.splitlines():
        m = re.match(r"function ([A-Za-z_]\w*)\s*\(", line)
        if m:
            defined.add(m.group(1))
            continue
        m = re.match(r"([A-Za-z_]\w*(?:\s*,\s*[A-Za-z_]\w*)*)\s*=(?!=)", line)
        if m:
            defined.update(name.strip() for name in m.group(1).split(","))
    defined -= KEYWORDS
    out, toks = [], list(tokens(body))
    depth = 0
    for k, (kind, text, _) in enumerate(toks):
        if kind == "other" and text in "{":
            depth += 1
        elif kind == "other" and text == "}":
            depth -= 1
        if kind == "name" and text in defined:
            prev = next((t for t in reversed(toks[:k]) if t[0] not in ("space", "comment")), None)
            after = next((t for t in toks[k + 1:] if t[0] not in ("space", "comment")), None)
            follow = toks[k + 1:k + 4]
            is_key = depth > 0 and after and after[1] == "=" and not "".join(t[1] for t in follow).replace(" ", "").startswith("==")
            if not (prev and prev[1] in (".", ":")) and not (prev and prev[1] == "local") and not is_key:
                text = table + "." + text
        out.append(text)
    return head + "local " + table + " = {}\n" + "".join(out).rstrip("\n") + "\n\nreturn " + table + "\n", sorted(defined)


if __name__ == "__main__":
    path, table = sys.argv[1], sys.argv[2]
    result, names = convert(open(path).read(), table)
    open(path, "w").write(result)
    print(path, ", ".join(names))
