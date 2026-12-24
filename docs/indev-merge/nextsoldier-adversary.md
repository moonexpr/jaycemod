# Adversary on the nextsoldier "merge with conditions" verdict

Saved by the main session from the adversary's hand-back (the adversary writes no files). Head: nextsoldier indev `b8b022b`.

**Does the verdict survive?** Partly. No memory-safety defect was found in the code sampled, and several of the review's claims held on re-check. Two things do not hold: the verdict contradicts its own rubric, and none of its four conditions touches the risk the review itself ranks as open (no live run).

## Verified defects in the review

### 1. The conditions cannot catch a crash-on-unload or a win64 layout mismatch
- All four conditions are procedural (merge order, one Lua test, commit authorship, closing a PR). None runs a native binary.
- The rubric says "one failure fails the review" and "anything not checked … is reported NOT VERIFIED"; the live run is not verified and the verdict is still merge.
- The layout tests return early when no server image is present: `native/src/memory/image.rs:454-456`; sites `area_layout.rs:495,508,662,694,738`, `actor_layout.rs:320`, `last_area.rs:157,186`, `elf.rs:477`, `physics_layout.rs:145,181,210`. An unknown share of "801 passed" is vacuous for layout.
- CI (`.github/workflows/static.yml`) builds docs only: no cargo, no Lua tests.
- The branch's own plan: `docs/api-authoring-plan.md:357` "`ShouldAttack` takes a `CKnownEntity`, whose layout no check holds"; `:446` still owes the win64 firing, the parts gate end to end, and the 8v8 match.
- New layout-dependent virtual calls only a real binary can vouch for: `native/src/engine/nextbot_debug_bind.rs:129-135`; `native/src/engine/binding.rs:1031` (`should_attack`); the linux64 `Path:Update` slot and path layout (892bddb).
- The shipped artifact was never produced: `gmod.toml:65-75` ships `--release`, `native/Cargo.toml:25-27` sets `lto = true`, `panic = "unwind"`; the review ran `cargo check` for Windows and debug tests on Linux.
- Settles it: `cargo test` with `NEXTSOLDIER_SERVER_DLL` and `NEXTSOLDIER_SERVER_SO` set, then load, map change and unload on a populated server, both platforms. Should be condition 0.

### 2. "The branch adds no uncommented unsafe" rests on a count that cannot see the code
- The rubric names `unsafe` block/fn/impl; the review re-scoped to blocks.
- `unsafe fn` without a Safety section directly attached: 481 on main, 546 on indev (65 added). `unsafe fn` total 557 → 677.
- Edition 2021 with no `unsafe_op_in_unsafe_fn` lint: an `unsafe fn` body is an implicit unsafe context. Lines inside `unsafe fn` bodies: 6625 on main, 8563 on indev, about 1,940 added and invisible to the audit.
- `audit.py` accepts any `SAFETY` within 12 lines above, not a contiguous comment. On an 11-line synthetic file with one uncommented block and one undocumented `unsafe fn` it reports 0 uncommented.
- What survives: the block-level claim. A contiguous-comment audit of library code gives the same 4 uncommented blocks on main and indev.

### 3. `NextBot2Components001` is judged sound as a cross-binary ABI, but no second binary has ever called it
- Only consumer: the `probe` feature inside gmsv_nextbot2 itself (`native/src/engine/components_bind.rs:146-161,199`).
- Ownership is identified by the address of the consumer's destructor (`native/api/src/engine/components.rs:286-288`; `native/src/nb_player/override_bind.rs:1101-1108`), per component type.
- Argued, not shown: Rust does not guarantee one address per generic instance across codegen units; a differing address or a missed type leaves entries past the consumer's unload.
- Merging freezes "001" on main; fixing the ownership model later is a version bump.

### 4. Condition 1 covers source order, not the binaries
- Binaries are built by hand from local `target/` directories (`jaycemod/.workbench/gmod.toml:65-75`).
- A stale `gmsv_foundation` beside a new `gmsv_nextsoldier`: `provide_search` fails (`native/nextsoldier/src/engine/path_walker_bind.rs:108-109`), `NewPricer` returns a Lua function (`lua/nextsoldier/locomotion/path_walker.lua:170-177`), native meshsearch refuses a function (`foundation/native/src/meshsearch/bind.rs:199-203`), every war route search raises. Loud but total.

## Unverified suspicions

### 5. One guard wraps the whole unload; the only process-wide patch is restored third
- `interface_close` runs `guard("close", || unbind(), || ())` (`binding.rs:2655-2657`); `unbind` runs `nextbot_bind::close`, `override_bind::close`, then `path_compute_bind::close` (`binding.rs:3099-3101`).
- A panic in either of the first two skips restoring the shared `IPathCost::operator()` word; the restore's own failure is discarded (`path_compute_bind.rs:277`).
- Cost: every NextBot path cost call server-wide goes through a pointer into an unloaded module after the next map load (linux64 only). Settled only by an unload on a populated linux64 server.

### 6. Raw `CNavLadder*` / `CNavArea*` from a held path dereferenced every tick
- `native/src/nb_player/vinputs_bind.rs:581-607` (`climb_of`). The path is kept alive; the mesh objects are not, and NavGen+ removes and rebuilds ladders and areas.
- Not checked: whether the engine invalidates held paths when an area or ladder is destroyed. Settles it: `mp_nav_ladders` while a bot player is on a ladder leg.

### 7. Every raw-address map depends on one Lua hook (mechanism already on main)
- `EntityRemoved` added at `binding.rs:3058-3063`, handled at `1398-1442`. If another addon's hook short-circuits it, entries keyed by a freed entity address persist. Not checked against GMod's `hook.lua`.

## Attacked and held
- No reader of `FoundationNavPricers001` or `wetsands.navsearch` in live code on any of the five indev trees.
- Panics across FFI: the override thunks and `operator` are guarded; the unguarded ones read cannot panic.
- The clearance store copies areas by id and keeps no pointers.
- `interface.rs` diff is one comment.
- `NEXTBOT2_ENGINE=win64 cargo test --workspace --locked --offline` on this host: 658 + 56 + 65 passed, 0 failed (the review had not run this).
- "No test weakened" held on the sample.
- Binary-less Lua load: top-level reads of the engine are guarded.
- Eight Claude-authored commits: count is right; 16 merge-commit subjects on indev also name `claude/…` branches.

## Open asks
- Turn the `audit.py` false-negative sample into a permanent test of the audit.
- Confirm GMod's binary-module close and unload order, and whether Rust `thread_local!` destructors pin a `.so` against `dlclose` on linux64.
