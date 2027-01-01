"""Build the wiki's tables from the mod's data files (SPEC M7), so no page has to be kept up to date by hand.

    python tools/wiki.py            rewrite every table block in docs/wiki/*.md in place
    python tools/wiki.py --check    write nothing; exit 1 and name each block that is out of date
    python tools/wiki.py --dir D    the same, for the pages in D

A page marks a table like this; everything between the markers is replaced, and the rest of the page is kept:

    <!-- table:spells -->
    <!-- /table -->

Tables (TABLES): levelling, spells, perks, experience, skulls, minions, wisps, capes. An unknown name is an error.
Every number and name comes from the data: skills/, spells/, recipes/, assets/ and raw/ jsonc, and config.lua,
roster.lua and rules.lua (run through lupa, as tests/test_lua_logic.py does). Only column wording is typed here.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections.abc import Callable, Container
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "mods" / "Necromancy"
SCRIPTS = MOD / "ue4ss" / "Necromancy" / "Scripts"
WIKI = ROOT / "docs" / "wiki"

BLOCK = re.compile(r"<!-- table:([^\s>]*) -->(.*?)<!-- /table -->", re.S)
OPEN = re.compile(r"<!-- table:([^\s>]*) -->")


class WikiError(Exception):
    pass


# ---------------------------------------------------------------- data

def read_jsonc(rel: str) -> dict:
    """A data file of the mod (path from mods/Necromancy), with its whole-line // comments removed."""
    return json.loads(re.sub(r"^\s*//.*$", "", (MOD / rel).read_text(encoding="utf-8"), flags=re.M))


def load() -> SimpleNamespace:
    """The data files, and the Lua modules config, roster and rules."""
    import lupa.lua54 as lupa

    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path = [[{SCRIPTS.as_posix()}/?.lua;]] .. package.path")
    req = lua.eval("function(name) return (require(name)) end")   # Lua 5.4 require returns 2 values
    stations = read_jsonc("raw/20-ossuary-altar.jsonc")
    return SimpleNamespace(
        lua=lua, config=req("config"), roster=req("roster"), rules=req("rules"),
        skill=read_jsonc("skills/10-necromancy.jsonc")["NewSkills"]["Necromancy"],
        spells=read_jsonc("spells/10-spells.jsonc")["NewSpells"],
        items=read_jsonc("assets/20-items.jsonc"),
        soulbearer=read_jsonc("recipes/10-soulbearer.jsonc"),
        capes=read_jsonc("recipes/20-skillcape.jsonc"),
        stations={row: v.get("DisplayNameOverride") for table in stations.values() for row, v in table.items()},
    )


def seq(t) -> list:
    """A Lua array as a list."""
    return [t[i] for i in range(1, len(t) + 1)]


def num(x: float) -> str:
    return f"{round(x, 2):g}"


def item_name(data, path: str) -> str:
    try:
        return data.items[path]["Name"]
    except KeyError:
        raise WikiError(f"no item {path} with a Name in assets/20-items.jsonc") from None


def rune_name(path: str) -> str:
    """The game's runes aren't in our data, so the name comes from the asset path: ITEM_Rune_Earth -> Earth Rune."""
    m = re.search(r"\.ITEM_Rune_(\w+)$", path)
    if not m:
        raise WikiError(f"not a rune: {path}")
    return f"{m.group(1)} Rune"


def station_name(data, row: str) -> str:
    """Our own rows have a display name (raw/); the game's don't in our data, so MysticForge -> Mystic Forge."""
    return data.stations.get(row) or re.sub(r"(?<=[a-z])(?=[A-Z])", " ", row)


def materials(data, consumed: list) -> str:
    return ", ".join(f"{c['Count']} × {item_name(data, c['ItemData'])}" for c in consumed) or "None"


def region_name(data, region: int) -> str:
    wisp = item_name(data, data.roster.wisps[region])
    if not wisp.endswith(" Soul Wisp"):
        raise WikiError(f"wisp {wisp!r} doesn't name its region")
    return wisp.removesuffix(" Soul Wisp")


def spell_perk(data, spell_id: str) -> dict:
    for p in data.skill["Perks"]:
        if p.get("Spell", "").endswith(f"/USD_{spell_id}.USD_{spell_id}"):
            return p
    raise WikiError(f"no perk unlocks spell {spell_id}")


def perk_type(data, perk: dict) -> str:
    if "Spell" in perk:
        return "Spell"
    if perk["Level"] in seq(data.config.minionCapLevels)[1:]:
        return "Minion slot"
    if perk["Id"].startswith("Souls"):
        return "Skull recipes"
    if perk["Id"] == "Skillcape":
        return "Skillcape"
    return "Perk"


