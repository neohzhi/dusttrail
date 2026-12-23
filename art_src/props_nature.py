import bpy
import math, random, bmesh
from mathutils import Vector, noise
from lib import *


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def n3(p, f=1.0, s=0.0):
    return noise.noise(Vector((p.x * f + s, p.y * f + s * 1.3, p.z * f - s * 0.7)))


# ============================================================ ROCKS
def rock(seed, kind="round", sub=3):
    r = random.Random(seed)
    P = Part("SM_Rock_%02d" % seed)
    P.mi("MAT_Rock")
    bm = P.bm
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    sx, sy, sz = {"round": (1.0, 0.78, 0.95), "chunk": (1.0, 0.9, 0.85), "slab": (1.35, 0.42, 1.05),
                  "spire": (0.55, 1.6, 0.5), "wide": (1.25, 0.62, 1.0), "tall": (0.8, 1.15, 0.75)}[kind]
    sx *= r.uniform(0.9, 1.1)
    sz *= r.uniform(0.9, 1.1)
    s0 = r.uniform(0, 100)
    for v in bm.verts:
        d = v.co.normalized()
        lump = n3(d, 1.15, s0) * 0.34 + n3(d, 2.6, s0 + 9) * 0.14 + n3(d, 6.0, s0 + 3) * 0.04
        ridge = (1.0 - abs(n3(d, 2.1, s0 + 21))) ** 3 * 0.10
        rad = 1.0 + lump + ridge
        co = Vector((d.x * rad * sx, d.y * rad * sy, d.z * rad * sz))
        if kind in ("chunk", "spire", "tall"):
            # stepped strata / angular feel
            st = 0.16 if kind != "spire" else 0.3
            co.y = co.y * (1 - 0.35) + (round(co.y / st) * st) * 0.35
        v.co = co
    if kind in ("chunk", "spire", "slab", "tall"):
        # angular facets: clip with a few random planes and fill the holes
        for _ in range(4 if kind != "slab" else 2):
            nrm = Vector((r.uniform(-1, 1), r.uniform(-0.2, 1.0), r.uniform(-1, 1))).normalized()
            off = r.uniform(0.62, 0.8) * (sx if kind != "spire" else 0.5)
            geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
            res = bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0001, plane_co=nrm * off, plane_no=nrm,
                                         clear_outer=True, clear_inner=False)
            cut = [e for e in res['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
            if cut:
                try:
                    bmesh.ops.holes_fill(bm, edges=cut, sides=0)
                except Exception:
                    pass
    ymin = min(v.co.y for v in bm.verts)
    base = ymin * 0.55
    for v in bm.verts:
        if v.co.y < base:
            v.co.y = base + (v.co.y - base) * 0.12
    # drop so the base sits on y ~ 0 with a small bury
    ymin = min(v.co.y for v in bm.verts)
    for v in bm.verts:
        v.co.y -= ymin + 0.06
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    ob = P.finish(bevel=0.0, smooth=50)
    ymax = max(v.co.z for v in ob.data.vertices) or 1.0   # blender z == game y
    s0b = s0

    def col(p, n, mi):
        top = smooth(0.50, 0.86, n.y) * (0.55 + 0.45 * (n3(p, 3.5, s0b) * 0.5 + 0.5))
        var = 0.5 + 0.5 * n3(p * 1.0 + Vector((0, p.y * 3.0, 0)), 1.6, s0b + 4)
        band = 0.5 + 0.5 * math.sin(p.y * (7.5 if kind in ("chunk", "slab", "tall", "spire") else 3.0) + n3(p, 1.0, s0b) * 3.0)
        return (1.0, top, var * 0.6 + band * 0.4, 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=20, dist=1.6, dense=0.22)
    return ob


# ============================================================ TREES
def conifer(seed, height=6.4, radius=1.9, tiers=7, snowy=False):
    r = random.Random(seed)
    P = Part("SM_Tree_Conifer_%02d" % seed)
    fol = "MAT_Foliage"
    bark = "MAT_Bark"
    P.mi(fol)
    P.mi(bark)
    # trunk: tapered tube with slight lean
    pts = []
    rings = []
    n = 8
    segs = 9
    lean = Vector((r.uniform(-0.12, 0.12), 0, r.uniform(-0.12, 0.12)))
    for i in range(segs):
        t = i / (segs - 1)
        c = Vector((lean.x * t * t, -0.25 + t * height * 0.95, lean.z * t * t))
        rad = 0.30 * (1 - t) ** 0.8 + 0.05 + (0.18 * max(0, 0.12 - t) / 0.12 if t < 0.12 else 0)   # root flare
        ring = [c + Vector((math.cos(a) * rad * (1 + 0.12 * math.sin(a * 3 + i)), 0, math.sin(a) * rad * (1 + 0.12 * math.cos(a * 2)))) for a in [math.tau * k / n for k in range(n)]]
        rings.append(ring)
    P.loft(rings, bark, True, True)
    # foliage tiers: drooping skirts with ragged edges
    for ti in range(tiers):
        t = ti / (tiers - 1)
        y0 = height * (0.17 + 0.70 * t) + r.uniform(-0.1, 0.1)
        tr = radius * (1.0 - 0.80 * t) * r.uniform(0.9, 1.08)
        th = height * 0.30 * (1.0 - 0.35 * t)
        m = 15
        a0 = r.uniform(0, math.tau)
        rim = []
        mid = []
        inner = []
        apex = []
        for k in range(m):
            a = a0 + math.tau * k / m
            jag = r.uniform(0.78, 1.14) if k % 2 == 0 else r.uniform(0.55, 0.85)   # alternating long / short fronds
            droop = r.uniform(0.0, 0.16) * tr + (0.10 if k % 2 == 0 else 0.0)
            rim.append(Vector((math.cos(a) * tr * jag + lean.x * (y0 / height) ** 2, y0 - droop, math.sin(a) * tr * jag + lean.z * (y0 / height) ** 2)))
            mid.append(Vector((math.cos(a) * tr * 0.64 + lean.x * (y0 / height) ** 2, y0 + th * 0.32, math.sin(a) * tr * 0.64 + lean.z * (y0 / height) ** 2)))
            inner.append(Vector((math.cos(a) * tr * 0.30 + lean.x * (y0 / height) ** 2, y0 + th * 0.02, math.sin(a) * tr * 0.30 + lean.z * (y0 / height) ** 2)))
            apex.append(Vector((math.cos(a) * 0.03 + lean.x * ((y0 + th) / height) ** 2, y0 + th, math.sin(a) * 0.03 + lean.z * ((y0 + th) / height) ** 2)))
        P.loft([apex, mid, rim, inner], fol, True, True)
    ob = P.finish(bevel=0.0, smooth=70)
    s0 = seed * 7.1

    def col(p, nrm, mi):
        if mi == 1:       # bark
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 5.0, s0), 0.0)
        h = p.y / height
        top = (smooth(0.35, 0.8, nrm.y) * (0.75 + 0.25 * n3(p, 4.0, s0))) if snowy else 0.0
        var = 0.5 + 0.5 * n3(p, 2.2, s0) * 0.9 + 0.35 * (h - 0.5)
        return (1.0, top, min(1.0, max(0.0, var)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=16, dist=2.2, dense=0.2, floor=0.12)
    return ob


def dead_tree(seed, height=5.0):
    r = random.Random(seed)
    P = Part("SM_Tree_Dead_%02d" % seed)
    P.mi("MAT_Bark")
    n = 7
    segs = 8
    lean = Vector((r.uniform(-0.5, 0.5), 0, r.uniform(-0.5, 0.5)))
    rings = []
    trunk_pts = []
    for i in range(segs):
        t = i / (segs - 1)
        c = Vector((lean.x * t * t + 0.12 * math.sin(t * 5 + seed), t * height, lean.z * t * t))
        trunk_pts.append(c)
        rad = 0.26 * (1 - t) ** 0.7 + 0.03 + (0.12 * max(0, 0.1 - t) / 0.1 if t < 0.1 else 0)
        rings.append([c + Vector((math.cos(a) * rad, 0, math.sin(a) * rad)) for a in [math.tau * k / n for k in range(n)]])
    P.loft(rings, "MAT_Bark", True, True)
    for b in range(r.randint(4, 6)):
        t0 = r.uniform(0.35, 0.85)
        base = trunk_pts[min(segs - 1, int(t0 * (segs - 1)))]
        a = r.uniform(0, math.tau)
        d = Vector((math.cos(a) * 0.9, r.uniform(0.35, 0.8), math.sin(a) * 0.9)).normalized()
        L = r.uniform(0.9, 1.7) * (1.2 - t0)
        pts = [base, base + d * L * 0.5 + Vector((0, 0.1, 0)), base + d * L + Vector((0, 0.2, 0))]
        rr = 0.06 * (1.1 - t0)
        P.tube(pts, rr, "MAT_Bark", 6)
        # twig
        tp = pts[1]
        d2 = (d + Vector((r.uniform(-0.6, 0.6), 0.5, r.uniform(-0.6, 0.6)))).normalized()
        P.tube([tp, tp + d2 * L * 0.5], rr * 0.5, "MAT_Bark", 5)
    ob = P.finish(bevel=0.0, smooth=60)
    s0 = seed * 3.3
    paint_vc(ob, lambda p, nrm, mi: (1.0, smooth(0.6, 0.95, nrm.y) * 0.4, 0.5 + 0.5 * n3(p, 4.0, s0), 0.0))
    bake_ao(ob, samples=12, dist=1.2, dense=0.18)
    return ob


# ============================================================ CACTI
def ribbed_path(P, pts, radii, ribs, depth, m, segs=None, round_end=True):
    """Ribbed tube along a polyline with per-point radii; ends rounded."""
    segs = segs or ribs * 3
    pts = [Vector(p) for p in pts]
    # densify with Catmull-Rom-ish smoothing
    dense = []
    rad = []
    for i in range(len(pts) - 1):
        p0 = pts[max(0, i - 1)]
        p1 = pts[i]
        p2 = pts[i + 1]
        p3 = pts[min(len(pts) - 1, i + 2)]
        for k in range(6):
            t = k / 6
            q = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)
            dense.append(q)
            rad.append(radii[i] * (1 - t) + radii[i + 1] * t)
    dense.append(pts[-1])
    rad.append(radii[-1])
    if round_end:
        d = (dense[-1] - dense[-2]).normalized()
        R = rad[-1]
        for k in range(1, 5):
            a = (k / 4) * math.pi / 2
            dense.append(dense[-1 - (k - 1)] if False else pts[-1] + d * (math.sin(a) * R))
            rad.append(max(0.01, R * math.cos(a)))
    rings = []
    for i, p in enumerate(dense):
        d = (dense[min(len(dense) - 1, i + 1)] - dense[max(0, i - 1)]).normalized()
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        u = d.cross(ref).normalized()
        w = d.cross(u).normalized()
        ring = []
        for k in range(segs):
            a = math.tau * k / segs
            rr = rad[i] * (1.0 + depth * math.cos(a * ribs))
            ring.append(p + (u * math.cos(a) + w * math.sin(a)) * rr)
        rings.append(ring)
    P.loft(rings, m, False, True)
    # base cap
    try:
        P.bm.faces.new([P.bm.verts[i] for i in range(0)])  # no-op guard
    except Exception:
        pass


