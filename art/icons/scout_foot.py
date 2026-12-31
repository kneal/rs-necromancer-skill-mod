"""Scout's spell icon: the trailing foot of a running skeleton, pushing off, with speed streaks (original art).

Neal, 2026-12-21: a running skeleton foot ("the back left foot" of his reference photo), "with streaks coming off
it like it's moving", built from "the bone designs ... we did early": the item icons' modelled bones
(art/items/skull_icons.py: signed-distance shapes, ray marched, knobbly ends, dark pits, crisp highlights).
Its shape helpers and noise are reused from there; the lighting is the same, the scene is new.

Usage: python art/icons/scout_foot.py [out_dir] [size]      (needs numpy and Pillow; size 256 is a quick draft)
Writes T_Skill_Necromancy_Scout.png, 292x292, in steel (Neal chose it over the items' tan bone, 2026-12-21;
FINISH["bone"] still renders that).
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "items"))
from skull_icons import capsule, chunked, cut, ellipsoid, join, noise  # noqa: E402

SIZE = 292
SPAN = 1.15


def at(x, y, z=0.0):
    """Design units (200 x 200, y down, as in necromancy_spell_icons.py) to model space."""
    return np.array([(x - 100) / 100 * SPAN, -(y - 100) / 100 * SPAN, z], np.float32)


def bone(p, a, b, r, knob=1.2):
    """A long bone like the item icons' crossbones: a shaft thinner in the middle, two knuckles at each end."""
    ax = (b - a) / np.linalg.norm(b - a)
    side = np.array([-ax[1], ax[0], 0], np.float32)
    mid = (a + b) / 2
    d = join(capsule(p, a, mid, r, r * 0.68), capsule(p, mid, b, r * 0.68, r), r * 0.4)
    for end, sgn in ((a, -1), (b, 1)):
        for k in (1, -1):
            c = end + side * k * r * 0.78 + ax * sgn * r * 0.35 + np.array([0, 0, 0.2 * r * k], np.float32)
            rr = r * knob * (1.0 if k == 1 else 0.88)
            d = join(d, ellipsoid(p, c, (rr, rr, rr)), r * 0.45)
    return d


# Neal, 2026-12-21, on his VectorStock reference: the foot "has depth and isn't just a straight bone". Its back foot,
# close up: a big rounded heel at the back, the shin coming in on top (and running off the icon), a broad wedge
# stepping down underneath where the lower bones show, one taper down to the toe. (start, end, radius, depth, knob)
LONG = [
    ((128, 66), (192, 18), 0.050, -0.12, 1.4),    # fibula, behind
    ((116, 58), (184, 4), 0.100, 0.0, 1.25),      # tibia, its knee end inside the frame
]


def foot(p):
    d = None
    for (a, b, r, z, kn) in LONG:
        e = bone(p, at(*a, z), at(*b, z), r, knob=kn)
        d = e if d is None else np.minimum(d, e)
    heel = ellipsoid(p, at(80, 54), (0.23, 0.19, 0.18))
    talus = ellipsoid(p, at(112, 62), (0.15, 0.12, 0.14))
    body = capsule(p, at(90, 70), at(104, 150), 0.21, 0.10)
    tip = capsule(p, at(104, 150), at(114, 194), 0.11, 0.032)
    top = join(join(join(heel, talus, 0.06), body, 0.12), tip, 0.06)
    under = capsule(p, at(80, 94, -0.06), at(96, 158, -0.05), 0.15, 0.06)          # the lower bones, stepping out
    q = p + 0.04 * (np.stack([noise(p + 9, 8), noise(p + 19, 8), noise(p + 29, 8)], 1) - 0.5)
    top = cut(top, ellipsoid(q, at(64, 100, 0.04), (0.09, 0.06, 0.30)), 0.02)       # a notch under the heel
    top = cut(top, ellipsoid(q, at(82, 136, 0.04), (0.07, 0.05, 0.30)), 0.02)       # a step further down
    sole = join(top, under, 0.015)
    for a, b in (((92, 82, 0.20), (120, 96, 0.13)), ((98, 120, 0.15), (112, 150, 0.09))):   # seams on top
        sole = cut(sole, capsule(q, at(*a), at(*b), 0.008, 0.006), 0.006)
    d = np.minimum(d, sole)
    c = at(160, 20, 0.09)                                                        # a split in the shin
    d = cut(d, capsule(q, c, c + np.array([0.10, -0.03, 0.0], np.float32), 0.012, 0.005), 0.01)
    return d


def scene(p):
    rough = 0.026 * (noise(p, 5) - 0.5) + 0.014 * (noise(p, 13) - 0.5)
    pits = np.maximum(noise(p + 50, 15) - 0.80, 0) * 0.04
    return foot(p) + rough + pits


