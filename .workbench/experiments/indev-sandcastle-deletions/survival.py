"""Which of the lines sandcastle's indev deletes survive in the indev trees, by file and by defined name."""
import os, re, subprocess, sys, collections

root, repo = sys.argv[1], sys.argv[2]
REPOS = ["sandcastle", "foundation", "nextsoldier", "wartactics", "jaycemod"]

def norm(line):
    s = re.sub(r"\s+", "", line)
    return s

def significant(line):
    s = line.strip()
    return len(norm(s)) >= 14 and not s.startswith("--")

where = collections.defaultdict(set)   # normalised line -> repos
names = collections.defaultdict(set)   # identifier -> repos
for r in REPOS:
    for d, dirs, files in os.walk(os.path.join(root, r)):
        dirs[:] = [x for x in dirs if x not in (".git", "target", "vendor", "node_modules")]
        if r == "jaycemod" and "/addons/" in d + "/":
            sub = d.split("/addons/")[1].split("/")[0] if "/addons/" in d else ""
            if sub in ("sandcastle", "foundation", "nextsoldier", "wartactics"):
                continue
        for f in files:
            if not f.endswith((".lua", ".rs", ".py", ".md", ".fgd", ".txt", ".cfg")):
                continue
            try:
                text = open(os.path.join(d, f), errors="replace").read()
            except OSError:
                continue
            for line in text.splitlines():
                if significant(line):
                    where[norm(line)].add(r)
            for m in re.finditer(r"[A-Za-z_][A-Za-z0-9_]{3,}", text):
                names[m.group(0)].add(r)

def git(*a):
    return subprocess.run(["git", "-C", repo, *a], capture_output=True, text=True, errors="replace").stdout

DEF = re.compile(r"function\s+([A-Za-z_][\w.:]*)\s*\(|concommand\.Add\s*\(\s*\"([^\"]+)\"|CreateConVar\s*\(\s*\"([^\"]+)\"|util\.AddNetworkString\s*\(\s*\"([^\"]+)\"|hook\.(?:Add|Run|Call)\s*\(\s*\"([^\"]+)\"")

def report(path, lines):
    sig = [l for l in lines if significant(l)]
    kept = collections.Counter()
    gone = 0
    for l in sig:
        rs = where.get(norm(l))
        if rs:
            kept["sandcastle" if "sandcastle" in rs else sorted(rs)[0]] += 1
        else:
            gone += 1
    defs = set()
    for l in lines:
        if l.strip().startswith("--"):
            continue
        for m in DEF.finditer(l):
            n = next(g for g in m.groups() if g)
            defs.add(n)
    lost = sorted(n for n in defs if not names.get(re.split(r"[.:]", n)[-1]))
    return len(lines), len(sig), gone, dict(kept), lost

print("== deleted files (rename detection at 15%) ==")
tot = collections.Counter()
for row in git("-c", "diff.renameLimit=20000", "diff", "-M15%", "--diff-filter=D", "--name-only", "origin/main...origin/indev").split("\n"):
    if not row:
        continue
    lines = git("show", "origin/main:" + row).splitlines()
    n, sig, gone, kept, lost = report(row, lines)
    tot["lines"] += n; tot["sig"] += sig; tot["gone"] += gone
    print(f"{n:5d} sig={sig:4d} gone={gone:4d} kept={kept} {row}")
    if lost:
        print("        names with no occurrence anywhere on indev:", ", ".join(lost))
print("TOTAL", dict(tot))

print("== removed lines in modified and renamed files ==")
tot = collections.Counter()
diff = git("-c", "diff.renameLimit=20000", "diff", "-M15%", "--diff-filter=MR", "-U0", "origin/main...origin/indev")
cur, buf, out = None, [], []
def flush():
    if cur and buf:
        n, sig, gone, kept, lost = report(cur, buf)
        tot["lines"] += n; tot["sig"] += sig; tot["gone"] += gone
        out.append((gone, f"{n:5d} sig={sig:4d} gone={gone:4d} kept={kept} {cur}" + (("\n        names gone: " + ", ".join(lost)) if lost else "")))
for l in diff.splitlines():
    if l.startswith("diff --git"):
        flush(); buf = []; cur = None
    elif l.startswith("--- a/"):
        cur = l[6:]
    elif l.startswith("-") and not l.startswith("---"):
        buf.append(l[1:])
flush()
for gone, text in sorted(out, reverse=True)[:70]:
    print(text)
print("TOTAL", dict(tot), "files", len(out))
