"""Tests for tools/dw.py. Run with `make test` or `python -m pytest -q tests`."""
from __future__ import annotations

import json
import sys
import zipfile
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import dw  # noqa: E402

REPO = Path(__file__).resolve().parent.parent


# --------------------------------------------------------------------------- helpers

def make_mod(root: Path, mod_id: str = "TestMod", manifest: dict | None = None,
             files: dict[str, str | bytes] | None = None) -> Path:
    mod = root / mod_id
    mod.mkdir(parents=True)
    m = {"format": 1, "id": mod_id, "name": mod_id, "version": "1.0.0",
         "author": "Tester", "description": "x"}
    if manifest is not None:
        m.update(manifest)
    (mod / "mod.json").write_text(json.dumps(m), encoding="utf-8")
    for rel, content in (files or {}).items():
        p = mod / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            p.write_bytes(content)
        else:
            p.write_text(content, encoding="utf-8")
    return mod


def errors_for(mod: Path) -> list[str]:
    return dw.run_validation([mod], quiet=True).errors


def ids(n: int) -> list[str]:
    return [dw.new_persistence_id() for _ in range(n)]


# --------------------------------------------------------------------------- JSONC

def test_jsonc_strips_line_and_block_comments():
    text = '// head\n{ /* inline */ "a": 1, // tail\n "b": /* multi\nline */ 2 }'
    out, trailing = dw.strip_jsonc(text)
    assert json.loads(out) == {"a": 1, "b": 2}
    assert not trailing
    assert out.count("\n") == text.count("\n"), "line numbers preserved"


def test_jsonc_keeps_comment_markers_inside_strings():
    text = '{"url": "https://example.com/x", "c": "/* not a comment */", "q": "say \\"//hi\\""}'
    out, _ = dw.strip_jsonc(text)
    assert json.loads(out) == {"url": "https://example.com/x",
                               "c": "/* not a comment */", "q": 'say "//hi"'}


def test_jsonc_trailing_commas_removed_and_reported():
    out, trailing = dw.strip_jsonc('{"a": [1, 2, ], "b": {"c": 3,\n},\n}')
    assert json.loads(out) == {"a": [1, 2], "b": {"c": 3}}
    assert trailing


def test_jsonc_comma_inside_string_not_touched():
    out, trailing = dw.strip_jsonc('{"a": ",]", "b": ", }"}')
    assert json.loads(out) == {"a": ",]", "b": ", }"}
    assert not trailing


def test_jsonc_unterminated_block_comment():
    with pytest.raises(ValueError):
        dw.strip_jsonc('{"a": 1 /* oops')


def test_duplicate_keys_rejected(tmp_path):
    p = tmp_path / "x.jsonc"
    p.write_text('{"a": 1, "a": 2}', encoding="utf-8")
    with pytest.raises(dw.DuplicateKeyError):
        dw.load_jsonc(p)


# --------------------------------------------------------------------------- runeschema.txt

def test_enable_appends_new_mod_at_end():
    out = dw.set_mod_enabled("Base : 1\nPatch : 1\n", "New", True)
    assert out == "Base : 1\nPatch : 1\nNew : 1\n"


def test_enable_keeps_order_and_position():
    out = dw.set_mod_enabled("A : 1\nB : 0\nC : 1\n", "B", True)
    assert out.splitlines() == ["A : 1", "B : 1", "C : 1"]


def test_disable_case_insensitive_and_removes_duplicates():
    text = "A : 1\nmymod : 1\nB : 1\nMYMOD : 0\nMyMod:1\n"
    out = dw.set_mod_enabled(text, "MyMod", False)
    assert out.splitlines() == ["A : 1", "MyMod : 0", "B : 1"]


def test_enable_preserves_comments_blank_lines_and_crlf():
    text = "# my list\r\nA : 1\r\n\r\nB : 0\r\n"
    out = dw.set_mod_enabled(text, "B", True)
    assert out == "# my list\r\nA : 1\r\n\r\nB : 1\r\n"


def test_enable_empty_file():
    assert dw.set_mod_enabled("", "X", True) == "X : 1\n"


def test_effective_enabled_disabled_duplicate_wins():
    assert dw.effective_enabled("X : 1\nx : 0\n", "X") is False
    assert dw.effective_enabled("X : 1\n", "x") is True
    assert dw.effective_enabled("Y : 1\n", "X") is None


# --------------------------------------------------------------------------- manifest

