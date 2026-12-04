"""nextbot_layout.py's check: GMod's linux64 server.so alone held to its layout record
(addons/nextsoldier/native/layout/linux64.json), on a small ELF laid out here as a record says,
and on the real server.so when NEXTSOLDIER_SERVER_SO names it."""
import copy
import json
import os
import struct
from pathlib import Path

import nextbot_layout
import pytest

REPO = Path(__file__).resolve().parents[2]
RECORD = REPO / "addons/nextsoldier/native/layout"

# The fixture's sections, each at the same address as its file offset.
TEXT, RODATA, RELRO, DATA, DYNSYM, DYNSTR, RELA, SHSTRTAB, SHDRS = (
    0x1000, 0x8000, 0x10000, 0x30000, 0x38000, 0x38100, 0x38200, 0x60000, 0x60100)
R_X86_64_64, R_X86_64_RELATIVE = 1, 8
CLASS_TYPE_INFO = "_ZTVN10__cxxabiv117__class_type_infoE"


class ElfBuilder:
    """A 64-bit ELF with what the check reads: name strings, typeinfos and vtables relocated as
    GCC's are, getters' code, and datamaps filled by DataMapInit-shaped code."""

    def __init__(self):
        self.data = bytearray(SHDRS + 64 * 16)
        self.ends = {TEXT: TEXT, RODATA: RODATA, RELRO: RELRO, DATA: DATA}
        self.relocations = []
        self.ret = self.code(b"\xC3")

    def _put(self, section, blob, align=8):
        at = -(-self.ends[section] // align) * align
        self.data[at:at + len(blob)] = blob
        self.ends[section] = at + len(blob)
        return at

    def code(self, blob):
        return self._put(TEXT, blob, 16)

    def string(self, text):
        return self._put(RODATA, text.encode() + b"\0", 1)

    def relative(self, where, value):
        struct.pack_into("<q", self.data, where, value)
        self.relocations.append((where, R_X86_64_RELATIVE, value))

    def vtables(self, itanium, tables, getters):
        """`tables` as the record has them; `getters` maps a (table, slot) to its code."""
        typeinfo = self._put(RELRO, bytes(16))
        self.relocations.append((typeinfo, R_X86_64_64 | 1 << 32, 0))
        self.relative(typeinfo + 8, self.string(itanium))
        for n, table in enumerate(tables):
            at = self._put(RELRO, bytes(16 + 8 * table["slots"] + 16))
            struct.pack_into("<q", self.data, at, -table["offset"])
            self.relative(at + 8, typeinfo)
            for slot in range(table["slots"]):
                self.relative(at + 16 + 8 * slot, getters.get((n, slot), self.ret))

    def datamap(self, name, entries):
        """`name`'s datamap_t, its entries ((type, field, offset)s) after the empty one, and its
        DataMapInit: lea rax, [rip+entries]; mov dword [rip+map+8], count; mov [rip+map], rax."""
        size = nextbot_layout.ENTRY_SIZE
        array = self._put(DATA, bytes(size * (len(entries) + 1)), 16)
        for i, (kind, field, offset) in enumerate(entries, 1):
            struct.pack_into("<i", self.data, array + i * size, kind)
            self.relative(array + i * size + 8, self.string(field))
            struct.pack_into("<i", self.data, array + i * size + 16, offset)
        datamap = self._put(DATA, bytes(32))
        self.relative(datamap + 16, self.string(name))
        at = self.ends[TEXT] = -(-self.ends[TEXT] // 16) * 16

        def rip(end, target):
            return struct.pack("<i", target - end)
        body = b"\x48\x8D\x05" + rip(at + 7, array + size)
        body += b"\xC7\x05" + rip(at + 17, datamap + 8) + struct.pack("<I", len(entries))
        body += b"\x48\x89\x05" + rip(at + 24, datamap) + b"\xC3"
        self.code(body)

    def build(self):
        names = b"\0" + CLASS_TYPE_INFO.encode() + b"\0"
        self.data[DYNSTR:DYNSTR + len(names)] = names
        symbol = struct.pack("<IBBHQQ", 1, 0x10, 0, 0, 0, 0)
        self.data[DYNSYM + 24:DYNSYM + 48] = symbol
        for i, (where, info, addend) in enumerate(self.relocations):
            struct.pack_into("<QQq", self.data, RELA + 24 * i, where, info, addend)
        rela_size = 24 * len(self.relocations)
        assert RELA + rela_size < SHSTRTAB
        sections = [("", 0, 0, 0, 0), (".text", 1, TEXT, RODATA - TEXT, 0), (".rodata", 1, RODATA, RELRO - RODATA, 0),
                    (".data.rel.ro", 1, RELRO, DATA - RELRO, 0), (".data", 1, DATA, DYNSYM - DATA, 0),
                    (".dynsym", 11, DYNSYM, 48, 6), (".dynstr", 3, DYNSTR, len(names), 0),
                    (".rela.dyn", 4, RELA, rela_size, 5), (".shstrtab", 3, SHSTRTAB, 0, 0)]
        shstr = b"\0" + b"".join(name.encode() + b"\0" for name, *_ in sections[1:])
        self.data[SHSTRTAB:SHSTRTAB + len(shstr)] = shstr
        name_at = 1
        for i, (name, kind, addr, size, link) in enumerate(sections):
            if name == ".shstrtab":
                size = len(shstr)
            entsize = 24 if kind in (4, 11) else 0
            struct.pack_into("<IIQQQQIIQQ", self.data, SHDRS + 64 * i, name_at if name else 0, kind, 0,
                             addr, addr, size, link, 0, 8, entsize)
            name_at += len(name) + 1 if name else 0
        self.data[0:7] = b"\x7fELF\x02\x01\x01"
        struct.pack_into("<Q", self.data, 0x28, SHDRS)
        struct.pack_into("<HH", self.data, 0x3C, len(sections), 8)
        return bytes(self.data)


def getter(offset):
    """`mov rax, [rdi + offset]; ret`."""
    return b"\x48\x8B\x87" + struct.pack("<i", offset) + b"\xC3"


def alive(offset):
    """GCC's IsAlive: `push rbp; cmp byte ptr [rdi + offset], 0; mov rbp, rsp; pop rbp; sete al; ret`."""
    return b"\x55\x80\xBF" + struct.pack("<i", offset) + b"\x00\x48\x89\xE5\x5D\x0F\x94\xC0\xC3"


def server(record, moved=None):
    """A server.so laid out as `record` says, `moved` overriding a field's or a datamap entry's
    offset (by its record name) or a class's tables."""
    moved = moved or {}
    elf = ElfBuilder()
    getters = {}
    for const, field in record["fields"].items():
        key, slot = nextbot_layout.FIELDS[const]
        offset = moved.get(const, field["offset"])
        body = alive(offset) if const == "ENTITY_IS_ALIVE" else getter(offset)
        getters.setdefault(key, {})[(0, record["slots"][slot]["slot"])] = elf.code(body)
    for key, saved in record["classes"].items():
        elf.vtables(saved["rtti"], moved.get(key, saved["tables"]), getters.get(key, {}))
    fields = record["datamap"]["fields"]
    elf.datamap("CBaseEntity", [(f["type"], name, moved.get(name, f["offset"])) for name, f in fields.items()])
    elf.datamap("CWidget", [(5, "m_fFlags", 0)])  # another class's entry naming a field alike
    return elf.build()


@pytest.fixture
def record():
    """The live build's layout (server.so b64e4239), in the record's shape."""
    tables = {
        "INextBotEventResponder": [(0, 43)], "IContextualQuery": [(0, 10)], "INextBotComponent": [(0, 47)],
        "INextBot": [(0, 81)], "IIntention": [(0, 55), (32, 10)], "CLuaNextBotIntention": [(0, 55), (32, 10)],
        "IVision": [(0, 74)], "CLuaNextBotVision": [(0, 75)], "IBody": [(0, 83)], "CLuaNextBotBody": [(0, 83)],
        "CKnownEntity": [(0, 21)], "Action": [(0, 92), (8, 10)], "CLuaBehaviour": [(0, 92), (8, 10)],
        "Behavior": [(0, 51), (8, 10)], "CLuaNextBot": [(0, 401), (0x2258, 81)],
        "NextBotPlayer": [(0, 613), (11624, 3), (13080, 81), (13216, 25)], "CBaseEntity": [(0, 246)],
        "CGlobalEntityList": [(0, 2)], "CGMOD_Player": [(0, 580), (11624, 3)], "ILocomotion": [(0, 104)],
        "INextBotPlayerInput": [(0, 25)],
    }
    slots = {"FIRST_CONTAINED": 2, "COMPONENT_GET_BOT": 46, "KNOWN_ENTITY": 4, "KNOWN_POSITION": 5,
             "VISION_MAX_RANGE": 59, "ENTITY_REF_EHANDLE": 3, "IS_ALIVE": 67}
    fields = {"INTENTION_BEHAVIOR": 0x28, "COMPONENT_BOT": 0x10, "BEHAVIOR_ACTION": 0x10, "ACTION_CHILD": 0x20,
              "KNOWN_HANDLE": 8, "KNOWN_POSITION_FIELD": 0xC, "LUA_VISION_RANGE": 0x260,
              "ENTITY_REF_EHANDLE": 0x42C, "ENTITY_IS_ALIVE": 0x198}
    return {
        "platform": "linux64",
        "classes": {key: {"rtti": nextbot_layout.CLASSES[key][0],
                          "tables": [{"offset": o, "slots": n} for o, n in found]} for key, found in tables.items()},
        "slots": {const: {"class": "?", "slot": slot, "function": "?"} for const, slot in slots.items()},
        "counts": {"ACTION_SLOTS": 92, "QUERY_SLOTS": 10, "VISION_SLOTS": 74, "LUA_VISION_SLOTS": 75,
                   "BODY_SLOTS": 83, "KNOWN_SLOTS": 21, "INTENTION_SLOTS": 55, "LOCOMOTION_SLOTS": 104},
        "fields": {const: {"offset": offset} for const, offset in fields.items()},
        "subobjects": {"INEXTBOT_OFFSET": 0x2258, "PLAYER_INEXTBOT_OFFSET": 13080, "INTENTION_QUERY": 32,
                       "PLAYER_INPUT_OFFSET": 13216},
        "datamap": {"class": "CBaseEntity", "fields": {
            "m_iTeamNum": {"type": 5, "offset": 0x2D4}, "m_lifeState": {"type": 8, "offset": 0x198},
            "m_fFlags": {"type": 5, "offset": 0x1C4}, "m_iEFlags": {"type": 5, "offset": 0x1C0},
            "m_vecAbsVelocity": {"type": 3, "offset": 0x304}}},
    }


def check(record, data):
    return nextbot_layout.differences(record, nextbot_layout.observe(data, record["slots"]))


def test_check_holds_a_binary_laid_out_as_its_record(record):
    assert check(record, server(record)) == []


def test_check_names_a_moved_inextbot_offset(record):
    older = copy.deepcopy(record)
    older["classes"]["CLuaNextBot"]["tables"][1]["offset"] = 0x2250
    older["subobjects"]["INEXTBOT_OFFSET"] = 0x2250
    found = check(older, server(record))
    assert "subobject INEXTBOT_OFFSET: 0x2258 in the binary, 0x2250 in the record" in found
    assert "class CLuaNextBot table 1: at 0x2258 in the binary, 0x2250 in the record" in found
    assert len(found) == 2


def test_check_names_a_changed_slot_count(record):
    grown = {"IVision": [{"offset": 0, "slots": 75}]}
    found = check(record, server(record, grown))
    assert found == ["class IVision table 0: 75 slots in the binary, 74 in the record",
                     "count VISION_SLOTS: 75 in the binary, 74 in the record"]


def test_check_names_a_getter_reading_another_field(record):
    found = check(record, server(record, {"KNOWN_HANDLE": 0x10}))
    assert found == [("field KNOWN_HANDLE: CKnownEntity slot 4 (KNOWN_ENTITY) reads 0x10 in the binary, "
                      "0x8 in the record")]


def test_check_names_a_moved_datamap_field_and_only_the_class_own_entries(record):
    found = check(record, server(record, {"m_iTeamNum": 0x2DC}))
    assert found == ["datamap CBaseEntity.m_iTeamNum: 0x2dc in the binary, 0x2d4 in the record"]


def test_check_names_isalive_not_reading_the_datamaps_life_state(record):
    found = check(record, server(record, {"ENTITY_IS_ALIVE": 0x19C}))
    assert "field ENTITY_IS_ALIVE: CBaseEntity slot 67 (IS_ALIVE) reads 0x19c in the binary, 0x198 in the record" \
        in found
    assert "IsAlive (CBaseEntity slot 67) reads 0x19c, but the datamap has m_lifeState at 0x198" in found


def test_check_names_what_an_older_record_lacks(record):
    older = copy.deepcopy(record)
    del older["datamap"], older["classes"]["ILocomotion"], older["counts"]["LOCOMOTION_SLOTS"]
    del older["slots"]["IS_ALIVE"]
    found = check(older, server(record))
    assert "datamap: not in the record" in found
    assert "class ILocomotion: not in the record" in found
    assert "count LOCOMOTION_SLOTS: not in the record" in found
    assert "field ENTITY_IS_ALIVE: the record has no slot IS_ALIVE" in found


def test_rewrite_takes_the_binarys_offsets_and_keeps_the_names(record):
    older = copy.deepcopy(record)
    older["classes"]["CLuaNextBot"]["tables"][1]["offset"] = 0x2250
    older["subobjects"]["INEXTBOT_OFFSET"] = 0x2250
    del older["slots"]["IS_ALIVE"], older["fields"]["ENTITY_IS_ALIVE"]  # as the record before it held them
    older["slots"]["GET_NAME"] = {"class": "Action", "slot": 43, "function": "CLuaNextBotMainAction::GetName()"}
    binary = {"file": "server.so", "size": 1, "sha256": "b64e", "steam_build": 27102227}
    data = server(record)
    rewritten = nextbot_layout.rewrite(older, data, binary)
    assert rewritten["subobjects"]["INEXTBOT_OFFSET"] == 0x2258
    assert rewritten["classes"]["CLuaNextBot"]["tables"][1] == {"offset": 0x2258, "slots": 81}
    assert rewritten["slots"]["GET_NAME"] == older["slots"]["GET_NAME"]
    assert rewritten["binary"] == binary
    assert check(rewritten, data) == []


def test_rewrite_refuses_once_a_named_table_changes_its_slots(record):
    grown = server(record, {"IVision": [{"offset": 0, "slots": 75}]})
    with pytest.raises(nextbot_layout.StaleNames, match="IVision"):
        nextbot_layout.rewrite(record, grown, {})


def test_main_check_exits_1_naming_each_difference(record, tmp_path, capsys):
    older = copy.deepcopy(record)
    older["subobjects"]["INEXTBOT_OFFSET"] = 0x2250
    (tmp_path / "linux64.json").write_text(json.dumps(older))
    (tmp_path / "server.so").write_bytes(server(record))
    with pytest.raises(SystemExit) as exit:
        nextbot_layout.main(["check", str(tmp_path), str(tmp_path / "server.so")])
    assert exit.value.code == 1
    assert "subobject INEXTBOT_OFFSET: 0x2258 in the binary, 0x2250 in the record" in capsys.readouterr().out


def test_main_check_write_rewrites_the_record_then_passes(record, tmp_path, capsys):
    older = copy.deepcopy(record)
    older["subobjects"]["INEXTBOT_OFFSET"] = 0x2250
    (tmp_path / "linux64.json").write_text(json.dumps(older))
    (tmp_path / "server.so").write_bytes(server(record))
    args = ["check", str(tmp_path), str(tmp_path / "server.so")]
    with pytest.raises(SystemExit) as exit:
        nextbot_layout.main(args + ["--write"])
    assert exit.value.code == 0
    with pytest.raises(SystemExit) as exit:
        nextbot_layout.main(args)
    assert exit.value.code == 0
    assert capsys.readouterr().out.rstrip().endswith("layout unchanged")


SERVER_SO = os.environ.get("NEXTSOLDIER_SERVER_SO")


@pytest.mark.skipif(not SERVER_SO, reason="NEXTSOLDIER_SERVER_SO names no linux64 server.so")
def test_the_record_holds_the_servers_binary():
    saved = json.loads((RECORD / "linux64.json").read_text())
    observed = nextbot_layout.observe(Path(SERVER_SO).read_bytes(), saved["slots"])
    assert observed["subobjects"]["INEXTBOT_OFFSET"] == 0x2258  # 0x2250 in GMod's build 26623757
    assert observed["datamap"]["fields"]["m_fFlags"] == {"type": 5, "offset": 0x1C4}  # another class's is at 0
    assert nextbot_layout.differences(saved, observed) == []
