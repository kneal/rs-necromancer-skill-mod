"""Draws the Necromancy skill icons in Dragonwilds' own icon style (original art, ours; SPEC section 9).

Style rules, read off the game's 16 skill icons (T_Notification_Skill_*, T_Icon_Tag_Skill_*):
  1. a flat silhouette in one colour per skill, no outline;
  2. detail is negative space (holes), not drawn lines;
  3. two tones of that colour: lighter on the left, darker on the right;
  4. a fine speckled grain;
  5. a soft drop shadow down and right (the tag icons add a dark halo);
  6. steam and sparkles are drawn in the icon's own colour.
Free colour: warm bone ivory (taken: red, yellow, blue, orange, gold, grey, silver, green, cyan,
purple, mint).

The design: a jawless skull, one upper tooth missing, a crack, smoke curling up out of the right eye.
Variant "eyes" adds Neal's mismatched glowing eyes (violet left, teal right, teal smoke).

Usage: python art/icons/necromancy_skill_icon.py [out_dir] [game_icons_dir]
Writes, for each variant: T_Skill_Necromancy[_eyes].png (176x164, the game's notification icon size)
and T_Icon_Tag_Skill_Necromancy[_eyes].png (116x116), plus preview.png beside the game's own icons
when game_icons_dir holds them as PNGs. Those are Jagex's art: compare only, never commit them.
"""
import glob
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SS = 4                      # supersampling
D = 200                     # design space is 200 x 200
W = D * SS

IVORY_LIGHT = (238, 226, 198)
IVORY_DARK = (178, 160, 128)
EYE_LEFT = (176, 100, 255)
EYE_RIGHT = (80, 236, 200)
MISSING_TOOTH = 2


def s(v):
    return int(round(v * SS))


def pts(points):
    return [(s(x), s(y)) for x, y in points]


def mask(fill=0):
    return Image.new("L", (W, W), fill)


# ---------------------------------------------------------------- shapes (design units)
def skull():
    m = mask()
    d = ImageDraw.Draw(m)
    d.ellipse([s(40), s(22), s(160), s(130)], fill=255)
    d.polygon(pts([(44, 90), (156, 90), (159, 107), (151, 122), (139, 131), (135, 148),
                   (65, 148), (61, 131), (49, 122), (41, 107)]), fill=255)
    widths = [10, 11, 12, 12, 11, 10]
    x = 100 - (sum(widths) + 2 * (len(widths) - 1)) / 2
    for i, w in enumerate(widths):
        drop = 19 if i in (2, 3) else 16 if i in (1, 4) else 13
        if i != MISSING_TOOTH:
            d.rounded_rectangle([s(x), s(146), s(x + w), s(150 + drop)], radius=s(3), fill=255)
        x += w + 2
    return m


def holes():
    m = mask()
    d = ImageDraw.Draw(m)
    # sockets, inner corners low so the brow frowns
    d.polygon(pts([(56, 92), (66, 84), (86, 84), (98, 96), (97, 113), (84, 123), (67, 121), (58, 110)]), fill=255)
    d.polygon(pts([(144, 92), (134, 84), (114, 84), (102, 96), (103, 113), (116, 123), (133, 121), (142, 110)]),
              fill=255)
    # nose: inverted heart
    d.polygon(pts([(100, 125), (91, 141), (96, 147), (100, 143), (104, 147), (109, 141)]), fill=255)
    # seam between the upper jaw and the teeth
    d.line(pts([(66, 148), (134, 148)]), fill=255, width=s(3))
    # crack from the crown
    d.line(pts([(116, 26), (112, 38), (118, 47), (113, 58), (117, 66)]), fill=255, width=s(3.2), joint="curve")
    d.line(pts([(118, 47), (127, 53)]), fill=255, width=s(2.4))
    return m


def smoke():
    """Tapered solid strands leaving the right socket sideways and curling up beside the skull,
    like the cauldron's steam rising beside the pot."""
    m = mask()
    d = ImageDraw.Draw(m)
    strands = [  # x0, y0, reach right, rise, sway, phase, r0, r1
        (134, 100, 46, 84, 7, 0.6, 6.5, 2.0),
        (138, 110, 34, 50, 5, 2.4, 4.6, 1.6),
    ]
    for x0, y0, dx, dy, sway, ph, r0, r1 in strands:
        n = 160
        for i in range(n):
            u = i / (n - 1)
            x = x0 + dx * u ** 0.55 + sway * math.sin(u * 8 + ph) * u - 10 * u ** 5
            y = y0 - dy * u ** 1.15
            r = r0 + (r1 - r0) * u
            d.ellipse([s(x - r), s(y - r), s(x + r), s(y + r)], fill=255)
    return m


def eye_glows():
    """Round glowing pupils inside each socket, for the 'eyes' variant."""
    out = []
    for cx, cy in ((79, 104), (121, 104)):
        m = mask()
        ImageDraw.Draw(m).ellipse([s(cx - 8), s(cy - 7), s(cx + 8), s(cy + 7)], fill=255)
        out.append(m)
    return out


