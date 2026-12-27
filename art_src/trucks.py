import bpy, bmesh, math, random
from mathutils import Vector, Matrix
from lib import *

# Mirrors scripts/truck_defs.gd so the models match the physics / garage definitions 1:1.
TRUCKS = [
    dict(name="Scout", body=(1.8, 0.65, 3.7), cab=(1.5, 0.7, 1.4), cab_z=-0.3, wx=0.9, wz=1.3, wr=0.44, ww=0.32, style=0),
    dict(name="Ranger", body=(1.9, 0.7, 4.0), cab=(1.7, 0.75, 1.9), cab_z=-0.4, wx=0.95, wz=1.4, wr=0.48, ww=0.4, style=1),
    dict(name="Hauler", body=(2.1, 0.8, 4.8), cab=(1.9, 0.9, 1.6), cab_z=1.1, wx=1.08, wz=1.75, wr=0.58, ww=0.5, style=2),
    dict(name="Crawler", body=(1.9, 0.6, 3.5), cab=(1.5, 0.7, 1.4), cab_z=-0.2, wx=1.15, wz=1.3, wr=0.62, ww=0.5, style=3),
    dict(name="Buggy", body=(1.6, 0.45, 3.3), cab=(1.35, 0.78, 1.3), cab_z=-0.25, wx=1.0, wz=1.35, wr=0.48, ww=0.42, style=4),
    dict(name="Monster", body=(2.0, 0.75, 3.9), cab=(1.7, 0.8, 1.6), cab_z=0.05, wx=1.35, wz=1.55, wr=0.88, ww=0.7, style=5),
    dict(name="Rally", body=(1.9, 0.62, 4.1), cab=(1.6, 0.66, 1.8), cab_z=-0.2, wx=1.0, wz=1.42, wr=0.5, ww=0.36, style=6),
    dict(name="Nomad", body=(2.05, 0.8, 4.5), cab=(1.85, 0.92, 1.5), cab_z=0.75, wx=1.06, wz=1.62, wr=0.56, ww=0.44, style=7),
]

MATS = {
    "MAT_Paint": dict(color=(0.85, 0.30, 0.08), rough=0.32, metal=0.55, coat=1.0),
    "MAT_RoofPaint": dict(color=(0.85, 0.30, 0.08), rough=0.32, metal=0.55, coat=1.0),
    "MAT_RoofAccent": dict(color=(0.95, 0.95, 0.95), rough=0.35, metal=0.3),
    "MAT_Glass": dict(color=(0.03, 0.05, 0.07), rough=0.05, metal=0.2, alpha=0.7),
    "MAT_Trim": dict(color=(0.045, 0.045, 0.05), rough=0.78),
    "MAT_Dark": dict(color=(0.02, 0.02, 0.025), rough=0.45, metal=0.35),
    "MAT_Steel": dict(color=(0.62, 0.64, 0.68), rough=0.30, metal=1.0),
    "MAT_Chrome": dict(color=(0.85, 0.86, 0.9), rough=0.08, metal=1.0),
    "MAT_Rubber": dict(color=(0.02, 0.02, 0.022), rough=0.9),
    "MAT_Rim": dict(color=(0.14, 0.145, 0.16), rough=0.35, metal=0.95),
    "MAT_RimBright": dict(color=(0.75, 0.77, 0.82), rough=0.22, metal=1.0),
    "MAT_Interior": dict(color=(0.035, 0.035, 0.04), rough=0.9),
    "MAT_Head": dict(color=(1.0, 0.92, 0.7), rough=0.1, emit=(1.0, 0.9, 0.65), emit_k=1.0),
    "MAT_Tail": dict(color=(0.9, 0.03, 0.02), rough=0.2, emit=(1.0, 0.05, 0.03), emit_k=0.9),
    "MAT_LED": dict(color=(0.85, 0.95, 1.0), rough=0.1, emit=(0.85, 0.95, 1.0), emit_k=2.2),
    "MAT_Amber": dict(color=(1.0, 0.6, 0.1), rough=0.2, emit=(1.0, 0.65, 0.15), emit_k=1.8),
    "MAT_Red": dict(color=(0.7, 0.06, 0.05), rough=0.4, metal=0.4),
    "MAT_Wood": dict(color=(0.36, 0.24, 0.13), rough=0.9),
    "MAT_Canvas": dict(color=(0.20, 0.27, 0.18), rough=0.95),
    "MAT_Cargo": dict(color=(0.16, 0.26, 0.42), rough=0.6, metal=0.2),
    "MAT_Accent": dict(color=(0.95, 0.95, 0.95), rough=0.35, metal=0.3),
    "MAT_Glow": dict(color=(0.1, 0.85, 1.0), rough=0.3, emit=(0.1, 0.85, 1.0), emit_k=2.5),
    "MAT_Brass": dict(color=(0.75, 0.5, 0.12), rough=0.35, metal=1.0),
}
register_mats(MATS)


# ---------------------------------------------------------------- helpers
def rrect(z, hb, ht, y0, y1, r, n=3, dx=0.0):
    """Rounded-rect ring in the XY plane at depth z (game space). hb/ht = half width bottom/top."""
    r = min(r, (y1 - y0) * 0.45, ht * 0.9)
    pts = []
    corners = [(hb - r, y0 + r * 0.0, 0, hb, y0), (ht - r, y1 - r, 0, ht, y1)]
    # build corners counter-clockwise starting bottom-right
    def arc(cx, cy, a0, a1):
        out = []
        for i in range(n + 1):
            a = a0 + (a1 - a0) * i / n
            out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        return out
    br = arc(hb - r, y0 + r, -math.pi / 2, 0)
    tr = arc(ht - r, y1 - r, 0, math.pi / 2)
    tl = arc(-ht + r, y1 - r, math.pi / 2, math.pi)
    bl = arc(-hb + r, y0 + r, math.pi, 3 * math.pi / 2)
    for (x, y) in br + tr + tl + bl:
        pts.append(Vector((x + dx, y, z)))
    return pts


def slab(P, a, b, c, d, th, m):
    """Thin quad-slab (glass etc.): a,b,c,d corner points (game space), thickness along the quad normal."""
    a, b, c, d = [Vector(v) for v in (a, b, c, d)]
    nrm = (b - a).cross(d - a).normalized() * th
    P.loft([[a, b, c, d], [a + nrm, b + nrm, c + nrm, d + nrm]], m, True, True)


def box(P, c, s, m, rot=None):
    vs = P.cube(c, s, m)
    if rot:
        rx, ry, rz = [math.radians(a) for a in rot]
        M = Matrix.Translation(Vector(c)) @ Matrix.Rotation(ry, 4, 'Y') @ Matrix.Rotation(rx, 4, 'X') @ Matrix.Rotation(rz, 4, 'Z') @ Matrix.Translation(-Vector(c))
        for v in vs:
            v.co = M @ v.co
    return vs


def cyl_x(P, c, r, length, m, segs=14):
    P.cyl(c, r, r, length, 'x', m, segs)


def mirror_x(P, fn):
    for sx in (-1, 1):
        fn(sx)


