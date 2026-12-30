# Blender script: builds our own Ossuary Altar dais mesh and writes SM_Necromancy_OssuaryDais.fbx next to it.
#   blender -b --factory-startup -P make_dais.py
# Our geometry only. Its three material slots are filled in the editor with game materials by path (see
# layout.json); no game texture or mesh data is in this file or its output.
#
# Built in Unreal space (cm, X forward, Y right, Z up; the front is -Y) and converted to Blender space (Y flipped,
# metres) when the vertices are written, so the FBX imports into Unreal the right way round.
import bmesh, bpy, math, os, random

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "SM_Necromancy_OssuaryDais.fbx")
rng = random.Random(1777)

# texture-space boxes (pixels in the 1024 seal texture: a solid glow patch and three runes), measured 2026-12-29
GLOW = (708, 818, 714, 824)
RUNES = [(666, 801, 717, 844), (657, 851, 734, 934), (658, 943, 719, 990)]
TEX = 1024.0
STONE_UV_CM = 200.0  # one stone-floor texture repeat per 2 m

bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new("SM_Necromancy_OssuaryDais")
bm = bmesh.new()
uv = bm.loops.layers.uv.new("UVMap")
SLOTS = ["Stone", "Wall", "Seal"]


def to_b(p):
    x, y, z = p
    return (x / 100.0, -y / 100.0, z / 100.0)


def face(pts, uvs, slot):
    vs = [bm.verts.new(to_b(p)) for p in pts]
    f = bm.faces.new(vs)
    f.material_index = SLOTS.index(slot)
    for loop, t in zip(f.loops, uvs):
        loop[uv].uv = t
    return f


def ring_radii(n, r, jitter):
    return [r + rng.uniform(-jitter, jitter) for _ in range(n)]


def tier(n, r_top, z0, z1, chamfer, jitter):
    """A chunky n-sided drum: side wall z0..z1-chamfer, a chamfer band, then a flat top. Faces point outwards."""
    rad = ring_radii(n, r_top, jitter)
    ang = [2 * math.pi * i / n + rng.uniform(-0.04, 0.04) for i in range(n)]
    pt = lambda i, rr, z: (math.cos(ang[i % n]) * rr, math.sin(ang[i % n]) * rr, z)
    arc = 0.0
    for i in range(n):
        j = (i + 1) % n
        seg = math.dist(pt(i, rad[i], 0)[:2], pt(j, rad[j], 0)[:2])
        u0, u1 = arc / STONE_UV_CM, (arc + seg) / STONE_UV_CM
        arc += seg
        zc = z1 - chamfer
        # wall (outward normal: counter-clockwise when seen from outside, in Blender's flipped space)
        face([pt(i, rad[i], z0), pt(i, rad[i], zc), pt(j, rad[j], zc), pt(j, rad[j], z0)],
             [(u0, z0 / STONE_UV_CM), (u0, zc / STONE_UV_CM), (u1, zc / STONE_UV_CM), (u1, z0 / STONE_UV_CM)], "Wall")
        ri, rj = rad[i] - chamfer, rad[j] - chamfer
        face([pt(i, rad[i], zc), pt(i, ri, z1), pt(j, rj, z1), pt(j, rad[j], zc)],
             [(u0, zc / STONE_UV_CM), (u0, z1 / STONE_UV_CM), (u1, z1 / STONE_UV_CM), (u1, zc / STONE_UV_CM)], "Wall")
    top = [pt(i, rad[i] - chamfer, z1) for i in range(n)]
    face(top, [(p[0] / STONE_UV_CM, p[1] / STONE_UV_CM) for p in top], "Stone")


def tex_uv(px, py):
    return (px / TEX, 1.0 - py / TEX)


def quad_xy(c, along, across, half_len, half_w, z, box):
    """A flat quad on the floor at height z, centred on c, long axis `along` (unit 2D vector)."""
    ax, ay = along
    bx, by = across
    pts = [(c[0] + sx * ax * half_len + sy * bx * half_w, c[1] + sx * ay * half_len + sy * by * half_w, z)
           for sx, sy in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
    x0, y0, x1, y1 = box
    uvs = [tex_uv(x0, y1), tex_uv(x0, y0), tex_uv(x1, y0), tex_uv(x1, y1)]
    # face up in Unreal space: the order above is clockwise seen from above in Unreal (left-handed), which after
    # the Y flip is counter-clockwise in Blender, so the normal points up
    return face(pts, uvs, "Seal")


def strip(a, b, w, z):
    dx, dy = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dy)
    along = (dx / ln, dy / ln)
    across = (-along[1], along[0])
    quad_xy(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), along, across, ln / 2, w / 2, z, GLOW)


def ring(c, r, w, z, n=40):
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        strip((c[0] + r * math.cos(a0), c[1] + r * math.sin(a0)), (c[0] + r * math.cos(a1), c[1] + r * math.sin(a1)), w, z)


# --- the dais: two tiers, sunk 20 cm into the ground so uneven ground doesn't show a gap
tier(22, 135, -20, 14, 3, 3)
tier(20, 110, 0, 28, 3, 2.5)

# --- our seal in front of the altar: two rings, a five-point star, and eight runes between the rings
C, Z = (0.0, -52.0), 28.35
ring(C, 40, 2.6, Z)
ring(C, 27, 1.8, Z)
pts = [(C[0] + 27 * math.cos(math.pi / 2 + 2 * math.pi * k / 5), C[1] + 27 * math.sin(math.pi / 2 + 2 * math.pi * k / 5)) for k in range(5)]
for k in range(5):
    strip(pts[k], pts[(k + 2) % 5], 1.8, Z + 0.05)
for k in range(8):
    a = 2 * math.pi * (k + 0.5) / 8
    c = (C[0] + 33.5 * math.cos(a), C[1] + 33.5 * math.sin(a))
    up = (math.cos(a), math.sin(a))          # rune tops point outwards
    side = (-up[1], up[0])
    x0, y0, x1, y1 = RUNES[k % 3]
    h = 9.0
    w = h * (x1 - x0) / (y1 - y0)
    quad_xy(c, side, (-up[0], -up[1]), w / 2, h / 2, Z + 0.1, RUNES[k % 3])

bm.normal_update()
bm.to_mesh(me)
bm.free()
for s in SLOTS:
    me.materials.append(bpy.data.materials.new(s))
obj = bpy.data.objects.new("SM_Necromancy_OssuaryDais", me)
bpy.context.scene.collection.objects.link(obj)
bpy.ops.export_scene.fbx(filepath=OUT, use_selection=False, apply_unit_scale=True, mesh_smooth_type="FACE",
                         bake_space_transform=False, axis_forward="-Y", axis_up="Z")
print("[Necromancy] wrote", OUT, len(me.vertices), "verts", len(me.polygons), "faces")
