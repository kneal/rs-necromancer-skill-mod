"""tools/release.py: the release build is the mod with the debug commands switched off (M6, Neal 2026-12-31)."""
import re
import sys
from pathlib import Path

import pytest

lupa = pytest.importorskip("lupa.lua54")

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "mods" / "Necromancy"
SCRIPTS = Path("ue4ss") / "Necromancy" / "Scripts"
sys.path.insert(0, str(ROOT / "tools"))
import release  # noqa: E402


def load_config(mod_dir: Path):
    rt = lupa.LuaRuntime()
    return rt.execute((mod_dir / SCRIPTS / "config.lua").read_text(encoding="utf-8"))


def test_the_repo_build_keeps_the_debug_commands():
    assert load_config(MOD).debugCommands is True


def test_the_release_copy_switches_them_off_and_changes_nothing_else(tmp_path):
    staged = release.stage(MOD, tmp_path)
    assert load_config(staged).debugCommands is False
    ours = (MOD / SCRIPTS / "config.lua").read_text(encoding="utf-8").splitlines()
    theirs = (staged / SCRIPTS / "config.lua").read_text(encoding="utf-8").splitlines()
    # strict: the release copy must have the same lines, so one added or dropped fails here too
    assert [(a, b) for a, b in zip(ours, theirs, strict=True) if a != b] == [
        ("    debugCommands = true,", "    debugCommands = false,")]
    for p in MOD.rglob("*"):
        rel = p.relative_to(MOD)
        if p.is_file() and rel != SCRIPTS / "config.lua" and p.name != "command.txt":
            assert (staged / rel).read_bytes() == p.read_bytes(), rel


def test_the_release_copy_has_no_command_file(tmp_path):
    staged = release.stage(MOD, tmp_path)
    assert not list(staged.rglob("command.txt"))


def test_staging_refuses_when_the_switch_is_missing(tmp_path):
    src = tmp_path / "src"
    (src / SCRIPTS).mkdir(parents=True)
    (src / SCRIPTS / "config.lua").write_text("return { tickMs = 250 }\n", encoding="utf-8")
    with pytest.raises(release.ReleaseError):
        release.stage(src, tmp_path / "out")


# Risk, documented (Neal 2026-12-31: "if gaps exist we document the risk"): app.lua needs the game to run, so this
# checks its text, not its behaviour. Every read of command.txt must sit inside the debugCommands switch.
def test_app_reads_the_command_file_only_in_a_debug_build():
    app = (MOD / SCRIPTS / "app.lua").read_text(encoding="utf-8")
    calls = [m.start() for m in re.finditer(r"(?<!function )\breadCommand\(\)", app)]
    gate = app.find("if config.debugCommands then")
    assert gate != -1 and calls
    block_end = app.find("\n    end\n", gate)
    assert all(gate < c < block_end for c in calls), "readCommand() called outside the debugCommands switch"


# --- the check before publishing a GitHub release (M6, Neal 2027-01-01): tag, version, zip and source must agree.
def make_zip(staged: Path, path: Path, change=None) -> Path:
    import zipfile
    with zipfile.ZipFile(path, "w") as z:
        for p in staged.rglob("*"):
            if p.is_file():
                rel = p.relative_to(staged).as_posix()
                data = p.read_bytes()
                if change and rel == change[0]:
                    data = change[1](data)
                z.writestr(f"RuneSchema/mods/{staged.name}/{rel}", data)
    return path


def version_of(mod_dir: Path) -> str:
    import json
    return json.loads((mod_dir / "mod.json").read_text(encoding="utf-8"))["version"]


def test_a_matching_tag_and_zip_pass(tmp_path):
    staged = release.stage(MOD, tmp_path / "stage")
    v = version_of(MOD)
    z = make_zip(staged, tmp_path / f"Necromancy-{v}.zip")
    assert release.check_release(f"v{v}", MOD, z) == []


def test_a_tag_that_isnt_the_mod_version_fails(tmp_path):
    staged = release.stage(MOD, tmp_path / "stage")
    v = version_of(MOD)
    z = make_zip(staged, tmp_path / f"Necromancy-{v}.zip")
    problems = release.check_release("v9.9.9", MOD, z)
    assert any("9.9.9" in p for p in problems)


def test_a_missing_zip_fails(tmp_path):
    assert any("not found" in p for p in release.check_release(f"v{version_of(MOD)}", MOD, tmp_path / "none.zip"))


def test_a_zip_with_the_test_commands_on_fails(tmp_path):
    staged = release.stage(MOD, tmp_path / "stage")
    v = version_of(MOD)
    on = (SCRIPTS / "config.lua").as_posix(), lambda b: b.replace(b"debugCommands = false", b"debugCommands = true")
    z = make_zip(staged, tmp_path / f"Necromancy-{v}.zip", change=on)
    assert any("config.lua" in p for p in release.check_release(f"v{v}", MOD, z))


def test_a_zip_built_from_older_source_fails(tmp_path):
    staged = release.stage(MOD, tmp_path / "stage")
    v = version_of(MOD)
    old = (SCRIPTS / "app.lua").as_posix(), lambda b: b + b"\n-- older\n"
    z = make_zip(staged, tmp_path / f"Necromancy-{v}.zip", change=old)
    assert any("app.lua" in p for p in release.check_release(f"v{v}", MOD, z))
