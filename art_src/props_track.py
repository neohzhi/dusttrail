"""Trackside machines: speed-trap gantry, boost-pad hardware, the Dust Trail airship, airdrop crate and parachute,
and the ramp lip marker."""
import math
import bpy
from mathutils import Vector
from lib import *

V = Vector
MATS = {
    "MAT_Steel2": dict(color=(0.30, 0.33, 0.38), rough=0.36, metal=0.9),
    "MAT_Carbon": dict(color=(0.022, 0.024, 0.030), rough=0.45, metal=0.3),
    "MAT_Orange": dict(color=(0.95, 0.24, 0.015), rough=0.36, metal=0.2),
    "MAT_Yellow": dict(color=(0.95, 0.62, 0.02), rough=0.45),
    "MAT_Cream": dict(color=(0.86, 0.82, 0.70), rough=0.55),
    "MAT_Navy": dict(color=(0.018, 0.045, 0.14), rough=0.42, metal=0.2),
    "MAT_Lens": dict(color=(0.01, 0.015, 0.03), rough=0.05, metal=0.6),
    "MAT_RedLamp": dict(color=(1.0, 0.05, 0.02), rough=0.3, emit=(1.0, 0.04, 0.01), emit_k=3.0),
    "MAT_GreenLamp": dict(color=(0.05, 1.0, 0.25), rough=0.3, emit=(0.03, 1.0, 0.2), emit_k=3.0),
    "MAT_Cyan": dict(color=(0.1, 0.85, 1.0), rough=0.3, emit=(0.05, 0.75, 1.0), emit_k=2.6),
    "MAT_Warm": dict(color=(1.0, 0.75, 0.4), rough=0.3, emit=(1.0, 0.68, 0.3), emit_k=2.0),
    "MAT_Olive": dict(color=(0.11, 0.14, 0.055), rough=0.7),
}


def part(name, *mats):
    P = Part(name)
    for m in mats:
        P.mi(m)
    return P


def done(P, name, bevel=0.02, smooth=40):
    ob = P.finish(bevel=bevel, bev_seg=1, bev_angle=40, smooth=smooth)
    ob.name = name
    return ob


# ---------------------------------------------------------------- speed trap
def trap_pylon():
    """Lattice tower. Origin at the TOP, reaching 12 m down so it can never float over a cross-slope."""
    P = part("Pylon", "MAT_Steel2", "MAT_Carbon", "MAT_Orange", "MAT_RedLamp")
    n = 10
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.tube([(sx * 0.30, 0, sz * 0.30), (sx * 0.52, -12.0, sz * 0.52)], 0.075, "MAT_Steel2", 8)
    for i in range(n):
        y0, y1 = -12.0 * i / n, -12.0 * (i + 1) / n
        k0, k1 = 0.30 + 0.22 * i / n, 0.30 + 0.22 * (i + 1) / n
        flip = 1 if i % 2 == 0 else -1
        for s in (-1, 1):
            P.tube([(-k0 * flip, y0, s * k0), (k1 * flip, y1, s * k1)], 0.032, "MAT_Steel2", 6)
            P.tube([(s * k0, y0, -k0 * flip), (s * k1, y1, k1 * flip)], 0.032, "MAT_Steel2", 6)
            P.tube([(-k1, y1, s * k1), (k1, y1, s * k1)], 0.028, "MAT_Steel2", 6)
    P.cube((0, 0.12, 0), (0.86, 0.24, 0.86), "MAT_Orange")
    P.cyl((0, 0.36, 0), 0.20, 0.17, 0.24, 'y', "MAT_Carbon", 16)
    P.lathe([(0.17, 0.0), (0.17, 0.12), (0.12, 0.24), (0.0, 0.29)], "MAT_RedLamp", (0, 0.46, 0), 'y', 18)
    return done(P, "Pylon")