def saguaro(seed):
    r = random.Random(seed)
    P = Part("SM_Cactus_Saguaro_%02d" % seed)
    P.mi("MAT_Cactus")
    h = r.uniform(3.6, 5.2)
    ribbed_path(P, [(0, -0.1, 0), (0, h * 0.5, 0), (0, h, 0)], [0.42, 0.40, 0.34], 9, 0.10, "MAT_Cactus", 27)
    arms = r.choice([0, 1, 2, 2])
    for side in ([-1, 1] if arms == 2 else [r.choice([-1, 1])] if arms == 1 else []):
        ay = h * r.uniform(0.32, 0.55)
        reach = r.uniform(0.9, 1.35)
        up = r.uniform(0.9, 1.7)
        ribbed_path(P, [(side * 0.2, ay - 0.1, 0.0), (side * (reach * 0.7), ay, 0.0), (side * (reach + 0.15), ay + 0.35, 0.0), (side * (reach + 0.18), ay + up, 0.0)],
                    [0.22, 0.22, 0.2, 0.18], 8, 0.10, "MAT_Cactus", 24)
    ob = P.finish(bevel=0.0, smooth=80)
    s0 = seed * 2.2

    def col(p, nrm, mi):
        a = math.atan2(p.z, p.x)
        groove = 0.5 + 0.5 * math.cos(a * 9)
        return (1.0, 0.0, 0.35 + 0.5 * groove * 0.6 + 0.2 * n3(p, 2.0, s0), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=12, dist=1.0, dense=0.2)
    return ob


