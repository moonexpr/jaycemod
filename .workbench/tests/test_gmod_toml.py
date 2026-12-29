"""gmod.toml: what this repo's dedicated server runs. Since Sandcastle stands
alone (no foundation, no WS), the game is Wetsands on it: the dev workbench,
foundation's globals and NextSoldier load only under Wetsands' loader."""
from pathlib import Path

import gmod_plugin  # noqa: F401  (the gmod plugin's tools on sys.path)
from project import Project

REPO = Path(__file__).resolve().parents[2]
PROJECT = Project.load(REPO)


def test_the_dev_server_runs_wetsands():
    assert PROJECT.gamemode == "wetsands", "the workbench reads WS, which Sandcastle never sets"


def test_an_addon_the_server_mounts_carries_wetsands_and_its_base():
    # GMod loads a gamemode from an addon's gamemodes/, so no GMOD_GAMEMODE_DIR is needed for either
    carried = {gamemode.name for path in PROJECT.legacy_addons.values() for gamemode in (REPO / path / "gamemodes").glob("*")
               if (gamemode / f"{gamemode.name}.txt").is_file()}
    assert {"wetsands", "sandcastle"} <= carried
