"""Names the sandcastle addon's Lua reads on indev that nothing in the indev trees defines."""
import os, re, sys, collections
root = sys.argv[1]
SC = os.path.join(root, "sandcastle", "gamemodes")
OTHERS = [os.path.join(root, r) for r in ("foundation", "nextsoldier", "wartactics", "jaycemod/addons")]

def lua_files(base):
    for d, dirs, fs in os.walk(base):
        dirs[:] = [x for x in dirs if x not in (".git", "target", "vendor")]
        for f in fs:
            if f.endswith(".lua"):
                yield os.path.join(d, f)

def code_lines(p):
    block = False
    for i, l in enumerate(open(p, errors="replace"), 1):
        if block:
            if "]]" in l: block = False
            continue
        if re.search(r"--\[\[", l) and "]]" not in l:
            block = True
            continue
        yield i, re.sub(r"--.*$", "", l)

sc_files = list(lua_files(SC))
all_files = sc_files + [f for o in OTHERS for f in lua_files(o)]
text_all = {f: list(code_lines(f)) for f in all_files}

def check(prefix, sep=r"[.:]"):
    used = collections.defaultdict(list)
    defined = set()
    pat_use = re.compile(r"(?<![\w.:])" + re.escape(prefix) + sep + r"([A-Za-z_]\w*)")
    pat_def = [
        re.compile(r"(?<![\w.:])" + re.escape(prefix) + r"\s*[.:]\s*([A-Za-z_]\w*)\s*=[^=]"),
        re.compile(r"function\s+" + re.escape(prefix) + r"\s*[.:]\s*([A-Za-z_]\w*)"),
    ]
    for f, lines in text_all.items():
        for i, l in lines:
            for p in pat_def:
                for m in p.finditer(l): defined.add(m.group(1))
            if f in sc_files:
                for m in pat_use.finditer(l):
                    used[m.group(1)].append(f"{os.path.relpath(f, SC)}:{i}")
    return used, defined

def module_defs(path_suffixes):
    """Functions and fields a module (...) file defines at top level."""
    names = set()
    for f in sc_files:
        if any(f.endswith(s) for s in path_suffixes):
            for i, l in text_all[f]:
                m = re.match(r"\s*function\s+([A-Za-z_]\w*)\s*\(", l)
                if m: names.add(m.group(1))
                m = re.match(r"([A-Za-z_]\w*)\s*=[^=]", l)
                if m: names.add(m.group(1))
    return names

print("== WS.<name> read in sandcastle addon, defined nowhere ==")
used, defined = check("WS")
for n in sorted(used):
    if n not in defined:
        print(f"  WS.{n}: {len(used[n])} reads, e.g. {used[n][:3]}")

print("== gameplay_system.<name> read, not added or defined ==")
used, defined = check("gameplay_system")
added = set()
for f in sc_files:
    for i, l in text_all[f]:
        for m in re.finditer(r'\bAdd\s*\(\s*"(\w+)"', l): added.add(m.group(1))
for n in sorted(used):
    if n not in defined and n not in added:
        print(f"  gameplay_system.{n}: {used[n][:4]}")

for mod in ("round_manager", "game_manager", "team_manager", "conditions", "tf_hud", "net2", "game_events", "gesture", "battle_brawlers", "keyvalues"):
    used, defined = check(mod, sep=r"\.")
    defs = module_defs([f"includes/modules/{mod}.lua"]) | defined
    missing = {n: v for n, v in used.items() if n not in defs}
    print(f"== {mod}: {len(used)} names read, {len(missing)} not defined in its module file ==")
    for n in sorted(missing): print(f"  {mod}.{n}: {missing[n][:3]}")

print("== GAMEMODE:Include (\"name\") with no includes/<name>.lua in either gamemode ==")
for f in sc_files:
    for i, l in text_all[f]:
        for m in re.finditer(r'[:.]Include\s*\(\s*"([^"]+)"\s*\)', l):
            n = m.group(1)
            if n.endswith(".lua"): continue
            if not any(os.path.exists(os.path.join(SC, g, "gamemode", "includes", n + ".lua")) for g in ("sandcastle", "wetsands")):
                print(f"  {os.path.relpath(f, SC)}:{i}: {n}")

print("== WS.require (\"module\") literals that resolve to no file ==")
ROOTS = {
    "includes": [os.path.join(SC, "wetsands/gamemode/includes")],
    "games": [os.path.join(SC, "wetsands/gamemode/includes"), os.path.join(SC, "wetsands/gamemode/includes/extensions")],
    "entities": [os.path.join(SC, "wetsands/entities")],
    "battle_brawlers": [os.path.join(SC, "wetsands/gamemode/battle_brawlers")],
    "gameplay": [os.path.join(SC, "wetsands/gamemode/gameplay")],
    "foundation": [os.path.join(root, "foundation/lua/foundation")],
    "wartactics": [os.path.join(root, "wartactics/lua/wartactics")],
    "nextsoldier": [os.path.join(root, "nextsoldier/lua/nextsoldier")],
    "nextbot2": [os.path.join(root, "nextsoldier/lua/nextbot2")],
    "vendor": [os.path.join(SC, "wetsands/gamemode/vendor")],
    "features": [os.path.join(SC, "wetsands/gamemode/features")],
}
seen = collections.defaultdict(list)
for f in sc_files:
    for i, l in text_all[f]:
        for m in re.finditer(r'(?:WS\.require|(?<![\w.])require)\s*\(?\s*"([\w.]+)"', l):
            seen[m.group(1)].append(f"{os.path.relpath(f, SC)}:{i}")
for n in sorted(seen):
    head, _, rest = n.partition(".")
    if head not in ROOTS:
        print(f"  ? {n} (unknown root): {seen[n][:2]}")
        continue
    rel = rest.replace(".", "/")
    ok = any(os.path.exists(os.path.join(b, rel + ".lua")) or os.path.exists(os.path.join(b, rel, "init.lua")) or (not rest and os.path.isdir(b)) for b in ROOTS[head])
    if not ok: print(f"  {n}: {len(seen[n])} sites, e.g. {seen[n][:3]}")
