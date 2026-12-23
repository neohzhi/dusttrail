import bpy, bmesh, math, random
from mathutils import Vector, Matrix
from lib import *
from trucks import box, slab
from props_race import hring, tire, RM
import props_race

register_mats({
    "MAT_Floor": dict(color=(0.10, 0.105, 0.12), rough=0.12, metal=0.1),
    "MAT_Wall": dict(color=(0.38, 0.40, 0.43), rough=0.85),
    "MAT_WallDark": dict(color=(0.13, 0.14, 0.16), rough=0.8),
    "MAT_Brick": dict(color=(0.30, 0.17, 0.13), rough=0.95),
    "MAT_Alu": dict(color=(0.72, 0.74, 0.78), rough=0.45, metal=1.0),
    "MAT_LightPanel": dict(color=(1.0, 0.93, 0.8), rough=0.3, emit=(1.0, 0.92, 0.78), emit_k=4.0),
    "MAT_Cyan": dict(color=(0.1, 0.85, 1.0), rough=0.3, emit=(0.1, 0.85, 1.0), emit_k=3.0),
    "MAT_Magenta": dict(color=(0.9, 0.2, 1.0), rough=0.3, emit=(0.9, 0.2, 1.0), emit_k=3.0),
    "MAT_Blue": dict(color=(0.10, 0.25, 0.55), rough=0.5, metal=0.2),
    "MAT_Jerry": dict(color=(0.75, 0.55, 0.05), rough=0.5),
    "MAT_Screen": dict(color=(0.1, 0.9, 0.8), rough=0.2, emit=(0.1, 0.9, 0.8), emit_k=1.5),
})
register_mats(RM)


def P_(name, mats):
    P = Part(name)
    for m in mats:
        P.mi(m)
    return P


