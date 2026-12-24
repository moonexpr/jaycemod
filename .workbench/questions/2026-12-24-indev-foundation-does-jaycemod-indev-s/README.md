# indev-foundation: does jaycemod indev's .workbench/bin/vendor_source_sdk.sh still vendor the Source SDK into foundation's crate, which foundation indev removed it from?

**Status:** answered · **Asked by:** claude · **Opened:** 2026-12-24 · **Id:** `2026-12-24-indev-foundation-does-jaycemod-indev-s`

## What would answer it

The script's destination path on jaycemod indev fd8acfd, set beside where the vendored SDK lives on the indev heads and the guard test that refuses it under foundation.

## Evidence

1. ran `cd /tmp/claude-0/s/013360677536/scratchpad/indev/jaycemod && git rev-parse --short HEAD && sed -n 1,11p .workbench/bin/vendor_source_sdk.sh && grep -n vendor_source_sdk .workbench/README.md && sed -n 281,296p tests/foundation_index_test.lua && ls /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native/nextsoldier/vendor && git -C /tmp/claude-0/s/013360677536/scratchpad/indev/foundation ls-files native | grep -c vendor; sed -n 9,19p /tmp/claude-0/s/013360677536/scratchpad/indev/nextsoldier/native/nextsoldier/vendor/source-sdk-2013/README.md`, exit 0: `evidence/01-run.txt`

## Links

- refines `2026-12-24-indev-jaycemod-is-origin-indev-fd8acfd`: a stale tool on jaycemod indev found while checking foundation's consumers

## Verdict

Yes: a defect in jaycemod indev (fd8acfd), not in foundation. vendor_source_sdk.sh:10 sets DEST to addons/foundation/native/vendor/source-sdk-2013 and its header and .workbench/README.md:48 say 'the files foundation's crate builds against'; the SDK is nextsoldier's now (native/nextsoldier/vendor/source-sdk-2013) and foundation indev tracks no vendor file. Run as written it re-creates the folder under foundation, and tests/foundation_index_test.lua ('no vendored SDK') then fails. Fix in jaycemod: point DEST at addons/nextsoldier/native/nextsoldier/vendor/source-sdk-2013 and reword. The vendored README moved with it unchanged and still names native/wetsands/build.rs, wetsands::source and .devtools/bin: a description to rewrite in nextsoldier. Neither blocks foundation's merge.

Cites evidence 1.