def trap_foot():
    P = part("Foot", "MAT_Carbon", "MAT_Yellow")
    P.cube((0, 0.22, 0), (1.7, 0.56, 1.7), "MAT_Carbon")
    for side in range(4):
        a = side * math.pi / 2
        c, s = math.cos(a), math.sin(a)
        for k in range(3):
            x = -0.55 + k * 0.55
            q = [V((x - 0.16, 0.02, 0.856)), V((x + 0.04, 0.02, 0.856)), V((x + 0.20, 0.46, 0.856)), V((x, 0.46, 0.856))]
            q = [V((v.x * c + v.z * s, v.y, -v.x * s + v.z * c)) for v in q]
            P.quad(q[0], q[1], q[2], q[3], "MAT_Yellow")
    return done(P, "Foot", 0.05)


def trap_span():
    """Overhead truss, 23.6 m, with two radar cameras per direction and the speed board (text is added in game)."""
    P = part("Span", "MAT_Steel2", "MAT_Carbon", "MAT_Orange", "MAT_Lens", "MAT_Cyan", "MAT_RedLamp", "MAT_Navy")
    half = 11.8
    for y in (-0.35, 0.35):
        for z in (-0.35, 0.35):
            P.tube([(-half, y, z), (half, y, z)], 0.07, "MAT_Steel2", 8)
    n = 26
    for i in range(n):
        x0, x1 = -half + 2 * half * i / n, -half + 2 * half * (i + 1) / n
        a, b = (-0.35, 0.35) if i % 2 == 0 else (0.35, -0.35)
        for z in (-0.35, 0.35):
            P.tube([(x0, a, z), (x1, b, z)], 0.028, "MAT_Steel2", 5)
        P.tube([(x0, 0.35, a), (x1, 0.35, b)], 0.022, "MAT_Steel2", 5)
    # speed board with orange frame and a light bar
    P.cube((0, 1.45, 0), (7.4, 1.85, 0.30), "MAT_Carbon")
    for y in (0.48, 2.42):
        P.cube((0, y, 0), (7.6, 0.13, 0.40), "MAT_Orange")
    for x in (-3.75, 3.75):
        P.cube((x, 1.45, 0), (0.14, 2.0, 0.40), "MAT_Orange")
    for k in range(14):
        P.cube((-3.4 + k * 0.523, 2.58, 0), (0.30, 0.09, 0.16), "MAT_Cyan")
    for x in (-5.4, 5.4):
        for face in (-1, 1):
            P.tube([(x, -0.35, face * 0.2), (x, -0.72, face * 0.35)], 0.06, "MAT_Carbon", 8)
            P.cube((x, -0.92, face * 0.42), (0.74, 0.46, 0.78), "MAT_Navy")
            P.cube((x, -0.66, face * 0.55), (0.86, 0.06, 1.02), "MAT_Carbon")
            P.cyl((x - 0.16, -0.92, face * 0.84), 0.16, 0.16, 0.10, 'z', "MAT_Lens", 20)
            P.cyl((x - 0.16, -0.92, face * 0.90), 0.07, 0.07, 0.02, 'z', "MAT_Cyan", 14)
            P.cyl((x + 0.20, -0.92, face * 0.83), 0.09, 0.09, 0.05, 'z', "MAT_RedLamp", 14)
    return done(P, "Span", 0.015)


# ---------------------------------------------------------------- boost pad
def pad_rail():
    P = part("Rail", "MAT_Carbon", "MAT_Steel2", "MAT_Cyan")

    def ring(z):
        return [V((-0.24, -0.25, z)), V((0.24, -0.25, z)), V((0.20, 0.13, z)), V((0.07, 0.19, z)), V((-0.20, 0.13, z))]
    P.loft([ring(-0.98), ring(0.98)], "MAT_Carbon", True, True)
    P.cube((-0.06, 0.185, 0), (0.09, 0.035, 1.72), "MAT_Cyan")
    for z in (-0.78, 0.0, 0.78):
        P.cyl((0.14, 0.17, z), 0.045, 0.045, 0.05, 'y', "MAT_Steel2", 10)
    return done(P, "Rail", 0.015)


