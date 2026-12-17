"""Skull item icons, drawn in code (original art; Neal 2026-12-17).

One generic skull serves every monster: the item's name says which ("Goblin skull", "Rat skull"), so a
new monster needs no new art. The soul-bound skull is the same skull lit by a Wraith Ember: red glowing
sockets and the ember's golden halo, so the crafted item shows what went into it.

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


def P(x, y):
    """Design coordinates (256 grid) to the 4x canvas."""
    return (x * S, y * S)


def poly(d, pts, fill):
    d.polygon([P(x, y) for x, y in pts], fill=fill)


def ell(d, box, fill):
    x0, y0, x1, y1 = box
    d.ellipse([x0 * S, y0 * S, x1 * S, y1 * S], fill=fill)


def silhouette():
    """The skull's outline: cranium, cheekbones, maxilla and the upper teeth. No lower jaw."""
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    ell(d, (58, 34, 198, 168), 255)                                   # cranium
    poly(d, [(66, 120), (190, 120), (184, 160), (170, 178), (86, 178), (72, 160)], 255)   # cheeks
    poly(d, [(92, 170), (164, 170), (162, 202), (94, 202)], 255)      # maxilla and teeth
    return m.filter(ImageFilter.GaussianBlur(1.2 * S)).point(lambda v: 255 if v > 128 else 0)


def holes():
    """Eye sockets, nose and the gaps between teeth."""
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    d.chord([*P(78, 94), *P(124, 142)], 200, 520, fill=255)            # sockets: round with a heavy brow
    d.chord([*P(132, 94), *P(178, 142)], 20, 340, fill=255)
    poly(d, [(128, 142), (139, 162), (132, 168), (128, 164), (124, 168), (117, 162)], 255)   # nose
    # the band below the cheeks, cut away between the teeth
    d.rectangle([*P(96, 182), *P(160, 202)], fill=255)
    for i, x in enumerate((98, 111, 124, 137, 148)):
        if i == 3:      # a missing tooth, as on the skill icon
            continue
        d.rounded_rectangle([*P(x + 1, 180), *P(x + 11, 200)], radius=4 * S, fill=0)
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
            a = (248, 238, 214)
            b = (120, 96, 70)
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t ** 1.25) for i in range(3))
    g = g.resize((W, W), Image.BICUBIC).convert("RGBA")
    g.putalpha(mask)
    return g


def build(soulbound):
    sil = silhouette()
    hol = holes()
    bone_mask = ImageChops.subtract(sil, hol)
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    if soulbound:   # the ember's golden halo behind the skull, as on the Wraith Ember
        glow = sil.filter(ImageFilter.MaxFilter(31)).filter(ImageFilter.GaussianBlur(16 * S))
        layer = Image.new("RGBA", (W, W), (255, 226, 160, 0))
        layer.putalpha(glow.point(lambda v: int(v * 0.85)))
        img = Image.alpha_composite(img, layer)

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
    crack = Image.new("L", (W, W), 0)
    ImageDraw.Draw(crack).line([P(150, 44), P(144, 60), P(152, 72), P(146, 88)], fill=255, width=int(2.4 * S), joint="curve")
    layer = Image.new("RGBA", (W, W), (70, 48, 32, 0))
    layer.putalpha(ImageChops.multiply(crack.filter(ImageFilter.GaussianBlur(0.7 * S)), bone_mask))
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
    shadow.putalpha(sil.filter(ImageFilter.GaussianBlur(5 * S)).point(lambda v: int(v * 0.5)))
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
