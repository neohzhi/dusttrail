import bpy, bmesh, math, random
from mathutils import Vector, noise
from lib import *
from props_nature import n3, smooth, saguaro, barrel_cactus, dead_tree

# vertex colour channels: R = AO, G = top mask (moss / snow / flowers), B = variation,
# A = 1 main surface (leaves, rock) / 0.5 light bark (birch) / 0 bark


def U(v):
    return Vector(v).normalized()


def card(P, base, dirv, upv, length, width, bend, m, segs=3, taper=0.12, lift=0.0):
    """Tapered curved strip (leaf / needle frond / grass blade). Width runs along dirv x upv; bend droops it."""
    dirv = U(dirv)
    side = dirv.cross(upv)
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side = side.normalized()
    rows = []
    for i in range(segs + 1):
        t = i / segs
        c = Vector(base) + dirv * (length * t) + Vector((0, -1, 0)) * (bend * t * t * length) + Vector((0, 1, 0)) * (lift * math.sin(t * math.pi) * length)
        w = width * (math.sin(min(1.0, 0.25 + t * 0.9) * math.pi * 0.5) * (1 - t) + taper * t * (1 - t) * 4 * 0.25) if t < 1.0 else 0.0
        w = max(w, 0.0)
        rows.append((P.bm.verts.new(c - side * w * 0.5), P.bm.verts.new(c + side * w * 0.5)))
    mi = P.mi(m)
    for i in range(segs):
        a, b = rows[i]
        c, d = rows[i + 1]
        try:
            f = P.bm.faces.new((a, b, d, c))
            f.material_index = mi
        except ValueError:
            pass


def blob(P, c, r, m, sub=2, squash=1.0, jag=0.25, seed=0.0):
    res = bmesh.ops.create_icosphere(P.bm, subdivisions=sub, radius=1.0)
    for v in res['verts']:
        d = v.co.normalized()
        rad = r * (1.0 + jag * n3(d, 1.8, seed) + 0.5 * jag * n3(d, 4.0, seed + 5))
        v.co = Vector((c[0] + d.x * rad, c[1] + d.y * rad * squash, c[2] + d.z * rad))
    mi = P.mi(m)
    for f in {f for v in res['verts'] for f in v.link_faces}:
        f.material_index = mi
    return res['verts']


