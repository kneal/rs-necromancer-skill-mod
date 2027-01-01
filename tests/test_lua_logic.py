"""Game-independent Necromancy logic (SPEC sections 2-5), run in Lua 5.4 through lupa.

These modules must never touch Unreal; only game.lua does. Numbers come from SPEC section 3 and 4.
"""
import json
import re
from itertools import pairwise
from pathlib import Path

import pytest

lupa = pytest.importorskip("lupa.lua54")

SCRIPTS = Path(__file__).resolve().parents[1] / "mods" / "Necromancy" / "ue4ss" / "Necromancy" / "Scripts"
MOD_ROOT = Path(__file__).resolve().parents[1] / "mods" / "Necromancy"


def read_jsonc(rel):
    """A data file of the mod (path from mods/Necromancy), with its whole-line // comments removed."""
    return json.loads(re.sub(r"^\s*//.*$", "", (MOD_ROOT / rel).read_text(encoding="utf-8"), flags=re.M))


@pytest.fixture
def lua():
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    rt.execute(f'package.path = [[{SCRIPTS.as_posix()}/?.lua;]] .. package.path')
    return rt


@pytest.fixture
def mods(lua):
    req = lua.eval("function(name) return (require(name)) end")   # Lua 5.4 require returns 2 values
    return {name: req(name) for name in ("config", "roster", "rules", "corpses", "souls", "minions", "messages", "aim")}


def table(lua, **kv):
    t = lua.table()
    for k, v in kv.items():
        t[k] = v
    return t


# ---------------------------------------------------------------- roster

def test_roster_has_the_goblin_warrior(mods):
    row = mods["roster"].byId("goblin_warrior")
    assert row.powerLevel == 2
    assert row["class"].endswith("BP_AI_MeleeGoblin_Character_C")
    assert mods["roster"].byClass(row["class"]).id == "goblin_warrior"


def test_roster_unknown_class_is_nil(mods):
    assert mods["roster"].byClass("/Game/Nope.Nope_C") is None


# ---------------------------------------------------------------- rules (SPEC 3 and 4)

@pytest.mark.parametrize("pl,seconds", [(1, 120), (2, 120), (3, 180), (4, 240), (5, 300), (6, 300), (7, 300)])
def test_summon_seconds_follow_power_level(lua, mods, pl, seconds):
    assert mods["rules"].summonSeconds(table(lua, powerLevel=pl)) == seconds


def test_summon_seconds_row_override(lua, mods):
    assert mods["rules"].summonSeconds(table(lua, powerLevel=2, seconds=45)) == 45


def test_raised_corpses_last_half_as_long(lua, mods):
    assert mods["rules"].raiseSeconds(table(lua, powerLevel=2)) == 60
    assert mods["rules"].raiseSeconds(table(lua, powerLevel=4)) == 120


@pytest.mark.parametrize("level,seconds", [(1, 30), (45, 30), (72, 45), (99, 60)])
def test_triplicate_seconds(mods, level, seconds):
    assert mods["rules"].triplicateSeconds(level) == pytest.approx(seconds)


@pytest.mark.parametrize("level,cap", [(1, 1), (39, 1), (40, 2), (65, 3), (89, 3), (90, 4), (99, 4)])
def test_minion_cap(mods, level, cap):
    assert mods["rules"].minionCap(level) == cap


# ---------------------------------------------------------------- corpses: one use each

def corpse(lua, key, x=0.0, time=0.0, **extra):
    return table(lua, key=key, monsterId="goblin_warrior", powerLevel=2, x=x, y=0.0, z=0.0, time=time, **extra)


def test_fresh_corpse_in_range_is_found(lua, mods):
    c = mods["corpses"]
    s = c.new()
    c.add(s, corpse(lua, "g1", x=500.0))
    found, why = c.nearestFresh(s, 0.0, 0.0, 0.0, 10.0)
    assert found.key == "g1" and why is None


def test_corpse_out_of_range_or_stale_is_not_found(lua, mods, ):
    c, cfg = mods["corpses"], mods["config"]
    s = c.new()
    c.add(s, corpse(lua, "far", x=cfg.claimRadiusM * 100.0 + 1.0))
    assert c.nearestFresh(s, 0.0, 0.0, 0.0, 1.0)[0] is None
    s = c.new()
    c.add(s, corpse(lua, "old", time=0.0))
    found, why = c.nearestFresh(s, 0.0, 0.0, 0.0, cfg.corpseFreshSeconds + 1.0)
    assert found is None and why == "no fresh corpse in range"


def test_nearest_corpse_wins(lua, mods):
    c = mods["corpses"]
    s = c.new()
    c.add(s, corpse(lua, "far", x=800.0))
    c.add(s, corpse(lua, "near", x=-300.0))
    assert c.nearestFresh(s, 0.0, 0.0, 0.0, 1.0)[0].key == "near"


def test_a_corpse_has_one_use(lua, mods):
    c = mods["corpses"]
    s = c.new()
    c.add(s, corpse(lua, "g1"))
    assert c.claim(s, "g1", "raise") == (True, None)
    assert c.claim(s, "g1", "raise") == (False, "already used")
    assert c.nearestFresh(s, 0.0, 0.0, 0.0, 1.0)[0] is None


def test_a_raise_that_never_appears_gives_the_corpse_back(lua, mods):
    # SPEC 5 rule 5's spirit for Second Chance (Neal 2026-12-23): a failed summon mustn't spend the corpse.
    c = mods["corpses"]
    s = c.new()
    c.add(s, corpse(lua, "g1"))
    c.claim(s, "g1", "raise")
    assert c.release(s, "g1") is True
    assert c.nearestFresh(s, 0.0, 0.0, 0.0, 1.0)[0].key == "g1"
    assert c.release(s, "g1") is False          # not claimed
    assert c.release(s, "nobody") is False


# Every spell gives its runes back when it can't act (Neal 2026-12-31, after Triplicate with no minion took his):
# each refund must be that spell's own RuneCost.
@pytest.mark.parametrize("spell", ["Raise", "Scout", "LastRites", "Rupture", "Triplicate", "Horde"])
def test_each_spells_refund_is_its_own_rune_cost(mods, spell):
    spells = read_jsonc("spells/10-spells.jsonc")
    cost = {r["Item"]: r["Count"] for r in spells["NewSpells"][spell]["RuneCost"]}
    refund = mods["config"].spellCosts[spell]
    assert {refund[i].item: refund[i].count for i in range(1, len(refund) + 1)} == cost


def test_a_refused_cast_says_the_runes_came_back(mods):
    m = mods["messages"]
    assert "copy" in m.noMinionToCopy()
    assert "corpse" in m.noCorpse()
    text = m.runesBack(m.noMinionToCopy())
    assert text.startswith(m.noMinionToCopy()) and "runes" in text.lower()
    assert "runes" in m.runesBack(None).lower()


def test_refund_messages_name_what_came_back(mods):
    m = mods["messages"]
    text = m.raiseRefunded("Goblin Warrior")
    assert "Goblin Warrior" in text and "runes" in text.lower()
    kept = m.skullKept("Goblin Warrior")
    assert "Goblin Warrior" in kept and "skull" in kept.lower()


def test_minions_never_leave_a_usable_corpse(lua, mods):
    c = mods["corpses"]
    s = c.new()
    assert c.add(s, corpse(lua, "m1", fromMinion=True)) is False
    assert c.nearestFresh(s, 0.0, 0.0, 0.0, 1.0)[0] is None