def room_shell():
    P = P_("Shell", ["MAT_Wall", "MAT_WallDark", "MAT_Concrete", "MAT_Hazard", "MAT_Steel", "MAT_Alu", "MAT_Dark", "MAT_LightPanel", "MAT_Glass", "MAT_Brick", "MAT_Red"])
    W, D, H = 9.5, 12.0, 6.0
    # walls with wainscot, panels, pilasters
    for (cx, cz, sx, sz) in ((0, -D, W * 2, 0.4), (0, D, W * 2, 0.4), (-W, 0, 0.4, D * 2), (W, 0, 0.4, D * 2)):
        box(P, (cx, H / 2, cz), (sx, H, sz), "MAT_Wall")
    # lower dark wainscot + hazard kick strips
    for (cx, cz, sx, sz) in ((0, -D + 0.22, W * 2, 0.06), (0, D - 0.22, W * 2, 0.06), (-W + 0.22, 0, 0.06, D * 2), (W - 0.22, 0, 0.06, D * 2)):
        box(P, (cx, 0.55, cz), (sx, 1.1, sz), "MAT_WallDark")
        box(P, (cx, 0.06, cz), (sx + (0.02 if sx < 1 else 0), 0.12, sz + (0.02 if sz < 1 else 0)), "MAT_Hazard")
    # pilasters + horizontal panel seams
    for k in range(-4, 5):
        z = k * 2.6
        for sx in (-1, 1):
            box(P, (sx * (W - 0.28), H / 2, z), (0.22, H, 0.28), "MAT_Concrete")
        box(P, (k * 2.1, H / 2, -D + 0.26), (0.24, H, 0.2), "MAT_Concrete")
    for y in (2.2, 3.4, 4.6):
        for (cx, cz, sx, sz) in ((0, -D + 0.22, W * 2, 0.03), (-W + 0.22, 0, 0.03, D * 2), (W - 0.22, 0, 0.03, D * 2)):
            box(P, (cx, y, cz), (sx, 0.03, sz), "MAT_Dark")
    # roller door on the back wall (rear of the scene) with window slits
    box(P, (0, 2.0, -D + 0.30), (6.6, 4.0, 0.12), "MAT_Alu")
    for k in range(16):
        box(P, (0, 0.13 + k * 0.25, -D + 0.38), (6.5, 0.03, 0.04), "MAT_Dark")
    for k in range(6):
        box(P, (-2.5 + k, 3.6, -D + 0.37), (0.7, 0.18, 0.03), "MAT_Glass")
    box(P, (0, 4.15, -D + 0.34), (7.0, 0.35, 0.3), "MAT_Steel")                 # door box
    for sx in (-1, 1):
        box(P, (sx * 3.45, 2.1, -D + 0.34), (0.2, 4.3, 0.24), "MAT_Steel")
    # clerestory windows high on the side walls
    for sx in (-1, 1):
        for k in range(5):
            z = -8 + k * 4.0
            box(P, (sx * (W - 0.18), 4.9, z), (0.06, 0.9, 2.4), "MAT_Glass")
            box(P, (sx * (W - 0.22), 4.9, z), (0.04, 1.0, 0.1), "MAT_Dark")
    # ceiling + steel trusses + hanging light strips
    box(P, (0, H + 0.1, 0), (W * 2, 0.2, D * 2), "MAT_WallDark")
    for k in range(-4, 5):
        z = k * 2.6
        box(P, (0, H - 0.25, z), (W * 2, 0.34, 0.16), "MAT_Steel")
        box(P, (0, H - 0.55, z), (W * 2, 0.07, 0.07), "MAT_Steel")
        for j in range(-8, 8):
            P.tube([(j * 1.2, H - 0.55, z), (j * 1.2 + 0.6, H - 0.12, z)], 0.025, "MAT_Steel", 4)
    for sx in (-1, 1):
        for k in range(-2, 3):
            z = k * 4.6
            box(P, (sx * 2.7, H - 0.62, z), (0.28, 0.07, 3.6), "MAT_LightPanel")
            box(P, (sx * 2.7, H - 0.58, z), (0.40, 0.07, 3.72), "MAT_Dark")
    # tool wall (pegboard + tools) on the left; shelving on the right
    box(P, (-W + 0.45, 2.4, -4.2), (0.1, 2.4, 6.0), "MAT_WallDark")
    for k in range(18):
        z = -6.8 + k * 0.32
        for (y, hh) in ((1.6, 0.7), (2.3, 0.9), (3.0, 0.55)):
            box(P, (-W + 0.52, y, z), (0.05, hh * (0.6 + 0.4 * ((k * 7) % 5) / 4), 0.07), "MAT_Steel" if k % 3 else "MAT_Red")
    # floor markings painted as thin raised strips
    for (cx, cz, sx, sz, m) in ((0, 0, 8.4, 0.12, "MAT_Hazard"), (0, 0, 0.12, 8.4, "MAT_Hazard")):
        pass
    for sx in (-1, 1):
        box(P, (sx * 4.6, 0.012, 0.0), (0.16, 0.024, 16.0), "MAT_Hazard")
    box(P, (0, 0.012, 6.2), (9.4, 0.024, 0.16), "MAT_Hazard")
    box(P, (0, 0.012, -6.2), (9.4, 0.024, 0.16), "MAT_Hazard")
    ob = P.finish(bevel=0.008, bev_seg=1, bev_angle=35, smooth=40)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    bake_ao(ob, samples=6, dist=2.0, dense=0.9, floor=0.5)
    ao_to_gray(ob)
    ob.name = "Shell"
    return ob


def floor_obj():
    P = P_("Floor", ["MAT_Floor", "MAT_Dark"])
    P.loft([[Vector((-9.4, 0, -11.9)), Vector((9.4, 0, -11.9)), Vector((9.4, 0, 11.9)), Vector((-9.4, 0, 11.9))],
            [Vector((-9.4, -0.1, -11.9)), Vector((9.4, -0.1, -11.9)), Vector((9.4, -0.1, 11.9)), Vector((-9.4, -0.1, 11.9))]], "MAT_Floor", True, True)
    # drain grate + tyre-mark stripes
    for k in range(10):
        box(P, (-6.0 + k * 0.1, 0.004, -5.0), (0.05, 0.008, 1.4), "MAT_Dark")
    ob = P.finish(bevel=0.0, smooth=60)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    ob.name = "Floor"
    return ob