# ============================================================ ROCKS
def chunk(r, scale, planes, sub=3, detail=0.045, strata=0.0, seed=0.0, flat_top=False):
    b = bmesh.new()
    bmesh.ops.create_icosphere(b, subdivisions=sub, radius=1.0)
    for v in b.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    for k in range(planes):
        nrm = Vector((r.uniform(-1, 1), r.uniform(-0.15, 1.0) if not (flat_top and k == 0) else 1.0, r.uniform(-1, 1))).normalized()
        ext = math.sqrt((nrm.x * scale[0]) ** 2 + (nrm.y * scale[1]) ** 2 + (nrm.z * scale[2]) ** 2)
        off = r.uniform(0.62, 0.86) * ext * (0.7 if (flat_top and k == 0) else 1.0)
        geom = b.verts[:] + b.edges[:] + b.faces[:]
        res = bmesh.ops.bisect_plane(b, geom=geom, dist=0.0001, plane_co=nrm * off, plane_no=nrm, clear_outer=True, clear_inner=False)
        cut = [e for e in res['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
        if cut:
            try:
                bmesh.ops.holes_fill(b, edges=cut, sides=0)
            except Exception:
                pass
    bmesh.ops.triangulate(b, faces=b.faces[:])
    bmesh.ops.subdivide_edges(b, edges=b.edges[:], cuts=1, use_grid_fill=True)
    b.normal_update()
    for v in b.verts:
        n = v.normal
        p = v.co
        d = fbm(Vector((p.x, p.y, p.z)) * 2.4, 3, seed=seed) * detail + (1.0 - abs(n3(p, 3.2, seed + 3))) ** 4 * detail * 0.7
        if strata > 0:
            d += strata * math.sin(p.y * 13.0 + n3(p, 1.5, seed) * 3.0) * 0.5
        v.co = p + n * d
    return b


def rock2(seed, kind):
    r = random.Random(seed * 17 + 3)
    P = Part("SM_Rock_%02d" % seed)
    P.mi("MAT_Rock")
    s0 = float(seed) * 9.1
    parts = []
    if kind == "boulder":
        parts.append((chunk(r, (1.0, 0.82, 0.94), 9, 3, 0.07, 0.0, s0), Vector()))
    elif kind == "angular":
        parts.append((chunk(r, (0.75, 1.15, 0.7), 7, 3, 0.06, 0.05, s0), Vector()))
    elif kind == "slab":
        for k in range(3):
            parts.append((chunk(r, (1.25 - k * 0.16, 0.30, 1.0 - k * 0.12), 6, 3, 0.04, 0.05, s0 + k, True), Vector((r.uniform(-0.12, 0.12), 0.22 + k * 0.52, r.uniform(-0.12, 0.12)))))
    elif kind == "round":
        b = bmesh.new()
        bmesh.ops.create_icosphere(b, subdivisions=4, radius=1.0)
        for v in b.verts:
            d = v.co.normalized()
            rad = 1.0 + 0.16 * n3(d, 1.3, s0) + 0.05 * n3(d, 4.0, s0 + 2)
            v.co = Vector((d.x * rad * 1.05, d.y * rad * 0.72, d.z * rad * 0.95))
        parts.append((b, Vector()))
    elif kind == "outcrop":
        parts.append((chunk(r, (0.85, 1.5, 0.7), 8, 3, 0.06, 0.07, s0), Vector()))
        parts.append((chunk(r, (0.55, 0.8, 0.5), 6, 3, 0.05, 0.05, s0 + 4), Vector((0.75, -0.25, 0.3))))
    else:   # scree: a pile of smaller chunks
        for k in range(5):
            sc = r.uniform(0.32, 0.55)
            parts.append((chunk(r, (sc * 1.1, sc * 0.8, sc), 7, 2, 0.04, 0.0, s0 + k),
                          Vector((r.uniform(-0.8, 0.8), sc * 0.55, r.uniform(-0.6, 0.6)))))
    for b, off in parts:
        for v in b.verts:
            v.co += off
        me = bpy.data.meshes.new("tmp")
        b.to_mesh(me)
        b.free()
        P.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    bm = P.bm
    ymin = min(v.co.y for v in bm.verts)
    for v in bm.verts:
        if v.co.y < ymin + 0.15:
            v.co.y = ymin + 0.15 + (v.co.y - ymin - 0.15) * 0.1
    ymin = min(v.co.y for v in bm.verts)
    for v in bm.verts:
        v.co.y -= ymin + 0.05
    for f in bm.faces:
        f.material_index = 0
    ob = P.finish(bevel=0.0, smooth=42)

    def col(p, n, mi):
        top = smooth(0.52, 0.86, n.y) * (0.45 + 0.55 * (n3(p, 3.0, s0) * 0.5 + 0.5))
        band = 0.5 + 0.5 * math.sin(p.y * (9.0 if kind in ("slab", "outcrop", "angular") else 4.0) + n3(p, 0.9, s0) * 3.2)
        grit = 0.5 + 0.5 * n3(p, 7.0, s0 + 9)
        return (1.0, top, min(1.0, 0.5 * band + 0.3 * grit + 0.2 * (0.5 + 0.5 * n3(p, 1.7, s0 + 1))), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=18, dist=1.2, dense=0.16, floor=0.18)
    ob.name = "SM_Rock_%02d" % seed
    return ob


# ============================================================ CONIFERS
def conifer2(seed, height=7.0, radius=2.0, tiers=9, snowy=False):
    r = random.Random(seed * 31 + 7)
    P = Part("SM_Tree_Conifer_%02d" % seed)
    P.mi("MAT_Foliage")
    P.mi("MAT_Bark")
    lean = Vector((r.uniform(-0.10, 0.10), 0, r.uniform(-0.10, 0.10)))
    rings = []
    segs = 10
    n = 8
    for i in range(segs):
        t = i / (segs - 1)
        c = Vector((lean.x * t * t, -0.3 + t * height * 0.97, lean.z * t * t))
        rad = 0.28 * (1 - t) ** 0.8 + 0.035 + (0.2 * max(0, 0.1 - t) / 0.1 if t < 0.1 else 0)
        rings.append([c + Vector((math.cos(a) * rad * (1 + 0.14 * math.sin(a * 3 + i)), 0, math.sin(a) * rad)) for a in [math.tau * k / n for k in range(n)]])
    P.loft(rings, "MAT_Bark", True, True)
    for ti in range(tiers):
        t = ti / (tiers - 1)
        y0 = height * (0.13 + 0.80 * t) + r.uniform(-0.08, 0.08)
        R = radius * (1.0 - 0.86 * t) * r.uniform(0.9, 1.08)
        nb = int(14 - 6 * t)
        a0 = r.uniform(0, math.tau)
        # dark inner cone so the crown reads solid
        P.lathe([(0.0001, y0 + height * 0.10), (R * 0.42, y0 + 0.02), (R * 0.12, y0 - 0.08)], "MAT_Foliage", c=(lean.x * (y0 / height) ** 2, 0, lean.z * (y0 / height) ** 2), axis='y', segs=9, cap=False)
        for k in range(nb):
            a = a0 + math.tau * (k + r.uniform(-0.25, 0.25)) / nb
            ln = R * r.uniform(0.78, 1.15)
            dirv = Vector((math.cos(a), r.uniform(-0.30, -0.06), math.sin(a)))
            base = Vector((lean.x * (y0 / height) ** 2, y0 + r.uniform(-0.05, 0.1), lean.z * (y0 / height) ** 2)) + Vector((math.cos(a), 0, math.sin(a))) * 0.10
            wd = max(0.35, ln * 0.62)
            card(P, base, dirv, Vector((0, 1, 0)), ln, wd, 0.20 + 0.16 * (1 - t), "MAT_Foliage", segs=3, taper=0.35, lift=0.04)
            # second, shorter layer above for thickness
            card(P, base + Vector((0, 0.11, 0)), Vector((math.cos(a + 0.18), -0.16, math.sin(a + 0.18))), Vector((0, 1, 0)), ln * 0.72, wd * 0.75, 0.22, "MAT_Foliage", segs=2, taper=0.35)
    P.merge_close(0.0004)
    ob = P.finish(bevel=0.0, smooth=85)
    s0 = seed * 7.1

    def col(p, nrm, mi):
        if mi == 1:
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 5.0, s0), 0.0)
        h = p.y / height
        top = (smooth(0.20, 0.7, nrm.y) * (0.65 + 0.35 * n3(p, 5.0, s0))) if snowy else 0.0
        var = 0.5 + 0.45 * n3(p, 3.0, s0) + 0.30 * (h - 0.5)
        return (1.0, top, min(1.0, max(0.0, var)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=14, dist=1.6, dense=0.5, floor=0.12)
    ob.name = "SM_Tree_Conifer_%02d" % seed
    return ob


# ============================================================ BROADLEAF TREES
def limb(P, pts, r0, r1, m, segs=6):
    n = len(pts)
    rings = []
    for i, p in enumerate(pts):
        t = i / (n - 1)
        rad = r0 + (r1 - r0) * t
        d = (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        u = d.cross(ref).normalized()
        w = d.cross(u).normalized()
        rings.append([p + (u * math.cos(a) + w * math.sin(a)) * rad * (1 + (0.12 if i == 0 else 0)) for a in [math.tau * k / segs for k in range(segs)]])
    P.loft(rings, m, True, True)


def leaf_puff(P, c, rad, seed, m="MAT_Foliage", cards=26, drop=0.35):
    blob(P, c, rad, m, 2, 0.95, 0.28, seed)
    r = random.Random(int(seed * 100))
    for k in range(cards):
        a = r.uniform(0, math.tau)
        e = r.uniform(-0.35, 0.9)
        d = Vector((math.cos(a) * math.cos(e), math.sin(e), math.sin(a) * math.cos(e)))
        base = Vector(c) + d * rad * 0.82
        card(P, base, d + Vector((0, -drop, 0)), Vector((0, 1, 0)), rad * 0.62, rad * 0.5, 0.4, m, segs=2, taper=0.3)


def oak(seed, height=6.5):
    r = random.Random(seed * 13 + 5)
    P = Part("SM_Tree_Oak_%02d" % seed)
    P.mi("MAT_Foliage")
    P.mi("MAT_Bark")
    lean = Vector((r.uniform(-0.2, 0.2), 0, r.uniform(-0.2, 0.2)))
    trunk = [Vector((lean.x * t * t, t * height * 0.45, lean.z * t * t)) for t in (0, 0.3, 0.7, 1.0)]
    limb(P, trunk, 0.34, 0.20, "MAT_Bark", 8)
    top = trunk[-1]
    nl = r.randint(4, 6)
    ends = []
    for k in range(nl):
        a = math.tau * k / nl + r.uniform(-0.3, 0.3)
        L = r.uniform(1.6, 2.5)
        e = top + Vector((math.cos(a) * L * 0.75, r.uniform(1.4, 2.6), math.sin(a) * L * 0.75))
        mid = top + (e - top) * 0.5 + Vector((0, 0.35, 0))
        limb(P, [top, mid, e], 0.15, 0.06, "MAT_Bark", 6)
        ends.append(e)
    for e in ends:
        leaf_puff(P, e + Vector((0, 0.5, 0)), r.uniform(1.15, 1.55), r.uniform(0, 50))
    leaf_puff(P, top + Vector((0, 2.6, 0)), 2.0, r.uniform(0, 50), cards=34)
    leaf_puff(P, top + Vector((0.4, 1.4, 0.3)), 1.5, r.uniform(0, 50), cards=26)
    P.merge_close(0.0004)
    ob = P.finish(bevel=0.0, smooth=88)
    s0 = seed * 4.4

    def col(p, n, mi):
        if mi == 1:
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 5, s0), 0.0)
        return (1.0, smooth(0.5, 0.9, n.y) * 0.35, 0.35 + 0.65 * (0.5 + 0.5 * n3(p, 2.3, s0)) + 0.1 * (p.y / height - 0.5), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=12, dist=1.6, dense=0.6, floor=0.2)
    ob.name = "SM_Tree_Oak_%02d" % seed
    return ob


