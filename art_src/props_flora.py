"""Painterly trees: a leaf-card atlas (art/flora/atlas.png) plus broadleaf, cherry and pine variants.
Each tree is one mesh, one material. Vertex colour: R = occlusion, G = height in the crown (colour ramp),
B = per-clump tone, A = 1 leaf card / 0 bark. Leaf normals point out of the crown for soft cel-like shading.
Run: python art_src/props_flora.py   (bpy + pillow + numpy)"""
import math
import os
import random

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
S = 512  # one atlas cell
SS = 3   # supersampling


# ------------------------------------------------------------------ atlas
def cell():
    im = Image.new("LA", (S * SS, S * SS), (150, 0))
    return im, ImageDraw.Draw(im)


def leaf_shape(d, cx, cy, ang, ln, wd, shade):
    ca, sa = math.cos(ang), math.sin(ang)
    outline = [(0, 0), (0.25, 0.42), (0.55, 0.5), (0.82, 0.32), (1, 0), (0.82, -0.32), (0.55, -0.5), (0.25, -0.42)]
    pts = [(cx + ca * u * ln - sa * v * wd, cy + sa * u * ln + ca * v * wd) for u, v in outline]
    d.polygon(pts, fill=(shade, 255))
    d.line([(cx, cy), (cx + ca * ln * 0.85, cy + sa * ln * 0.85)], fill=(min(shade + 28, 255), 255), width=SS * 2)


def broadleaf_cell():
    im, d = cell()
    rng = random.Random(3)
    c = S * SS / 2
    for k in range(150):
        r = c * 0.78 * math.sqrt(rng.random())
        a = rng.random() * math.tau
        x, y = c + r * math.cos(a), c + r * math.sin(a)
        shade = int(120 + 135 * k / 150 * rng.uniform(0.75, 1.0))
        leaf_shape(d, x, y, a + rng.uniform(-0.9, 0.9), rng.uniform(46, 70) * SS, rng.uniform(26, 36) * SS, shade)
    return im


def blossom_cell():
    im, d = cell()
    rng = random.Random(5)
    c = S * SS / 2
    for k in range(120):
        r = c * 0.80 * math.sqrt(rng.random())
        a = rng.random() * math.tau
        x, y = c + r * math.cos(a), c + r * math.sin(a)
        shade = int(175 + 80 * k / 120)
        rad = rng.uniform(18, 30) * SS
        rot = rng.random() * math.tau
        for p in range(5):
            leaf_shape(d, x, y, rot + p * math.tau / 5, rad, rad * 0.86, shade)
        d.ellipse([x - rad * 0.16, y - rad * 0.16, x + rad * 0.16, y + rad * 0.16], fill=(110, 255))
    return im


def needle_cell():
    """A drooping conifer bough: spine along +U (left to right) with dense needles."""
    im, d = cell()
    rng = random.Random(9)
    w = S * SS
    for row in range(3):
        y0 = w * (0.5 + (row - 1) * 0.17)
        length = w * (0.94 if row == 1 else 0.7)
        for k in range(150):
            t = k / 150
            x = w * 0.02 + length * t
            half = (1 - t) * w * 0.17 + w * 0.02
            for side in (-1, 1):
                ex = x + half * rng.uniform(0.35, 0.8)
                ey = y0 + side * half * rng.uniform(0.55, 1.0)
                d.line([(x, y0), (ex, ey)], fill=(int(rng.uniform(120, 250)), 255), width=SS * 5)
        d.line([(0, y0), (length, y0)], fill=(105, 255), width=SS * 7)
    return im


