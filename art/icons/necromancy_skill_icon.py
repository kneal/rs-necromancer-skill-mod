"""Draws the Necromancy skill icon in code (original art, our own; see SPEC section 9).

Usage: python art/icons/necromancy_skill_icon.py [out_dir]
Writes T_Skill_Necromancy.png (256 px, transparent) plus a 64 px preview and a preview on dark and light
backgrounds. Drawn at 4x and scaled down for smooth edges.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 256
SS = 4                      # supersampling factor
W = SIZE * SS

BONE_LIGHT = (241, 232, 208)
BONE_DARK = (150, 132, 104)
OUTLINE = (34, 26, 22)
HOLLOW = (18, 14, 16)
GLOW = (90, 255, 200)       # ghostly teal-green
AURA = (60, 200, 170)


def s(v):
    """Design units (0..256) to supersampled pixels."""
    return int(round(v * SS))


def pts(points):
    return [(s(x), s(y)) for x, y in points]


def mask():
    return Image.new("L", (W, W), 0)


def vertical_gradient(top, bottom, top_y, bottom_y):
    img = Image.new("RGB", (W, W))
    d = ImageDraw.Draw(img)
    for y in range(W):
        t = min(1.0, max(0.0, (y / SS - top_y) / (bottom_y - top_y)))
        c = tuple(int(a + (b - a) * t) for a, b in zip(top, bottom))
        d.line([(0, y), (W, y)], fill=c)
    return img


def skull_mask():
    m = mask()
    d = ImageDraw.Draw(m)
    # cranium: a little taller than wide
    d.ellipse([s(54), s(22), s(202), s(160)], fill=255)
    # face: cheekbones flare beside the eyes, then narrow to the upper jaw
    d.polygon(pts([(60, 104), (196, 104), (198, 128), (186, 150), (170, 164), (166, 182),
                   (90, 182), (86, 164), (70, 150), (58, 128)]), fill=255)
    # lower jaw: narrower, square chin
    d.polygon(pts([(94, 186), (162, 186), (164, 206), (152, 222), (104, 222), (92, 206)]), fill=255)
    # temples pinch in a little above the cheekbones
    for box in ([s(44), s(100), s(62), s(126)], [s(194), s(100), s(212), s(126)]):
        d.ellipse(box, fill=0)
    return m


def hollows_mask():
    m = mask()
    d = ImageDraw.Draw(m)
    # eye sockets: inner corners lower, so the brow reads as a frown
    d.polygon(pts([(72, 100), (84, 92), (106, 94), (122, 108), (120, 128), (104, 140), (84, 138), (74, 124)]), fill=255)
    d.polygon(pts([(184, 100), (172, 92), (150, 94), (134, 108), (136, 128), (152, 140), (172, 138), (182, 124)]), fill=255)
    # nasal cavity: an inverted heart
    d.polygon(pts([(128, 140), (117, 162), (123, 170), (128, 165), (133, 170), (139, 162)]), fill=255)
    # mouth: dark behind the teeth, and the gap between the jaws
    d.rounded_rectangle([s(96), s(174), s(160), s(208)], radius=s(4), fill=255)
    return m


def teeth_mask():
    m = mask()
    d = ImageDraw.Draw(m)
    for row_top, row_bottom in ((176, 188), (192, 204)):
        x = 97.5
        while x < 158:
            d.rounded_rectangle([s(x), s(row_top), s(x + 7.2), s(row_bottom)], radius=s(2.4), fill=255)
            x += 8.4  # tooth width + gap
    return m


def eye_glow():
    m = mask()
    d = ImageDraw.Draw(m)
    d.ellipse([s(90), s(108), s(108), s(124)], fill=255)
    d.ellipse([s(148), s(108), s(166), s(124)], fill=255)
    return m


def build():
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    skull = skull_mask()

    # soft aura behind the skull
    aura = skull.filter(ImageFilter.GaussianBlur(s(14)))
    aura_layer = Image.new("RGBA", (W, W), AURA + (0,))
    aura_layer.putalpha(aura.point(lambda v: int(v * 0.55)))
    canvas = Image.alpha_composite(canvas, aura_layer)

    # outline: the skull grown by a few pixels
    outline = skull.filter(ImageFilter.MaxFilter(s(3) * 2 + 1))
    layer = Image.new("RGBA", (W, W), OUTLINE + (255,))
    layer.putalpha(outline)
    canvas = Image.alpha_composite(canvas, layer)

    # bone, shaded top to bottom, darker towards the edges
    bone = vertical_gradient(BONE_LIGHT, BONE_DARK, 40, 220).convert("RGBA")
    edge = ImageChops.subtract(skull, skull.filter(ImageFilter.GaussianBlur(s(10))).point(lambda v: v))
    shade = Image.new("RGBA", (W, W), (90, 72, 52, 0))
    shade.putalpha(skull.filter(ImageFilter.GaussianBlur(s(9))).point(lambda v: int((255 - v) * 0.9)))
    bone.putalpha(skull)
    canvas = Image.alpha_composite(canvas, bone)
    shade_clip = ImageChops.multiply(shade.getchannel("A"), skull)
    shade.putalpha(shade_clip)
    canvas = Image.alpha_composite(canvas, shade)

    # highlight on the brow
    hi = mask()
    ImageDraw.Draw(hi).ellipse([s(92), s(44), s(150), s(80)], fill=140)
    hi = ImageChops.multiply(hi.filter(ImageFilter.GaussianBlur(s(10))), skull)
    hl = Image.new("RGBA", (W, W), (255, 250, 235, 0))
    hl.putalpha(hi)
    canvas = Image.alpha_composite(canvas, hl)

    # hollows, with a dark rim
    hollows = hollows_mask()
    rim = hollows.filter(ImageFilter.MaxFilter(s(2) * 2 + 1))
    layer = Image.new("RGBA", (W, W), OUTLINE + (255,))
    layer.putalpha(ImageChops.multiply(rim, skull))
    canvas = Image.alpha_composite(canvas, layer)
    layer = Image.new("RGBA", (W, W), HOLLOW + (255,))
    layer.putalpha(hollows)
    canvas = Image.alpha_composite(canvas, layer)

    # teeth: bone, shaded, each with a thin dark edge
    teeth = teeth_mask()
    tooth = vertical_gradient((212, 200, 172), (150, 132, 104), 174, 208).convert("RGBA")
    tooth.putalpha(teeth)
    canvas = Image.alpha_composite(canvas, tooth)

    # brow shadow over the sockets
    brow = mask()
    ImageDraw.Draw(brow).rectangle([s(70), s(84), s(186), s(100)], fill=120)
    brow = ImageChops.multiply(brow.filter(ImageFilter.GaussianBlur(s(6))), skull)
    layer = Image.new("RGBA", (W, W), (70, 54, 40, 0))
    layer.putalpha(brow)
    canvas = Image.alpha_composite(canvas, layer)

    # glowing eyes: wide soft glow, then a bright core
    eyes = eye_glow()
    for radius, strength, colour in ((s(16), 0.9, AURA), (s(7), 1.0, GLOW), (s(2), 1.0, (225, 255, 245))):
        g = eyes.filter(ImageFilter.GaussianBlur(radius)) if radius > s(2) else eyes.filter(ImageFilter.GaussianBlur(s(1)))
        if colour == (225, 255, 245):
            g = g.resize((W, W)).point(lambda v: int(v * 0.85))
            shrunk = mask()
            ImageDraw.Draw(shrunk).ellipse([s(95), s(112), s(103), s(120)], fill=255)
            ImageDraw.Draw(shrunk).ellipse([s(153), s(112), s(161), s(120)], fill=255)
            g = shrunk.filter(ImageFilter.GaussianBlur(s(1.5)))
        layer = Image.new("RGBA", (W, W), colour + (0,))
        layer.putalpha(g.point(lambda v, k=strength: min(255, int(v * k * 1.6))))
        canvas = Image.alpha_composite(canvas, layer)

    return canvas.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    icon = build()
    icon.save(os.path.join(out, "T_Skill_Necromancy.png"))

    # preview sheet: 256 and 64 px on dark and light backgrounds
    sheet = Image.new("RGBA", (SIZE * 2 + 64 * 2 + 50, SIZE), (0, 0, 0, 255))
    for i, bg in enumerate(((28, 26, 30, 255), (200, 192, 176, 255))):
        tile = Image.new("RGBA", (SIZE, SIZE), bg)
        sheet.paste(Image.alpha_composite(tile, icon), (i * SIZE, 0))
        small = icon.resize((64, 64), Image.LANCZOS)
        tile = Image.new("RGBA", (64, 64), bg)
        sheet.paste(Image.alpha_composite(tile, small), (SIZE * 2 + 10 + i * 74, 96))
    sheet.save(os.path.join(out, "preview.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
