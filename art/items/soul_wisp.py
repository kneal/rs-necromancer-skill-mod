"""Wraith Ember item icon: a soul as a wisp of green essence, drawn in code (original art).

Neal, 2026-12-20/21: not an object, and not a pattern. So: soft smoke rising from a narrow point, and a few glowing
cords that each take their own path through it, weaving over and under one another, opening into loops and thinning
out at the top. The cords are placed by hand (CORDS) because anything generated evenly soon looks like a comb.

Usage: python art/items/soul_wisp.py [out_dir]     (needs numpy and Pillow)
Writes T_Icon_Wraith_Ember.png (green) and the five region wisps, T_Icon_Wisp_<Colour>.png (SPEC 4; colours picked
by Neal on a glowing minion 2026-12-23, the same as config.soulEdgeColours). skull_icons.py uses the same essence
behind the Soulbearer skull.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

# Green, chosen by Neal 2026-12-21. Dark edge -> body -> bright -> core.
STOPS = [(0.0, (0.0, 0.14, 0.05)), (0.30, (0.03, 0.47, 0.13)), (0.56, (0.18, 0.90, 0.24)), (0.80, (0.66, 1.0, 0.42)),
         (1.0, (0.95, 1.0, 0.84))]

# (thickness, brightness, [(x from -1 to 1, height from 0 to 1), ...]) drawn back to front
CORDS = [
    (0.45, 0.60, [(-0.05, 0.08), (-0.50, 0.17), (-0.92, 0.33), (-0.80, 0.44), (-0.98, 0.53), (-0.84, 0.60)]),
    (0.62, 0.74, [(0.06, 0.03), (0.30, 0.12), (0.74, 0.24), (0.70, 0.40), (0.22, 0.50), (0.06, 0.62), (0.34, 0.74),
                  (0.30, 0.84)]),
    (0.40, 0.62, [(0.12, 0.10), (0.52, 0.16), (0.94, 0.36), (0.80, 0.50), (0.98, 0.62)]),
    (0.85, 0.86, [(0.00, 0.00), (-0.40, 0.11), (-0.70, 0.27), (-0.44, 0.42), (0.10, 0.52), (0.16, 0.68), (-0.22, 0.80),
                  (-0.10, 0.92), (0.16, 1.00)]),
    (0.50, 0.76, [(0.00, 0.10), (0.34, 0.22), (0.10, 0.36), (-0.42, 0.44), (-0.60, 0.58), (-0.34, 0.70),
                  (-0.46, 0.80)]),
    (0.66, 0.92, [(-0.04, 0.04), (-0.10, 0.18), (0.30, 0.29), (0.52, 0.45), (0.38, 0.57), (-0.14, 0.64), (-0.16, 0.76),
                  (0.12, 0.86)]),
    (0.42, 0.70, [(-0.20, 0.10), (-0.36, 0.24), (-0.12, 0.31), (0.02, 0.42), (-0.24, 0.54), (0.04, 0.72)]),
]


def RAMP(v):
    xs = [s[0] for s in STOPS]
    return np.stack([np.interp(v, xs, [s[1][i] for s in STOPS]) for i in range(3)], -1)


def ramp_rgb(v):
    return RAMP(np.array(v))


def _blur(im, r):
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), float) / 255


def _curve(points, n=70):
    """A smooth line through the points (Catmull-Rom)."""
    p = np.array(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    t = np.linspace(0, 1, n, endpoint=False)[:, None]
    out = [0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3)
           for a, b, c, d in zip(p, p[1:], p[2:], p[3:], strict=False)]   # sliding window: ends at the shortest
    return np.vstack(out)


def _noise(rng, size, cells):
    """Soft noise in several sizes, stretched upwards like smoke."""
    total, weight = np.zeros((size, size)), 0
    for o in range(4):
        cx, cy = cells * 2 ** o, max(2, int(cells * 2 ** o * 0.55))
        im = Image.fromarray((rng.random((cy, cx)) * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
        total += np.asarray(im, float) / 255 * 0.55 ** o
        weight += 0.55 ** o
    return total / weight


def _line(size, xy, radii, values=None):
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    for i, ((x, y), r) in enumerate(zip(xy, radii, strict=True)):   # a radius for every point
        d.ellipse([x - r, y - r, x + r, y + r], fill=int(255 if values is None else values[i]))
    return im


def flame_layer(size, cx=0.5, base=0.95, height=0.90, width=0.62, seed=7, hairs=26, ramp=None):
    """Colour and alpha of the essence. Positions are fractions of the icon."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size] / size
    h = (base - yy) / height                                      # 0 at the foot, 1 at the top
    hw = width / 2

    # smoke: a leaf shape, pushed about by noise so its edge is ragged and it thins as it rises
    wx, wy = _noise(rng, size, 5) - 0.5, _noise(rng, size, 5) - 0.5
    hh = h + 0.22 * wy
    side = (xx - cx) / hw + 1.9 * wx * np.clip(h * 1.6, 0, 1)
    leaf = 1.12 * np.sin(np.pi * np.clip((hh + 0.02) / 0.92, 0, 1) ** 0.60) ** 0.85
    smoke = np.clip((leaf - np.abs(side)) * 1.9, 0, 1) * np.clip(h * 14 + 0.2, 0, 1)
    ix = np.clip(((xx + 0.16 * wx) * size).astype(int), 0, size - 1)
    iy = np.clip(((yy + 0.10 * wy) * size).astype(int), 0, size - 1)
    curl = np.clip((_noise(rng, size, 9)[iy, ix] - 0.36) * 3.6, 0, 1)
    smoke = smoke * (0.34 + 0.66 * curl) * np.clip(1.45 - 1.05 * h, 0, 1)
    glow = np.exp(-(((xx - cx) / (hw * 0.55)) ** 2 + ((h - 0.17) / 0.17) ** 2))         # brightest near the foot
    heat = np.clip(0.12 + 0.52 * smoke + 0.40 * glow * smoke, 0, 1)
    alpha = np.clip(smoke * 1.35, 0, 1) * 0.92

    def put(points):
        c = _curve(points)
        return np.stack([(cx + c[:, 0] * hw) * size, (base - c[:, 1] * height) * size], 1), np.linspace(0, 1, len(c))

    unit = size * 0.0185 * height / 0.90
    light = np.zeros((size, size))
    # fine hairs of light, each a loose copy of one of the cords
    for i in range(hairs):
        pts = np.array(CORDS[i % len(CORDS)][2]) + rng.normal(0, 1, (len(CORDS[i % len(CORDS)][2]), 2)) * (0.17, 0.035)
        pts[:, 0] *= rng.uniform(0.5, 1.12)
        xy, u = put(pts[rng.integers(0, 2):len(pts) - rng.integers(0, 3)])
        hair = _blur(_line(size, xy, unit * 0.17 * np.sin(np.pi * u) ** 0.5 + 0.3), size * 0.0014)
        light = np.maximum(light, hair * rng.uniform(0.35, 0.8))
    heat = np.maximum(heat, light * 0.66)
    alpha = np.maximum(alpha, light * 0.8)

    # the cords, back to front: each darkens what it passes over, so they read as intertwined
    bloom = np.zeros((size, size))
    for thick, bright, pts in CORDS:
        xy, u = put(pts)
        r = unit * thick * (0.30 + 0.70 * np.sin(np.pi * np.clip(u * 0.80 + 0.14, 0, 1)) ** 1.1) * (1 - 0.62 * u ** 2.2)
        r = r * (1 + 0.16 * np.sin(u * 23 + thick * 40))
        fade = 255 * (1 - 0.50 * u ** 3)
        body = _blur(_line(size, xy, r, fade), size * 0.0030)
        gap = _blur(_line(size, xy, r * 1.9), size * 0.0045)
        core = _blur(_line(size, xy, np.maximum(r * 0.42, 0.5), fade), size * 0.0022)
        heat = heat * (1 - 0.45 * gap * np.clip(alpha, 0, 1))
        heat = heat * (1 - body) + np.clip(bright * 0.80 + 0.32 * core, 0, 1) * body
        alpha = np.maximum(alpha, body)
        bloom = np.maximum(bloom, body)
    im = Image.fromarray((np.clip(np.maximum(bloom, smoke * 0.7), 0, 1) * 255).astype(np.uint8))
    halo = np.clip(_blur(im, size * 0.030) * 0.75, 0, 1)
    heat = np.clip(heat + 0.10 * _blur(im, size * 0.010), 0, 1)
    out_a = np.maximum(alpha, halo * 0.60)
    heat = np.where(alpha < halo * 0.60, np.maximum(heat, 0.24), heat)

    # a few motes of light drifting off
    motes = np.zeros((size, size))
    for x, y, r in ((-0.98, 0.80, 0.9), (-0.72, 0.88, 0.55), (0.62, 0.93, 0.7), (1.05, 0.52, 0.55), (-1.12, 0.46, 0.6),
                    (0.98, 0.88, 0.4)):
        dot = _line(size, [((cx + x * hw) * size, (base - y * height) * size)], [unit * 0.55 * r])
        motes = np.maximum(motes, np.clip(_blur(dot, size * 0.0025) + 0.8 * _blur(dot, size * 0.010), 0, 1))
    return (ramp or RAMP)(np.maximum(heat, motes * 0.90)), np.clip(np.maximum(out_a, motes), 0, 1)


