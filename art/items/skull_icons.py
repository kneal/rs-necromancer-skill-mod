"""Skull item icons, modelled and lit in code (original art).

A cracked, broken skull over crossbones. Neal, 2026-12-20: the bone should look like the game's own bones, so
this is a small 3D model (signed distance shapes, ray marched) with their kind of finish: chunky knobbly ends,
warm tan bone, dark pits and cracks, small crisp highlights, hardly any outline. The style is matched by eye;
no game art is used. One generic skull serves every monster. The Soulbearer skull is the same skull with a
soul wisp burning inside it (soul_wisp.py's colours).

Usage: python art/items/skull_icons.py [out_dir] [size]     (needs numpy and Pillow; size 256 is a quick draft)
Writes T_Icon_Skull.png and T_Icon_Soulbound_Skull.png.
"""
import os
import sys
from itertools import pairwise

import numpy as np
from PIL import Image, ImageFilter

from soul_wisp import RAMP, flame_layer, ramp_rgb

RNG = np.random.default_rng(8)
GRID = RNG.random((32, 32, 32)).astype(np.float32)


def noise(p, f):
    q = p * f + 100.0
    i = np.floor(q).astype(np.int32)
    t = (q - i).astype(np.float32)
    t = t * t * (3 - 2 * t)
    i &= 31
    j = (i + 1) & 31
    x0, y0, z0, x1, y1, z1 = i[:, 0], i[:, 1], i[:, 2], j[:, 0], j[:, 1], j[:, 2]
    tx, ty, tz = t[:, 0], t[:, 1], t[:, 2]
    a = GRID[x0, y0, z0] * (1 - tx) + GRID[x1, y0, z0] * tx
    b = GRID[x0, y1, z0] * (1 - tx) + GRID[x1, y1, z0] * tx
    c = GRID[x0, y0, z1] * (1 - tx) + GRID[x1, y0, z1] * tx
    d = GRID[x0, y1, z1] * (1 - tx) + GRID[x1, y1, z1] * tx
    return (a * (1 - ty) + b * ty) * (1 - tz) + (c * (1 - ty) + d * ty) * tz


def ellipsoid(p, c, r):
    r = np.asarray(r, np.float32)
    q = (p - np.asarray(c, np.float32)) / r
    k = np.linalg.norm(q, axis=1)
    return (k - 1) * r.min() if r.min() == r.max() else k * (k - 1) / np.maximum(np.linalg.norm(q / r, axis=1), 1e-4)


def capsule(p, a, b, ra, rb=None):
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    rb = ra if rb is None else rb
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)


def join(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def cut(a, b, k):
    return -join(-a, b, k)


def rot(ax, ay, az):
    cx, sx, cy, sy, cz, sz = np.cos(ax), np.sin(ax), np.cos(ay), np.sin(ay), np.cos(az), np.sin(az)
    return (np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
            @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])).astype(np.float32)


SKULL_ROT = rot(0.10, -0.42, -0.06)
SKULL_AT = np.array([0.0, 0.24, 0.25], np.float32)


def mirror(p):
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    return q


def cavity(p):
    """Inside the skull: the hollow cranium and the eye sockets. Negative inside."""
    m = mirror(p)
    d = np.minimum(ellipsoid(p, (0, 0.23, -0.10), (0.51, 0.46, 0.60)),
                   ellipsoid(m, (0.205, -0.045, 0.56), (0.152, 0.140, 0.33)))
    return np.minimum(d, capsule(m, (0.014, -0.19, 0.62), (0.052, -0.285, 0.56), 0.034, 0.048) + 0.0)


# Cracks, drawn on the front of the skull (x, y): from the broken crown, down the brow, over a cheekbone
CRACKS = (((0.22, 0.60), (0.10, 0.50), (0.12, 0.40), (0.00, 0.32), (0.03, 0.22), (-0.04, 0.14)),
          ((0.12, 0.40), (0.22, 0.34), (0.20, 0.24)),
          ((-0.20, 0.72), (-0.26, 0.58), (-0.20, 0.48), (-0.30, 0.38), (-0.27, 0.26), (-0.38, 0.18)),
          ((-0.20, 0.48), (-0.10, 0.44)),
          ((0.46, 0.44), (0.42, 0.30), (0.47, 0.18)),
          ((-0.26, -0.18), (-0.33, -0.24), (-0.30, -0.32)))


