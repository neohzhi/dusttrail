"""Scenic set pieces: cherry trees, palms, torii gate, stone lantern, lighthouse, crystals, obelisk, waterfall cliff.
Same vertex-colour scheme as the other props: R = AO, G = top mask, B = variation, A = 1 foliage / rock, 0 bark."""
import math, random
import bpy
from mathutils import Vector
from lib import *
from props_nature import n3, smooth
from props_nature2 import card, blob, limb, leaf_puff, chunk


def _vc(ob, col, ao_dist=1.4, floor=0.25, samples=10, dense=0.6):
    paint_vc(ob, col)
    bake_ao(ob, samples=samples, dist=ao_dist, dense=dense, floor=floor)
    return ob


def blossom(P, c, rad, seed, cards):
    """A fluffy cluster: a small dense heart wrapped in many short petal sprays, so the outline is soft, not faceted."""
    blob(P, c, rad * 0.58, "MAT_Foliage", 2, 0.9, 0.35, seed)
    r = random.Random(int(seed * 977))
    for k in range(cards):
        y = 1.0 - 1.75 * (k + 0.5) / cards
        a = k * 2.39996 + r.uniform(-0.3, 0.3)
        rr = math.sqrt(max(0.0, 1.0 - y * y))
        d = Vector((math.cos(a) * rr, y * 0.85, math.sin(a) * rr))
        base = c + d * rad * r.uniform(0.48, 0.92)
        card(P, base, d + Vector((r.uniform(-0.4, 0.4), r.uniform(-0.55, 0.25), r.uniform(-0.4, 0.4))), Vector((0, 1, 0)), rad * r.uniform(0.34, 0.52), rad * 0.24, 0.45, "MAT_Foliage", segs=2, taper=0.3)


def sakura(seed):
    r = random.Random(seed * 31 + 3)
    P = Part("SM_Sakura_%02d" % seed)
    P.mi("MAT_Foliage"); P.mi("MAT_Bark")
    trunk = [Vector((0, 0, 0)), Vector((0.25, 1.2, 0.05)), Vector((-0.1, 2.3, -0.1)), Vector((0.1, 3.0, 0))]
    limb(P, trunk, 0.46, 0.24, "MAT_Bark", 9)
    top = trunk[-1]
    n = 8 if seed == 1 else 6
    dense = 110 if seed == 1 else 46        # variant 1 is the giant landmark tree
    for k in range(n):
        a = math.tau * k / n + r.uniform(-0.25, 0.25)
        L = r.uniform(2.2, 3.6)
        e = top + Vector((math.cos(a) * L, r.uniform(0.4, 1.9), math.sin(a) * L))
        mid = top + (e - top) * 0.45 + Vector((0, r.uniform(0.6, 1.0), 0))
        limb(P, [top, mid, e], 0.17, 0.05, "MAT_Bark", 6)
        blossom(P, e + Vector((0, 0.25, 0)), r.uniform(1.05, 1.45), r.uniform(1, 50), dense)
        blossom(P, mid + Vector((0, 0.45, 0)), r.uniform(0.7, 1.0), r.uniform(1, 50), dense // 2)
    blossom(P, top + Vector((0, 1.9, 0)), 1.65, r.uniform(1, 50), dense + 20)
    P.merge_close(0.0004)
    ob = P.finish(bevel=0.0, smooth=88)

    def col(p, nn, mi):
        if mi == 1:
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 5, seed), 0.0)
        return (1.0, smooth(0.55, 0.95, nn.y) * 0.55, 0.3 + 0.7 * (0.5 + 0.5 * n3(p, 2.0, seed)), 1.0)
    ob.name = "SM_Sakura_%02d" % seed
    return _vc(ob, col, 1.6, 0.5)


