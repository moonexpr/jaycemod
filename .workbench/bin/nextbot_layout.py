#!/usr/bin/env python3
"""NextSoldier's engine layout, read and checked offline: the vtable slots and field offsets
its binding uses (addons/nextsoldier/native/src/memory/layout.rs), for linux64 and win64.

GMod's linux64 server.so is stripped of its C++ symbols but keeps its RTTI, so each class's
tables are found by their typeinfo (elf_vtables.rtti_vtable). Its slots are named from TF2's
linux64 server_srv.so, which keeps its symbols and is built on the same NextBot SDK: each
GMod table is lined up with TF2's after TF2's own VScript slots (GetScriptDesc...) are
dropped, and is named only where the two then hold the same number of slots.

win64's server.dll has no symbols either. Its slots are predicted from the named linux64
tables by MSVC's rules and held against layout.rs, which was read from the DLL's code:

  - one destructor slot (Itanium has two: complete and deleting);
  - no primary-table entry for a function that overrides a secondary base's virtual
    (Itanium adds one; MSVC reaches it only through the secondary table);
  - a class's overloads of one name grouped where the first is declared, last first.

Fields are not predicted across ABIs. linux64's are read from the code of the virtual
getters that load them; win64's are layout.rs's, checked against the DLL by the crate's
tests (`cargo test` reads the CrossOver bottle's server.dll).

    nextbot_layout.py read SERVER_SO TF2_SERVER_SO SERVER_DLL [--write DIR]
    nextbot_layout.py check DIR SERVER_SO [--write]

`read` prints what disagrees and exits 1 if anything does. `check` holds a new server.so, alone,
to DIR's linux64.json: each class's tables (where each sits, by its RTTI offset-to-top, and its
slot count), the counts and subobjects (the INextBot offset) they give, each getter's field at
its recorded slot, CBaseEntity's datamap fields (from its own DataMapInit's entries) and that
its IsAlive reads m_lifeState. It names each difference and exits 1 on any. `--write` rewrites
the record's binary-read parts from this build, keeping the slots' names, and refuses once a
named table's slot count moved (rerun `read` with TF2's server_srv.so then). Run under
`uv run --with capstone`.
"""
import argparse
import hashlib
import json
import os
import re
import struct
import sys

import capstone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import source_tools  # noqa: F401  (claude-config2's source readers on sys.path)
import elf_vtables  # noqa: E402
import pe_rtti  # noqa: E402

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LAYOUT_RS = os.path.join(REPO, "addons", "nextsoldier", "native", "src", "memory", "layout.rs")

# Each class: GMod's Itanium name, MSVC's RTTI name, TF2's class whose table names its
# slots (its actor CTFBot read as CLuaNextBot), and its primary base (None at a root).
CLASSES = {
    "INextBotEventResponder": ("22INextBotEventResponder", ".?AVINextBotEventResponder@@",
                               "22INextBotEventResponder", None),
    "IContextualQuery": ("16IContextualQuery", ".?AVIContextualQuery@@", "16IContextualQuery", None),
    "INextBotComponent": ("17INextBotComponent", ".?AVINextBotComponent@@", "17INextBotComponent",
                          "INextBotEventResponder"),
    "INextBot": ("8INextBot", ".?AVINextBot@@", "8INextBot", "INextBotEventResponder"),
    "IIntention": ("10IIntention", ".?AVIIntention@@", "10IIntention", "INextBotComponent"),
    "CLuaNextBotIntention": ("N11CLuaNextBot20CLuaNextBotIntentionE",
                             ".?AVCLuaNextBotIntention@CLuaNextBot@@", "10IIntention", "IIntention"),
    "IVision": ("7IVision", ".?AVIVision@@", "7IVision", "INextBotComponent"),
    "CLuaNextBotVision": ("17CLuaNextBotVision", ".?AVCLuaNextBotVision@@", "7IVision", "IVision"),
    "IBody": ("5IBody", ".?AVIBody@@", "5IBody", "INextBotComponent"),
    "CLuaNextBotBody": ("15CLuaNextBotBody", ".?AVCLuaNextBotBody@@", "5IBody", "IBody"),
    "CKnownEntity": ("12CKnownEntity", ".?AVCKnownEntity@@", "12CKnownEntity", None),
    "Action": ("6ActionI11CLuaNextBotE", ".?AV?$Action@VCLuaNextBot@@@@", "6ActionI6CTFBotE",
               "INextBotEventResponder"),
    "CLuaBehaviour": ("13CLuaBehaviour", ".?AVCLuaBehaviour@@", "6ActionI6CTFBotE", "Action"),
    "Behavior": ("8BehaviorI11CLuaNextBotE", ".?AV?$Behavior@VCLuaNextBot@@@@", "8BehaviorI6CTFBotE",
                 "INextBotEventResponder"),
    "CLuaNextBot": ("11CLuaNextBot", ".?AVCLuaNextBot@@", None, None),
    "NextBotPlayer": ("13NextBotPlayerI12CGMOD_PlayerE", ".?AV?$NextBotPlayer@VCGMOD_Player@@@@", None, None),
    "CBaseEntity": ("11CBaseEntity", ".?AVCBaseEntity@@", None, None),
    "CGlobalEntityList": ("17CGlobalEntityList", ".?AVCGlobalEntityList@@", None, None),
    "CGMOD_Player": ("12CGMOD_Player", ".?AVCGMOD_Player@@", None, None),
    "ILocomotion": ("11ILocomotion", ".?AVILocomotion@@", None, None),
    "INextBotPlayerInput": ("19INextBotPlayerInput", ".?AVINextBotPlayerInput@@", None, None),
}