def test_a_death_is_recorded_once(lua, mods):
    c = mods["corpses"]
    s = c.new()
    assert c.add(s, corpse(lua, "g1")) is True
    c.claim(s, "g1", "raise")
    assert c.add(s, corpse(lua, "g1")) is False   # same victim seen again: still used


def test_unknown_monster_corpse_is_not_usable(lua, mods):
    c = mods["corpses"]
    s = c.new()
    assert c.add(s, table(lua, key="r1", x=0.0, y=0.0, z=0.0, time=0.0)) is False


# ---------------------------------------------------------------- our own save section

def test_decode_refuses_newer_schema_and_garbage(mods):
    so = mods["souls"]
    assert so.decode("schema=99\n")[1] == "incompatible schema 99"
    assert so.decode("hello")[1] == "unreadable save line: hello"
    assert so.decode("")[0] is not None        # nothing saved yet: a fresh state


# ---------------------------------------------------------------- XP kept in our own save section (M3 P25)

def test_xp_is_remembered_and_survives_a_save(mods):
    so = mods["souls"]
    s = so.new()
    assert so.rememberXP(s, 62062)
    back, err = so.decode(so.encode(s))
    assert err is None and back.xp == 62062


def test_only_a_higher_xp_is_remembered(mods):
    so = mods["souls"]
    s = so.new()
    so.rememberXP(s, 500)
    assert not so.rememberXP(s, 500)
    assert not so.rememberXP(s, 0)             # a wiped skill must not wipe our copy
    assert s.xp == 500


def test_lost_xp_is_the_difference_and_never_negative(mods):
    so = mods["souls"]
    s = so.new()
    assert so.lostXP(s, 0) == 0                # a new character
    so.rememberXP(s, 62062)
    assert so.lostXP(s, 0) == 62062
    assert so.lostXP(s, 62000) == 62
    assert so.lostXP(s, 70000) == 0


def test_old_stand_in_souls_still_load_and_are_dropped_on_the_next_save(mods):
    so = mods["souls"]
    state, err = so.decode("schema=1\nsoul=goblin_warrior\nfragment=goblin_warrior=2\n"
                           "release=goblin_warrior=1\nxp=500\n")
    assert err is None and state.xp == 500
    assert so.encode(state) == "schema=1\nxp=500\n"


# ---------------------------------------------------------------- minions: timers, leash, cap, copies

def minion(lua, handle, kind="summoned", expires=120.0, **extra):
    return table(lua, handle=handle, kind=kind, monsterId="goblin_warrior", expiresAt=expires, **extra)


def test_minion_expires(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "a", expires=120.0))
    assert len(list(m.due(r, 119.0, lua.eval("function() return 0 end")).values())) == 0
    due = list(m.due(r, 120.0, lua.eval("function() return 0 end")).values())
    assert [(d.handle, d.reason) for d in due] == [("a", "time is up")]


def test_minion_too_far_from_owner_is_dismissed(lua, mods):
    m, cfg = mods["minions"], mods["config"]
    r = m.new()
    m.add(r, minion(lua, "a"))
    far = lua.eval(f"function() return {cfg.leashM + 1} end")
    due = list(m.due(r, 1.0, far).values())
    assert [(d.handle, d.reason) for d in due] == [("a", "too far from you")]


def test_minion_cap_ignores_copies(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "a"))
    assert m.canSummon(r, 1) == (False, "minion limit reached (1)")
    assert m.canSummon(r, 2) == (True, None)
    m.add(r, minion(lua, "c1", kind="copy", parent="a"))
    m.add(r, minion(lua, "c2", kind="copy", parent="a"))
    assert m.canSummon(r, 2) == (True, None)


def test_only_a_real_minion_can_be_tripled(lua, mods):
    m = mods["minions"]
    r = m.new()
    assert m.tripleTarget(r) == (None, "no minion to copy")
    m.add(r, minion(lua, "a"))
    target, why = m.tripleTarget(r)
    assert target.handle == "a" and why is None
    m.add(r, minion(lua, "c1", kind="copy", parent="a"))
    m.add(r, minion(lua, "c2", kind="copy", parent="a"))
    assert m.tripleTarget(r) == (None, "already tripled")


def test_a_horde_minion_is_not_counted_copied_or_blessed(lua, mods):
    # SPEC 2: Night of the Living Dead's horde doesn't count against the cap, can't be copied or extended.
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "a"))
    m.add(r, minion(lua, "h1", kind="horde"))
    m.add(r, minion(lua, "h2", kind="horde"))
    assert m.canSummon(r, 2) == (True, None)
    target, why = m.tripleTarget(r)
    assert target.handle == "a" and why is None
    assert m.newest(r)[0].handle == "a"
    r2 = m.new()
    m.add(r2, minion(lua, "h", kind="horde"))
    assert m.tripleTarget(r2) == (None, "no minion to copy")
    assert m.newest(r2) == (None, "no minion out")


def test_remove_and_list(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "a"))
    m.add(r, minion(lua, "b", kind="raised"))
    assert m.count(r) == 2
    m.remove(r, "a")
    assert m.count(r) == 1 and m.get(r, "b").kind == "raised" and m.get(r, "a") is None


# ---------------------------------------------------------------- M2: the real skill (SPEC 2 and 3, decided 2026-12-17)

@pytest.mark.parametrize("level,chance", [(1, 0.25), (99, 0.60)])   # Neal 2026-12-17: 25% at level 1
def test_raise_chance_ends(mods, level, chance):
    assert mods["rules"].raiseChance(level) == pytest.approx(chance)


def test_raise_chance_grows_with_level(mods):
    chances = [mods["rules"].raiseChance(lv) for lv in range(1, 100)]
    assert all(a < b for a, b in pairwise(chances))


def test_raise_succeeds_below_the_chance(mods):
    rules = mods["rules"]
    assert rules.raiseSucceeds(1, 0.0) is True
    assert rules.raiseSucceeds(1, 0.249) is True
    assert rules.raiseSucceeds(1, 0.25) is False
    assert rules.raiseSucceeds(99, 0.59) is True
    assert rules.raiseSucceeds(99, 0.99) is False


@pytest.mark.parametrize("level,pl", [(1, 1), (9, 1), (10, 2), (19, 2), (20, 3), (34, 3), (35, 4),
                                      (50, 5), (65, 6), (79, 6), (80, 7), (99, 7)])
def test_level_gates_the_highest_power_level(mods, level, pl):
    assert mods["rules"].maxPowerLevel(level) == pl


@pytest.mark.parametrize("action,pl,xp", [("raise", 2, 20), ("raiseMiss", 2, 6), ("summon", 2, 30),
                                          ("craft", 3, 15), ("kill", 4, 40)])
def test_xp_by_action_and_power_level(mods, action, pl, xp):
    assert mods["rules"].xp(action, pl) == xp


def test_unknown_xp_action_gives_nothing(mods):
    assert mods["rules"].xp("dance", 3) == 0


def test_triplicate_copies_the_newest_minion(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "old"))
    m.add(r, minion(lua, "new", kind="raised"))
    target, why = m.tripleTarget(r)
    assert target.handle == "new" and why is None


# ---------------------------------------------------------------- drops (SPEC 4, crafting redesign 2026-12-23)
# Replaced the per-monster wisp and skull (M3 P9): one wisp per region, one skull per family (Neal, 2026-12-23).

def roll(lua, mods, wisp_roll, skull_roll, **kill):
    out = mods["rules"].rollSoulDrops(table(lua, **kill), wisp_roll, skull_roll)
    return {k: v for k, v in out.items()}


