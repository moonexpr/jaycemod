# indev-attribution-rewrite

**Question:** Can jaycemod's `indev` be rewritten without Claude attribution when a submodule's `indev` was rewritten too, so that no commit pins a submodule commit that no longer exists?

**How to run:** `python3 rewrite_with_pins.py OLDEST TIP SUBMODULE_PATH MAP_FILE`, from the repository. `MAP_FILE` holds `old new` submodule commit ids, a pair a line. It prints the new tip and moves no branch.

`bin/strip_attribution.py` keeps each commit's tree, so it cannot follow a rewritten submodule. This rebuilds each commit as that tool does (same author, committer and dates, Claude's the owner's, attribution lines out of the message) and also points the submodule's gitlink at the rewritten commit.

**Status:** answered, 2026-12-24: yes. Used once, for nextsoldier's 19 rewritten commits. Delete once `indev` is merged.
