"""Wraith Ember item icon, drawn in code (original art; Neal's brief 2026-12-17).

A red glass orb in the game's painted item style (256x256, soft shading, glossy rim, like the game's
Charged Mysterious Orb, which we only compared against). Demonic inside: crimson glass, dark smoke,
molten veins and ember sparks. Angelic outside: a soft gold-white halo with faint rays.

Usage: python art/items/wraith_ember_icon.py [out_dir]
Writes T_Icon_Wraith_Ember.png (256x256) and wraith_ember_preview.png.
"""
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 4                      # draw at 4x, then downscale for smooth edges
W = 256 * S
C = W // 2
R = int(84 * S)            # orb radius (the game's orbs fill about 60-65% of 256)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def radial(size, center, radius, stops):
    """RGBA radial gradient; stops are (t, rgba) with t in 0..1 from the centre."""
    img = Image.new("RGBA", (size, size))
    px = img.load()
    cx, cy = center
    for y in range(size):
        for x in range(size):
            t = min(1.0, math.hypot(x - cx, y - cy) / radius)
            for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
                if t <= t1:
                    px[x, y] = lerp(c0, c1, (t - t0) / max(1e-6, t1 - t0))
                    break
    return img


def circle_mask(size, center, radius, blur=0):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).ellipse([center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius], fill=255)
    return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m


def halo():
    """Angelic: warm white-gold glow and soft rays behind the orb."""
    small = 256
    g = radial(small, (small / 2, small / 2), small / 2, [
        (0.0, (255, 250, 225, 255)), (0.66, (255, 248, 220, 255)), (0.76, (255, 232, 165, 235)),
        (0.86, (255, 200, 110, 150)), (0.95, (245, 150, 70, 45)), (1.0, (230, 110, 50, 0))])
    g = g.resize((W, W), Image.BICUBIC)
    rays = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(rays)
    for i in range(12):
        a = i * math.tau / 12 + 0.13
        length = R * (1.48 if i % 2 == 0 else 1.32)
        w = 0.045
        d.polygon([(C, C),
                   (C + math.cos(a - w) * length, C + math.sin(a - w) * length),
                   (C + math.cos(a + w) * length, C + math.sin(a + w) * length)], fill=190)
    rays = rays.filter(ImageFilter.GaussianBlur(5 * S))
    rays_rgba = Image.new("RGBA", (W, W), (255, 238, 180, 0))
    rays_rgba.putalpha(rays)
    out = Image.alpha_composite(g, rays_rgba)
    aura = circle_mask(W, (C, C), int(R * 1.06), blur=6 * S)
    aura_rgba = Image.new("RGBA", (W, W), (230, 30, 20, 0))
    aura_rgba.putalpha(aura.point(lambda v: int(v * 0.85)))
    out = Image.alpha_composite(out, aura_rgba)
    # keep the glow inside the canvas edge
    fade = circle_mask(W, (C, C), int(W * 0.47), blur=14 * S)
    out.putalpha(ImageChops.multiply(out.getchannel("A"), fade))
    return out


def escaping_smoke(rng):
    """Dark smoke curling up out of the orb and thinning into the halo."""
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for k, (base, curl) in enumerate(((-0.6, 1), (-0.05, -1), (0.5, 1))):
        a = -math.pi / 2 + base
        x0, y0 = C + math.cos(a) * R * 0.8, C + math.sin(a) * R * 0.8
        n = 40
        pts = []
        for i in range(n):
            t = i / (n - 1)
            pts.append((x0 + base * 26 * S * t + curl * math.sin(t * 6.0) * 12 * S * t,
                        y0 - t * R * 0.7))
        for i in range(n - 1):            # taper: thick at the glass, a thread at the tip
            t = i / (n - 1)
            wd = (19 - 15 * t) * S
            al = int(255 * (1 - t) ** 0.9)
            d.line([pts[i], pts[i + 1]], fill=(40, 16, 20, al), width=max(1, int(wd)))
    layer = layer.filter(ImageFilter.GaussianBlur(2 * S))
    fade = circle_mask(W, (C, C), int(W * 0.46), blur=10 * S)
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), fade))
    return layer