# ---------------------------------------------------------------- wheels
def build_wheel(d):
    wr, ww = d["wr"], d["ww"]
    P = Part("SM_Wheel_" + d["name"])
    P.mi("MAT_Rubber")
    P.mi("MAT_Rim")
    rim_r = wr * 0.60
    # tyre carcass (lathe about X): profile (radius, axial)
    prof = [(rim_r * 0.995, -ww * 0.44), (wr * 0.80, -ww * 0.53), (wr * 0.94, -ww * 0.50), (wr * 0.985, -ww * 0.38),
            (wr * 0.998, -ww * 0.24), (wr, -ww * 0.10), (wr, ww * 0.10), (wr * 0.998, ww * 0.24), (wr * 0.985, ww * 0.38),
            (wr * 0.94, ww * 0.50), (wr * 0.80, ww * 0.53), (rim_r * 0.995, ww * 0.44)]
    P.lathe(prof, "MAT_Rubber", axis='x', segs=40, cap=False)
    # tread lugs: staggered blocks across the contact patch, plus shoulder lugs on the sidewall edge
    n = 26 if d["style"] != 3 else 22
    lw = ww * 0.30
    for i in range(n):
        for side in (-1, 1):
            a = math.tau * (i + (0.5 if side > 0 else 0.0)) / n
            c = Vector((side * ww * 0.2, math.cos(a) * (wr + 0.004), math.sin(a) * (wr + 0.004)))
            vs = P.cube((0, 0, 0), (lw, wr * 0.075 * 1.7, wr * 0.15), "MAT_Rubber")
            # tilt block (chevron) and place on the circumference
            M = Matrix.Translation(c) @ Matrix.Rotation(a - math.pi / 2, 4, 'X') @ Matrix.Rotation(side * 0.35, 4, 'Y')
            for v in vs:
                v.co = M @ v.co
        # shoulder lug
        a = math.tau * (i + 0.25) / n
        for side in (-1, 1):
            c = Vector((side * ww * 0.47, math.cos(a) * wr * 0.93, math.sin(a) * wr * 0.93))
            vs = P.cube((0, 0, 0), (ww * 0.07, wr * 0.07, wr * 0.15), "MAT_Rubber")
            M = Matrix.Translation(c) @ Matrix.Rotation(a - math.pi / 2, 4, 'X')
            for v in vs:
                v.co = M @ v.co
    # rim: dished barrel + lip
    rp = [(rim_r * 0.60, -ww * 0.30), (rim_r * 0.96, -ww * 0.40), (rim_r * 1.03, -ww * 0.45), (rim_r * 1.0, -ww * 0.34),
          (rim_r * 0.99, ww * 0.34), (rim_r * 1.03, ww * 0.45), (rim_r * 0.96, ww * 0.40), (rim_r * 0.60, ww * 0.30)]
    P.lathe(rp, "MAT_Rim", axis='x', segs=36, cap=False)
    # spokes (both faces): 6 for the road trucks, 8 chunky for crawler
    ns = 8 if d["style"] == 3 else 6
    for side in (-1, 1):
        for k in range(ns):
            a = math.tau * k / ns + 0.2
            c = Vector((side * ww * 0.33, 0, 0))
            L = rim_r * 0.92
            vs = P.cube((0, 0, 0), (ww * 0.11, L, rim_r * (0.16 if d["style"] != 3 else 0.12)), "MAT_Rim")
            M = Matrix.Translation(c + Vector((0, math.cos(a) * L * 0.5, math.sin(a) * L * 0.5))) @ Matrix.Rotation(a - math.pi / 2, 4, 'X')
            for v in vs:
                v.co = M @ v.co
        # hub + centre cap
        P.lathe([(0.0001, 0), (rim_r * 0.30, 0.0), (rim_r * 0.30, ww * 0.06 * side), (rim_r * 0.20, ww * 0.10 * side), (0.0001, ww * 0.10 * side)],
                "MAT_RimBright", c=(side * ww * 0.27, 0, 0), axis='x', segs=16, cap=True)
        for k in range(5):
            a = math.tau * k / 5
            P.cyl((side * (ww * 0.375), math.cos(a) * rim_r * 0.42, math.sin(a) * rim_r * 0.42), 0.018, 0.018, 0.03, 'x', "MAT_RimBright", 6)
    if d["style"] == 3:
        # beadlock ring with bolts on both faces
        for side in (-1, 1):
            P.lathe([(rim_r * 0.98, 0), (rim_r * 1.16, 0.0), (rim_r * 1.16, 0.02), (rim_r * 0.98, 0.02)], "MAT_RimBright", c=(side * ww * 0.44, 0, 0), axis='x', segs=40, cap=False)
            for k in range(20):
                a = math.tau * k / 20
                P.cyl((side * (ww * 0.455), math.cos(a) * rim_r * 1.07, math.sin(a) * rim_r * 1.07), 0.012, 0.012, 0.016, 'x', "MAT_Steel", 6)
    # accent sidewall ring (stripe colour follows the livery)
    P.mi("MAT_Accent")
    for side in (-1, 1):
        P.lathe([(wr * 0.80, side * ww * 0.512), (wr * 0.835, side * ww * 0.508)], "MAT_Accent", axis='x', segs=40, cap=False)
    # brake disc + caliper hidden behind the spokes
    P.cyl((0, 0, 0), rim_r * 0.74, rim_r * 0.74, ww * 0.08, 'x', "MAT_Steel", 28)
    box(P, (ww * 0.0, rim_r * 0.55, 0.0), (ww * 0.14, rim_r * 0.30, rim_r * 0.34), "MAT_Red")
    ob = P.finish(bevel=0.004, bev_seg=1, bev_angle=40, smooth=45)
    paint_vc(ob, lambda p, n, mi: (1.0, 0.0, 0.5, 1.0))
    bake_ao(ob, samples=10, dist=0.18, dense=0.05, floor=0.35)
    ao_to_gray(ob, dust=(0.35, 0.8))
    ob.name = "SM_Wheel_" + d["name"]
    return ob


# ---------------------------------------------------------------- truck bodies
def layout(d):
    body, cab = d["body"], d["cab"]
    wx, wz, wr, ww = d["wx"], d["wz"], d["wr"], d["ww"]
    L = {}
    L["hw"] = wx - ww * 0.5 - 0.035
    L["yb"] = wr * 0.58
    L["ys"] = L["yb"] + body[1] * 1.05
    L["zr"] = -body[2] * 0.5
    L["zf"] = body[2] * 0.5
    L["zc0"] = d["cab_z"] - cab[2] * 0.5
    L["zc1"] = d["cab_z"] + cab[2] * 0.5
    L["chh"] = cab[1] * 0.98
    L["cwb"] = L["hw"] * 0.99
    L["cwt"] = L["hw"] * 0.80
    L["roof_y"] = L["ys"] + L["chh"]
    return L


def fender_flare(P, d, sx, sz, L, m="MAT_Paint"):
    wx, wz, wr, ww = d["wx"], d["wz"], d["wr"], d["ww"]
    R = wr * 1.08 + 0.03
    xo = wx + ww * 0.5 + 0.07
    xi = L["hw"] - 0.06
    rings = []
    steps = 12
    for i in range(steps + 1):
        th = math.radians(8 + (164) * i / steps)
        cy = math.sin(th) * R
        cz = math.cos(th) * R + sz * wz
        # radial / tangential frame
        rad = Vector((0, math.sin(th), math.cos(th)))
        tan = Vector((0, math.cos(th), -math.sin(th)))
        # plate cross-section across X (outer lip drops lower than the inner edge)
        w0, w1 = sx * xi, sx * xo
        thk = 0.055
        base = Vector((0, cy, cz))
        a = base + Vector((w0, 0, 0)) + rad * 0.0
        b = base + Vector((w1, 0, 0)) + rad * (-0.10)
        c = base + Vector((w1, 0, 0)) + rad * (thk - 0.10)
        dd = base + Vector((w0, 0, 0)) + rad * thk
        ring = [a, b, c, dd] if sx > 0 else [dd, c, b, a]
        rings.append(ring)
    P.loft(rings, m, True, True)


def front_lights(P, d, L, round_=False, y=None):
    hw, zf, ys = L["hw"], L["zf"], L["ys"]
    body = d["body"]
    hy = y if y is not None else ys - body[1] * 0.22
    for sx in (-1, 1):
        hx = sx * hw * 0.70
        if round_:
            P.cyl((hx, hy, zf - 0.02), 0.115, 0.115, 0.10, 'z', "MAT_Dark", 20)
            P.cyl((hx, hy, zf + 0.035), 0.095, 0.085, 0.03, 'z', "MAT_Head", 20)
            P.cyl((hx, hy, zf + 0.025), 0.125, 0.125, 0.014, 'z', "MAT_Chrome", 20)
            P.cyl((hx, hy - 0.16, zf + 0.0), 0.045, 0.045, 0.06, 'z', "MAT_Amber", 12)
        else:
            box(P, (hx, hy + 0.01, zf - 0.03), (0.32, 0.14, 0.10), "MAT_Dark")
            box(P, (hx, hy, zf + 0.022), (0.25, 0.085, 0.03), "MAT_Head")
            box(P, (hx, hy + 0.092, zf + 0.026), (0.30, 0.020, 0.022), "MAT_LED")
            box(P, (hx + sx * 0.0, hy - 0.115, zf + 0.012), (0.12, 0.04, 0.03), "MAT_Amber")