@pytest.mark.parametrize("mod_id", ["MyMod", "My Mod", "my_mod-2", "9Lives"])
def test_valid_mod_ids(mod_id):
    assert dw.mod_id_problem(mod_id) is None


@pytest.mark.parametrize("mod_id", ["", "_x", "-x", " x", "x ", "x.", "a/b", "a.b",
                                    "CON", "nul", "COM1", "LPT9", "é"])
def test_invalid_mod_ids(mod_id):
    assert dw.mod_id_problem(mod_id) is not None


def test_valid_mod_passes(tmp_path):
    assert errors_for(make_mod(tmp_path)) == []


def test_missing_manifest(tmp_path):
    mod = make_mod(tmp_path)
    (mod / "mod.json").unlink()
    assert any("missing mod.json" in e for e in errors_for(mod))


def test_format_must_be_1(tmp_path):
    assert any("format must be 1" in e for e in errors_for(make_mod(tmp_path, manifest={"format": 2})))


def test_id_must_match_folder_exactly(tmp_path):
    errs = errors_for(make_mod(tmp_path, "TestMod", manifest={"id": "testmod"}))
    assert any("must exactly match the folder name" in e for e in errs)


def test_banner_rules(tmp_path):
    ok = make_mod(tmp_path / "a", manifest={"banner": "art/banner.png"},
                  files={"art/banner.png": b"\x89PNG"})
    assert errors_for(ok) == []
    missing = make_mod(tmp_path / "b", manifest={"banner": "art/none.png"})
    assert any("does not exist" in e for e in errors_for(missing))
    escape = make_mod(tmp_path / "c", manifest={"banner": "../banner.png"})
    assert any("no '..'" in e for e in errors_for(escape))
    absolute = make_mod(tmp_path / "d", manifest={"banner": "C:/banner.png"})
    assert any("relative path" in e for e in errors_for(absolute))
    wrongtype = make_mod(tmp_path / "e", manifest={"banner": "art/b.gif"}, files={"art/b.gif": b"GIF"})
    assert any("PNG, JPEG or WebP" in e for e in errors_for(wrongtype))


def test_banner_size_limit(tmp_path, monkeypatch):
    monkeypatch.setattr(dw, "BANNER_MAX_BYTES", 10)
    mod = make_mod(tmp_path, manifest={"banner": "art/b.png"}, files={"art/b.png": b"x" * 11})
    assert any("under 20 MiB" in e for e in errors_for(mod))


def test_unknown_root_folder_rejected_known_allowed(tmp_path):
    mod = make_mod(tmp_path, files={"weapons/x.jsonc": "{}", "art/readme.txt": "x",
                                    "quests/.gitkeep": ""})
    errs = errors_for(mod)
    assert any("unsupported folder 'weapons'" in e for e in errs)
    assert not any("'art'" in e or "'quests'" in e for e in errs)


@pytest.mark.parametrize("rel", ["runeschema.txt", "settings/settings.ini", "dlls/main.dll",
                                 "paks/SaveGame.sav", "ue4ss/Pkg/Scripts/native.dll", "Helpy.exe"])
def test_forbidden_files(tmp_path, rel):
    mod = make_mod(tmp_path, files={rel: "x"})
    assert any("must not ship" in e for e in errors_for(mod))


def test_nested_mod_rejected(tmp_path):
    mod = make_mod(tmp_path, files={"assets/Other/mod.json": "{}"})
    assert any("nested mod.json" in e for e in errors_for(mod))


def test_placeholder_is_warning_not_error(tmp_path):
    pid = ids(1)[0]
    mod = make_mod(tmp_path, files={"assets/10.jsonc": json.dumps({
        "/Game/RuneSchema/TestMod/Items/x.x": {
            "$Clone": "REPLACE_WITH_CAPE_ITEMDATA_PATH", "PersistenceID": pid, "InternalName": "x"}})})
    rep = dw.run_validation([mod], quiet=True)
    assert rep.errors == []
    assert any("REPLACE_WITH_CAPE_ITEMDATA_PATH" in w for w in rep.warnings)


# --------------------------------------------------------------------------- PersistenceIDs

def test_new_id_format_and_uniqueness():
    generated = ids(500)
    assert len(set(generated)) == 500
    assert all(dw.id_problem(i) is None for i in generated)


