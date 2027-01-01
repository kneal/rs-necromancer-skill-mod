"""tools/wiki.py: the wiki's tables are built from the data files, and a page with a stale table fails (SPEC M7)."""
import json
import re
import sys
from pathlib import Path

import lupa.lua54  # noqa: F401  (the tables need it; a missing lupa should fail here, not skip)
import pytest

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "mods" / "Necromancy"
sys.path.insert(0, str(ROOT / "tools"))
import wiki  # noqa: E402


def read_jsonc(rel):
    """A data file of the mod (path from mods/Necromancy), with its whole-line // comments removed."""
    return json.loads(re.sub(r"^\s*//.*$", "", (MOD / rel).read_text(encoding="utf-8"), flags=re.M))


def fake(name):
    return f"| {name} |\n| --- |\n| new |"


KNOWN = {"a", "b"}


# ---------------------------------------------------------------- block replacement

def test_a_block_gets_its_table():
    text = "# Page\n\n<!-- table:a -->\nold\n<!-- /table -->\n"
    out, changed = wiki.update_text(text, fake, KNOWN)
    assert out == "# Page\n\n<!-- table:a -->\n" + fake("a") + "\n<!-- /table -->\n"
    assert changed == ["a"]


def test_an_empty_block_is_filled():
    out, changed = wiki.update_text("<!-- table:b --><!-- /table -->", fake, KNOWN)
    assert out == "<!-- table:b -->\n" + fake("b") + "\n<!-- /table -->"
    assert changed == ["b"]


def test_text_outside_the_markers_is_kept_byte_for_byte():
    before, between, after = "Intro | with a pipe\r\n\r\n", "\r\nstale\r\n", "\r\nOutro.  \r\n\r\n"
    text = before + "<!-- table:a -->" + between + "<!-- /table -->" + after
    out, _ = wiki.update_text(text, fake, KNOWN)
    assert out.startswith(before + "<!-- table:a -->")
    assert out.endswith("<!-- /table -->" + after)


def test_a_crlf_page_keeps_crlf_inside_the_block():
    out, _ = wiki.update_text("x\r\n<!-- table:a -->\r\n<!-- /table -->\r\n", fake, KNOWN)
    assert "\n" not in out.replace("\r\n", "")


def test_an_up_to_date_block_is_left_alone():
    text = "<!-- table:a -->\n" + fake("a") + "\n<!-- /table -->"
    assert wiki.update_text(text, fake, KNOWN) == (text, [])


def test_two_blocks_on_one_page():
    text = "<!-- table:a -->\n<!-- /table -->\nmiddle\n<!-- table:b -->\n<!-- /table -->\n"
    out, changed = wiki.update_text(text, fake, KNOWN)
    assert changed == ["a", "b"]
    assert "\nmiddle\n" in out and fake("a") in out and fake("b") in out


def test_an_unknown_name_is_an_error():
    with pytest.raises(wiki.WikiError, match="nope"):
        wiki.update_text("<!-- table:nope -->\n<!-- /table -->", fake, KNOWN)


def test_an_unclosed_block_is_an_error():
    with pytest.raises(wiki.WikiError, match="a"):
        wiki.update_text("<!-- table:a -->\nno end", fake, KNOWN)


def test_check_reports_stale_blocks_and_writes_nothing(tmp_path):
    page = tmp_path / "Page.md"
    page.write_bytes(b"<!-- table:a -->\nold\n<!-- /table -->\n")
    stale = wiki.run(tmp_path, check=True, render=fake, known=KNOWN)
    assert stale == [(page, "a")]
    assert page.read_bytes() == b"<!-- table:a -->\nold\n<!-- /table -->\n"


def test_run_rewrites_stale_pages_then_check_passes(tmp_path):
    page = tmp_path / "Page.md"
    page.write_bytes(b"top\n<!-- table:a -->\n<!-- /table -->\n")
    assert wiki.run(tmp_path, check=False, render=fake, known=KNOWN) == [(page, "a")]
    assert page.read_bytes() == ("top\n<!-- table:a -->\n" + fake("a") + "\n<!-- /table -->\n").encode()
    assert wiki.run(tmp_path, check=True, render=fake, known=KNOWN) == []


def test_main_check_exits_1_and_names_the_stale_block(tmp_path, capsys):
    (tmp_path / "Spells.md").write_text("<!-- table:spells -->\n<!-- /table -->\n", encoding="utf-8")
    assert wiki.main(["--check", "--dir", str(tmp_path)]) == 1
    out = capsys.readouterr()
    assert "Spells.md" in out.out + out.err and "spells" in out.out + out.err
    assert wiki.main(["--dir", str(tmp_path)]) == 0
    assert wiki.main(["--check", "--dir", str(tmp_path)]) == 0


def test_main_fails_on_an_unknown_name(tmp_path, capsys):
    (tmp_path / "Page.md").write_text("<!-- table:nope -->\n<!-- /table -->\n", encoding="utf-8")
    assert wiki.main(["--dir", str(tmp_path)]) != 0
    assert "nope" in capsys.readouterr().err


def test_every_table_renders_as_markdown():
    data = wiki.load()
    for name in wiki.TABLES:
        lines = wiki.render(name, data).splitlines()
        assert lines[1].startswith("| --- |"), name
        assert len(lines) > 2, name
        assert all(line.startswith("| ") and line.endswith(" |") for line in lines), name


# ---------------------------------------------------------------- the tables, against the data

@pytest.fixture(scope="module")
def data():
    return wiki.load()


def rows_of(name, data):
    headers, rows = wiki.TABLES[name](data)
    return [dict(zip(headers, r, strict=True)) for r in rows]


def perks():
    return read_jsonc("skills/10-necromancy.jsonc")["NewSkills"]["Necromancy"]["Perks"]


