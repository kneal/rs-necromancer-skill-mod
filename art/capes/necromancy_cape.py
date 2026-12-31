"""Paints the Necromancy Skillcape's textures (original art, ours; SPEC M5, Neal 2026-12-31).

Neal: a black cape with our symbol, white and green trim. The plain cape has a bone-white border with a thin green
line; the trimmed one a green border braided in bone white. The symbol is our own skill icon (necromancy_skill_icon.py,
the "eyes" variant), drawn large with a soft green glow.

The layout fits the game's shared cape model (SK_*_MED_CAPE_CapeOfAccomplishment_01), measured on its UVs from the
Runecrafting cape's colour map, positions only (probes/08-recipe-unlocks.md): the left half is the outside, the right
half the inside; the outside has a border band down both sides and along the bottom, a collar band at the top, and the
symbol centred near (490, 880) of 2048. No game texture is read here or ends up in the output.

Writes, per cape (Skillcape, Skillcape_Trim): T_Necromancy_<cape>_D.png (2048, colour), _N.png (1024, normal map
from our own height map: cloth weave, border and symbol raised) and _ORM.png (2048: occlusion, roughness, metal).
Usage: python art/capes/necromancy_cape.py [out_dir]
"""
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "icons"))
import necromancy_skill_icon as icon  # noqa: E402

S = 2048
CLOTH = (20, 21, 23)            # near-black
INSIDE = (14, 18, 16)           # the lining, black with a hint of green
BONE = (226, 216, 190)          # our skill icon's ivory, a touch duller on cloth
GREEN = (70, 214, 120)          # the altar's soul green
GREEN_DARK = (24, 92, 52)

# measured boxes (pixels of 2048): x0, y0, x1, y1
SIDE_L = (40, 0, 130, 2048)
SIDE_R = (870, 0, 940, 2048)
BOTTOM = (40, 1950, 940, 2048)
COLLAR = (40, 70, 940, 180)
PANEL = (130, 180, 870, 1950)
SYMBOL_CENTRE, SYMBOL_SIZE = (500, 880), 560
LINE = 7                        # the thin line inside the border


def weave(seed, strength):
    """Fine cloth grain: a grey noise layer, 128 = neutral."""
    rnd = random.Random(seed)
    small = Image.new("L", (S // 4, S // 4))
    small.putdata([128 + int(rnd.gauss(0, 40 * strength)) for _ in range(small.width * small.height)])
    g = small.resize((S, S), Image.BICUBIC)
    lines = Image.new("L", (S, S), 128)
    d = ImageDraw.Draw(lines)
    for y in range(0, S, 6):
        d.line((0, y, S, y), fill=128 + int(18 * strength))
    return ImageChops.add(ImageChops.subtract(g, Image.new("L", (S, S), 128)), lines)


def shade(img, grain):
    """Darken each pixel by up to about 12% where the grain is dark (128 = a little darker, 255 = unchanged)."""
    f = grain.point(lambda v: max(0, min(255, 225 + (v - 128) // 3)))
    return ImageChops.multiply(img, Image.merge("RGB", (f, f, f)))


def braid(img, box, horizontal):
    """The trimmed cape's border: bone-white chevrons on green, our own pattern, kept inside its box."""
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    band = Image.new("RGB", (w, h), GREEN_DARK)
    d = ImageDraw.Draw(band)
    step = h if horizontal else w
    for k in range(-1, (w if horizontal else h) // step + 2):
        o = k * step
        if horizontal:
            d.polygon([(o, h - 6), (o + step // 2, 6), (o + step, h - 6), (o + step - 14, h - 6),
                       (o + step // 2, 26), (o + 14, h - 6)], fill=BONE)
        else:
            d.polygon([(6, o), (w - 6, o + step // 2), (6, o + step), (6, o + step - 14),
                       (w - 26, o + step // 2), (6, o + 14)], fill=BONE)
    d.rectangle((0, 0, w - 1, h - 1), outline=GREEN, width=5)
    img.paste(band, (x0, y0))


def symbol():
    """Our skill icon, large, with a soft green glow behind it. Returns (RGBA, alpha) at SYMBOL_SIZE."""
    art = icon.build("eyes").resize((SYMBOL_SIZE, SYMBOL_SIZE), Image.LANCZOS)
    a = art.getchannel("A")
    glow = Image.new("RGBA", art.size, GREEN + (0,))
    glow.putalpha(a.filter(ImageFilter.GaussianBlur(28)).point(lambda v: int(v * 0.55)))
    out = Image.new("RGBA", art.size, (0, 0, 0, 0))
    out.alpha_composite(glow)
    out.alpha_composite(art)
    return out, a


def paint(trimmed):
    col = Image.new("RGB", (S, S), CLOTH)
    height = Image.new("L", (S, S), 100)
    d, hd = ImageDraw.Draw(col), ImageDraw.Draw(height)
    col.paste(INSIDE, (1024, 0, S, S))
    # border bands, raised a little
    bands = [(SIDE_L, False), (SIDE_R, False), (BOTTOM, True), (COLLAR, True)]
    for box, horizontal in bands:
        if trimmed:
            braid(col, box, horizontal)
        else:
            d.rectangle(box, fill=BONE)
        hd.rectangle(box, fill=150)
    # the thin green line just inside the border
    x0, y0, x1, y1 = PANEL
    d.rectangle((x0 + 4, y0, x1 - 4, y1 - 4), outline=GREEN, width=LINE)
    # the symbol, raised
    sym, a = symbol()
    cx, cy = SYMBOL_CENTRE
    at = (cx - SYMBOL_SIZE // 2, cy - SYMBOL_SIZE // 2)
    rgba = col.convert("RGBA")
    rgba.alpha_composite(sym, at)
    col = rgba.convert("RGB")
    height.paste(Image.new("L", a.size, 170), at, a)
    grain = weave(7 if trimmed else 3, 1.0)
    col = shade(col, grain)
    height = ImageChops.add(height, grain.point(lambda v: 128 + (v - 128) // 3), offset=-128)
    return col, height.filter(ImageFilter.GaussianBlur(1.5))


def normal_map(height, size=1024, strength=3.0):
    h = height.resize((size, size), Image.LANCZOS)
    px = h.load()
    out = Image.new("RGB", (size, size))
    o = out.load()
    for y in range(size):
        for x in range(size):
            dx = (px[min(x + 1, size - 1), y] - px[max(x - 1, 0), y]) / 255.0 * strength
            dy = (px[x, min(y + 1, size - 1)] - px[x, max(y - 1, 0)]) / 255.0 * strength
            n = math.sqrt(dx * dx + dy * dy + 1.0)
            o[x, y] = (int((-dx / n * 0.5 + 0.5) * 255), int((-dy / n * 0.5 + 0.5) * 255),
                       int((1.0 / n * 0.5 + 0.5) * 255))
    return out


def orm(height):
    ao = height.point(lambda v: 200 + min(55, v // 4))
    rough = Image.new("L", (S, S), 215)            # matte cloth
    metal = Image.new("L", (S, S), 0)
    return Image.merge("RGB", (ao, rough, metal))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else HERE
    os.makedirs(out, exist_ok=True)
    for name, trimmed in (("Skillcape", False), ("Skillcape_Trim", True)):
        col, height = paint(trimmed)
        col.save(os.path.join(out, f"T_Necromancy_{name}_D.png"))
        normal_map(height).save(os.path.join(out, f"T_Necromancy_{name}_N.png"))
        orm(height).save(os.path.join(out, f"T_Necromancy_{name}_ORM.png"))
        print("wrote", name)


if __name__ == "__main__":
    main()
