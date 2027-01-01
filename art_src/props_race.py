import bpy, bmesh, math, random
from mathutils import Vector, Matrix
from lib import *
from trucks import box, slab
from props_nature import n3, smooth

RM = {
    "MAT_Carbon": dict(color=(0.07, 0.075, 0.09), rough=0.35, metal=0.6),
    "MAT_Steel": dict(color=(0.62, 0.64, 0.68), rough=0.32, metal=1.0),
    "MAT_Dark": dict(color=(0.02, 0.02, 0.025), rough=0.5, metal=0.3),
    "MAT_Trim": dict(color=(0.05, 0.05, 0.055), rough=0.8),
    "MAT_GateLED": dict(color=(0.2, 0.5, 1.0), rough=0.3, emit=(0.2, 0.5, 1.0), emit_k=1.0),
    "MAT_Glow": dict(color=(1.0, 0.78, 0.22), rough=0.3, emit=(1.0, 0.78, 0.22), emit_k=3.0),
    "MAT_Head": dict(color=(1.0, 0.92, 0.7), rough=0.1, emit=(1.0, 0.9, 0.65), emit_k=1.2),
    "MAT_Tail": dict(color=(0.9, 0.03, 0.02), rough=0.2, emit=(1.0, 0.05, 0.03), emit_k=1.4),
    "MAT_Hazard": dict(color=(0.95, 0.72, 0.05), rough=0.55),
    "MAT_White": dict(color=(0.85, 0.85, 0.82), rough=0.6),
    "MAT_Red": dict(color=(0.68, 0.07, 0.05), rough=0.55),
    "MAT_Orange": dict(color=(0.9, 0.35, 0.06), rough=0.5),
    "MAT_Rubber": dict(color=(0.025, 0.025, 0.028), rough=0.92),
    "MAT_Concrete": dict(color=(0.55, 0.54, 0.51), rough=0.95),
    "MAT_Wood": dict(color=(0.40, 0.27, 0.15), rough=0.92),
    "MAT_WoodDark": dict(color=(0.22, 0.15, 0.09), rough=0.95),
    "MAT_Canvas": dict(color=(0.78, 0.74, 0.62), rough=0.95),
    "MAT_Roof": dict(color=(0.30, 0.12, 0.09), rough=0.85),
    "MAT_Glass": dict(color=(0.04, 0.07, 0.09), rough=0.05, metal=0.2, emit=(0.9, 0.6, 0.2), emit_k=0.5),
    "MAT_Rock": dict(color=(0.55, 0.53, 0.50), rough=0.92),
    "MAT_Rust": dict(color=(0.42, 0.20, 0.10), rough=0.8, metal=0.4),
    "MAT_Blue": dict(color=(0.10, 0.25, 0.55), rough=0.5, metal=0.2),
    "MAT_Seat": dict(color=(0.75, 0.30, 0.08), rough=0.7),
    "MAT_Seat2": dict(color=(0.12, 0.12, 0.14), rough=0.7),
    "MAT_Flag": dict(color=(0.9, 0.3, 0.05), rough=0.8),
}
register_mats(RM)


def hring(y, hx, hz, r=0.1, n=3, dx=0.0, dz=0.0):
    pts = []
    r = min(r, hx * 0.9, hz * 0.9)

    def arc(cx, cz, a0, a1):
        return [(cx + math.cos(a0 + (a1 - a0) * i / n) * r, cz + math.sin(a0 + (a1 - a0) * i / n) * r) for i in range(n + 1)]
    for (x, z) in arc(hx - r, hz - r, 0, math.pi / 2) + arc(-hx + r, hz - r, math.pi / 2, math.pi) + arc(-hx + r, -hz + r, math.pi, 1.5 * math.pi) + arc(hx - r, -hz + r, 1.5 * math.pi, 2 * math.pi):
        pts.append(Vector((x + dx, y, z + dz)))
    return pts


def finish(P, bevel=0.01, seg=2, ao=True, ao_dist=0.6, dense=0.12, gray=True, smooth_a=40, samples=10, floor=0.3):
    P.merge_close(0.0005)
    ob = P.finish(bevel=bevel, bev_seg=seg, bev_angle=35, smooth=smooth_a)
    paint_vc(ob, lambda p, n, mi: (1.0, 0.0, 1.0, 1.0))
    if ao:
        bake_ao(ob, samples=samples, dist=ao_dist, dense=dense, floor=floor)
    if gray:
        ao_to_gray(ob)
    return ob


