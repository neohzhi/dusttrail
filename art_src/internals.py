import bpy, bmesh, math, random
from mathutils import Vector, Matrix
from lib import *
from trucks import TRUCKS, layout, box, slab, MATS as TMATS

register_mats({
    "MAT_Engine": dict(color=(0.16, 0.17, 0.20), rough=0.45, metal=0.85),
    "MAT_Alu": dict(color=(0.72, 0.74, 0.78), rough=0.38, metal=1.0),
    "MAT_Copper": dict(color=(0.78, 0.42, 0.22), rough=0.3, metal=1.0),
    "MAT_Hose": dict(color=(0.02, 0.02, 0.025), rough=0.7),
    "MAT_Bottle": dict(color=(0.10, 0.38, 1.0), rough=0.30, metal=0.35, emit=(0.05, 0.22, 0.7), emit_k=0.9),
    "MAT_Core": dict(color=(0.1, 0.9, 1.0), rough=0.2, emit=(0.1, 0.85, 1.0), emit_k=4.0),
    "MAT_Rope": dict(color=(0.08, 0.08, 0.09), rough=0.9),
    "MAT_Gauge": dict(color=(0.9, 0.95, 1.0), rough=0.2, emit=(0.8, 0.95, 1.0), emit_k=1.5),
})


def helix(P, x, z, y0, y1, r, turns, wire, m, per=9):
    n = int(turns * per)
    pts = []
    for i in range(n + 1):
        a = math.tau * i / per
        t = i / n
        pts.append((x + math.cos(a) * r, y0 + (y1 - y0) * t, z + math.sin(a) * r))
    P.tube(pts, wire, m, 5)


def bottle(P, c, r, length, axis, body="MAT_Bottle"):
    h = length * 0.5
    prof = [(0.0001, -h), (r * 0.55, -h + r * 0.15), (r * 0.92, -h + r * 0.5), (r, -h + r * 0.95), (r, h - r * 0.95), (r * 0.92, h - r * 0.5), (r * 0.55, h - r * 0.15),
            (r * 0.30, h - 0.01), (r * 0.30, h + 0.045), (r * 0.18, h + 0.05)]
    P.lathe(prof, body, c=c, axis=axis, segs=18, cap=True)
    # neck valve, gauge, band
    ax = {'x': Vector((1, 0, 0)), 'y': Vector((0, 1, 0)), 'z': Vector((0, 0, 1))}[axis]
    vc = Vector(c) + ax * (h + 0.07)
    P.cyl(tuple(vc), 0.04, 0.04, 0.07, axis, "MAT_Brass", 8)
    for k in (-0.25, 0.25):
        P.lathe([(r * 1.012, k * length - 0.01), (r * 1.012, k * length + 0.01)], "MAT_Steel", c=c, axis=axis, segs=18, cap=False)


def new_empty(name, loc):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'SPHERE'
    e.empty_display_size = 0.1
    # game -> blender
    e.location = (loc[0], -loc[2], loc[1])
    bpy.context.scene.collection.objects.link(e)
    return e


def fin(P, name, bevel=0.006):
    P.merge_close(0.0004)
    ob = P.finish(bevel=bevel, bev_seg=1, bev_angle=35, smooth=45)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    ob.name = name
    return ob


MATLIST = ["MAT_Engine", "MAT_Alu", "MAT_Copper", "MAT_Hose", "MAT_Bottle", "MAT_Core", "MAT_Rope", "MAT_Gauge", "MAT_Steel", "MAT_Dark", "MAT_Chrome",
           "MAT_Brass", "MAT_Red", "MAT_Accent", "MAT_Glow", "MAT_Rubber", "MAT_Trim", "MAT_Amber", "MAT_LED"]


def mk(name):
    P = Part(name)
    for m in MATLIST:
        P.mi(m)
    return P


