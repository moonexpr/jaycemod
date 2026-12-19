#!/usr/bin/env python3
"""Rewrites Wetsands library files moved into Sandcastle: WS services to round_host, team numbers, modules to plain libraries.

Usage: sand_migrate.py [--lazy] [--map OLD=NEW ...] FILE...

Each FILE is rewritten in place. A `--map` names a module moved with it
(`--map includes.capture.hud=capture/hud`, `--map games.gameplay.capture.area=capture/area`),
so `WS.require ("OLD")` and `require ("OLD")` become `(GAMEMODE or GM):Include ("NEW")`.
What is left for a hand (a WS name, a published games namespace, `WS.Events.Define`) is listed
per file on stdout; the script decides nothing about it. --lazy is for a file that loads before
the gamemode has (an entity): round_host is reached through a function, `Host ().X`, never
included at the file's top level.
"""
import re
import sys

# WS services that round_host answers by the same name.
HOST = (
    "TeamOf EnemyOf BroadcastSoundscape BroadcastSoundFile BroadcastText Announce FireOutput Logger "
    "Localize PrecacheSoundscape PlaySoundscape GameplayStopped SetPlayerTeam Active State InOvertime "
    "InSetup Notify Proxy ProxyBodies KillFeedObjective FindByName KeyValues TeamNumber MembersInside "
    "TeamMembers SpawnState SpawnPoints TiedTo ExpectedPlayersIn AutoTeam BroadcastSoundscapeToOthers "
    "PlaySoundTo"
).split()

STATES = "INIT PREGAME STARTGAME PREROUND RND_RUNNING TEAM_WIN RESTART STALEMATE GAME_OVER BONUS BETWEEN_RNDS".split()

PLAIN = [
    (r"\bWS\.TEAM_RED\b", "TEAM_RED"),
    (r"\bWS\.TEAM_BLUE\b", "TEAM_BLUE"),
    (r"\bWS\.TEAM_UNASSIGNED\b", "TF_TEAM_UNASSIGNED"),
    (r"\bWS\.TEAM_SPECTATOR\b", "TEAM_SPECTATOR"),
    (r"\bWS\.TeamColor \[([^\]]+)\]", r"Host.TeamColor (\1)"),
    (r"\bWS\.TeamName \[([^\]]+)\]", r"Host.TeamName (\1)"),
    (r"\bWS\.TFHud\b", "TFHud"),
    (r"\bWS\.PlayersInside\b", "util.PlayersInside"),
    (r"\bWS\.IsAliveInGame\b", "util.IsAliveInGame"),
    (r"\bWS\.HUD:", "Host.HUD ():"),
    (r"\bWS\.HUD_ORDER\b", "Host.HUD_ORDER"),
    (r"\bWS\.Rules\b", "Host.Rules ()"),
    (r"\bWS\.MapIO\b", "Host.MapIO ()"),
    (r"\bWS\.Events\.Fire \(", "Host.Event ("),
    (r"\bWS\.Events\.Listen \(", "Host.Listen ("),
    (r'\b(?:WS\.)?require \("games\.gameplay\.rounds\.state"\)', '(GAMEMODE or GM):Include ("round_rules").STATE'),
    (r"(?<![.\w])gameplay\.rounds\b(?!\.)", '(GAMEMODE or GM):Include ("round_rules")'),
    (r"(?<![.\w])gameplay\.teams\b(?!\.)", "team_manager"),
    (
        r'\bWS\.IncludeParts \(getfenv \(1\), "includes/([a-z_]+)/"\)',
        r'include ("sandcastle/gamemode/includes/libraries.lua").Parts (getfenv (1), "sandcastle/gamemode/includes/\1/")',
    ),
]


def Migrate(text, moved, lazy=False):
    for state in STATES:
        text = re.sub(r"\bWS\.STATE\.%s\b" % state, "GR_STATE_" + state, text)
    for name in HOST:
        text = re.sub(r"\bWS\.%s\b" % name, "Host." + name, text)
    for pattern, replacement in PLAIN:
        text = re.sub(pattern, replacement, text)
    for old, new in moved.items():
        include = '(GAMEMODE or GM):Include ("%s")' % new
        text = re.sub(r'\bWS\.require \("%s"\)' % re.escape(old), lambda _: include, text)
        text = re.sub(r'\brequire \("%s"\)' % re.escape(old), lambda _: include, text)
    if re.search(r"^module \(\.\.\.\)$", text, re.M):
        text = re.sub(r"^local require = require\n", "", text, flags=re.M)
        text = re.sub(r"^module \(\.\.\.\)$", "local _M = {}\nsetfenv (1, _M)", text, count=1, flags=re.M)
        text = text.rstrip("\n") + "\n\nreturn _M\n"
    if lazy:
        text = re.sub(r"^local Host = \(GAMEMODE or GM\):Include \(\"round_host\"\)\n", "", text, flags=re.M)
        text = re.sub(r"\bHost\.(?=[A-Za-z_])", "Host ().", text)
    marker = "local function Host ()" if lazy else "local Host = "
    if "Host" in text and re.search(r"\bHost \(\)\.|\bHost\.", text) and not re.search("^" + re.escape(marker), text, re.M):
        line = (
            'local function Host () return GAMEMODE:Include ("round_host") end\n'
            if lazy
            else 'local Host = (GAMEMODE or GM):Include ("round_host")\n'
        )
        # After the leading comment block, before the first code line.
        match = re.search(r"^(?!--)(?!\s*$)", text, re.M)
        at = match.start() if match else 0
        text = text[:at] + line + text[at:]
    return text


def Leftovers(text):
    found = set(re.findall(r"\bWS\.[A-Za-z_.]+", text))
    found |= set(re.findall(r"\b(?:gameplay|system|npc)\.[a-z_]+", text))
    found |= set(re.findall(r'\brequire \("[^"]+"\)', text))
    return sorted(found)


def Main(argv):
    moved, files, lazy = {}, [], False
    it = iter(argv)
    for arg in it:
        if arg == "--lazy":
            lazy = True
        elif arg == "--map":
            old, new = next(it).split("=", 1)
            moved[old] = new
        else:
            files.append(arg)
    for path in files:
        with open(path) as f:
            text = Migrate(f.read(), moved, lazy)
        with open(path, "w") as f:
            f.write(text)
        left = Leftovers(text)
        if left:
            print(path + ": " + ", ".join(left))


if __name__ == "__main__":
    Main(sys.argv[1:])
