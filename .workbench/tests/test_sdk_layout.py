"""sdk_layout.py: the probe it compiles and the targets it compiles it for."""
import sdk_layout


def test_probe_lays_out_the_engine_interfaces():
    # NextBot2's world (engine/world.rs) calls IEngineTrace and IVEngineServer by slot
    assert sdk_layout.PROBE_CLASSES["IEngineTrace"] == "IEngineTrace"
    assert sdk_layout.PROBE_CLASSES["IVEngineServer"] == "IVEngineServer"
    assert '#include "eiface.h"' in sdk_layout.PROBE
    assert '#include "engine/IEngineTrace.h"' in sdk_layout.PROBE
    assert "(IEngineTrace *p)" in sdk_layout.PROBE
    assert "(IVEngineServer *p)" in sdk_layout.PROBE


def test_target_itanium_is_linux64_on_a_linux_host():
    target = sdk_layout.Target.of("itanium", "Linux")
    assert target.triple == "x86_64-pc-linux-gnu"
    assert "-DLINUX" in target.defines and "-DOSX" not in target.defines


def test_target_itanium_is_the_sdks_macos_build_on_a_mac():
    target = sdk_layout.Target.of("itanium", "Darwin")
    assert target.triple == "x86_64-apple-darwin"
    assert "-DOSX" in target.defines


def test_target_msvc_is_win64_on_any_host():
    for system in ("Linux", "Darwin"):
        target = sdk_layout.Target.of("msvc", system)
        assert target.triple == "x86_64-pc-windows-msvc"
        assert "-D_WIN64" in target.defines


DUMP = """\
Vtable for 'IVEngineServer' (4 entries).
   0 | offset_to_top (0)
   1 | IVEngineServer RTTI
       -- (IVEngineServer, 0) vtable address --
   2 | void IVEngineServer::ChangeLevel(const char *, const char *) [pure]
   3 | int IVEngineServer::IsMapValid(const char *) [pure]

"""


def test_parse_vtables_reads_an_interface_without_a_destructor():
    tables = sdk_layout.parse_vtables(DUMP, "itanium")
    assert tables["IVEngineServer"] == [
        "void IVEngineServer::ChangeLevel(const char *, const char *) [pure]",
        "int IVEngineServer::IsMapValid(const char *) [pure]",
    ]