def orb_body():
    small = 256
    k = small / W
    body = radial(small, ((C - 14 * S) * k, (C - 18 * S) * k), R * k * 1.25, [
        (0.0, (240, 100, 50, 255)), (0.25, (180, 26, 24, 255)), (0.6, (100, 6, 14, 255)),
        (0.88, (40, 2, 8, 255)), (1.0, (22, 0, 5, 255))])
    return body.resize((W, W), Image.BICUBIC)


def smoke(rng):
    """Demonic: dark smoke curling inside the glass."""
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # blotchy haze: soft dark clouds drifting through the glass
    for _ in range(14):
        a, r = rng.uniform(0, math.tau), R * math.sqrt(rng.uniform(0, 0.9))
        x, y, s = C + math.cos(a) * r, C + math.sin(a) * r, R * rng.uniform(0.18, 0.38)
        d.ellipse([x - s, y - s * 0.7, x + s, y + s * 0.7], fill=(14, 2, 8, rng.randint(70, 130)))
    for k in range(9):
        a0 = rng.uniform(0, math.tau)
        r0 = R * rng.uniform(0.25, 0.75)
        pts = []
        for i in range(40):
            t = i / 39
            a = a0 + t * rng.uniform(2.0, 3.2)
            r = r0 * (1 - 0.55 * t) + R * 0.1 * math.sin(t * 9 + k)
            pts.append((C + math.cos(a) * r, C + math.sin(a) * r))
        d.line(pts, fill=(10, 0, 6, 220), width=int(rng.uniform(10, 22) * S), joint="curve")
    layer = layer.filter(ImageFilter.GaussianBlur(6 * S))
    # pale ghostly wisps on top of the dark smoke, so it reads as smoke and not just shadow
    wisps = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    dw = ImageDraw.Draw(wisps)
    for k in range(7):
        a0 = rng.uniform(0, math.tau)
        r0 = R * rng.uniform(0.35, 0.85)
        turn = rng.choice((-1, 1)) * rng.uniform(0.05, 0.09)
        pts = [(C + math.cos(a0 + i * turn) * r0 * (1 - 0.5 * i / 30),
                C + math.sin(a0 + i * turn) * r0 * (1 - 0.5 * i / 30)) for i in range(30)]
        dw.line(pts, fill=(225, 175, 170, rng.randint(90, 130)), width=int(rng.uniform(3, 6) * S), joint="curve")
    return Image.alpha_composite(layer, wisps.filter(ImageFilter.GaussianBlur(3 * S)))


def veins(rng):
    """Molten veins, like the charged orb's lightning but in ember gold."""
    core = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(core)
    for k in range(6):
        a = k * math.tau / 6 + rng.uniform(-0.4, 0.4)
        x, y = C + rng.uniform(-6, 6) * S, C + rng.uniform(-6, 6) * S
        pts = [(x, y)]
        for _ in range(7):
            a += rng.uniform(-0.9, 0.9)
            step = rng.uniform(10, 17) * S
            x, y = x + math.cos(a) * step, y + math.sin(a) * step
            if math.hypot(x - C, y - C) > R * 0.86:
                break
            pts.append((x, y))
        d.line(pts, fill=255, width=int(2.4 * S), joint="curve")
    glow = core.filter(ImageFilter.GaussianBlur(5 * S))
    out = Image.new("RGBA", (W, W), (255, 120, 40, 0))
    out.putalpha(glow.point(lambda v: min(255, v * 2)))
    bright = Image.new("RGBA", (W, W), (255, 230, 150, 0))
    bright.putalpha(core.filter(ImageFilter.GaussianBlur(0.8 * S)))
    return Image.alpha_composite(out, bright)