# Slots only a class of GMod's own adds past its base's, named here: TF2 has no such class.
OWN_SLOTS = {"CLuaNextBotVision": ["CLuaNextBotVision::SetMaxVisionRange(float)"]}

# TF2's concrete class naming the slots a template of its own leaves pure.
FILL = {"6ActionI6CTFBotE": "16CTFBotMainAction"}

# TF2's VScript additions, which GMod's NextBot does not have.
TF2_ONLY = re.compile(r"::(GetScriptDesc|GetScriptInstance|ScriptGet\w*)\(")

# layout.rs's slot constants: (class, method, a fragment of the overload's arguments or None).
SLOTS = {
    "DESTRUCTOR": ("Action", "~", None),
    "GET_NAME": ("Action", "GetName", None),
    "ON_START": ("Action", "OnStart", None),
    "UPDATE": ("Action", "Update", None),
    "ON_END": ("Action", "OnEnd", None),
    "ON_SUSPEND": ("Action", "OnSuspend", None),
    "ON_RESUME": ("Action", "OnResume", None),
    "INITIAL_CONTAINED": ("Action", "InitialContainedAction", None),
    "ON_STUCK": ("Action", "OnStuck", "CLuaNextBot*"),
    "ON_INJURED": ("Action", "OnInjured", "CLuaNextBot*"),
    "ON_COMMAND_STRING": ("Action", "OnCommandString", "CLuaNextBot*"),
    "SHOULD_HURRY": ("IContextualQuery", "ShouldHurry", None),
    "SHOULD_RETREAT": ("IContextualQuery", "ShouldRetreat", None),
    "RESPONDER_COMMAND_STRING": ("INextBot", "OnCommandString", None),
    "GET_BODY": ("INextBot", "GetBodyInterface", None),
    "GET_INTENTION": ("INextBot", "GetIntentionInterface", None),
    "GET_VISION": ("INextBot", "GetVisionInterface", None),
    "VISION_FOR_EACH_KNOWN": ("IVision", "ForEachKnownEntity", None),
    "VISION_PRIMARY_THREAT": ("IVision", "GetPrimaryKnownThreat", None),
    "VISION_TIME_SINCE_VISIBLE": ("IVision", "GetTimeSinceVisible", None),
    "VISION_CLOSEST_KNOWN_FILTER": ("IVision", "GetClosestKnown", "INextBotEntityFilter"),
    "VISION_CLOSEST_KNOWN": ("IVision", "GetClosestKnown", "int"),
    "VISION_KNOWN_COUNT": ("IVision", "GetKnownCount", None),
    "VISION_GET_KNOWN": ("IVision", "GetKnown", None),
    "VISION_ADD_KNOWN": ("IVision", "AddKnownEntity", None),
    "VISION_FORGET": ("IVision", "ForgetEntity", None),
    "VISION_FORGET_ALL": ("IVision", "ForgetAllKnownEntities", None),
    "VISION_MAX_RANGE": ("IVision", "GetMaxVisionRange", None),
    "VISION_MIN_RECOGNIZE": ("IVision", "GetMinRecognizeTime", None),
    "VISION_ABLE_TO_SEE_POINT": ("IVision", "IsAbleToSee", "Vector"),
    "VISION_ABLE_TO_SEE": ("IVision", "IsAbleToSee", "CBaseEntity*"),
    "VISION_IN_FOV": ("IVision", "IsInFieldOfView", "CBaseEntity*"),
    "VISION_IN_FOV_POINT": ("IVision", "IsInFieldOfView", "Vector"),
    "VISION_DEFAULT_FOV": ("IVision", "GetDefaultFieldOfView", None),
    "VISION_FOV": ("IVision", "GetFieldOfView", None),
    "VISION_SET_FOV": ("IVision", "SetFieldOfView", None),
    "VISION_CLEAR_TO_POINT": ("IVision", "IsLineOfSightClear", "Vector"),
    "VISION_CLEAR_TO": ("IVision", "IsLineOfSightClearToEntity", None),
    "VISION_LOOKING_AT": ("IVision", "IsLookingAt", "CBaseCombatCharacter"),
    "VISION_LOOKING_AT_POINT": ("IVision", "IsLookingAt", "Vector"),
    "VISION_SET_MAX_RANGE": ("CLuaNextBotVision", "SetMaxVisionRange", None),
    "KNOWN_ENTITY": ("CKnownEntity", "GetEntity", None),
    "KNOWN_POSITION": ("CKnownEntity", "GetLastKnownPosition", None),
    "KNOWN_POSITION_SEEN": ("CKnownEntity", "HasLastKnownPositionBeenSeen", None),
    "KNOWN_SINCE_KNOWN": ("CKnownEntity", "GetTimeSinceLastKnown", None),
    "KNOWN_SINCE_BECAME_KNOWN": ("CKnownEntity", "GetTimeSinceBecameKnown", None),
    "KNOWN_VISIBLE_NOW": ("CKnownEntity", "IsVisibleInFOVNow", None),
    "KNOWN_VISIBLE_RECENTLY": ("CKnownEntity", "IsVisibleRecently", None),
    "KNOWN_SINCE_BECAME_VISIBLE": ("CKnownEntity", "GetTimeSinceBecameVisible", None),
    "KNOWN_SINCE_SEEN": ("CKnownEntity", "GetTimeSinceLastSeen", None),
    "KNOWN_EVER_VISIBLE": ("CKnownEntity", "WasEverVisible", None),
    "BODY_EYE_POSITION": ("IBody", "GetEyePosition", None),
    "BODY_VIEW_VECTOR": ("IBody", "GetViewVector", None),
    "BODY_AIM_HEAD": ("IBody", "AimHeadTowards", "CBaseEntity*"),  # MSVC puts it before the point's
    "BODY_HEAD_ON_TARGET": ("IBody", "IsHeadAimingOnTarget", None),
    "BODY_HEAD_STEADY": ("IBody", "IsHeadSteady", None),
    "BODY_START_ACTIVITY": ("IBody", "StartActivity", None),
    "BODY_ACTIVITY": ("IBody", "GetActivity", None),
    "BODY_IS_ACTIVITY": ("IBody", "IsActivity", None),
    "BODY_HULL_WIDTH": ("IBody", "GetHullWidth", None),
    "BODY_HULL_HEIGHT": ("IBody", "GetHullHeight", None),
    "BODY_STAND_HEIGHT": ("IBody", "GetStandHullHeight", None),
    "BODY_CROUCH_HEIGHT": ("IBody", "GetCrouchHullHeight", None),
    "BODY_HULL_MINS": ("IBody", "GetHullMins", None),
    "BODY_HULL_MAXS": ("IBody", "GetHullMaxs", None),
    "BODY_SOLID_MASK": ("IBody", "GetSolidMask", None),
    "BODY_COLLISION_GROUP": ("IBody", "GetCollisionGroup", None),
    "FIRST_CONTAINED": ("CLuaNextBotIntention", "FirstContainedResponder", None),
    "NEXT_CONTAINED": ("CLuaNextBotIntention", "NextContainedResponder", None),
    "INTENTION_UPDATE": ("IIntention", "Update", None),
    "INTENTION_UPKEEP": ("IIntention", "Upkeep", None),
    "COMPONENT_GET_BOT": ("IIntention", "GetBot", None),
}