def test_a_hostile_kill_drops_a_wisp_of_its_region(lua, mods):
    chance = mods["config"].wispDropChance
    assert roll(lua, mods, chance - 0.01, 0.99, powerLevel=2, hostile=True) == {"wisp": 1}
    assert roll(lua, mods, chance - 0.01, 0.99, powerLevel=6, hostile=True) == {"wisp": 4}
    assert roll(lua, mods, chance, 0.99, powerLevel=2, hostile=True) == {}


def test_a_peaceful_creature_drops_nothing(lua, mods):
    goblins = mods["roster"].families["goblin"]
    assert roll(lua, mods, 0.0, 0.0, powerLevel=2, hostile=False, family=goblins, factor=1) == {}


def test_a_family_member_drops_its_family_skull(lua, mods):
    cfg, goblins = mods["config"], mods["roster"].families["goblin"]
    got = roll(lua, mods, 0.99, cfg.skullDropChance - 0.01, powerLevel=2, hostile=True, family=goblins, factor=1)
    assert got == {"skull": goblins["skull"]}
    assert roll(lua, mods, 0.99, cfg.skullDropChance, powerLevel=2, hostile=True, family=goblins, factor=1) == {}


def test_dragons_always_drop_their_skull(mods):
    # Neal, 2027-01-01: "dragons always drop for now" (SPEC 4: a big monster pays on every kill).
    assert mods["roster"].families.dragon.alwaysSkull is True


def test_a_runt_drops_the_skull_half_as_often(lua, mods):
    cfg, goblins = mods["config"], mods["roster"].families["goblin"]
    half = cfg.skullDropChance * 0.5
    assert roll(lua, mods, 0.99, half - 0.01, powerLevel=1, hostile=True, family=goblins, factor=0.5)
    assert not roll(lua, mods, 0.99, half + 0.01, powerLevel=1, hostile=True, family=goblins, factor=0.5)


def test_an_elite_drops_its_skull_on_every_kill(lua, mods):
    elite = table(lua, id="x", skull="/Game/X.X", alwaysSkull=True)
    assert roll(lua, mods, 0.99, 0.999, powerLevel=4, hostile=True, family=elite, factor=1) == {"skull": "/Game/X.X"}


def test_every_region_has_its_wisp_item(mods):
    wisps = mods["roster"].wisps
    paths = [wisps[r] for r in range(1, 6)]
    assert all(p.startswith("/Game/RuneSchema/Necromancy/Items/necromancy_wisp_") for p in paths)
    assert len(set(paths)) == 5


@pytest.mark.parametrize("pl,cost", [(1, 3), (2, 3), (3, 5), (4, 5), (5, 8), (6, 10), (7, 10)])
def test_a_recipe_costs_the_wisps_of_its_tier(mods, pl, cost):
    assert mods["rules"].wispCost(pl) == cost


# The Garou thane (Neal 2026-12-31: "people can use as minion but it should be harder to get for that region"): the
# Garou family's elite, same skull, more wisps than the rest of its tier.
def test_the_garou_thane_is_an_elite_that_costs_more_wisps(mods):
    roster, rules, config = mods["roster"], mods["rules"], mods["config"]
    thane, berserker = roster.byId("garou_thane"), roster.byId("garou_berserker")
    assert thane.enabled and thane.items and thane.elite and thane.family == "garou"
    assert rules.soulRegion(thane.powerLevel) == rules.soulRegion(berserker.powerLevel)      # Ghornfell's wisps
    assert config.eliteWispFactor == 2
    assert rules.recipeWisps(thane) == 2 * rules.recipeWisps(berserker) == 10
    assert rules.recipeWisps(berserker) == rules.wispCost(berserker.powerLevel)


def test_every_recipe_matches_the_tier_table(mods):
    # The recipe file is data the game reads; it must agree with roster.lua and rules.wispCost.
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    recipes, _ = dw.load_jsonc(SCRIPTS.parents[2] / "recipes" / "10-soulbearer.jsonc")
    roster, rules = mods["roster"], mods["rules"]
    checked = 0
    for row in roster.rows.values():
        if not (row["enabled"] and row["items"]):
            continue
        props = recipes[row["items"]["recipe"]]["Properties"]
        used = {i["ItemData"]: i["Count"] for i in props["ItemsConsumed"]}
        wisp = roster.wisps[rules.soulRegion(row["powerLevel"])]
        skull = roster.families[row["family"]]["skull"]
        assert used == {wisp: rules.recipeWisps(row), skull: 1}
        assert props["ItemsCreated"][0]["ItemData"] == row["items"]["soulbearer"]
        checked += 1
    assert checked >= 1


def test_every_playable_monsters_items_exist(mods):
    # M5 (2026-12-28): 34 monsters were switched on at once; each needs its skull and soulbearer in the items file,
    # every recipe a PersistenceID of its own, and every family member path to be a monster class.
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    items, _ = dw.load_jsonc(SCRIPTS.parents[2] / "assets" / "20-items.jsonc")
    recipes, _ = dw.load_jsonc(SCRIPTS.parents[2] / "recipes" / "10-soulbearer.jsonc")
    roster = mods["roster"]
    playable = [r for r in roster.rows.values() if r["enabled"]]
    assert len(playable) == 36      # + the Garou thane (2026-12-31)
    for row in playable:
        assert row["items"]["soulbearer"] in items, row["id"]
        assert roster.families[row["family"]]["skull"] in items, row["id"]
        assert row["items"]["recipe"] in recipes, row["id"]
    for family in roster.families.values():
        for cls in family["members"].keys():
            assert cls.startswith("/") and cls.endswith("_Character_C"), cls
    ids = [v["PersistenceID"] for v in list(items.values()) + list(recipes.values())]
    assert len(ids) == len(set(ids))


def test_no_skull_recipe_is_granted_to_everyone(mods):
    # Neal 2026-12-28: a recipe appears once you've picked up its family skull and are good enough. RuneSchema can't
    # check our skill (probes/08-recipe-unlocks.md), so the recipe is placed but not granted, and our code grants it.
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    recipes, _ = dw.load_jsonc(SCRIPTS.parents[2] / "recipes" / "10-soulbearer.jsonc")
    checked = 0
    for row in mods["roster"].rows.values():
        if not (row["enabled"] and row["items"]):
            continue
        recipe = recipes[row["items"]["recipe"]]
        assert recipe["Unlock"] is False and "Discovery" not in recipe
        assert recipe["AddTo"]                                   # still placed at the bench
        checked += 1
    assert checked >= 1


@pytest.mark.parametrize("level,picked,unlocked,ready", [
    (10, True, False, True),       # the goblin (power 2) needs Necromancy 10
    (9, True, False, False),       # not good enough yet
    (99, False, False, False),     # never found the skull
    (99, True, True, False),       # already has it: nothing to do
])
def test_a_skull_recipe_is_ready_once_found_and_good_enough(mods, level, picked, unlocked, ready):
    assert mods["rules"].recipeReady(level, 2, picked, unlocked) is ready


# ---------------------------------------------------------------- the Necromancy Skillcape (SPEC M5, Neal 2026-12-31)

@pytest.mark.parametrize("level,unlocked,ready", [
    (99, False, True),     # level 99: grant it
    (98, False, False),    # not yet
    (99, True, False),     # already has it
])
def test_the_skillcape_recipe_is_ready_at_the_skillcape_level(mods, level, unlocked, ready):
    assert mods["config"].skillcape["level"] == 99
    assert mods["rules"].skillcapeReady(level, unlocked) is ready