def palm(seed):
    r = random.Random(seed * 17 + 1)
    P = Part("SM_Palm_%02d" % seed)
    P.mi("MAT_Foliage"); P.mi("MAT_Bark")
    h = r.uniform(6.0, 8.0)
    bend = r.uniform(0.8, 1.8)
    pts = [Vector((bend * t * t, h * t, 0.15 * math.sin(t * 4 + seed))) for t in (0, .14, .28, .42, .56, .7, .85, 1.0)]
    limb(P, pts, 0.30, 0.17, "MAT_Bark", 9)
    for i in range(1, 14):            # trunk rings
        t = i / 14.0
        P.cyl((bend * t * t, h * t, 0.15 * math.sin(t * 4 + seed)), 0.31 - 0.13 * t, 0.29 - 0.13 * t, 0.09, 'y', "MAT_Bark", 9)
    top = pts[-1]
    for k in range(11):
        a = math.tau * k / 11 + r.uniform(-0.15, 0.15)
        up = r.uniform(0.15, 0.85)
        d = Vector((math.cos(a), up, math.sin(a))).normalized()
        L = r.uniform(2.6, 3.5)
        spine = [top + d * (L * t) + Vector((0, -1.55 * t * t, 0)) for t in (0, .2, .4, .6, .8, 1.0)]
        limb(P, spine, 0.045, 0.01, "MAT_Foliage", 4)
        side = d.cross(Vector((0, 1, 0))).normalized()
        for i in range(1, 12):
            t = i / 12.0
            base = top + d * (L * t) + Vector((0, -1.55 * t * t, 0))
            ll = 0.95 * math.sin(min(1.0, t + 0.15) * math.pi) + 0.15
            for s in (-1, 1):
                card(P, base, side * s + d * 0.55 + Vector((0, -0.35, 0)), Vector((0, 1, 0)), ll, 0.16, 0.35, "MAT_Foliage", segs=2, taper=0.05)
    for k in range(4):
        blob(P, top + Vector((math.cos(k * 1.6) * 0.22, -0.22, math.sin(k * 1.6) * 0.22)), 0.17, "MAT_Bark", 1, 1.1, 0.05, k)
    ob = P.finish(bevel=0.0, smooth=60)

    def col(p, nn, mi):
        if mi == 1:
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 7, seed), 0.0)
        return (1.0, smooth(0.6, 0.95, nn.y) * 0.3, 0.35 + 0.65 * (0.5 + 0.5 * n3(p, 1.4, seed)), 1.0)
    ob.name = "SM_Palm_%02d" % seed
    return _vc(ob, col, 1.2, 0.4, 8)


def flat_obj(name, build, bevel=0.03, ao=2.0):
    P = Part(name)
    build(P)
    ob = P.finish(bevel=bevel, bev_seg=2, bev_angle=35, smooth=40)
    paint_vc(ob, lambda p, n, mi: (1.0, 0.0, 0.5, 1.0))
    bake_ao(ob, samples=12, dist=ao, dense=0.5, floor=0.3)
    ao_to_gray(ob)
    ob.name = name
    return ob


def torii(P):
    for m in ("MAT_Vermilion", "MAT_Ink", "MAT_Gold"):
        P.mi(m)
    for sx in (-1, 1):
        P.cyl((sx * 9.6, 5.2, 0), 0.62, 0.48, 10.4, 'y', "MAT_Vermilion", 20)
        P.cyl((sx * 9.6, 0.35, 0), 0.86, 0.80, 0.9, 'y', "MAT_Ink", 20)
        P.cube((sx * 9.6, 8.25, 0), (1.35, 0.3, 1.35), "MAT_Gold")
    P.cube((0, 8.8, 0), (22.0, 0.55, 0.75), "MAT_Vermilion")
    # curved top lintel
    for name_m, y, th, ext, dz in (("MAT_Vermilion", 10.55, 0.55, 12.6, 0.85), ("MAT_Ink", 11.05, 0.45, 13.4, 1.25)):
        rings = []
        for i in range(17):
            t = -1 + 2 * i / 16
            x = t * ext
            yy = y + 0.95 * abs(t) ** 3
            rings.append([Vector((x, yy - th / 2, -dz / 2)), Vector((x, yy - th / 2, dz / 2)), Vector((x, yy + th / 2, dz / 2)), Vector((x, yy + th / 2, -dz / 2))])
        P.loft(rings, name_m, True, True)
    P.cube((0, 9.65, 0), (0.55, 1.2, 0.5), "MAT_Vermilion")
    P.cube((0, 9.65, 0.30), (1.7, 1.0, 0.12), "MAT_Ink")
    P.cube((0, 9.65, 0.37), (1.3, 0.66, 0.04), "MAT_Gold")


def lantern(P):
    for m in ("MAT_Stone", "MAT_Lamp"):
        P.mi(m)
    P.cyl((0, 0.15, 0), 0.55, 0.45, 0.3, 'y', "MAT_Stone", 6)
    P.cyl((0, 0.75, 0), 0.17, 0.15, 0.9, 'y', "MAT_Stone", 8)
    P.cyl((0, 1.3, 0), 0.26, 0.46, 0.2, 'y', "MAT_Stone", 6)
    P.cube((0, 1.66, 0), (0.46, 0.50, 0.46), "MAT_Lamp")
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.cube((sx * 0.25, 1.66, sz * 0.25), (0.09, 0.54, 0.09), "MAT_Stone")
    P.cyl((0, 2.06, 0), 0.72, 0.16, 0.34, 'y', "MAT_Stone", 6)
    P.cyl((0, 2.34, 0), 0.09, 0.02, 0.26, 'y', "MAT_Stone", 8)


