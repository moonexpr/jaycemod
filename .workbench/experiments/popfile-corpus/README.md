# popfile-corpus

**Question:** How many of the population files a server can see does Sandcastle's popfile reader read, and why does it refuse the rest?

Run on a machine with a dedicated server up (`dt gmod/srcds`), from the repo's root:

    python3 .workbench/experiments/popfile-corpus/corpus.py SANDCASTLE_COMMIT [INSTANCE]

It takes the reader from that commit of `addons/sandcastle` (nothing is checked out), sends it to
the server in a Lua chunk, and prints the files parsed, those with warnings, and the refusals
grouped by reason. The server must have the global `keyvalues` (Sandcastle at a57f32a or later).

**Status:** open. 2026-12-13, 734 files (TF2's own and a community server's):

| Reader | Parsed | Refused |
|---|---|---|
| a57f32a (slice 3 as merged) | 324 | 410, Valve's `mvm_mannhattan_advanced1` among them (`WaitBeforeStarting 10s`) |
| 619c84a (as strict as TF2, no stricter) | 450, 67 with warnings | 284 |

Every one of Valve's 28 reads at 619c84a. Of the 284 still refused, 185 need KeyValues
conditionals (`CustomWeapon [$SIGSEGV] { ... }`), which neither Sandcastle's reader nor
foundation's `encoding.keyvalues` has, and about 85 use keys of the rafmod server plugin inside a
TFBot or a Tank (`UseMeleeThreatPrioritization`, `CustomEyeParticle`), where TF2 itself fails the
file. The rest are the files' own faults (a missing base file, a class that is none).
