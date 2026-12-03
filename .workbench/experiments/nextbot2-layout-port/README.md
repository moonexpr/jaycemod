# nextbot2-layout-port

**Question:** where did GMod 2026.12.03 (x86-64, exe build Dec 2 2026) move the classes and code
NextBot2's binding reads in win64's `server.dll`, and which of the binding's readers still read them?

**How:** the binding's own tests read a `server.dll` named by `NEXTSOLDIER_SERVER_DLL`
(`cargo test --release --workspace` in moonexpr/nextsoldier's `native/`). Where one failed,
`disasm.py` (functions from a JSON dump of name@rva to bytes) and `dll_disasm.py` (any RVA of the
DLL, or a table of pointers) disassembled the code the reader parses, with capstone
(`pip install capstone`); `../gravgun-probe/rtti_offsets.py` read subobject offsets from RTTI.

**Status:** answered, 2026-12-03. The findings and the port are in moonexpr/nextsoldier
(`docs/ARCHITECTURE.md`, "GMod 2026.12.03"); all 343 of its tests pass against the new DLL, and
base_nextbot2 binds, walks and paths on it under Wine. Delete this folder once a layout record
(`nextbot_layout.py read`) for the new build is written.