def mirrors_and_handles(P, d, L, zdoor):
    ys, chh = L["ys"], L["chh"]
    cwb = L["cwb"]
    for sx in (-1, 1):
        # mirror: stalk + housing
        P.tube([(sx * (cwb + 0.01), ys + chh * 0.46, zdoor + 0.30), (sx * (cwb + 0.14), ys + chh * 0.50, zdoor + 0.34)], 0.014, "MAT_Trim", 6)
        box(P, (sx * (cwb + 0.17), ys + chh * 0.52, zdoor + 0.34), (0.07, 0.13, 0.19), "MAT_Trim")
        box(P, (sx * (cwb + 0.17), ys + chh * 0.52, zdoor + 0.34 - 0.095), (0.05, 0.10, 0.012), "MAT_Chrome")
        # door handle
        box(P, (sx * (cwb + 0.008), ys + chh * 0.10, zdoor - 0.20), (0.016, 0.030, 0.15), "MAT_Chrome")


def panel_lines(P, d, L, zs, y0, y1):
    """Dark gap lines on both sides at the given z stations (door / panel seams)."""
    hw = L["hw"]
    for sx in (-1, 1):
        for z in zs:
            box(P, (sx * (hw + 0.002), (y0 + y1) / 2, z), (0.006, y1 - y0, 0.007), "MAT_Dark")
        box(P, (sx * (hw + 0.002), y0, (zs[0] + zs[-1]) / 2), (0.006, 0.007, abs(zs[-1] - zs[0])), "MAT_Dark")


def interior_fill(P, d, L):
    """The cabin interior is its own detailed model (cockpits.py); nothing blocks the view through the glass."""


def open_cab(P, L):
    """Cut the lid out of the body tub under the cab so the floor, seats and console can be seen."""
    z0, z1, ys = L["zc0"] + 0.06, L["zc1"] - 0.06, L["ys"]
    for z in (z0, z1):
        geom = list(P.bm.verts) + list(P.bm.edges) + list(P.bm.faces)
        bmesh.ops.bisect_plane(P.bm, geom=geom, plane_co=(0, 0, z), plane_no=(0, 0, 1))
    P.bm.normal_update()
    dead = []
    for f in P.bm.faces:
        c = f.calc_center_median()
        if f.normal.y > 0.7 and z0 < c.z < z1 and ys - 0.2 < c.y < ys + 0.04 and abs(c.x) < L["hw"]:
            dead.append(f)
    bmesh.ops.delete(P.bm, geom=dead, context="FACES_ONLY")


def greenhouse(P, d, L, rake=0.30, rear_rake=0.06, pillar_w=0.065, open_rear=False):
    """Cab upper structure: roof slab, pillars, glass panes."""
    ys, chh, roof = L["ys"], L["chh"], L["roof_y"]
    cwb, cwt = L["cwb"], L["cwt"]
    zc0, zc1 = L["zc0"], L["zc1"]
    cab = d["cab"]
    # roof slab (rounded loft, slightly domed)
    zt1 = zc1 - cab[2] * rake
    zt0 = zc0 + cab[2] * rear_rake
    rr = [rrect(zt0 - 0.03, cwt * 0.92, cwt * 0.86, roof - 0.07, roof, 0.05),
          rrect(zt0 + 0.02, cwt, cwt * 0.93, roof - 0.07, roof + 0.02, 0.07),
          rrect((zt0 + zt1) * 0.5, cwt, cwt * 0.95, roof - 0.07, roof + 0.03, 0.07),
          rrect(zt1 - 0.02, cwt, cwt * 0.93, roof - 0.07, roof + 0.02, 0.07),
          rrect(zt1 + 0.07, cwt * 0.98, cwt * 0.91, roof - 0.08, roof - 0.005, 0.06)]
    P.loft(rr, "MAT_RoofPaint", True, True)
    # A-pillars (raked) and rear pillars
    gb = ys + 0.04
    gt = roof - 0.07
    for sx in (-1, 1):
        a0 = Vector((sx * (cwb - 0.02), gb, zc1 - 0.04))
        a1 = Vector((sx * (cwt * 0.97), gt, zt1 + 0.03))
        P.tube([a0, a1], pillar_w * 0.62, "MAT_Paint", 7)
        b0 = Vector((sx * (cwb - 0.02), gb, zc0 + 0.03))
        b1 = Vector((sx * (cwt * 0.97), gt, zt0 - 0.0))
        P.tube([b0, b1], pillar_w * 0.62, "MAT_Paint", 7)
        # B-pillar (door/quarter split)
        zb = (zt1 + zt0) * 0.5 + 0.12
        zb_b = zc1 - cab[2] * 0.50
        P.tube([Vector((sx * (cwb - 0.01), gb, zb_b)), Vector((sx * (cwt * 0.985), gt, zb_b - 0.02))], pillar_w * 0.45, "MAT_Paint", 6)
        # glass: front door window, rear quarter window
        xa, xb = cwb - 0.012, cwt * 0.985 - 0.005
        gm = "MAT_Glass"
        zA1 = zc1 - cab[2] * 0.30
        zA0 = zb_b + 0.04
        slab(P, (sx * xa, gb + 0.02, zA1), (sx * xa, gb + 0.02, zA0), (sx * xb, gt - 0.01, zA0 - 0.02), (sx * xb, gt - 0.01, zt1 + 0.05), 0.012 * sx if sx > 0 else -0.012, gm)
        slab(P, (sx * xa, gb + 0.02, zb_b - 0.04), (sx * xa, gb + 0.02, zc0 + 0.09), (sx * xb, gt - 0.01, zt0 + 0.02), (sx * xb, gt - 0.01, zb_b - 0.06), 0.012 * sx if sx > 0 else -0.012, gm)
    # windscreen
    ws_b = Vector((0, gb + 0.02, zc1 - 0.03))
    ws_t = Vector((0, gt, zt1 + 0.05))
    wb = cwb - 0.09
    wt = cwt * 0.93
    slab(P, ws_b + Vector((-wb, 0, 0)), ws_b + Vector((wb, 0, 0)), ws_t + Vector((wt, 0, 0)), ws_t + Vector((-wt, 0, 0)), 0.012, "MAT_Glass")
    # rear glass
    rz = zc0 + 0.025
    rb = Vector((0, gb + 0.06, rz))
    rt = Vector((0, gt - 0.01, zt0 + 0.015))
    slab(P, rb + Vector((wb * 0.8, 0, 0)), rb + Vector((-wb * 0.8, 0, 0)), rt + Vector((-wt * 0.86, 0, 0)), rt + Vector((wt * 0.86, 0, 0)), 0.012, "MAT_Glass")
    # wiper
    for k in (-0.35, 0.25):
        P.tube([(k * wb, gb + 0.06, zc1 - 0.07), ((k + 0.5) * wb, gb + 0.11, zc1 - 0.11)], 0.007, "MAT_Dark", 5)
    return zt0, zt1


def door_body(P, d, L, zfront, zrear, m="MAT_Paint"):
    """Door-height body section (beltline down to sill) as rounded loft with tumblehome."""
    hw, yb, ys = L["hw"], L["yb"], L["ys"]
    rings = [rrect(zrear, hw * 0.985, hw * 0.96, yb + 0.12, ys, 0.09),
             rrect(zrear + 0.05, hw, hw * 0.975, yb + 0.06, ys + 0.01, 0.10),
             rrect(zfront - 0.05, hw, hw * 0.975, yb + 0.06, ys + 0.01, 0.10),
             rrect(zfront, hw * 0.985, hw * 0.96, yb + 0.12, ys, 0.09)]
    P.loft(rings, m, True, True)
    open_cab(P, L)