# The trimmed cape (P29 step 2): the game's own rule, read from its code (USkillPerkComponent, build 271820): with two
# or more skills at their max level, every maxed skill's trimmed cape unlocks. Ours follows it for Necromancy.
@pytest.mark.parametrize("skills,unlocked,ready", [
    ([(99, 99, True), (99, 99, False)], False, True),            # Necromancy and Mining at max
    ([(99, 99, True), (98, 99, False)], False, False),           # only Necromancy at max
    ([(98, 99, True), (99, 99, False), (99, 99, False)], False, False),   # two others at max, Necromancy not
    ([(99, 99, True), (99, 99, False)], True, False),            # already has it
    ([(99, 99, True), (50, 50, False)], False, True),            # a skill whose max is lower counts at its own max
    ([(99, 99, True), (None, 99, False), (99, None, False)], False, False),   # unreadable skills don't count
])
def test_the_trimmed_cape_needs_necromancy_and_another_skill_at_max(lua, mods, skills, unlocked, ready):
    t = lua.table(*[lua.table(level=lv, max=m, mine=mine) for lv, m, mine in skills])
    assert mods["rules"].trimmedCapeReady(t, unlocked) is ready


# The worn bonus (P29 step 4, Neal 2026-12-31): "While worn, your minions last 25% longer", either cape.
def test_either_necromancy_cape_counts_as_worn(lua, mods):
    rules, cape = mods["rules"], mods["config"].skillcape
    assert len(cape["items"]) == 2
    for path in cape["items"].values():
        assert rules.wearsSkillcape(lua.table("/Game/Some/Helmet.Helmet", path)) is True
    runecrafting = ("/Game/Gameplay/Character/Player/Equipment/Cape/ITEM_Cape_Skillcape_Runecrafting"
                    ".ITEM_Cape_Skillcape_Runecrafting")
    assert rules.wearsSkillcape(lua.table(runecrafting)) is False
    assert rules.wearsSkillcape(lua.table()) is False
    assert rules.wearsSkillcape(None) is False          # the loadout can't be read: no bonus, never an error


@pytest.mark.parametrize("wearing,seconds", [(True, 150), (False, 120)])
def test_the_cape_makes_minions_last_a_quarter_longer(mods, wearing, seconds):
    assert mods["config"].skillcape["longer"] == pytest.approx(0.25)
    assert mods["rules"].withCape(120, wearing) == pytest.approx(seconds)


def test_the_cape_and_the_level_bonus_stack(mods):
    rules = mods["rules"]
    assert rules.withCape(rules.withLevel(120, 99), True) == pytest.approx(178.8 * 1.25)


def test_the_skillcapes_are_free_mystic_forge_recipes_for_our_own_capes():
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    recipes, _ = dw.load_jsonc(SCRIPTS.parents[2] / "recipes" / "20-skillcape.jsonc")
    items, _ = dw.load_jsonc(SCRIPTS.parents[2] / "assets" / "20-items.jsonc")
    assert len(recipes) == 2
    for recipe in recipes.values():
        assert recipe["Unlock"] is False                 # our gate grants the plain one at 99
        # our own tab, never the game's label text: RuneSchema can't join that tab, only duplicate it (P29, Neal)
        assert recipe["AddTo"] == [{"Table": "DT_CraftingStationsDataTable", "Row": "MysticForge",
                                    "Category": "Necromancy Capes"}]
        props = recipe["Properties"]
        assert props["ItemsConsumed"] == []              # free, like the game's capes
        (made,) = props["ItemsCreated"]
        item = items[made["ItemData"]]
        assert "/Cape/ITEM_Cape_" in item["$Clone"] and "Skillcape" in item["$Clone"]
        assert item["GrantedEffects"] == []              # not the donor's bonus
        assert item["SkillPerkRequiredToEquip"] is None  # not the donor skill's 99 perk
        assert "Necromancy" in item["Name"]
        # our own look (P29 step 3): our cooked mesh data, one per body, plain or trimmed to match the cape
        trim = "_Trim" if "trimmed" in made["ItemData"] else ""
        for body in ("Male", "Female"):
            name = f"DA_Necromancy_Skillcape{trim}_MeshData_{body}"
            assert item[f"{body}MeshData"] == f"/Game/Mods/Necromancy/Capes/{name}.{name}"
        icon = f"T_Icon_Necromancy_Skillcape{trim}"                   # our own bag icon (art/capes/cape_icons.py)
        assert item["Icon"] == f"/Game/Mods/Necromancy/UI/Icons/{icon}.{icon}"


def test_the_skillcape_perk_sits_at_the_skillcape_level(mods):
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    skills, _ = dw.load_jsonc(SCRIPTS.parents[2] / "skills" / "10-necromancy.jsonc")
    skill = skills["NewSkills"]["Necromancy"]
    perks = [p for p in skill["Perks"] if p.get("Id") == "Skillcape"]
    assert len(perks) == 1 and perks[0]["Level"] == mods["config"].skillcape["level"]
    assert "Necromancy Skillcape" in perks[0]["Description"]


# Undying Bond (level 95, Neal 2026-12-31): when one of your minions makes a kill, every minion of yours heals a share
# of its maximum health.
@pytest.mark.parametrize("level,most,heal", [(95, 400, 60), (99, 1000, 150), (94, 400, 0), (95, None, 0), (95, 0, 0)])
def test_undying_bond_heals_a_share_of_max_health_from_level_95(mods, level, most, heal):
    bond = mods["config"].undyingBond
    assert bond["level"] == 95 and bond["healShare"] == pytest.approx(0.15)
    assert mods["rules"].undyingBondHeal(level, most) == pytest.approx(heal)


def test_the_undying_bond_perk_sits_at_its_level(mods):
    perks = [p for p in skill_file()["Perks"] if p.get("Id") == "UndyingBond"]
    assert len(perks) == 1 and perks[0]["Level"] == mods["config"].undyingBond["level"]
    assert perks[0]["Name"] == "Undying Bond"
    assert "15%" in perks[0]["Description"]


# ---------------------------------------------------------------- on-screen warnings (M3 P24)

@pytest.mark.parametrize("pl,level", [(1, 1), (2, 10), (3, 20), (7, 80)])
def test_level_needed_for_a_power_level(mods, pl, level):
    assert mods["rules"].levelForPower(pl) == level
    assert mods["rules"].maxPowerLevel(level) >= pl


def test_no_level_is_enough_past_the_table(mods):
    assert mods["rules"].levelForPower(8) is None


def test_warnings_say_what_is_needed(mods):
    m = mods["messages"]
    assert m.tooStrong("Goblin Warrior", 10) == "Goblin Warrior needs Necromancy level 10"
    assert m.tooStrong("Dragon", None) == "Dragon is too strong to summon"
    assert m.minionLimit(1) == "You can only have 1 minion at your level"
    assert m.minionLimit(2) == "You can only have 2 minions at your level"


# --------------------------------------------------------------- which goblins are the goblin family (Neal, 2026-12-20)

GOBLINS = "/Game/Gameplay/AI/GoblinFaction/"


