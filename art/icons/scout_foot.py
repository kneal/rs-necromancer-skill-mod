"""Scout's spell icon: the trailing foot of a running skeleton, pushing off, with speed streaks (original art).

Neal, 2026-12-21: a running skeleton foot ("the back left foot" of his reference photo), "with streaks coming off
it like it's moving", built from "the bone designs ... we did early": the item icons' modelled bones
(art/items/skull_icons.py: signed-distance shapes, ray marched, knobbly ends, dark pits, crisp highlights).
Its shape helpers and noise are reused from there; the lighting is the same, the scene is new.

Usage: python art/icons/scout_foot.py [out_dir] [size]      (needs numpy and Pillow; size 256 is a quick draft)
Writes T_Skill_Necromancy_Scout.png (steel, like the other spell icons) and T_Skill_Necromancy_Scout_bone.png
(the items' tan bone), 292x292.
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


# (start, end, radius, depth, knob): back to front. Proportions from Neal's references (2026-12-21, three running
# skeletons): the foot is long and slender, about a third of the shin; the heel is only a small knob behind the ankle.
LONG = [
    ((160, 16), (86, 116), 0.030, -0.08, 1.3),    # fibula, the thin shin bone, behind
    ((150, 8), (78, 108), 0.058, 0.0, 1.3),       # tibia
]


def foot(p):
    d = None
    for (a, b, r, z, kn) in LONG:
        e = bone(p, at(*a, z), at(*b, z), r, knob=kn)
        d = e if d is None else np.minimum(d, e)
    # Neal, 2026-12-21: "a full connected foot", as in his VectorStock reference: one solid tapering shape from a
    # heel bump behind the ankle down to the toes, the bones showing only as shallow grooves.
    talus = ellipsoid(p, at(80, 118), (0.085, 0.070, 0.080))
    heel = ellipsoid(p, at(64, 126), (0.068, 0.058, 0.066))
    arch = capsule(p, at(78, 128), at(104, 158), 0.098, 0.074)
    front = capsule(p, at(104, 158), at(124, 182), 0.074, 0.046)
    toes = capsule(p, at(124, 182), at(132, 194), 0.046, 0.026)
    sole = join(join(join(join(talus, heel, 0.045), arch, 0.05), front, 0.04), toes, 0.03)
    q = p + 0.04 * (np.stack([noise(p + 9, 8), noise(p + 19, 8), noise(p + 29, 8)], 1) - 0.5)
    for off in (-0.028, 0.0, 0.028):                                             # grooves between the foot's bones
        o = np.array([-0.55 * off, -0.8 * off, 0.0], np.float32)
        o = np.array([-0.75 * off * 1.6, 0.55 * off * 1.6, 0.0], np.float32)
        sole = cut(sole, capsule(q, at(96, 146, 0.085) + o, at(128, 190, 0.04) + o, 0.006, 0.004), 0.006)
    sole = cut(sole, capsule(q, at(112, 180, 0.07), at(128, 172, 0.06), 0.006, 0.006), 0.006)   # where the toes bend
    sole = cut(sole, capsule(q, at(90, 122, 0.085), at(84, 138, 0.075), 0.007, 0.007), 0.006)  # ankle seam
    d = np.minimum(d, sole)
    c = at(118, 52, 0.06)                                                        # a split in the shin
    d = cut(d, capsule(q, c, c + np.array([0.08, -0.02, 0.0], np.float32), 0.010, 0.004), 0.008)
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
    n = np.stack([chunked(scene, p + np.eye(3, dtype=np.float32)[i] * e) - chunked(scene, p - np.eye(3, dtype=np.float32)[i] * e)
                  for i in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    ao = np.ones(len(p), np.float32)
    for h, w in ((0.03, 5.0), (0.08, 2.6), (0.18, 1.5)):
        ao -= w * np.maximum(h - chunked(scene, p + n * h), 0) * 0.55
    ao = np.clip(ao, 0, 1)
    key = np.array([-0.50, 0.72, 0.62]); key /= np.linalg.norm(key)
    shadow = np.ones(len(p), np.float32)
    for h in (0.06, 0.12, 0.20, 0.32, 0.48):
        shadow = np.minimum(shadow, np.clip(chunked(scene, p + n * 0.02 + key.astype(np.float32) * h) / (h * 0.30), 0, 1))
    diff = np.clip(n @ key, 0, 1) * (0.25 + 0.75 * shadow)
    half = key + [0, 0, 1]; half /= np.linalg.norm(half)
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
    for x1, x2, y, w in ((40, 100, 52, 7), (18, 66, 86, 8), (0, 44, 122, 9), (30, 80, 150, 6)):
        d.polygon([(x1 * k, y * k), (x2 * k, (y - w / 2) * k), ((x2 + w * 0.4) * k, y * k), (x2 * k, (y + w / 2) * k)], fill=255)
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


def finish_icon(img, size):
    """Downsample to 292 and add the soft drop shadow the other icons have."""
    im = Image.fromarray((np.clip(img, 0, 1) * 255).round().astype(np.uint8), "RGBA")
    im = im.convert("RGBa").resize((SIZE, SIZE), Image.LANCZOS).convert("RGBA")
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
    for finish, name in (("steel", "T_Skill_Necromancy_Scout.png"), ("bone", "T_Skill_Necromancy_Scout_bone.png")):
        f = colour(sh, hit, finish, size)
        mid = FINISH[finish][0] * 0.72
        finish_icon(compose(f, streaks(size, mid)), size).save(os.path.join(out, name))
    print("wrote", out)


if __name__ == "__main__":
    main()