@pytest.mark.parametrize("bad", ["short", "a" * 23, "AAECAwQFBgcICQoLDA0OD+", "AAECAwQFBgcICQoLDA0OD/",
                                 "AAECAwQFBgcICQoLDA0ODx", 12345, None])
def test_bad_ids(bad):
    assert dw.id_problem(bad) is not None


@pytest.mark.parametrize("sample", sorted(dw.SAMPLE_IDS))
def test_sample_ids_rejected(sample):
    assert "sample ID" in dw.id_problem(sample)


def _clone(pid, internal="x", scroll_pid=None, quest="TestMod:q"):
    item = {"$Clone": "/Game/A.A", "PersistenceID": pid, "InternalName": internal}
    if scroll_pid is not None:
        item["$QuestScroll"] = {"QuestID": quest, "PersistenceID": scroll_pid}
    return {f"/Game/RuneSchema/TestMod/Items/{internal}.{internal}": item}


def _quest(pid, qid="q"):
    return {"Id": qid, "PersistenceID": pid, "Title": "t", "Description": "d",
            "Completion": "Automatic",
            "Objective": {"Id": "o", "Type": "Acquire", "Text": "Get one.", "Item": "/Game/A.A", "Count": 1},
            "Reward": {"Item": "/Game/B.B", "Count": 1}}


def test_quest_scroll_repeating_own_id_is_allowed(tmp_path):
    a, q = ids(2)
    mod = make_mod(tmp_path, files={"assets/20.jsonc": json.dumps(_clone(a, "scroll", scroll_pid=a)),
                                    "quests/10.jsonc": json.dumps(_quest(q))})
    assert errors_for(mod) == []


def test_quest_scroll_must_match_own_id(tmp_path):
    a, b, q = ids(3)
    mod = make_mod(tmp_path, files={"assets/20.jsonc": json.dumps(_clone(a, "scroll", scroll_pid=b)),
                                    "quests/10.jsonc": json.dumps(_quest(q))})
    assert any("must repeat its own item's PersistenceID" in e for e in errors_for(mod))


def test_quest_scroll_unknown_quest(tmp_path):
    a = ids(1)[0]
    mod = make_mod(tmp_path, files={"assets/20.jsonc": json.dumps(_clone(a, "s", scroll_pid=a, quest="TestMod:nope"))})
    assert any("has no matching quest" in e for e in errors_for(mod))


def test_duplicate_id_across_objects_in_one_file(tmp_path):
    a = ids(1)[0]
    doc = {**_clone(a, "one"), **_clone(a, "two")}
    mod = make_mod(tmp_path, files={"assets/10.jsonc": json.dumps(doc)})
    assert any("already used by" in e for e in errors_for(mod))


def test_duplicate_id_item_and_quest(tmp_path):
    a = ids(1)[0]
    mod = make_mod(tmp_path, files={"assets/10.jsonc": json.dumps(_clone(a)),
                                    "quests/10.jsonc": json.dumps(_quest(a))})
    assert any("already used by" in e for e in errors_for(mod))


def test_duplicate_id_across_mods(tmp_path):
    a = ids(1)[0]
    m1 = make_mod(tmp_path, "ModOne", files={"quests/10.jsonc": json.dumps(_quest(a))})
    m2 = make_mod(tmp_path, "ModTwo", files={"quests/10.jsonc": json.dumps(_quest(a))})
    assert any("already used by" in e for e in dw.run_validation([m1, m2], quiet=True).errors)


# --------------------------------------------------------------------------- containers

@pytest.mark.parametrize("files,ok", [
    ({"paks/A.pak": b"", "paks/A.utoc": b"", "paks/A.ucas": b""}, True),
    ({"paks/A.pak": b"", "paks/A.utoc": b"", "paks/A.ucas": b"", "paks/A.sig": b""}, True),
    ({"paks/Pkg/A.pak": b"", "paks/Pkg/A.utoc": b"", "paks/Pkg/A.ucas": b""}, True),
    ({"paks/A.pak": b""}, True),                            # legacy lone pak is valid per docs
    ({"paks/A.pak": b"", "paks/A.utoc": b""}, False),       # missing .ucas
    ({"paks/A.pak": b"", "paks/A.ucas": b""}, False),       # missing .utoc
    ({"paks/A.utoc": b"", "paks/A.ucas": b""}, False),      # missing .pak
    ({"logicmods/M/M.pak": b"", "logicmods/M/M.utoc": b""}, False),
])
def test_container_sets(tmp_path, files, ok):
    mod = make_mod(tmp_path, files=files)
    errs = [e for e in errors_for(mod) if "paks" in e or "logicmods" in e]
    assert (errs == []) == ok, errs


