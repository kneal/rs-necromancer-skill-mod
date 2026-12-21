"""Draws the Necromancy spell icons in Dragonwilds' own spell-icon style (original art, ours; SPEC section 9).

Style, read off the game's 34 spell unlock icons (T_Skill_<Skill>_Spell_*, 292x292, 2026-12-21):
  1. one flat silhouette in silver, no outline (lit side ~190 grey, shaded side ~150);
  2. detail is negative space (holes and cuts), not drawn lines;
  3. lighter on the left, darker on the right, with a fine speckled grain;
  4. motion lines, sparkles and shards drawn in the same silver;
  5. upgraded spells carry a "+" (we have none).
Every icon is built around the skill icon's skull (necromancy_skill_icon.py), so the set reads as one skill.

Usage: python art/icons/necromancy_spell_icons.py [out_dir] [game_spell_icons_dir]
Writes T_Skill_Necromancy_<Spell>.png (292x292) for each spell, and spell_preview.png beside the game's
own spell icons when game_spell_icons_dir holds them as PNGs. Those are Jagex's art: compare only, never
commit them.
"""
import glob
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import necromancy_skill_icon as base  # noqa: E402  the skull, the shading and the grain

s, pts, mask, W = base.s, base.pts, base.mask, base.W
SILVER_LIGHT = (196, 195, 196)
SILVER_DARK = (150, 149, 150)
SIZE = 292


# ---------------------------------------------------------------- building blocks (design units, 200 x 200)
def grow(m, units):
    """The mask widened by `units` all round: used as a thin cut so overlapping parts read apart."""
    r = max(1, s(units))
    return m.filter(ImageFilter.MaxFilter(r * 2 + 1))


def over(back, front, gap=2.5, solid=None):
    """front laid over back, with a thin gap cut into back around it. solid is front with its holes filled,
    so nothing behind shows through a skull's sockets."""
    return ImageChops.lighter(ImageChops.subtract(back, grow(front if solid is None else solid, gap)), front)