def platform():
    """Low ring dais + glowing holo-floor markings. The centre stays open so the glossy floor can reflect the truck."""
    P = P_("Platform", ["MAT_Dark", "MAT_Steel", "MAT_Cyan", "MAT_Hazard", "MAT_Carbon", "MAT_Alu"])
    P.lathe([(3.30, 0.0), (3.30, 0.05), (3.42, 0.065), (3.82, 0.065), (3.92, 0.05), (3.98, 0.0)], "MAT_Carbon", segs=72, cap=False)
    P.lathe([(3.42, 0.066), (3.48, 0.066), (3.48, 0.072), (3.42, 0.072)], "MAT_Cyan", segs=72, cap=False)
    for k in range(36):
        a = math.tau * k / 36
        box(P, (math.cos(a) * 3.70, 0.068, math.sin(a) * 3.70), (0.26, 0.012, 0.08), "MAT_Hazard" if k % 2 == 0 else "MAT_Dark", rot=(0, -math.degrees(a), 0))
    # holo floor rings and tick marks (paper-thin, sitting just above the glass floor)
    for r0, r1 in ((2.95, 3.0), (2.0, 2.03), (1.1, 1.12)):
        P.lathe([(r0, 0.012), (r1, 0.012), (r1, 0.016), (r0, 0.016)], "MAT_Cyan", segs=72, cap=False)
    for k in range(24):
        a = math.tau * k / 24
        r = 2.45
        box(P, (math.cos(a) * r, 0.014, math.sin(a) * r), (0.9 if k % 3 == 0 else 0.45, 0.004, 0.03), "MAT_Cyan", rot=(0, -math.degrees(a), 0))
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(P, (sx * 1.8, 0.012, sz * 1.4), (0.5, 0.004, 0.04), "MAT_Steel")
    ob = P.finish(bevel=0.004, bev_seg=1, bev_angle=35, smooth=50)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    ob.name = "Platform"
    return ob


def pylons():
    """Low holo-emitter posts around the dais (kept short so they never block the orbit camera)."""
    P = P_("Pylons", ["MAT_Carbon", "MAT_Cyan", "MAT_Steel", "MAT_Dark"])
    for k in range(6):
        a = math.tau * k / 6 + math.pi / 6
        c = (math.cos(a) * 5.3, 0, math.sin(a) * 5.3)
        P.lathe([(0.30, 0), (0.26, 0.06), (0.14, 0.12), (0.12, 0.62), (0.19, 0.72), (0.10, 0.80)], "MAT_Carbon", c=c, axis='y', segs=10)
        P.lathe([(0.125, 0.30), (0.125, 0.34)], "MAT_Cyan", c=c, axis='y', segs=10, cap=False)
        P.lathe([(0.0001, 0.80), (0.08, 0.84), (0.0001, 0.93)], "MAT_Cyan", c=c, axis='y', segs=10)
    ob = P.finish(bevel=0.0, smooth=60)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    ob.name = "Pylons"
    return ob


