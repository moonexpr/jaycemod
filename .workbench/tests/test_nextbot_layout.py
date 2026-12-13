"""nextbot_layout.py's reading of NextSoldier's engine layout: a constant's value for one engine,
from a plain `pub const` of layout.rs or a row of layout.toml (one value for both engines, or
one each)."""
import pytest

pytest.importorskip("capstone")
from nextbot_layout import constants_in, rows_in  # noqa: E402

LAYOUT_RS = """
pub const RESET_SCAN: usize = 0x200;
include!(concat!(env!("OUT_DIR"), "/layout.rs"));
"""

LAYOUT_TOML = """
[layout]
# CBaseEntity::IsAlive.
IS_ALIVE = { win64 = 66, linux64 = 67, doc = "CBaseEntity::IsAlive." }
ENTITY_TEAM = { win64 = 0x2A4, linux64 = 0x2D4 }
ACTION_CLASS = { win64 = ".?AV?$Action@VCLuaNextBot@@@@", linux64 = "6ActionI11CLuaNextBotE" }
KNOWN_HANDLE = 0x08

[trace]
RAY_FLAGS = { win64 = 0, linux64 = 8 }
"""


def test_a_row_gives_each_engine_its_value():
    assert rows_in(LAYOUT_TOML, "layout", "win64")["IS_ALIVE"] == 66
    assert rows_in(LAYOUT_TOML, "layout", "linux64")["IS_ALIVE"] == 67
    assert rows_in(LAYOUT_TOML, "layout", "linux64")["ENTITY_TEAM"] == 0x2D4


def test_a_plain_row_is_every_engines():
    assert rows_in(LAYOUT_TOML, "layout", "win64")["KNOWN_HANDLE"] == 8
    assert rows_in(LAYOUT_TOML, "layout", "linux64")["KNOWN_HANDLE"] == 8


def test_a_row_is_its_tables_alone():
    assert "RAY_FLAGS" not in rows_in(LAYOUT_TOML, "layout", "linux64")
    assert rows_in(LAYOUT_TOML, "trace", "linux64") == {"RAY_FLAGS": 8}


def test_a_name_is_not_a_number():
    assert "ACTION_CLASS" not in rows_in(LAYOUT_TOML, "layout", "win64")


def test_an_engine_with_no_value_is_refused():
    with pytest.raises(KeyError):
        rows_in(LAYOUT_TOML, "layout", "linux32")


def test_a_table_the_file_lacks_is_refused():
    with pytest.raises(KeyError):
        rows_in(LAYOUT_TOML, "world", "win64")


def test_a_plain_constant_of_the_rust_file_is_read():
    assert constants_in(LAYOUT_RS) == {"RESET_SCAN": 0x200}