def test_levelling_lists_every_perk_at_its_level(data):
    rows = rows_of("levelling", data)
    got = {(r["Level"], r["Unlock"]) for r in rows}
    for p in perks():
        assert (str(p["Level"]), p["Name"]) in got
    levels = [int(r["Level"]) for r in rows]
    assert levels == sorted(levels) and levels[0] == 1 and levels[-1] == 99
    by = {r["Unlock"]: r for r in rows}
    assert by["Scout"]["Type"] == "Spell" and by["Second Minion"]["Type"] == "Minion slot"


def test_levelling_has_the_minor_perk_at_every_level_but_the_first(data):
    band = read_jsonc("skills/10-necromancy.jsonc")["NewSkills"]["Necromancy"]["MinorPerks"]["Bands"][0]
    minor = [r for r in rows_of("levelling", data) if r["Type"] == "Minor perk"]
    assert [int(r["Level"]) for r in minor] == list(range(2, band["To"] + 1))
    assert {r["Unlock"] for r in minor} == {band["Text"]}
    at62 = next(r for r in minor if r["Level"] == "62")
    assert "30.5%" in at62["Description"]   # probes/05-spells.md: the panel's total at 62


def test_spells_level_and_runes_come_from_the_data(data):
    spells = read_jsonc("spells/10-spells.jsonc")["NewSpells"]
    rows = {r["Spell"]: r for r in rows_of("spells", data)}
    assert set(rows) == {s["Name"] for s in spells.values()}
    scout = next(p for p in perks() if p["Id"] == "Scout")
    assert rows["Scout"]["Level"] == str(scout["Level"])
    for cost in spells["Scout"]["RuneCost"]:
        rune = cost["Item"].rsplit("ITEM_Rune_", 1)[1]
        assert f"{cost['Count']} × {rune} Rune" in rows["Scout"]["Runes"]
    assert rows["Night of the Living Dead"]["Level"] == "99"
    assert not rows["Scout"]["Description"].startswith("Unlocks")


def test_perks_are_the_non_spell_perks_and_the_minor_perk(data):
    rows = {r["Perk"]: r for r in rows_of("perks", data)}
    for p in perks():
        assert ("Spell" in p) == (p["Name"] not in rows), p["Name"]
    assert rows["Undying Bond"]["Level"] == "95"
    assert "15%" in rows["Undying Bond"]["Description"]
    assert rows["Longer lasting minions"]["Level"] == "2–99"


def test_experience_uses_the_config_rates(data, lua_config):
    rows = rows_of("experience", data)
    assert len(rows) == len(list(lua_config.xpPerPowerLevel.keys()))
    summon = next(r for r in rows if "Summon" in r["Source"])
    assert summon["XP"].startswith(f"{lua_config.xpPerPowerLevel.summon} ×")


@pytest.fixture(scope="module")
def lua_config(data):
    return data.config


def test_skulls_goblin_row(data):
    recipe = read_jsonc("recipes/10-soulbearer.jsonc")["RECIPE_Necromancy_Soulbearer_Goblin"]
    wisps = recipe["Properties"]["ItemsConsumed"][0]["Count"]
    rows = {r["Item"]: r for r in rows_of("skulls", data)}
    goblin = rows["Soulbearer Goblin Skull"]
    assert goblin["Materials"] == f"{wisps} × Brynmoor Soul Wisp, 1 × Goblin Skull"
    assert goblin["Station"] == "Ossuary Altar"
    assert goblin["Level"] == str(data.config.powerLevelLevels[2])   # the goblin warrior is power level 2
    assert rows["Soulbearer Garou Thane Skull"]["Level"] == "35"
    assert len(rows) == len(read_jsonc("recipes/10-soulbearer.jsonc"))


def test_minions_are_the_enabled_roster_rows(data):
    rows = {r["Monster"]: r for r in rows_of("minions", data)}
    assert rows["Goblin Warrior"] == {"Monster": "Goblin Warrior", "Power level": "2", "Region": "Brynmoor",
                                      "Style": "Melee", "Skull": "Goblin Skull", "Base time": "2 min"}
    assert rows["KotHaar-Xil"]["Region"] == "Umbral Sands" and rows["KotHaar-Xil"]["Style"] == "Ranged"
    assert "Skeleton Warrior" not in rows and "Skeletal Necromancer" not in rows   # enabled = false
    levels = [int(r["Power level"]) for r in rows.values()]
    assert levels == sorted(levels)


def test_wisps_one_per_region(data):
    rows = rows_of("wisps", data)
    assert [r["Wisp"] for r in rows] == ["Brynmoor Soul Wisp", "Ghornfell Soul Wisp", "Fellhollow Soul Wisp",
                                         "Dowdun Reach Soul Wisp", "Umbral Sands Soul Wisp"]
    assert rows[0]["Region"] == "Brynmoor (power levels 1–2)"
    assert rows[3]["Region"] == "Dowdun Reach (power level 6)"


def test_capes_rows(data):
    rows = {r["Item"]: r for r in rows_of("capes", data)}
    plain = rows["Necromancy Cape"]
    assert plain["Materials"] == "None" and plain["Station"] == "Mystic Forge"
    assert plain["Requirement"] == f"Necromancy level {data.config.skillcape.level}"
    assert rows["Necromancy Cape (Trimmed)"]["Requirement"] == "Necromancy level 99 and 1 other skill at max level"


# ---------------------------------------------------------------- the real pages

def test_the_wiki_is_up_to_date():
    stale = wiki.run(wiki.WIKI, check=True)
    assert stale == [], "out of date, run python tools/wiki.py: " + ", ".join(f"{p.name} {n}" for p, n in stale)
