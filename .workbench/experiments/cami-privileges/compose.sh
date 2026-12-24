#!/bin/sh
# Composes the tree the tests run in: jaycemod's own entries linked, addons/ made of the sibling checkouts.
# foundation and nextsoldier are the indev trees an earlier composite built the native modules in (same commits as
# $SCRATCH/indev's, which have no build).
SCRATCH=${SCRATCH:-/tmp/claude-0/s/013360677536/scratchpad}
J=/home/user/jaycemod
C=$SCRATCH/cami/jm
BUILT=$SCRATCH/fw-arch-foundation-wartactics/jaycemod/addons
mkdir -p "$C/addons" || exit 2
cd "$J" || exit 2
for e in * .workbench .claude .gitmodules; do
	[ "$e" = addons ] || ln -sfn "$J/$e" "$C/$e"
done
ln -sfn /home/user/sandcastle "$C/addons/sandcastle"
ln -sfn "$BUILT/foundation" "$C/addons/foundation"
ln -sfn "$BUILT/nextsoldier" "$C/addons/nextsoldier"
ln -sfn "$SCRATCH/indev/wartactics" "$C/addons/wartactics"
for r in cstrike_weapons model_viewer teamtint ulx_luadev; do ln -sfn "/home/user/$r" "$C/addons/$r"; done
for r in navgenplus sandcastle_dev vfs; do ln -sfn "$J/addons/$r" "$C/addons/$r"; done
echo "$C"