def pad_arrow():
    """Raised chevron, tip toward +Z."""
    P = part("Arrow", "MAT_Cyan", "MAT_Carbon")
    for m, grow, y0, y1 in (("MAT_Carbon", 0.11, -0.05, 0.045), ("MAT_Cyan", 0.0, 0.03, 0.085)):
        for s in (-1, 1):
            q = [(0.0, 0.62 + grow), (s * (1.9 + grow), -0.42 + grow * 0.3), (s * (1.9 + grow), -0.82 - grow), (0.0, 0.14 - grow * 1.3)]
            if s > 0:
                q = q[::-1]
            P.loft([[V((x, y0, z)) for x, z in q], [V((x, y1, z)) for x, z in q]], m, True, True)
    return done(P, "Arrow", 0.008, 20)


def pad_emitter():
    P = part("Emitter", "MAT_Carbon", "MAT_Orange", "MAT_Cyan")
    P.cyl((0, -0.1, 0), 0.42, 0.36, 0.34, 'y', "MAT_Carbon", 8)
    P.cyl((0, 0.10, 0), 0.30, 0.28, 0.07, 'y', "MAT_Orange", 8)
    P.lathe([(0.21, 0.0), (0.18, 0.09), (0.09, 0.15), (0.0, 0.17)], "MAT_Cyan", (0, 0.13, 0), 'y', 16)
    return done(P, "Emitter")


# ---------------------------------------------------------------- airship
def blimp():
    P = part("Blimp", "MAT_Cream", "MAT_Orange", "MAT_Navy", "MAT_Carbon", "MAT_Steel2", "MAT_Warm", "MAT_RedLamp", "MAT_GreenLamp")
    L, R = 36.0, 6.4
    n, seg = 36, 48

    def rad(t):
        return R * (max(0.0, math.sin(math.pi * min(1.0, t) ** 0.82)) ** 0.72)

    def hull_mat(t, a):
        if 0.035 > t or t > 0.93:
            return "MAT_Orange"
        belly = math.sin(a)
        if -0.30 < belly < -0.08 or (0.40 < t < 0.44 and belly < 0.9):
            return "MAT_Orange"
        return "MAT_Navy" if belly <= -0.30 else "MAT_Cream"
    rings = []
    for i in range(n + 1):
        t = i / n
        r = max(rad(t), 0.05)
        rings.append([V((math.cos(math.tau * k / seg) * r, math.sin(math.tau * k / seg) * r, -L / 2 + L * t)) for k in range(seg)])
    for i in range(n):
        for k in range(seg):
            k2 = (k + 1) % seg
            P.quad(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k], hull_mat((i + 0.5) / n, math.tau * (k + 0.5) / seg))
    P.merge_close(0.002)
    for k in range(8):               # panel seams
        a = math.tau * k / 8 + 0.04
        P.tube([(math.cos(a) * (rad(i / n) + 0.02), math.sin(a) * (rad(i / n) + 0.02), -L / 2 + L * i / n) for i in range(2, n - 1, 2)], 0.035, "MAT_Steel2", 5)
    # cruciform tail (nose is +Z)
    for a in (math.pi / 4, 3 * math.pi / 4, 5 * math.pi / 4, 7 * math.pi / 4):
        u = V((math.cos(a), math.sin(a), 0))
        side = V((-math.sin(a), math.cos(a), 0)) * 0.14
        prof = [(2.2, -10.0), (6.9, -15.2), (7.0, -18.0), (1.4, -17.2)]
        P.loft([[u * r + V((0, 0, z)) - side for r, z in prof], [u * r + V((0, 0, z)) + side for r, z in prof]], "MAT_Orange", True, True)

    # gondola with a ring of lit windows
    def cab(z, w, y0, y1):
        return [V((-w, y1, z)), V((-w * 0.82, y0, z)), V((w * 0.82, y0, z)), V((w, y1, z))]
    gy = -R - 0.3
    P.loft([cab(-3.0, 0.7, gy - 0.9, gy + 0.5), cab(-2.0, 1.45, gy - 1.6, gy + 0.6), cab(3.0, 1.45, gy - 1.6, gy + 0.6), cab(4.6, 0.55, gy - 0.9, gy + 0.3)], "MAT_Carbon", True, True)
    for i in range(7):
        for s in (-1, 1):
            P.cube((s * 1.40, gy - 0.45, -1.7 + i * 0.72), (0.08, 0.55, 0.52), "MAT_Warm")
    P.cube((0, gy - 1.66, 0.4), (1.9, 0.14, 4.6), "MAT_Orange")
    for s in (-1, 1):
        for z in (-1.8, 2.6):
            P.tube([(s * 1.1, gy + 0.4, z), (s * 1.9, -R * 0.82, z)], 0.07, "MAT_Steel2", 6)
        P.tube([(s * 1.3, gy - 0.5, 0.4), (s * 3.2, gy - 0.35, 0.4)], 0.12, "MAT_Steel2", 8)
        P.cyl((s * 3.3, gy - 0.35, 0.5), 0.55, 0.45, 1.8, 'z', "MAT_Orange", 20)
        P.cyl((s * 3.3, gy - 0.35, -0.55), 0.14, 0.30, 0.35, 'z', "MAT_Steel2", 12)
        P.cube((s * R * 1.0, 0, 1.0), (0.35, 0.35, 0.35), "MAT_RedLamp" if s > 0 else "MAT_GreenLamp")
    P.cube((0, R + 0.1, -2.0), (0.4, 0.4, 0.4), "MAT_RedLamp")
    body = done(P, "Blimp", 0.0, 55)
    props = []
    for s, nm in ((-1, "PropL"), (1, "PropR")):
        Q = part(nm, "MAT_Carbon", "MAT_Yellow", "MAT_Steel2")
        for k in range(3):
            a = math.tau * k / 3
            u = V((math.cos(a), math.sin(a), 0))
            w = V((-math.sin(a), math.cos(a), 0))
            Q.loft([[u * 0.15 - w * 0.09, u * 0.15 + w * 0.09], [u * 0.8 - w * 0.19, u * 0.8 + w * 0.19], [u * 1.45 - w * 0.07, u * 1.45 + w * 0.07]], "MAT_Carbon", False, False)
            Q.tube([u * 1.30, u * 1.45], 0.045, "MAT_Yellow", 6)
        Q.cyl((0, 0, 0.05), 0.20, 0.05, 0.42, 'z', "MAT_Steel2", 14)
        ob = done(Q, nm, 0.0, 30)
        ob.location = (s * 3.3, -1.46, gy - 0.35)     # game (x, y, z) -> Blender (x, -z, y)
        props.append(ob)
    return [body] + props