def hood_front(P, d, L, zc1, hood_drop=0.30, grille_style=0):
    hw, yb, ys, zf = L["hw"], L["yb"], L["ys"], L["zf"]
    body = d["body"]
    ln = zf - zc1
    rings = [rrect(zc1 - 0.02, hw, hw * 0.96, yb + 0.06, ys, 0.10),
             rrect(zc1 + ln * 0.20, hw * 1.0, hw * 0.95, yb + 0.06, ys + 0.015, 0.11),
             rrect(zc1 + ln * 0.65, hw * 0.99, hw * 0.93, yb + 0.08, ys - 0.015, 0.11),
             rrect(zf - 0.14, hw * 0.97, hw * 0.91, yb + 0.12, ys - hood_drop * 0.55, 0.10),
             rrect(zf - 0.02, hw * 0.92, hw * 0.86, yb + 0.20, ys - hood_drop, 0.08)]
    P.loft(rings, "MAT_Paint", True, True)
    # hood centre bulge / vents
    box(P, (0, ys + 0.022, zc1 + ln * 0.50), (hw * 0.72, 0.03, ln * 0.50), "MAT_Paint")
    for sx in (-1, 1):
        for k in range(4):
            box(P, (sx * hw * 0.40, ys + 0.045, zc1 + ln * (0.30 + k * 0.045)), (hw * 0.24, 0.012, 0.016), "MAT_Dark")
    # grille: dark mesh recess + chrome slats + badge
    gy = ys - body[1] * 0.18
    box(P, (0, gy, zf + 0.0), (hw * 1.12, 0.30, 0.055), "MAT_Dark")
    for k in range(5):
        box(P, (0, gy - 0.12 + k * 0.06, zf + 0.03), (hw * 1.04, 0.016, 0.022), "MAT_Steel")
    P.cyl((0, gy + 0.04, zf + 0.045), 0.045, 0.045, 0.012, 'z', "MAT_Chrome", 14)


def bumpers(P, d, L, heavy=False, winch=False):
    hw, zf, zr, yb = L["hw"], L["zf"], L["zr"], L["yb"]
    wide = hw + 0.10
    # front bumper
    if heavy:
        box(P, (0, yb + 0.20, zf + 0.12), (wide * 2.1, 0.20, 0.20), "MAT_Steel")
        box(P, (0, yb + 0.34, zf + 0.14), (wide * 2.1, 0.07, 0.22), "MAT_Dark")
        for sx in (-1, 1):
            box(P, (sx * wide * 0.92, yb + 0.20, zf + 0.12), (0.10, 0.22, 0.22), "MAT_Steel")
    else:
        box(P, (0, yb + 0.20, zf + 0.10), (wide * 2.0, 0.19, 0.28), "MAT_Trim")
        box(P, (0, yb + 0.17, zf + 0.20), (wide * 1.5, 0.045, 0.02), "MAT_Dark")
    # skid plate
    box(P, (0, yb - 0.01, zf - 0.55), (hw * 1.5, 0.05, 1.0), "MAT_Steel")
    # tow hooks + fog lamps
    for sx in (-1, 1):
        P.tube([(sx * hw * 0.5, yb + 0.12, zf + 0.12), (sx * hw * 0.5, yb + 0.12, zf + 0.30), (sx * hw * 0.5, yb + 0.20, zf + 0.34)], 0.018, "MAT_Red", 6)
        box(P, (sx * hw * 0.70, yb + 0.35, zf + 0.20), (0.12, 0.07, 0.04), "MAT_Head")
    # rear bumper
    box(P, (0, yb + 0.20, zr - 0.09), (wide * 2.0, 0.19, 0.22), "MAT_Trim" if not heavy else "MAT_Steel")
    # rear lights
    for sx in (-1, 1):
        box(P, (sx * hw * 0.80, yb + 0.58, zr - 0.012), (0.20, 0.24, 0.025), "MAT_Tail")
        box(P, (sx * hw * 0.80, yb + 0.44, zr - 0.02), (0.20, 0.035, 0.02), "MAT_Amber")
    box(P, (0, yb + 0.44, zr - 0.012), (0.34, 0.11, 0.012), "MAT_Chrome")      # number plate
    # exhaust twin tips
    for sx in (-1, 1):
        P.cyl((sx * hw * 0.52, yb + 0.06, zr - 0.18), 0.045, 0.042, 0.38, 'z', "MAT_Steel", 12)


def side_steps(P, d, L, z0, z1):
    hw, yb = L["hw"], L["yb"]
    for sx in (-1, 1):
        box(P, (sx * (hw + 0.07), yb + 0.02, (z0 + z1) * 0.5), (0.16, 0.045, z1 - z0), "MAT_Steel")
        for k in range(6):
            box(P, (sx * (hw + 0.07), yb + 0.047, z0 + (z1 - z0) * (k + 0.5) / 6), (0.14, 0.01, 0.02), "MAT_Dark")
        for z in (z0 + 0.10, z1 - 0.10):
            box(P, (sx * (hw + 0.025), yb + 0.0, z), (0.07, 0.05, 0.05), "MAT_Dark")


def roof_gear(P, d, L, kind):
    """Items above the roofline (named Roof_* so the cockpit view can hide them)."""
    roof, cwt, zc0, zc1 = L["roof_y"], L["cwt"], L["zc0"], L["zc1"]
    cab = d["cab"]
    zt1 = zc1 - cab[2] * 0.30
    if kind == "led_bar":
        box(P, (0, roof + 0.13, zt1 - 0.05), (cwt * 1.55, 0.055, 0.075), "MAT_Dark")
        for k in range(8):
            box(P, (-cwt * 0.70 + k * cwt * 0.20, roof + 0.13, zt1 - 0.005), (cwt * 0.15, 0.04, 0.012), "MAT_LED")
        for sx in (-1, 1):
            box(P, (sx * cwt * 0.55, roof + 0.075, zt1 - 0.05), (0.03, 0.06, 0.04), "MAT_Dark")
    if kind == "rack":
        z0, z1 = zc0 + 0.14, zt1 - 0.30
        for sx in (-1, 1):
            P.tube([(sx * cwt * 0.95, roof + 0.02, z0), (sx * cwt * 0.95, roof + 0.075, z0), (sx * cwt * 0.95, roof + 0.075, z1), (sx * cwt * 0.95, roof + 0.02, z1)], 0.016, "MAT_Dark", 6)
        for k in range(6):
            z = z0 + (z1 - z0) * k / 5
            P.tube([(-cwt * 0.95, roof + 0.075, z), (cwt * 0.95, roof + 0.075, z)], 0.012, "MAT_Dark", 5)
    if kind == "roll":
        for (za, zb_) in ((zc0 + 0.12, zc0 + 0.14), (zt1 - 0.25, zt1 - 0.20)):
            P.tube([(-cwt * 1.0, roof - 0.1, za), (-cwt * 1.0, roof + 0.16, za * 0.5 + zb_ * 0.5), (cwt * 1.0, roof + 0.16, za * 0.5 + zb_ * 0.5), (cwt * 1.0, roof - 0.1, za)], 0.028, "MAT_Dark", 8)
        P.tube([(-cwt, roof + 0.16, zc0 + 0.13), (-cwt, roof + 0.16, zt1 - 0.22)], 0.026, "MAT_Dark", 8)
        P.tube([(cwt, roof + 0.16, zc0 + 0.13), (cwt, roof + 0.16, zt1 - 0.22)], 0.026, "MAT_Dark", 8)
    if kind == "beacon":
        box(P, (0, roof + 0.05, zt1 - 0.15), (cwt * 1.6, 0.08, 0.12), "MAT_Amber")
        box(P, (0, roof + 0.13, zt1 - 0.15), (cwt * 1.2, 0.07, 0.09), "MAT_Dark")
    if kind == "snorkel":
        pass


