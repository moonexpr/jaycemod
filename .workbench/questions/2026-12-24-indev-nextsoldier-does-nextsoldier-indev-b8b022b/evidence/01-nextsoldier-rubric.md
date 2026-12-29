# Rubric: nextsoldier indev -> main merge review

Scope: `git -C /home/user/nextsoldier diff origin/main...origin/indev` (323 commits, 364 files), indev head b8b022b.

Each criterion passes or fails on its own; one failure fails the review.

1. Themes: what the branch changes is stated, grouped from history.
2. Native safety: every `unsafe` block/fn/impl added carries a `// SAFETY:` (or `# Safety`) statement; hooks and vtable patches added are restored at unload.
3. Interface stability: `NextBot2Interface001` and `NextBot2PathPricers001` do not change shape (repr(C) struct fields, fn signatures, order) without a version bump, or every consumer is rebuilt in the same change.
4. Build: the native workspace builds (`cargo check`) against foundation's indev crate (path dependency).
5. Cross-repo: every file deleted in indev is either moved or no longer read by jaycemod/wartactics/sandcastle indev.
6. Tests: changed behaviour has tests (jaycemod tests/nextbot2_*, tests/nextsoldier_*, crates' own); no test weakened or skipped to pass.
7. Open PRs (#22, #14): effect of the merge on each is stated.
8. Repo rules (CLAUDE.md of nextsoldier): no unwrap/expect in library code, clippy -D warnings, no undocumented allow(clippy).

Anything not checked by running or reading the artifact is reported NOT VERIFIED.
