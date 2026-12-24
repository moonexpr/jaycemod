# indev-sandcastle-foundation: is Sandcastle, the base gamemode others derive from, meant to require the foundation addon from this merge on?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-sandcastle-foundation-is-sandcastle-the`

## What would answer it

The author's word: Sandcastle may depend on foundation (then say so in addon.json/docs and stop calling it standalone), or it must stand without it (then the 12 unguarded reads are defects to fix before main).

## Seats

- author: empty

## Evidence

1. ran `cd /home/user/sandcastle && for rev in origin/main origin/indev; do echo "== $rev: foundation globals read in gamemodes/sandcastle (comments left out)"; git grep -nE "(generator\.state_|core\.class|list\.select|math\.(geometry|scalar)|world\.snapshot|encoding\.keyvalues)" $rev -- gamemodes/sandcastle | grep -v ":\s*--" | cut -c1-170; done; echo "== indev: the rounds begin on every map at InitPostEntity and include round_rules"; git show origin/indev:gamemodes/sandcastle/gamemode/gameplay/rounds.lua | sed -n "56,73p;615,618p"; echo "== indev: what the tree still says of itself"; git grep -n "stands on no foundation" origin/indev -- gamemodes; git show origin/indev:addon.json`, exit 0: `evidence/01-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/sandcastle/gamemodes/sandcastle/gamemode && for f in includes/match_start.lua includes/round_rules/timer.lua includes/wheel/model.lua; do luajit -e "GM = { Include = function () return setmetatable ({}, { __index = function () return {} end }) end } dofile (\"$f\")" 2>&1 | head -1 | cut -c1-200; done; luajit -e "team_manager = setmetatable ({}, { __index = function () return {} end }) GM = { Include = function () return setmetatable ({}, { __index = function () return {} end }) end } dofile (\"includes/round_rules.lua\")" 2>&1 | head -1 | cut -c1-200; echo "(plain LuaJIT with no foundation globals, as a server without the foundation addon)"`, exit 0: `evidence/02-run.txt`
3. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev && grep -n "No foundation and no feature loader\|Sandcastle is a base other gamemodes derive from" jaycemod/CLAUDE.md | cut -c1-80; grep -n -o "No foundation and no feature loader[^|]\{0,200\}" jaycemod/CLAUDE.md | cut -c1-300; sed -n 3,6p jaycemod/docs/sandcastle-subsystems.md; grep -n "Sandcastle alone has not been booted" jaycemod/docs/indev-review.md; echo "== Wetsands-only entity classes Sandcastle names (by string) on indev"; cd sandcastle/gamemodes && grep -n "\"hostage_entity\"\|\"ws_proxy\"\|\"ws_projectile\"\|\"tf_spell_pickup\"\|\"tf_halloween_gift_pickup\"" sandcastle/gamemode/gameplay/hostage.lua sandcastle/gamemode/gameplay/holiday.lua sandcastle/gamemode/gameplay/payload.lua sandcastle/gamemode/editor_actions.lua sandcastle/entities/entities/base_hazard_bomb/init.lua sandcastle/gamemode/includes/builder/model.lua | cut -c1-170; ls wetsands/entities/entities | grep -E "^(hostage_entity|ws_proxy.lua|ws_projectile.lua|tf_spell_pickup.lua|tf_halloween_gift_pickup.lua)$"; ls sandcastle/entities/entities | grep -cE "^(hostage_entity|ws_proxy.lua|ws_projectile.lua|tf_spell_pickup.lua|tf_halloween_gift_pickup.lua)$"`, exit 1: `evidence/03-run.txt`
4. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod && git rev-parse --short HEAD && sed -n 26p CLAUDE.md | grep -o "No foundation and no Wetsands library[^|]*" ; git -C /home/user/jaycemod show origin/main:CLAUDE.md | grep -o "No foundation and no feature loader\." | head -1; echo "(jaycemod CLAUDE.md, the layout table row for gamemodes/sandcastle/gamemode/: indev first, main second)"`, exit 0: `evidence/04-run.txt`

## Links

- refines `2026-12-24-indev-jaycemod-unplayed-may-indev-reach`: Sandcastle alone has never been booted; this names one thing that boot would hit

## Waiting on

author: Sandcastle on indev reads foundation's globals unguarded in 8 libraries (generator.state_machine, core.class, list.select, math.scalar, math.geometry; evidence 1), where main read none; the rounds begin at InitPostEntity on every map and include round_rules, so a server with Sandcastle but no foundation addon errors on every map (evidence 2). jaycemod's CLAUDE.md on indev still says of Sandcastle 'No foundation and no Wetsands library' (evidence 4), and Sandcastle also names five Wetsands-only entity classes by string (evidence 3). Choose: (a) Sandcastle requires foundation from now on: merge, and correct CLAUDE.md, keyvalues.lua:4 and the install notes; (b) Sandcastle must stand without foundation: not mergeable until the reads are guarded or the structures embedded, as keyvalues is; (c) merge now and take (b) as follow-up work, accepting that main's Sandcastle alone is broken meanwhile. My recommendation: (a), since foundation's autorun loads on any gamemode and the subsystems plan puts services on it, but it is your product call and Club Random's install depends on it.