@pytest.mark.parametrize("path,factor", [
    ("MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C", 1),
    ("RangedGoblin/BP_AI_RangedGoblin_Character.BP_AI_RangedGoblin_Character_C", 1),
    ("ShieldGoblin/BP_AI_ShieldGoblin_Character.BP_AI_ShieldGoblin_Character_C", 1),
    ("MeleeGoblin/RuntGoblinVariant/BP_AI_RuntGoblin_Character.BP_AI_RuntGoblin_Character_C", 0.5),
])
def test_every_goblin_kind_is_in_the_goblin_family(mods, path, factor):
    family, got = mods["roster"].familyOf(GOBLINS + path)
    assert family.id == "goblin" and got == factor


def test_other_monsters_have_no_family_of_ours(mods):
    assert mods["roster"].familyOf("/Game/Nope.Nope_C") is None


def test_the_altars_ensouled_goblin_drops_no_goblin_skull(mods):
    ensouled = ("/Game/Gameplay/AI/Ensouled/Goblin/BP_AI_MeleeGoblin_Ensouled_Character"
                ".BP_AI_MeleeGoblin_Ensouled_Character_C")
    assert mods["roster"].familyOf(ensouled) is None


def test_an_archer_corpse_is_still_not_a_warrior(mods):
    archer = GOBLINS + "RangedGoblin/BP_AI_RangedGoblin_Character.BP_AI_RangedGoblin_Character_C"
    row = mods["roster"].byClass(archer)                # Second Chance must not turn an archer into a warrior
    assert row is None or row.id == "goblin_archer"     # since M5 it is its own row (off until it passes)
    assert mods["roster"].byClass(archer) != mods["roster"].byId("goblin_warrior")


# ---------------------------------------------------------------- where the player is looking (M4 P19)

def xyz(lua, x, y, z):
    return table(lua, x=x, y=y, z=z)


def test_forward_uses_unreal_pitch_and_yaw(mods):
    f = mods["aim"].forward(0, 90)
    assert (f.x, f.y, f.z) == pytest.approx((0, 1, 0))
    assert mods["aim"].forward(-90, 0).z == pytest.approx(-1)


def test_a_point_in_range_is_used_just_short_of_the_hit(lua, mods):
    # 10 m ahead, in range: pulled back so a monster isn't placed inside a wall.
    t = mods["aim"].target(xyz(lua, 0, 0, 100), 0, xyz(lua, 1000, 0, 40), 15)
    assert t.x == pytest.approx(1000 - mods["aim"].PULLBACK_CM)
    assert t.y == pytest.approx(0)
    assert t.top > 40 > t.bottom


def test_a_point_too_far_away_is_brought_into_range(lua, mods):
    t = mods["aim"].target(xyz(lua, 0, 0, 100), 0, xyz(lua, 0, 9000, 500), 15)
    assert (t.x, t.y) == pytest.approx((0, 1500))
    assert t.top > 100 > t.bottom


def test_looking_at_the_sky_uses_full_range_along_the_view(lua, mods):
    t = mods["aim"].target(xyz(lua, 10, 20, 100), 180, None, 15)
    assert (t.x, t.y) == pytest.approx((10 - 1500, 20))


def test_looking_at_your_feet_keeps_the_monster_off_you(lua, mods):
    t = mods["aim"].target(xyz(lua, 0, 0, 100), 90, xyz(lua, 0, 10, 0), 15)
    assert (t.x, t.y) == pytest.approx((0, mods["aim"].NEAREST_CM))


def test_only_walkable_ground_counts(mods):
    assert mods["aim"].walkable(1.0) and mods["aim"].walkable(0.8)
    assert not mods["aim"].walkable(0.3)
    assert not mods["aim"].walkable(None)


def test_last_rites_acts_on_the_newest_minion_that_is_not_a_copy(lua, mods):
    m = mods["minions"]
    r = m.new()
    target, why = m.newest(r)
    assert target is None and why == "no minion out"
    m.add(r, minion(lua, "old"))
    m.add(r, minion(lua, "new", kind="raised"))
    m.add(r, minion(lua, "copy", kind="copy"))
    assert m.newest(r)[0].handle == "new"


def test_scout_says_why_it_did_nothing(mods):
    assert mods["messages"].noMinion() == "You have no minion to send"
    assert mods["messages"].cantReach() == "Your minion can't get there"
    assert mods["messages"].noRoom("Goblin") == "Goblin couldn't appear here. Try a more open spot"


def test_scout_sends_every_minion_and_copy(lua, mods):
    # Neal, 2026-12-21: "I think scout should apply to all minions spawned".
    send = lua.eval("""function(minions)
        local reg = minions.new()
        minions.add(reg, { handle = "a", monsterId = "goblin_warrior", kind = "summoned" }, 0)
        minions.add(reg, { handle = "b", monsterId = "goblin_warrior", kind = "summoned" }, 0)
        minions.add(reg, { handle = "c", monsterId = "goblin_warrior", kind = "copy", parent = "a" }, 0)
        local asked = {}
        local sent = minions.sendAll(reg, function(h) table.insert(asked, h); return h ~= "b" end)
        local names = {}
        for _, m in ipairs(sent) do table.insert(names, m.handle) end
        return table.concat(asked, ","), table.concat(names, ",")
    end""")
    asked, sent = send(mods["minions"])
    assert asked == "a,b,c"          # one that can't get there doesn't stop the others
    assert sent == "a,c"


def test_scout_can_never_send_a_minion_past_the_leash(mods):
    # The leash is measured from the player, so a minion at full scout range must be well inside it.
    assert mods["config"].scoutRangeM < mods["config"].leashM


def test_every_spell_the_scripts_watch_is_defined_and_unlocked():
    spells = set(read_jsonc("spells/10-spells.jsonc")["NewSpells"])
    perks = {p["Spell"].rsplit("USD_", 1)[1]: p["Level"]
             for p in read_jsonc("skills/10-necromancy.jsonc")["NewSkills"]["Necromancy"]["Perks"] if "Spell" in p}
    lua = (MOD_ROOT / "ue4ss/Necromancy/Scripts/game.lua").read_text(encoding="utf-8")
    watched = set(re.findall(r"Necromancy/Spells/USD_\w+\.USD_(\w+)", lua))
    assert spells == set(perks) == watched
    assert perks["Scout"] == 15 and perks["LastRites"] == 30 and perks["Rupture"] == 60
    assert perks["Horde"] == 99


def test_night_of_the_living_dead_spell_numbers():
    # SPEC 2: the longest cooldown, 15 minutes (Neal 2026-12-17; tune).
    spells = read_jsonc("spells/10-spells.jsonc")
    horde = spells["NewSpells"]["Horde"]
    assert horde["Name"] == "Night of the Living Dead"
    assert horde["Cooldown"] == 900.0
    assert max(s["Cooldown"] for s in spells["NewSpells"].values()) == horde["Cooldown"]


# ---------------------------------------------------------------- Night of the Living Dead (SPEC 2)

def test_the_horde_is_10_skeletons_of_three_kinds_mixed(mods):
    # Neal 2026-12-27: 10 skeletons, 3 minutes, warriors, marauders and archers; never the skeletal necromancer.
    rules, roster, config = mods["rules"], mods["roster"], mods["config"]
    picks = rules.hordePicks(config.hordeMix, config.hordeLimit)
    ids = [picks[i] for i in range(1, len(picks) + 1)]
    assert len(ids) == 10 == config.hordeLimit
    assert set(ids) == {"skeleton_warrior", "skeleton_marauder", "skeleton_archer"}
    assert ids[:3] == ["skeleton_warrior", "skeleton_marauder", "skeleton_archer"]     # mixed as they rise
    assert config.hordeSeconds == 180
    for i in ids:
        row = roster.byId(i)
        assert row.follower and not row.neverHorde
        assert row.powerLevel == 6                                                # Neal: "make it power 6"


