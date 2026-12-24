# indev-foundation: on GMod's Windows server, does a Lua error raised while a userdata guard is held leave that userdata 'in use' at the sites f6d204e did not patch, and is f6d204e's own fix confirmed there?

**Status:** parked · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-foundation-on-gmod-s-windows`

## What would answer it

On the Windows dedicated server with gmsv_foundation at f6d204e: calendar:Run after a job's error runs again, and a refusal raised under a held guard (queue:PopFront on an empty queue, then any call on that queue) does not answer 'in use by a call still running'.

## Evidence

1. ran `git -C /home/user/foundation show --format='%H%n%s%n%b' --stat f6d204e; git -C /home/user/foundation show f6d204e -- native/src/bind/calendar.rs | tail -30`, exit 0: `evidence/01-run.txt`
2. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/foundation/native && echo 'guards taken:' $(grep -rnE 'userdata::(check|get)' src | wc -l) && echo 'respond( sites:' $(grep -rn 'respond(l' src | wc -l) && echo 'pure( sites:' $(grep -rn 'pure(l' src | wc -l) && sed -n 98,105p src/bind/list.rs && sed -n 100,123p src/exchange.rs && sed -n 84,106p src/userdata.rs && sed -n 330,338p src/bind/calendar.rs`, exit 0: `evidence/02-run.txt`
3. ran `cd /tmp/claude-0/s/013360677536/scratchpad/fw-arch-foundation-wartactics/jaycemod && sed -n 1,16p tests/foundation_native_boundary_test.lua && sed -n 264,274p tests/list_calendar_test.lua && git -C /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod log --format='%h %ad %s' --date=short -1 -- tests/list_calendar_test.lua`, exit 0: `evidence/03-run.txt`
4. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/foundation/native && sed -n 374,380p src/bind/list.rs && sed -n 241,244p src/bind/calendar.rs && sed -n 98,105p src/bind/list.rs`, exit 0: `evidence/04-run.txt`

## Links

- refines `2026-12-24-indev-foundation-is-foundation-origin-indev`: the calendar commit is one of the two commits under review; its fix is unverified on the platform it targets

## Where it stopped

Correction to the first parking note and to this record's would-answer: queue:PopFront never refuses (evidence 4, list.rs:98-105 answers Ok always), so it is no test of this. The real refusals raised with a guard alive are e.g. slots:Free of a slot not in use (list.rs:374-380) and calendar:System of a name taken (calendar.rs:241-244), evidence 4. f6d204e patches only calendar:Run's two raises. Same exposure on main; unverified on Windows from here; the Linux tests cannot fail for it.

**Needs:** A Windows GMod dedicated server with gmsv_foundation at f6d204e: (1) a calendar job that errors, then calendar:Run again; (2) pcall (pool.Free, pool, 99) on a list.slots pool, then pool:Alloc (). If (2) is refused as 'in use by a call still running', every raise under a guard needs the drop-before-raise, or one seam that does it.
