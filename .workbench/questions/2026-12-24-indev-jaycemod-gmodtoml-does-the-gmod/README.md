# indev-jaycemod-gmodtoml: does the gmod plugin in use read indev's .workbench/gmod.toml?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-jaycemod-gmodtoml-does-the-gmod`

## What would answer it

The plugin's Project.load run on indev's tree and on main's.

## Evidence

1. ran `python3 -c 'import sys; sys.path.insert(0,"/home/user/claude-config2/plugins/gmod/bin"); from pathlib import Path; from project import Project
for root in sys.argv[1:]:
    try: p=Project.load(Path(root)); print(root, "OK", sorted(p.addons))
    except Exception as e: print(root, "REFUSED", str(e)[:200])' /tmp/claude-0/s/013360677536/scratchpad/jm-composite /home/user/jaycemod; git -C /home/user/claude-config2 log --oneline -1; git -C /home/user/jaycemod rev-parse --short HEAD`, exit 0: `evidence/01-run.txt`

## Verdict

Yes. claude-config2 3fc8878's Project.load accepts indev's file (ten addons) and refuses main's ([downloads] moved into [workshop]). The merge repairs main for the current plugin; a machine on an older plugin would need it updated first.

Cites evidence 1.