def sparks(rng):
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(26):
        a, r = rng.uniform(0, math.tau), R * math.sqrt(rng.uniform(0, 0.8))
        x, y, s = C + math.cos(a) * r, C + math.sin(a) * r, rng.uniform(1.0, 2.4) * S
        d.ellipse([x - s, y - s, x + s, y + s], fill=(255, rng.randint(170, 235), 120, rng.randint(150, 255)))
    return layer.filter(ImageFilter.GaussianBlur(0.6 * S))


def gloss():
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # big soft highlight top-left
    d.ellipse([C - R * 0.74, C - R * 0.86, C + R * 0.08, C - R * 0.26], fill=(255, 225, 215, 120))
    layer = layer.filter(ImageFilter.GaussianBlur(9 * S))
    d = ImageDraw.Draw(layer)
    # two crisp specular dots, as on the game's orbs
    for (dx, dy, rr) in ((0.30, -0.62, 0.085), (0.46, -0.50, 0.05)):
        x, y = C + R * dx, C + R * dy
        d.ellipse([x - R * rr, y - R * rr, x + R * rr, y + R * rr], fill=(255, 250, 245, 235))
    # rim light bottom-right (the angelic glow wrapping round the glass)
    rim = Image.new("L", (W, W), 0)
    ImageDraw.Draw(rim).ellipse([C - R, C - R, C + R, C + R], outline=255, width=int(5 * S))
    rim = ImageChops.multiply(rim, circle_mask(W, (C + R * 0.55, C + R * 0.55), int(R * 0.95), blur=12 * S))
    rim = rim.filter(ImageFilter.GaussianBlur(2 * S))
    rim_rgba = Image.new("RGBA", (W, W), (255, 214, 150, 0))
    rim_rgba.putalpha(rim)
    return Image.alpha_composite(layer, rim_rgba)


def build(seed=7):
    rng = random.Random(seed)
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    img = Image.alpha_composite(img, halo())
    img = Image.alpha_composite(img, escaping_smoke(rng))
    inside = orb_body()
    inside = Image.alpha_composite(inside, smoke(rng))
    inside = Image.alpha_composite(inside, veins(rng))
    inside = Image.alpha_composite(inside, sparks(rng))
    # inner shadow toward the bottom-right edge, so it reads as a sphere
    shade = Image.new("RGBA", (W, W), (20, 0, 4, 0))
    ring = ImageChops.subtract(circle_mask(W, (C, C), R), circle_mask(W, (C - R * 0.12, C - R * 0.14), int(R * 0.9), blur=10 * S))
    shade.putalpha(ring.point(lambda v: int(v * 0.75)))
    inside = Image.alpha_composite(inside, shade)
    inside = Image.alpha_composite(inside, gloss())
    mask = circle_mask(W, (C, C), R)
    # dark outline like the game's item icons
    outline = Image.new("RGBA", (W, W), (24, 4, 6, 255))
    outline.putalpha(circle_mask(W, (C, C), R + int(3.5 * S)))
    img = Image.alpha_composite(img, outline)
    orb = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    orb.paste(inside, (0, 0), mask)
    img = Image.alpha_composite(img, orb)
    return img.resize((256, 256), Image.LANCZOS)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out, exist_ok=True)
    icon = build()
    icon.save(os.path.join(out, "T_Icon_Wraith_Ember.png"))
    prev = Image.new("RGBA", (256 * 2 + 24, 256 + 16), (58, 54, 50, 255))
    prev.alpha_composite(icon, (8, 8))
    prev.alpha_composite(icon.resize((96, 96), Image.LANCZOS), (256 + 16 + 80, 8 + 80))   # inventory-slot size
    prev.save(os.path.join(out, "wraith_ember_preview.png"))
    print("wrote", out)


if __name__ == "__main__":
    main()