# ---------------------------------------------------------------- rendering
def two_tone(shape, light, dark):
    """Lighter left of a slightly slanted centre line, darker right (rule 3)."""
    split = mask()
    ImageDraw.Draw(split).polygon(pts([(0, 0), (104, 0), (96, 200), (0, 200)]), fill=255)
    img = Image.new("RGBA", (W, W), dark + (255,))
    img.paste(Image.new("RGBA", (W, W), light + (255,)), (0, 0), split)
    img.putalpha(shape)
    return img


def grain(img, seed=3, strength=0.11):
    """Fine speckle (rule 4): random per-pixel darkening, slightly clumped."""
    rnd = random.Random(seed)
    n = Image.frombytes("L", (W // 2, W // 2), bytes(rnd.randrange(256) for _ in range((W // 2) ** 2)))
    n = n.resize((W, W), Image.NEAREST).filter(ImageFilter.GaussianBlur(1.2))
    dark = n.point(lambda v: 255 - int(max(0, v - 128) * 2 * strength))
    r, g, b, a = img.split()
    return Image.merge("RGBA", (ImageChops.multiply(r, dark), ImageChops.multiply(g, dark),
                                ImageChops.multiply(b, dark), a))


def build(variant):
    sm = smoke()
    gap = sm.filter(ImageFilter.MaxFilter(s(2.5) * 2 + 1))       # a thin cut around the smoke so it reads over bone
    shape = ImageChops.lighter(ImageChops.subtract(ImageChops.subtract(skull(), holes()), gap), sm)
    art = grain(two_tone(shape, IVORY_LIGHT, IVORY_DARK))
    if variant == "eyes":
        sockets = ImageChops.subtract(holes(), gap)
        for glow, colour in zip(eye_glows(), (EYE_LEFT, EYE_RIGHT), strict=True):   # one glow per eye
            g = ImageChops.multiply(glow, sockets)
            art = Image.alpha_composite(art, grain(two_tone(g, colour, tuple(int(c * 0.8) for c in colour)), seed=5))
        # the smoke takes the right eye's colour
        art = Image.alpha_composite(art, grain(two_tone(sm, EYE_RIGHT, tuple(int(c * 0.8) for c in EYE_RIGHT)), seed=7))
    return art


TAG_PAD = 0.15


def finish(art, size, halo, pad=0.06):
    """Scale into the target canvas, then add the drop shadow (rule 5) and, for tags, a dark halo."""
    w, h = size
    art = art.crop(art.getchannel("A").getbbox())       # fit the drawing itself, not the design square
    k = min((w * (1 - 2 * pad)) / art.width, (h * (1 - 2 * pad)) / art.height)
    small = art.resize((max(1, int(art.width * k)), max(1, int(art.height * k))), Image.LANCZOS)
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ox, oy = (w - small.width) // 2, (h - small.height) // 2
    alpha = small.getchannel("A")
    if halo:
        glow = Image.new("L", (w, h), 0)
        glow.paste(alpha, (ox, oy))
        glow = glow.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(6)).point(lambda v: int(v * 0.75))
        layer = Image.new("RGBA", (w, h), (8, 6, 6, 0))
        layer.putalpha(glow)
        canvas = Image.alpha_composite(canvas, layer)
    shadow = Image.new("L", (w, h), 0)
    shadow.paste(alpha, (ox + max(2, w // 60), oy + max(3, h // 45)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(2)).point(lambda v: int(v * 0.6))
    layer = Image.new("RGBA", (w, h), (10, 8, 8, 0))
    layer.putalpha(shadow)
    canvas = Image.alpha_composite(canvas, layer)
    canvas.alpha_composite(small, (ox, oy))
    return canvas


def preview(out, made, ref_dir):
    """Our icons in a row with the game's own, on the panel's dark brown."""
    ref = sorted(glob.glob(os.path.join(ref_dir, "T_Notification_Skill_*.png"))) if ref_dir else []
    tiles = [Image.open(f).convert("RGBA") for f in ref[:6]] + made
    cell = 132
    sheet = Image.new("RGBA", (cell * len(tiles) + 8, cell + 8), (58, 54, 50, 255))
    for i, t in enumerate(tiles):
        t = t.copy()
        t.thumbnail((cell - 12, cell - 12), Image.LANCZOS)
        sheet.alpha_composite(t, (8 + i * cell + (cell - 12 - t.width) // 2, 8 + (cell - 12 - t.height) // 2))
    sheet.save(os.path.join(out, "preview.png"))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    made = []
    for variant, suffix in (("plain", ""), ("eyes", "_eyes")):
        art = build(variant)
        icon = finish(art, (176, 164), halo=False)
        # The game's tags fill ~72% x 76% of 116x116 (measured 2026-12-17); at pad 0.06 ours filled
        # 91% x 97% and looked too big in the Spellbook (Neal).
        tag = finish(art, (116, 116), halo=True, pad=TAG_PAD)
        icon.save(os.path.join(out, f"T_Skill_Necromancy{suffix}.png"))
        tag.save(os.path.join(out, f"T_Icon_Tag_Skill_Necromancy{suffix}.png"))
        made.append(icon)
    preview(out, made, sys.argv[2] if len(sys.argv) > 2 else None)
    print("wrote", out)


if __name__ == "__main__":
    main()