# ---------------------------------------------------------------- airdrop
def crate():
    P = part("Crate", "MAT_Olive", "MAT_Carbon", "MAT_Steel2", "MAT_Yellow", "MAT_Warm", "MAT_Orange")
    P.cube((0, 0.72, 0), (1.66, 1.20, 1.66), "MAT_Olive")
    for sx in (-1, 1):
        for sz in (-1, 1):
            P.cube((sx * 0.82, 0.72, sz * 0.82), (0.14, 1.30, 0.14), "MAT_Steel2")
    for y in (0.14, 1.30):
        for s in (-1, 1):
            P.cube((0, y, s * 0.83), (1.62, 0.13, 0.10), "MAT_Steel2")
            P.cube((s * 0.83, y, 0), (0.10, 0.13, 1.62), "MAT_Steel2")
    for s in (-1, 1):
        for z in (-0.38, 0.38):
            P.cube((z, 0.72, s * 0.845), (0.13, 1.20, 0.03), "MAT_Carbon")
            P.cube((s * 0.845, 0.72, z), (0.03, 1.20, 0.13), "MAT_Carbon")
            P.cube((z, 1.335, 0), (0.13, 0.03, 1.66), "MAT_Carbon")
        P.cube((0, 0.74, s * 0.862), (0.52, 0.40, 0.02), "MAT_Yellow")
        P.cube((s * 0.862, 0.74, 0), (0.02, 0.40, 0.52), "MAT_Orange")
    for sx in (-0.45, 0.45):
        P.cube((sx, -0.02, 0), (0.30, 0.22, 1.72), "MAT_Carbon")
    P.cyl((0, 1.42, 0), 0.16, 0.13, 0.14, 'y', "MAT_Carbon", 12)
    P.lathe([(0.11, 0.0), (0.09, 0.12), (0.0, 0.17)], "MAT_Warm", (0, 1.49, 0), 'y', 14)
    return done(P, "Crate", 0.025)