def workshop_props():
    P = P_("Props", ["MAT_Red", "MAT_Steel", "MAT_Dark", "MAT_Wood", "MAT_Rubber", "MAT_Blue", "MAT_Jerry", "MAT_Concrete", "MAT_Alu", "MAT_Engine", "MAT_Orange",
                     "MAT_Screen", "MAT_Hazard", "MAT_Carbon", "MAT_White", "MAT_Copper", "MAT_Hose", "MAT_Brass"])
    register_mats({"MAT_Engine": dict(color=(0.16, 0.17, 0.20), rough=0.45, metal=0.85), "MAT_Copper": dict(color=(0.78, 0.42, 0.22), rough=0.3, metal=1.0),
                   "MAT_Hose": dict(color=(0.02, 0.02, 0.025), rough=0.7), "MAT_Brass": dict(color=(0.75, 0.5, 0.12), rough=0.35, metal=1.0)})
    # --- workbench (left wall, back half)
    bx, bz = -8.2, -5.6
    box(P, (bx, 0.92, bz), (1.0, 0.07, 5.0), "MAT_Wood")
    box(P, (bx, 0.44, bz), (0.9, 0.84, 4.8), "MAT_Steel")
    for k in range(4):
        box(P, (bx + 0.46, 0.60, bz - 1.8 + k * 1.2), (0.03, 0.34, 1.0), "MAT_Dark")
        box(P, (bx + 0.47, 0.24, bz - 1.8 + k * 1.2), (0.03, 0.30, 1.0), "MAT_Dark")
        box(P, (bx + 0.485, 0.60, bz - 1.8 + k * 1.2), (0.02, 0.03, 0.4), "MAT_Steel")
    # vise, laptop, parts on the bench
    box(P, (bx + 0.1, 1.02, bz + 1.6), (0.22, 0.14, 0.3), "MAT_Dark")
    P.cyl((bx + 0.1, 1.15, bz + 1.6), 0.025, 0.025, 0.3, 'z', "MAT_Steel", 8)
    box(P, (bx + 0.1, 0.97, bz - 0.6), (0.36, 0.02, 0.26), "MAT_Dark")
    box(P, (bx - 0.07, 1.10, bz - 0.6), (0.02, 0.24, 0.26), "MAT_Screen", rot=(0, 0, -12))
    for k in range(4):
        P.cyl((bx + 0.1, 0.97, bz - 2.0 + k * 0.28), 0.06, 0.06, 0.12, 'y', "MAT_Steel" if k % 2 else "MAT_Brass", 10)
    # --- rolling tool chest (red)
    cx, cz = -7.8, -2.4
    box(P, (cx, 0.62, cz), (0.75, 1.1, 1.5), "MAT_Red")
    box(P, (cx, 1.22, cz), (0.78, 0.4, 1.52), "MAT_Red")
    for k in range(7):
        box(P, (cx + 0.38, 0.30 + k * 0.17, cz), (0.015, 0.012, 1.3), "MAT_Dark")
        box(P, (cx + 0.39, 0.34 + k * 0.17, cz), (0.02, 0.025, 0.5), "MAT_Steel")
    box(P, (cx, 1.44, cz), (0.80, 0.03, 1.56), "MAT_Steel")
    for sz in (-1, 1):
        for sx in (-1, 1):
            P.cyl((cx + sx * 0.3, 0.05, cz + sz * 0.6), 0.05, 0.05, 0.04, 'x', "MAT_Rubber", 10)
    # --- engine stand with a spare engine block (ties into the Engine upgrade)
    ex, ez = -7.2, 1.2
    box(P, (ex, 0.06, ez), (1.5, 0.08, 0.14), "MAT_Steel")
    box(P, (ex, 0.06, ez), (0.14, 0.08, 1.5), "MAT_Steel")
    P.tube([(ex, 0.1, ez), (ex, 1.05, ez)], 0.05, "MAT_Steel", 8)
    box(P, (ex, 1.15, ez), (0.7, 0.45, 0.7), "MAT_Engine")
    for k in range(4):
        box(P, (ex, 1.42, ez - 0.27 + k * 0.18), (0.6, 0.05, 0.07), "MAT_Alu")
    box(P, (ex, 1.45, ez), (0.5, 0.07, 0.5), "MAT_Orange")
    # --- hydraulic hoist crane behind the engine
    P.tube([(ex - 1.0, 0.06, ez + 1.2), (ex - 1.0, 2.5, ez + 1.2), (ex + 0.0, 3.0, ez + 0.2)], 0.06, "MAT_Blue", 8)
    P.tube([(ex - 1.0, 0.06, ez + 1.2), (ex + 0.6, 0.06, ez + 1.2)], 0.05, "MAT_Blue", 8)
    P.tube([(ex, 3.0, ez + 0.2), (ex, 2.0, ez + 0.2)], 0.01, "MAT_Steel", 4)
    # --- tyre rack (right wall) with stacked tyres
    rx = 8.3
    for k in range(3):
        box(P, (rx, 0.4 + k * 1.1, 4.0), (0.8, 0.06, 5.2), "MAT_Steel")
    for sz in (-1, 1):
        for k in range(3):
            pass
    for sz in (1.9, 6.1):
        P.tube([(rx - 0.38, 0, sz), (rx - 0.38, 3.2, sz)], 0.04, "MAT_Steel", 6)
        P.tube([(rx + 0.38, 0, sz), (rx + 0.38, 3.2, sz)], 0.04, "MAT_Steel", 6)
    for lvl in range(3):
        for k in range(4):
            tire(P, (rx, 0.55 + lvl * 1.1 + 0.0, 2.4 + k * 1.15), 0.62, 0.46, "MAT_Rubber", None)
    # tyres on the rack are laid on their sides? rotate: lathe axis is Y so they lie flat; stack a few upright via boxes is skipped
    # --- oil drums + jerry cans + parts shelves (back right)
    for k in range(4):
        P.cyl((7.9, 0.45, -9.8 + k * 0.7), 0.30, 0.30, 0.9, 'y', "MAT_Blue", 14)
        P.lathe([(0.30, 0.0), (0.30, 0.02)], "MAT_Steel", c=(7.9, 0.45, -9.8 + k * 0.7), axis='y', segs=14, cap=False)
        for h in (-0.3, 0.0, 0.3):
            P.lathe([(0.305, 0.45 + h - 0.015), (0.305, 0.45 + h + 0.015)], "MAT_Steel", c=(7.9, 0, -9.8 + k * 0.7), axis='y', segs=14, cap=False)
    for k in range(3):
        box(P, (7.6, 0.2, -7.0 + k * 0.4), (0.3, 0.4, 0.3), "MAT_Jerry")
        box(P, (7.6, 0.43, -7.0 + k * 0.4), (0.1, 0.07, 0.1), "MAT_Dark")
    for lvl in range(4):
        box(P, (8.8, 0.5 + lvl * 0.9, -9.0), (0.7, 0.05, 3.0), "MAT_Steel")
        for k in range(5):
            box(P, (8.8, 0.74 + lvl * 0.9, -10.0 + k * 0.6), (0.5, 0.35, 0.42), "MAT_Orange" if (k + lvl) % 3 == 0 else "MAT_Dark")
    # --- compressor on the right wall + air hose reel
    P.cyl((7.8, 0.55, 0.2), 0.32, 0.32, 1.2, 'z', "MAT_Red", 14)
    box(P, (7.8, 1.05, 0.2), (0.4, 0.4, 0.6), "MAT_Dark")
    for sz in (-0.4, 0.4):
        box(P, (7.8, 0.12, 0.2 + sz), (0.5, 0.24, 0.1), "MAT_Steel")
    # --- floor jack, jack stands, roller creeper, cones
    jx, jz = 6.0, -3.6
    box(P, (jx, 0.12, jz), (1.2, 0.2, 0.4), "MAT_Red")
    P.tube([(jx, 0.2, jz), (jx - 0.3, 0.55, jz)], 0.04, "MAT_Steel", 6)
    P.tube([(jx - 0.3, 0.55, jz), (jx - 0.9, 0.8, jz)], 0.03, "MAT_Steel", 6)
    for k in range(2):
        P.tube([(5.6, 0.0, 2.8 + k * 0.7), (5.6, 0.7, 2.8 + k * 0.7)], 0.05, "MAT_Red", 6)
        box(P, (5.6, 0.72, 2.8 + k * 0.7), (0.24, 0.04, 0.24), "MAT_Steel")
    box(P, (-5.4, 0.1, 5.6), (0.5, 0.06, 1.2), "MAT_Dark")
    ob = P.finish(bevel=0.01, bev_seg=1, bev_angle=35, smooth=40)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    bake_ao(ob, samples=6, dist=0.8, dense=0.2, floor=0.4)
    ao_to_gray(ob)
    ob.name = "Props"
    return ob


def build_garage():
    clear_scene()
    objs = [room_shell(), floor_obj(), platform(), pylons(), workshop_props()]
    export_glb(objs, "garage")
    clear_scene()


if __name__ == "__main__":
    reset()
    build_garage()
