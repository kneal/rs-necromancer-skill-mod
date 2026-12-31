"""Draws the Necromancy skill icon in code (original art, our own; see SPEC section 9).

A jawless skull, front on, with mismatched glowing eyes: the left violet, the right teal, with
teal smoke curling up out of the right socket. One upper tooth is missing.

Usage: python art/icons/necromancy_skill_icon.py [out_dir]
Superseded by necromancy_skill_icon.py (the game's flat style). Writes painted_v2.png and painted_v2_preview.png
(256 and 64 px on dark and light).
Drawn at 4x and scaled down for smooth edges.
"""
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 256
SS = 4
W = SIZE * SS

BONE_LIGHT = (236, 226, 200)
BONE_MID = (196, 180, 148)
BONE_DARK = (112, 96, 74)
OUTLINE = (28, 22, 20)
HOLLOW = (14, 10, 14)
EYE_LEFT = (178, 92, 255)      # violet
EYE_RIGHT = (70, 240, 200)     # teal
SMOKE = (90, 235, 200)
MISSING_TOOTH = 2              # index from the left, of 6


def s(v):
    return int(round(v * SS))


def pts(points):
    return [(s(x), s(y)) for x, y in points]


def mask(fill=0):
    return Image.new("L", (W, W), fill)


def blur(m, r):
    return m.filter(ImageFilter.GaussianBlur(s(r)))


def scale(m, k):
    return m.point(lambda v: min(255, int(v * k)))


def paint(canvas, colour, alpha):
    layer = Image.new("RGBA", (W, W), colour + (0,))
    layer.putalpha(alpha)
    return Image.alpha_composite(canvas, layer)


def gradient(top, mid, bottom, y0, y1):
    img = Image.new("RGB", (W, W))
    d = ImageDraw.Draw(img)
    for y in range(W):
        t = min(1.0, max(0.0, (y / SS - y0) / (y1 - y0)))
        a, b, u = (top, mid, t * 2) if t < 0.5 else (mid, bottom, (t - 0.5) * 2)
        d.line([(0, y), (W, y)], fill=tuple(int(p + (q - p) * u) for p, q in zip(a, b, strict=True)))
    return img


# ---------------------------------------------------------------- shapes (design units, 0..256)
def skull_shape():
    m = mask()
    d = ImageDraw.Draw(m)
    d.ellipse([s(50), s(26), s(206), s(170)], fill=255)                       # cranium
    d.polygon(pts([(56, 110), (200, 110), (204, 134), (192, 156), (174, 170),  # cheekbones
                   (168, 186), (88, 186), (82, 170), (64, 156), (52, 134)]), fill=255)
    return m


def sockets():
    m = mask()
    d = ImageDraw.Draw(m)
    d.polygon(pts([(70, 106), (82, 96), (106, 96), (122, 110), (120, 132), (104, 144), (84, 142), (72, 128)]), fill=255)
    d.polygon(pts([(186, 106), (174, 96), (150, 96), (134, 110), (136, 132), (152, 144), (172, 142), (184, 128)]),
              fill=255)
    return m


def nose():
    m = mask()
    ImageDraw.Draw(m).polygon(pts([(128, 146), (116, 168), (122, 176), (128, 171), (134, 176), (140, 168)]), fill=255)
    return m


def teeth():
    """Upper teeth only, hanging from the upper jaw; the lower jaw is gone, and one tooth too."""
    m = mask()
    d = ImageDraw.Draw(m)
    widths = [10, 11, 12, 12, 11, 10]
    x = 128 - (sum(widths) + 1.5 * (len(widths) - 1)) / 2
    for i, w in enumerate(widths):
        drop = 22 if i in (2, 3) else 19 if i in (1, 4) else 15
        if i != MISSING_TOOTH:
            d.rounded_rectangle([s(x), s(180), s(x + w), s(180 + drop)], radius=s(3.5), fill=255)
        x += w + 1.5
    return m


def crack():
    m = mask()
    d = ImageDraw.Draw(m)
    d.line(pts([(150, 34), (146, 48), (152, 58), (147, 70), (151, 80)]), fill=255, width=s(2.2), joint="curve")
    d.line(pts([(152, 58), (162, 64)]), fill=255, width=s(1.6))
    return m


def smoke_wisp(seed=7):
    """Rises from the outer top corner of the right socket and curls up and out past the skull's edge,
    thinning and fading as it goes. Two strands, made of overlapping soft blobs."""
    rnd = random.Random(seed)
    m = mask()
    d = ImageDraw.Draw(m)
    strands = [  # (start x, start y, drift right, rise, sway, phase, start radius, end radius, opacity)
        (168, 104, 62, 104, 15, 0.0, 6.5, 1.8, 255),
        (164, 100, 30, 80, 12, 2.6, 3.8, 1.0, 170),
    ]
    for x0, y0, dx, dy, sway, phase, r0, r1, alpha in strands:
        n = 90
        for i in range(n):
            u = i / (n - 1)
            x = x0 + dx * u ** 1.25 + sway * math.sin(u * 8 + phase) * u - 26 * u ** 4   # curls back at the tip
            y = y0 - dy * u
            r = r0 + (r1 - r0) * u + rnd.uniform(-0.6, 0.6)
            a = int(alpha * (1 - u) ** 1.1)
            d.ellipse([s(x - r), s(y - r), s(x + r), s(y + r)], fill=a)
    return m