def cracks(p):
    """Distance to the nearest crack, less its width. Only on the front of the skull."""
    q = p + 0.05 * (np.stack([noise(p + 3, 12), noise(p + 13, 12), noise(p + 31, 12)], 1) - 0.5)
    q[:, 2] = 0
    d = np.full(len(p), 9.0, np.float32)
    for line in CRACKS:
        for i, (a, b) in enumerate(pairwise(line)):
            w0, w1 = 0.013 * (1 - i / len(line)), 0.013 * (1 - (i + 1) / len(line))
            d = np.minimum(d, capsule(q, (*a, 0), (*b, 0), w0, w1))
    return np.where(p[:, 2] > 0.0, d, 9.0)


def skull(w):
    p = (w - SKULL_AT) @ SKULL_ROT
    m = mirror(p)
    d = ellipsoid(p, (0, 0.24, -0.12), (0.60, 0.55, 0.70))
    d = join(d, ellipsoid(p, (0, -0.10, 0.24), (0.41, 0.38, 0.34)), 0.12)
    d = join(d, capsule(m, (0.07, 0.10, 0.60), (0.36, 0.13, 0.42), 0.085, 0.075), 0.07)      # brow
    d = join(d, ellipsoid(m, (0.40, -0.20, 0.30), (0.15, 0.11, 0.17)), 0.09)                   # cheekbone
    d = join(d, capsule(m, (0.45, -0.18, 0.22), (0.56, -0.08, -0.20), 0.055), 0.05)           # arch
    d = join(d, ellipsoid(p, (0, -0.42, 0.34), (0.25, 0.20, 0.23)), 0.10)                      # upper jaw
    d = join(d, capsule(p, (0, 0.02, 0.60), (0, -0.12, 0.66), 0.05, 0.04), 0.05)               # nose bridge
    d = cut(d, cavity(p), 0.03)                                                          # hollow, with sockets and nose
    d = cut(d, ellipsoid(m, (0.70, 0.02, 0.20), (0.11, 0.20, 0.22)), 0.06)                     # temples
    d = cut(d, ellipsoid(m, (0.34, -0.42, 0.44), (0.10, 0.13, 0.14)), 0.07)                    # below the cheeks
    # teeth: the second on one side and the third on the other are missing, one is snapped
    for i, ang in enumerate(np.linspace(-1.05, 1.05, 8)):
        if i in (2, 5):
            continue
        x, z = 0.215 * np.sin(ang), 0.33 + 0.215 * np.cos(ang)
        d = join(d, capsule(p, (x, -0.53, z), (x * 0.97, -0.61 if i == 4 else -0.69, z), 0.043, 0.034), 0.018)
    # a chunk broken out of the crown, jagged, with the hollow inside showing
    q = p + 0.20 * (np.stack([noise(p, 7), noise(p + 9, 7), noise(p + 21, 7)], 1) - 0.5)
    hole = ellipsoid(q, (0.36, 0.66, 0.34), (0.24, 0.24, 0.30))
    d = cut(d, hole, 0.012)
    d = d + 0.020 * np.clip(1 - cracks(p) / 0.012, 0, 1)
    return d


BONES = (((-0.86, -0.02, -0.42), (0.80, -0.84, -0.22)), ((0.86, -0.02, -0.50), (-0.80, -0.84, -0.30)))


def crossbones(p):
    out = None
    for a, b in BONES:
        a, b = np.array(a, np.float32), np.array(b, np.float32)
        ax = (b - a) / np.linalg.norm(b - a)
        side = np.array([-ax[1], ax[0], 0], np.float32)
        mid = (a + b) / 2
        d = join(capsule(p, a, mid, 0.125, 0.085), capsule(p, mid, b, 0.085, 0.125), 0.05)
        for end, s in ((a, -1), (b, 1)):
            for k, r in ((1, 0.135), (-1, 0.118)):
                knob = end + side * k * 0.105 + ax * s * 0.05 + np.array([0, 0, 0.03 * k])
                d = join(d, ellipsoid(p, knob, (r, r, r)), 0.06)
        q = p + 0.10 * (np.stack([noise(p + 5, 6), noise(p + 15, 6), noise(p + 25, 6)], 1) - 0.5)
        for t in (0.17, 0.86):      # splits in the shaft
            c = a + (b - a) * t
            d = cut(d, capsule(q, c + [0, 0, 0.12], c + ax * 0.17 + [0.02, 0.03, 0.10], 0.014, 0.006), 0.012)
        out = d if out is None else np.minimum(out, d)
    return out


