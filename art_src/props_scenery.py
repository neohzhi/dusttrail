"""Scenery set pieces: hill castle, camp with a stretch tent, floating lake house and two cottages.
Flat-shaded, colour in the vertices (sRGB here, stored linear); alpha 0 marks a window that lights up.
Run: python art_src/props_scenery.py   (bpy)"""
import math
import os
import random

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def lin(hex_):
    c = [int(hex_[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


# surface pattern drawn by shaders/painted.gdshader, carried in vertex alpha
CODES = {c: 0.75 for c in ("e8ddc8", "cbbda4", "8d8478", "9a5a44")}                          # stone / brick
CODES.update({c: 0.5 for c in ("3f6db5", "8e3b32", "c8673a", "3a4250")})                     # roof tiles
CODES.update({c: 0.25 for c in ("9c6b3f", "5a3a22", "b4763f", "a96b38", "7a5232", "b9874f", "5b4632", "6b4a2c")})  # planks


class Mesh:
    """Authored in game axes (Y up)."""
    def __init__(self):
        self.v, self.f, self.c = [], [], []
        self.rng = random.Random(4)

    def face(self, pts, col, window=False, vary=0.07):
        base = len(self.v)
        k = 1.0 + self.rng.uniform(-vary, vary)
        rgb = lin(col)
        for p in pts:
            self.v.append((p[0], -p[2], p[1]))
            self.c.append((min(rgb[0] * k, 1), min(rgb[1] * k, 1), min(rgb[2] * k, 1), 0.0 if window else CODES.get(col, 1.0)))
        self.f.append(tuple(range(base, base + len(pts))))

    def box(self, c, s, col, yaw=0.0, window=False):
        m = Matrix.Rotation(yaw, 3, "Y")
        h = Vector(s) * 0.5
        p = [Vector(c) + m @ Vector((x * h.x, y * h.y, z * h.z)) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        for ids in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.face([p[i] for i in ids], col, window)

    def frustum(self, c, r0, r1, h, sides, col, cap=True, turn=0.0):
        c = Vector(c)
        lo = [c + Vector((math.cos(turn + math.tau * i / sides) * r0, 0, math.sin(turn + math.tau * i / sides) * r0)) for i in range(sides)]
        hi = [c + Vector((math.cos(turn + math.tau * i / sides) * r1, h, math.sin(turn + math.tau * i / sides) * r1)) for i in range(sides)]
        for i in range(sides):
            j = (i + 1) % sides
            if r1 > 0.01:
                self.face([lo[i], hi[i], hi[j], lo[j]], col)
            else:
                self.face([lo[i], hi[i], lo[j]], col)
        if cap and r1 > 0.01:
            self.face(hi, col)

    def gable(self, c, w, d, h, col, wall):
        """Pitched roof with the ridge along X; c is the eaves centre."""
        c = Vector(c)
        x, z = w / 2, d / 2
        a, b = c + Vector((-x, 0, -z)), c + Vector((x, 0, -z))
        e, f = c + Vector((-x, 0, z)), c + Vector((x, 0, z))
        r0, r1 = c + Vector((-x, h, 0)), c + Vector((x, h, 0))
        self.face([a, r0, r1, b], col)
        self.face([e, f, r1, r0], col)
        self.face([a, e, r0], wall)
        self.face([b, r1, f], wall)

    def export(self, name):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.c):
            attr.data[i].color = c
        me.color_attributes.active_color = attr
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        path = os.path.join(ROOT, "models", name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                                  export_materials="NONE", export_normals=True, export_vertex_color="ACTIVE",
                                  export_active_vertex_color_when_no_material=True)
        print("EXPORT", name, sum(len(f) - 2 for f in self.f), "tris", os.path.getsize(path) // 1024, "KB")


STONE, STONE2, ROOF, TRIM, GLASS = "e8ddc8", "cbbda4", "3f6db5", "d9a441", "5a6a8a"


def tower(m, x, z, r, h, roof_h, base=0.0):
    m.frustum((x, base, z), r * 1.12, r, h * 0.12, 12, STONE2)
    m.frustum((x, base + h * 0.12, z), r, r * 0.95, h * 0.88, 12, STONE)
    m.frustum((x, base + h, z), r * 1.18, r * 1.18, 1.6, 12, STONE2)
    for i in range(12):
        a = math.tau * i / 12
        m.box((x + math.cos(a) * r * 1.1, base + h + 2.3, z + math.sin(a) * r * 1.1), (r * 0.28, 1.4, r * 0.28), STONE, -a)
    m.frustum((x, base + h + 1.6, z), r * 1.05, 0.0, roof_h, 12, ROOF, False)
    m.frustum((x, base + h + 1.2 + roof_h, z), 0.35, 0.0, 4.0, 6, TRIM, False)
    for level in (0.42, 0.66, 0.86):
        for i in range(4):
            a = math.tau * i / 4 + level * 3.0
            m.box((x + math.cos(a) * r * 0.97, base + h * level, z + math.sin(a) * r * 0.97), (0.4, 3.2, 1.4), GLASS, -a, True)


def castle():
    m = Mesh()
    y = 6.0
    ring = [(34 * math.cos(math.tau * i / 6 + 0.3), 34 * math.sin(math.tau * i / 6 + 0.3)) for i in range(6)]
    for i, (x, z) in enumerate(ring):
        x2, z2 = ring[(i + 1) % 6]
        yaw = -math.atan2(z2 - z, x2 - x)
        length = math.hypot(x2 - x, z2 - z)
        cx, cz = (x + x2) / 2, (z + z2) / 2
        m.box((cx, y + 7, cz), (length, 14, 3.2), STONE, yaw)
        m.box((cx, y + 14.5, cz), (length, 1.0, 4.4), STONE2, yaw)
        for k in range(8):
            t = (k + 0.5) / 8
            m.box((x + (x2 - x) * t, y + 16, z + (z2 - z) * t), (1.8, 2.0, 4.2), STONE, yaw)
        for k in (0.3, 0.5, 0.7):
            m.box((x + (x2 - x) * k, y + 8, z + (z2 - z) * k), (1.5, 3.4, 3.5), GLASS, yaw, True)
        tower(m, x, z, 5.2, 24 + (i % 2) * 6, 13, y)
    m.box((0, y + 16, 0), (26, 32, 26), STONE)
    m.gable((0, y + 32, 0), 28, 28, 15, ROOF, STONE)
    for sx in (-1, 1):
        for sz in (-1, 1):
            tower(m, sx * 13, sz * 13, 4.0, 42, 14, y)
        for k in (-6, 0, 6):
            m.box((sx * 13.1, y + 24, k), (0.4, 6, 2.2), GLASS, 0, True)
            m.box((k, y + 24, sx * 13.1), (2.2, 6, 0.4), GLASS, 0, True)
        m.box((sx * 4, y + 20, 13.4), (2.8, 11, 0.3), "b03a48")           # banners
    tower(m, 0, -2, 7.0, 68, 26, y)
    # window sills and arched hoods, keep buttresses
    for sx in (-1, 1):
        for k in (-6, 0, 6):
            for dy, hh in ((20.4, 0.7), (27.5, 1.0)):
                m.box((sx * 13.25, y + dy, k), (0.7, hh, 3.0), STONE2)
                m.box((k, y + dy, sx * 13.25), (3.0, hh, 0.7), STONE2)
        for k in (-9.5, 9.5):
            m.frustum((sx * 13.8, y, k), 1.9, 0.5, 27, 4, STONE2, turn=math.pi / 4)
            m.frustum((k, y, sx * 13.8), 1.9, 0.5, 27, 4, STONE2, turn=math.pi / 4)
    # corbelled turrets halfway along the walls, gatehouse on the front
    for i, (x, z) in enumerate(ring):
        x2, z2 = ring[(i + 1) % 6]
        cx, cz = (x + x2) / 2, (z + z2) / 2
        if i == 0:
            for t in (0.36, 0.64):
                tower(m, x + (x2 - x) * t, z + (z2 - z) * t, 3.4, 22, 9, y)
            yaw = -math.atan2(z2 - z, x2 - x)
            m.box((cx * 1.045, y + 5, cz * 1.045), (7.0, 10, 1.2), "5a3a22", yaw)
            m.box((cx * 1.04, y + 11.5, cz * 1.04), (10.0, 3.0, 3.0), STONE, yaw)
            m.box((cx * 1.22, y - 0.4, cz * 1.22), (7.0, 0.7, 14.0), "7a5232", yaw)
        else:
            out = 1.07
            m.frustum((cx * out, y + 8, cz * out), 0.6, 2.4, 4, 8, STONE2)
            m.frustum((cx * out, y + 12, cz * out), 2.4, 2.4, 7, 8, STONE)
            m.frustum((cx * out, y + 19, cz * out), 2.9, 0.0, 6.5, 8, ROOF, False)
            m.box((cx * out * 1.06, y + 15.5, cz * out * 1.06), (0.9, 2.0, 0.9), GLASS, 0, True)
    # pennants on the spires
    for (x, z), top in [(p, y + 24 + (i % 2) * 6 + 17) for i, p in enumerate(ring)] + [((0, -2), y + 98)]:
        m.face([(x, top, z), (x + 6.5, top - 1.1, z + 1.0), (x, top - 2.6, z)], "c43c4e")
    m.export("castle")


def crag():
    """The castle's rock: jagged rings, coloured for shaders/rock.gdshader (R occlusion, G top, B tone)."""
    m = Mesh()
    rng = random.Random(12)
    sides, levels = 40, 8
    rings = []
    for j in range(levels + 1):
        t = j / levels
        y = -34 + 40.5 * t
        base = 70 - 24 * t ** 0.7
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            r = base * (1.0 + 0.13 * math.sin(a * 5 + j * 0.7) + 0.08 * math.sin(a * 13 - j) + rng.uniform(-0.07, 0.07))
            if j == levels:
                r = min(r, 47.0)
            ring.append((math.cos(a) * r, y + (rng.uniform(-1.8, 1.8) if j < levels else 0.0), math.sin(a) * r))
        rings.append(ring)

    def face(pts):
        start = len(m.v)
        for p in pts:
            m.v.append((p[0], -p[2], p[1]))
            t = (p[1] + 34) / 40.5
            m.c.append((0.55 + 0.45 * t, 0.0, rng.uniform(0.3, 0.7), 1.0))
        m.f.append(tuple(range(start, start + len(pts))))

    for j in range(levels):
        for i in range(sides):
            k = (i + 1) % sides
            face([rings[j][i], rings[j + 1][i], rings[j + 1][k]])
            face([rings[j][i], rings[j + 1][k], rings[j][k]])
    for i in range(sides):
        face([rings[levels][i], (0.0, 6.5, 0.0), rings[levels][(i + 1) % sides]])
    m.export("castle_rock")


def camp():
    m = Mesh()
    canvas, pole = "f4f0e6", "5b4632"
    # saddle canopy: two high masts, four low corners
    n = 12

    def sheet(u, v):
        x, z = (u - 0.5) * 11.0, (v - 0.5) * 8.0
        ridge = 1.0 - abs(2 * v - 1)
        peak = max(0.0, 1.0 - abs(u - 0.24) * 3.2) + max(0.0, 1.0 - abs(u - 0.76) * 3.2)
        corner = abs(2 * u - 1) * abs(2 * v - 1)
        pinch = 1.0 - 0.16 * math.sin(math.pi * u) * abs(2 * v - 1)
        return Vector((x, 2.5 + 1.0 * ridge + 1.5 * peak * ridge - 1.1 * corner ** 3, z * pinch))

    for i in range(n):
        for j in range(n):
            q = [sheet((i + a) / n, (j + b) / n) for a, b in ((0, 0), (0, 1), (1, 1), (1, 0))]
            m.face(q, canvas, vary=0.02)
    for u in (0.24, 0.76):
        top = sheet(u, 0.5)
        m.frustum((top.x, 0, 0), 0.09, 0.07, top.y + 0.35, 8, pole)
    for u in (0.0, 1.0):
        for v in (0.0, 1.0):
            p = sheet(u, v)
            m.frustum((p.x, 0, p.z), 0.07, 0.06, p.y, 6, pole)
    m.box((0, 0.76, 0), (3.8, 0.1, 1.3), "9c6b3f")
    for x in (-1.7, 1.7):
        for z in (-0.5, 0.5):
            m.box((x, 0.37, z), (0.1, 0.74, 0.1), pole)
    for x in (-1.3, 0.0, 1.3):
        for z, s in ((-1.2, -1), (1.2, 1)):
            m.box((x, 0.46, z), (0.6, 0.07, 0.55), "3d4a55")
            m.box((x, 0.82, z + s * 0.27), (0.6, 0.62, 0.07), "3d4a55")
            for dx in (-0.25, 0.25):
                for dz in (-0.22, 0.22):
                    m.box((x + dx, 0.22, z + dz), (0.06, 0.45, 0.06), "2a2f36")
        m.box((x, 0.94, 0.0), (0.16, 0.24, 0.16), "ffd27a", 0.4, True)
    for x, z, s in ((-4.3, 1.8, 0.8), (-4.1, 0.8, 0.6), (4.4, -1.6, 0.9)):
        m.box((x, s / 2, z), (s, s, s), "b9874f", x)
    # string lights swinging from the masts to the corners
    masts = [sheet(0.24, 0.5), sheet(0.76, 0.5)]
    runs = [(masts[0], masts[1])] + [(masts[u > 0.5], sheet(u, v)) for u in (0.0, 1.0) for v in (0.0, 1.0)]
    for a, c in runs:
        for k in range(1, 14):
            t = k / 14
            p = a.lerp(c, t) + Vector((0, -0.12 - 0.45 * math.sin(math.pi * t), 0))
            m.box(p, (0.09, 0.12, 0.09), "ffd98a", 0.0, True)
    # campfire: stone ring, logs, flames
    fx, fz = 7.6, 2.6
    for i in range(10):
        a = math.tau * i / 10
        m.frustum((fx + math.cos(a) * 0.75, 0, fz + math.sin(a) * 0.75), 0.24, 0.13, 0.24, 6, "8d8478", turn=a)
    for i in range(3):
        m.box((fx, 0.16, fz), (1.15, 0.16, 0.18), "6b4a2c", i * math.pi / 3)
    for dx, dz, h, r, col in ((0, 0, 0.95, 0.26, "ff8a1e"), (0.2, 0.1, 0.6, 0.18, "ffd23c"), (-0.18, -0.12, 0.7, 0.17, "ff5a14")):
        m.frustum((fx + dx, 0.2, fz + dz), r, 0.0, h, 5, col, False)
        for i in range(len(m.c) - 15, len(m.c)):
            m.c[i] = m.c[i][:3] + (0.0,)
    # log seats, cooler, rug
    for a in (0.3, 2.4, 4.4):
        m.box((fx + math.cos(a) * 1.9, 0.22, fz + math.sin(a) * 1.9), (1.3, 0.4, 0.4), "6b4a2c", -a + math.pi / 2)
    m.box((3.4, 0.25, 1.9), (0.8, 0.5, 0.5), "2f7fc4", 0.5)
    m.box((0, 0.02, 0), (7.5, 0.03, 4.6), "a8463a")
    m.export("camp")


def lakehouse():
    m = Mesh()
    m.box((0, 0.15, 0), (13, 1.3, 8), "a8402f")
    m.box((0, 0.86, 0), (13.4, 0.18, 8.4), "7a5232")
    for x in range(-5, 6, 2):
        for z in (-4.15, 4.15):
            m.frustum((x, -0.05, z), 0.55, 0.55, 0.5, 10, "1c1e22")
    m.box((-1.4, 2.7, 0), (7.4, 3.5, 5.6), "b4763f")
    m.gable((-1.4, 4.45, 0), 8.2, 6.6, 2.1, "8e3b32", "a96b38")
    for x in (-3.6, -1.6, 0.4):
        m.face([(x, 5.05, 2.85), (x + 1.5, 5.05, 2.85), (x + 1.5, 6.05, 1.35), (x, 6.05, 1.35)], "26477a")
    for x in (-3.6, -1.2, 1.2):
        for z in (-2.82, 2.82):
            m.box((x, 2.8, z), (1.3, 1.3, 0.08), GLASS, 0, True)
            m.box((x, 2.8, z * 1.005), (0.08, 1.4, 0.1), "f0e6d2")
    m.box((2.34, 2.0, 0.8), (0.1, 2.2, 1.1), "5a3a22")
    for x in (2.6, 4.4, 6.4):
        for z in (-4.0, 4.0):
            m.box((x, 1.55, z), (0.12, 1.25, 0.12), "f0e6d2")
    for z in (-4.0, 4.0):
        m.box((4.5, 2.15, z), (3.9, 0.1, 0.1), "f0e6d2")
    m.frustum((4.8, 0.95, -1.5), 0.08, 0.08, 2.4, 6, "ded6c6")
    m.frustum((4.8, 3.0, -1.5), 1.6, 0.0, 0.7, 10, "3fa7d6", False)
    # jetty, lanterns, life ring, flower pots
    for i in range(14):
        m.box((7.4 + i * 0.55, 0.55, 1.6), (0.48, 0.14, 2.2), "9c6b3f")
    for x in (8.0, 11.0, 14.4):
        for z in (0.6, 2.6):
            m.frustum((x, -1.6, z), 0.14, 0.12, 2.9, 7, "5b4632")
        m.box((x, 1.45, 2.6), (0.22, 0.3, 0.22), "ffd27a", 0, True)
    for i in range(10):
        a = math.tau * i / 10
        m.box((2.40, 2.9 + math.sin(a) * 0.45, -1.3 + math.cos(a) * 0.45), (0.12, 0.2, 0.2), "e8402f" if i % 2 else "f4f0e6")
    for x in (2.8, 3.5, 5.6):
        m.frustum((x, 0.95, -3.4), 0.22, 0.3, 0.45, 8, "c8673a")
        m.frustum((x, 1.4, -3.4), 0.32, 0.0, 0.55, 6, "4f9a2e", False)
    m.export("lakehouse")


def cottage(name, wall, roof, w, d):
    m = Mesh()
    m.box((0, -0.6, 0), (w + 0.6, 1.8, d + 0.6), "8d8478")
    m.box((0, 2.0, 0), (w, 3.4, d), wall)
    m.gable((0, 3.7, 0), w + 1.2, d + 1.4, d * 0.42, roof, wall)
    m.box((w * 0.28, 4.6, -d * 0.18), (0.8, 2.6, 0.8), "9a5a44")
    for x in (-w * 0.3, w * 0.3):
        for z, s in ((-d / 2, -1), (d / 2, 1)):
            m.box((x, 2.2, z + s * 0.03), (1.4, 1.3, 0.08), GLASS, 0, True)
            m.box((x, 1.45, z + s * 0.1), (1.7, 0.18, 0.25), "f0e6d2")
    m.box((0, 1.4, d / 2 + 0.05), (1.2, 2.2, 0.1), "5a3a22")
    # timber frame, shutters, porch, chimney cap, garden fence and flower boxes
    beam = "6b4a2c"
    for z in (-d / 2 - 0.04, d / 2 + 0.04):
        for x in (-w / 2 + 0.1, -w * 0.12, w * 0.12, w / 2 - 0.1):
            m.box((x, 2.0, z), (0.22, 3.4, 0.1), beam)
        for yy in (0.45, 3.55):
            m.box((0, yy, z), (w, 0.22, 0.1), beam)
    for x in (-w / 2 - 0.04, w / 2 + 0.04):
        for z in (-d / 2 + 0.1, 0.0, d / 2 - 0.1):
            m.box((x, 2.0, z), (0.1, 3.4, 0.22), beam)
    for x in (-w * 0.3, w * 0.3):
        for z, s in ((-d / 2, -1), (d / 2, 1)):
            for sx in (-0.95, 0.95):
                m.box((x + sx, 2.2, z + s * 0.1), (0.42, 1.4, 0.08), "4f7a5a")
            for k in range(6):
                m.frustum((x - 0.65 + k * 0.26, 1.52, z + s * 0.2), 0.12, 0.0, 0.3, 5,
                          ("e8405a", "ffd23c", "f4f0e6")[k % 3], False)
    m.box((0, 2.75, d / 2 + 0.75), (2.4, 0.14, 1.5), "8e3b32")
    for x in (-1.05, 1.05):
        m.box((x, 1.35, d / 2 + 1.35), (0.14, 2.7, 0.14), beam)
    m.box((w * 0.28, 5.95, -d * 0.18), (1.05, 0.18, 1.05), "8d8478")
    fx, fz = w / 2 + 2.6, d / 2 + 2.8
    for k in range(int(fx * 2 / 0.9) + 1):
        x = -fx + k * 0.9
        for z in (-fz, fz):
            if not (z > 0 and abs(x) < 1.4):
                m.box((x, 0.55, z), (0.14, 1.1, 0.14), "f0e6d2")
    for z in (-fz, fz):
        for x0, x1 in (((-fx, fx),) if z < 0 else ((-fx, -1.4), (1.4, fx))):
            m.box(((x0 + x1) / 2, 0.8, z), (x1 - x0, 0.09, 0.06), "f0e6d2")
    for x in (-fx, fx):
        m.box((x, 0.8, 0), (0.06, 0.09, fz * 2), "f0e6d2")
        for k in range(int(fz * 2 / 0.9) + 1):
            m.box((x, 0.55, -fz + k * 0.9), (0.14, 1.1, 0.14), "f0e6d2")
    m.export(name)


if __name__ == "__main__":
    castle()
    crag()
    camp()
    lakehouse()
    cottage("cottage_a", "efe3c8", "c8673a", 8.0, 6.0)
    cottage("cottage_b", "d8d4cc", "3a4250", 10.0, 6.5)