# ============================================================ GATE
def gate_parts():
    out = []
    # shaft: unit design height 10 m (the game scales Y), tapered carbon column with grooves
    P = Part("PylonShaft")
    for m in ("MAT_Carbon", "MAT_Dark", "MAT_Steel"):
        P.mi(m)
    rings = [hring(0.0, 0.75, 0.85, 0.16), hring(5.0, 0.70, 0.80, 0.16), hring(10.0, 0.66, 0.76, 0.16)]
    P.loft(rings, "MAT_Carbon", True, True)
    for sx in (-1, 1):
        for k in (-1, 0, 1):
            box(P, (sx * 0.0 + k * 0.35, 5.0, 0.80), (0.06, 9.4, 0.03), "MAT_Dark")       # front grooves
            box(P, (k * 0.35, 5.0, -0.80), (0.06, 9.4, 0.03), "MAT_Dark")
        break
    for k in range(10):
        for sx in (-1, 1):
            box(P, (sx * 0.74, 0.5 + k, 0.0), (0.04, 0.05, 1.5), "MAT_Dark")
    out.append(finish(P, 0.02, ao_dist=1.0, dense=0.4))
    out[-1].name = "PylonShaft"
    P = Part("PylonBase")
    for m in ("MAT_Concrete", "MAT_Hazard", "MAT_Steel", "MAT_Dark"):
        P.mi(m)
    P.loft([hring(-0.2, 1.7, 1.8, 0.12), hring(0.9, 1.45, 1.55, 0.12), hring(1.05, 1.0, 1.1, 0.1)], "MAT_Concrete", True, True)
    for sx in (-1, 1):
        for k in range(6):
            box(P, (sx * 1.2, 0.35, -1.45 + k * 0.58), (0.7, 0.26, 0.24), "MAT_Hazard" if k % 2 == 0 else "MAT_Dark", rot=(0, 0, 0))
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.cyl((sx * 1.25, 0.95, sz * 1.3), 0.06, 0.06, 0.08, 'y', "MAT_Steel", 8)
    box(P, (0, 0.45, 1.78), (1.6, 0.5, 0.05), "MAT_Dark")
    out.append(finish(P, 0.02, ao_dist=0.8, dense=0.2))
    out[-1].name = "PylonBase"
    P = Part("PylonCap")
    for m in ("MAT_Carbon", "MAT_Head", "MAT_Steel", "MAT_Dark"):
        P.mi(m)
    P.loft([hring(0.0, 0.95, 1.05, 0.12), hring(0.55, 0.9, 1.0, 0.14), hring(0.7, 0.75, 0.85, 0.14)], "MAT_Carbon", True, True)
    for sx in (-1, 1):
        box(P, (sx * 0.45, 0.45, 1.03), (0.28, 0.12, 0.05), "MAT_Head")
        box(P, (sx * 0.45, 0.45, -1.03), (0.28, 0.12, 0.05), "MAT_Head")
    P.tube([(0, 0.7, 0), (0, 1.9, 0)], 0.025, "MAT_Steel", 6)
    out.append(finish(P, 0.015, ao_dist=0.6, dense=0.12))
    out[-1].name = "PylonCap"
    # truss: span 19.6 m, 1.15 m tall
    P = Part("Truss")
    for m in ("MAT_Carbon", "MAT_Steel", "MAT_Dark", "MAT_Head", "MAT_Hazard", "MAT_Tail", "MAT_White"):
        P.mi(m)
    W = 19.6
    box(P, (0, 0.0, 0.0), (W, 1.0, 0.7), "MAT_Carbon")
    for zz in (-0.62, 0.62):
        for y in (-0.5, 0.5):
            P.tube([(-W / 2, y, zz), (W / 2, y, zz)], 0.07, "MAT_Steel", 8)
    nseg = 28
    for k in range(nseg + 1):
        x = -W / 2 + W * k / nseg
        for zz in (-0.62, 0.62):
            P.tube([(x, -0.5, zz), (x, 0.5, zz)], 0.032, "MAT_Steel", 5)
            if k < nseg:
                x2 = x + W / nseg
                a, b = ((x, -0.5), (x2, 0.5)) if k % 2 == 0 else ((x, 0.5), (x2, -0.5))
                P.tube([(a[0], a[1], zz), (b[0], b[1], zz)], 0.028, "MAT_Steel", 5)
    # front sponsor panel + LED slot + hazard end caps
    box(P, (0, 0.0, 0.40), (W - 3.0, 0.82, 0.05), "MAT_Dark")
    for k in range(12):
        box(P, (-6.2 + k * 1.13, 0.0, 0.43), (0.55, 0.55, 0.012), "MAT_Carbon")
    for sx in (-1, 1):
        box(P, (sx * (W / 2 - 0.4), 0.0, 0.0), (0.8, 1.15, 0.9), "MAT_Carbon")
        for k in range(4):
            box(P, (sx * (W / 2 - 0.4), -0.45 + k * 0.3, 0.46), (0.7, 0.14, 0.02), "MAT_Hazard" if k % 2 == 0 else "MAT_Dark")
        # speakers + floodlights hanging below
        box(P, (sx * (W / 2 - 2.0), -0.95, 0.0), (0.5, 0.7, 0.45), "MAT_Dark")
        P.cyl((sx * (W / 2 - 2.0), -0.95, 0.24), 0.17, 0.12, 0.05, 'z', "MAT_Steel", 12)
    for k in range(7):
        x = -7.5 + k * 2.5
        box(P, (x, -0.75, 0.2), (0.34, 0.24, 0.30), "MAT_Dark", rot=(25, 0, 0))
        box(P, (x, -0.80, 0.34), (0.26, 0.16, 0.03), "MAT_Head", rot=(25, 0, 0))
    P.cyl((0, -0.7, 0), 0.15, 0.15, 0.4, 'y', "MAT_Dark", 10)      # timing camera pod
    box(P, (0, -0.95, 0.0), (0.3, 0.2, 0.3), "MAT_Dark")
    P.cyl((0, -0.95, 0.16), 0.07, 0.07, 0.03, 'z', "MAT_Tail", 8)
    out.append(finish(P, 0.012, ao_dist=0.7, dense=0.25, samples=8))
    out[-1].name = "Truss"
    # LED strips (unit length; game scales and swaps the material)
    P = Part("LedShaft")
    P.mi("MAT_GateLED")
    box(P, (0, 5.0, 0), (0.14, 10.0, 0.14), "MAT_GateLED")
    ob = P.finish(bevel=0.02, smooth=60)
    out.append(ob)
    out[-1].name = "LedShaft"
    P = Part("LedBar")
    P.mi("MAT_GateLED")
    box(P, (0, 0, 0), (17.0, 0.16, 0.16), "MAT_GateLED")
    ob = P.finish(bevel=0.02, smooth=60)
    out.append(ob)
    out[-1].name = "LedBar"
    return out


