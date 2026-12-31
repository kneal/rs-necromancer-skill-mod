"""Draws the small gold diamond for our per-level rows in the Skills panel (original art, ours; SPEC section 9).

The game's own rows use T_Icon_SkillTree_<Skill>: a 292x292 canvas with a gold diamond about 93 px wide in the
middle, a soft glow round it, and the skill's symbol inside in one bright gold (measured 2026-12-21).
Only the size and colours are matched; the frame and skull are drawn here, the skull from necromancy_skill_icon.py.

Usage: python art/icons/necromancy_row_icon.py [out_dir]
"""
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

import necromancy_skill_icon as skill

SIZE, SS = 292, 8
CX, CY, HALF = 146, 147, 46.5
SYMBOL = (253, 242, 120)
FRAME = (252, 234, 100)
FILL = (161, 137, 44)
GLOW = (240, 215, 40)
SKULL_HEIGHT = 41


def diamond(half, rough=0.0, seed=1):
    """A filled diamond on the supersampled canvas; rough edges read as worn metal."""
    rnd = random.Random(seed)
    corners = [(CX, CY - half), (CX + half, CY), (CX, CY + half), (CX - half, CY)]
    points = []
    for (x0, y0), (x1, y1) in zip(corners, corners[1:] + corners[:1], strict=True):   # each corner to the next
        for i in range(14):
            u, off = i / 14, 0 if i == 0 else rnd.uniform(-rough, rough)
            x, y = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u
            points.append(((x + (off if x > CX else -off)) * SS, (y + (off if y > CY else -off)) * SS))
    m = Image.new("L", (SIZE * SS, SIZE * SS), 0)
    ImageDraw.Draw(m).polygon(points, fill=255)
    return m


def symbol():
    """Our skull with its smoke, holes widened so they survive at row size."""
    holes = skill.holes().filter(ImageFilter.MaxFilter(9))
    smoke = skill.smoke().filter(ImageFilter.MaxFilter(9))
    gap = smoke.filter(ImageFilter.MaxFilter(21))
    shape = ImageChops.lighter(ImageChops.subtract(ImageChops.subtract(skill.skull(), holes), gap), smoke)
    shape = shape.crop(shape.getbbox())
    h = SKULL_HEIGHT * SS
    shape = shape.resize((round(shape.width * h / shape.height), h), Image.LANCZOS)
    m = Image.new("L", (SIZE * SS, SIZE * SS), 0)
    m.paste(shape, (round(CX * SS - shape.width / 2), round(CY * SS - h / 2)))
    return m


def build():
    def small(m):
        return m.resize((SIZE, SIZE), Image.LANCZOS)

    outer, inner = small(diamond(HALF, 0.25, 1)), small(diamond(HALF - 6, 0.35, 2))
    out = Image.new("RGBA", (SIZE, SIZE), GLOW + (0,))
    for radius, strength in ((10, 0.45), (4, 0.6)):
        layer = Image.new("RGBA", (SIZE, SIZE), GLOW + (0,))
        layer.putalpha(outer.filter(ImageFilter.GaussianBlur(radius)).point(lambda v, f=strength: int(v * f)))
        out = Image.alpha_composite(out, layer)
    edge = ImageChops.multiply(inner, ImageChops.invert(inner).filter(ImageFilter.GaussianBlur(4)))   # light off frame
    for colour, m in ((FRAME, outer), (FILL, inner), (FRAME, edge.point(lambda v: int(v * 0.6))),
                      (SYMBOL, small(symbol()))):
        layer = Image.new("RGBA", (SIZE, SIZE), colour + (0,))
        layer.putalpha(m)
        out = Image.alpha_composite(out, layer)
    return out


if __name__ == "__main__":
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    build().save(os.path.join(folder, "T_Icon_SkillTree_Necromancy.png"))
