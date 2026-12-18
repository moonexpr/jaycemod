#!/usr/bin/env bash
# Merges the work branch into indev and pushes it, Sandcastle first, then jaycemod's pointer to it.
#
# Usage: merge_indev.sh BRANCH [JAYCEMOD_MESSAGE]
#   Sandcastle: merges BRANCH into indev, pushes both, fast-forwards BRANCH.
#   jaycemod: points addons/sandcastle at Sandcastle's indev (skip-worktree kept), commits what is
#   staged with JAYCEMOD_MESSAGE when one is given, merges BRANCH into indev and pushes both.
#   A checkout that left addons/sandcastle an empty directory gets its symlink back.
set -euo pipefail

BRANCH=${1:?branch}
MESSAGE=${2:-}
JAYCEMOD=$(cd "$(dirname "$0")/../.." && pwd)
SANDCASTLE=/home/user/sandcastle
COMMIT=(git -c "user.name=John Chandara" -c "user.email=john.chandara@icloud.com" -c gpg.program=gpg-loopback commit -q)

merge() {
	git fetch -q origin indev
	git checkout -q indev
	git merge -q --ff-only origin/indev
	git merge -q --no-edit "$BRANCH"
	git push -q origin indev "$BRANCH"
	git checkout -q "$BRANCH"
	git merge -q --ff-only indev
}

relink() {
	if [ ! -L "$JAYCEMOD/addons/sandcastle" ]; then
		rmdir "$JAYCEMOD/addons/sandcastle"
		ln -s "$SANDCASTLE" "$JAYCEMOD/addons/sandcastle"
	fi
}

(cd "$SANDCASTLE" && merge)
SHA=$(git -C "$SANDCASTLE" rev-parse indev)

cd "$JAYCEMOD"
git update-index --no-skip-worktree addons/sandcastle
git update-index --cacheinfo "160000,$SHA,addons/sandcastle"
git update-index --skip-worktree addons/sandcastle
if [ -n "$MESSAGE" ]; then "${COMMIT[@]}" -m "$MESSAGE"; fi
merge
relink
echo "sandcastle indev $(git -C "$SANDCASTLE" log --oneline -1 indev)"
echo "jaycemod indev $(git log --oneline -1 indev)"