def minor_rows(data) -> list[list[str]]:
    """The every-level bonus: a row for each level where rules.withLevel says minions last longer than the last."""
    out, start = [], 1
    for band in data.skill["MinorPerks"]["Bands"]:
        for level in range(start, band["To"] + 1):
            total = (data.rules.withLevel(1, level) - 1) * 100
            if total > 0:
                out.append([str(level), band["Text"], "Minor perk",
                            f"Minions last {num(band['Amount'] * 100)}% longer ({num(total)}% in all)"])
        start = band["To"] + 1
    return out


# ---------------------------------------------------------------- tables: each returns (headers, rows)

def levelling(data):
    major = [[str(p["Level"]), p["Name"], perk_type(data, p), p["Description"]] for p in data.skill["Perks"]]
    rows = sorted(major + minor_rows(data), key=lambda r: (int(r[0]), r[2] == "Minor perk"))
    return ["Level", "Unlock", "Type", "Description"], rows


def spells(data):
    rows = []
    for spell_id, spell in data.spells.items():
        perk = spell_perk(data, spell_id)
        text = perk["Description"].removeprefix(f"Unlocks {spell['Name']}: ")
        runes = ", ".join(f"{c['Count']} × {rune_name(c['Item'])}" for c in spell["RuneCost"])
        rows.append([spell["Name"], str(perk["Level"]), runes, text[:1].upper() + text[1:]])
    return ["Spell", "Level", "Runes", "Description"], sorted(rows, key=lambda r: int(r[1]))


def perks(data):
    rows = [[p["Name"], str(p["Level"]), p["Description"]] for p in data.skill["Perks"] if "Spell" not in p]
    minor = minor_rows(data)
    for band in data.skill["MinorPerks"]["Bands"]:
        levels = [r[0] for r in minor if r[1] == band["Text"]]
        rows.append([band["Text"], f"{levels[0]}–{levels[-1]}",
                     f"Minions last {num(band['Amount'] * 100)}% longer for each level."])
    return ["Perk", "Level", "Description"], rows


XP_SOURCES = {   # config.xpPerPowerLevel keys, in the order shown
    "craft": "Craft a soulbearer skull",
    "summon": "Summon a minion from a soulbearer skull",
    "raise": "Raise a corpse with Second Chance",
    "raiseMiss": "Second Chance fails to raise a corpse",
    "kill": "Your minion or its copy kills a monster (on top of the usual combat XP)",
}


def experience(data):
    rates = dict(data.config.xpPerPowerLevel.items())
    if set(rates) != set(XP_SOURCES):
        raise WikiError(f"XP sources in config.lua {sorted(rates)} don't match XP_SOURCES {sorted(XP_SOURCES)}")
    rows = []
    for key, label in XP_SOURCES.items():
        whose = "the victim's" if key == "kill" else "the monster's"
        rows.append([label, f"{rates[key]} × {whose} power level"])
    return ["Source", "XP"], rows


def skulls(data):
    by_recipe = {r["items"]["recipe"]: r for r in seq(data.roster.rows) if r["items"]}
    rows = []
    for key, recipe in data.soulbearer.items():
        row = by_recipe.get(key)
        if row is None:
            raise WikiError(f"no roster row has recipe {key}")
        props = recipe["Properties"]
        rows.append([item_name(data, props["ItemsCreated"][0]["ItemData"]), materials(data, props["ItemsConsumed"]),
                     station_name(data, recipe["AddTo"][0]["Row"]), str(data.rules.levelForPower(row.powerLevel))])
    return ["Item", "Materials", "Station", "Level"], rows


def minions(data):
    rows = [r for r in seq(data.roster.rows) if r.enabled]
    rows.sort(key=lambda r: r.powerLevel)   # stable: roster order within a power level
    out = []
    for r in rows:
        family = data.roster.families[r.family] if r.family else None
        out.append([r.name, str(r.powerLevel), region_name(data, data.rules.soulRegion(r.powerLevel)),
                    r.role.capitalize(), item_name(data, family.skull) if family else "None",
                    duration(data.rules.summonSeconds(r))])
    return ["Monster", "Power level", "Region", "Style", "Skull", "Base time"], out


def duration(seconds) -> str:
    """120 -> '2 min', 90 -> '1 min 30 s'."""
    m, s = divmod(int(seconds), 60)
    return " ".join(p for p in (f"{m} min" if m else "", f"{s} s" if s else "") if p) or "0 s"


def wisps(data):
    top = len(seq(data.config.powerLevelLevels))
    rows = []
    for region, path in enumerate(seq(data.roster.wisps), start=1):
        levels = [pl for pl in range(1, top + 1) if data.rules.soulRegion(pl) == region]
        span = f"power level {levels[0]}" if len(levels) == 1 else f"power levels {levels[0]}–{levels[-1]}"
        rows.append([item_name(data, path), f"{region_name(data, region)} ({span})"])
    return ["Wisp", "Region"], rows