# --------------------------------------------------------------------------- schemas

@pytest.mark.skipif(not (dw.SCHEMA_DIR / "quests.schema.json").exists(), reason="run `make schemas`")
def test_schema_rejects_objective_and_stages(tmp_path):
    q = _quest(ids(1)[0])
    assert errors_for(make_mod(tmp_path / "ok", files={"quests/10.jsonc": json.dumps(q)})) == []
    q["Stages"] = [{"Id": "s", "Objectives": [q["Objective"]]}]
    mod = make_mod(tmp_path, files={"quests/10.jsonc": json.dumps(q)})
    assert any("schema quests" in e for e in errors_for(mod))


@pytest.mark.skipif(not (dw.SCHEMA_DIR / "quests.schema.json").exists(), reason="run `make schemas`")
def test_necromancy_mod_is_valid():
    rep = dw.run_validation([REPO / "mods" / "Necromancy"], require_schemas=True, quiet=True)
    assert rep.errors == []


# --------------------------------------------------------------------------- dist

def test_dist_zip_layout(tmp_path):
    mod = make_mod(tmp_path, "Zippy", manifest={"version": "2.3.4"}, files={
        "README.md": "dev notes",
        "assets/10.jsonc": "{}",
        "assets/.gitkeep": "",
        "paks/Zippy.pak": b"p", "paks/Zippy.utoc": b"t", "paks/Zippy.ucas": b"c",
        "art/model.blend": b"b",
    })
    zpath, names = dw.build_dist(mod, tmp_path / "dist")
    assert zpath.name == "Zippy-2.3.4.zip"
    with zipfile.ZipFile(zpath) as zf:
        listed = sorted(zf.namelist())
    assert listed == sorted(names) == [
        "RuneSchema/mods/Zippy/assets/10.jsonc",
        "RuneSchema/mods/Zippy/mod.json",
        "RuneSchema/mods/Zippy/paks/Zippy.pak",
        "RuneSchema/mods/Zippy/paks/Zippy.ucas",
        "RuneSchema/mods/Zippy/paks/Zippy.utoc",
    ]


# --------------------------------------------------------------------------- install / uninstall / rollback

@pytest.fixture
def fake_game(tmp_path, monkeypatch):
    game = tmp_path / "RuneScape Dragonwilds"
    mods_root = game / "RSDragonwilds" / "Binaries" / "Win64" / "ue4ss" / "Mods"
    rs = mods_root / "RuneSchema"
    (rs / "dlls").mkdir(parents=True)
    (rs / "dlls" / "main.dll").write_bytes(b"")
    (rs / "mods").mkdir()
    (rs / "settings").mkdir()
    (rs / "mods" / "runeschema.txt").write_text("Other : 1\nTestMod : 0\nOld : 0\n", encoding="utf-8")
    (mods_root / "mods.txt").write_text("RuneSchema : 1\n", encoding="utf-8")
    saves = tmp_path / "SaveGames"
    saves.mkdir()
    (saves / "slot1.sav").write_bytes(b"save")
    chars = tmp_path / "SaveCharacters"
    chars.mkdir()
    (chars / "Hero.json").write_text("{}", encoding="utf-8")
    cfg_file = tmp_path / "config.ini"
    cfg_file.write_text(f"[paths]\ngame_dir = {game}\nsave_dir = {saves} ; {chars}\n", encoding="utf-8")
    monkeypatch.setattr(dw, "BACKUP_DIR", tmp_path / "backups")
    monkeypatch.setattr(dw, "MODS_DIR", tmp_path / "src")
    monkeypatch.setattr(dw, "game_running", lambda: False)
    src = make_mod(tmp_path / "src", files={"assets/10.jsonc": "{}", "README.md": "x",
                                            "art/x.blend": b"b"})
    return {"cfg": str(cfg_file), "rs_mods": rs / "mods", "src": src, "saves": saves}


def _enable_text(g):
    return (g["rs_mods"] / "runeschema.txt").read_text(encoding="utf-8")


