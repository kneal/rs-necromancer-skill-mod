"""Skull item icons, drawn in code (original art; Neal 2026-12-17).

A cracked skull over crossbones, old and broken (Neal: "like pirates use, but much creepier and
broken looking"). One generic skull serves every monster: the item's name says which ("Goblin skull", "Rat skull"), so a
new monster needs no new art. The soul-bound skull is the same skull lit by a Wraith Ember: red glowing
sockets, ember light through its cracks and the ember's golden halo: the ember gives it life.

Painted item style, 256x256, like the game's resource icons (soft shading, dark outline, warm light from
the top left).

Usage: python art/items/skull_icons.py [out_dir]
Writes T_Icon_Skull.png, T_Icon_Soulbound_Skull.png and skull_preview.png.
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 4
W = 256 * S
C = W // 2


FIT, OFF = 0.80, 20     # the design grid is 0..256; shrink it so bones and glow stay inside the icon


def P(x, y):
    """Design coordinates (256 grid) to the 4x canvas."""
    return ((x * FIT + OFF) * S, (y * FIT + OFF) * S)


def poly(d, pts, fill):
    d.polygon([P(x, y) for x, y in pts], fill=fill)


def ell(d, box, fill):
    x0, y0, x1, y1 = box
    d.ellipse([*P(x0, y0), *P(x1, y1)], fill=fill)


def silhouette():
    """The skull's outline: cranium, cheekbones, maxilla and the upper teeth. No lower jaw."""
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    ell(d, (58, 34, 198, 168), 255)                                   # cranium
    poly(d, [(66, 120), (190, 120), (184, 160), (170, 178), (86, 178), (72, 160)], 255)   # cheeks
    poly(d, [(92, 170), (164, 170), (162, 202), (94, 202)], 255)      # maxilla and teeth
    poly(d, [(140, 28), (206, 28), (206, 104), (194, 96), (190, 80), (178, 74), (174, 60), (160, 56), (152, 42)], 0)  # broken-off chunk
    poly(d, [(56, 150), (66, 146), (70, 160), (62, 170), (52, 170)], 0)                                   # chipped cheek
    m = m.filter(ImageFilter.GaussianBlur(1.2 * S)).point(lambda v: 255 if v > 128 else 0)
    return erode(m, seed=8)


def holes():
    """Eye sockets, nose and the gaps between teeth."""
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    d.chord([*P(78, 94), *P(124, 142)], 200, 520, fill=255)            # sockets: round with a heavy brow
    d.chord([*P(132, 94), *P(178, 142)], 20, 340, fill=255)
    poly(d, [(84, 58), (98, 52), (106, 62), (100, 74), (88, 72)], 255)     # a hole punched through the cranium
    poly(d, [(128, 142), (139, 162), (132, 168), (128, 164), (124, 168), (117, 162)], 255)   # nose
    # the band below the cheeks, cut away between the teeth
    d.rectangle([*P(96, 182), *P(160, 202)], fill=255)
    for i, x in enumerate((98, 111, 124, 137, 148)):
        if i in (1, 3):  # missing teeth
            continue
        bottom = 192 if i == 4 else 200      # one snapped short
        d.rounded_rectangle([*P(x + 1, 180), *P(x + 11, bottom)], radius=4 * S, fill=0)
    return m.filter(ImageFilter.GaussianBlur(0.8 * S))


def shade(mask):
    """Bone colour with light from the top left."""
    small = 128
    g = Image.new("RGB", (small, small))
    px = g.load()
    lx, ly = 0.38, 0.30
    for y in range(small):
        for x in range(small):
            t = min(1.0, math.hypot(x / small - lx, y / small - ly) / 0.75)
            a = (196, 178, 140)
            b = (58, 42, 28)
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t ** 1.25) for i in range(3))
    g = g.resize((W, W), Image.BICUBIC).convert("RGBA")
    g.putalpha(mask)
    return g


CRACKS = [
    [(164, 50), (158, 62), (160, 74), (152, 86), (150, 98)],           # from the broken chunk to the socket
    [(158, 62), (146, 66), (138, 62)],                                  # a branch
    [(92, 44), (98, 58), (94, 70), (100, 84)],                          # down the left of the brow
    [(62, 128), (68, 140), (64, 152)],                                  # by the chipped cheek
    [(106, 64), (116, 70), (114, 82), (122, 90)],                      # from the hole
    [(86, 74), (78, 88), (80, 100)],
    [(98, 52), (104, 40)],
]