def scene(p):
    a, b = skull(p), crossbones(p)
    rough = 0.030 * (noise(p, 5) - 0.5) + 0.016 * (noise(p, 13) - 0.5)
    pits = np.maximum(noise(p + 50, 15) - 0.80, 0) * 0.045
    return np.minimum(a, b) + rough + pits


def chunked(fn, p, n=60000):
    return np.concatenate([fn(p[i:i + n]) for i in range(0, len(p), n)]) if len(p) else np.zeros(0, np.float32)


def render(size, span=1.22, up=0.06):
    """Returns colour (0..1), coverage, how far inside the skull each point is (0..1), and positions."""
    u = (np.arange(size) + 0.5) / size * 2 - 1
    X, Y = np.meshgrid(u * span, -u * span - up)
    o = np.stack([X.ravel(), Y.ravel(), np.full(size * size, 1.7)], 1).astype(np.float32)
    ray = np.array([0, 0, -1], np.float32)
    t = np.zeros(len(o), np.float32)
    live = np.arange(len(o))
    hit = np.zeros(len(o), bool)
    for _ in range(90):
        d = chunked(scene, o[live] + ray * t[live, None])
        t[live] += d * 0.75
        done = d < 0.0025
        hit[live[done]] = True
        live = live[~done & (t[live] < 3.2)]
        if not len(live):
            break
    p = o[hit] + ray * t[hit, None]
    e = 0.006
    axes = np.eye(3, dtype=np.float32)
    n = np.stack([chunked(scene, p + axes[i] * e) - chunked(scene, p - axes[i] * e) for i in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    ao = np.ones(len(p), np.float32)
    for h, w in ((0.03, 5.0), (0.08, 2.6), (0.18, 1.5)):
        ao -= w * np.maximum(h - chunked(scene, p + n * h), 0) * 0.55
    ao = np.clip(ao, 0, 1)
    key = np.array([-0.50, 0.72, 0.62])
    key /= np.linalg.norm(key)
    shadow = np.ones(len(p), np.float32)
    for h in (0.06, 0.12, 0.20, 0.32, 0.48):
        reach = chunked(scene, p + n * 0.02 + key.astype(np.float32) * h)
        shadow = np.minimum(shadow, np.clip(reach / (h * 0.30), 0, 1))
    diff = np.clip(n @ key, 0, 1) * (0.25 + 0.75 * shadow)
    half = key + [0, 0, 1]
    half /= np.linalg.norm(half)
    spec = np.clip(n @ half, 0, 1) ** 38 * shadow
    rim = np.clip(n @ np.array([0.75, -0.1, 0.25]), 0, 1) ** 2

    # warm tan bone, browner where stained, nearly black-brown in the pits
    stain = np.clip((noise(p, 3.2) * 0.6 + noise(p, 9) * 0.4 - 0.40) * 2.6, 0, 1)[:, None]
    bone = np.array([0.93, 0.75, 0.63]) * (1 - stain) + np.array([0.64, 0.47, 0.37]) * stain
    fleck = np.clip((noise(p + 70, 22) - 0.80) * 5, 0, 1)[:, None]
    bone = bone * (1 - 0.45 * fleck)
    light = (0.24 + 0.98 * diff + 0.13 * rim)[:, None] * np.array([1.03, 1.0, 0.95])
    col = bone * light * (0.16 + 0.84 * ao[:, None] ** 1.3)
    glint = np.clip((noise(p + 40, 11) - 0.35) * 2.2, 0, 1)
    # deep inside the skull hardly any light gets in
    inside = np.clip(-cavity((p - SKULL_AT) @ SKULL_ROT ) * 14 + 0.95, 0, 1)
    col *= (1 - 0.93 * inside)[:, None]
    split = np.clip(1 - cracks((p - SKULL_AT) @ SKULL_ROT) / 0.014, 0, 1)
    col *= (1 - 0.80 * split)[:, None]
    col += (spec * 0.62 * (1 - inside) * glint)[:, None] * np.array([1.0, 0.94, 0.86])
    img = np.zeros((size * size, 3))
    img[hit] = np.clip(col, 0, 1)
    pos = np.full((size * size, 3), np.nan)
    pos[hit] = p
    insidemap = np.zeros(size * size)
    insidemap[hit] = inside
    return (img.reshape(size, size, 3), hit.reshape(size, size), insidemap.reshape(size, size),
            pos.reshape(size, size, 3))


def blur(a, r):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im, float) / 255


def over(base, rgb, a):
    """Lay a colour over a straight-alpha image."""
    a = a[..., None]
    out_a = a + base[..., 3:] * (1 - a)
    rgb_out = (rgb * a + base[..., :3] * base[..., 3:] * (1 - a)) / np.maximum(out_a, 1e-6)
    return np.concatenate([rgb_out, out_a], 2)


def save(img, path):
    im = Image.fromarray((np.clip(img, 0, 1) * 255).round().astype(np.uint8), "RGBA")
    im = im.convert("RGBa").resize((256, 256), Image.LANCZOS).convert("RGBA")
    im.save(path)
    return im


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    size = int(sys.argv[2]) if len(sys.argv) > 2 else 768
    os.makedirs(out, exist_ok=True)
    k = size / 256
    col, hit, inside, pos = render(size)
    cover = hit.astype(float)
    edge = np.clip(blur(cover, 2.0 * k) * 1.5, 0, 1)          # the game's soft, thin dark edge

    base = np.zeros((size, size, 4))
    base = over(base, np.array([0.13, 0.08, 0.05]), edge * 0.85)
    plain = over(base, col, cover)
    save(plain, os.path.join(out, "T_Icon_Skull.png"))

    # Soulbearer: the wisp burns inside. Its light comes out of the holes in the skull and rises behind it.
    # Drawn a little smaller and lower, to leave room for the flame.
    col, hit, inside, pos = render(size, 1.36, -0.14)
    cover = hit.astype(float)
    edge = np.clip(blur(cover, 2.0 * k) * 1.5, 0, 1)
    local = (np.nan_to_num(pos, nan=9.0).reshape(-1, 3) - SKULL_AT) @ SKULL_ROT
    m, y, z = np.abs(local[:, 0]), local[:, 1], local[:, 2]
    eye = np.exp(-(((m - 0.205) / 0.125) ** 2 + ((y + 0.045) / 0.115) ** 2) ** 1.5) * (z > 0.0)
    nose = 0.62 * np.exp(-((m - 0.03) ** 2 + (y + 0.24) ** 2) / 0.07 ** 2) * (z > 0.3)
    crown = 0.80 * np.exp(-((local[:, 0] - 0.33) ** 2 + (y - 0.50) ** 2) / 0.30 ** 2)
    split = 0.70 * np.clip(1 - chunked(cracks, local.astype(np.float32)) / 0.022, 0, 1) * (z > 0.05)
    inner = np.maximum(np.maximum(np.maximum(eye, crown), nose).reshape(size, size) * np.clip(inside * 1.4, 0, 1),
                       split.reshape(size, size) * cover)
    spill = np.clip(blur(inner, 8 * k) * 1.5, 0, 1) * cover * (1 - inner)
    fire, fire_a = flame_layer(size, cx=0.50, base=0.74, height=0.76, width=0.80)
    img = np.zeros((size, size, 4))
    img = over(img, ramp_rgb(0.36), np.clip(blur(cover, 13 * k) * 0.80, 0, 1) * 0.60)
    img = over(img, fire, fire_a)
    img = over(img, np.array([0.10, 0.05, 0.05]), edge * 0.75 * np.clip(1 - fire_a * 0.6, 0, 1))
    img = over(img, col * 0.90, cover)
    img[..., :3] = np.clip(img[..., :3] + (spill * 0.75)[..., None] * ramp_rgb(0.50), 0, 1)
    img = over(img, RAMP(np.clip(inner, 0, 1) ** 0.85), np.clip(inner * 1.8, 0, 1))
    save(img, os.path.join(out, "T_Icon_Soulbound_Skull.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
