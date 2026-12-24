#!/bin/sh
# Accounts for every file foundation origin/indev deletes against origin/main: an identical blob in a
# sibling indev worktree (moved), a file of the same name there (moved, changed), or gone; then lists
# what on the sibling indevs and mains still reads a name the change retires.
S=${INDEV:-/tmp/claude-0/s/013360677536/scratchpad/indev}
F=/home/user/foundation
PAT='wetsands\.navsearch|wetsands::|foundation[./]wetsands|FoundationNavPricers|Namespace \("wetsands"\)|src/wetsands|foundation/native/(vendor|build)'
echo "## deleted files (lines, path => where)"
for f in $(git -C $F diff --name-only --diff-filter=D -M origin/main...origin/indev); do
	h=$(git -C $F rev-parse origin/main:$f); lines=$(git -C $F show origin/main:$f | wc -l); found=""
	for r in nextsoldier jaycemod sandcastle wartactics; do
		m=$(git -C $S/$r ls-tree -r HEAD | awk -v h=$h '$3==h{print $4}' | head -1)
		[ -n "$m" ] && found="$found $r:$m [identical blob]"
	done
	if [ -z "$found" ]; then
		m=$(git -C $S/nextsoldier ls-files | grep -E "nextsoldier/(build/)?$(basename $f)\$" | head -1)
		[ -n "$m" ] && found=" nextsoldier:$m [same name, content differs]"
	fi
	echo "$lines $f =>${found:- GONE}"
done
echo "## renames"; git -C $F diff --name-status -M origin/main...origin/indev | grep '^R'
echo "## readers of retired names in code, sibling INDEV heads (docs excluded)"
for r in foundation wartactics nextsoldier sandcastle jaycemod; do
	echo "$r $(git -C $S/$r rev-parse --short HEAD): $(git -C $S/$r grep -nIE "$PAT" -- . ':!*.md' ':!tests/foundation_index_test.lua' | cut -c1-160 | tr '\n' ';')"
done
echo "## files reading retired names, sibling MAIN heads (what foundation indev breaks if it lands alone)"
for r in wartactics nextsoldier sandcastle jaycemod; do
	echo "$r origin/main $(git -C /home/user/$r rev-parse --short origin/main): $(git -C /home/user/$r grep -lIE "$PAT" origin/main -- '*.lua' '*.rs' | wc -l) files"
done
echo "## wartactics HOST.DetourName: provided by"
echo "sandcastle indev: $(git -C $S/sandcastle grep -nI 'DetourName' -- '*.lua' | cut -c1-120 | tr '\n' ';')"
echo "sandcastle main:  $(git -C /home/user/sandcastle grep -nI 'DetourName' origin/main -- '*.lua' | wc -l) hits"