def others_for_trimmed(data) -> int:
    """How many other skills at max the trimmed cape needs, asked of rules.trimmedCapeReady itself."""
    top = data.skill["MaxLevel"]
    for others in range(0, 10):
        skills = [{"level": top, "max": top, "mine": True}] + [{"level": top, "max": top}] * others
        lua_skills = data.lua.table_from([data.lua.table_from(s) for s in skills])
        if data.rules.trimmedCapeReady(lua_skills, False):
            return others
    raise WikiError("rules.trimmedCapeReady never grants the trimmed cape")


def capes(data):
    cape = data.config.skillcape
    rows = []
    for key, recipe in data.capes.items():
        if key == cape.recipe:
            need = f"Necromancy level {cape.level}"
        elif key == cape.trimmedRecipe:
            n = others_for_trimmed(data)
            need = f"Necromancy level {data.skill['MaxLevel']} and {n} other skill{'s' if n != 1 else ''} at max level"
        else:
            raise WikiError(f"cape recipe {key} isn't config.skillcape's")
        props = recipe["Properties"]
        rows.append([item_name(data, props["ItemsCreated"][0]["ItemData"]), materials(data, props["ItemsConsumed"]),
                     station_name(data, recipe["AddTo"][0]["Row"]), need])
    return ["Item", "Materials", "Station", "Requirement"], rows


TABLES: dict[str, Callable] = {
    "levelling": levelling, "spells": spells, "perks": perks, "experience": experience,
    "skulls": skulls, "minions": minions, "wisps": wisps, "capes": capes,
}


def markdown(headers: list[str], rows: list[list[str]]) -> str:
    def line(cells):
        return "| " + " | ".join(str(c).replace("|", "\\|") for c in cells) + " |"
    return "\n".join([line(headers), line(["---"] * len(headers))] + [line(r) for r in rows])


def render(name: str, data) -> str:
    return markdown(*TABLES[name](data))


# ---------------------------------------------------------------- pages

def update_text(text: str, render_name: Callable[[str], str], known: Container[str]) -> tuple[str, list[str]]:
    """Replace each block's contents with its table. Returns the new text and the names of blocks that changed."""
    nl = "\r\n" if "\r\n" in text else "\n"
    for m in OPEN.finditer(BLOCK.sub("", text)):
        raise WikiError(f"table:{m.group(1)} has no <!-- /table -->")
    changed: list[str] = []

    def replace(m: re.Match) -> str:
        name = m.group(1)
        if name not in known:
            raise WikiError(f"unknown table {name!r}")
        new = f"<!-- table:{name} -->{nl}{render_name(name).replace(chr(10), nl)}{nl}<!-- /table -->"
        if new != m.group(0):
            changed.append(name)
        return new

    return BLOCK.sub(replace, text), changed


def lazy_render() -> Callable[[str], str]:
    """render(name, data) for the real data, loaded only once a page asks for a table."""
    data: list = []
    cache: dict[str, str] = {}

    def render_name(name: str) -> str:
        if not data:
            data.append(load())
        if name not in cache:
            cache[name] = render(name, data[0])
        return cache[name]
    return render_name


def run(wiki_dir: Path, check: bool, render: Callable[[str], str] | None = None,
        known: Container[str] = TABLES) -> list[tuple[Path, str]]:
    """Update (or with check, only compare) every docs page. Returns (page, table) for each block that was stale."""
    render = render or lazy_render()
    stale = []
    for page in sorted(Path(wiki_dir).glob("*.md")):
        text = page.read_bytes().decode("utf-8")   # keeps its line endings
        try:
            new, changed = update_text(text, render, known)
        except WikiError as e:
            raise WikiError(f"{page.name}: {e}") from None
        stale += [(page, name) for name in changed]
        if changed and not check:
            page.write_bytes(new.encode("utf-8"))
    return stale


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true", help="write nothing; exit 1 if a table is out of date")
    ap.add_argument("--dir", type=Path, default=WIKI, help="the pages (default docs/wiki)")
    args = ap.parse_args(argv)
    try:
        stale = run(args.dir, check=args.check)
    except WikiError as e:
        print(f"wiki: {e}", file=sys.stderr)
        return 2
    for page, name in stale:
        if args.check:
            print(f"{page.name}: table {name} is out of date; run python tools/wiki.py")
        else:
            print(f"{page.name}: table {name} updated")
    return 1 if args.check and stale else 0


if __name__ == "__main__":
    sys.exit(main())