def skull(k, cx, cy, cracks=False, solid=False):
    """The skill icon's skull (sockets and nose cut out), scaled by k and centred on (cx, cy).
    solid: the outline only, holes filled, for over()."""
    m = base.skull() if solid else ImageChops.subtract(base.skull(), base.holes())
    if cracks:
        d = ImageDraw.Draw(m)
        for line in ([(100, 22), (93, 40), (104, 52), (96, 66)], [(158, 70), (140, 66), (134, 80)],
                     [(42, 64), (58, 60), (62, 74)]):
            d.line(pts(line), fill=0, width=s(4), joint="curve")
    m = m.crop(base.skull().getbbox())
    m = m.resize((max(1, int(m.width * k)), max(1, int(m.height * k))), Image.LANCZOS)
    out = mask()
    out.paste(m, (s(cx) - m.width // 2, s(cy) - m.height // 2))
    return out


def star(cx, cy, r, thin=0.22):
    """A four-pointed sparkle."""
    m = mask()
    w = r * thin
    ImageDraw.Draw(m).polygon(pts([(cx, cy - r), (cx + w, cy - w), (cx + r, cy), (cx + w, cy + w),
                                   (cx, cy + r), (cx - w, cy + w), (cx - r, cy), (cx - w, cy - w)]), fill=255)
    return m


def streak(x1, x2, y, w, angle=0.0):
    """A motion line, pointed at x1 and widest at x2, turned by angle (degrees) about its wide end."""
    a = math.radians(angle)
    def rot(x, yy):
        dx, dy = x - x2, yy - y
        return (x2 + dx * math.cos(a) - dy * math.sin(a), y + dx * math.sin(a) + dy * math.cos(a))
    m = mask()
    ImageDraw.Draw(m).polygon(pts([rot(x1, y), rot(x2, y - w / 2), rot(x2 + w * 0.4, y), rot(x2, y + w / 2)]), fill=255)
    return m


def shard(cx, cy, angle, length, width):
    """A pointed splinter flying outwards along angle (degrees, 0 = right, 90 = down)."""
    a = math.radians(angle)
    ux, uy, px, py = math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
    m = mask()
    ImageDraw.Draw(m).polygon(pts([(cx - ux * length * 0.15 + px * width / 2, cy - uy * length * 0.15 + py * width / 2),
                                   (cx + ux * length, cy + uy * length),
                                   (cx - ux * length * 0.15 - px * width / 2, cy - uy * length * 0.15 - py * width / 2)]), fill=255)
    return m


def hand(cx, base_y, k=1.0, tilt=0.0):
    """A skeletal hand reaching up, palm at the bottom, fingers spread; bones split by small cuts at the joints."""
    m = mask()
    d = ImageDraw.Draw(m)
    def at(x, y):          # hand space (origin at the wrist's top centre, up is negative y) -> design units
        a = math.radians(tilt)
        return (cx + (x * math.cos(a) - y * math.sin(a)) * k, base_y + (x * math.sin(a) + y * math.cos(a)) * k)
    d.polygon(pts([at(-9, 14), at(-15, -14), at(-9, -24), at(9, -24), at(15, -14), at(9, 14)]), fill=255)   # palm + wrist
    fingers = [(-11, -22, -30, -62), (-4, -24, -11, -76), (4, -24, 9, -76), (11, -22, 28, -64)]
    for x0, y0, x1, y1 in fingers:
        d.line(pts([at(x0, y0), at(x1, y1)]), fill=255, width=s(5.5 * k))
        d.ellipse(pts([at(x1 - 3.3, y1 - 3.3), at(x1 + 3.3, y1 + 3.3)]), fill=255)
    d.line(pts([at(-13, -6), at(-30, -18), at(-40, -32)]), fill=255, width=s(5.5 * k), joint="curve")      # thumb
    d.ellipse(pts([at(-43.3, -35.3), at(-36.7, -28.7)]), fill=255)
    for x0, y0, x1, y1 in fingers:              # knuckle cuts, a third and two thirds up each finger
        for t in (0.38, 0.7):
            jx, jy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            nx, ny = -(y1 - y0), (x1 - x0)
            n = math.hypot(nx, ny) or 1
            d.line(pts([at(jx - nx / n * 5, jy - ny / n * 5), at(jx + nx / n * 5, jy + ny / n * 5)]), fill=0, width=s(1.8 * k))
    d.line(pts([at(-29, -23), at(-25, -13)]), fill=0, width=s(1.8 * k))
    return m


def mound(cx, top, w, h):
    """A low heap of earth with a couple of clods on top."""
    m = mask()
    d = ImageDraw.Draw(m)
    d.ellipse([s(cx - w / 2), s(top), s(cx + w / 2), s(top + h * 2)], fill=255)
    d.rectangle([0, s(top + h), W, W], fill=0)
    d.ellipse([s(cx - w * 0.38), s(top - 4), s(cx - w * 0.38 + 12), s(top + 6)], fill=255)
    d.ellipse([s(cx + w * 0.3), s(top - 2), s(cx + w * 0.3 + 9), s(top + 6)], fill=255)
    return m


def union(*ms):
    out = mask()
    for m in ms:
        out = ImageChops.lighter(out, m)
    return out


# ---------------------------------------------------------------- the six spells
def second_chance():
    # A hand bursting up out of the earth: try to raise a fresh corpse.
    earth = mound(100, 150, 150, 22)
    h = hand(100, 158, k=1.3)
    art = over(earth, h)
    for cx, cy, r in ((44, 60, 11), (156, 70, 9), (150, 34, 6), (56, 118, 5)):
        art = ImageChops.lighter(art, star(cx, cy, r))
    for cx, cy, a in ((40, 146, 200), (162, 146, -20), (52, 132, 230), (150, 132, -50)):
        art = ImageChops.lighter(art, shard(cx, cy, a, 12, 5))
    return art


def scout():
    # The skull rushing forward on speed lines: send every minion where you aim.
    sk = skull(0.72, 112, 100)
    lines = union(streak(10, 70, 72, 9), streak(2, 66, 100, 11), streak(14, 70, 128, 9))
    art = over(lines, sk, solid=skull(0.72, 112, 100, solid=True))
    d = ImageDraw.Draw(art)
    for x in (166, 186):
        d.line(pts([(x - 9, 82), (x + 2, 100), (x - 9, 118)]), fill=255, width=s(7), joint="curve")
    return art


def last_rites():
    # The skull under a halo, with rays: bless your newest minion.
    sk = skull(0.78, 100, 118)
    halo = mask()
    d = ImageDraw.Draw(halo)
    d.ellipse([s(52), s(22), s(148), s(50)], fill=255)
    d.ellipse([s(64), s(29), s(136), s(43)], fill=0)
    art = over(halo, sk, solid=skull(0.78, 100, 118, solid=True))
    for a in (-150, -120, -90, -60, -30):
        r0, r1 = 58, 72
        x, y = 100 + math.cos(math.radians(a)) * 0, 36
        art = ImageChops.lighter(art, shard(100 + math.cos(math.radians(a)) * r0 * 0.9,
                                            44 + math.sin(math.radians(a)) * r0 * 0.45, a, 14, 5))
    for cx, cy, r in ((30, 90, 8), (170, 96, 9), (162, 150, 5)):
        art = ImageChops.lighter(art, star(cx, cy, r))
    return art


def cog(cx, cy, r_out, r_in, hole, teeth=10):
    m = mask()
    d = ImageDraw.Draw(m)
    poly = []
    for i in range(teeth * 4):
        a = 2 * math.pi * i / (teeth * 4)
        r = r_out if (i % 4) in (1, 2) else r_in
        poly.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(pts(poly), fill=255)
    d.ellipse([s(cx - hole), s(cy - hole), s(cx + hole), s(cy + hole)], fill=0)
    return m


def clockwork_triplicate():
    # Three skulls before a cog: two clockwork copies of your newest minion.
    gear = cog(100, 74, 66, 54, 30, teeth=12)
    left, right = skull(0.5, 52, 132), skull(0.5, 148, 132)
    sides = union(skull(0.5, 52, 132, solid=True), skull(0.5, 148, 132, solid=True))
    art = over(over(gear, union(left, right), solid=sides), skull(0.64, 100, 118), solid=skull(0.64, 100, 118, solid=True))
    return art


def soul_rupture():
    # The cracked skull bursting apart, shards flying: every minion in the circle explodes.
    sk = skull(0.66, 100, 104, cracks=True)
    burst = mask()
    for i, a in enumerate(range(-90, 270, 30)):
        r = 66 if i % 2 == 0 else 58
        burst = ImageChops.lighter(burst, shard(100 + math.cos(math.radians(a)) * r * 0.78,
                                                102 + math.sin(math.radians(a)) * r * 0.78, a, 22 if i % 2 == 0 else 14,
                                                8 if i % 2 == 0 else 6))
    art = over(burst, sk, solid=skull(0.66, 100, 104, solid=True))
    for cx, cy, r in ((36, 40, 7), (168, 168, 6)):
        art = ImageChops.lighter(art, star(cx, cy, r))
    return art


def night_of_the_living_dead():
    # A crescent moon over hands rising from the earth: every corpse around you rises at once.
    moon = mask()
    d = ImageDraw.Draw(moon)
    d.ellipse([s(118), s(10), s(182), s(74)], fill=255)
    d.ellipse([s(104), s(2), s(162), s(60)], fill=0)
    earth = mound(100, 160, 196, 18)
    hands = union(hand(52, 168, k=0.82, tilt=-14), hand(150, 170, k=0.78, tilt=12))
    middle = hand(98, 164, k=1.05)
    art = over(over(earth, hands), middle)
    art = ImageChops.lighter(art, moon)
    for cx, cy, r in ((30, 30, 7), (84, 22, 5)):
        art = ImageChops.lighter(art, star(cx, cy, r))
    return art


SPELLS = {
    "SecondChance": second_chance,
    "Scout": scout,
    "LastRites": last_rites,
    "ClockworkTriplicate": clockwork_triplicate,
    "SoulRupture": soul_rupture,
    "NightOfTheLivingDead": night_of_the_living_dead,
}


def render(shape):
    return base.grain(base.two_tone(shape, SILVER_LIGHT, SILVER_DARK))


def preview(out, made, ref_dir):
    """Ours in the top row, a row of the game's own below, on the spellbook's dark panel."""
    ref = []
    if ref_dir:
        for name in ("Woodcutting_Splinter", "Magic_Spell_Confuse", "Magic_Spell_Surge", "Runecrafting_Spell_Windstep",
                     "Cooking_Spell_BonesToPeaches", "Mining_Spell_DivineRock"):
            ref += glob.glob(os.path.join(ref_dir, f"T_Skill_{name}.png"))
    cell = 150
    rows = [made] + ([[Image.open(f).convert("RGBA") for f in ref]] if ref else [])
    sheet = Image.new("RGBA", (cell * len(made) + 10, cell * len(rows) + 10), (36, 34, 40, 255))
    for r, row in enumerate(rows):
        for i, t in enumerate(row):
            t = t.copy()
            t.thumbnail((cell - 14, cell - 14), Image.LANCZOS)
            sheet.alpha_composite(t, (10 + i * cell + (cell - 14 - t.width) // 2, 10 + r * cell + (cell - 14 - t.height) // 2))
    sheet.save(os.path.join(out, "spell_preview.png"))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    made = []
    for name, draw in SPELLS.items():
        icon = base.finish(render(draw()), (SIZE, SIZE), halo=False, pad=0.08)
        icon.save(os.path.join(out, f"T_Skill_Necromancy_{name}.png"))
        made.append(icon)
    preview(out, made, sys.argv[2] if len(sys.argv) > 2 else None)
    print("wrote", out)


if __name__ == "__main__":
    main()