# CBaseEntity's slots differ between GMod and TF2, so TF2 does not name them. These two the
# binding's Itanium constants (abi/itanium.rs) hold, proven by their bodies (reach_itanium), and
# the record keeps by the field each reads (FIELDS): (class, slot, function).
PROVEN_SLOTS = {
    "ENTITY_REF_EHANDLE": ("CBaseEntity", 3, "CBaseEntity::GetRefEHandle() const"),
    "IS_ALIVE": ("CBaseEntity", 67, "CBaseEntity::IsAlive()"),
}
# The rest are held only by their code and at bind by the Lua methods that call them.
UNNAMED = ["IS_PLAYER", "EYE_POSITION", "EYE_ANGLES"]
NOT_DERIVED = ("not in TF2's names: held by reach_itanium's tests to its body and at bind to the Lua "
               "method calling it")

# layout.rs's table sizes: (class, table index).
COUNTS = {
    "ACTION_SLOTS": ("Action", 0),
    "QUERY_SLOTS": ("Action", 1),
    "VISION_SLOTS": ("IVision", 0),
    "LUA_VISION_SLOTS": ("CLuaNextBotVision", 0),
    "BODY_SLOTS": ("IBody", 0),
    "KNOWN_SLOTS": ("CKnownEntity", 0),
    "INTENTION_SLOTS": ("IIntention", 0),
    "LOCOMOTION_SLOTS": ("ILocomotion", 0),
}