def test_a_smaller_horde_takes_from_each_kind_in_turn(lua, mods):
    rules = mods["rules"]
    mix = lua.eval('{ { id = "a", count = 2 }, { id = "b", count = 1 } }')
    picks = rules.hordePicks(mix, 2)
    assert [picks[1], picks[2]] == ["a", "b"] and len(picks) == 2
    picks = rules.hordePicks(mix, 5)                                               # never more than the mix holds
    assert [picks[i] for i in range(1, len(picks) + 1)] == ["a", "b", "a"]
    assert len(rules.hordePicks(mix, 0)) == 0


# ---------------------------------------------------------------- Last Rites (SPEC 2)

def blessed(lua, m, seconds=120.0):
    r = m.new()
    m.add(r, minion(lua, "g", expires=seconds, startedAt=0.0, seconds=seconds))
    return r


def test_a_kill_adds_time_only_while_blessed(lua, mods):
    m = mods["minions"]
    r = blessed(lua, m)
    assert m.killed(r, "g", 5.0) is None                          # not blessed yet
    m.bless(r, "g", 10.0)
    assert m.killed(r, "g", 20.0) == (15, "g")
    assert m.get(r, "g").expiresAt == 135
    assert m.killed(r, "g", 40.0) == (15, "g")                    # the last moment of 30 s
    assert m.killed(r, "g", 40.1) is None
    assert m.get(r, "g").expiresAt == 150


def test_last_rites_never_more_than_doubles_a_minions_time(lua, mods):
    m = mods["minions"]
    r = blessed(lua, m, seconds=20.0)
    m.bless(r, "g", 0.0)
    assert m.killed(r, "g", 1.0) == (15, "g")
    assert m.killed(r, "g", 2.0) == (5, "g")
    assert m.killed(r, "g", 3.0) == (0, "g")
    m.bless(r, "g", 4.0)                                          # casting again doesn't lift the limit
    assert m.killed(r, "g", 5.0) == (0, "g")
    assert m.get(r, "g").expiresAt == 40


def test_a_copys_kill_extends_the_original_and_never_the_copy(lua, mods):
    m = mods["minions"]
    r = blessed(lua, m)
    m.add(r, minion(lua, "c", kind="copy", expires=50.0, startedAt=0.0, seconds=30.0, parent="g"))
    m.bless(r, "g", 0.0)
    assert m.killed(r, "c", 1.0) == (15, "g")
    assert m.get(r, "g").expiresAt == 135 and m.get(r, "c").expiresAt == 50
    m.remove(r, "g")
    assert m.killed(r, "c", 2.0) is None


def test_kills_by_strangers_are_ignored(lua, mods):
    m = mods["minions"]
    r = blessed(lua, m)
    m.bless(r, "g", 0.0)
    assert m.killed(r, "someone else", 1.0) is None
    assert mods["messages"].noMinionToBless() == "You have no minion to bless"


# ---------------------------------------------------------------- the countdown icons (M4)

def test_every_minion_has_a_countdown_oldest_first(lua, mods):
    m = mods["minions"]
    r = blessed(lua, m)
    m.add(r, minion(lua, "c", kind="copy", expires=40.0, startedAt=10.0, seconds=30.0, parent="g"))
    rows = list(m.countdowns(r, 30.0).values())
    assert [(x.left, x.percent) for x in rows] == [(90, pytest.approx(0.75)), (10, pytest.approx(1 / 3))]


# Telling minions apart (M5, Neal 2026-12-31: "existing icons or images ... natural to the player"): each countdown
# shows the monster's own journal portrait (the game's, by path), with a badge for its fighting style (the game's
# Attack, Ranged and Magic skill icons) and our Clockwork Triplicate mark on a copy.
def test_a_countdown_says_which_minion_it_is(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "g", expires=120.0, startedAt=0.0, seconds=120.0))
    m.add(r, minion(lua, "c", kind="copy", expires=40.0, startedAt=10.0, seconds=30.0, parent="g"))
    rows = list(m.countdowns(r, 30.0).values())
    assert [(x.monsterId, x.kind) for x in rows] == [("goblin_warrior", "summoned"), ("goblin_warrior", "copy")]


def test_every_minion_and_horde_kind_has_a_journal_portrait(mods):
    roster, config = mods["roster"], mods["config"]
    ids = [r["id"] for r in roster.rows.values() if r["enabled"]] + [h["id"] for h in config.hordeMix.values()]
    assert len(ids) >= 39
    for rid in ids:
        path = roster.byId(rid).portrait
        assert path, rid
        name = path.rsplit("/", 1)[1].split(".")[0]
        assert name.startswith("T_Icon_Journal_") and path.endswith("." + name), (rid, path)
        assert path.startswith(("/ScornedWilderness/UI/Icons/Journal/", "/Game/Art/UI/Icons/Journal/")), (rid, path)


@pytest.mark.parametrize("role,kind,badge", [
    ("melee", "summoned", "T_Notification_Skill_Attack"), ("ranged", "raised", "T_Notification_Skill_Ranged"),
    ("magic", "horde", "T_Notification_Skill_Magic"), ("beast", "summoned", None), ("large", "summoned", None),
    ("melee", "copy", "T_Skill_Necromancy_ClockworkTriplicate"),
    ("beast", "copy", "T_Skill_Necromancy_ClockworkTriplicate"),
])
def test_a_countdown_badge_shows_fighting_style_or_copy(mods, role, kind, badge):
    got = mods["rules"].countdownBadge(role, kind)
    assert (got and got.rsplit(".", 1)[1]) == badge


def test_a_countdown_rounds_up_and_never_goes_below_zero(lua, mods):
    m = mods["minions"]
    r = blessed(lua, m)
    assert m.countdowns(r, 119.5)[1].left == 1
    assert (m.countdowns(r, 125.0)[1].left, m.countdowns(r, 125.0)[1].percent) == (0, 0)


def test_added_time_fills_the_ring_and_makes_it_flash_for_a_moment(lua, mods):
    m, cfg = mods["minions"], mods["config"]
    r = blessed(lua, m)
    m.bless(r, "g", 0.0)
    assert not m.countdowns(r, 5.0)[1].flash
    m.killed(r, "g", 5.0)
    row = m.countdowns(r, 5.0)[1]
    assert (row.left, row.percent, row.flash) == (130, 1, True)   # more than its starting time: a full ring
    assert not m.countdowns(r, 5.0 + cfg.countdownFlashSeconds + 0.1)[1].flash


# ---------------------------------------------------------------- Soul Rupture (SPEC 2 and 5 rule 1)

def test_rupture_takes_every_minion_and_copy(lua, mods):
    # Neal, 2026-12-21: "works on all summoned minions at once".
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "old"))
    m.add(r, minion(lua, "new"))
    m.add(r, minion(lua, "c1", kind="copy", parent="new"))
    m.add(r, minion(lua, "c2", kind="copy", parent="old"))
    group = list(m.ruptureGroup(r).values())
    assert [(g.handle, g.share) for g in group] == [
        ("old", 1), ("new", 1), ("c1", 1), ("c2", 1)]   # copies are as strong as their original (Neal, 2027-01-01)