def chute():
    P = part("Chute", "MAT_Orange", "MAT_Cream", "MAT_Carbon")
    gores, seg = 16, 4
    prof = [(3.9, 5.0), (3.75, 5.75), (3.15, 6.45), (2.15, 7.0), (1.0, 7.32), (0.28, 7.42)]
    for g in range(gores):
        m = "MAT_Orange" if g % 2 == 0 else "MAT_Cream"
        for i in range(len(prof) - 1):
            for k in range(seg):
                q = []
                for r, y, f in ((*prof[i], k / seg), (*prof[i], (k + 1) / seg), (*prof[i + 1], (k + 1) / seg), (*prof[i + 1], k / seg)):
                    a = math.tau * (g + f) / gores
                    puff = 1.0 + 0.085 * math.sin(math.pi * f)
                    q.append(V((math.cos(a) * r * puff, y + (0.16 * math.sin(math.pi * f) if i == 0 else 0.0), math.sin(a) * r * puff)))
                P.quad(q[0], q[1], q[2], q[3], m)
    for g in range(gores):
        a = math.tau * g / gores
        cx = 0.8 if math.cos(a) > 0 else -0.8
        cz = 0.8 if math.sin(a) > 0 else -0.8
        P.tube([(math.cos(a) * 3.9, 5.0, math.sin(a) * 3.9), (cx, 1.36, cz)], 0.014, "MAT_Carbon", 4)
    return done(P, "Chute", 0.0, 60)


# ---------------------------------------------------------------- ramp marker
def lip_marker():
    P = part("Marker", "MAT_Carbon", "MAT_Orange", "MAT_Cream", "MAT_Warm", "MAT_Steel2")
    P.cyl((0, 0.05, 0), 0.20, 0.16, 0.16, 'y', "MAT_Carbon", 12)
    P.tube([(0, 0.0, 0), (0, 2.1, 0)], 0.05, "MAT_Steel2", 8)
    for k in range(4):
        P.cyl((0, 0.30 + k * 0.24, 0), 0.075, 0.075, 0.12, 'y', "MAT_Orange" if k % 2 == 0 else "MAT_Cream", 10)
    P.lathe([(0.10, 0.0), (0.12, 0.10), (0.07, 0.20), (0.0, 0.23)], "MAT_Warm", (0, 2.1, 0), 'y', 14)
    for i in range(4):          # rippled pennant
        z0, z1 = -i * 0.22, -(i + 1) * 0.22
        x0, x1 = 0.06 * math.sin(i * 1.7), 0.06 * math.sin((i + 1) * 1.7)
        h0, h1 = 0.24 * (1 - i / 4.3), 0.24 * (1 - (i + 1) / 4.3)
        P.quad(V((x0, 1.74 - h0, z0)), V((x1, 1.74 - h1, z1)), V((x1, 1.74 + h1, z1)), V((x0, 1.74 + h0, z0)), "MAT_Orange")
    return done(P, "Marker", 0.008)


def build_track():
    register_mats(MATS)
    for name, make in (("speedtrap", lambda: [trap_pylon(), trap_foot(), trap_span()]),
                       ("boostpad", lambda: [pad_rail(), pad_arrow(), pad_emitter()]),
                       ("blimp", blimp),
                       ("airdrop", lambda: [crate(), chute()]),
                       ("marker", lambda: [lip_marker()])):
        clear_scene()
        export_glb(make(), name)


if __name__ == "__main__":
    reset()
    build_track()
