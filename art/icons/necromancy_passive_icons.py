"""Draws the Necromancy passive-perk icons (the skill rows with no spell), in the same flat silver style as the
spell icons (necromancy_spell_icons.py; original art, ours; SPEC section 9).

Neal, 2026-12-21: the spell rows looked good, but the passives (Third Minion and the like) still showed the game's
generic symbol, so they get pictures too.

Usage: python art/icons/necromancy_passive_icons.py [out_dir]
Writes T_Skill_Necromancy_<Perk>.png (292x292) for each passive and passive_preview.png.
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import necromancy_spell_icons as sp  # noqa: E402  the skull, the helpers and the finish

base, s, pts, mask = sp.base, sp.s, sp.pts, sp.mask


def arc_arrow(cx, cy, r, a0, a1, w):
    """A curved arrow around (cx, cy) from angle a0 to a1 (degrees, clockwise), head at a1."""
    m = mask()
    d = ImageDraw.Draw(m)
    d.arc([s(cx - r), s(cy - r), s(cx + r), s(cy + r)], a0, a1 - 8, fill=255, width=s(w))
    a = math.radians(a1)
    tx, ty = cx + math.cos(a) * r, cy + math.sin(a) * r            # tip
    ux, uy = -math.sin(a), math.cos(a)                              # direction of travel
    bx, by = tx - ux * w * 2.2, ty - uy * w * 2.2
    nx, ny = math.cos(a), math.sin(a)
    d.polygon(pts([(tx + ux * w * 0.6, ty + uy * w * 0.6), (bx + nx * w * 1.5, by + ny * w * 1.5),
                   (bx - nx * w * 1.5, by - ny * w * 1.5)]), fill=255)
    return m


def with_ember(icon, silver=False):
    """The Wraith Ember item art (art/items/soul_wisp.py, ours) laid in the middle of the ring, either in its own
    green or turned to the icons' silver."""
    import numpy as np
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "items"))
    import soul_wisp
    rgb, a = soul_wisp.flame_layer(768)
    if silver:
        lum = rgb @ np.array([0.3, 0.59, 0.11])
        lum = np.clip((lum - 0.15) / 0.75, 0, 1)
        lo, hi = np.array(sp.SILVER_DARK) / 255 * 0.7, np.array([235, 235, 238]) / 255
        rgb = lo + (hi - lo) * lum[..., None]
    em = Image.fromarray((np.concatenate([rgb, a[..., None]], 2) * 255).round().astype(np.uint8), "RGBA")
    em = em.crop(Image.fromarray((a > 0.04).astype(np.uint8) * 255).getbbox())
    ring = icon.getchannel("A").getbbox()
    cx, cy = (ring[0] + ring[2]) / 2, (ring[1] + ring[3]) / 2
    h = int((ring[3] - ring[1]) * 0.66)
    em = em.convert("RGBa").resize((max(1, int(em.width * h / em.height)), h), Image.LANCZOS).convert("RGBA")
    out = icon.copy()
    out.alpha_composite(em, (int(cx - em.width / 2), int(cy - em.height / 2 + h * 0.03)))
    return out


def chevron(cx, cy, w, h, t):
    """An upward rank chevron, w wide, h tall, t thick."""
    m = mask()
    ImageDraw.Draw(m).polygon(pts([(cx - w / 2, cy + h / 2), (cx, cy - h / 2), (cx + w / 2, cy + h / 2),
                                   (cx + w / 2 - t * 1.2, cy + h / 2 + t * 0.2), (cx, cy - h / 2 + t * 1.4),
                                   (cx - w / 2 + t * 1.2, cy + h / 2 + t * 0.2)]), fill=255)
    return m


def soul_recovery():
    # The arrow of a soul's return; the Wraith Ember goes inside it afterwards (with_ember; Neal, 2026-12-21:
    # "our ember logo inside the circle"). Spent minions sometimes give a wisp back.
    art = arc_arrow(100, 100, 82, 200, 520, 9)
    for cx, cy, r in ((40, 40, 7), (162, 158, 6)):
        art = ImageChops.lighter(art, sp.star(cx, cy, r))
    return art


def stronger_souls():
    # The skull ranked up, two chevrons rising above it: power level 2 monsters.
    sk = sp.skull(0.62, 100, 124)
    ch = sp.union(chevron(100, 28, 76, 30, 11), chevron(100, 56, 76, 30, 11))
    return sp.over(ch, sk, solid=sp.skull(0.62, 100, 124, solid=True))


def skulls(spots):
    """Skulls laid back to front: spots are (k, cx, cy), the last in front."""
    art = mask()
    for k, cx, cy in spots:
        art = sp.over(art, sp.skull(k, cx, cy), gap=3, solid=sp.skull(k, cx, cy, solid=True))
    return art


def two_minions():
    return skulls([(0.5, 136, 88), (0.6, 74, 118)])


def three_minions():
    return skulls([(0.46, 48, 84), (0.46, 152, 84), (0.56, 100, 124)])


def four_minions():
    return skulls([(0.4, 62, 70), (0.4, 138, 70), (0.46, 46, 130), (0.46, 154, 130)])


def heart(cx, cy, w):
    """A heart w wide, centred on (cx, cy): two round lobes and a point."""
    m = mask()
    d = ImageDraw.Draw(m)
    r = w / 4
    for lx in (cx - r, cx + r):
        d.ellipse([s(lx - r), s(cy - r * 1.3), s(lx + r), s(cy + r * 0.7)], fill=255)
    d.polygon(pts([(cx - 2 * r + 0.4, cy - r * 0.15), (cx + 2 * r - 0.4, cy - r * 0.15), (cx, cy + r * 1.9)]), fill=255)
    return m


def undying_bond():
    # Level 95 (Neal, 2026-12-31): two minions joined by a heart, for the kill that heals them all.
    art = skulls([(0.5, 56, 128), (0.5, 144, 128)])
    h = heart(100, 50, 64)
    return sp.over(art, h, gap=3, solid=h)


EMBER = "silver"     # Neal, 2026-12-21: silver, like every other icon on the page (he first tried green)

PASSIVES = {
    "SoulRecovery": soul_recovery,
    "StrongerSouls": stronger_souls,
    "SecondMinion": two_minions,
    "ThirdMinion": three_minions,
    "FourthMinion": four_minions,
    "UndyingBond": undying_bond,
}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "spells")
    os.makedirs(out, exist_ok=True)
    made = []
    for name, draw in PASSIVES.items():
        icon = base.finish(sp.render(draw()), (sp.SIZE, sp.SIZE), halo=False, pad=sp.PAD)
        if name == "SoulRecovery":
            choices = {"green": with_ember(icon), "silver": with_ember(icon, silver=True)}
            made += choices.values()             # the preview shows both, to choose from
            icon = choices[EMBER]
        else:
            made.append(icon)
        icon.save(os.path.join(out, f"T_Skill_Necromancy_{name}.png"))
    sp.preview(out, made, None)
    os.replace(os.path.join(out, "spell_preview.png"), os.path.join(out, "passive_preview.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
