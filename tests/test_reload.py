"""tools/reload.py: only Lua changes go into the running game; everything else is refused untouched."""
import shutil
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import dw  # noqa: E402
import reload as tool  # noqa: E402

SCRIPT_DIR = "ue4ss/TestMod/Scripts"


@pytest.fixture
def game(tmp_path, monkeypatch):
    """TestMod installed with three scripts, and the game running."""
    src = tmp_path / "src" / "TestMod"
    (src / SCRIPT_DIR).mkdir(parents=True)
    (src / "assets").mkdir()
    (src / "assets" / "10.jsonc").write_text("{}", encoding="utf-8")
    (src / "assets" / ".gitkeep").write_text("", encoding="utf-8")
    for name in ("main", "host", "app"):
        (src / SCRIPT_DIR / f"{name}.lua").write_text(f"-- {name} 1", encoding="utf-8")
    rs_mods = tmp_path / "rs_mods"
    dest = rs_mods / "TestMod"
    shutil.copytree(src, dest, ignore=dw._ignore_dev_files)
    (dest / "ue4ss/TestMod/command.txt").write_text("5 status", encoding="utf-8")
    monkeypatch.setattr(dw, "MODS_DIR", tmp_path / "src")
    monkeypatch.setattr(dw, "installed_mod_dir", lambda cfg, mod: rs_mods / mod)
    monkeypatch.setattr(dw, "game_running", lambda: True)
    monkeypatch.setattr(dw, "_validate_or_block", lambda src, force: None)
    return src, dest


def installed(dest):
    return ((dest / SCRIPT_DIR / "app.lua").read_text(encoding="utf-8"),
            (dest / "ue4ss/TestMod/command.txt").read_text(encoding="utf-8"))


def test_copies_changed_scripts_and_sends_the_command(game):
    src, dest = game
    (src / SCRIPT_DIR / "app.lua").write_text("-- app 2", encoding="utf-8")
    tool.reload("TestMod", None)
    app, command = installed(dest)
    assert app == "-- app 2"
    assert command.endswith(" reload") and int(command.split()[0]) > 1_700_000_000_000


@pytest.mark.parametrize("rel", ["assets/10.jsonc", "assets/new.jsonc",
                                 f"{SCRIPT_DIR}/main.lua", f"{SCRIPT_DIR}/host.lua"])
def test_refuses_changes_that_need_a_restart(game, rel):
    src, dest = game
    (src / SCRIPT_DIR / "app.lua").write_text("-- app 2", encoding="utf-8")
    (src / rel).write_text("{ }", encoding="utf-8")
    with pytest.raises(dw.DwError, match="need the game closed"):
        tool.reload("TestMod", None)
    assert installed(dest) == ("-- app 1", "5 status")


def test_refuses_when_a_file_was_removed(game):
    src, dest = game
    (src / SCRIPT_DIR / "app.lua").unlink()
    with pytest.raises(dw.DwError, match="app.lua"):
        tool.reload("TestMod", None)


def test_needs_the_game_running(game, monkeypatch):
    monkeypatch.setattr(dw, "game_running", lambda: False)
    with pytest.raises(dw.DwError, match="isn't running"):
        tool.reload("TestMod", None)


def test_needs_the_mod_installed(game):
    shutil.rmtree(game[1])
    with pytest.raises(dw.DwError, match="installed first"):
        tool.reload("TestMod", None)