def barrel_cactus(seed):
    r = random.Random(seed)
    P = Part("SM_Cactus_Barrel_%02d" % seed)
    P.mi("MAT_Cactus")
    h = r.uniform(0.6, 1.0)
    R = h * 0.62
    prof = [(0.03, -0.02), (R * 0.7, 0.02), (R * 0.98, h * 0.3), (R, h * 0.55), (R * 0.82, h * 0.85), (R * 0.4, h * 0.97), (0.03, h)]
    rings = []
    ribs = 14
    for (rad, y) in prof:
        rings.append([Vector((math.cos(a) * rad * (1 + 0.12 * math.cos(a * ribs)), y, math.sin(a) * rad * (1 + 0.12 * math.cos(a * ribs)))) for a in [math.tau * k / 42 for k in range(42)]])
    P.loft(rings, "MAT_Cactus", True, True)
    ob = P.finish(bevel=0.0, smooth=80)

    def col(p, nrm, mi):
        a = math.atan2(p.z, p.x)
        return (1.0, 0.0, 0.3 + 0.5 * (0.5 + 0.5 * math.cos(a * 14)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=10, dist=0.5, dense=0.1)
    return ob


# ============================================================ HOODOO / MESA
def hoodoo(seed, height=9.0, radius=1.6, segs=30):
    r = random.Random(seed)
    P = Part("SM_Pillar_%02d" % seed)
    P.mi("MAT_Rock")
    rings = []
    s0 = seed * 5.7
    levels = 34
    # radius profile: wide base, necks and a mushroom cap
    ctrl = [(0.0, 1.35), (0.10, 1.05), (0.22, 0.78), (0.34, 0.9), (0.46, 0.66), (0.58, 0.72), (0.70, 0.55), (0.82, 0.62), (0.90, 0.95), (0.96, 1.12), (1.0, 0.7)]
    for li in range(levels + 1):
        t = li / levels
        for j in range(len(ctrl) - 1):
            if ctrl[j][0] <= t <= ctrl[j + 1][0]:
                f = (t - ctrl[j][0]) / (ctrl[j + 1][0] - ctrl[j][0])
                f = f * f * (3 - 2 * f)
                rr = ctrl[j][1] * (1 - f) + ctrl[j + 1][1] * f
                break
        y = t * height - 0.3
        ring = []
        for k in range(segs):
            a = math.tau * k / segs
            pp = Vector((math.cos(a), y * 0.35, math.sin(a)))
            rad = radius * rr * (1.0 + 0.16 * n3(pp, 1.4, s0) + 0.07 * n3(pp, 4.0, s0 + 7))
            # vertical strata ledges
            rad *= 1.0 + 0.05 * math.sin(y * 3.1 + n3(pp, 1.0, s0) * 4)
            ring.append(Vector((math.cos(a) * rad + 0.25 * math.sin(t * 2 + s0) * t, y, math.sin(a) * rad)))
        rings.append(ring)
    cap = rings[-1]
    cx = sum(c.x for c in cap) / len(cap)
    cz = sum(c.z for c in cap) / len(cap)
    for f, dy in ((0.86, 0.10), (0.62, 0.20), (0.34, 0.27), (0.1, 0.30)):
        rings.append([Vector((cx + (c.x - cx) * f, c.y + dy, cz + (c.z - cz) * f)) for c in cap])
    P.loft(rings, "MAT_Rock", True, True)
    ob = P.finish(bevel=0.0, smooth=55)

    def col(p, nrm, mi):
        band = 0.5 + 0.5 * math.sin(p.y * 4.2 + n3(p, 0.8, s0) * 5.0)
        band2 = 0.5 + 0.5 * math.sin(p.y * 11.0 + n3(p, 1.5, s0 + 2) * 3.0)
        topm = smooth(0.7, 0.95, nrm.y) * 0.8
        return (1.0, topm, 0.55 * band + 0.30 * band2 + 0.15 * (0.5 + 0.5 * n3(p, 3, s0)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=14, dist=2.5, dense=0.28)
    return ob


# ============================================================ BUSHES
def bush(seed, kind="shrub"):
    r = random.Random(seed)
    P = Part("SM_Bush_%02d" % seed)
    P.mi("MAT_Foliage")
    bm = P.bm
    nb = 3 if kind == "shrub" else 2
    for i in range(nb):
        res = bmesh.ops.create_icosphere(bm, subdivisions=1 if kind == "shrub" else 2, radius=1.0)
        s = r.uniform(0.45, 0.75) if i else 0.85
        off = Vector((r.uniform(-0.5, 0.5), 0, r.uniform(-0.5, 0.5))) if i else Vector((0, 0, 0))
        for v in res['verts']:
            d = v.co.normalized()
            rad = 1.0 + 0.25 * n3(d, 2.0, seed * 3 + i * 7)
            v.co = Vector((d.x * rad * s * 1.1 + off.x, d.y * rad * s * 0.72 + s * 0.55, d.z * rad * s * 1.1 + off.z))
    for v in bm.verts:
        if v.co.y < 0.05:
            v.co.y = 0.05
    ob = P.finish(bevel=0.0, smooth=90)
    s0 = seed * 1.9
    paint_vc(ob, lambda p, nrm, mi: (1.0, smooth(0.5, 0.9, nrm.y) * 0.3, 0.4 + 0.6 * (0.5 + 0.5 * n3(p, 3.0, s0)), 1.0))
    bake_ao(ob, samples=10, dist=0.8, dense=0.12, floor=0.25)
    return ob


def build_nature():
    mats = {
        "MAT_Rock": dict(color=(0.55, 0.53, 0.50), rough=0.92),
        "MAT_Foliage": dict(color=(0.20, 0.38, 0.16), rough=0.9),
        "MAT_Bark": dict(color=(0.28, 0.20, 0.14), rough=0.95),
        "MAT_Cactus": dict(color=(0.30, 0.50, 0.28), rough=0.85),
    }
    register_mats(mats)
    out = {}
    # rocks
    kinds = ["round", "chunk", "slab", "spire", "wide", "tall"]
    objs = [rock(i + 1, kinds[i], 4) for i in range(6)]
    for i, o in enumerate(objs):
        o.name = "SM_Rock_%02d" % (i + 1)
    export_glb(objs, "rocks")
    clear_scene()
    # conifers (plain + snowy share geometry types but separate files so snow caps exist)
    objs = [conifer(s, h, rr, t) for s, h, rr, t in ((1, 6.6, 1.9, 7), (2, 5.6, 1.7, 6), (3, 7.4, 2.0, 8), (4, 6.0, 2.1, 6))]
    export_glb(objs, "conifers")
    clear_scene()
    objs = [conifer(s, h, rr, t, snowy=True) for s, h, rr, t in ((11, 6.6, 1.9, 7), (12, 5.6, 1.7, 6), (13, 7.4, 2.0, 8), (14, 6.0, 2.1, 6))]
    export_glb(objs, "conifers_snow")
    clear_scene()
    objs = [saguaro(i) for i in (1, 2, 3, 4)] + [barrel_cactus(5), barrel_cactus(6)]
    export_glb(objs, "cacti")
    clear_scene()
    objs = [hoodoo(i, h, rr) for i, h, rr in ((1, 9.5, 1.7), (2, 11.0, 1.5), (3, 8.0, 1.9), (4, 12.0, 1.4))]
    export_glb(objs, "pillars")
    clear_scene()
    objs = [dead_tree(i, h) for i, h in ((1, 4.6), (2, 5.4), (3, 3.8))]
    export_glb(objs, "deadwood")
    clear_scene()
    objs = [bush(1), bush(2), bush(3), bush(4, "mound")]
    export_glb(objs, "bushes")
    clear_scene()


if __name__ == "__main__":
    reset()
    build_nature()