def build_atlas():
    atlas = Image.new("LA", (S * 2, S * 2), (255, 255))
    for i, im in enumerate((broadleaf_cell(), blossom_cell(), needle_cell())):
        atlas.paste(im.resize((S, S), Image.LANCZOS), ((i % 2) * S, (i // 2) * S))
    arr = np.array(atlas).astype(np.float32)
    lum, a = arr[..., 0], arr[..., 1]
    lum = np.where(a < 8, 175.0, lum)  # mid grey under transparency: no dark fringes in the mips
    out = np.dstack([lum, lum, lum, a]).astype(np.uint8)
    out[S:, S:] = 255  # bark samples this plain cell
    path = os.path.join(ROOT, "art", "flora", "atlas.png")
    Image.fromarray(out, "RGBA").save(path, optimize=True)
    print("atlas", os.path.getsize(path))


# ------------------------------------------------------------------ geometry (authored in game axes, Y up)
class Tree:
    def __init__(self):
        self.v, self.f, self.n, self.uv, self.col = [], [], [], [], []

    def vert(self, p, n, uv, col):
        self.v.append((p.x, -p.z, p.y))
        self.n.append(Vector((n.x, -n.z, n.y)).normalized())
        self.uv.append(uv)
        self.col.append(col)
        return len(self.v) - 1

    def tube(self, pts, radii, sides, rng):
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = d.cross(Vector((0.31, 0.05, 0.95))).normalized()
            up = side.cross(d)
            ring = []
            for k in range(sides):
                a = math.tau * k / sides
                nr = side * math.cos(a) + up * math.sin(a)
                q = p + nr * radii[i] * rng.uniform(0.9, 1.12)
                occ = min(1.0, 0.45 + p.y * 0.14)
                ring.append(self.vert(q, nr, (0.75, 0.25), (occ, 0.3, rng.random(), 0.0)))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(sides):
                a, b = rings[i][k], rings[i][(k + 1) % sides]
                c, e = rings[i + 1][(k + 1) % sides], rings[i + 1][k]
                self.f.append((a, b, c, e))

    def card(self, centre, right, up, normal, cell_i, cols):
        u0, v0 = (cell_i % 2) * 0.5 + 0.004, (1 - cell_i // 2) * 0.5 + 0.004  # Blender's V runs upwards
        du = 0.492
        corners = [(-1, -1, u0, v0), (1, -1, u0 + du, v0), (1, 1, u0 + du, v0 + du), (-1, 1, u0, v0 + du)]
        ids = []
        for i, (sx, sy, u, v) in enumerate(corners):
            p = centre + right * sx + up * sy
            ids.append(self.vert(p, normal + (p - centre) * 0.25, (u, v), cols[i]))
        self.f.append(tuple(ids))

    def obj(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        uvl = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            poly.use_smooth = True
            for li in poly.loop_indices:
                uvl.data[li].uv = self.uv[me.loops[li].vertex_index]
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.col):
            attr.data[i].color = c
        me.color_attributes.active_color = attr
        me.normals_split_custom_set_from_vertices(self.n)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def rand_unit(rng):
    while True:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.05 < v.length_squared <= 1:
            return v.normalized()


def clump(t, rng, centre, radius, crown_c, crown_lo, crown_hi, cards, size, cell_i, squash=0.82):
    tone = rng.random()
    for i in range(cards):
        d = rand_unit(rng)
        if d.y < -0.55 and rng.random() < 0.6:
            d.y = -d.y
        p = centre + Vector((d.x, d.y * squash, d.z)) * radius * rng.uniform(0.62, 1.0)
        out = ((p - centre).normalized() * 0.65 + (p - crown_c).normalized() * 0.55 + Vector((0, 0.25, 0))).normalized()
        face = (out + rand_unit(rng) * 0.55).normalized()
        right = face.cross(Vector((0, 1, 0)))
        right = right.normalized() if right.length > 0.05 else Vector((1, 0, 0))
        up = right.cross(face).normalized()
        a = rng.uniform(-math.pi, math.pi)
        right, up = right * math.cos(a) + up * math.sin(a), up * math.cos(a) - right * math.sin(a)
        h = min(1.0, max(0.0, (p.y - crown_lo) / max(crown_hi - crown_lo, 0.1)))
        ao = min(1.0, 0.50 + 0.38 * h + 0.22 * min(1.0, (p - crown_c).length / (radius * 2.2)))
        col = (ao, h, tone, 1.0)
        s = size * rng.uniform(0.8, 1.2) * 0.5
        t.card(p, right * s, up * s, out, cell_i, [col] * 4)


def broadleaf(seed, cherry=False, lod=False):
    rng = random.Random(seed)
    geo = random.Random(seed + 100)  # surface detail: separate, so the far version keeps the same shape
    t = Tree()
    height = rng.uniform(3.0, 3.6) if not cherry else rng.uniform(2.5, 3.0)
    lean = Vector((rng.uniform(-0.35, 0.35), 0, rng.uniform(-0.35, 0.35))) * (1.8 if cherry else 1.0)
    trunk = [Vector((0, -0.3, 0)), Vector((0, 0.5, 0)) + lean * 0.15, Vector((0, height * 0.65, 0)) + lean * 0.5,
             Vector((0, height, 0)) + lean]
    t.tube(trunk, [0.50, 0.32, 0.25, 0.20], 4 if lod else 8, geo)
    top = trunk[-1]
    spread = 2.9 if cherry else 2.1
    crown_c = top + Vector((0, 1.5 if cherry else 2.0, 0))
    ends = [top + Vector((0, 2.9 if not cherry else 2.1, 0))]
    n = 6 if cherry else 5
    for i in range(n):
        a = math.tau * i / n + rng.uniform(-0.3, 0.3)
        ends.append(top + Vector((math.cos(a) * spread, rng.uniform(0.5, 1.6 if cherry else 2.0), math.sin(a) * spread)))
    lo = min(e.y for e in ends) - 1.4
    hi = max(e.y for e in ends) + 1.6
    for i, e in enumerate(ends):
        mid = top.lerp(e, 0.5) + Vector((0, 0.25 if not cherry else 0.55, 0))
        if not lod:
            t.tube([trunk[2] if i else top, mid, e], [0.15, 0.09, 0.04], 5, geo)
        clump(t, geo, e, geo.uniform(1.45, 1.8), crown_c, lo, hi, 9 if lod else 50,
              (2.7 if lod else 1.18) if not cherry else (2.5 if lod else 1.10), 1 if cherry else 0, 0.68 if cherry else 0.84)
    clump(t, geo, crown_c, 1.9, crown_c, lo, hi, 7 if lod else 36, 3.0 if lod else 1.45, 1 if cherry else 0)
    if not lod:
        for e in ends:  # loose sprigs break up the outline
            clump(t, geo, e + rand_unit(geo) * 1.3, 0.6, crown_c, lo, hi, 7, 0.8, 1 if cherry else 0)
    return t


def pine(seed, lod=False):
    rng = random.Random(seed)
    t = Tree()
    height = rng.uniform(8.0, 10.5)
    t.tube([Vector((0, -0.3, 0)), Vector((0, height * 0.45, 0)), Vector((0, height, 0))], [0.34, 0.2, 0.03], 4 if lod else 7, rng)
    tiers = 7 if lod else 17
    for k in range(tiers):
        f = k / (tiers - 1)
        y = 1.6 + (height - 1.9) * f
        reach = (1.0 - f) * 2.7 + 0.55
        boughs = 5 if lod else (10 if f < 0.6 else 7)
        a0 = rng.random() * math.tau
        tone = rng.random()
        for i in range(boughs):
            a = a0 + math.tau * i / boughs + rng.uniform(-0.2, 0.2)
            out = Vector((math.cos(a), 0, math.sin(a)))
            droop = rng.uniform(0.25, 0.5)
            along = (out + Vector((0, -droop, 0))).normalized()
            side = out.cross(Vector((0, 1, 0))).normalized()
            L = reach * rng.uniform(0.85, 1.12)
            base = Vector((0, y, 0))
            centre = base + along * L * 0.5
            normal = (out * 0.7 + Vector((0, 0.75, 0))).normalized()
            inner = (0.42 + 0.3 * f, f * 0.7, tone, 1.0)
            tip = (0.75 + 0.25 * f, min(1.0, f + 0.3), tone, 1.0)
            tilt = (side + Vector((0, rng.uniform(-0.25, 0.25), 0))).normalized()
            t.card(centre, along * L * 0.55, tilt * L * (0.62 if lod else 0.42), normal, 2, [inner, tip, tip, inner])
    top = Vector((0, height + 0.25, 0))
    for i in range(3):
        a = math.tau * i / 3
        side = Vector((math.cos(a), 0, math.sin(a)))
        t.card(top + Vector((0, -0.55, 0)), Vector((0, 0.8, 0)), side * 0.42, side + Vector((0, 0.8, 0)), 2,
               [(0.9, 0.9, 0.5, 1.0)] * 4)
    return t


def export(name, trees):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = [t.obj("%s_%d" % (name, i)) for i, t in enumerate(trees)]
    for o in bpy.context.scene.collection.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(ROOT, "models", name + ".glb")
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_materials="NONE",
              export_normals=True, export_texcoords=True, export_vertex_color="ACTIVE",
              export_active_vertex_color_when_no_material=True)
    bpy.ops.export_scene.gltf(**kw)
    tris = [sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs]
    print("EXPORT", name, tris, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    build_atlas()
    export("flora_leafy", [broadleaf(s) for s in (11, 23, 37, 41)])
    export("flora_cherry", [broadleaf(s, True) for s in (5, 17, 29)])
    export("flora_pine", [pine(s) for s in (2, 13, 31, 47)])
    export("flora_leafy_lod", [broadleaf(s, lod=True) for s in (11, 23, 37, 41)])
    export("flora_cherry_lod", [broadleaf(s, True, True) for s in (5, 17, 29)])
    export("flora_pine_lod", [pine(s, True) for s in (2, 13, 31, 47)])