# ============================================================ BEACON
def beacon_parts():
    out = []
    P = Part("BeaconBase")
    for m in ("MAT_Carbon", "MAT_Steel", "MAT_Hazard", "MAT_Dark", "MAT_Glow"):
        P.mi(m)
    # octagonal plinth with stepped chamfer
    def octring(y, r):
        return [Vector((math.cos(math.tau * k / 8 + math.pi / 8) * r, y, math.sin(math.tau * k / 8 + math.pi / 8) * r)) for k in range(8)]
    P.loft([octring(-0.3, 2.5), octring(0.25, 2.35), octring(0.42, 2.1), octring(0.7, 1.9)], "MAT_Carbon", True, True)
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        box(P, (math.cos(a) * 2.22, 0.27, math.sin(a) * 2.22), (0.5, 0.12, 0.12), "MAT_Hazard" if k % 2 == 0 else "MAT_Dark", rot=(0, -math.degrees(a) + 90, 0))
        P.cyl((math.cos(a) * 1.7, 0.74, math.sin(a) * 1.7), 0.06, 0.06, 0.06, 'y', "MAT_Steel", 8)
    # column: lathe with grooves
    prof = [(0.7, 0.7), (0.55, 0.9), (0.48, 1.5), (0.5, 2.4), (0.42, 3.4), (0.55, 3.55), (0.30, 3.7)]
    P.lathe(prof, "MAT_Carbon", segs=16, cap=True)
    for k in range(4):
        a = math.tau * k / 4
        box(P, (math.cos(a) * 0.5, 2.0, math.sin(a) * 0.5), (0.07, 2.3, 0.07), "MAT_Glow", rot=(0, -math.degrees(a), 0))
        # support fins
        box(P, (math.cos(a + math.pi / 4) * 0.75, 1.2, math.sin(a + math.pi / 4) * 0.75), (0.6, 1.0, 0.07), "MAT_Steel", rot=(0, -math.degrees(a + math.pi / 4) , 0))
    out.append(finish(P, 0.015, ao_dist=1.0, dense=0.14, samples=10))
    out[-1].name = "BeaconBase"
    # halo ring (game spins / pulses it)
    P = Part("BeaconHalo")
    P.mi("MAT_Glow")
    prof = []
    for k in range(10):
        a = math.tau * k / 10
        prof.append((1.45 + math.cos(a) * 0.10, math.sin(a) * 0.07))
    rings = []
    for i in range(40):
        t = math.tau * i / 40
        ring = []
        for (rr, hh) in prof:
            ring.append(Vector((math.cos(t) * rr, hh, math.sin(t) * rr)))
        rings.append(ring)
    rings.append(rings[0])
    P.loft(rings, "MAT_Glow", False, False)
    # tick marks
    for k in range(12):
        a = math.tau * k / 12
        box(P, (math.cos(a) * 1.55, 0.0, math.sin(a) * 1.55), (0.22, 0.2, 0.08), "MAT_Glow", rot=(0, -math.degrees(a), 0))
    ob = P.finish(bevel=0.0, smooth=70)
    out.append(ob)
    out[-1].name = "BeaconHalo"
    # crystal
    P = Part("BeaconCrystal")
    P.mi("MAT_Glow")
    top = Vector((0, 1.1, 0))
    bot = Vector((0, -1.1, 0))
    mid = [Vector((math.cos(math.tau * k / 6) * 0.55, 0.0, math.sin(math.tau * k / 6) * 0.55)) for k in range(6)]
    upper = [Vector((math.cos(math.tau * (k + 0.5) / 6) * 0.40, 0.45, math.sin(math.tau * (k + 0.5) / 6) * 0.40)) for k in range(6)]
    P.loft([[top] * 6 if False else [Vector((math.cos(math.tau * k / 6) * 0.02, 1.1, math.sin(math.tau * k / 6) * 0.02)) for k in range(6)], upper, mid,
            [Vector((math.cos(math.tau * (k + 0.5) / 6) * 0.40, -0.45, math.sin(math.tau * (k + 0.5) / 6) * 0.40)) for k in range(6)],
            [Vector((math.cos(math.tau * k / 6) * 0.02, -1.1, math.sin(math.tau * k / 6) * 0.02)) for k in range(6)]], "MAT_Glow", True, True)
    ob = P.finish(bevel=0.0, smooth=20)
    out.append(ob)
    out[-1].name = "BeaconCrystal"
    return out


# ============================================================ TRACKSIDE
def tire(P, c, r=0.46, h=0.3, mat="MAT_Rubber", band=None):
    prof = [(r * 0.55, -h * 0.5), (r * 0.85, -h * 0.52), (r * 0.99, -h * 0.35), (r, 0.0), (r * 0.99, h * 0.35), (r * 0.85, h * 0.52), (r * 0.55, h * 0.5)]
    P.lathe(prof, mat, c=c, axis='y', segs=20, cap=False)
    P.lathe([(r * 0.55, h * 0.5), (r * 0.56, -h * 0.5)], mat, c=c, axis='y', segs=20, cap=False)
    if band:
        P.lathe([(r * 1.005, -h * 0.18), (r * 1.005, h * 0.18)], band, c=c, axis='y', segs=20, cap=False)