# ---------------------------------------------------------------- assembly
def build():
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    skull = skull_shape()
    tooth = teeth()
    body = ImageChops.lighter(skull, tooth)

    canvas = paint(canvas, OUTLINE, body.filter(ImageFilter.MaxFilter(s(3) * 2 + 1)))

    bone = gradient(BONE_LIGHT, BONE_MID, BONE_DARK, 30, 205).convert("RGBA")
    bone.putalpha(body)
    canvas = Image.alpha_composite(canvas, bone)

    # inner shadow along every edge rounds the form
    edge_shadow = ImageChops.multiply(scale(ImageChops.invert(blur(body, 10)), 1.1), body)
    canvas = paint(canvas, (70, 54, 40), edge_shadow)

    # hollows under the cheekbones and the brow
    shadows = mask()
    d = ImageDraw.Draw(shadows)
    d.ellipse([s(64), s(146), s(104), s(178)], fill=200)
    d.ellipse([s(152), s(146), s(192), s(178)], fill=200)
    d.rectangle([s(70), s(88), s(186), s(102)], fill=150)
    canvas = paint(canvas, (64, 48, 36), ImageChops.multiply(blur(shadows, 7), skull))

    # light from the upper left
    light = mask()
    d = ImageDraw.Draw(light)
    d.ellipse([s(78), s(38), s(150), s(86)], fill=170)
    d.ellipse([s(70), s(132), s(96), s(146)], fill=90)
    d.ellipse([s(164), s(132), s(186), s(144)], fill=60)
    canvas = paint(canvas, (255, 250, 232), ImageChops.multiply(blur(light, 9), skull))

    canvas = paint(canvas, OUTLINE, ImageChops.multiply(crack(), skull))

    holes = ImageChops.lighter(sockets(), nose())
    canvas = paint(canvas, OUTLINE, holes.filter(ImageFilter.MaxFilter(s(2) * 2 + 1)))
    canvas = paint(canvas, HOLLOW, holes)

    # seam where the teeth meet the jaw, and the gaps between teeth
    seam = mask()
    ImageDraw.Draw(seam).line([(s(90), s(183)), (s(166), s(183))], fill=255, width=s(2.5))
    gaps = ImageChops.subtract(tooth.filter(ImageFilter.MaxFilter(s(1) * 2 + 1)), tooth)
    canvas = paint(canvas, OUTLINE, ImageChops.lighter(ImageChops.multiply(seam, body), gaps))

    # eyes: colour fills the socket, a glow spills out, then a bright core
    for colour, (cx, cy) in ((EYE_LEFT, (98, 120)), (EYE_RIGHT, (158, 120))):
        spot = mask()
        ImageDraw.Draw(spot).ellipse([s(cx - 11), s(cy - 9), s(cx + 11), s(cy + 9)], fill=255)
        canvas = paint(canvas, colour, ImageChops.multiply(scale(blur(spot, 9), 1.3), sockets()))
        canvas = paint(canvas, colour, scale(blur(spot, 14), 0.55))
        core = mask()
        ImageDraw.Draw(core).ellipse([s(cx - 5), s(cy - 4), s(cx + 5), s(cy + 4)], fill=255)
        canvas = paint(canvas, colour, blur(core, 2.5))
        canvas = paint(canvas, (240, 255, 250), scale(blur(core, 1.2), 0.8))

    wisp = smoke_wisp()
    canvas = paint(canvas, SMOKE, scale(blur(wisp, 7), 0.6))
    canvas = paint(canvas, SMOKE, scale(blur(wisp, 2), 0.85))
    canvas = paint(canvas, (215, 255, 245), scale(blur(wisp, 0.8), 0.45))

    return canvas.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    icon = build()
    icon.save(os.path.join(out, "painted_v2.png"))

    sheet = Image.new("RGBA", (SIZE * 2 + 64 * 2 + 50, SIZE), (0, 0, 0, 255))
    for i, bg in enumerate(((28, 26, 30, 255), (200, 192, 176, 255))):
        tile = Image.new("RGBA", (SIZE, SIZE), bg)
        sheet.paste(Image.alpha_composite(tile, icon), (i * SIZE, 0))
        tile = Image.new("RGBA", (64, 64), bg)
        sheet.paste(Image.alpha_composite(tile, icon.resize((64, 64), Image.LANCZOS)), (SIZE * 2 + 10 + i * 74, 96))
    sheet.save(os.path.join(out, "painted_v2_preview.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