def test_an_aimed_rupture_takes_only_the_minions_in_the_circle(lua, mods):
    # Neal, 2026-12-21: aim it like Splinter; only the minions inside the circle explode.
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "in"))
    m.add(r, minion(lua, "out"))
    m.add(r, minion(lua, "c", kind="copy", parent="out"))
    inside = lua.eval('function(handle) return handle ~= "out" end')
    assert [g.handle for g in m.ruptureGroup(r, inside).values()] == ["in", "c"]
    group, why = m.ruptureGroup(r, lua.eval("function() return false end"))
    assert group is None and why == "no minion in the circle"


def test_the_outline_lights_up_exactly_the_minions_rupture_would_take(lua, mods):
    m = mods["minions"]
    r = m.new()
    for h in ("near", "edge", "far", "lost"):
        m.add(r, minion(lua, h))
    metres = lua.eval('function(h) return ({ near = 1, edge = 5, far = 5.1 })[h] end')   # "lost": position unknown
    lit = m.inCircle(r, metres, 5)
    assert sorted(lit.keys()) == ["edge", "near"]
    inside = lua.eval("function(lit) return function(h) return lit[h] == true end end")(lit)
    assert [g.handle for g in m.ruptureGroup(r, inside).values()] == ["near", "edge"]


def test_a_minion_that_glowed_just_before_the_cast_still_explodes(lua, mods):
    # 2026-12-21 15:30: the goblin stepped out of the dome 0.14 s before the cast arrived, and was left out.
    glowed = lua.eval('{ a = 10.0, b = 9.6, c = 9.0 }')
    chosen = mods["minions"].glowedRecently(glowed, 10.1, 0.5)
    assert sorted(chosen.keys()) == ["a", "b"]


def test_a_raised_minion_and_its_copies_hit_softer(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "g", kind="raised"))
    m.add(r, minion(lua, "c", kind="copy", parent="g"))
    assert [g.share for g in m.ruptureGroup(r).values()] == [0.5, 0.5]   # a copy blasts like its original


def test_rupture_without_a_minion_does_nothing(lua, mods):
    m = mods["minions"]
    r = m.new()
    assert m.ruptureGroup(r)[0] is None


def test_rupture_takes_copies_whose_original_has_died(lua, mods):
    # Boss fight 2026-12-21: the copied goblin died first, and its copies were left out.
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "other"))
    m.add(r, minion(lua, "raised", kind="raised"))
    m.add(r, minion(lua, "c", kind="copy", parent="raised"))
    m.remove(r, "raised")
    # The copy keeps the strength of what it was copied from.
    assert [(g.handle, g.share) for g in m.ruptureGroup(r).values()] == [("other", 1), ("c", 0.5)]
    m.remove(r, "other")
    assert [(g.handle, g.share) for g in m.ruptureGroup(r).values()] == [("c", 0.5)]


def test_rupture_hits_whatever_is_fighting_your_minions(mods):
    # 2026-12-21 15:05: a giant rat fighting our goblin wasn't hit, because it wasn't hostile to the player.
    foe = mods["rules"].isFoe
    assert foe("2", None, 100)                  # hostile to you
    assert foe("1", 95, 100)                    # fought one of your minions 5 s ago
    assert not foe("1", 80, 100)                # too long ago
    assert not foe("1", None, 100)              # a peaceful animal nobody is fighting
    assert not foe("0", 99, 100)                # never a friend


def test_minions_leave_peaceful_animals_alone_until_provoked(mods):
    # Neal, 2026-12-21: "leave peaceful animals alone unless they are hurt by them or I am being hurt".
    leave = mods["rules"].leaveAlone
    assert leave(True, None, 100)               # seen neutral to you, never attacked us
    assert not leave(True, 95, 100)             # it attacked you or a minion 5 s ago
    assert leave(True, 50, 100)                 # long ago: peaceful again
    assert not leave(False, None, 100)          # a monster, hostile when first seen


def test_a_called_off_minion_thinks_again_once_back_or_after_a_few_seconds(mods):
    wake = mods["rules"].wakeBrain
    assert not wake(10, 11, 8)                  # just stopped, still far
    assert wake(10, 11, 3.5)                    # back beside you
    assert wake(10, 13, 8)                      # 3 s at most, so it can never stay switched off
    assert wake(10, 11, None)                   # can't tell where it is: wake it


def test_rupture_damage_grows_with_the_monsters_power(mods):
    rules = mods["rules"]
    assert rules.ruptureDamage(2, 1) == 100
    assert rules.ruptureDamage(4, 0.5) == 100


def test_overlapping_blasts_add_up_and_never_hit_your_minions(lua, mods):
    m = mods["minions"]
    r = m.new()
    m.add(r, minion(lua, "mine"))
    blasts = lua.eval('{ { damage = 100, targets = { "a", "mine", "b" } }, { damage = 40, targets = { "b" } } }')
    assert [(h.key, h.damage) for h in m.blastHits(r, blasts).values()] == [("a", 100), ("b", 140)]


# ---------------------------------------------------------------- small bonuses every level (SPEC 3)

@pytest.mark.parametrize("level,seconds", [(1, 120), (62, 156.6), (99, 178.8)])
def test_minions_last_half_a_percent_longer_each_level(mods, level, seconds):
    assert mods["rules"].withLevel(120, level) == pytest.approx(seconds)


def test_soul_recovery_grows_to_about_a_quarter(mods):
    rules = mods["rules"]
    assert not rules.recoversWisp("summoned", 1, 0.003)
    assert rules.recoversWisp("summoned", 99, 0.247) and not rules.recoversWisp("summoned", 99, 0.248)


@pytest.mark.parametrize("kind", ["raised", "copy"])
def test_soul_recovery_is_only_for_skull_minions(mods, kind):
    assert not mods["rules"].recoversWisp(kind, 99, 0.0)


# ---------------------------------------------------------------- what the Skills panel promises (SPEC 3)

def skill_file():
    return read_jsonc("skills/10-necromancy.jsonc")["NewSkills"]["Necromancy"]


def test_the_row_for_every_level_shows_the_real_bonus(mods):
    bands = skill_file()["MinorPerks"]["Bands"]
    assert [(b["To"], b["Amount"]) for b in bands] == [(99, mods["config"].longerPerLevel)]
    assert {b["Text"] for b in bands} == {mods["messages"].levelBonus()}


def test_minion_slots_and_monster_levels_are_listed_at_their_real_level(mods):
    perks = {p["Id"]: p["Level"] for p in skill_file()["Perks"]}
    slots = list(mods["config"].minionCapLevels.values())
    assert [perks["TwoMinions"], perks["ThreeMinions"], perks["FourMinions"]] == slots[1:]


def test_each_power_level_has_a_souls_perk_naming_its_families(mods):
    # M5 (SPEC: "the skill page names what each level gives, Runecrafting style, one perk per region"). The game's own
    # words: "Earth Runes" / "Unlocks recipe for Earth Runes, craftable at the Rune Altar." (ST_Skills_Perks).
    roster, rules = mods["roster"], mods["rules"]
    perks = {p["Id"]: p for p in skill_file()["Perks"]}
    tiers = {}
    for row in roster.rows.values():
        if row["enabled"]:
            tiers.setdefault(int(row["powerLevel"]), set()).add(row["family"])
    assert len(tiers) >= 5
    for pl, families in tiers.items():
        perk = perks["Souls" + str(pl)]
        assert perk["Level"] == rules.levelForPower(pl), pl
        assert perk["Name"].endswith("Souls") or perk["Name"].endswith("Souls II"), perk["Name"]
        text = perk["Description"].lower()
        assert text.startswith("unlocks soulbearer skull recipes for ") and "craftable at the ossuary altar" in text
        for family in families:
            word = {"wolf": "wolves"}.get(family, family)        # the plural the page uses
            assert word in text.replace("-", ""), (pl, family)