# Fields read from the code of a virtual getter: (the class whose table holds it, its slot's name
# in the record's `slots`).
FIELDS = {
    "INTENTION_BEHAVIOR": ("CLuaNextBotIntention", "FIRST_CONTAINED"),
    "COMPONENT_BOT": ("IIntention", "COMPONENT_GET_BOT"),
    "BEHAVIOR_ACTION": ("Behavior", "FIRST_CONTAINED"),
    "ACTION_CHILD": ("Action", "FIRST_CONTAINED"),
    "KNOWN_HANDLE": ("CKnownEntity", "KNOWN_ENTITY"),
    "KNOWN_POSITION_FIELD": ("CKnownEntity", "KNOWN_POSITION"),
    "LUA_VISION_RANGE": ("CLuaNextBotVision", "VISION_MAX_RANGE"),
    "ENTITY_REF_EHANDLE": ("CBaseEntity", "ENTITY_REF_EHANDLE"),
    "ENTITY_IS_ALIVE": ("CBaseEntity", "IS_ALIVE"),
}

# CBaseEntity's fields the binding reads from its datamap (memory::datamap), by fieldtype_t:
# FIELD_VECTOR 3, FIELD_INTEGER 5, FIELD_CHARACTER 8.
DATAMAP_CLASS = "CBaseEntity"
DATAMAP = {"m_iTeamNum": 5, "m_lifeState": 8, "m_fFlags": 5, "m_iEFlags": 5, "m_vecAbsVelocity": 3}
# GMod's linux64 typedescription_t: its size, and where it holds its field's name and offset (its
# type at 0). A datamap_t holds its entries at 0, their count at 8 and its class's name at 16.
ENTRY_SIZE, ENTRY_NAME, ENTRY_OFFSET = 0x68, 8, 16
MAP_COUNT, MAP_CLASS_NAME = 8, 16
# How far before a datamap's store of its entries the lea loading them, and either side of it the
# store of their count, may be.
NEAR = 0x40

# Where one class's subobject sits in another: the table of `outer` whose length is `inner`'s.
SUBOBJECTS = {
    "INEXTBOT_OFFSET": ("CLuaNextBot", "INextBot"),
    "PLAYER_INEXTBOT_OFFSET": ("NextBotPlayer", "INextBot"),
    "INTENTION_QUERY": ("IIntention", "IContextualQuery"),
    "PLAYER_INPUT_OFFSET": ("NextBotPlayer", "INextBotPlayerInput"),
}


def layout_constants(path=LAYOUT_RS):
    text = open(path).read()
    pattern = r"pub const (\w+): (?:usize|i32|u32) = (0x[0-9A-Fa-f_]+|-?\d+);"
    return {name: int(value.replace("_", ""), 0) for name, value in re.findall(pattern, text)}