def build_internals(d):
    L = layout(d)
    hw, yb, ys, zr, zf = L["hw"], L["yb"], L["ys"], L["zr"], L["zf"]
    zc0, zc1 = L["zc0"], L["zc1"]
    wx, wz, wr, ww = d["wx"], d["wz"], d["wr"], d["ww"]
    style = d["style"]
    objs = []
    # ------------------------------------------------------------- engine bay
    if style == 2:
        ec = (0.0, yb + 0.40, (zc0 + zc1) * 0.5 + 0.05)
        zrad = zc1 + 0.12
        yrad = yb + 0.42
    else:
        bz0, bz1 = zc1 + 0.10, zf - 0.22
        ec = (0.0, ys - 0.36, bz0 + (bz1 - bz0) * 0.42)
        zrad = zf - 0.32
        yrad = ys - 0.34
    ex, ey, ez = ec
    P = mk("Engine_Base")
    box(P, (ex, ey, ez), (0.54, 0.34, 0.60), "MAT_Engine")
    for k in range(6):                                    # cylinder fins / head ribs
        box(P, (ex, ey + 0.19, ez - 0.25 + k * 0.10), (0.50, 0.04, 0.05), "MAT_Alu")
    box(P, (ex, ey + 0.23, ez), (0.40, 0.05, 0.50), "MAT_Accent")                 # valve cover (accent colour)
    for sx in (-1, 1):
        box(P, (ex + sx * 0.30, ey + 0.02, ez), (0.07, 0.24, 0.54), "MAT_Alu")      # manifolds
        P.tube([(ex + sx * 0.33, ey, ez - 0.25), (ex + sx * 0.36, ey - 0.12, ez - 0.10), (ex + sx * 0.36, ey - 0.20, ez + 0.28)], 0.035, "MAT_Steel", 8)
    P.cyl((ex, ey - 0.02, ez + 0.36), 0.12, 0.12, 0.10, 'z', "MAT_Dark", 14)       # bell housing / belt pulley
    P.cyl((ex, ey - 0.02, ez - 0.34), 0.09, 0.09, 0.06, 'z', "MAT_Steel", 14)
    # radiator + fan
    box(P, (0, yrad, zrad), (hw * 1.28, 0.52, 0.07), "MAT_Alu")
    for k in range(14):
        box(P, (-hw * 0.58 + k * hw * 0.089, yrad, zrad + 0.045), (0.012, 0.50, 0.03), "MAT_Dark")
    P.cyl((0, yrad, zrad - 0.09), 0.20, 0.20, 0.03, 'z', "MAT_Dark", 14)
    for k in range(5):
        box(P, (0, yrad, zrad - 0.09), (0.34, 0.05, 0.012), "MAT_Steel", rot=(0, 0, k * 36))
    box(P, (hw * 0.62, yrad + 0.34, zrad - 0.10), (0.15, 0.16, 0.18), "MAT_Copper")   # coolant tank
    P.tube([(hw * 0.62, yrad + 0.30, zrad - 0.10), (hw * 0.35, ey + 0.1, ez + 0.2), (ex + 0.2, ey + 0.1, ez + 0.3)], 0.035, "MAT_Hose", 8)
    box(P, (-hw * 0.62, ys - 0.28 if style != 2 else yb + 0.30, ez - 0.15), (0.24, 0.20, 0.18), "MAT_Dark")        # battery
    box(P, (-hw * 0.62, ys - 0.17 if style != 2 else yb + 0.41, ez - 0.15), (0.20, 0.03, 0.06), "MAT_Red")
    objs.append(fin(P, "Engine_Base"))
    # tier add-ons -------------------------------------------------
    P = mk("Engine_T1")        # cold-air intake
    box(P, (ex - 0.38, ey + 0.20, ez + 0.30), (0.22, 0.22, 0.22), "MAT_Alu")
    P.cyl((ex - 0.38, ey + 0.20, ez + 0.44), 0.11, 0.11, 0.12, 'z', "MAT_Accent", 16)
    P.tube([(ex - 0.38, ey + 0.20, ez + 0.20), (ex - 0.30, ey + 0.30, ez + 0.05), (ex - 0.12, ey + 0.30, ez - 0.05)], 0.05, "MAT_Hose", 8)
    objs.append(fin(P, "Engine_T1"))
    P = mk("Engine_T2")        # turbocharger
    tx, ty, tz = ex + 0.40, ey + 0.12, ez + 0.10
    P.lathe([(0.0001, -0.10), (0.13, -0.08), (0.17, 0.0), (0.12, 0.10), (0.05, 0.13), (0.0001, 0.13)], "MAT_Alu", c=(tx, ty, tz), axis='z', segs=18)
    P.lathe([(0.0001, -0.10), (0.10, -0.10), (0.10, -0.2), (0.0001, -0.2)], "MAT_Copper", c=(tx, ty, tz + 0.0), axis='z', segs=14)
    P.tube([(tx, ty + 0.1, tz + 0.12), (tx - 0.1, ty + 0.25, tz + 0.2), (ex - 0.2, ey + 0.3, ez + 0.1)], 0.04, "MAT_Hose", 8)
    P.cyl((tx, ty, tz - 0.2), 0.05, 0.05, 0.12, 'z', "MAT_Chrome", 10)
    objs.append(fin(P, "Engine_T2"))
    P = mk("Engine_T3")        # front-mount intercooler with end tanks
    box(P, (0, yrad + 0.02, zrad + 0.11), (hw * 1.12, 0.30, 0.09), "MAT_Alu")
    for k in range(12):
        box(P, (-hw * 0.5 + k * hw * 0.09, yrad + 0.02, zrad + 0.165), (0.012, 0.28, 0.02), "MAT_Dark")
    for sx in (-1, 1):
        box(P, (sx * hw * 0.62, yrad + 0.02, zrad + 0.11), (0.07, 0.30, 0.13), "MAT_Accent")
        P.tube([(sx * hw * 0.62, yrad + 0.05, zrad + 0.05), (sx * hw * 0.55, yrad + 0.3, zrad - 0.1), (sx * 0.3, ey + 0.2, ez + 0.1)], 0.035, "MAT_Hose", 8)
    objs.append(fin(P, "Engine_T3"))
    P = mk("Engine_T4")        # ECU + coloured headers + coil packs
    box(P, (ex + 0.1, ey + 0.30, ez - 0.12), (0.22, 0.04, 0.16), "MAT_Gauge")
    for k in range(6):
        box(P, (ex, ey + 0.29, ez - 0.25 + k * 0.10), (0.07, 0.07, 0.05), "MAT_Accent")
    for sx in (-1, 1):
        P.tube([(ex + sx * 0.28, ey + 0.05, ez - 0.25), (ex + sx * 0.38, ey + 0.1, ez - 0.30), (ex + sx * 0.44, ey - 0.2, ez - 0.05)], 0.032, "MAT_Copper", 8)
    objs.append(fin(P, "Engine_T4"))
    P = mk("Engine_T5")        # plasma core: glowing rings floating above the block
    P.lathe([(0.0001, -0.07), (0.07, -0.05), (0.09, 0.0), (0.07, 0.05), (0.0001, 0.07)], "MAT_Core", c=(ex, ey + 0.40, ez), axis='y', segs=16)
    for k in range(2):
        P.lathe([(0.15 + k * 0.05, -0.008), (0.15 + k * 0.05, 0.008)], "MAT_Core", c=(ex, ey + 0.40, ez), axis='y', segs=28, cap=False)
    P.tube([(ex, ey + 0.34, ez), (ex, ey + 0.23, ez)], 0.012, "MAT_Core", 6)
    objs.append(fin(P, "Engine_T5", 0.0))

    # ------------------------------------------------------------- suspension + chassis
    P = mk("Susp_Base")
    for sz in (-1, 1):
        z = sz * wz
        P.cyl((0, 0.0, z), 0.055, 0.055, wx * 2 - ww, 'x', "MAT_Dark", 10)               # axle tube
        P.cyl((0, 0.0, z), 0.14, 0.14, 0.26, 'z', "MAT_Steel", 14)                        # diff
        for sx in (-1, 1):
            xlo = sx * (hw - 0.34)
            xup = sx * (hw - 0.14)
            ylo, yup = 0.07, yb + 0.50
            # coilover: damper body + spring + eyelets
            P.cyl((xlo + (xup - xlo) * 0.30, ylo + (yup - ylo) * 0.30, z), 0.035, 0.035, 0.34, 'y', "MAT_Alu", 10)
            helix(P, xup, z, yup - 0.46, yup - 0.04, 0.062, 7, 0.011, "MAT_Accent")
            P.cyl((xup, yup - 0.0, z), 0.05, 0.05, 0.04, 'y', "MAT_Dark", 10)
            # lower arms (A-arm) and upper link
            P.tube([(sx * 0.18, yb + 0.09, z - 0.40), (sx * (wx - ww * 0.5 - 0.06), 0.0, z)], 0.030, "MAT_Steel", 7)
            P.tube([(sx * 0.18, yb + 0.09, z + 0.40), (sx * (wx - ww * 0.5 - 0.06), 0.0, z)], 0.030, "MAT_Steel", 7)
            P.tube([(sx * 0.22, yb + 0.30, z), (sx * (wx - ww * 0.5 - 0.06), 0.25, z)], 0.026, "MAT_Steel", 7)
    # ladder frame, driveshafts, tank, exhaust
    for sx in (-1, 1):
        box(P, (sx * 0.34, yb + 0.12, 0.0), (0.08, 0.14, zf - zr - 0.6), "MAT_Dark")
    for k in range(5):
        box(P, (0, yb + 0.12, zr + 0.55 + k * (zf - zr - 1.1) / 4), (0.72, 0.07, 0.08), "MAT_Dark")
    P.tube([(0, 0.06, -wz), (0, 0.10, 0), (0, 0.06, wz)], 0.04, "MAT_Steel", 8)
    P.cyl((0, yb + 0.05, zr + 0.85), 0.20, 0.20, 0.60, 'x', "MAT_Alu", 14)            # fuel tank
    P.tube([(-0.20, yb + 0.03, zf - 0.9), (-0.22, yb - 0.02, 0.0), (-0.20, yb + 0.0, zr + 0.2)], 0.045, "MAT_Steel", 8)     # exhaust
    P.cyl((0, ey - 0.28 if False else yb + 0.18, 0.15), 0.12, 0.12, 0.30, 'z', "MAT_Steel", 12)                              # gearbox / transfer
    objs.append(fin(P, "Susp_Base"))
    P = mk("Susp_T1")           # anti-roll bars
    for z in (-wz * 0.82, wz * 0.82):
        P.tube([(-(wx - 0.3), 0.10, z), (-(wx - 0.4), 0.10, z - 0.22), (wx - 0.4, 0.10, z - 0.22), (wx - 0.3, 0.10, z)], 0.026, "MAT_Accent", 8)
    objs.append(fin(P, "Susp_T1"))
    P = mk("Susp_T2")           # piggy-back reservoirs
    for sz in (-1, 1):
        for sx in (-1, 1):
            xup = sx * (hw - 0.14)
            P.cyl((xup - sx * 0.10, yb + 0.22, sz * wz + 0.10), 0.040, 0.040, 0.20, 'y', "MAT_Alu", 10)
            P.tube([(xup, yb + 0.30, sz * wz), (xup - sx * 0.10, yb + 0.30, sz * wz + 0.10)], 0.012, "MAT_Hose", 5)
            P.cyl((xup - sx * 0.10, yb + 0.33, sz * wz + 0.10), 0.043, 0.043, 0.015, 'y', "MAT_Accent", 10)
    objs.append(fin(P, "Susp_T2"))
    P = mk("Susp_T3")           # long-travel upper arms + bump stops
    for sz in (-1, 1):
        for sx in (-1, 1):
            z = sz * wz
            P.tube([(sx * 0.16, yb + 0.40, z - 0.34), (sx * (wx - ww * 0.5 - 0.03), 0.28, z)], 0.026, "MAT_Accent", 7)
            P.tube([(sx * 0.16, yb + 0.40, z + 0.34), (sx * (wx - ww * 0.5 - 0.03), 0.28, z)], 0.026, "MAT_Accent", 7)
            P.cyl((sx * (hw - 0.30), yb + 0.18, z - 0.14), 0.04, 0.05, 0.08, 'y', "MAT_Amber", 8)
    objs.append(fin(P, "Susp_T3"))
    P = mk("Susp_T4")           # panhard bar + braces
    for sz in (-1, 1):
        P.tube([(-(hw - 0.1), yb + 0.18, sz * wz + 0.22), ((hw - 0.1), yb + 0.05, sz * wz + 0.22)], 0.03, "MAT_Steel", 8)
        P.tube([(-0.30, yb + 0.30, sz * wz), (0.30, yb + 0.30, sz * wz)], 0.03, "MAT_Steel", 8)
    objs.append(fin(P, "Susp_T4"))
    P = mk("Susp_T5")           # glowing air-ride bags
    for sz in (-1, 1):
        for sx in (-1, 1):
            xup = sx * (hw - 0.14)
            P.lathe([(0.0001, 0.0), (0.075, 0.0), (0.095, 0.05), (0.075, 0.10), (0.095, 0.15), (0.075, 0.18), (0.0001, 0.18)], "MAT_Core", c=(xup + sx * 0.0, yb + 0.55, sz * wz - 0.14 * 0), axis='y', segs=14)
    objs.append(fin(P, "Susp_T5", 0.0))

    # ------------------------------------------------------------- nitro (visible in the world)
    if style == 0:
        ny = ys - 0.10 + 0.13
    elif style == 1:
        ny = ys + 0.05
    elif style == 2:
        ny = ys - 0.10 - 0.01 + 0.13
    else:
        ny = ys - 0.20 + 0.05 + 0.13
    nz0 = (zr + 0.14) if style != 2 else (zc0 - 0.55)
    span = (zc0 - 0.20 - nz0) if style != 2 else 0.5
    nr = 0.105
    bl = min(hw * 1.7, 1.15)
    P = mk("Nitro_Base")
    zc = nz0 + 0.12
    box(P, (0, ny - nr - 0.03, (nz0 + (nz0 + 0.55 if style != 2 else zc0 - 0.1)) * 0.5), (bl * 0.95, 0.04, 0.62 if style != 2 else 0.8), "MAT_Dark")
    bottle(P, (0, ny, zc), nr, bl * 0.82, 'x')
    P.tube([(bl * 0.41 + 0.04, ny, zc), (bl * 0.41 + 0.12, ny + 0.02, zc), (hw * 0.8, ny + 0.10, zc + 0.05)], 0.015, "MAT_Hose", 6)
    P.cyl((-bl * 0.2, ny + nr + 0.01, zc), 0.045, 0.045, 0.02, 'y', "MAT_Gauge", 12)
    if style == 1:
        for sx in (-0.32, 0.32):
            for dz in (0.0, 0.47):
                P.tube([(sx * bl, yb + 0.345, zc + dz), (sx * bl, ny - nr - 0.02, zc + dz)], 0.02, "MAT_Steel", 6)
    objs.append(fin(P, "Nitro_Base"))
    for ti, (dz, rr, ln) in enumerate(((0.235, nr, 0.82), (0.47, nr, 0.82))):
        P = mk("Nitro_T%d" % (ti + 1))
        bottle(P, (0, ny, zc + dz), rr, bl * ln, 'x', "MAT_Bottle")
        P.cyl((-bl * 0.2, ny + nr + 0.01, zc + dz), 0.045, 0.045, 0.02, 'y', "MAT_Gauge", 12)
        objs.append(fin(P, "Nitro_T%d" % (ti + 1)))
    P = mk("Nitro_T3")      # manifold + purge nozzles
    P.tube([(bl * 0.41 + 0.05, ny, zc), (bl * 0.41 + 0.05, ny, zc + 0.47)], 0.022, "MAT_Brass", 8)
    for k in range(3):
        P.cyl((bl * 0.41 + 0.05, ny + 0.05, zc + 0.235 * k), 0.03, 0.03, 0.06, 'y', "MAT_Chrome", 8)
    P.cyl((bl * 0.41 + 0.05, ny - 0.0, zc + 0.47), 0.03, 0.03, 0.08, 'z', "MAT_Core", 8)
    objs.append(fin(P, "Nitro_T3"))
    P = mk("Nitro_T4")      # bottle warmer wraps (accent)
    for k in range(3):
        for sx in (-0.30, 0.30):
            P.lathe([(nr * 1.04, -0.03), (nr * 1.04, 0.03)], "MAT_Accent", c=(sx * bl * 0.5, ny, zc + 0.235 * k), axis='x', segs=18, cap=False)
    objs.append(fin(P, "Nitro_T4", 0.0))
    P = mk("Nitro_T5")      # plasma rings around all bottles
    for k in range(3):
        P.lathe([(nr * 1.12, -0.012), (nr * 1.12, 0.012)], "MAT_Core", c=(0.0, ny, zc + 0.235 * k), axis='x', segs=18, cap=False)
    box(P, (0, ny + nr + 0.07, zc + 0.235), (bl * 0.7, 0.012, 0.012), "MAT_Core")
    objs.append(fin(P, "Nitro_T5", 0.0))
    # exhaust nitro flame tips (rear) are part of the base body; purge ports are the nozzles above

    # ------------------------------------------------------------- winch (front bumper)
    wy = yb + 0.46
    wzp = zf + 0.20
    P = mk("Winch_Base")
    box(P, (0, wy - 0.12, wzp - 0.02), (0.62, 0.05, 0.22), "MAT_Steel")             # mounting plate
    P.cyl((0, wy, wzp), 0.075, 0.075, 0.36, 'x', "MAT_Steel", 14)                    # drum
    for sx in (-1, 1):
        P.cyl((sx * 0.20, wy, wzp), 0.10, 0.10, 0.03, 'x', "MAT_Dark", 14)           # flanges
    box(P, (0.30, wy, wzp), (0.22, 0.16, 0.15), "MAT_Dark")                          # motor
    P.cyl((0.30, wy, wzp + 0.0), 0.07, 0.07, 0.24, 'x', "MAT_Engine", 12)
    box(P, (0, wy - 0.02, wzp + 0.14), (0.40, 0.045, 0.05), "MAT_Chrome")            # fairlead rollers
    for sx in (-1, 1):
        box(P, (sx * 0.21, wy - 0.02, wzp + 0.14), (0.035, 0.12, 0.07), "MAT_Steel")
    P.tube([(0, wy - 0.07, wzp + 0.03), (0, wy - 0.08, wzp + 0.14), (0, wy - 0.18, wzp + 0.30)], 0.008, "MAT_Rope", 5)
    P.lathe([(0.0001, 0), (0.04, -0.01), (0.04, -0.05), (0.02, -0.09)], "MAT_Red", c=(0, wy - 0.20, wzp + 0.30), axis='y', segs=10)      # hook
    objs.append(fin(P, "Winch_Base"))
    P = mk("Winch_T1")      # bigger motor + control solenoid
    box(P, (-0.30, wy, wzp), (0.22, 0.16, 0.15), "MAT_Dark")
    box(P, (0.0, wy + 0.14, wzp - 0.04), (0.20, 0.07, 0.10), "MAT_Engine")
    objs.append(fin(P, "Winch_T1"))
    P = mk("Winch_T2")      # synthetic rope in accent colour
    P.lathe([(0.062, -0.14), (0.080, -0.14), (0.080, 0.14), (0.062, 0.14)], "MAT_Accent", c=(0, wy, wzp), axis='x', segs=16, cap=False)
    objs.append(fin(P, "Winch_T2", 0.0))
    P = mk("Winch_T3")      # armoured guard + LED
    P.tube([(-0.30, wy + 0.13, wzp + 0.10), (-0.30, wy + 0.20, wzp + 0.10), (0.30, wy + 0.20, wzp + 0.10), (0.30, wy + 0.13, wzp + 0.10)], 0.018, "MAT_Steel", 7)
    box(P, (0, wy + 0.19, wzp + 0.11), (0.14, 0.03, 0.02), "MAT_LED")
    objs.append(fin(P, "Winch_T3"))
    P = mk("Winch_T4")      # dual rope spools
    for sx in (-1, 1):
        P.cyl((sx * 0.14, wy + 0.0, wzp - 0.12), 0.06, 0.06, 0.10, 'x', "MAT_Steel", 12)
    P.tube([(0.14, wy + 0.06, wzp - 0.12), (0.10, wy + 0.1, wzp - 0.02)], 0.01, "MAT_Rope", 5)
    objs.append(fin(P, "Winch_T4"))
    P = mk("Winch_T5")      # magnetic grapple head + energy coils
    for sx in (-0.12, 0.0, 0.12):
        P.lathe([(0.088, -0.012), (0.088, 0.012)], "MAT_Core", c=(sx, wy, wzp), axis='x', segs=18, cap=False)
    P.lathe([(0.0001, 0.02), (0.05, 0.0), (0.055, -0.04), (0.03, -0.07), (0.0001, -0.07)], "MAT_Core", c=(0, wy - 0.20, wzp + 0.30), axis='y', segs=12)
    objs.append(fin(P, "Winch_T5", 0.0))

    # ------------------------------------------------------------- hotspot empties (positions read by the garage camera / markers)
    hs = {
        "HS_Engine": (ex, ey + 0.2, ez),
        "HS_Nitro": (0.0, ny, zc + 0.235),
        "HS_Winch": (0.0, wy, wzp + 0.05),
        "HS_Body": (0.0, ys, (zc0 + zc1) * 0.5),
        "HS_Lamps": (hw * 0.70, ys - d["body"][1] * 0.22, zf + 0.04),
        "HS_Glow": (hw - 0.1, yb + 0.02, 0.0),
        "HS_Susp": (hw - 0.14, yb + 0.30, wz),
        "HS_Tyre": (wx, 0.0, wz),
        "HS_Rim": (wx + ww * 0.5, 0.0, wz),
        "HS_Trim": (0.0, yb + 0.20, zf + 0.12),
        "HS_Accent": (0.13, ys + 0.05, zc1 + (zf - zc1) * 0.5),
    }
    for k, v in hs.items():
        objs.append(new_empty(k, v))
    return objs


def build_all(only=None):
    for i, d in enumerate(TRUCKS):
        if only is not None and i not in only:
            continue
        clear_scene()
        objs = build_internals(d)
        export_glb(objs, "inner_" + d["name"].lower())
        clear_scene()


if __name__ == "__main__":
    import sys
    reset()
    only = [int(a) for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else None
    build_all(only)