# The region wisps' colours (config.soulEdgeColours), and how the green ramp is shaped: each stop is the colour at a
# share of its strength, mixed towards white, so every wisp has the same dark edge, body and bright core.
REGIONS = {"Gold": (1.0, 0.7, 0.05), "Blue": (0.1, 0.3, 1.0), "Orange": (1.0, 0.4, 0.0),
           "Purple": (0.6, 0.1, 1.0), "Red": (1.0, 0.05, 0.05)}
SHAPE = [(0.0, 0.15, 0.0), (0.30, 0.50, 0.0), (0.56, 0.95, 0.08), (0.80, 1.0, 0.42), (1.0, 1.0, 0.84)]


def ramp_for(colour):
    c = np.array(colour)
    stops = [(x, tuple(c * k * (1 - w) + w)) for x, k, w in SHAPE]
    xs = [s[0] for s in stops]
    return lambda v: np.stack([np.interp(v, xs, [s[1][i] for s in stops]) for i in range(3)], -1)


def save(rgb, a, path):
    im = Image.fromarray((np.concatenate([rgb, a[..., None]], 2) * 255).round().astype(np.uint8), "RGBA")
    im.convert("RGBa").resize((256, 256), Image.LANCZOS).convert("RGBA").save(path)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    save(*flame_layer(1024), os.path.join(out, "T_Icon_Wraith_Ember.png"))
    for name, colour in REGIONS.items():
        save(*flame_layer(1024, ramp=ramp_for(colour)), os.path.join(out, f"T_Icon_Wisp_{name}.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