def render(size):
    """The item icons' lighting (skull_icons.render) on this scene. Returns grey shading (0..1) and coverage."""
    u = (np.arange(size) + 0.5) / size * 2 - 1
    X, Y = np.meshgrid(u * 1.22, -u * 1.22)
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
    stain = np.clip((noise(p, 3.2) * 0.6 + noise(p, 9) * 0.4 - 0.40) * 2.6, 0, 1)
    fleck = np.clip((noise(p + 70, 22) - 0.80) * 5, 0, 1)
    glint = np.clip((noise(p + 40, 11) - 0.35) * 2.2, 0, 1)
    out = {"light": 0.24 + 0.98 * diff + 0.13 * rim, "ao": 0.16 + 0.84 * ao ** 1.3, "stain": stain, "fleck": fleck,
           "spec": spec * 0.62 * glint}
    return out, hit.reshape(size, size)


FINISH = {
    # the item icons' warm tan bone
    "bone": (np.array([0.93, 0.75, 0.63]), np.array([0.64, 0.47, 0.37]), np.array([1.0, 0.94, 0.86])),
    # steel, to sit with the other spell icons
    "steel": (np.array([0.80, 0.79, 0.82]), np.array([0.52, 0.50, 0.55]), np.array([1.0, 1.0, 1.0])),
}


def colour(sh, hit, finish, size):
    hi, lo, glow = FINISH[finish]
    base = hi * (1 - sh["stain"][:, None]) + lo * sh["stain"][:, None]
    base = base * (1 - 0.45 * sh["fleck"][:, None])
    col = base * sh["light"][:, None] * sh["ao"][:, None] + sh["spec"][:, None] * glow
    img = np.zeros((size * size, 4))
    img[hit.ravel(), :3] = np.clip(col, 0, 1)
    img[hit.ravel(), 3] = 1
    return img.reshape(size, size, 4)


def streaks(size, rgb):
    """Speed streaks trailing behind the heel and the shin, flat, in the bone's own mid tone."""
    k = size / 200
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    for x1, x2, y, w in ((0, 36, 44, 9), (4, 42, 82, 10), (10, 52, 124, 8), (30, 76, 164, 7)):
        d.polygon([(x1 * k, y * k), (x2 * k, (y - w / 2) * k), ((x2 + w * 0.4) * k, y * k), (x2 * k, (y + w / 2) * k)],
                  fill=255)
    a = np.asarray(m, float) / 255
    out = np.zeros((size, size, 4))
    out[..., :3] = rgb
    out[..., 3] = a
    return out


def compose(foot_img, streak_img):
    a1, a2 = foot_img[..., 3:], streak_img[..., 3:]
    a = a1 + a2 * (1 - a1)
    rgb = (foot_img[..., :3] * a1 + streak_img[..., :3] * a2 * (1 - a1)) / np.maximum(a, 1e-6)
    return np.concatenate([rgb, a], 2)


FILL = 0.72      # longest side, as a share of the square: the game's spell icons' (see necromancy_spell_icons.PAD)


def finish_icon(img, size):
    """Fit the drawing to FILL of a 292 square, centred, and add the soft drop shadow the other icons have."""
    big = Image.fromarray((np.clip(img, 0, 1) * 255).round().astype(np.uint8), "RGBA")
    big = big.crop(big.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox())
    k = SIZE * FILL / max(big.size)
    fit = (max(1, round(big.width * k)), max(1, round(big.height * k)))
    small = big.convert("RGBa").resize(fit, Image.LANCZOS).convert("RGBA")
    im = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    im.alpha_composite(small, ((SIZE - small.width) // 2, (SIZE - small.height) // 2))
    shadow = Image.new("L", (SIZE, SIZE), 0)
    shadow.paste(im.getchannel("A"), (4, 6))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3)).point(lambda v: int(v * 0.6))
    out = Image.new("RGBA", (SIZE, SIZE), (10, 8, 8, 0))
    out.putalpha(shadow)
    out.alpha_composite(im)
    return out


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    size = int(sys.argv[2]) if len(sys.argv) > 2 else 584
    os.makedirs(out, exist_ok=True)
    sh, hit = render(size)
    for finish, name in (("steel", "T_Skill_Necromancy_Scout.png"),):        # Neal chose steel over tan bone
        f = colour(sh, hit, finish, size)
        mid = FINISH[finish][0] * 0.72
        finish_icon(compose(f, streaks(size, mid)), size).save(os.path.join(out, name))
    print("wrote", out)


if __name__ == "__main__":
    main()
