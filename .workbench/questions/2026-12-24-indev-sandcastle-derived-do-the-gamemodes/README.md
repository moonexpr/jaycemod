# indev-sandcastle-derived: do the gamemodes derived from Sandcastle outside this repo (Club Random) survive the shape changes indev makes to it?

**Status:** waiting · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-sandcastle-derived-do-the-gamemodes`

## What would answer it

Club Random's tree checked against the removed names, or the author's word that it is updated with this merge or may break.

## Seats

- author: empty

## Evidence

1. file `../../../tmp/claude-0/s/013360677536/scratchpad/sc-review/shape.txt`: `evidence/01-shape.txt`
2. ran `ls /home/user; echo "(no checkout of Club Random on this machine)"; cd /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod && grep -n "Club Random" docs/indev-review.md docs/wetsands-features-retirement-plan.md CLAUDE.md | cut -c1-330`, exit 0: `evidence/02-run.txt`

## Waiting on

author: Sandcastle's own tree on indev drops what a derived gamemode could have used on main (evidence 1): GM:RoundThink, GM:GetRoundEnd, GM:PaintRound, GM:EnsureGamerules, GM:RoundWinAnnounce; the hooks OnRoundStateChanged, MatchEnd, ControlPointOwnerChanged, ControlPointSetOwner, ControlPointCaptureEnd, ControlPointCaptureInterrupted, RoundTimerTimeAdded, RoundWinAnnounce; round_manager.Think; the entities logic_sc_control_point, logic_sc_roundrules, logic_sc_timer_proxy; the convars mp_waitingforplayers_time/_cancel/_restart. The branch's own notes name Club Random twice as possibly affected (RoundThink; PathClearance must become nil; evidence 2). Club Random is not on this machine, so I could not check it. Choose: (a) Club Random is updated in step with this merge (say where); (b) it is pinned to an older Sandcastle and may lag; (c) hold the merge until it is checked against the list. My recommendation: (b) or (a); do not hold a fast-forward of five repos for a gamemode that pins its base, but someone must own the list.