def lighthouse(P):
    for m in ("MAT_Stone", "MAT_White", "MAT_Vermilion", "MAT_Ink", "MAT_Lamp"):
        P.mi(m)
    P.cyl((0, 0.8, 0), 4.6, 4.2, 1.8, 'y', "MAT_Stone", 10)
    y = 1.7
    r0 = 3.0
    for i in range(6):
        r1 = r0 - 0.22
        P.cyl((0, y + 1.6, 0), r0, r1, 3.2, 'y', "MAT_White" if i % 2 == 0 else "MAT_Vermilion", 24)
        y += 3.2
        r0 = r1
    P.cyl((0, y + 0.15, 0), 2.6, 2.6, 0.3, 'y', "MAT_Ink", 24)
    for k in range(20):
        a = math.tau * k / 20
        P.cyl((math.cos(a) * 2.45, y + 0.8, math.sin(a) * 2.45), 0.05, 0.05, 1.0, 'y', "MAT_Ink", 5)
    P.cyl((0, y + 1.35, 0), 2.5, 2.5, 0.09, 'y', "MAT_Ink", 24, False)
    P.cyl((0, y + 1.5, 0), 1.25, 1.25, 2.2, 'y', "MAT_Lamp", 16)
    for k in range(8):
        a = math.tau * k / 8
        P.cyl((math.cos(a) * 1.3, y + 1.5, math.sin(a) * 1.3), 0.07, 0.07, 2.3, 'y', "MAT_Ink", 6)
    P.cyl((0, y + 3.1, 0), 1.85, 0.2, 1.1, 'y', "MAT_Vermilion", 24)
    P.cyl((0, y + 3.95, 0), 0.08, 0.05, 0.7, 'y', "MAT_Ink", 8)
    for k in range(3):
        P.cube((0, 4.0 + k * 6.0, 2.82 - k * 0.42), (0.7, 1.1, 0.3), "MAT_Ink")


def crystal(seed):
    r = random.Random(seed * 7 + 2)
    P = Part("SM_Crystal_%02d" % seed)
    P.mi("MAT_Stone")
    for k in range(9):
        a = r.uniform(0, math.tau)
        rad = 0.0 if k == 0 else r.uniform(0.5, 1.9)
        base = Vector((math.cos(a) * rad, -0.3, math.sin(a) * rad))
        lean = Vector((math.cos(a) * rad * 0.28, 1.0, math.sin(a) * rad * 0.28)).normalized()
        h = 7.5 if k == 0 else r.uniform(1.6, 4.6)
        w = h * r.uniform(0.10, 0.16)
        u = lean.cross(Vector((0.3, 0, 1))).normalized()
        v = lean.cross(u).normalized()

        def ring(t, s):
            return [base + lean * (h * t) + (u * math.cos(math.tau * i / 6) + v * math.sin(math.tau * i / 6)) * w * s for i in range(6)]
        P.loft([ring(0, 0.85), ring(0.72, 1.0), ring(0.999, 0.04)], "MAT_Stone", True, True)
    ob = P.finish(bevel=0.02, bev_seg=1, bev_angle=25, smooth=20)
    paint_vc(ob, lambda p, n, mi: (1.0, smooth(2.0, 7.0, p.y), 0.35 + 0.65 * (0.5 + 0.5 * n3(p, 0.9, seed)), 1.0))
    bake_ao(ob, samples=8, dist=1.5, dense=0.5, floor=0.45)
    ob.name = "SM_Crystal_%02d" % seed
    return ob