def test_install_uninstall_rollback_cycle(fake_game):
    g = fake_game
    assert dw.main(["--config", g["cfg"], "install", "TestMod"]) == 0
    inst = g["rs_mods"] / "TestMod"
    assert (inst / "mod.json").is_file() and (inst / "assets" / "10.jsonc").is_file()
    assert not (inst / "README.md").exists() and not (inst / "art" / "x.blend").exists()
    assert _enable_text(g) == "Other : 1\nTestMod : 1\nOld : 0\n"
    backups = list(dw.BACKUP_DIR.iterdir())
    assert len(backups) == 1 and (backups[0] / "saves" / "SaveGames" / "slot1.sav").is_file()
    assert (backups[0] / "saves" / "SaveCharacters" / "Hero.json").is_file()
    assert (backups[0] / "runeschema.txt").read_text(encoding="utf-8").startswith("Other : 1\nTestMod : 0")

    assert dw.main(["--config", g["cfg"], "uninstall", "TestMod"]) == 0
    assert not inst.exists()
    assert _enable_text(g) == "Other : 1\nTestMod : 0\nOld : 0\n"

    # rollback restores the state captured before the uninstall (installed + enabled)
    assert dw.main(["--config", g["cfg"], "rollback", "TestMod"]) == 0
    assert (inst / "mod.json").is_file()
    assert _enable_text(g) == "Other : 1\nTestMod : 1\nOld : 0\n"
    assert (g["saves"] / "slot1.sav").read_bytes() == b"save"  # saves never auto-restored/touched


def test_install_refuses_when_game_running(fake_game, monkeypatch):
    monkeypatch.setattr(dw, "game_running", lambda: True)
    assert dw.main(["--config", fake_game["cfg"], "install", "TestMod"]) == 1
    assert not (fake_game["rs_mods"] / "TestMod").exists()


def test_uninstall_refuses_when_game_running(fake_game, monkeypatch):
    monkeypatch.setattr(dw, "game_running", lambda: True)
    assert dw.main(["--config", fake_game["cfg"], "uninstall", "TestMod"]) == 1


def test_install_blocks_on_validation_error_unless_forced(fake_game):
    g = fake_game
    (g["src"] / "weapons").mkdir()
    assert dw.main(["--config", g["cfg"], "install", "TestMod"]) == 1
    assert not (g["rs_mods"] / "TestMod").exists()
    assert dw.main(["--config", g["cfg"], "install", "TestMod", "--force"]) == 0
    assert (g["rs_mods"] / "TestMod").is_dir()


def test_rollback_without_backup_fails(fake_game):
    assert dw.main(["--config", fake_game["cfg"], "rollback", "TestMod"]) == 1


def test_install_refuses_path_escape(fake_game):
    with pytest.raises(dw.DwError):
        dw.installed_mod_dir(dw.load_config(fake_game["cfg"]), "../evil")


# --------------------------------------------------------------------------- asset lookup

@pytest.mark.parametrize("fp,obj", [
    ("../../../RSDragonwilds/Content/Gameplay/Items/Resources/Wood/ITEM_Resources_Wood_Ash.uasset",
     "/Game/Gameplay/Items/Resources/Wood/ITEM_Resources_Wood_Ash.ITEM_Resources_Wood_Ash"),
    ("../../../RSDragonwilds/Plugins/GameFeatures/UmbralSands/Content/Gameplay/Cape/ITEM_Cape_Fire.uasset",
     "/UmbralSands/Gameplay/Cape/ITEM_Cape_Fire.ITEM_Cape_Fire"),
    ("../../../Plugins/RuneSchemaQuestItems/Content/Items/ITEM_QuestScroll_Template.uasset",
     "/RuneSchemaQuestItems/Items/ITEM_QuestScroll_Template.ITEM_QuestScroll_Template"),
    ("../../../Engine/Content/BasicShapes/Cube.uasset", "/Engine/BasicShapes/Cube.Cube"),
    ("../../../Engine/Plugins/FX/Niagara/Content/DefaultAssets/X.uasset", "/Niagara/DefaultAssets/X.X"),
    ("../../../RSDragonwilds/Content/Gameplay/X.uexp", None),
])
def test_to_object_path(fp, obj):
    assert dw.to_object_path(fp) == obj


def test_default_retoc_args_filter_to_mod_root():
    argv = [p.format(ue_version="UE5_6", input="IN", output="OUT", mod="DungeonCrawlerCarl")
            for p in dw.DEFAULT_RETOC_ARGS.split()]
    assert argv == ["to-zen", "--version", "UE5_6", "--filter",
                    "RSDragonwilds/Content/Mods/DungeonCrawlerCarl/", "IN", "OUT"]
