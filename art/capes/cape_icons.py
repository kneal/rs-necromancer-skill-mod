"""Draws the Necromancy Skillcapes' bag icons from our own cape textures (Neal 2026-12-31: "the icons should look more
like our capes"). Original art, ours: the outside of each cape (necromancy_cape.py's colour map) wrapped onto an
upright cape shape with a rounded collar, lit from the left.

Framing as the game's cape icons, measured, positions only: 256 x 256, the cape upright in the middle, about 76 px wide
and 186 px tall (x 93-168, y 43-229), a slight lean. No game image is read here.
Writes T_Icon_Necromancy_Skillcape.png and T_Icon_Necromancy_Skillcape_Trim.png beside this file (or into argv[1]).
Run necromancy_cape.py first.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SS = 4
SIZE = 256
BOX = (91, 42, 170, 230)          # the cape's bounds in the icon
OUTSIDE = (40, 70, 940, 2048)     # the outside panel on our texture (necromancy_cape.py's boxes)


def cape_shape(w, h):
    """A cape seen from behind: narrow at the shoulders, wider at the hem, the hem a little lower on the right."""
    top, hem = 0.62, 1.0
    left_top, right_top = w * (1 - top) / 2, w * (1 + top) / 2
    return [(left_top, h * 0.08), (right_top, h * 0.08), (w * hem, h * 0.985), (0, h * 0.95)]


def icon(texture_path):
    x0, y0, x1, y1 = BOX
    w, h = (x1 - x0) * SS, (y1 - y0) * SS
    tex = Image.open(texture_path).convert("RGB").crop(OUTSIDE)
    quad = cape_shape(w, h)
    # PIL QUAD maps the output rectangle from four source corners; we want the texture into the shape, so warp the
    # texture into a full-size layer by sampling: build the layer with an inverse quad (corners in output space)
    flat = tex.resize((w, h), Image.LANCZOS)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # row by row: each row of the texture squeezed into that row's width in the shape
    for y in range(h):
        t = (y / h - 0.08) / (0.985 - 0.08)
        if t < 0 or t > 1:
            continue
        lx = quad[0][0] + (quad[3][0] - quad[0][0]) * t
        rx = quad[1][0] + (quad[2][0] - quad[1][0]) * t
        width = max(1, int(rx - lx))
        sy = int(t * (h - 1))
        row = flat.crop((0, sy, w, sy + 1)).resize((width, 1), Image.BILINEAR)
        layer.paste(row, (int(lx), y))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).polygon(quad, fill=255)
    layer.putalpha(mask)
    # light from the left, a few soft folds
    shade = Image.new("L", (w, h))
    sd = ImageDraw.Draw(shade)
    for x in range(w):
        v = 255 - int(70 * x / w)
        sd.line((x, 0, x, h), fill=v)
    folds = Image.new("L", (w, h), 255)
    fd = ImageDraw.Draw(folds)
    for k, fx in enumerate((0.3, 0.52, 0.74)):
        fd.line((w * fx * 0.9 + w * 0.05, h * 0.25, w * fx, h), fill=200, width=int(w * 0.05))
    folds = folds.filter(ImageFilter.GaussianBlur(w * 0.03))
    light = ImageChops.multiply(shade, folds)
    rgb = ImageChops.multiply(layer.convert("RGB"), Image.merge("RGB", (light, light, light)))
    layer = Image.merge("RGBA", (*rgb.split(), layer.getchannel("A")))
    # the collar: a rounded hood at the shoulders, in the cape's own border colour, cloth inside
    border = tex.getpixel((45, 900))
    cloth = tex.getpixel((450, 1500))
    cd = ImageDraw.Draw(layer)
    cw = (quad[1][0] - quad[0][0]) * 1.1
    cx = (quad[0][0] + quad[1][0]) / 2
    hood = (cx - cw / 2, 0, cx + cw / 2, h * 0.2)
    cd.ellipse(hood, fill=tuple(min(255, c + 18) for c in cloth) + (255,))
    cd.arc(hood, 20, 160, fill=border + (255,), width=int(w * 0.06))
    out = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
    out.alpha_composite(layer, (x0 * SS, y0 * SS))
    return out.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else HERE
    for name in ("Skillcape", "Skillcape_Trim"):
        img = icon(os.path.join(HERE, f"T_Necromancy_{name}_D.png"))
        img.save(os.path.join(out, f"T_Icon_Necromancy_{name}.png"))
        print("wrote", name)


if __name__ == "__main__":
    main()