def spare(P, d, L, pos, axis='z'):
    wr, ww = d["wr"], d["ww"]
    x, y, z = pos
    P.cyl((x, y, z), wr * 0.98, wr * 0.98, ww * 0.9, 'z', "MAT_Rubber", 28)
    P.cyl((x, y, z + ww * 0.455), wr * 0.58, wr * 0.58, 0.02, 'z', "MAT_Rim", 22)
    P.cyl((x, y, z + ww * 0.47), wr * 0.14, wr * 0.14, 0.02, 'z', "MAT_RimBright", 10)
    box(P, (x, y - wr * 1.0, z - 0.02), (0.14, 0.12, 0.08), "MAT_Dark")


def build_truck(d):
    L = layout(d)
    hw, yb, ys, zr, zf = L["hw"], L["yb"], L["ys"], L["zr"], L["zf"]
    zc0, zc1, cwb, cwt, chh, roof = L["zc0"], L["zc1"], L["cwb"], L["cwt"], L["chh"], L["roof_y"]
    style = d["style"]
    P = Part("Body")
    for m in ("MAT_Paint", "MAT_Glass", "MAT_Trim", "MAT_Dark", "MAT_Steel", "MAT_Chrome", "MAT_Interior", "MAT_Head", "MAT_Tail", "MAT_LED", "MAT_Amber", "MAT_Red", "MAT_Rubber", "MAT_Wood", "MAT_Cargo", "MAT_Canvas", "MAT_Brass", "MAT_Rim", "MAT_RimBright", "MAT_Accent", "MAT_Glow"):
        P.mi(m)
    R = Part("Roof_Gear")
    for m in ("MAT_Paint", "MAT_Dark", "MAT_LED", "MAT_Amber", "MAT_Steel", "MAT_Rubber", "MAT_Rim", "MAT_RimBright"):
        R.mi(m)
    # underbody / sills (dark cladding) - gives the body a lower-edge shadow line
    box(P, (0, yb + 0.07, 0), (hw * 2 - 0.04, 0.15, zf - zr - 0.1), "MAT_Trim")
    # axles + diffs visible under the car
    for sz in (-1, 1):
        P.cyl((0, 0.0, sz * d["wz"]), 0.06, 0.06, d["wx"] * 2 - d["ww"], 'x', "MAT_Dark", 10)
        P.cyl((0, 0.0, sz * d["wz"]), 0.15, 0.15, 0.28, 'z', "MAT_Steel", 14)
    P.tube([(0, 0.08, zr + 0.4), (0, 0.08, zf - 0.4)], 0.05, "MAT_Dark", 8)

    if style == 0:      # Scout - compact 4x4: upright hardtop, round lamps, spare on the back
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        hood_front(P, d, L, zc1, hood_drop=0.20)
        # rear tub behind the cab with squared tail
        rings = [rrect(zr, hw * 0.96, hw * 0.94, yb + 0.14, ys - 0.12, 0.09),
                 rrect(zr + 0.06, hw, hw * 0.98, yb + 0.06, ys - 0.10, 0.10),
                 rrect(zc0 + 0.02, hw, hw, yb + 0.06, ys, 0.10)]
        P.loft(rings, "MAT_Paint", True, True)
        greenhouse(P, d, L, rake=0.24, rear_rake=0.03)
        interior_fill(P, d, L)
        front_lights(P, d, L, round_=True, y=ys - 0.05)
        mirrors_and_handles(P, d, L, zc1 - 0.55)
        bumpers(P, d, L, heavy=False)
        side_steps(P, d, L, zc0 + 0.2, zc1 - 0.15)
        panel_lines(P, d, L, [zc1 - 0.95, zc0 + 0.18], yb + 0.18, ys - 0.02)
        spare(P, d, L, (0, ys - 0.28, zr - 0.30))
        roof_gear(R, d, L, "roll")
        roof_gear(R, d, L, "led_bar")
    elif style == 1:    # Ranger - double-cab pickup with open bed
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        hood_front(P, d, L, zc1, hood_drop=0.26)
        greenhouse(P, d, L, rake=0.28, rear_rake=0.05)
        interior_fill(P, d, L)
        # bed: floor, walls, liner ribs, wheel wells, tonneau-roll bar
        rt = ys - 0.10
        bl = zc0 - zr
        box(P, (0, yb + 0.30, (zr + zc0) * 0.5), (hw * 2 - 0.1, 0.09, bl), "MAT_Trim")
        for sx in (-1, 1):
            box(P, (sx * (hw - 0.03), (yb + 0.08 + rt) * 0.5 + 0.02, (zr + zc0) * 0.5), (0.065, rt - yb - 0.08, bl - 0.02), "MAT_Paint")
            box(P, (sx * (hw - 0.03), rt + 0.045, (zr + zc0) * 0.5), (0.085, 0.035, bl), "MAT_Trim")
            box(P, (sx * (hw - 0.17), yb + 0.48, (zr + zc0) * 0.5 - 0.1), (0.26, 0.22, 0.62), "MAT_Paint")    # wheel well
        box(P, (0, (yb + 0.08 + rt) * 0.5 + 0.02, zr + 0.03), (hw * 2 - 0.02, rt - yb - 0.08, 0.065), "MAT_Paint")
        box(P, (0, rt + 0.045, zr + 0.03), (hw * 2, 0.035, 0.085), "MAT_Trim")
        box(P, (0, (yb + 0.08 + rt) * 0.5 + 0.02, zc0 + 0.03), (hw * 2 - 0.02, rt - yb - 0.08, 0.065), "MAT_Paint")
        for k in range(7):
            box(P, (0, yb + 0.35, zr + 0.18 + k * (bl - 0.3) / 6), (hw * 1.7, 0.018, 0.035), "MAT_Dark")
        for sx in (-1, 1):
            P.tube([(sx * (hw - 0.06), rt + 0.04, zc0 + 0.04), (sx * (hw - 0.06), rt + 0.26, zc0 + 0.04), (sx * (hw - 0.06), rt + 0.26, zc0 + 0.35)], 0.016, "MAT_Dark", 6)
        P.tube([(-(hw - 0.06), rt + 0.26, zc0 + 0.04), ((hw - 0.06), rt + 0.26, zc0 + 0.04)], 0.016, "MAT_Dark", 6)
        front_lights(P, d, L)
        mirrors_and_handles(P, d, L, zc1 - 0.65)
        bumpers(P, d, L, heavy=False)
        side_steps(P, d, L, zc0 + 0.2, zc1 - 0.2)
        panel_lines(P, d, L, [zc1 - 0.20, zc1 - 0.95, zc0 + 0.18], yb + 0.18, ys - 0.02)
        roof_gear(R, d, L, "rack")
        roof_gear(R, d, L, "led_bar")
        for sx in (-1, 1):
            box(P, (sx * hw * 0.45, yb + 0.35, zf + 0.30), (0.10, 0.10, 0.06), "MAT_Head")
    elif style == 2:    # Hauler - cab-forward heavy truck with flatbed and cargo
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        # tall cab-forward front: nearly vertical grille panel
        rings = [rrect(zc1 - 0.02, hw, hw * 0.98, yb + 0.06, ys + 0.02, 0.12),
                 rrect(zf - 0.05, hw * 0.98, hw * 0.95, yb + 0.10, ys - 0.02, 0.11),
                 rrect(zf, hw * 0.94, hw * 0.92, yb + 0.16, ys - 0.10, 0.09)]
        P.loft(rings, "MAT_Paint", True, True)
        box(P, (0, ys - 0.32, zf + 0.012), (hw * 1.5, 0.42, 0.06), "MAT_Dark")
        for k in range(6):
            box(P, (0, ys - 0.48 + k * 0.07, zf + 0.04), (hw * 1.4, 0.022, 0.03), "MAT_Chrome")
        P.cyl((0, ys - 0.10, zf + 0.05), 0.07, 0.07, 0.02, 'z', "MAT_Chrome", 16)
        greenhouse(P, d, L, rake=0.24, rear_rake=0.04)
        interior_fill(P, d, L)
        # flatbed deck, side rails, headache rack, cargo
        rt = ys - 0.10
        bl = zc0 - zr
        box(P, (0, rt - 0.07, (zr + zc0) * 0.5), (hw * 2.1, 0.12, bl), "MAT_Paint")
        box(P, (0, rt - 0.14, (zr + zc0) * 0.5), (hw * 2.0, 0.04, bl - 0.05), "MAT_Dark")
        for sx in (-1, 1):
            box(P, (sx * hw * 1.02, rt + 0.20, (zr + zc0) * 0.5), (0.06, 0.34, bl - 0.02), "MAT_Paint")
            box(P, (sx * hw * 1.02, rt + 0.385, (zr + zc0) * 0.5), (0.08, 0.04, bl), "MAT_Steel")
            for k in range(7):
                box(P, (sx * hw * 1.05, rt + 0.20, zr + 0.18 + k * (bl - 0.3) / 6), (0.02, 0.30, 0.03), "MAT_Dark")
        box(P, (0, rt + 0.20, zr + 0.04), (hw * 2.0, 0.34, 0.06), "MAT_Paint")
        box(P, (0, rt + 0.385, zr + 0.04), (hw * 2.0, 0.04, 0.08), "MAT_Steel")
        box(P, (0, rt + 0.40, zc0 - 0.06), (hw * 2.0, 0.78, 0.07), "MAT_Dark")
        for k in range(5):
            box(P, (-hw * 0.84 + k * hw * 0.42, rt + 0.42, zc0 - 0.10), (0.04, 0.72, 0.03), "MAT_Steel")
        box(P, (0.34, rt + 0.45, zr + 1.2), (0.92, 0.62, 0.92), "MAT_Wood", rot=(0, 9, 0))
        for k in range(4):
            box(P, (0.34, rt + 0.15 + k * 0.15, zr + 1.2), (0.95, 0.012, 0.95), "MAT_Dark", rot=(0, 9, 0))
        box(P, (-0.40, rt + 0.40, zr + 0.78), (0.74, 0.5, 0.82), "MAT_Cargo", rot=(0, -7, 0))
        P.cyl((-0.42, rt + 0.45, zr + 1.75), 0.24, 0.24, 0.62, 'y', "MAT_Red", 18)      # fuel drum
        P.tube([(-0.62, rt + 0.1, zr + 1.2), (-0.62, rt + 0.9, zr + 1.2), (0.7, rt + 0.9, zr + 1.2), (0.7, rt + 0.1, zr + 1.2)], 0.012, "MAT_Canvas", 5)   # ratchet strap
        front_lights(P, d, L, y=ys - 0.24)
        mirrors_and_handles(P, d, L, zc1 - 0.60)
        # exhaust stacks behind the cab
        for sx in (-1, 1):
            P.cyl((sx * (cwb + 0.10), ys + 0.65, zc0 + 0.08), 0.065, 0.055, 1.3, 'y', "MAT_Chrome", 12)
            P.cyl((sx * (cwb + 0.10), ys + 1.32, zc0 + 0.08), 0.065, 0.065, 0.05, 'y', "MAT_Dark", 12)
            box(P, (sx * (cwb + 0.04), ys + 0.1, zc0 + 0.08), (0.12, 0.22, 0.12), "MAT_Steel")
        bumpers(P, d, L, heavy=True)
        side_steps(P, d, L, zc0 + 0.2, zc1 - 0.1)
        # fuel tanks
        for sx in (-1, 1):
            P.cyl((sx * (hw + 0.12), yb + 0.18, zc0 - 0.55), 0.17, 0.17, 0.85, 'z', "MAT_Steel", 16)
        panel_lines(P, d, L, [zc1 - 0.45, zc0 + 0.30], yb + 0.18, ys - 0.02)
        roof_gear(R, d, L, "beacon")
        roof_gear(R, d, L, "led_bar")
        box(P, (0, yb + 0.58, zf + 0.02), (hw * 1.6, 0.20, 0.04), "MAT_Chrome")
    elif style == 4:    # Buggy - open tube frame, rear engine, round lamps
        yt = ys - 0.12
        P.loft([rrect(zr + 0.55, hw * 0.92, hw * 0.88, yb + 0.06, yt, 0.09), rrect(zc1, hw, hw * 0.94, yb + 0.06, yt, 0.10),
                rrect(zf - 0.35, hw * 0.72, hw * 0.64, yb + 0.10, yt - 0.04, 0.09), rrect(zf, hw * 0.40, hw * 0.30, yb + 0.16, yb + 0.34, 0.06)], "MAT_Paint", True, True)
        open_cab(P, L)
        for sx in (-1, 1):
            x = sx * cwt * 1.02
            P.tube([(sx * hw * 0.98, yt, zc1 + 0.12), (x, roof + 0.04, zc1 - 0.30), (x, roof + 0.04, zc0 + 0.05), (sx * hw * 0.85, yt + 0.02, zr + 0.45)], 0.038, "MAT_Steel", 10)
            P.tube([(x, roof + 0.04, zc0 + 0.05), (sx * hw * 0.98, yt, zc0 + 0.02)], 0.034, "MAT_Steel", 8)
            P.tube([(sx * (hw + 0.14), yb + 0.10, zc0 + 0.1), (sx * (hw + 0.14), yb + 0.10, zc1 - 0.05)], 0.04, "MAT_Dark", 8)
            for z in (zc0 + 0.15, zc1 - 0.1):
                P.tube([(sx * (hw + 0.14), yb + 0.10, z), (sx * (hw - 0.03), yb + 0.20, z)], 0.022, "MAT_Dark", 6)
        for z in (zc1 - 0.30, zc0 + 0.05):
            P.tube([(-cwt * 1.02, roof + 0.04, z), (cwt * 1.02, roof + 0.04, z)], 0.036, "MAT_Steel", 10)
        P.tube([(-cwt, roof + 0.04, zc1 - 0.30), (cwt, roof + 0.04, zc0 + 0.05)], 0.022, "MAT_Steel", 6)
        box(P, (0, roof + 0.075, (zc0 + zc1) * 0.5 - 0.15), (cwt * 1.9, 0.035, 0.72), "MAT_RoofPaint")
        # exposed rear engine with twin pipes
        box(P, (0, yt + 0.10, zr + 0.55), (0.62, 0.34, 0.55), "MAT_Dark")
        for k in range(5):
            box(P, (0, yt + 0.30, zr + 0.34 + k * 0.105), (0.54, 0.05, 0.05), "MAT_Chrome")
        for sx in (-1, 1):
            P.tube([(sx * 0.25, yt + 0.10, zr + 0.4), (sx * 0.36, yt + 0.20, zr + 0.05), (sx * 0.36, yt + 0.52, zr - 0.18)], 0.05, "MAT_Chrome", 10)
        front_lights(P, d, L, round_=True, y=yt - 0.06)
        for sx in (-1, 1):
            P.cyl((sx * 0.16, roof + 0.17, zc1 - 0.30), 0.085, 0.085, 0.09, 'z', "MAT_Dark", 16)
            P.cyl((sx * 0.16, roof + 0.17, zc1 - 0.245), 0.072, 0.072, 0.02, 'z', "MAT_LED", 16)
        roof_gear(R, d, L, "led_bar")
    elif style == 5:    # Monster - sky-high pickup on enormous tyres
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        hood_front(P, d, L, zc1, hood_drop=0.16)
        greenhouse(P, d, L, rake=0.34, rear_rake=0.06)
        interior_fill(P, d, L)
        rt = ys - 0.06
        for sx in (-1, 1):
            box(P, (sx * (hw - 0.04), (yb + 0.1 + rt) * 0.5, (zr + zc0) * 0.5), (0.08, rt - yb - 0.1, zc0 - zr), "MAT_Paint")
        box(P, (0, (yb + 0.1 + rt) * 0.5, zr + 0.04), (hw * 2 - 0.02, rt - yb - 0.1, 0.08), "MAT_Paint")
        box(P, (0, yb + 0.30, (zr + zc0) * 0.5), (hw * 2 - 0.1, 0.1, zc0 - zr), "MAT_Trim")
        # tall roll bar with spot lamps behind the cab
        P.tube([(-hw * 0.9, yb + 0.35, zc0 - 0.18), (-hw * 0.82, roof + 0.12, zc0 - 0.12), (hw * 0.82, roof + 0.12, zc0 - 0.12), (hw * 0.9, yb + 0.35, zc0 - 0.18)], 0.065, "MAT_Chrome", 12)
        for k in range(4):
            x = -hw * 0.6 + k * hw * 0.4
            P.cyl((x, roof + 0.24, zc0 - 0.10), 0.10, 0.10, 0.10, 'z', "MAT_Dark", 16)
            P.cyl((x, roof + 0.24, zc0 - 0.04), 0.085, 0.085, 0.02, 'z', "MAT_LED", 16)
        for sx in (-1, 1):
            P.cyl((sx * hw * 0.72, ys + 0.55, zc0 - 0.38), 0.085, 0.07, 1.2, 'y', "MAT_Chrome", 14)
            # long-travel link arms to the hubs
            for sz in (-1, 1):
                P.tube([(sx * 0.25, yb + 0.05, sz * d["wz"] * 0.45), (sx * (d["wx"] - d["ww"] * 0.55), 0.02, sz * d["wz"])], 0.055, "MAT_Steel", 8)
                P.tube([(sx * hw * 0.8, ys - 0.2, sz * d["wz"] * 0.82), (sx * (d["wx"] - d["ww"] * 0.55), 0.12, sz * d["wz"])], 0.05, "MAT_Accent", 10)
        front_lights(P, d, L)
        box(P, (0, ys - 0.26, zf + 0.02), (hw * 1.1, 0.36, 0.05), "MAT_Dark")
        for k in range(5):
            box(P, (0, ys - 0.40 + k * 0.07, zf + 0.05), (hw * 1.0, 0.022, 0.02), "MAT_Chrome")
        mirrors_and_handles(P, d, L, zc1 - 0.55)
        bumpers(P, d, L, heavy=True)
        panel_lines(P, d, L, [zc1 - 0.90, zc0 + 0.18], yb + 0.18, ys - 0.02)
        roof_gear(R, d, L, "led_bar")
    elif style == 6:    # Rally raid - low roofline, rear wing, lamp pod, roof scoop
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        hood_front(P, d, L, zc1, hood_drop=0.30)
        greenhouse(P, d, L, rake=0.42, rear_rake=0.22)
        interior_fill(P, d, L)
        P.loft([rrect(zr, hw * 0.94, hw * 0.86, yb + 0.20, ys - 0.14, 0.09), rrect(zr + 0.25, hw, hw * 0.96, yb + 0.06, ys - 0.06, 0.10),
                rrect(zc0 + 0.02, hw, hw, yb + 0.06, ys, 0.10)], "MAT_Paint", True, True)
        for sx in (-1, 1):
            P.tube([(sx * hw * 0.62, ys - 0.1, zr + 0.3), (sx * hw * 0.66, ys + 0.42, zr + 0.02)], 0.028, "MAT_Dark", 8)
            box(P, (sx * hw * 1.0, ys + 0.45, zr + 0.02), (0.035, 0.24, 0.46), "MAT_Accent")
            for sz in (-1, 1):
                box(P, (sx * d["wx"], 0.0, sz * d["wz"] - d["wr"] - 0.10), (d["ww"] * 0.9, 0.34, 0.025), "MAT_Rubber")
        box(P, (0, ys + 0.45, zr + 0.02), (hw * 2.02, 0.045, 0.40), "MAT_Paint")
        box(P, (0, roof + 0.09, zc1 - 0.85), (0.46, 0.11, 0.55), "MAT_RoofPaint")
        box(P, (0, roof + 0.095, zc1 - 0.56), (0.38, 0.07, 0.03), "MAT_RoofAccent")
        front_lights(P, d, L, y=ys - 0.22)
        for k in range(4):
            x = -hw * 0.51 + k * hw * 0.34
            P.cyl((x, yb + 0.46, zf + 0.12), 0.125, 0.125, 0.10, 'z', "MAT_Dark", 20)
            P.cyl((x, yb + 0.46, zf + 0.18), 0.105, 0.105, 0.02, 'z', "MAT_Head", 20)
        mirrors_and_handles(P, d, L, zc1 - 0.60)
        bumpers(P, d, L, heavy=False)
        panel_lines(P, d, L, [zc1 - 0.95, zc0 + 0.18], yb + 0.18, ys - 0.02)
        roof_gear(R, d, L, "rack")
    elif style == 7:    # Nomad - expedition camper: living box, roof tent, ladder, jerry cans
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        hood_front(P, d, L, zc1, hood_drop=0.14)
        greenhouse(P, d, L, rake=0.22, rear_rake=0.02)
        interior_fill(P, d, L)
        top = roof + 0.22
        P.loft([rrect(zr, hw * 1.0, hw * 0.94, yb + 0.14, top - 0.06, 0.16), rrect(zr + 0.12, hw * 1.03, hw * 0.97, yb + 0.10, top, 0.18),
                rrect(zc0 - 0.14, hw * 1.03, hw * 0.97, yb + 0.10, top, 0.18), rrect(zc0 - 0.02, hw * 1.0, hw * 0.94, yb + 0.14, top - 0.06, 0.16)], "MAT_Paint", True, True)
        zm = (zr + zc0) * 0.5
        for sx in (-1, 1):
            box(P, (sx * (hw * 1.02), ys + 0.33, zm + 0.35), (0.03, 0.34, 0.62), "MAT_Dark")
            box(P, (sx * (hw * 1.03), ys + 0.53, zm + 0.35), (0.02, 0.035, 0.72), "MAT_Steel")
            for k in range(3):
                box(P, (sx * (hw + 0.10), yb + 0.50, zm - 0.75 + k * 0.22), (0.15, 0.40, 0.18), "MAT_Red")
        box(P, (0, top + 0.12, zm - 0.1), (hw * 1.75, 0.22, (zc0 - zr) * 0.72), "MAT_Canvas")
        box(P, (0, top + 0.245, zm - 0.1), (hw * 1.8, 0.04, (zc0 - zr) * 0.74), "MAT_Dark")
        for sx in (0.18, 0.56):
            P.tube([(sx, yb + 0.2, zr - 0.07), (sx, top + 0.05, zr - 0.07)], 0.022, "MAT_Steel", 6)
        for k in range(7):
            P.tube([(0.18, yb + 0.35 + k * 0.24, zr - 0.07), (0.56, yb + 0.35 + k * 0.24, zr - 0.07)], 0.016, "MAT_Steel", 5)
        spare(P, d, L, (-hw * 0.45, ys - 0.05, zr - 0.26))
        front_lights(P, d, L, y=ys - 0.18)
        mirrors_and_handles(P, d, L, zc1 - 0.55)
        bumpers(P, d, L, heavy=True, winch=True)
        side_steps(P, d, L, zc0 + 0.2, zc1 - 0.1)
        panel_lines(P, d, L, [zc1 - 0.45, zc0 + 0.25], yb + 0.18, ys - 0.02)
        P.tube([(cwb + 0.04, ys - 0.2, zc1 + 0.2), (cwb + 0.08, ys + 0.2, zc1 - 0.02), (cwb + 0.08, roof + 0.1, zc1 - 0.12)], 0.05, "MAT_Dark", 8)
        roof_gear(R, d, L, "led_bar")
        roof_gear(R, d, L, "beacon")
    else:               # Crawler - tube-frame rock crawler with full cage
        door_body(P, d, L, zc1 + 0.02, zc0 + 0.02)
        hood_front(P, d, L, zc1, hood_drop=0.14)
        # short bed deck + rear spare carrier
        box(P, (0, ys - 0.20, (zr + zc0) * 0.5), (hw * 2 - 0.02, 0.10, zc0 - zr - 0.04), "MAT_Paint")
        for sx in (-1, 1):
            box(P, (sx * (hw - 0.03), ys - 0.07, (zr + zc0) * 0.5), (0.05, 0.22, zc0 - zr - 0.06), "MAT_Paint")
        box(P, (0, ys - 0.07, zr + 0.03), (hw * 2 - 0.02, 0.22, 0.05), "MAT_Paint")
        greenhouse(P, d, L, rake=0.26, rear_rake=0.05)
        interior_fill(P, d, L)
        front_lights(P, d, L, round_=True, y=ys - 0.03)
        mirrors_and_handles(P, d, L, zc1 - 0.50)
        bumpers(P, d, L, heavy=True, winch=True)
        # rock sliders
        for sx in (-1, 1):
            P.tube([(sx * (hw + 0.10), yb + 0.05, zc0 + 0.25), (sx * (hw + 0.10), yb + 0.05, zc1 - 0.15)], 0.045, "MAT_Steel", 8)
            for z in (zc0 + 0.35, (zc0 + zc1) * 0.5, zc1 - 0.25):
                P.tube([(sx * (hw + 0.10), yb + 0.05, z), (sx * (hw - 0.02), yb + 0.22, z)], 0.022, "MAT_Steel", 6)
        panel_lines(P, d, L, [zc1 - 0.95, zc0 + 0.18], yb + 0.18, ys - 0.02)
        # snorkel
        P.tube([(cwb + 0.04, ys - 0.2, zc1 + 0.2), (cwb + 0.08, ys + 0.2, zc1 - 0.02), (cwb + 0.08, roof + 0.1, zc1 - 0.15), (cwb + 0.02, roof + 0.16, zc1 - 0.22)], 0.04, "MAT_Dark", 8)
        spare(P, d, L, (0, ys - 0.10, zr - 0.30))
        # full cage outside the greenhouse
        roof_gear(R, d, L, "roll")
        roof_gear(R, d, L, "led_bar")
        for sx in (-1, 1):
            R.tube([(sx * cwt * 1.02, roof + 0.16, zc0 + 0.14), (sx * cwt * 1.02, roof + 0.16, zc1 - cab_z_off(d, 0.28))], 0.03, "MAT_Dark", 8)
    # ---- customisable livery: accent stripes (MAT_Accent) and underglow strips (MAT_Glow)
    th = d["cab"][2] * 0.28
    zt1_ = zc1 - d["cab"][2] * 0.28
    zt0_ = zc0 + d["cab"][2] * 0.05
    if style not in (2, 4):
        for sx in (-1, 1):
            box(P, (sx * 0.13, ys + (0.052 if style != 0 else 0.03), zc1 + (zf - zc1) * 0.52), (0.16, 0.012, (zf - zc1) * 0.62), "MAT_Accent")
        for sx in (-1, 1):
            box(P, (sx * 0.13, roof + 0.034, (zt0_ + zt1_) * 0.5), (0.16, 0.010, zt1_ - zt0_ - 0.1), "MAT_RoofAccent")
    for sx in (-1, 1):
        box(P, (sx * (hw + 0.004), ys - 0.30, (zr + zf) * 0.5 + 0.05), (0.008, 0.06, (zf - zr) - 0.9), "MAT_Accent")
        box(P, (sx * (hw + 0.004), ys - 0.38, (zr + zf) * 0.5 + 0.05), (0.008, 0.018, (zf - zr) - 1.1), "MAT_Accent")
        P.cyl((sx * (hw + 0.006), ys - 0.02, zc1 - 0.55 if style != 2 else zc1 - 0.45), 0.10, 0.10, 0.008, 'x', "MAT_Accent", 18)
    for sx in (-1, 1):
        box(P, (sx * (hw - 0.05), yb + 0.02, 0.0), (0.05, 0.02, zf - zr - 1.1), "MAT_Glow")
    box(P, (0, yb + 0.02, zf - 0.75), (hw * 1.5, 0.02, 0.05), "MAT_Glow")
    box(P, (0, yb + 0.02, zr + 0.75), (hw * 1.5, 0.02, 0.05), "MAT_Glow")
    # fender flares over all four tyres
    for sx in (-1, 1):
        for sz in (-1, 1):
            fender_flare(P, d, sx, sz, L, "MAT_Paint" if style in (0, 1, 6, 7) else ("MAT_Accent" if style == 4 else "MAT_Trim"))
            # bolts along the flare edge (rivet row)
            R_ = d["wr"] * 1.08 + 0.03
            for k in range(9):
                th = math.radians(14 + 152 * k / 8)
                xo = sx * (d["wx"] + d["ww"] * 0.5 + 0.075)
                P.cyl((xo, math.sin(th) * R_ + 0.02, math.cos(th) * R_ + sz * d["wz"]), 0.014, 0.014, 0.012, 'x', "MAT_Steel", 6)
    # fuel cap + antenna + number roundel
    box(P, (hw + 0.004, ys - 0.25, zc0 - 0.30 if style in (0, 3) else zc0 - 0.4), (0.012, 0.11, 0.11), "MAT_Chrome")
    P.tube([(-hw * 0.9, ys + 0.1, zc0 + 0.2), (-hw * 0.9 - 0.04, ys + 0.7, zc0 + 0.1)], 0.006, "MAT_Dark", 5)

    # finish Body / Roof_Gear objects
    P.merge_close(0.0005)
    ob = P.finish(bevel=0.012, bev_seg=2, bev_angle=35, smooth=40)
    ro = R.finish(bevel=0.006, bev_seg=1, bev_angle=35, smooth=45)
    yb_ = yb

    def body_col(p, n, mi):
        # dirt gradient low on the body, kept in B; R reserved for AO
        dirt = max(0.0, min(1.0, (0.55 - p.y) / 0.5))
        return (1.0, 0.0, 1.0 - dirt * 0.6, 1.0)
    paint_vc(ob, lambda p, n, mi: (1.0, 0.0, 1.0, 1.0))
    paint_vc(ro, lambda p, n, mi: (1.0, 0.0, 1.0, 1.0))
    bake_ao(ob, samples=14, dist=0.5, dense=0.075, floor=0.28)
    bake_ao(ro, samples=8, dist=0.4, dense=0.08, floor=0.4)
    ao_to_gray(ob, dust=(0.55, 0.9))
    ao_to_gray(ro)
    ob.name = "Body"
    ro.name = "Roof_Gear"
    return [ob, ro]