def birch(seed, height=8.5):
    r = random.Random(seed * 19 + 11)
    P = Part("SM_Tree_Birch_%02d" % seed)
    P.mi("MAT_Foliage")
    P.mi("MAT_Bark")
    pts = [Vector((0.25 * math.sin(t * 3 + seed) * t, t * height * 0.78, 0.2 * math.cos(t * 2.4 + seed) * t)) for t in (0, 0.25, 0.5, 0.75, 1.0)]
    limb(P, pts, 0.16, 0.05, "MAT_Bark", 7)
    ends = []
    for k in range(5):
        a = r.uniform(0, math.tau)
        t0 = r.uniform(0.45, 0.9)
        base = pts[min(4, int(t0 * 4))]
        e = base + Vector((math.cos(a) * 1.1, r.uniform(0.5, 1.1), math.sin(a) * 1.1))
        limb(P, [base, (base + e) * 0.5, e], 0.05, 0.02, "MAT_Bark", 5)
        ends.append(e)
    for e in ends:
        leaf_puff(P, e + Vector((0, 0.3, 0)), r.uniform(0.7, 1.0), r.uniform(0, 50), cards=18, drop=0.7)
    leaf_puff(P, pts[-1] + Vector((0, 0.8, 0)), 1.0, r.uniform(0, 50), cards=20, drop=0.7)
    ob = P.finish(bevel=0.0, smooth=88)
    s0 = seed * 2.7

    def col(p, n, mi):
        if mi == 1:       # light bark with dark scars
            sc = 1.0 if (n3(p * Vector((1, 9, 1)), 2.0, s0) > 0.25) else 0.0
            return (1.0, 0.0, sc, 0.5)
        return (1.0, 0.0, 0.3 + 0.7 * (0.5 + 0.5 * n3(p, 2.5, s0)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=10, dist=1.2, dense=0.6, floor=0.25)
    ob.name = "SM_Tree_Birch_%02d" % seed
    return ob


def acacia(seed):
    r = random.Random(seed * 23 + 2)
    P = Part("SM_Tree_Acacia_%02d" % seed)
    P.mi("MAT_Foliage")
    P.mi("MAT_Bark")
    base = Vector((0, 0, 0))
    fork = Vector((0.4 * math.sin(seed), 2.6, 0.3 * math.cos(seed)))
    limb(P, [base, Vector((fork.x * 0.4, 1.2, fork.z * 0.4)), fork], 0.30, 0.18, "MAT_Bark", 8)
    for k in range(3):
        a = math.tau * k / 3 + r.uniform(0, 1)
        e = fork + Vector((math.cos(a) * 2.2, r.uniform(1.0, 1.8), math.sin(a) * 2.2))
        limb(P, [fork, fork + (e - fork) * 0.5 + Vector((0, 0.3, 0)), e], 0.14, 0.05, "MAT_Bark", 6)
        leaf_puff(P, e + Vector((0, 0.3, 0)), 1.7, r.uniform(0, 40), cards=22, drop=0.1)
        # flatten the crown
    for v in P.bm.verts:
        pass
    ob = P.finish(bevel=0.0, smooth=88)
    s0 = seed * 3.3

    def col(p, n, mi):
        if mi == 1:
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 5, s0), 0.0)
        return (1.0, 0.0, 0.3 + 0.7 * (0.5 + 0.5 * n3(p, 2.0, s0)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=10, dist=1.4, dense=0.6, floor=0.25)
    ob.name = "SM_Tree_Acacia_%02d" % seed
    return ob


def juniper(seed):
    r = random.Random(seed * 41 + 9)
    P = Part("SM_Tree_Juniper_%02d" % seed)
    P.mi("MAT_Foliage")
    P.mi("MAT_Bark")
    pts = [Vector((0.35 * math.sin(t * 5 + seed), t * 2.6, 0.35 * math.cos(t * 5 + seed))) for t in (0, 0.2, 0.45, 0.7, 1.0)]
    limb(P, pts, 0.26, 0.09, "MAT_Bark", 7)
    for k in range(4):
        a = r.uniform(0, math.tau)
        t0 = r.uniform(0.3, 0.8)
        b = pts[min(4, int(t0 * 4))]
        e = b + Vector((math.cos(a) * 0.9, r.uniform(0.2, 0.7), math.sin(a) * 0.9))
        limb(P, [b, (b + e) * 0.5, e], 0.08, 0.03, "MAT_Bark", 5)
        leaf_puff(P, e + Vector((0, 0.3, 0)), r.uniform(0.55, 0.85), r.uniform(0, 30), cards=14, drop=0.5)
    leaf_puff(P, pts[-1] + Vector((0, 0.4, 0)), 0.8, r.uniform(0, 30), cards=16, drop=0.5)
    ob = P.finish(bevel=0.0, smooth=88)
    s0 = seed * 5.1

    def col(p, n, mi):
        if mi == 1:
            return (1.0, 0.0, 0.5 + 0.5 * n3(p, 6, s0), 0.0)
        return (1.0, 0.0, 0.3 + 0.7 * (0.5 + 0.5 * n3(p, 2.0, s0)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=10, dist=1.0, dense=0.5, floor=0.25)
    ob.name = "SM_Tree_Juniper_%02d" % seed
    return ob


# ============================================================ PLANTS
def finish_plant(P, name, seed, flowers=False, ao_dist=0.7, top_snow=False, scale_h=1.0):
    P.merge_close(0.0004)
    ob = P.finish(bevel=0.0, smooth=88)
    s0 = seed * 1.7

    def col(p, n, mi):
        if mi == 1:
            return (1.0, smooth(0.35, 0.8, n.y) * 0.9 if top_snow else 0.0, 0.5 + 0.5 * n3(p, 5, s0), 0.0)
        if mi == 2:      # flower
            return (1.0, 1.0, 0.5, 1.0)
        top = max(smooth(0.55, 0.9, n.y) * 0.8, smooth(0.36, 0.56, p.y)) if top_snow else 0.0
        return (1.0, top, 0.25 + 0.75 * (0.5 + 0.5 * n3(p, 2.6, s0)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=10, dist=ao_dist, dense=0.5, floor=0.28)
    ob.name = name
    return ob


def plant_part(name):
    P = Part(name)
    P.mi("MAT_Foliage")
    P.mi("MAT_Bark")
    P.mi("MAT_Flower")
    return P


def shrub(seed, flowering=False):
    r = random.Random(seed * 7 + 1)
    P = plant_part("SM_Bush_Shrub_%02d" % seed)
    for cl in range(5):
        a = math.tau * cl / 5 + r.uniform(-0.3, 0.3)
        cx = math.cos(a) * 0.38 * (cl > 0)
        cz = math.sin(a) * 0.38 * (cl > 0)
        ch = r.uniform(0.55, 0.9)
        for k in range(26):
            aa = r.uniform(0, math.tau)
            e = r.uniform(0.15, 1.15)
            d = Vector((math.cos(aa) * math.cos(e), math.sin(e) * 0.9 + 0.1, math.sin(aa) * math.cos(e)))
            base = Vector((cx, 0.12 + ch * 0.3, cz)) + d * 0.1
            card(P, base, d * 0.9 + Vector((0, -0.05, 0)), Vector((0, 1, 0)), r.uniform(0.34, 0.55), r.uniform(0.17, 0.26), 0.35, "MAT_Foliage", segs=2, taper=0.25)
        P.tube([(cx, 0.0, cz), (cx * 1.1, ch * 0.4, cz * 1.1)], 0.018, "MAT_Bark", 4)
    if flowering:
        for k in range(16):
            aa = r.uniform(0, math.tau)
            e = r.uniform(0.2, 1.0)
            c = Vector((math.cos(aa) * math.cos(e) * 0.75, 0.45 + math.sin(e) * 0.7, math.sin(aa) * math.cos(e) * 0.75))
            nrm = U((c.x, c.y - 0.4, c.z))
            up = Vector((0, 1, 0)) if abs(nrm.y) < 0.9 else Vector((1, 0, 0))
            u = nrm.cross(up).normalized()
            w = nrm.cross(u).normalized()
            ring = [c + (u * math.cos(t) + w * math.sin(t)) * 0.075 for t in [math.tau * i / 6 for i in range(6)]]
            fc = P.bm.verts.new(c + nrm * 0.02)
            vs = [P.bm.verts.new(p) for p in ring]
            for i in range(6):
                try:
                    f = P.bm.faces.new((fc, vs[i], vs[(i + 1) % 6]))
                    f.material_index = 2
                except ValueError:
                    pass
    return finish_plant(P, P.name, seed, flowering)


def fern(seed):
    r = random.Random(seed * 3 + 8)
    P = plant_part("SM_Bush_Fern_%02d" % seed)
    for k in range(20):
        a = math.tau * k / 20 + r.uniform(-0.15, 0.15)
        d = Vector((math.cos(a), r.uniform(0.55, 1.0), math.sin(a)))
        card(P, Vector((0, 0.05, 0)) + Vector((math.cos(a), 0, math.sin(a))) * 0.05, d, Vector((0, 1, 0)), r.uniform(0.7, 1.2), r.uniform(0.15, 0.24), 0.75, "MAT_Foliage", segs=5, taper=0.2, lift=0.0)
    return finish_plant(P, P.name, seed, False, 0.5)


def tall_grass(seed):
    r = random.Random(seed * 5 + 6)
    P = plant_part("SM_Bush_Grass_%02d" % seed)
    for k in range(46):
        a = r.uniform(0, math.tau)
        rr = r.uniform(0.02, 0.35)
        d = Vector((math.cos(a) * r.uniform(0.15, 0.7), r.uniform(0.8, 1.0), math.sin(a) * r.uniform(0.15, 0.7)))
        card(P, Vector((math.cos(a) * rr, 0, math.sin(a) * rr)), d, Vector((0, 0, 1)) if abs(d.y) < 0.8 else Vector((1, 0, 0)), r.uniform(0.45, 0.95), 0.06, 0.5, "MAT_Foliage", segs=4, taper=0.1)
    return finish_plant(P, P.name, seed, False, 0.4)


def sage(seed):
    r = random.Random(seed * 11 + 4)
    P = plant_part("SM_Bush_Sage_%02d" % seed)
    for k in range(24):
        a = r.uniform(0, math.tau)
        sp = r.uniform(0.15, 0.55)
        h = r.uniform(0.55, 0.95)
        base = Vector((math.cos(a) * 0.05, 0.0, math.sin(a) * 0.05))
        tip = Vector((math.cos(a) * sp, h, math.sin(a) * sp))
        mid = (base + tip) * 0.5 + Vector((0, 0.04, 0))
        P.tube([base, mid, tip], 0.014, "MAT_Bark", 4)
        for j in range(7):
            t = 0.35 + 0.65 * j / 6
            pt = base + (tip - base) * t
            for side in (-1, 1):
                dd = Vector((math.cos(a + side * 1.2) * 0.7, 0.45, math.sin(a + side * 1.2) * 0.7))
                card(P, pt, dd, Vector((0, 1, 0)), 0.17, 0.045, 0.2, "MAT_Foliage", segs=1, taper=0.2)
    return finish_plant(P, P.name, seed, False, 0.5)


def agave(seed):
    r = random.Random(seed * 2 + 12)
    P = plant_part("SM_Bush_Agave_%02d" % seed)
    for ring, (n, elev, ln) in enumerate(((10, 0.35, 1.15), (8, 0.8, 0.95), (6, 1.2, 0.7))):
        for k in range(n):
            a = math.tau * k / n + ring * 0.4 + r.uniform(-0.1, 0.1)
            d = Vector((math.cos(a) * math.cos(elev * 0.9), math.sin(elev), math.sin(a) * math.cos(elev * 0.9)))
            card(P, Vector((0, 0.1 + ring * 0.12, 0)), d, Vector((0, 1, 0)), ln * r.uniform(0.9, 1.1), 0.36, 0.22, "MAT_Foliage", segs=4, taper=0.04)
    return finish_plant(P, P.name, seed, False, 0.6)


def tumble(seed):
    r = random.Random(seed * 13 + 1)
    P = plant_part("SM_Bush_Brush_%02d" % seed)
    for k in range(46):
        a = r.uniform(0, math.tau)
        e = r.uniform(-1.0, 1.0)
        d = Vector((math.cos(a) * math.sqrt(1 - e * e), e, math.sin(a) * math.sqrt(1 - e * e)))
        p0 = d * 0.12
        p1 = d * r.uniform(0.35, 0.5) + Vector((r.uniform(-0.1, 0.1), 0, r.uniform(-0.1, 0.1)))
        p2 = d * r.uniform(0.55, 0.7)
        P.tube([p0 + Vector((0, 0.6, 0)), p1 + Vector((0, 0.6, 0)), p2 + Vector((0, 0.6, 0))], 0.012, "MAT_Bark", 3)
    for v in P.bm.verts:
        if v.co.y < 0.02:
            v.co.y = 0.02
    return finish_plant(P, P.name, seed, False, 0.5)


def snow_shrub(seed):
    """Low evergreen mound with snow sitting on top (reads as a shrub from any distance; no bare spikes)."""
    r = random.Random(seed * 17 + 2)
    P = plant_part("SM_Bush_Winter_%02d" % seed)
    rx, ry = r.uniform(0.55, 0.72), r.uniform(0.42, 0.55)
    for k in range(5):
        a = k * math.tau / 5 + r.uniform(-0.3, 0.3)
        P.tube([Vector((0, 0, 0)), Vector((math.cos(a) * rx * 0.5, ry * 0.55, math.sin(a) * rx * 0.5))], 0.03, "MAT_Bark", 4)
    n = 120
    for k in range(n):
        t = (k + 0.5) / n                      # golden-angle dome so the mound has no holes
        el = math.asin(min(1.0, t))
        a = k * 2.39996 + r.uniform(-0.15, 0.15)
        d = Vector((math.cos(a) * math.cos(el), math.sin(el), math.sin(a) * math.cos(el)))
        c = Vector((d.x * rx * 0.72, 0.08 + d.y * ry * 0.8, d.z * rx * 0.72))
        card(P, c, d + Vector((0, 0.25, 0)), Vector((0, 1, 0)), r.uniform(0.2, 0.3), 0.15, 0.3, "MAT_Foliage", segs=2)
    return finish_plant(P, P.name, seed, False, 0.5, True)


def cactus_extra(seed):
    r = random.Random(seed)
    P = Part("SM_Cactus_Pear_%02d" % seed)
    P.mi("MAT_Cactus")
    P.mi("MAT_Bark")
    P.mi("MAT_Flower")
    pads = [(Vector((0, 0.35, 0)), 0.0, 0.0)]
    out = []

    def pad(c, ang, tilt):
        b = bmesh.new()
        bmesh.ops.create_icosphere(b, subdivisions=2, radius=1.0)
        for v in b.verts:
            v.co = Vector((v.co.x * 0.30, v.co.y * 0.36, v.co.z * 0.07))
        me = bpy.data.meshes.new("t")
        b.to_mesh(me)
        b.free()
        ob = bpy.data.objects.new("t", me)
        return me, c, ang, tilt
    for i in range(7):
        me, c, ang, tilt = pad(None, 0, 0)
        # transform manually
        base = Vector((r.uniform(-0.45, 0.45), 0.34 + (i % 3) * 0.32, r.uniform(-0.2, 0.2))) if i else Vector((0, 0.34, 0))
        rot = r.uniform(-0.6, 0.6)
        for v in me.vertices:
            x, y, z = v.co
            xr = x * math.cos(rot) - y * math.sin(rot)
            yr = x * math.sin(rot) + y * math.cos(rot)
            v.co = Vector((xr, yr, z)) + base
        P.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        for f in P.bm.faces:
            f.material_index = 0
    # fruit / flowers
    for k in range(5):
        c = Vector((r.uniform(-0.4, 0.4), 0.9 + r.uniform(0, 0.5), r.uniform(-0.2, 0.2)))
        blob(P, c, 0.055, "MAT_Flower", 1, 1.0, 0.1, k)
    ob = P.finish(bevel=0.0, smooth=80)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0 if mi == 2 else 0.0, 0.3 + 0.7 * (0.5 + 0.5 * n3(p, 5, seed)), 1.0))
    bake_ao(ob, samples=8, dist=0.5, dense=0.2, floor=0.3)
    ob.name = "SM_Cactus_Pear_%02d" % seed
    return ob


def build_nature2():
    register_mats({
        "MAT_Rock": dict(color=(0.55, 0.53, 0.50), rough=0.92),
        "MAT_Foliage": dict(color=(0.20, 0.38, 0.16), rough=0.9),
        "MAT_Bark": dict(color=(0.28, 0.20, 0.14), rough=0.95),
        "MAT_Cactus": dict(color=(0.30, 0.50, 0.28), rough=0.85),
        "MAT_Flower": dict(color=(0.95, 0.6, 0.7), rough=0.7),
    })
    clear_scene()
    kinds = ["boulder", "angular", "slab", "round", "outcrop", "scree"]
    export_glb([rock2(i + 1, kinds[i]) for i in range(6)], "rocks")
    clear_scene()
    export_glb([conifer2(s, h, rr, t) for s, h, rr, t in ((1, 7.2, 2.1, 9), (2, 5.8, 1.8, 8), (3, 8.2, 2.2, 10), (4, 6.4, 2.3, 8))], "conifers")
    clear_scene()
    export_glb([conifer2(s, h, rr, t, True) for s, h, rr, t in ((11, 7.2, 2.1, 9), (12, 5.8, 1.8, 8), (13, 8.2, 2.2, 10), (14, 6.4, 2.3, 8))], "conifers_snow")
    clear_scene()
    export_glb([oak(1), oak(2), oak(3)], "oaks")
    clear_scene()
    export_glb([birch(1), birch(2), birch(3)], "birches")
    clear_scene()
    export_glb([acacia(1), acacia(2)], "acacias")
    clear_scene()
    export_glb([juniper(1), juniper(2), juniper(3)], "junipers")
    clear_scene()
    export_glb([shrub(1), shrub(2), shrub(3, True), shrub(4, True), fern(1), fern(2), tall_grass(1), tall_grass(2)], "plants_green")
    clear_scene()
    export_glb([sage(1), sage(2), agave(1), agave(2), tumble(1), tumble(2), cactus_extra(1), cactus_extra(2)], "plants_dry")
    clear_scene()
    export_glb([snow_shrub(1), snow_shrub(2), snow_shrub(3)], "plants_snow")
    clear_scene()


if __name__ == "__main__":
    reset()
    build_nature2()
