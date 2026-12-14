# What is on `indev`, for review

`indev` exists in the superproject and in each submodule changed; the superproject's `indev`
pins each at its `indev` commit. Each entry says what landed, where, and what was checked. Newest
first. Checked live means dev instance 1, ctf_2fort, 8v8 (16 soldiers), never more.

## 2026-12-13: `graph.meshsearch`, and Source's constants out of foundation

- **What:** `foundation.wetsands.navsearch` is `graph.meshsearch`, beside `graph.pathfinder` and
  `graph.search`; the `wetsands` namespace is gone. foundation's Source SDK constants (the
  generator, `build/headers.rs`, `vendor/source-sdk-2013`) moved to
  `addons/nextsoldier/native/nextsoldier`, their only reader.
- **Where:** foundation `2ecec23`, nextsoldier `dc610fb`, sandcastle `aa6288a`, wartactics
  `d6fc160`, superproject `c77dfe13`.
- **Checks:** `check_lua.sh foundation games nextsoldier navgenplus war features tooling`, both
  passes: only `cfg_defaults`, `hook_names` and `foundation_index` (`features/wheel/cl.lua`)
  fail, as before. `cargo test`: foundation 81 pass, nextsoldier and the api crate pass,
  nextbot2's 4 server-binary-pinned failures as before. Clippy clean on foundation and
  nextsoldier's crate.
- **Live:** `graph.meshsearch.New` native, `wetsands` nil, `CreateSearchWalker` a function; 16
  NPCs enlisted; `aiwar_route_parity` 40 of 40; lanes planned for both teams; no `lua_errors`.
- **To look at in review:**
  - the name `graph.meshsearch`;
  - Source's `GO_*` traverse kinds stay in it, a contract shared with `navgenplus.obstruction`;
  - callers keep the local name `NavSearch`;
  - the moved Rust was not run through `cargo fmt` (the crates are not rustfmt-clean);
  - `.workbench/experiments/routes` is marked closed, not ported.

## Known and unresolved, across what is on `indev`

- linux64 is not compiled here (no Docker, no linux target): the nextsoldier merge of the
  linux64 work with the pricer design is unverified there.
- `cargo clippy -D warnings` fails in nextbot2 files nothing here touched (`memory/image.rs`,
  `memory/elf.rs`, `nb_vision/nextbot_vision.rs`, `path_compute_linux64.rs`).
- The war's cost moves more between runs than between versions (NPCs 24.7 to 30.9 ms/s, bots
  181 to 261): a verdict needs the saved-fight bench (`aiwar_bench.py`) at 8v8.
- Single long ticks seen once or twice a run (150 to 449 ms), unexplained.
- Not checked live: a boss's paths and the setup gates' routes through the handed-in pricer.
