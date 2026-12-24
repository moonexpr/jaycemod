# The indev to main merge review, 2026-12-24

The reviewers' reports for the five `indev` into `main` pull requests (moonexpr/jaycemod#66,
moonexpr/sandcastle#28, moonexpr/nextsoldier#39, moonexpr/foundation#7, moonexpr/wartactics#2), as they
were handed back. The questions they raised are the records under
`.workbench/questions/2026-12-24-indev-*`.

**These describe the heads reviewed, not `indev` as it stands.** Each report names its commit. Since then:
nextsoldier's and jaycemod's `indev` were rewritten without attribution (same trees, new commit ids);
the admin controls went back to CAMI under privileges named `sandcastle_<domain><Permission>`
(moonexpr/sandcastle#29), which settles the authority finding in `jaycemod-adversary.md`; thirteen docs
gained superseded or carried-out headers; and commits landed on every `indev` that no report covers.

| File | What |
|---|---|
| `jaycemod-review.md` | The architect's review of jaycemod: merge with conditions |
| `jaycemod-adversary.md` | The case against that verdict: the admin-authority change, conditions that cannot see a client |
| `sandcastle-review.md` | Sandcastle: escalated, merge with named conditions |
| `nextsoldier-review.md`, `nextsoldier-rubric.md` | NextSoldier's review and the rubric it was held to |
| `nextsoldier-adversary.md` | The case against it: no binary run on a real server, `unsafe fn` bodies unaudited |
| `foundation-wartactics-review.md` | foundation and wartactics together |
| `docs-archive-jaycemod.md`, `docs-archive-addons.md` | Which design notes are superseded, and by what |
| `test-strategy.md` | The test engineer's answer on which kinds of tests suit systems that change this fast |

A temporary path in a report (a session scratchpad) names a composed tree that no longer exists.