def cliff(seed):
    """Tall layered rock wall with a notch at the top centre for the waterfall (front = +Z)."""
    r = random.Random(seed * 5 + 9)
    P = Part("SM_Cliff_%02d" % seed)
    P.mi("MAT_Stone")
    nx, ny = 34, 18
    W, H = 46.0, 26.0
    rows = []
    for j in range(ny + 1):
        t = j / ny
        row = []
        for i in range(nx + 1):
            u = i / nx * 2 - 1
            x = u * W / 2
            top = H * (1.0 - 0.55 * abs(u) ** 2.2)
            if abs(x) < 3.2:
                top -= 2.6
            y = top * t - 2.0 * (1 - t)
            strata = math.floor(y / 2.4) * 0.7
            z = 2.5 * n3(Vector((x, y * 0.35, seed)), 0.16, seed) + 1.4 * n3(Vector((x, y, 3.0)), 0.45, seed + 2)
            z += (strata % 1.6) - 7.0 * t * t - (1.6 if abs(x) < 3.0 else 0.0) + 7.0 * abs(u) ** 3
            row.append(Vector((x, y, z)))
        rows.append(row)
    rows.append([Vector((v.x * 0.92, v.y - 1.0, v.z - 9.0)) for v in rows[-1]])
    rows.append([Vector((v.x * 1.05, -3.0, v.z - 8.0)) for v in rows[-1]])
    vr = [[P.bm.verts.new(v) for v in row] for row in rows]
    for j in range(len(vr) - 1):
        for i in range(nx):
            P.bm.faces.new((vr[j][i], vr[j][i + 1], vr[j + 1][i + 1], vr[j + 1][i]))
    # close both flanks so the wall reads as solid rock from any side
    for side, rev in ((0, False), (nx, True)):
        col = [vr[j][side] for j in range(len(vr))]
        P.bm.faces.new(col[::-1] if rev else col)
    ob = P.finish(bevel=0.0, smooth=32)
    paint_vc(ob, lambda p, n, mi: (1.0, smooth(0.45, 0.85, n.y), 0.3 + 0.7 * (0.5 + 0.5 * n3(Vector((p.x, p.y * 3, p.z)), 0.22, seed)), 1.0))
    bake_ao(ob, samples=10, dist=4.0, dense=1.2, floor=0.35)
    ob.name = "SM_Cliff_%02d" % seed
    return ob


def obelisk(P):
    for m in ("MAT_Stone", "MAT_Gold"):
        P.mi(m)

    def sq(y, h):
        return [Vector((-h, y, -h)), Vector((h, y, -h)), Vector((h, y, h)), Vector((-h, y, h))]
    for k, (y, h) in enumerate(((0.0, 3.4), (0.7, 2.7), (1.4, 2.0))):
        P.loft([sq(y, h), sq(y + 0.7, h)], "MAT_Stone", True, True)
    P.loft([sq(2.1, 1.25), sq(17.0, 0.72)], "MAT_Stone", True, True)
    P.loft([sq(17.0, 0.72), sq(18.6, 0.02)], "MAT_Gold", True, True)
    for k in range(7):
        h = 1.25 - (1.25 - 0.72) * ((3.6 + k * 1.8 - 2.1) / 14.9)
        for s in (-1, 1):
            P.cube((0, 3.6 + k * 1.8, s * (h + 0.01)), (0.5, 0.9 - (k % 3) * 0.2, 0.05), "MAT_Gold")


def build_scenic():
    register_mats({
        "MAT_Foliage": dict(color=(0.5, 0.6, 0.3), rough=0.8),
        "MAT_Bark": dict(color=(0.25, 0.17, 0.11), rough=0.95),
        "MAT_Vermilion": dict(color=(0.62, 0.075, 0.04), rough=0.45),
        "MAT_Ink": dict(color=(0.025, 0.022, 0.028), rough=0.5, metal=0.2),
        "MAT_Gold": dict(color=(0.95, 0.66, 0.22), rough=0.28, metal=1.0),
        "MAT_Stone": dict(color=(0.42, 0.40, 0.38), rough=0.92),
        "MAT_White": dict(color=(0.82, 0.83, 0.86), rough=0.6),
        "MAT_Lamp": dict(color=(1.0, 0.72, 0.35), rough=0.3, emit=(1.0, 0.66, 0.28), emit_k=3.0),
    })
    for name, objs in (("sakura", lambda: [sakura(i) for i in (1, 2, 3)]),
                       ("palms", lambda: [palm(i) for i in (1, 2, 3)]),
                       ("torii", lambda: [flat_obj("Torii", torii, 0.05, 3.0)]),
                       ("lantern", lambda: [flat_obj("Lantern", lantern, 0.015, 0.8)]),
                       ("lighthouse", lambda: [flat_obj("Lighthouse", lighthouse, 0.03, 3.0)]),
                       ("crystals", lambda: [crystal(i) for i in (1, 2, 3)]),
                       ("cliff", lambda: [cliff(1)]),
                       ("obelisk", lambda: [flat_obj("Obelisk", obelisk, 0.05, 3.0)])):
        clear_scene()
        export_glb(objs(), name)


if __name__ == "__main__":
    reset()
    build_scenic()
