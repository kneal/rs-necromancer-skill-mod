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
# Darker steel for the grimmer spells (Neal, 2026-12-21: Second Chance, Clockwork Triplicate and Night of the
# Living Dead "darker toned"); still light enough to read on the spellbook's dark panel.
STEEL_LIGHT = (156, 152, 158)
STEEL_DARK = (98, 94, 102)
SIZE = 292
# The game's spell icons' longest side fills ~72% of the 292 square, centred (12 measured 2026-12-21); ours filled 86%
# and looked oversized in the spellbook (Neal).
PAD = 0.14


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
    ImageDraw.Draw(m).polygon(pts([
        (cx - ux * length * 0.15 + px * width / 2, cy - uy * length * 0.15 + py * width / 2),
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
    d.polygon(pts([at(-9, 14), at(-15, -14), at(-9, -24), at(9, -24), at(15, -14), at(9, 14)]),
              fill=255)                                                                         # palm + wrist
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
            d.line(pts([at(jx - nx / n * 5, jy - ny / n * 5), at(jx + nx / n * 5, jy + ny / n * 5)]),
                   fill=0, width=s(1.8 * k))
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


def zombie_hand(cx, base_y, k=1.0, tilt=0.0, mirror=False):
    """A rotting hand and forearm bursting up, fingers clawed; tears in the flesh cut out."""
    m = mask()
    d = ImageDraw.Draw(m)
    f = -1 if mirror else 1
    def at(x, y):
        x *= f
        a = math.radians(tilt)
        return (cx + (x * math.cos(a) - y * math.sin(a)) * k, base_y + (x * math.sin(a) + y * math.cos(a)) * k)
    d.polygon(pts([at(-12, 24), at(-11, -24), at(-15, -34), at(-15, -50), at(14, -52), at(16, -36),
                   at(11, -24), at(13, 24)]), fill=255)                              # forearm, wrist and palm
    def claw(x, y, angle, lengths, widths, bend):
        a = math.radians(angle)
        px, py = x, y
        for ln, w in zip(lengths, widths, strict=True):            # a width for every bone
            nx, ny = px + math.sin(a) * ln, py - math.cos(a) * ln
            d.line(pts([at(px, py), at(nx, ny)]), fill=255, width=s(w * k))
            ex, ey = at(nx, ny)
            d.ellipse([s(ex - w * k / 2), s(ey - w * k / 2), s(ex + w * k / 2), s(ey + w * k / 2)], fill=255)
            px, py, a = nx, ny, a + math.radians(bend)
        tip = (px + math.sin(a) * 5, py - math.cos(a) * 5)                            # the nail
        d.polygon(pts([at(px - 2, py), at(*tip), at(px + 2, py)]), fill=255)
    claw(-11, -50, -22, (14, 11, 8), (6.5, 5.5, 4.5), 28)
    claw(-4, -52, -6, (17, 12, 9), (6.5, 5.5, 4.5), 30)
    claw(4, -52, 8, (16, 12, 9), (6.5, 5.5, 4.5), 30)
    claw(11, -50, 26, (12, 10, 7), (6, 5, 4), 30)
    claw(-14, -38, -70, (12, 10), (6.5, 5.5), 40)                                     # thumb
    for (x0, y0), (x1, y1) in (((-11, -6), (-2, 2)), ((4, 10), (12, 4)), ((-6, -18), (2, -14))):
        d.line(pts([at(x0, y0), at(x1, y1)]), fill=0, width=s(2.2 * k))             # tears in the flesh
    d.polygon(pts([at(-12, 2), at(-7, 8), at(-12, 12)]), fill=0)                       # a bite out of the edge
    return m


def burst_earth(cx, top, w, h, seed=1, cracks=True):
    """Ground breaking open: a jagged-rimmed heap with cracks cut in it."""
    rnd = __import__("random").Random(seed)
    m = mask()
    d = ImageDraw.Draw(m)
    rim = [(cx - w / 2, top + h)]
    n = 14
    for i in range(1, n):
        x = cx - w / 2 + w * i / n
        bump = math.sin(math.pi * i / n) * h
        rim.append((x, top + h - bump - (rnd.uniform(0, 5) if i % 2 else -rnd.uniform(0, 3))))
    rim += [(cx + w / 2, top + h), (cx + w / 2, 200), (cx - w / 2, 200)]
    d.polygon(pts(rim), fill=255)
    d.rectangle([0, s(top + h + 6), W, W], fill=0)
    if cracks:
        for x0 in (-0.32, -0.1, 0.16, 0.34):
            x = cx + w * x0
            d.line(pts([(x, top + h + 6), (x + rnd.uniform(-5, 5), top + h - 2),
                        (x + rnd.uniform(-6, 6), top + h * 0.35)]),
                   fill=0, width=s(2), joint="curve")
    return m


def rock(cx, cy, r, seed):
    rnd = __import__("random").Random(seed)
    m = mask()
    poly = [(cx + math.cos(a) * r * rnd.uniform(0.7, 1.1), cy + math.sin(a) * r * rnd.uniform(0.7, 1.1))
            for a in [i * math.pi * 2 / 6 + rnd.uniform(-0.3, 0.3) for i in range(6)]]
    ImageDraw.Draw(m).polygon(pts(poly), fill=255)
    return m


def debris(spots, seed=0):
    """Clods thrown up by something bursting out, with a short streak under each."""
    out = mask()
    for i, (cx, cy, r, ang) in enumerate(spots):
        out = ImageChops.lighter(out, rock(cx, cy, r, seed + i))
        a = math.radians(ang)
        out = ImageChops.lighter(out, shard(cx - math.cos(a) * (r + 9), cy - math.sin(a) * (r + 9), ang + 180,
                                            r + 6, r * 0.7))
    return out


def gravestone(x0, y0, x1, y1, text="RIP"):
    """A round-topped headstone, lettering and a crack cut in."""
    from PIL import ImageFont
    m = mask()
    d = ImageDraw.Draw(m)
    r = (x1 - x0) / 2
    d.ellipse([s(x0), s(y0), s(x1), s(y0 + 2 * r)], fill=255)
    d.rectangle([s(x0), s(y0 + r), s(x1), s(y1)], fill=255)
    try:
        font = ImageFont.truetype("arialbd.ttf", s(r * 0.62))
    except OSError:
        font = ImageFont.load_default()
    d.text((s((x0 + x1) / 2), s(y0 + r * 1.05)), text, fill=0, font=font, anchor="mm")
    d.line(pts([(x1 - r * 0.4, y0 + r * 0.25), (x1 - r * 0.6, y0 + r * 0.6), (x1 - r * 0.35, y0 + r * 0.85)]),
           fill=0, width=s(2))
    return m


def angry_skull(k, cx, cy, horns=False, solid=False):
    """The skull screaming: a dropped jaw below a dark gap, slanted brow cuts, optional horns."""
    def tf(x, y):
        return (cx + (x - 100) * k, cy + (y - 85) * k)
    m = mask()
    d = ImageDraw.Draw(m)
    d.polygon(pts([tf(62, 152), tf(138, 152), tf(132, 178), tf(112, 186), tf(88, 186), tf(68, 178)]), fill=255)   # jaw
    if not solid:
        for x in range(76, 125, 12):                                                   # lower teeth
            d.rectangle(pts([tf(x, 150), tf(x + 9, 162)]), fill=255)
        d.rectangle(pts([tf(70, 162), tf(130, 165)]), fill=0)
    if horns:
        for sx in (1, -1):                                                       # curved horns, sweeping out and up
            h = [(62, 44), (44, 34), (30, 18), (22, -4), (24, -28), (32, -8), (42, 12), (56, 24), (70, 32)]
            d.polygon(pts([tf(100 + (x - 100) * sx, y) for x, y in h]), fill=255)
    head = skull(k, cx, cy, solid=solid)
    if not solid:
        dh = ImageDraw.Draw(head)
        dh.line(pts([tf(52, 66), tf(92, 82)]), fill=0, width=s(5 * k))                # angry brows
        dh.line(pts([tf(148, 66), tf(108, 82)]), fill=0, width=s(5 * k))
    return union(m, head)


def grave_patch(cx, cy, w, h, hole_x):
    """A flat oval of grave dirt seen from the front, cracks running out from where something breaks through."""
    m = mask()
    d = ImageDraw.Draw(m)
    d.ellipse([s(cx - w / 2), s(cy - h / 2), s(cx + w / 2), s(cy + h / 2)], fill=255)
    for ang, ln in ((180, 0.42), (200, 0.3), (160, 0.34), (0, 0.4), (20, 0.26), (-20, 0.3)):
        a = math.radians(ang)
        x1, y1 = hole_x + math.cos(a) * w * ln, cy + math.sin(a) * h * ln * 2.2
        mx, my = (hole_x + x1) / 2 + 3, (cy + y1) / 2 - 2
        d.line(pts([(hole_x, cy), (mx, my), (x1, y1)]), fill=0, width=s(2.4), joint="curve")
    return m


def lip(cx, cy, w, h):
    """The front rim of earth heaped where an arm breaks through, drawn over the arm's base."""
    m = mask()
    d = ImageDraw.Draw(m)
    d.ellipse([s(cx - w / 2), s(cy - h / 2), s(cx + w / 2), s(cy + h / 2)], fill=255)
    d.rectangle([0, 0, W, s(cy - h * 0.1)], fill=0)
    for dx in (-w * 0.42, w * 0.38):
        d.ellipse([s(cx + dx - 5), s(cy - h * 0.25), s(cx + dx + 5), s(cy + h * 0.25)], fill=255)
    return m


def bat_wing(root_x, root_y, span, rise, mirror=False):
    """A bat's wing spreading from the shoulder: a long leading edge, a scalloped trailing edge, bones cut in."""
    f = -1 if mirror else 1
    def at(x, y):
        return (root_x + x * f, root_y + y)
    tip = (span, -rise)
    fingers = [(span * 0.95, -rise * 0.15), (span * 0.72, rise * 0.35), (span * 0.42, rise * 0.55)]
    poly = [at(0, -8), at(span * 0.45, -rise * 0.95), at(*tip)]
    prev = tip
    for fx, fy in fingers:                       # each scallop bows up between two finger tips
        mx, my = (prev[0] + fx) / 2, (prev[1] + fy) / 2 - rise * 0.18
        poly += [at(mx, my), at(fx, fy)]
        prev = (fx, fy)
    poly += [at(span * 0.18, rise * 0.2), at(0, 10)]
    m = mask()
    d = ImageDraw.Draw(m)
    d.polygon(pts(poly), fill=255)
    for fx, fy in fingers:
        d.line(pts([at(span * 0.45, -rise * 0.8), at(fx * 0.9 + span * 0.045, fy * 0.9 - rise * 0.08)]),
               fill=0, width=s(2.2))
    return m


def bone(p0, p1, w, knob=1.4, knob1=None):
    """One long bone from p0 to p1, w wide, with a knuckle at each end."""
    m = mask()
    d = ImageDraw.Draw(m)
    d.line(pts([p0, p1]), fill=255, width=s(w))
    for (x, y), kn in ((p0, knob), (p1, knob if knob1 is None else knob1)):
        r = w * kn / 2
        d.ellipse([s(x - r), s(y - r), s(x + r), s(y + r)], fill=255)
    return m


def blob(points):
    m = mask()
    ImageDraw.Draw(m).polygon(pts(points), fill=255)
    return m


def skeleton_foot():
    """The trailing leg of a running skeleton, pushing off (after Neal's reference photo, 2026-12-21): the shin
    slanting down and back from the knee, the heel lifted, the foot pointing nearly straight down onto bent toes.
    Every bone is its own shape, laid back to front with a thin gap so they read apart."""
    parts = [
        bone((140, 14), (96, 92), 16, knob=1.45),             # shin (tibia), cut short
        bone((154, 22), (110, 98), 7, knob=1.6),              # the thin second shin bone (fibula), behind
        blob([(80, 92), (108, 88), (118, 106), (108, 124), (84, 122)]),        # ankle
        blob([(84, 96), (62, 80), (44, 84), (40, 102), (58, 118), (84, 120)]),  # heel, lifted behind
        blob([(86, 126), (114, 124), (118, 140), (88, 144)]),                  # mid-foot
        bone((90, 148), (94, 170), 9), bone((102, 147), (108, 168), 8.5), bone((113, 145), (122, 163), 8),  # foot bones
        bone((96, 179), (112, 190), 9, knob1=1.15), bone((110, 176), (126, 184), 8, knob1=1.15),
        bone((124, 171), (138, 176), 7, knob1=1.15),                           # toes, short and thick, on the ground
    ]
    order = [1, 0, 3, 2, 4, 5, 6, 7, 8, 9, 10]
    art = mask()
    for n in order:
        art = over(art, parts[n], gap=1.8)
    return art


def union(*ms):
    out = mask()
    for m in ms:
        out = ImageChops.lighter(out, m)
    return out


# ---------------------------------------------------------------- the six spells
def second_chance():
    # A rotting hand bursting out of a fresh grave beside its headstone: try to raise a fresh corpse.
    stone = gravestone(18, 40, 96, 166)
    patch = grave_patch(104, 170, 188, 30, hole_x=136)
    h = zombie_hand(136, 150, k=1.25, tilt=6)
    h = ImageChops.subtract(h, Image.new("L", (W, W), 0).point(lambda v: 0))      # (keeps h a fresh copy)
    ImageDraw.Draw(h).rectangle([0, s(172), W, W], fill=0)                        # the arm ends in the hole
    art = over(over(over(patch, stone), h), lip(136, 172, 46, 16))
    art = ImageChops.lighter(art, debris([(108, 128, 4.5, -120), (170, 120, 5, -60), (160, 98, 3.5, -75)], seed=4))
    return art


def scout():
    # A running skeleton foot with speed streaks: send every minion where you aim.
    # (Neal, 2026-12-21: "just a skeleton foot looking like it's running ... with streaks coming off it".)
    foot = skeleton_foot()
    lines = union(streak(6, 66, 62, 9), streak(0, 52, 90, 11), streak(8, 34, 118, 8), streak(14, 54, 160, 7))
    return over(lines, foot)


def last_rites():
    # A blessing cross with a round medal at its heart (after a St Benedict crucifix): bless your newest minion.
    m = mask()
    d = ImageDraw.Draw(m)
    d.rectangle([s(89), s(10), s(111), s(190)], fill=255)                         # upright
    d.rectangle([s(40), s(58), s(160), s(80)], fill=255)                          # arms
    for x, y in ((100, 10), (40, 69), (160, 69), (100, 190)):                     # ornate ends
        d.ellipse([s(x - 13), s(y - 13), s(x + 13), s(y + 13)], fill=255)
    for x, y in ((100, 10), (40, 69), (160, 69), (100, 190)):
        d.ellipse([s(x - 5), s(y - 5), s(x + 5), s(y + 5)], fill=0)
    d.ellipse([s(68), s(37), s(132), s(101)], fill=255)                           # the medal
    d.ellipse([s(74), s(43), s(126), s(95)], fill=0)
    d.ellipse([s(78), s(47), s(122), s(91)], fill=255)
    d.rectangle([s(97), s(52), s(103), s(86)], fill=0)                            # the small cross on it
    d.rectangle([s(85), s(63), s(115), s(69)], fill=0)
    for i in range(16):                                                           # the medal's beaded ring
        a = 2 * math.pi * i / 16
        x, y = 100 + math.cos(a) * 29, 69 + math.sin(a) * 29
        d.ellipse([s(x - 1.6), s(y - 1.6), s(x + 1.6), s(y + 1.6)], fill=0)
    d.line(pts([(100, 104), (100, 176)]), fill=0, width=s(3))                     # a groove down the upright
    art = m
    for a in (-150, -115, -65, -30, 30, 150):
        art = ImageChops.lighter(art, shard(100 + math.cos(math.radians(a)) * 58, 69 + math.sin(math.radians(a)) * 58,
                                            a, 14, 5))
    for cx, cy, r in ((28, 130, 8), (172, 136, 9), (160, 168, 5)):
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
    # Three screaming skulls, the horned one in front: two copies of your newest minion (Neal dropped the cog).
    left, right = angry_skull(0.46, 48, 122), angry_skull(0.46, 152, 122)
    art = over(union(left, right), angry_skull(0.6, 100, 108, horns=True),
               solid=angry_skull(0.6, 100, 108, horns=True, solid=True))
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
    d.ellipse([s(122), s(4), s(186), s(68)], fill=255)
    d.ellipse([s(108), s(-4), s(166), s(54)], fill=0)
    earth = burst_earth(100, 150, 200, 24, seed=7)
    back = union(zombie_hand(42, 158, k=0.8, tilt=-18, mirror=True), zombie_hand(160, 160, k=0.76, tilt=16))
    front = zombie_hand(100, 152, k=1.04, tilt=-2)
    art = over(over(over(back, front), earth), mask())
    art = ImageChops.lighter(art, debris([(16, 118, 5, -110), (70, 104, 6, -100), (132, 100, 5, -80),
                                          (186, 122, 5, -70), (100, 80, 3.5, -90)], seed=9))
    art = ImageChops.lighter(art, moon)
    return art


SPELLS = {
    "SecondChance": second_chance,
    # Scout is modelled in 3D by scout_foot.py (Neal chose it, silver, 2026-12-21).
    "LastRites": last_rites,
    "ClockworkTriplicate": clockwork_triplicate,
    "SoulRupture": soul_rupture,
    "NightOfTheLivingDead": night_of_the_living_dead,
}


DARKER = {"SecondChance", "Scout", "ClockworkTriplicate", "NightOfTheLivingDead"}


def render(shape, dark=False):
    light, shade = (STEEL_LIGHT, STEEL_DARK) if dark else (SILVER_LIGHT, SILVER_DARK)
    return base.grain(base.two_tone(shape, light, shade))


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
            sheet.alpha_composite(t, (10 + i * cell + (cell - 14 - t.width) // 2,
                                      10 + r * cell + (cell - 14 - t.height) // 2))
    sheet.save(os.path.join(out, "spell_preview.png"))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    made = []
    for name, draw in SPELLS.items():
        icon = base.finish(render(draw(), dark=name in DARKER), (SIZE, SIZE), halo=False, pad=PAD)
        icon.save(os.path.join(out, f"T_Skill_Necromancy_{name}.png"))
        made.append(icon)
    preview(out, made, sys.argv[2] if len(sys.argv) > 2 else None)
    print("wrote", out)


if __name__ == "__main__":
    main()