def cab_z_off(d, f):
    return d["cab"][2] * f


def split_glass(ob, mats=("MAT_Glass",), name="Windscreen"):
    """Move every face with one of `mats` into its own object (the game hides Windscreen / Roof* in the cockpit view)."""
    me = ob.data
    ids = [i for i, m in enumerate(me.materials) if m and m.name in mats]
    if not any(pl.material_index in ids for pl in me.polygons):
        return None
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    for i in ids:
        bpy.context.object.active_material_index = i
        bpy.ops.object.material_slot_select()
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    for o in bpy.context.selected_objects:
        if o != ob:
            o.name = name
            o.data.name = name
            return o
    return None


def build_all(only=None):
    for i, d in enumerate(TRUCKS):
        if only is not None and i not in only:
            continue
        clear_scene()
        parts = build_truck(d)
        gl = split_glass(parts[0])
        rp = split_glass(parts[0], ("MAT_RoofPaint", "MAT_RoofAccent"), "Roof_Panel")
        objs = parts + ([gl] if gl else [])
        if rp:
            objs.append(rp)
        export_glb(objs, "truck_" + d["name"].lower())
        clear_scene()
        w = build_wheel(d)
        export_glb([w], "wheel_" + d["name"].lower())


if __name__ == "__main__":
    import sys
    reset()
    only = [int(a) for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else None
    build_all(only)
