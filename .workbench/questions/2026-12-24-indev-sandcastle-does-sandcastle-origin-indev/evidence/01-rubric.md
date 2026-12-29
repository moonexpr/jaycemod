# Rubric: sandcastle indev (6513b7e) -> main (9200a47)

One reviewer (the architect), reading the diff `origin/main...origin/indev` (106 commits, 578 files, +23215/-26872) and running cheap checks. Each criterion passes or fails alone.

1. Fast-forward: main is an ancestor of indev.
2. Every deleted line is accounted for: moved (in sandcastle or to another repo's indev) or named as gone.
3. Sandcastle's own tree reaches nothing of Wetsands (no WS, no gameplay/npc/system namespace, no games.* module name).
4. Root modules are loaded by hand-written lines, never a folder scan; every literal include/AddCSLuaFile resolves.
5. What a derived gamemode depends on has not changed shape without that being named.
6. The Lua compiles, and jaycemod indev's suites for the systems touched (games, rounds, features, ws, war) pass at the pins, Lua pass.
7. What the branch's own notes say is unchecked is either checked or put to the PROMPTER.
8. Cross-repo ordering is stated; PR #14's fate is stated.
