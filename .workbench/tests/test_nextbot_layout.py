"""nextbot_layout.py's reading of layout.rs: a constant's value for one engine, from a plain
`pub const` or a row of a platform_constants! table (win64's column, then linux64's)."""
import pytest

pytest.importorskip("capstone")
from nextbot_layout import constants_in  # noqa: E402

LAYOUT = '''
pub const RESET_SCAN: usize = 0x200;
nextbot2_api::platform_constants! {
    /// CBaseEntity::IsAlive.
    IS_ALIVE: usize = 66, 67;
    ENTITY_TEAM: usize = 0x2A4, 0x2D4;
    ACTION_CLASS: &str = ".?AV?$Action@VCLuaNextBot@@@@", "6ActionI11CLuaNextBotE";
    PLAYER_INEXTBOT_OFFSET: usize = 0x32C0,
        0x3318;
}
'''


def test_a_table_row_gives_each_engine_its_column():
    assert constants_in(LAYOUT, "win64")["IS_ALIVE"] == 66
    assert constants_in(LAYOUT, "linux64")["IS_ALIVE"] == 67
    assert constants_in(LAYOUT, "linux64")["ENTITY_TEAM"] == 0x2D4


def test_a_plain_constant_is_every_engines():
    assert constants_in(LAYOUT, "win64")["RESET_SCAN"] == constants_in(LAYOUT, "linux64")["RESET_SCAN"] == 0x200


def test_a_row_rustfmt_wrapped_is_still_read():
    assert constants_in(LAYOUT, "linux64")["PLAYER_INEXTBOT_OFFSET"] == 0x3318


def test_a_name_is_not_a_number():
    assert "ACTION_CLASS" not in constants_in(LAYOUT, "win64")


def test_an_engine_with_no_column_is_refused():
    with pytest.raises(KeyError):
        constants_in(LAYOUT, "linux32")
