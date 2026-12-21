"""Wraith Ember item icon: a soul as a wisp of flame, drawn in code (original art).

Neal, 2026-12-20: the first ember (a glass orb) felt like an object; it should be wispy and glowing. So there is no
solid shape here: many thin strands of light rise from a round, bright base, sway and split into tips, with loose
threads curling up out of them and sparks drifting off. Strands are added together, so they burn white where they cross.

Usage: python art/items/soul_wisp.py [out_dir]
Writes T_Icon_Wraith_Ember.png.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

# Green, chosen by Neal 2026-12-21. Dark edge -> body -> bright -> core.
STOPS = [(0.0, (0.0, 0.14, 0.05)), (0.30, (0.03, 0.47, 0.13)), (0.56, (0.18, 0.90, 0.24)), (0.80, (0.66, 1.0, 0.42)), (1.0, (0.95, 1.0, 0.84))]


def RAMP(v):
    stops = STOPS
    xs = [s[0] for s in stops]
    return np.stack([np.interp(v, xs, [s[1][i] for s in stops]) for i in range(3)], -1)


def ramp_rgb(v):
    return RAMP(np.array(v))


def _blur(im, r):
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), float) / 255


def flame_layer(size, cx=0.5, base=0.92, height=0.84, width=0.52, seed=3, strands=95, threads=3):
    """Colour and alpha of a wisp. Positions are fractions of the icon."""
    rng = np.random.default_rng(seed)
    total, body = np.zeros((size, size)), np.zeros((size, size))
    n = 90

    def outline(t):     # half width of the wisp at height t: a round belly drawn up into a tip
        low = np.sqrt(np.clip(1 - ((t - 0.27) / 0.27) ** 2, 0, 1))
        high = np.clip(1 - (t - 0.27) / 0.73, 0, 1) ** 0.85
        return np.where(t < 0.27, low, high)

    def path(s, end, flick, wob):
        t = np.linspace(0, end, n)
        u = t / end
        x = cx + s * width * 0.5 * outline(t) + 0.085 * height * np.sin(t * 6.0 + 0.4) * t ** 0.7
        x = x + flick * width * np.clip(u - 0.45, 0, 1) ** 1.8 + wob * width * np.sin(u * 7 + s * 5) * u
        return x, base - height * t, u

    # soft body first, then many thin strands of light over it
    tongues = ((-0.72, 0.62, -0.42), (-0.38, 0.82, -0.20), (0.0, 1.0, 0.10), (0.36, 0.76, 0.34), (0.74, 0.54, 0.46))
    for s0, end, flick in tongues:
        im = Image.new("L", (size, size), 0)
        d = ImageDraw.Draw(im)
        xl, yl, u = path(s0 - 0.36, end, flick, 0)
        xr, _, _ = path(s0 + 0.36, end, flick, 0)
        mid, close = (xl + xr) / 2, np.clip((1 - u) * 1.7, 0, 1) ** 0.8      # each tongue closes to a point
        xl, xr = mid + (xl - mid) * close, mid + (xr - mid) * close
        d.polygon([(a * size, b * size) for a, b in zip(xl, yl)] + [(a * size, b * size) for a, b in zip(xr[::-1], yl[::-1])], fill=255)
        body = np.maximum(body, _blur(im, size * 0.012))
    for i in range(strands):
        s0, end, flick = tongues[i % len(tongues)]
        x, y, u = path(s0 + rng.uniform(-0.34, 0.34), end * rng.uniform(0.70, 1.03), flick * rng.uniform(0.7, 1.25), rng.uniform(-0.03, 0.03))
        w = size * rng.uniform(0.004, 0.015) * (height / 0.74)
        im = Image.new("L", (size, size), 0)
        d = ImageDraw.Draw(im)
        first = rng.integers(0, n // 3)
        for a in range(first, n - 1):
            v = (a - first) / (n - first)
            r = max(0.5, w * np.sin(np.pi * v) ** 0.8)
            for f in (0, 0.5):
                px, py = (x[a] * (1 - f) + x[a + 1] * f) * size, (y[a] * (1 - f) + y[a + 1] * f) * size
                d.ellipse([px - r, py - r, px + r, py + r], fill=int(255 * (1 - 0.35 * u[a])))
        total += _blur(im, size * 0.0025) * rng.uniform(0.18, 0.60)
    # loose threads of light, winding round each other as they climb out of the flame
    loose = np.zeros((size, size))
    for i in range(threads):
        # each has its own start, reach, sway and lean, so they never form a pattern
        lean, turns, reach, amp, phase = ((0.05, 7.2, 1.04, 0.15, 0.2), (-0.30, 5.1, 0.90, 0.13, 2.4), (0.34, 5.9, 0.84, 0.12, 4.4))[i % 3]
        t = np.linspace(0.34, reach, 260)
        u = (t - 0.34) / (reach - 0.34)
        x = cx + width * (0.05 + lean * u ** 1.3 + amp * np.sin(u ** 0.85 * turns + phase) * (0.45 + 0.75 * u) + 0.03 * np.sin(u * 17 + i))
        y = base - height * t + 0.03 * height * np.sin(u * 9 + i * 2)
        im = Image.new("L", (size, size), 0)
        d = ImageDraw.Draw(im)
        for a in range(259):
            r = size * 0.0062 * (1 - 0.75 * u[a])
            d.ellipse([x[a] * size - r, y[a] * size - r, x[a] * size + r, y[a] * size + r], fill=int(255 * (1 - 0.45 * u[a])))
        loose = np.maximum(loose, np.clip(_blur(im, size * 0.0018) + 0.7 * _blur(im, size * 0.009), 0, 1))
    yy, xx = np.mgrid[0:size, 0:size] / size
    core = np.exp(-(((xx - cx) / (width * 0.27)) ** 2 + ((yy - (base - height * 0.25)) / (height * 0.24)) ** 2))
    heat = np.clip(0.20 * body + 0.62 * total + 0.38 * core * body, 0, 1)
    alpha0 = np.clip(np.maximum(body * (0.50 + 0.5 * np.clip(total, 0, 1)), total * 1.6), 0, 1)
    halo = np.asarray(Image.fromarray((np.clip(body, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(size * 0.045)), float) / 255
    alpha = np.maximum(alpha0, halo * 0.50)
    # sparks
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    for _ in range(11):
        a = rng.uniform(0.1, 0.95)
        x = (cx + rng.choice([-1, 1]) * width * rng.uniform(0.34, 0.66)) * size
        y = (base - height * a) * size
        r = size * rng.uniform(0.004, 0.011)
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    dots = np.clip(_blur(im, size * 0.0022) + 0.9 * _blur(im, size * 0.010), 0, 1)
    heat = np.maximum(np.maximum(heat, dots * 0.92), loose * 0.78)
    alpha = np.maximum(np.maximum(alpha, dots), loose * 0.95)
    return RAMP(heat), alpha


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    rgb, a = flame_layer(1024)
    im = Image.fromarray((np.concatenate([rgb, a[..., None]], 2) * 255).round().astype(np.uint8), "RGBA")
    im.convert("RGBa").resize((256, 256), Image.LANCZOS).convert("RGBA").save(os.path.join(out, "T_Icon_Wraith_Ember.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