def trackside():
    out = []
    # tyre stack
    P = Part("TireStack")
    for m in ("MAT_Rubber", "MAT_Red", "MAT_White"):
        P.mi(m)
    for i, (dx, dz) in enumerate([(0, 0), (0.05, 0.02), (-0.03, 0.04), (0.02, -0.02)]):
        tire(P, (dx, 0.15 + i * 0.30, dz), 0.46, 0.30, "MAT_Rubber", "MAT_Red" if i % 2 == 0 else "MAT_White")
    for dx in (-0.9, 0.9):
        for i in range(2):
            tire(P, (dx, 0.15 + i * 0.30, 0.0), 0.46, 0.30, "MAT_Rubber", "MAT_White" if i == 0 else "MAT_Red")
    out.append(finish(P, 0.0, ao_dist=0.5, dense=0.12, smooth_a=70))
    out[-1].name = "TireStack"
    # jersey barrier (3 m)
    P = Part("Barrier")
    for m in ("MAT_Concrete", "MAT_Red", "MAT_White", "MAT_Dark"):
        P.mi(m)
    for k in range(3):
        z = -1.0 + k
        rings = [[Vector(p) for p in ((-0.34, 0.0, z - 0.48), (0.34, 0.0, z - 0.48), (0.34, 0.0, z + 0.48), (-0.34, 0.0, z + 0.48))],
                 [Vector(p) for p in ((-0.30, 0.22, z - 0.48), (0.30, 0.22, z - 0.48), (0.30, 0.22, z + 0.48), (-0.30, 0.22, z + 0.48))],
                 [Vector(p) for p in ((-0.12, 0.70, z - 0.48), (0.12, 0.70, z - 0.48), (0.12, 0.70, z + 0.48), (-0.12, 0.70, z + 0.48))],
                 [Vector(p) for p in ((-0.10, 0.86, z - 0.47), (0.10, 0.86, z - 0.47), (0.10, 0.86, z + 0.47), (-0.10, 0.86, z + 0.47))]]
        P.loft(rings, "MAT_Concrete", True, True)
        for sx in (-1, 1):
            box(P, (sx * 0.19, 0.46, z), (0.015, 0.24, 0.9), "MAT_Red" if k % 2 == 0 else "MAT_White")
    out.append(finish(P, 0.015, ao_dist=0.5, dense=0.15))
    out[-1].name = "Barrier"
    # chevron sign (faces +Z)
    P = Part("Chevron")
    for m in ("MAT_Steel", "MAT_Hazard", "MAT_Dark", "MAT_White"):
        P.mi(m)
    for sx in (-1, 1):
        P.tube([(sx * 0.6, 0, 0), (sx * 0.6, 1.9, 0)], 0.035, "MAT_Steel", 8)
    box(P, (0, 1.55, 0.04), (1.55, 0.95, 0.04), "MAT_White")
    box(P, (0, 1.55, 0.065), (1.45, 0.85, 0.02), "MAT_Hazard")
    for sy in (-1, 1):
        box(P, (-0.14 * 0 + 0.0, 1.55 + sy * 0.17, 0.09), (0.74, 0.14, 0.02), "MAT_Dark", rot=(0, 0, -sy * 30))
    out.append(finish(P, 0.008, ao_dist=0.4, dense=0.1))
    out[-1].name = "Chevron"
    # flag pole + wavy flag
    P = Part("Flag")
    for m in ("MAT_Steel", "MAT_Flag", "MAT_White"):
        P.mi(m)
    P.cyl((0, 3.0, 0), 0.05, 0.035, 6.0, 'y', "MAT_Steel", 8)
    P.lathe([(0.0001, 6.0), (0.07, 6.0), (0.06, 6.1), (0.0001, 6.18)], "MAT_Steel", segs=8)
    rings = []
    for i in range(10):
        t = i / 9
        x = t * 1.7
        z = math.sin(t * 5.5) * 0.14 * t
        rings.append([Vector((x, 5.9, z)), Vector((x, 5.9 - 0.9 * (1 - 0.15 * t), z + 0.02 * math.sin(t * 6)))])
    # quad strip (two-sided via two lofts)
    P.loft([[r[0], r[1]] for r in rings], "MAT_Flag", False, False)
    P.loft([[r[1], r[0]] for r in rings], "MAT_Flag", False, False)
    ob = finish(P, 0.0, ao=False, smooth_a=80)
    out.append(ob)
    out[-1].name = "Flag"
    # light tower
    P = Part("LightTower")
    for m in ("MAT_Steel", "MAT_Dark", "MAT_Head", "MAT_Hazard"):
        P.mi(m)
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.tube([(sx * 0.35, 0, sz * 0.35), (sx * 0.12, 7.5, sz * 0.12)], 0.035, "MAT_Steel", 6)
    for k in range(8):
        y = 0.4 + k * 0.9
        w = 0.35 - 0.23 * (y / 7.5)
        for (a, b) in (((-w, -w), (w, -w)), ((w, -w), (w, w)), ((w, w), (-w, w)), ((-w, w), (-w, -w))):
            P.tube([(a[0], y, a[1]), (b[0], y, b[1])], 0.018, "MAT_Steel", 5)
    box(P, (0, 7.75, 0), (1.5, 0.9, 0.18), "MAT_Dark")
    for i in range(3):
        for j in range(2):
            box(P, (-0.5 + i * 0.5, 7.55 + j * 0.4, 0.1), (0.38, 0.30, 0.03), "MAT_Head")
    box(P, (0, 0.18, 0), (0.9, 0.36, 0.9), "MAT_Hazard")
    out.append(finish(P, 0.008, ao_dist=0.7, dense=0.2, samples=8))
    out[-1].name = "LightTower"
    # billboard
    P = Part("Billboard")
    for m in ("MAT_Steel", "MAT_Dark", "MAT_Orange", "MAT_White", "MAT_Carbon"):
        P.mi(m)
    for sx in (-1, 1):
        P.tube([(sx * 3.0, 0, -0.2), (sx * 3.0, 5.4, -0.2)], 0.12, "MAT_Steel", 8)
        P.tube([(sx * 3.0, 1.2, -0.2), (sx * 3.0, 0.0, -1.4)], 0.07, "MAT_Steel", 6)
    box(P, (0, 4.6, 0.0), (8.2, 3.6, 0.22), "MAT_Carbon")
    box(P, (0, 4.6, 0.13), (7.8, 3.2, 0.05), "MAT_Dark")
    # simple graphic: slanted orange blocks + white bar (reads as a race sponsor graphic)
    for k in range(5):
        box(P, (-2.7 + k * 1.1, 4.7, 0.17), (0.55, 2.2, 0.03), "MAT_Orange", rot=(0, 0, -18))
    box(P, (1.9, 4.9, 0.17), (2.6, 0.34, 0.03), "MAT_White")
    box(P, (1.9, 4.3, 0.17), (1.8, 0.2, 0.03), "MAT_White")
    for k in range(4):
        box(P, (-3.0 + k * 2.0, 6.55, 0.2), (0.5, 0.2, 0.3), "MAT_Dark")
    out.append(finish(P, 0.015, ao_dist=0.8, dense=0.3, samples=8))
    out[-1].name = "Billboard"
    # hay bale / cone
    P = Part("Cone")
    for m in ("MAT_Orange", "MAT_White", "MAT_Dark"):
        P.mi(m)
    P.lathe([(0.2, 0.0), (0.2, 0.04), (0.13, 0.05), (0.09, 0.45), (0.045, 0.7), (0.0001, 0.72)], "MAT_Orange", segs=14)
    P.lathe([(0.108, 0.3), (0.088, 0.46)], "MAT_White", segs=14, cap=False)
    box(P, (0, 0.02, 0), (0.42, 0.04, 0.42), "MAT_Dark")
    out.append(finish(P, 0.0, ao_dist=0.3, dense=0.06, smooth_a=60))
    out[-1].name = "Cone"
    return out


