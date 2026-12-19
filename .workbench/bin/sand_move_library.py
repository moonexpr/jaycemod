#!/usr/bin/env python3
"""Moves a Wetsands library (includes/<name>.lua and includes/<name>/) up into Sandcastle and rewrites it.

Usage: sand_move_library.py NAME [--keep FILE ...] [--map OLD=NEW ...]

Run from the sandcastle checkout. Every file of the library is `git mv`d from Wetsands'
`gamemode/includes/` to Sandcastle's, but a `--keep` (a file name in its folder, `soldier.lua`),
which stays Wetsands'. The root's relative includes become Sandcastle's paths, a `sh.lua` that only
defines Wetsands' events goes to Wetsands' `sh_announcer.lua`, and sand_migrate.py rewrites the
moved files, each `includes.NAME.<file>` mapped to `NAME/<file>` (more with `--map`). The library's
client files are added to Sandcastle's `init.lua`. Nothing is checked but the syntax (luajit -bl);
what is left for a hand is printed.
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
W = "gamemodes/wetsands/gamemode/includes/"
S = "gamemodes/sandcastle/gamemode/includes/"
ANNOUNCER = "gamemodes/wetsands/gamemode/sh_announcer.lua"
INIT = "gamemodes/sandcastle/gamemode/init.lua"
SERVER_ONLY = re.compile(r"^(sv|sv_.*|init)\.lua$")


def Run(*args):
    subprocess.run(args, check=True)


def Main(argv):
    name, keep, maps = argv[0], set(), []
    it = iter(argv[1:])
    for arg in it:
        if arg == "--keep":
            keep.add(next(it))
        elif arg == "--map":
            maps += ["--map", next(it)]
    folder = W + name + "/"
    files = sorted(f for f in os.listdir(folder) if f.endswith(".lua")) if os.path.isdir(folder) else []
    os.makedirs(S + name, exist_ok=True)
    moved = []
    if os.path.exists(W + name + ".lua"):
        Run("git", "mv", W + name + ".lua", S + name + ".lua")
        moved.append(S + name + ".lua")
    for f in files:
        if f in keep:
            continue
        Run("git", "mv", folder + f, S + name + "/" + f)
        moved.append(S + name + "/" + f)
    # A sh.lua of event definitions goes to Wetsands' announcer: Sandcastle's game_events need none.
    sh = S + name + "/sh.lua"
    if os.path.exists(sh):
        text = open(sh).read()
        if "WS.Events" in text and ".Define" in text:
            body = re.sub(r"^local E = WS\.Events\n", "", text, flags=re.M)
            with open(ANNOUNCER) as f:
                announcer = f.read()
            with open(ANNOUNCER, "w") as f:
                f.write(announcer.rstrip("\n") + "\n\n-- From the %s library (Sandcastle's includes/%s/).\n" % (name, name) + body)
            Run("git", "rm", "-qf", sh)
            moved.remove(sh)
    root = S + name + ".lua"
    if os.path.exists(root):
        text = open(root).read()
        prefix = "sandcastle/gamemode/includes/%s/" % name
        text = re.sub(r'include \("%s/' % re.escape(name), 'include ("' + prefix, text)
        if not os.path.exists(sh):
            text = re.sub(r'^include \("%ssh\.lua"\)\n' % re.escape(prefix), "", text, flags=re.M)
        with open(root, "w") as f:
            f.write(text)
    for f in files:
        maps += ["--map", "includes.%s.%s=%s/%s" % (name, f[:-4], name, f[:-4])]
    subprocess.run([sys.executable, os.path.join(HERE, "sand_migrate.py")] + maps + moved, check=True)
    # Client files: the root and every file not the server's alone.
    client = [p for p in moved if not SERVER_ONLY.match(os.path.basename(p))]
    with open(INIT) as f:
        init = f.read()
    lines = "".join('AddCSLuaFile ("%s")\n' % p[len("gamemodes/sandcastle/gamemode/"):] for p in client)
    lines = "".join(l for l in lines.splitlines(True) if l not in init)
    if lines:
        anchor = re.findall(r'^AddCSLuaFile \("includes/[^"]+"\)\n', init, re.M)[-1]
        at = init.rindex(anchor) + len(anchor)
        init = init[:at] + lines + init[at:]
        with open(INIT, "w") as f:
            f.write(init)
    for p in moved:
        if os.path.exists(p):
            result = subprocess.run(["luajit", "-bl", p], capture_output=True, text=True)
            if result.returncode != 0:
                print("SYNTAX " + result.stderr.strip())


if __name__ == "__main__":
    Main(sys.argv[1:])