def test_perks_are_in_level_order_with_their_own_ids():
    perks = skill_file()["Perks"]
    assert [p["Level"] for p in perks] == sorted(p["Level"] for p in perks)
    assert len({p["PersistenceID"] for p in perks}) == len(perks)


def test_a_stray_hit_is_given_back_but_never_more_than_was_lost(mods):
    give = mods["rules"].giveBack
    assert give(57, 57) == 57
    assert give(107, 57) == 57       # the boss did the other 50
    assert give(33, 57) == 33        # never more than was lost
    assert give(50, 0) == 0
    assert give(0, 57) == 0
    assert give(-5, 57) == 0


def test_frame_stats_give_average_fps_and_the_worst_frame(lua, mods):
    # P22 Crowd: frame times sampled for a second become one log line.
    stats = mods["rules"].frameStats
    fps, worst = stats(lua.table(0.02, 0.02, 0.02, 0.04))
    assert round(fps) == 40 and round(worst * 1000) == 40
    assert stats(lua.table()) == (None, None)


def test_a_minion_is_stuck_when_far_from_you_and_not_moving(lua, mods):
    # P22 Crowd: goblins froze in place while the player walked away (2026-12-22).
    cfg, stuck = mods["config"], mods["rules"].crowdStuck
    far, slow = cfg.crowdStuckM + 1, cfg.crowdStillSpeed - 1
    assert stuck(slow, far)
    assert not stuck(slow, cfg.crowdStuckM - 1)          # standing beside you is just idle
    assert not stuck(cfg.crowdStillSpeed + 1, far)       # walking towards you


def test_a_stuck_minion_is_sent_back_to_you_after_a_few_seconds_then_not_too_often(lua, mods):
    # P22: in a crowd, minions blocked at a rock go idle and never follow again (2026-12-22, 11 of 25).
    cfg, nudge = mods["config"], mods["rules"].shouldNudge
    after, every = cfg.unstickAfterSeconds, cfg.unstickEverySeconds
    assert not nudge(None, None, 100)                       # not stuck
    assert not nudge(100, None, 100 + after - 0.1)          # only just stopped
    assert nudge(100, None, 100 + after)
    assert not nudge(100, 100 + after, 100 + after + every - 0.1)   # ordered a moment ago
    assert nudge(100, 100 + after, 100 + after + every)


def test_a_soul_belongs_to_the_region_its_power_level_comes_from(lua, mods):
    # SPEC section 4 (Neal, 2026-12-23): 1-2 Brynmoor, 3-4 Ghornfell, 5 Fellhollow, 6 Dowdun Reach, 7 Umbral Sands.
    region = mods["rules"].soulRegion
    assert [region(p) for p in (1, 2, 3, 4, 5, 6, 7)] == [1, 1, 2, 2, 3, 4, 5]
    assert region(8) == 5          # Scorned Wilderness isn't placed yet: the top region until it is
    assert region(None) == 1


def test_every_region_has_an_edge_glow_colour(lua, mods):
    # The glow (Neal, 2026-12-23): the body is the wisp green; the edge is the soul's region colour.
    cfg = mods["config"]
    for r in range(1, 6):
        c = cfg.soulEdgeColours[r]
        assert len(c) == 3 and all(0 <= c[i] <= 1 for i in range(1, 4))
    assert len(cfg.soulBodyColour) == 3


def test_soulbearer_recipes_are_on_the_ossuary_altar_only():
    # SPEC (Neal, 2026-12-28): the recipes move to the Ossuary Altar from the workbench. P27 step 2.
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    mod = SCRIPTS.parents[2]
    recipes, _ = dw.load_jsonc(mod / "recipes" / "10-soulbearer.jsonc")
    raw, _ = dw.load_jsonc(mod / "raw" / "20-ossuary-altar.jsonc")
    rows = raw["/Game/Gameplay/World/Stations/DT_CraftingStationsDataTable.DT_CraftingStationsDataTable"]
    assert rows["NecromancyOssuaryAltar"]["DisplayNameOverride"] == "Ossuary Altar"
    assert len(recipes) >= 35
    for key, recipe in recipes.items():
        assert len(recipe["AddTo"]) == 1, key
        assert {k: v for k, v in recipe["AddTo"][0].items() if k != "Category"} == {
            "Table": "DT_CraftingStationsDataTable", "Row": "NecromancyOssuaryAltar"}, key


def test_soulbearer_recipes_sit_under_their_regions_tab():
    # Neal, 2026-12-30 (P28 run 1): the altar's screen groups the recipes by region, one tab each. The tab is the
    # region of the wisps the recipe takes, named as that wisp is ("Brynmoor Soul Wisp" -> "Brynmoor").
    import sys
    sys.path.insert(0, str(SCRIPTS.parents[3].parent / "tools"))
    import dw
    mod = SCRIPTS.parents[2]
    recipes, _ = dw.load_jsonc(mod / "recipes" / "10-soulbearer.jsonc")
    items, _ = dw.load_jsonc(mod / "assets" / "20-items.jsonc")
    wisps = {path: item["Name"].removesuffix(" Soul Wisp") for path, item in items.items()
             if item.get("InternalName", "").startswith("necromancy_wisp_")}
    assert len(wisps) == 5
    seen = []
    for key, recipe in recipes.items():
        used = [i["ItemData"] for i in recipe["Properties"]["ItemsConsumed"] if i["ItemData"] in wisps]
        assert len(used) == 1, key
        tab = wisps[used[0]]
        assert recipe["AddTo"][0]["Category"] == tab, key
        if tab not in seen:
            seen.append(tab)
    # The tabs appear in the order the recipes are placed: keep the file in region order, Brynmoor first.
    order = [wisps[p] for p in items if p in wisps]
    assert seen == [t for t in order if t in seen]


# M6 (2027-01-01): the release must not change the game's own things. The goblin used to be summoned through the
# Pharaoh's Sceptre's follower asset, re-pointed at it (M0 probe P3d), so the Sceptre summoned a goblin too.
FOLLOWERS_PY = MOD_ROOT.parents[1] / "unreal" / "Scripts" / "make_followers.py"


def test_every_minion_is_summoned_through_one_of_our_own_follower_assets(lua, mods):
    ours = set(re.findall(r'^\s*"(DA_Necromancy_Follower_\w+)": \(', FOLLOWERS_PY.read_text(encoding="utf-8"), re.M))
    rows = [r for r in mods["roster"].rows.values() if r.follower]
    assert rows
    for r in rows:
        m = re.fullmatch(r"/Game/Mods/Necromancy/Followers/(\w+)\.(\w+)", r.follower)
        assert m and m[1] == m[2] and m[1] in ours, r.follower


# assets/ sets an asset's fields, so each key must be a new asset of ours. raw/ only adds new rows to the game's
# tables (a montage row, the altar's crafting station row), which changes nothing the game already has.
def test_no_asset_file_rewrites_one_of_the_games_own_assets():
    ours = ("/Game/RuneSchema/Necromancy/", "/Game/Mods/Necromancy/")
    for path in sorted((MOD_ROOT / "assets").glob("*.jsonc")):
        for key in read_jsonc(path.relative_to(MOD_ROOT).as_posix()):
            assert key.startswith(ours), f"{path.name} rewrites the game's {key}"