# ============================================================ START AREA
def start_area():
    out = []
    P = Part("Grandstand")
    for m in ("MAT_Steel", "MAT_Seat", "MAT_Seat2", "MAT_Concrete", "MAT_Dark", "MAT_Roof", "MAT_White"):
        P.mi(m)
    W = 14.0
    tiers = 6
    for t in range(tiers):
        y = 0.35 + t * 0.5
        z = -t * 0.9
        box(P, (0, y - 0.18, z - 0.4), (W, 0.36 + t * 0.0, 0.9), "MAT_Concrete")
        box(P, (0, y + 0.02, z - 0.1), (W - 0.2, 0.04, 0.34), "MAT_Steel")
        for k in range(int(W * 2)):
            x = -W / 2 + 0.25 + k * 0.5
            box(P, (x, y + 0.22, z - 0.32), (0.42, 0.34, 0.1), "MAT_Seat" if (k // 4 + t) % 2 == 0 else "MAT_Seat2")
            box(P, (x, y + 0.08, z - 0.15), (0.42, 0.06, 0.32), "MAT_Seat" if (k // 4 + t) % 2 == 0 else "MAT_Seat2")
    for sx in (-1, 1):
        box(P, (sx * (W / 2), 1.6, -2.2), (0.08, 3.2, 5.2), "MAT_Steel")
    box(P, (0, 0.05, -2.2), (W + 0.2, 0.1, 5.6), "MAT_Concrete")
    for sx in (-5.5, -2.0, 2.0, 5.5):
        P.tube([(sx, 0, -5.0), (sx, 4.8, -5.0)], 0.08, "MAT_Steel", 8)
    # roof canopy (sloped slab)
    slab(P, (-W / 2 - 0.4, 4.8, -5.4), (W / 2 + 0.4, 4.8, -5.4), (W / 2 + 0.4, 3.9, 0.9), (-W / 2 - 0.4, 3.9, 0.9), -0.12, "MAT_Roof")
    box(P, (0, 4.2, 0.9), (W + 0.8, 0.12, 0.12), "MAT_White")
    out.append(finish(P, 0.0, ao_dist=1.0, dense=0.4, samples=8, floor=0.35))
    out[-1].name = "Grandstand"
    # pit tent
    P = Part("PitTent")
    for m in ("MAT_Steel", "MAT_White", "MAT_Red", "MAT_Dark", "MAT_Rubber", "MAT_Orange"):
        P.mi(m)
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.tube([(sx * 2.8, 0, sz * 2.8), (sx * 2.8, 2.7, sz * 2.8)], 0.05, "MAT_Steel", 8)
    for k in range(8):
        x0 = -3.2 + k * 0.8
        m = "MAT_Red" if k % 2 == 0 else "MAT_White"
        P.loft([[Vector((x0, 2.75, -3.2)), Vector((x0 + 0.8, 2.75, -3.2)), Vector((x0 + 0.8, 2.75, 3.2)), Vector((x0, 2.75, 3.2))],
                [Vector((x0 * 0.2, 3.5, -0.2)), Vector(((x0 + 0.8) * 0.2, 3.5, -0.2)), Vector(((x0 + 0.8) * 0.2, 3.5, 0.2)), Vector((x0 * 0.2, 3.5, 0.2))]], m, False, False)
    for k in range(8):
        z0 = -3.2 + k * 0.8
        m = "MAT_Red" if k % 2 == 0 else "MAT_White"
        box(P, (0, 2.55, z0 + 0.4), (6.6, 0.4, 0.8), "MAT_Dark" if False else m)
    box(P, (0, 1.2, -2.85), (5.6, 2.4, 0.05), "MAT_White")
    box(P, (-2.85, 1.2, 0), (0.05, 2.4, 5.6), "MAT_White")
    box(P, (0, 0.45, 2.0), (3.2, 0.9, 0.7), "MAT_Dark")        # tool bench
    for k in range(3):
        tire(P, (-1.9, 0.15 + k * 0.30, -2.3), 0.46, 0.30, "MAT_Rubber")
    for k in range(3):
        box(P, (1.8 + 0.0, 0.26 + k * 0.34, -2.4), (0.5, 0.3, 0.5), "MAT_Orange")
    out.append(finish(P, 0.0, ao_dist=0.9, dense=0.3, samples=8))
    out[-1].name = "PitTent"
    return out


# ============================================================ LANDMARKS
def lattice_mast(P, h, w0, w1, bays, rad=0.05, m="MAT_Steel"):
    def corner(k, y, w):
        a = math.tau * k / 3 + math.pi / 2
        return Vector((math.cos(a) * w, y, math.sin(a) * w))
    prev = None
    for b in range(bays + 1):
        y = h * b / bays
        w = w0 + (w1 - w0) * b / bays
        cs = [corner(k, y, w) for k in range(3)]
        if prev:
            for k in range(3):
                P.tube([prev[k], cs[k]], rad, m, 6)
                P.tube([prev[k], cs[(k + 1) % 3]], rad * 0.6, m, 5)
        for k in range(3):
            P.tube([cs[k], cs[(k + 1) % 3]], rad * 0.6, m, 5)
        prev = cs


def landmarks():
    out = []
    # watch tower
    P = Part("Watchtower")
    for m in ("MAT_Wood", "MAT_WoodDark", "MAT_Roof", "MAT_Steel", "MAT_Dark", "MAT_Glass"):
        P.mi(m)
    H = 8.5
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.tube([(sx * 1.9, -0.3, sz * 1.9), (sx * 1.2, H, sz * 1.2)], 0.14, "MAT_WoodDark", 8)
    for lvl in (2.2, 4.6, 7.0):
        f = 1.9 - (1.9 - 1.2) * (lvl / H)
        for (a, b) in (((-f, -f), (f, -f)), ((f, -f), (f, f)), ((f, f), (-f, f)), ((-f, f), (-f, -f))):
            P.tube([(a[0], lvl, a[1]), (b[0], lvl, b[1])], 0.07, "MAT_Wood", 6)
        for sx in (-1, 1):
            P.tube([(sx * f, lvl - 2.4, -f), (-sx * f, lvl, -f)], 0.05, "MAT_Wood", 5)
            P.tube([(sx * f, lvl - 2.4, f), (-sx * f, lvl, f)], 0.05, "MAT_Wood", 5)
    box(P, (0, H, 0), (3.2, 0.18, 3.2), "MAT_Wood")
    for k in range(4):
        a = k * math.pi / 2
        box(P, (math.cos(a) * 1.55, H + 0.55, math.sin(a) * 1.55), (3.2 if k % 2 else 0.1, 0.9, 0.1 if k % 2 else 3.2), "MAT_WoodDark")
    box(P, (0, H + 1.4, 0), (2.4, 1.8, 2.4), "MAT_Wood")
    box(P, (0, H + 1.5, 1.21), (1.6, 0.8, 0.04), "MAT_Glass")
    box(P, (0, H + 1.5, -1.21), (1.6, 0.8, 0.04), "MAT_Glass")
    P.loft([[Vector((-1.7, H + 2.3, -1.7)), Vector((1.7, H + 2.3, -1.7)), Vector((1.7, H + 2.3, 1.7)), Vector((-1.7, H + 2.3, 1.7))],
            [Vector((-0.05, H + 3.2, -0.05)), Vector((0.05, H + 3.2, -0.05)), Vector((0.05, H + 3.2, 0.05)), Vector((-0.05, H + 3.2, 0.05))]], "MAT_Roof", True, True)
    for k in range(14):                                       # ladder
        box(P, (-0.3, 0.3 + k * 0.55, 1.95 - k * 0.055), (0.5, 0.05, 0.05), "MAT_Wood")
    out.append(finish(P, 0.012, ao_dist=1.2, dense=0.35, samples=8))
    out[-1].name = "Watchtower"
    # cabin
    P = Part("Cabin")
    for m in ("MAT_Wood", "MAT_WoodDark", "MAT_Roof", "MAT_Concrete", "MAT_Glass", "MAT_Dark"):
        P.mi(m)
    for k in range(11):
        y = 0.25 + k * 0.26
        P.cyl((0, y, 3.0), 0.13, 0.13, 6.4, 'x', "MAT_Wood", 8)
        P.cyl((0, y, -3.0), 0.13, 0.13, 6.4, 'x', "MAT_Wood", 8)
        P.cyl((3.1, y, 0), 0.13, 0.13, 6.2, 'z', "MAT_Wood", 8)
        P.cyl((-3.1, y, 0), 0.13, 0.13, 6.2, 'z', "MAT_Wood", 8)
    box(P, (0, 0.1, 0), (6.4, 0.2, 6.4), "MAT_Concrete")
    gable = [[Vector((-3.7, 3.0, -3.7)), Vector((3.7, 3.0, -3.7)), Vector((3.7, 3.0, 3.7)), Vector((-3.7, 3.0, 3.7))]]
    P.loft([[Vector((-3.6, 2.95, -3.5)), Vector((3.6, 2.95, -3.5)), Vector((3.6, 2.95, 3.5)), Vector((-3.6, 2.95, 3.5))],
            [Vector((-3.6, 4.6, 0.0)), Vector((3.6, 4.6, 0.0)), Vector((3.6, 4.6, 0.0)), Vector((-3.6, 4.6, 0.0))]], "MAT_Roof", True, True)
    for x in (-3.0, 3.0):      # triangular gable ends, closing the open sides under the roof
        P.loft([[Vector((x - 0.1, 2.95, -3.25)), Vector((x - 0.1, 2.95, 3.25)), Vector((x - 0.1, 4.45, 0.13)), Vector((x - 0.1, 4.45, -0.13))],
                [Vector((x + 0.1, 2.95, -3.25)), Vector((x + 0.1, 2.95, 3.25)), Vector((x + 0.1, 4.45, 0.13)), Vector((x + 0.1, 4.45, -0.13))]], "MAT_Wood", True, True)
    box(P, (0, 1.0, 3.24), (0.9, 1.9, 0.06), "MAT_WoodDark")
    for x in (-2.0, 2.0):
        box(P, (x, 1.5, 3.24), (1.0, 0.9, 0.05), "MAT_Glass")
        box(P, (x, 1.5, 3.27), (1.2, 0.08, 0.03), "MAT_WoodDark")
    box(P, (2.2, 4.8, -1.2), (0.7, 2.2, 0.7), "MAT_Concrete")     # chimney
    box(P, (0, 0.18, 4.3), (6.0, 0.16, 2.0), "MAT_Wood")           # porch
    for sx in (-2.6, 2.6):
        P.tube([(sx, 0.2, 5.1), (sx, 2.8, 5.1)], 0.09, "MAT_WoodDark", 7)
    # porch roof: the posts now carry something, with a beam along the front
    P.tube([(-2.9, 2.75, 5.1), (2.9, 2.75, 5.1)], 0.08, "MAT_WoodDark", 7)
    P.loft([[Vector((-3.1, 2.98, 3.2)), Vector((3.1, 2.98, 3.2)), Vector((3.1, 2.78, 5.35)), Vector((-3.1, 2.78, 5.35))],
            [Vector((-3.1, 3.08, 3.2)), Vector((3.1, 3.08, 3.2)), Vector((3.1, 2.88, 5.35)), Vector((-3.1, 2.88, 5.35))]], "MAT_Roof", True, True)
    # overlapping shingle courses on both pitches, ridge beam and bargeboards
    for side in (-1.0, 1.0):
        for k in range(7):
            t0, t1 = k / 7.0, (k + 1.25) / 7.0
            z0, z1 = side * 3.55 * (1.0 - t0), side * 3.55 * max(0.0, 1.0 - t1)
            y0, y1 = 2.99 + 1.65 * t0, 2.965 + 1.65 * min(t1, 1.0)
            P.loft([[Vector((-3.66, y0, z0)), Vector((3.66, y0, z0)), Vector((3.66, y1, z1)), Vector((-3.66, y1, z1))],
                    [Vector((-3.66, y0 + 0.07, z0)), Vector((3.66, y0 + 0.07, z0)), Vector((3.66, y1 + 0.02, z1)), Vector((-3.66, y1 + 0.02, z1))]], "MAT_Roof", True, True)
        for x in (-3.68, 3.68):
            P.tube([(x, 2.96, side * 3.58), (x, 4.66, 0.0)], 0.075, "MAT_WoodDark", 6)
    P.tube([(-3.72, 4.67, 0.0), (3.72, 4.67, 0.0)], 0.1, "MAT_WoodDark", 8)
    # corner posts hide the log ends
    for x in (-3.1, 3.1):
        for z in (-3.0, 3.0):
            P.tube([(x, 0.18, z), (x, 2.98, z)], 0.19, "MAT_WoodDark", 8)
    # window frames, mullions, sills and shutters; door frame and handle
    for x in (-2.0, 2.0):
        for y in (1.02, 1.98):
            box(P, (x, y, 3.27), (1.18, 0.1, 0.08), "MAT_WoodDark")
        for dx in (-0.54, 0.0, 0.54):
            box(P, (x + dx, 1.5, 3.28), (0.08, 1.0, 0.05), "MAT_WoodDark")
        box(P, (x, 0.95, 3.33), (1.34, 0.07, 0.2), "MAT_Wood")
        for dx in (-0.82, 0.82):
            box(P, (x + dx, 1.5, 3.25), (0.34, 1.02, 0.06), "MAT_Roof")
    for dx in (-0.52, 0.52):
        box(P, (dx, 1.05, 3.27), (0.12, 2.0, 0.1), "MAT_Wood")
    box(P, (0, 2.08, 3.27), (1.18, 0.14, 0.1), "MAT_Wood")
    box(P, (0.28, 1.0, 3.31), (0.07, 0.16, 0.06), "MAT_Dark")
    # stone chimney cap, porch step and a woodpile against the side wall
    box(P, (2.2, 5.98, -1.2), (0.92, 0.16, 0.92), "MAT_Concrete")
    box(P, (2.2, 6.14, -1.2), (0.42, 0.18, 0.42), "MAT_Dark")
    box(P, (0, 0.06, 5.34), (2.0, 0.12, 0.34), "MAT_Wood")
    for row, n in enumerate((8, 7, 6)):
        for i in range(n):
            P.cyl((3.45, 0.3 + row * 0.2, -1.9 + row * 0.11 + i * 0.22), 0.105, 0.105, 0.55, 'x', "MAT_Wood" if (i + row) % 3 else "MAT_WoodDark", 7)
    out.append(finish(P, 0.012, ao_dist=1.0, dense=0.4, samples=8))
    out[-1].name = "Cabin"
    # radio mast
    P = Part("RadioMast")
    for m in ("MAT_Steel", "MAT_Red", "MAT_White", "MAT_Dark", "MAT_Concrete", "MAT_Tail"):
        P.mi(m)
    lattice_mast(P, 34.0, 1.6, 0.35, 12, 0.07)
    for k in range(12):
        if k % 2 == 0:
            P.lathe([(1.6 - (1.25 * (k + 0.5) / 12) + 0.08, 34 * k / 12 + 0.0), (1.6 - (1.25 * (k + 0.5) / 12) + 0.08, 34 * (k + 1) / 12)], "MAT_Red", segs=3, cap=False)
    for k in range(3):
        a = math.tau * k / 3
        P.cyl((math.cos(a) * 0.9, 24 - k * 3, math.sin(a) * 0.9), 0.0, 0.0, 0.0, 'y', "MAT_Dark", 3) if False else None
        P.cyl((math.cos(a) * 0.8 + math.cos(a) * 0.45, 22.0 + k * 3.5, math.sin(a) * 0.8 + math.sin(a) * 0.45), 0.55, 0.55, 0.12, 'x' if k != 1 else 'z', "MAT_White", 16)
    P.tube([(0, 34, 0), (0, 38.5, 0)], 0.05, "MAT_Steel", 6)
    P.cyl((0, 38.6, 0), 0.14, 0.14, 0.24, 'y', "MAT_Tail", 10)
    box(P, (0, 0.3, 0), (4.0, 0.6, 4.0), "MAT_Concrete")
    box(P, (2.6, 0.9, 0.0), (1.8, 1.8, 1.8), "MAT_White")
    out.append(finish(P, 0.0, ao_dist=1.5, dense=0.5, samples=6, floor=0.5))
    out[-1].name = "RadioMast"
    # pump jack
    P = Part("PumpJack")
    for m in ("MAT_Rust", "MAT_Steel", "MAT_Dark", "MAT_Blue", "MAT_Concrete"):
        P.mi(m)
    box(P, (0, 0.18, 0), (3.8, 0.36, 1.6), "MAT_Concrete")
    box(P, (0.0, 0.55, 0.0), (3.2, 0.3, 0.9), "MAT_Blue")
    for sz in (-1, 1):
        P.tube([(-0.9, 0.7, sz * 0.5), (0.1, 3.6, sz * 0.12)], 0.09, "MAT_Blue", 6)
        P.tube([(0.9, 0.7, sz * 0.5), (0.1, 3.6, sz * 0.12)], 0.09, "MAT_Blue", 6)
    P.cyl((0.1, 3.6, 0.0), 0.16, 0.16, 0.7, 'z', "MAT_Steel", 10)
    # walking beam + horsehead
    P.tube([(-2.3, 3.75, 0.0), (0.1, 3.7, 0.0), (2.0, 3.55, 0.0)], 0.12, "MAT_Blue", 8)
    P.loft([[Vector(p) for p in ((-2.35, 3.0, -0.18), (-2.35, 4.15, -0.18), (-2.35, 4.15, 0.18), (-2.35, 3.0, 0.18))],
            [Vector(p) for p in ((-1.95, 3.6, -0.14), (-1.95, 3.9, -0.14), (-1.95, 3.9, 0.14), (-1.95, 3.6, 0.14))]], "MAT_Blue", True, True)
    P.cyl((-2.0, 2.2, 0.0), 0.05, 0.05, 1.7, 'y', "MAT_Steel", 6)
    P.cyl((1.4, 1.1, 0.0), 0.9, 0.9, 0.12, 'z', "MAT_Rust", 20)
    P.tube([(1.4, 1.1, 0.12), (2.0, 3.45, 0.12)], 0.06, "MAT_Steel", 6)
    box(P, (1.4, 0.55, 0.0), (0.6, 0.6, 0.5), "MAT_Dark")
    P.cyl((-2.0, 0.6, 0.0), 0.12, 0.12, 1.2, 'y', "MAT_Steel", 8)
    P.cyl((-4.0, 0.75, 1.3), 0.9, 0.9, 2.2, 'x', "MAT_Rust", 16)        # storage tank
    out.append(finish(P, 0.01, ao_dist=1.0, dense=0.3, samples=8))
    out[-1].name = "PumpJack"
    # windmill
    P = Part("Windmill")
    for m in ("MAT_Steel", "MAT_White", "MAT_Red", "MAT_Dark", "MAT_Wood", "MAT_Blue"):
        P.mi(m)
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.tube([(sx * 1.2, 0, sz * 1.2), (sx * 0.4, 9.0, sz * 0.4)], 0.07, "MAT_Steel", 6)
    for lvl in range(1, 7):
        y = lvl * 1.4
        f = 1.2 - 0.8 * (y / 9.0)
        for (a, b) in (((-f, -f), (f, -f)), ((f, -f), (f, f)), ((f, f), (-f, f)), ((-f, f), (-f, -f))):
            P.tube([(a[0], y, a[1]), (b[0], y, b[1])], 0.04, "MAT_Steel", 5)
    P.cyl((0, 9.3, 0), 0.25, 0.25, 0.7, 'y', "MAT_Dark", 10)
    # rotor (axis along +Z): 18 blades on two rings
    for k in range(18):
        a = math.tau * k / 18
        c = Vector((math.cos(a) * 1.55, 9.55 + math.sin(a) * 1.55, 0.55))
        box(P, tuple(c), (0.16, 0.9, 0.04), "MAT_White" if k % 3 else "MAT_Steel", rot=(0, 0, math.degrees(a) - 90 + 20))
    for k in range(9):
        a = math.tau * k / 9
        P.tube([(0, 9.55, 0.55), (math.cos(a) * 2.1, 9.55 + math.sin(a) * 2.1, 0.55)], 0.02, "MAT_Steel", 4)
    P.cyl((0, 9.55, 0.55), 0.18, 0.18, 0.2, 'z', "MAT_Dark", 10)
    # tail
    P.tube([(0, 9.5, -0.2), (0, 9.5, -2.6)], 0.04, "MAT_Steel", 5)
    box(P, (0, 9.6, -3.0), (0.06, 1.2, 1.0), "MAT_Red")
    P.cyl((2.8, 1.4, 0.0), 1.1, 1.1, 2.8, 'y', "MAT_Blue", 18)      # tank
    out.append(finish(P, 0.0, ao_dist=1.2, dense=0.4, samples=6, floor=0.45))
    out[-1].name = "Windmill"
    return out


def rock_arch(seed=7):
    r = random.Random(seed)
    P = Part("RockArch")
    P.mi("MAT_Rock")
    segs = 36
    ringn = 22
    s0 = seed * 3.3
    span = 7.0
    H = 8.5
    rings = []
    for i in range(segs + 1):
        t = i / segs
        a = math.pi * t
        cx = -math.cos(a) * span
        cy = math.sin(a) * H
        # thicker at the feet, thinner at the crown
        rad = 2.6 - 1.0 * math.sin(a) + 0.35 * n3(Vector((t * 5, 0, 0)), 1.0, s0)
        ring = []
        for k in range(ringn):
            b = math.tau * k / ringn
            rr = rad * (1.0 + 0.22 * n3(Vector((cx * 0.3 + math.cos(b), cy * 0.3, math.sin(b))), 1.2, s0) + 0.08 * n3(Vector((cx + math.cos(b), cy, math.sin(b))), 3.0, s0 + 1))
            tx, ty = math.sin(a) * span, math.cos(a) * H
            tl = math.hypot(tx, ty)
            nx, ny = -ty / tl, tx / tl
            ring.append(Vector((cx + nx * math.cos(b) * rr, cy + ny * math.cos(b) * rr, math.sin(b) * rr * 1.25)))
        rings.append(ring)
    # pull the feet below ground
    for ring in (rings[0], rings[-1]):
        for v in ring:
            v.y -= 1.0
    P.loft(rings, "MAT_Rock", True, True)
    ob = P.finish(bevel=0.0, smooth=60)

    def col(p, n, mi):
        top = smooth(0.45, 0.85, n.y) * (0.5 + 0.5 * (n3(p, 2.0, s0) * 0.5 + 0.5))
        band = 0.5 + 0.5 * math.sin(p.y * 2.4 + n3(p, 0.7, s0) * 4)
        return (1.0, top, 0.55 * band + 0.45 * (0.5 + 0.5 * n3(p, 1.8, s0 + 3)), 1.0)
    paint_vc(ob, col)
    bake_ao(ob, samples=12, dist=3.0, dense=0.6)
    ob.name = "RockArch"
    return ob


def build_race():
    clear_scene()
    export_glb(gate_parts(), "gate")
    clear_scene()
    export_glb(beacon_parts(), "beacon")
    clear_scene()
    export_glb(trackside(), "trackside")
    clear_scene()
    export_glb(start_area(), "start_area")
    clear_scene()
    export_glb(landmarks(), "landmarks")
    clear_scene()
    export_glb([rock_arch()], "rock_arch")
    clear_scene()


if __name__ == "__main__":
    reset()
    build_race()