def erode(mask, seed, threshold=150):
    """Eat into a mask's edge with coarse noise, so the bone looks worn and pitted."""
    import random
    rng = random.Random(seed)
    n = Image.new("L", (64, 64))
    n.putdata([rng.randint(0, 255) for _ in range(64 * 64)])
    n = n.resize((W, W), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3 * S))
    soft = mask.filter(ImageFilter.GaussianBlur(3 * S))
    # near the edge the soft coverage is low, so noise bites in there; the middle stays whole
    keep = ImageChops.subtract(soft, ImageChops.invert(n).point(lambda v: v // 3)).point(lambda v: 255 if v > threshold else 0)
    return Image.composite(mask, Image.new("L", (W, W), 0), keep)


def crossbones():
    """Two crossed bones behind the skull; the right-hand one is snapped off at its top end."""
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    for (x0, y0, x1, y1, broken) in ((52, 118, 204, 222, False), (204, 118, 52, 222, True)):
        if broken:      # stop short and end in splinters
            bx, by = x0 + (x1 - x0) * 0.08, y0 + (y1 - y0) * 0.08
            d.line([P(bx, by), P(x1, y1)], fill=255, width=int(17 * S))
            poly(d, [(bx - 9, by - 2), (bx - 2, by - 14), (bx + 3, by - 6), (bx + 9, by - 13), (bx + 10, by + 6)], 255)
        else:
            d.line([P(x0, y0), P(x1, y1)], fill=255, width=int(17 * S))
        ends = ((x1, y1),) if broken else ((x0, y0), (x1, y1))
        for (ex, ey) in ends:   # knobbly bone ends
            nx, ny = (x1 - x0), (y1 - y0)
            ln = math.hypot(nx, ny)
            px_, py_ = -ny / ln, nx / ln
            for side in (-1, 1):
                cx, cy = ex + px_ * side * 9, ey + py_ * side * 9
                ell(d, (cx - 13, cy - 13, cx + 13, cy + 13), 255)
    m = m.filter(ImageFilter.GaussianBlur(1.0 * S)).point(lambda v: 255 if v > 128 else 0)
    return erode(m, seed=3)


def stains(mask, seed=11):
    import random
    rng = random.Random(seed)
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    for _ in range(30):
        x, y, r = rng.uniform(50, 206), rng.uniform(30, 240), rng.uniform(4, 13)
        ell(d, (x - r, y - r * 0.7, x + r, y + r * 0.7), rng.randint(90, 180))
    return ImageChops.multiply(m.filter(ImageFilter.GaussianBlur(4 * S)), mask)


def build(soulbound):
    bones = crossbones()
    sil = silhouette()
    hol = holes()
    bone_mask = ImageChops.subtract(sil, hol)
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    if soulbound:   # the ember's golden halo behind the skull, as on the Wraith Ember
        glow = ImageChops.lighter(sil, bones).filter(ImageFilter.MaxFilter(31)).filter(ImageFilter.GaussianBlur(16 * S))
        layer = Image.new("RGBA", (W, W), (255, 226, 160, 0))
        layer.putalpha(glow.point(lambda v: int(v * 0.85)))
        img = Image.alpha_composite(img, layer)

    # crossbones: outline, bone, grime
    out = Image.new("RGBA", (W, W), (30, 20, 14, 255))
    out.putalpha(bones.filter(ImageFilter.MaxFilter(11)))
    img = Image.alpha_composite(img, out)
    img = Image.alpha_composite(img, shade(bones))
    layer = Image.new("RGBA", (W, W), (80, 56, 34, 0))
    layer.putalpha(stains(bones, seed=5))
    img = Image.alpha_composite(img, layer)
    # the skull's shadow on the bones
    sh = Image.new("RGBA", (W, W), (20, 12, 8, 0))
    sh.putalpha(ImageChops.multiply(ImageChops.offset(sil, 3 * S, 6 * S).filter(ImageFilter.GaussianBlur(5 * S)), bones).point(lambda v: int(v * 0.7)))
    img = Image.alpha_composite(img, sh)

    # dark outline
    out = Image.new("RGBA", (W, W), (30, 20, 14, 255))
    out.putalpha(sil.filter(ImageFilter.MaxFilter(13)))
    img = Image.alpha_composite(img, out)

    # inside of the holes: dark, or ember red when soul-bound
    inner = Image.new("RGBA", (W, W), (14, 8, 6, 255))
    inner.putalpha(sil)
    img = Image.alpha_composite(img, inner)
    if soulbound:
        eyes = Image.new("L", (W, W), 0)
        de = ImageDraw.Draw(eyes)
        ell(de, (90, 108, 114, 132), 255)
        ell(de, (142, 108, 166, 132), 255)
        red = Image.new("RGBA", (W, W), (235, 40, 24, 0))
        red.putalpha(ImageChops.multiply(eyes.filter(ImageFilter.GaussianBlur(9 * S)).point(lambda v: min(255, v * 2)), hol))
        img = Image.alpha_composite(img, red)
        core = Image.new("RGBA", (W, W), (255, 210, 140, 0))
        core.putalpha(eyes.filter(ImageFilter.GaussianBlur(3 * S)).point(lambda v: int(v * 0.55)))
        img = Image.alpha_composite(img, core)

    # the bone
    img = Image.alpha_composite(img, shade(bone_mask))

    # soft ambient occlusion round the holes, and a crack
    ao = hol.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(5 * S))
    ao = ImageChops.multiply(ao, bone_mask)
    layer = Image.new("RGBA", (W, W), (90, 62, 40, 0))
    layer.putalpha(ao.point(lambda v: int(v * 0.55)))
    img = Image.alpha_composite(img, layer)
    layer = Image.new("RGBA", (W, W), (84, 60, 36, 0))
    layer.putalpha(stains(bone_mask))
    img = Image.alpha_composite(img, layer)
    crack = Image.new("L", (W, W), 0)
    dc = ImageDraw.Draw(crack)
    for line in CRACKS:
        dc.line([P(x, y) for x, y in line], fill=255, width=int(1.8 * S), joint="curve")
    crack = ImageChops.multiply(crack.filter(ImageFilter.GaussianBlur(0.6 * S)), bone_mask)
    layer = Image.new("RGBA", (W, W), (40, 24, 14, 0))
    layer.putalpha(crack)
    img = Image.alpha_composite(img, layer)
    if soulbound:   # ember light leaking through the cracks
        glow = Image.new("RGBA", (W, W), (255, 90, 30, 0))
        glow.putalpha(ImageChops.multiply(crack.filter(ImageFilter.GaussianBlur(3 * S)).point(lambda v: min(255, v * 3)), bone_mask))
        img = Image.alpha_composite(img, glow)
        hot = Image.new("RGBA", (W, W), (255, 210, 130, 0))
        hot.putalpha(crack.point(lambda v: int(v * 0.9)))
        img = Image.alpha_composite(img, hot)

    # streaks running from the sockets down the cheeks
    streak = Image.new("L", (W, W), 0)
    dst = ImageDraw.Draw(streak)
    for (x, y0, y1, w) in ((92, 132, 168, 3.0), (104, 138, 158, 2.2), (150, 136, 172, 3.2), (164, 132, 150, 2.0)):
        dst.line([P(x, y0), P(x + 1, y1)], fill=255, width=int(w * S))
        ell(dst, (x - w * 0.8, y1 - w * 0.8, x + w * 0.8, y1 + w * 0.8), 255)
    streak = ImageChops.multiply(streak.filter(ImageFilter.GaussianBlur(1.2 * S)), bone_mask)
    layer = Image.new("RGBA", (W, W), (120, 14, 10, 0) if soulbound else (52, 34, 22, 0))
    layer.putalpha(streak.point(lambda v: int(v * 0.85)))
    img = Image.alpha_composite(img, layer)

    # temples and cheek hollows
    hollows = Image.new("L", (W, W), 0)
    dh = ImageDraw.Draw(hollows)
    ell(dh, (54, 92, 78, 140), 160)
    ell(dh, (178, 92, 202, 140), 200)
    ell(dh, (84, 146, 112, 170), 110)
    ell(dh, (144, 146, 172, 170), 140)
    hollows = ImageChops.multiply(hollows.filter(ImageFilter.GaussianBlur(7 * S)), bone_mask)
    layer = Image.new("RGBA", (W, W), (96, 70, 48, 0))
    layer.putalpha(hollows)
    img = Image.alpha_composite(img, layer)

    # highlight on the brow
    hi = Image.new("L", (W, W), 0)
    ell(ImageDraw.Draw(hi), (78, 46, 140, 86), 140)
    hi = ImageChops.multiply(hi.filter(ImageFilter.GaussianBlur(10 * S)), bone_mask)
    layer = Image.new("RGBA", (W, W), (255, 252, 240, 0))
    layer.putalpha(hi)
    img = Image.alpha_composite(img, layer)

    if soulbound:   # ember light spilling from the sockets onto the cheekbones
        spill = Image.new("L", (W, W), 0)
        ds = ImageDraw.Draw(spill)
        ell(ds, (82, 86, 122, 112), 90)
        ell(ds, (134, 86, 174, 112), 90)
        spill = ImageChops.multiply(spill.filter(ImageFilter.GaussianBlur(10 * S)), bone_mask)
        layer = Image.new("RGBA", (W, W), (240, 80, 40, 0))
        layer.putalpha(spill)
        img = Image.alpha_composite(img, layer)

    # drop shadow under everything
    shadow = Image.new("RGBA", (W, W), (8, 6, 6, 0))
    shadow.putalpha(ImageChops.lighter(sil, bones).filter(ImageFilter.GaussianBlur(5 * S)).point(lambda v: int(v * 0.5)))
    shadow = ImageChops.offset(shadow, 3 * S, 5 * S)
    img = Image.alpha_composite(shadow, img)
    return img.resize((256, 256), Image.LANCZOS)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    plain, bound = build(False), build(True)
    plain.save(os.path.join(out, "T_Icon_Skull.png"))
    bound.save(os.path.join(out, "T_Icon_Soulbound_Skull.png"))
    ember = os.path.join(out, "T_Icon_Wraith_Ember.png")
    tiles = [plain, bound] + ([Image.open(ember).convert("RGBA")] if os.path.isfile(ember) else [])
    prev = Image.new("RGBA", (264 * len(tiles) + 8 + 3 * 104, 272), (58, 54, 50, 255))
    for i, t in enumerate(tiles):
        prev.alpha_composite(t, (8 + i * 264, 8))
        prev.alpha_composite(t.resize((96, 96), Image.LANCZOS), (8 + len(tiles) * 264 + i * 104, 88))
    prev.save(os.path.join(out, "skull_preview.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