def identity(path):
    data = open(path, "rb").read()
    return {"file": os.path.basename(path), "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest(), "steam_build": steam_build(path)}, data


def steam_build(path):
    """The Steam build of the install a binary is in, from its appmanifest, if it has one."""
    at = os.path.dirname(os.path.abspath(path))
    for _ in range(10):
        for manifest in ("appmanifest_4020.acf", "appmanifest_232250.acf", "appmanifest_4000.acf"):
            for root in (at, os.path.join(at, "steamapps")):
                found = os.path.join(root, manifest)
                if os.path.exists(found):
                    m = re.search(r'"buildid"\s+"(\d+)"', open(found).read())
                    return int(m.group(1)) if m else None
        at = os.path.dirname(at)
    return None


def method(pretty):
    """`A<B>::C::Get(int) const` → `Get`; `~A` for a destructor."""
    return pretty.split("(")[0].rsplit("::", 1)[-1]


def arguments(pretty):
    return pretty[pretty.find("(") + 1:pretty.rfind(")")]


class Names:
    """TF2's tables, named by their symbols and read with CLuaNextBot for its actor."""

    def __init__(self, data):
        self.elf = elf_vtables.Elf(data)
        self.cache = {}

    def tables(self, itanium):
        if itanium not in self.cache:
            tables = self.elf.vtable(itanium)
            fill = self.elf.vtable(FILL[itanium]) if itanium in FILL else []
            named = []
            for i, table in enumerate(tables):
                slots = list(table.slots)
                if i < len(fill):
                    slots = [fill[i].slots[j] if self.elf.slot_name(s) in ("__cxa_pure_virtual", "(null)")
                             and j < len(fill[i].slots) and j >= 2 else s for j, s in enumerate(slots)]
                pretty = elf_vtables.demangle([self.elf.slot_name(s) for s in slots])
                named.append([p.replace("CTFBot", "CLuaNextBot") for p in pretty])
            self.cache[itanium] = named
        return self.cache[itanium]


class Gmod:
    """GMod's linux64 server.so: its classes by RTTI, named by lining them up with TF2's."""

    def __init__(self, data, names):
        server = Server(data)
        self.elf, self.tables, self.named, self.problems = server.elf, server.tables, {}, list(server.problems)
        for key, (_, _, template, _) in CLASSES.items():
            if key in self.tables and template:
                self._name(key, names.tables(template))

    def _name(self, key, template):
        """Each table named by TF2's, without TF2's VScript slots, where the counts agree."""
        own = OWN_SLOTS.get(key, [])
        named = []
        for i, table in enumerate(self.tables[key]):
            if i >= len(template):
                named.append(None)
                continue
            kept = [p for p in template[i] if not TF2_ONLY.search(p)]
            if i == 0:
                kept = kept + own
            if len(kept) != len(table.slots):
                self.problems.append(f"{key} table {i}: GMod has {len(table.slots)} slots, "
                                     f"TF2's names {len(kept)} once its VScript slots are dropped")
                named.append(None)
                continue
            named.append(kept)
        self.named[key] = named

    def slot(self, key, name, argument, table=0):
        """The index of a class's slot named so, among its overloads by argument."""
        names = (self.named.get(key) or [None])[table]
        if names is None:
            raise LookupError(f"{key} table {table} is not named")
        hits = []
        for j, pretty in enumerate(names):
            if pretty.startswith(("non-virtual thunk", "virtual thunk")):
                continue
            if name == "~":
                if "::~" in pretty or pretty in ("(null)", "__cxa_pure_virtual"):
                    hits.append(j)
                continue
            if method(pretty) != name:
                continue
            if argument is not None and argument not in arguments(pretty).split(",")[0]:
                continue
            hits.append(j)
        if name == "~" and hits:
            return hits[0], names[hits[0]]
        if len(hits) != 1:
            raise LookupError(f"{key}::{name}({argument or ''}) matches slots {hits}")
        return hits[0], names[hits[0]]

    def msvc(self, key):
        """Each primary slot's MSVC index (None where MSVC has none), by the rules above."""
        names = self.named[key][0]
        base = CLASSES[key][3]
        mapping, start, next_index = [], 0, 0
        if base:
            mapping = self.msvc(base)
            start = len(self.named[base][0])
            next_index = 1 + max((m for m in mapping if m is not None), default=-1)
        thunked = set()
        for table in self.named[key][1:]:
            for pretty in table or []:
                for prefix in ("non-virtual thunk to ", "virtual thunk to "):
                    if pretty.startswith(prefix):
                        thunked.add(pretty[len(prefix):])
        kept, destructor = [], False
        for j in range(start, len(names)):
            if names[j] in thunked:
                continue
            if "::~" in names[j] or (names[j] == "(null)" and j - start < 2):
                if destructor:
                    continue
                destructor = True
            kept.append(j)
        result = mapping + [None] * (len(names) - start)
        placed = set()
        for j in kept:
            if j in placed:
                continue
            same = method(names[j])
            group = [j] if same in ("__cxa_pure_virtual", "(null)") else \
                [k for k in kept if method(names[k]) == same]
            for k in reversed(group):
                result[k] = next_index
                next_index += 1
                placed.add(k)
        return result


class Server:
    """GMod's linux64 server.so alone: its classes by their RTTI, the fields its getters read and
    its datamaps, with no other binary to name or predict anything."""

    def __init__(self, data):
        self.elf = elf_vtables.Elf(data)
        self.tables, self.problems = {}, []
        try:
            for key, (itanium, _, _, _) in CLASSES.items():
                try:
                    self.tables[key] = elf_vtables.rtti_vtable(self.elf, itanium)[1]
                except KeyError as why:
                    self.problems.append(f"class {key}: not in the binary ({why})")
        finally:
            # rtti_vtable caches the typeinfos by id(elf), which a later Elf may be given
            elf_vtables.TYPEINFO_CACHE.pop(id(self.elf), None)

    def field(self, key, slot):
        """The displacement of the first memory operand off this (rdi) in the getter at `slot`."""
        addr = self.tables[key][0].slots[slot][0]
        decoder = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
        decoder.detail = True
        for insn in decoder.disasm(self.elf.code(addr, 96), addr):
            for op in insn.operands:
                if op.type == capstone.x86.X86_OP_MEM and op.mem.base == capstone.x86.X86_REG_RDI:
                    return {"offset": op.mem.disp, "instruction": f"{insn.mnemonic} {insn.op_str}"}
            if insn.mnemonic in ("ret", "jmp", "call"):
                break
        raise LookupError(f"{key} slot {slot} at {addr:#x} loads nothing through rdi")

    def subobject(self, outer, inner):
        """The offset of the table of `outer` whose slot count is `inner`'s primary table's."""
        want = len(self.tables[inner][0].slots)
        hits = [t.offset for t in self.tables[outer][1:] if len(t.slots) == want]
        if len(hits) != 1:
            raise LookupError(f"{len(hits)} secondary tables of {outer} have {inner}'s {want} slots")
        return hits[0]

    def datamap(self, name):
        """The fields of DATAMAP in `name`'s own datamap, as its DataMapInit fills it in: only the
        class's entries, since another class may name a field alike (a struct's m_fFlags at 0)."""
        wanted = name.encode() + b"\0"
        strings = set()
        for sec in self.elf.sections:
            if sec.kind == 1 and sec.addr:
                blob = self.elf.data[sec.offset:sec.offset + sec.size]
                strings |= {sec.addr + m.start() for m in re.finditer(re.escape(wanted), blob)}
        maps = [where - MAP_CLASS_NAME for where, (value, _) in self.elf.relocations.items() if value in strings]
        filled = {found for datamap in maps for found in self._fills(datamap)}
        if len(filled) != 1:
            raise LookupError(f"{len(filled)} DataMapInit fill {name}'s datamap ({len(maps)} name it)")
        (entries, count), = filled
        if self._int(entries - ENTRY_SIZE) != 0 or self.elf.word(entries - ENTRY_SIZE + ENTRY_NAME)[0] != 0:
            raise LookupError(f"{name}'s entries at {entries:#x} follow no empty FIELD_VOID entry")
        found = {}
        for at in range(entries, entries + count * ENTRY_SIZE, ENTRY_SIZE):
            string = self.elf.word(at + ENTRY_NAME)[0]
            field = self.elf._cstr(self.elf.file_offset(string)) if string else ""
            if field in DATAMAP:
                found.setdefault(field, []).append({"type": self._int(at), "offset": self._int(at + ENTRY_OFFSET)})
        fields = {}
        for field in DATAMAP:
            named = found.get(field, [])
            if len(named) != 1:
                raise LookupError(f"{name}'s datamap has {len(named)} entries naming {field}")
            fields[field] = named[0]
        return fields

    def _int(self, addr):
        return struct.unpack("<i", self.elf.code(addr, 4))[0]

    def _fills(self, datamap):
        """Each (entries, count) the code stores into the datamap_t at `datamap`: `mov [rip+map],
        r64` after a `lea r64, [rip+entries]` of the same register, beside `mov dword [rip+map+8],
        count`."""
        found = set()
        for sec in self.elf.sections:
            if sec.name != ".text":
                continue
            code = self.elf.data[sec.offset:sec.offset + sec.size]
            for m in re.finditer(rb"(?=[\x48\x4C]\x89[\x05\x0D\x15\x1D\x25\x2D\x35\x3D])", code):
                at = m.start()
                register, target = _rip_relative(code, at, sec.addr)
                if target != datamap:
                    continue
                loads = [_rip_relative(code, back, sec.addr) for back in range(at - 1, max(at - NEAR, 0) - 1, -1)
                         if code[back] in (0x48, 0x4C) and code[back + 1] == 0x8D and code[back + 2] & 0xC7 == 5]
                entries = next((t for r, t in loads if r == register), None)
                counts = [struct.unpack_from("<iI", code, near + 2) for near in range(max(at - NEAR, 0), at + NEAR)
                          if code[near:near + 2] == b"\xC7\x05"
                          and sec.addr + near + 10 + struct.unpack_from("<i", code, near + 2)[0] == datamap + MAP_COUNT]
                if entries is not None and counts:
                    found.add((entries, counts[0][1]))
        return found


def _rip_relative(code, at, addr):
    """The register and the address of the REX.W, ModRM `00 reg 101` instruction at `at`."""
    rex, modrm = code[at], code[at + 2]
    return (rex & 4) << 1 | (modrm >> 3) & 7, addr + at + 7 + struct.unpack_from("<i", code, at + 3)[0]


class StaleNames(Exception):
    """A named table's slots moved: the record's names no longer line up with the binary."""


class Unread(Exception):
    """Something the record holds could not be read from the binary."""


def observe(data, slots):
    """What server.so alone says of each part the record holds, the getters read at `slots` (the
    record's), with what could not be read in `problems`."""
    server = Server(data)
    tables, problems = server.tables, list(server.problems)
    observed = {
        "classes": {key: {"rtti": CLASSES[key][0], "tables": [{"offset": t.offset, "slots": len(t.slots)}
                                                              for t in found]} for key, found in tables.items()},
        "counts": {const: len(tables[key][table].slots) for const, (key, table) in COUNTS.items()
                   if key in tables and table < len(tables[key])},
        "subobjects": {}, "fields": {}, "datamap": None, "problems": problems,
    }
    for const, (outer, inner) in SUBOBJECTS.items():
        if outer in tables and inner in tables:
            try:
                observed["subobjects"][const] = server.subobject(outer, inner)
            except LookupError as why:
                problems.append(f"subobject {const}: {why}")
    for const, (key, slot) in FIELDS.items():
        if key in tables and slot in slots:
            try:
                observed["fields"][const] = server.field(key, slots[slot]["slot"])
            except LookupError as why:
                problems.append(f"field {const}: {why}")
    try:
        observed["datamap"] = {"class": DATAMAP_CLASS, "fields": server.datamap(DATAMAP_CLASS)}
    except LookupError as why:
        problems.append(f"datamap: {why}")
    alive = observed["fields"].get("ENTITY_IS_ALIVE")
    if alive and observed["datamap"]:
        life = observed["datamap"]["fields"]["m_lifeState"]["offset"]
        if alive["offset"] != life:
            problems.append(f"IsAlive (CBaseEntity slot {slots['IS_ALIVE']['slot']}) reads {alive['offset']:#x}, "
                            f"but the datamap has m_lifeState at {life:#x}")
    return observed


def differences(saved, observed):
    """Each way the binary differs from the saved record, named, then what it could not read."""
    found = []
    recorded = saved.get("classes", {})
    for key in CLASSES:
        if key not in recorded:
            found.append(f"class {key}: not in the record")
            continue
        if key not in observed["classes"]:
            continue
        old, new = recorded[key]["tables"], observed["classes"][key]["tables"]
        if len(old) != len(new):
            found.append(f"class {key}: {len(new)} tables in the binary, {len(old)} in the record")
            continue
        for i, (was, now) in enumerate(zip(old, new)):
            if was["offset"] != now["offset"]:
                found.append(f"class {key} table {i}: at {now['offset']:#x} in the binary, "
                             f"{was['offset']:#x} in the record")
            if was["slots"] != now["slots"]:
                found.append(f"class {key} table {i}: {now['slots']} slots in the binary, {was['slots']} in the record")
    for part, label, shown in (("counts", "count", "{}"), ("subobjects", "subobject", "{:#x}")):
        names = COUNTS if part == "counts" else SUBOBJECTS
        for const in names:
            was, now = saved.get(part, {}).get(const), observed[part].get(const)
            if was is None:
                found.append(f"{label} {const}: not in the record")
            elif now is not None and now != was:
                found.append(f"{label} {const}: {shown.format(now)} in the binary, {shown.format(was)} in the record")
    for const, (key, slot) in FIELDS.items():
        if slot not in saved.get("slots", {}):
            found.append(f"field {const}: the record has no slot {slot}")
        elif const not in saved.get("fields", {}):
            found.append(f"field {const}: not in the record")
        elif const in observed["fields"]:
            was, now = saved["fields"][const]["offset"], observed["fields"][const]["offset"]
            if was != now:
                found.append(f"field {const}: {key} slot {saved['slots'][slot]['slot']} ({slot}) reads {now:#x} "
                             f"in the binary, {was:#x} in the record")
    if not saved.get("datamap"):
        found.append("datamap: not in the record")
    elif observed["datamap"]:
        name, was_fields = saved["datamap"]["class"], saved["datamap"]["fields"]
        for field, now in observed["datamap"]["fields"].items():
            was = was_fields.get(field)
            if was is None:
                found.append(f"datamap {name}.{field}: not in the record")
                continue
            if was["type"] != now["type"]:
                found.append(f"datamap {name}.{field}: type {now['type']} in the binary, {was['type']} in the record")
            if was["offset"] != now["offset"]:
                found.append(f"datamap {name}.{field}: {now['offset']:#x} in the binary, "
                             f"{was['offset']:#x} in the record")
    return found + observed["problems"]


def proven_slots():
    return {const: {"class": key, "slot": slot, "function": function}
            for const, (key, slot, function) in PROVEN_SLOTS.items()}


def record_parts(observed, slots, named=None):
    """The record's binary-read parts from what was observed, each field named by its slot's
    function (or as `named` already names it)."""
    named = named or {}
    fields = {}
    for const, field in observed["fields"].items():
        slot = FIELDS[const][1]
        source = named.get(const, {}).get("from") or slots[slot]["function"]
        fields[const] = {"offset": field["offset"], "from": source, "instruction": field["instruction"]}
    return {"classes": observed["classes"], "counts": observed["counts"], "fields": fields,
            "subobjects": observed["subobjects"], "datamap": observed["datamap"]}


def rewrite(saved, data, binary):
    """The saved record with its binary-read parts read again from `data`, its slots' names kept:
    refused (StaleNames) when a named table's slot count moved, (Unread) when a part is unread."""
    slots = {**saved["slots"], **proven_slots()}
    observed = observe(data, slots)
    moved = [key for key, cls in saved["classes"].items() if key not in observed["classes"]
             or [t["slots"] for t in cls["tables"]] != [t["slots"] for t in observed["classes"][key]["tables"]]]
    if moved:
        raise StaleNames(f"the slots of {', '.join(moved)} moved: rerun `read` with TF2's server_srv.so")
    if observed["problems"]:
        raise Unread("; ".join(observed["problems"]))
    return ordered({"platform": "linux64", "binary": binary, "names_from": saved.get("names_from"), "slots": slots,
                    **record_parts(observed, slots, saved.get("fields")),
                    "not_derived": {const: NOT_DERIVED for const in UNNAMED}, "problems": saved.get("problems", [])})


ORDER = ("platform", "binary", "names_from", "classes", "slots", "counts", "fields", "subobjects", "datamap",
         "not_derived", "problems")


def ordered(record):
    """A linux64 record's parts in the order the file keeps them."""
    return {part: record[part] for part in ORDER}


def read(server_so, tf2_so, server_dll, constants):
    gmod_id, gmod_data = identity(server_so)
    tf2_id, tf2_data = identity(tf2_so)
    win_id, win_data = identity(server_dll)
    gmod = Gmod(gmod_data, Names(tf2_data))
    linux = {"platform": "linux64", "binary": gmod_id, "names_from": tf2_id, "slots": {}}
    predicted, problems = {}, list(gmod.problems)
    maps = {}
    for const, (key, name, argument) in SLOTS.items():
        table = 0
        try:
            index, pretty = gmod.slot(key, name, argument, table)
        except LookupError as why:
            problems.append(f"{const}: {why}")
            continue
        linux["slots"][const] = {"class": key, "slot": index, "function": pretty}
        try:
            maps.setdefault(key, gmod.msvc(key))
            predicted[const] = maps[key][index]
        except (KeyError, TypeError) as why:
            problems.append(f"{const}: no MSVC prediction ({why})")
    linux["slots"].update(proven_slots())
    observed = observe(gmod_data, linux["slots"])
    linux.update(record_parts(observed, linux["slots"]))
    linux["not_derived"] = {const: NOT_DERIVED for const in UNNAMED}
    problems += observed["problems"]
    for const, (key, table) in COUNTS.items():
        if const not in linux["counts"]:
            continue
        n = linux["counts"][const]
        if table == 0 and key in gmod.named and gmod.named[key][0]:
            predicted[const] = 1 + max(m for m in maps.setdefault(key, gmod.msvc(key)) if m is not None)
        elif table > 0:
            predicted[const] = n - 1  # the secondary table's own two destructors, one on MSVC
    linux["problems"] = problems
    linux = ordered(linux)

    image = pe_rtti.Image(win_data)
    descriptors, objects, pointers = pe_rtti.type_descriptors(image), pe_rtti.locators(image), pe_rtti.vtables(image)
    win = {"platform": "win64", "binary": win_id, "classes": {}}
    for key, (_, msvc, _, _) in CLASSES.items():
        if msvc not in descriptors:
            continue
        tables = [{"offset": offset, "slots": len(pe_rtti.slots(image, table))}
                  for own, offset, _ in objects.get(descriptors[msvc], []) for table in pointers.get(own, [])]
        win["classes"][key] = {"rtti": msvc, "tables": sorted(tables, key=lambda t: (t["offset"], t["slots"]))}
    agree, disagree = [], []
    for const, value in sorted(predicted.items()):
        if const in constants:
            (agree if value == constants[const] else disagree).append((const, value, constants[const]))
    win["layout_rs"] = constants
    win["predicted_from_linux64"] = {
        "agree": [c for c, _, _ in agree],
        "disagree": [{"constant": c, "predicted": p, "layout_rs": v} for c, p, v in disagree],
    }
    return linux, win, disagree


def write(directory, record):
    os.makedirs(directory, exist_ok=True)
    path = os.path.join(directory, f"{record['platform']}.json")
    with open(path, "w") as out:
        json.dump(record, out, indent=2)
        out.write("\n")
    return path


def check(directory, server_so, rewrite_record=False):
    """Holds server.so alone to DIR's linux64.json, or rewrites the record from it: the exit code."""
    path = os.path.join(directory, "linux64.json")
    with open(path) as file:
        saved = json.load(file)
    binary, data = identity(server_so)
    print(f"{binary['file']} {binary['sha256'][:12]}… ({binary['size']} bytes, Steam build "
          f"{binary['steam_build']}) against {path}")
    if rewrite_record:
        try:
            record = rewrite(saved, data, binary)
        except (StaleNames, Unread) as why:
            print("not written:", why)
            return 1
        print("wrote", write(directory, record))
        return 0
    found = differences(saved, observe(data, saved["slots"]))
    for line in found:
        print(line)
    print("layout differs" if found else "layout unchanged")
    return 1 if found else 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    r = sub.add_parser("read")
    r.add_argument("server_so")
    r.add_argument("tf2_server_so")
    r.add_argument("server_dll")
    r.add_argument("--write")
    c = sub.add_parser("check")
    c.add_argument("directory")
    c.add_argument("server_so")
    c.add_argument("--write", action="store_true", help="rewrite the record's binary-read parts from server.so")
    args = parser.parse_args(argv)
    if args.command == "check":
        sys.exit(check(args.directory, args.server_so, args.write))
    linux, win, disagree = read(args.server_so, args.tf2_server_so, args.server_dll, layout_constants())
    for problem in linux["problems"]:
        print("problem:", problem)
    print(f"win64 slots predicted from linux64: {len(win['predicted_from_linux64']['agree'])} agree "
          f"with layout.rs, {len(disagree)} do not")
    for const, p, v in disagree:
        print(f"  {const}: predicted {p}, layout.rs {v}")
    if args.write:
        print("wrote", write(args.write, linux))
        print("wrote", write(args.write, win))
    sys.exit(1 if disagree or linux["problems"] else 0)


if __name__ == "__main__":
    main()
