"""Truck interiors: one detailed cockpit per truck (seen through the glass and in first person).
Objects: Cockpit (static), SteeringWheel (flat, origin at hub), NeedleSpeed / NeedleRev (origin at pivot)."""
import math
import bpy
from mathutils import Vector
from lib import *
from trucks import TRUCKS, layout

V = Vector


def slab(P, c, size, m, rx=0.0, taper=1.0):
    """Box tilted about X (radians), optionally narrower at the top."""
    cx, cy, cz = c
    w, h, d = size[0] / 2, size[1] / 2, size[2] / 2
    co, si = math.cos(rx), math.sin(rx)

    def ring(y, k):
        return [V((cx + x * k, cy + y * co - z * si, cz + y * si + z * co)) for x, z in ((-w, -d), (w, -d), (w, d), (-w, d))]
    P.loft([ring(-h, 1.0), ring(h, taper)], m, True, True)


def circle(P, c, r, tube, m, axis="z", n=28):
    cx, cy, cz = c
    pts = []
    for i in range(n):
        a = math.tau * i / n
        if axis == "z":
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r, cz))
        elif axis == "y":
            pts.append((cx + math.cos(a) * r, cy, cz + math.sin(a) * r))
        else:
            pts.append((cx, cy + math.cos(a) * r, cz + math.sin(a) * r))
    P.tube(pts, tube, m, 8, closed=True)


def seat(P, x, ys, z, w=0.46):
    """Bucket seat: ribbed cushion, contoured back with side bolsters, headrest, stitching and a harness."""
    slab(P, (x, ys - 0.17, z + 0.02), (w, 0.10, 0.48), "MAT_CLeather")
    for s in (-1, 1):
        slab(P, (x + s * w * 0.44, ys - 0.11, z + 0.02), (0.09, 0.09, 0.48), "MAT_CLeather", taper=0.7)
    for k in range(4):
        slab(P, (x, ys - 0.115, z - 0.12 + k * 0.10), (w * 0.62, 0.022, 0.085), "MAT_CFabric")
    bz = z - 0.27
    slab(P, (x, ys + 0.14, bz), (w * 0.86, 0.60, 0.10), "MAT_CLeather", rx=-0.16, taper=0.86)
    for s in (-1, 1):
        slab(P, (x + s * w * 0.43, ys + 0.10, bz + 0.055), (0.09, 0.48, 0.12), "MAT_CLeather", rx=-0.16, taper=0.62)
        P.tube([(x + s * w * 0.31, ys - 0.10, bz + 0.085), (x + s * w * 0.30, ys + 0.38, bz - 0.005)], 0.006, "MAT_CStitch", 5)
        P.tube([(x + s * 0.085, ys + 0.48, bz - 0.02), (x + s * 0.095, ys + 0.20, bz + 0.085), (x + s * 0.02, ys - 0.05, bz + 0.13)], 0.017, "MAT_CPaint", 6)
        P.tube([(x + s * w * 0.40, ys - 0.12, bz + 0.10), (x + s * 0.03, ys - 0.08, bz + 0.17)], 0.015, "MAT_CPaint", 6)
    P.cyl((x, ys - 0.065, bz + 0.165), 0.042, 0.042, 0.03, 'z', "MAT_CMetal", 14)
    for k in range(3):
        slab(P, (x, ys + 0.02 + k * 0.11, bz + 0.072 - k * 0.018), (w * 0.52, 0.075, 0.025), "MAT_CFabric", rx=-0.16)
    for s in (-1, 1):
        P.cyl((x + s * 0.06, ys + 0.50, bz - 0.06), 0.010, 0.010, 0.10, 'y', "MAT_CMetal", 8)
    slab(P, (x, ys + 0.58, bz - 0.07), (0.24, 0.15, 0.09), "MAT_CLeather", rx=-0.16, taper=0.8)


def gauge(P, x, y, z, r, redline=True):
    P.cyl((x, y, z + 0.012), r, r, 0.012, 'z', "MAT_CGauge", 28)
    circle(P, (x, y, z), r + 0.006, 0.008, "MAT_CMetal")
    for i in range(13):
        a = math.radians(225 - i * 22.5)
        ux, uy = -math.cos(a), math.sin(a)
        long = i % 2 == 0
        col = "MAT_CNeedle" if redline and i >= 10 else "MAT_CDial"
        P.tube([(x + ux * r * (0.66 if long else 0.76), y + uy * r * (0.66 if long else 0.76), z + 0.002),
                (x + ux * r * 0.88, y + uy * r * 0.88, z + 0.002)], 0.0030 if long else 0.0018, col, 4)


def needle(name, x, y, z, r):
    P = Part(name)
    P.mi("MAT_CNeedle"); P.mi("MAT_CMetal")
    P.tube([(0, -r * 0.22, 0), (0, r * 0.82, 0)], 0.0042, "MAT_CNeedle", 6)
    P.cyl((0, 0, -0.004), 0.014, 0.014, 0.012, 'z', "MAT_CMetal", 14)
    ob = P.finish(bevel=0.0, smooth=40)
    ob.location = (x, -(z - 0.006), y)     # game -> Blender axes
    ob.name = name
    return ob


def wheel():
    P = Part("SteeringWheel")
    for m in ("MAT_CLeather", "MAT_CMetal", "MAT_CPaint", "MAT_CPlastic", "MAT_CStitch"):
        P.mi(m)
    circle(P, (0, 0, 0), 0.168, 0.023, "MAT_CLeather", "y", 36)
    circle(P, (0, 0.019, 0), 0.168, 0.0035, "MAT_CStitch", "y", 36)
    P.tube([(-0.032, 0.004, 0.166), (0.032, 0.004, 0.166)], 0.027, "MAT_CPaint", 10)
    for a in (0.0, math.pi, -math.pi / 2):
        ux, uz = math.cos(a), math.sin(a)
        P.tube([(ux * 0.035, 0, uz * 0.035), (ux * 0.155, 0, uz * 0.155)], 0.015, "MAT_CMetal", 8)
    P.cyl((0, 0.004, 0), 0.056, 0.050, 0.044, 'y', "MAT_CPlastic", 24)
    P.cyl((0, 0.030, 0), 0.022, 0.022, 0.010, 'y', "MAT_CPaint", 16)
    for s in (-1, 1):
        P.cyl((s * 0.085, 0.016, 0.018), 0.011, 0.011, 0.012, 'y', "MAT_CPaint", 10)
    ob = P.finish(bevel=0.002, bev_seg=1, smooth=50)
    ob.name = "SteeringWheel"
    return ob


RIM = 0.168
HAND_ANGLES = (("HandL", math.radians(30)), ("HandR", math.radians(150)))     # ten and two o'clock


def hand(name, a):
    """Gloved hand closed round the rim, in the steering wheel's own frame (hub at origin, +Y toward the driver)."""
    P = Part(name)
    for m in ("MAT_CGlove", "MAT_CStitch"):
        P.mi(m)
    inward = 1.0 if math.cos(a) < 0 else -1.0

    def at(da, dr, y):
        """Point beside the rim: da along it, dr outward from it, y toward the driver."""
        return (math.cos(a + da) * (RIM + dr), y, math.sin(a + da) * (RIM + dr))
    for i in range(4):                       # fingers: over the outside of the rim and behind it
        da = (i - 1.5) * 0.115
        P.tube([at(da, -0.004, 0.036), at(da, 0.030, 0.026), at(da, 0.038, -0.004), at(da, 0.020, -0.030), at(da, -0.006, -0.034)],
               0.0105 - abs(i - 1.3) * 0.0006, "MAT_CGlove", 8)
        P.tube([at(da, 0.031, 0.030), at(da, 0.041, 0.012)], 0.0116, "MAT_CStitch", 8)      # knuckle pads
    for i in range(3):                       # palm
        da = (i - 1.0) * 0.12
        P.tube([at(da, 0.004, 0.038), at(da * 0.8, -0.030, 0.040), at(da * 0.45 - 0.16 * inward * 0.5, -0.052, 0.046)], 0.019, "MAT_CGlove", 8)
    P.tube([at(0.20 * inward, -0.040, 0.038), at(0.25 * inward, -0.012, 0.034), at(0.30 * inward, 0.006, 0.020)], 0.0125, "MAT_CGlove", 8)   # thumb
    w = wrist(a)
    P.tube([at(-0.08 * inward, -0.040, 0.044), w], 0.027, "MAT_CGlove", 10)
    ob = P.finish(bevel=0.0, smooth=60)
    ob.name = name
    return ob


def wrist(a):
    return (math.cos(a) * RIM * 0.90, 0.052, math.sin(a) * RIM * 0.90 - 0.060)


def forearm():
    """One sleeve, one unit long along +Z (elbow at 0, wrist at 1); the game stretches and aims it."""
    P = Part("Forearm")
    for m in ("MAT_CFabric", "MAT_CPaint", "MAT_CGlove"):
        P.mi(m)
    P.tube([(0, 0, 0.0), (0, 0, 0.45)], 0.050, "MAT_CFabric", 12)
    P.tube([(0, 0, 0.45), (0, 0, 0.80)], 0.042, "MAT_CFabric", 12)
    P.tube([(0, 0, 0.80), (0, 0, 0.88)], 0.039, "MAT_CPaint", 12)     # cuff band in the truck's colour
    P.tube([(0, 0, 0.88), (0, 0, 1.0)], 0.030, "MAT_CGlove", 10)
    ob = P.finish(bevel=0.0, smooth=50)
    ob.name = "Forearm"
    return ob


def cockpit(d):
    L = layout(d)
    ys, roof, z0, z1 = L["ys"], L["roof_y"], L["zc0"], L["zc1"]
    cwb, cwt, style = L["cwb"], L["cwt"], d["style"]
    open_cab = style in (3, 4)
    cx = -0.36
    P = Part("Cockpit")
    for m in ("MAT_CPlastic", "MAT_CLeather", "MAT_CFabric", "MAT_CMetal", "MAT_CPaint", "MAT_CStitch", "MAT_CGauge",
              "MAT_CDial", "MAT_CNeedle", "MAT_CScreen", "MAT_CGlow", "MAT_CRubber", "MAT_CRed"):
        P.mi(m)
    w = cwb * 1.9
    floor = ys - 0.33
    length = z1 - z0
    # tub: floor, ribbed mats, firewall and rear bulkhead
    slab(P, (0, floor, (z0 + z1) / 2), (w, 0.05, length - 0.04), "MAT_CPlastic")
    for sx in (cx, -cx):
        for k in range(5):
            slab(P, (sx, floor + 0.033, z1 - 0.56 - k * 0.07), (0.34, 0.012, 0.028), "MAT_CRubber")
    slab(P, (0, ys - 0.10, z1 - 0.05), (w, 0.46, 0.05), "MAT_CPlastic")
    slab(P, (0, ys - 0.10, z0 + 0.05), (w, 0.46, 0.05), "MAT_CPlastic")

    # dashboard: padded cowl, lower fascia, accent blade
    slab(P, (0, ys + 0.245, z1 - 0.28), (w, 0.085, 0.36), "MAT_CLeather", rx=0.08)
    slab(P, (0, ys + 0.10, z1 - 0.30), (w, 0.22, 0.28), "MAT_CPlastic")
    P.tube([(-cwb * 0.93, ys + 0.20, z1 - 0.455), (cwb * 0.93, ys + 0.20, z1 - 0.455)], 0.011, "MAT_CPaint", 8)
    P.tube([(-cwb * 0.90, ys + 0.292, z1 - 0.462), (cwb * 0.90, ys + 0.292, z1 - 0.462)], 0.004, "MAT_CStitch", 5)
    # instrument binnacle with hood, two gauges and the digital readout panel between them
    slab(P, (cx, ys + 0.345, z1 - 0.40), (0.60, 0.20, 0.06), "MAT_CPlastic")
    hood = [(cx + 0.315 * math.cos(a), ys + 0.385 + 0.095 * math.sin(a), 0) for a in [math.pi * i / 12 for i in range(13)]]
    P.loft([[V((x, y, z1 - 0.49)) for x, y, _ in hood], [V((x, y, z1 - 0.36)) for x, y, _ in hood]], "MAT_CLeather", False, False)
    gz = z1 - 0.445
    gauge(P, cx + 0.19, ys + 0.343, gz, 0.078)
    gauge(P, cx - 0.19, ys + 0.343, gz, 0.078)
    slab(P, (cx, ys + 0.345, z1 - 0.434), (0.17, 0.10, 0.008), "MAT_CGauge")
    for i, c in enumerate(("MAT_CGlow", "MAT_CDial", "MAT_CNeedle")):
        P.cyl((cx - 0.045 + i * 0.045, ys + 0.262, z1 - 0.462), 0.008, 0.008, 0.008, 'z', c, 10)
    # centre stack: touchscreen with a live-map look, round vents, knobs and guarded switches
    slab(P, (0, ys + 0.14, z1 - 0.455), (0.34, 0.36, 0.06), "MAT_CPlastic")
    slab(P, (0, ys + 0.21, z1 - 0.489), (0.29, 0.16, 0.012), "MAT_CScreen")
    road = [(-0.11, -0.05), (-0.07, 0.0), (-0.02, -0.01), (0.02, 0.04), (0.07, 0.02), (0.11, 0.055)]
    P.tube([(x, ys + 0.21 + y, z1 - 0.498) for x, y in road], 0.0045, "MAT_CGlow", 5)
    for k in range(-2, 3):
        P.tube([(-0.135, ys + 0.21 + k * 0.03, z1 - 0.496), (0.135, ys + 0.21 + k * 0.03, z1 - 0.496)], 0.0008, "MAT_CGlow", 3)
    P.cyl((0.02, ys + 0.25, z1 - 0.50), 0.011, 0.001, 0.014, 'z', "MAT_CNeedle", 8)
    for x in (-cwb * 0.82, -0.135, 0.135, cwb * 0.82):
        y = ys + (0.175 if abs(x) > 0.3 else 0.34)
        circle(P, (x, y, z1 - 0.47), 0.043, 0.010, "MAT_CMetal", "z", 18)
        P.cyl((x, y, z1 - 0.455), 0.04, 0.04, 0.01, 'z', "MAT_CGauge", 16)
        for k in (-1, 0, 1):
            slab(P, (x, y + k * 0.019, z1 - 0.466), (0.068, 0.006, 0.012), "MAT_CPlastic")
    for i in range(3):
        x = -0.09 + i * 0.09
        P.cyl((x, ys + 0.085, z1 - 0.502), 0.022, 0.020, 0.032, 'z', "MAT_CMetal", 18)
        P.tube([(x, ys + 0.085, z1 - 0.522), (x, ys + 0.103, z1 - 0.522)], 0.0022, "MAT_CNeedle", 4)
    for i in range(5):
        x = -0.11 + i * 0.055
        slab(P, (x, ys + 0.025, z1 - 0.49), (0.028, 0.045, 0.012), "MAT_CRed" if i == 0 else "MAT_CMetal", rx=0.25)
        slab(P, (x, ys + 0.06, z1 - 0.488), (0.018, 0.008, 0.006), "MAT_CGlow")
    # glovebox, grab handle
    slab(P, (-cx, ys + 0.09, z1 - 0.442), (0.42, 0.14, 0.012), "MAT_CLeather")
    P.cyl((-cx, ys + 0.13, z1 - 0.455), 0.014, 0.014, 0.012, 'z', "MAT_CMetal", 12)
    P.tube([(-cx - 0.16, ys + 0.20, z1 - 0.47), (-cx - 0.12, ys + 0.22, z1 - 0.53), (-cx + 0.12, ys + 0.22, z1 - 0.53), (-cx + 0.16, ys + 0.20, z1 - 0.47)], 0.014, "MAT_CMetal", 8)
    # bobble-head mascot riding the dash
    P.cyl((-cx * 0.6, ys + 0.305, z1 - 0.30), 0.032, 0.026, 0.016, 'y', "MAT_CMetal", 14)
    P.tube([(-cx * 0.6, ys + 0.31, z1 - 0.30), (-cx * 0.6 + 0.012, ys + 0.335, z1 - 0.30), (-cx * 0.6, ys + 0.355, z1 - 0.30)], 0.006, "MAT_CMetal", 6)
    P.lathe([(0.0, 0.0), (0.026, 0.012), (0.034, 0.034), (0.024, 0.056), (0.0, 0.064)], "MAT_CPaint", (-cx * 0.6, ys + 0.355, z1 - 0.30), 'y', 16)

    # steering column, pedals
    P.tube([(cx, ys + 0.31, z1 - 0.60), (cx, ys + 0.20, z1 - 0.36)], 0.038, "MAT_CPlastic", 12)
    for s in (-1, 1):
        P.tube([(cx, ys + 0.285, z1 - 0.56), (cx + s * 0.15, ys + 0.30, z1 - 0.57)], 0.010, "MAT_CPlastic", 6)
    for k, x in enumerate((cx + 0.13, cx, cx - 0.12)):
        slab(P, (x, floor + 0.14, z1 - 0.20), (0.07, 0.11 if k < 2 else 0.17, 0.018), "MAT_CMetal", rx=-0.5)
        P.tube([(x, floor + 0.15, z1 - 0.19), (x, floor + 0.28, z1 - 0.09)], 0.010, "MAT_CPlastic", 6)
    # console: gated shifter, low-range lever, handbrake, cup holders
    slab(P, (0, ys - 0.14, z1 - 0.85), (0.24, 0.20, 0.80), "MAT_CPlastic")
    slab(P, (0, ys - 0.032, z1 - 0.72), (0.14, 0.012, 0.18), "MAT_CMetal")
    for x, lean, kn in ((-0.03, 0.05, "MAT_CPaint"), (0.055, -0.03, "MAT_CRed")):
        P.tube([(x, ys - 0.03, z1 - 0.72), (x + lean * 0.3, ys + 0.14, z1 - 0.75)], 0.011, "MAT_CMetal", 8)
        P.lathe([(0.0, -0.03), (0.022, -0.018), (0.030, 0.006), (0.018, 0.028), (0.0, 0.032)], kn, (x + lean * 0.3, ys + 0.17, z1 - 0.752), 'y', 16)
        circle(P, (x, ys - 0.025, z1 - 0.72), 0.026, 0.009, "MAT_CLeather", "y", 14)
    P.tube([(0.07, ys - 0.04, z1 - 0.98), (0.075, ys + 0.06, z1 - 0.90), (0.075, ys + 0.085, z1 - 0.84)], 0.017, "MAT_CLeather", 8)
    for z in (z1 - 0.93, z1 - 1.07):
        circle(P, (-0.045, ys - 0.032, z), 0.043, 0.008, "MAT_CMetal", "y", 18)
    P.cyl((-0.045, ys + 0.02, z1 - 0.93), 0.032, 0.040, 0.11, 'y', "MAT_CPaint", 18)
    P.cyl((-0.045, ys + 0.082, z1 - 0.93), 0.043, 0.040, 0.016, 'y', "MAT_CPlastic", 18)

    # seats (and a rear bench in the longer cabs)
    sz = max(z1 - 1.12, z0 + 0.42)
    seat(P, cx, ys, sz)
    seat(P, -cx, ys, sz)
    if sz - 0.95 > z0:
        slab(P, (0, ys - 0.16, z0 + 0.36), (w * 0.86, 0.13, 0.40), "MAT_CLeather")
        slab(P, (0, ys + 0.14, z0 + 0.15), (w * 0.86, 0.46, 0.10), "MAT_CLeather", rx=-0.10)
        for i in range(1, 6):
            x = -w * 0.43 + i * w * 0.143
            slab(P, (x, ys + 0.14, z0 + 0.21), (0.012, 0.40, 0.012), "MAT_CStitch", rx=-0.10)

    # door cards: armrest, speaker, handle, window switches
    for s in (-1, 1):
        x = s * (cwb - 0.035)
        slab(P, (x, ys - 0.06, z1 - 0.70), (0.04, 0.40, min(1.05, length - 0.2)), "MAT_CPlastic")
        slab(P, (x - s * 0.04, ys + 0.03, z1 - 0.88), (0.07, 0.05, 0.46), "MAT_CLeather")
        P.tube([(x - s * 0.025, ys + 0.10, z1 - 0.95), (x - s * 0.025, ys + 0.10, z1 - 0.45)], 0.007, "MAT_CPaint", 6)
        circle(P, (x - s * 0.022, ys - 0.11, z1 - 0.52), 0.085, 0.010, "MAT_CMetal", "x", 22)
        P.cyl((x - s * 0.02, ys - 0.11, z1 - 0.52), 0.08, 0.08, 0.008, 'x', "MAT_CGauge", 22)
        P.cyl((x - s * 0.028, ys - 0.11, z1 - 0.52), 0.026, 0.026, 0.014, 'x', "MAT_CPlastic", 14)
        P.tube([(x - s * 0.03, ys + 0.07, z1 - 0.62), (x - s * 0.06, ys + 0.07, z1 - 0.70)], 0.010, "MAT_CMetal", 6)

    if open_cab:
        for s in (-1, 1):
            P.tube([(s * cwt * 0.9, ys - 0.2, z0 + 0.12), (s * cwt * 0.9, roof - 0.07, z0 + 0.14), (s * cwt * 0.9, roof - 0.07, z1 - 0.44), (s * cwb * 0.9, ys + 0.24, z1 - 0.12)], 0.028, "MAT_CMetal", 10)
        P.tube([(-cwt * 0.9, roof - 0.07, z0 + 0.14), (cwt * 0.9, ys - 0.1, z0 + 0.13)], 0.022, "MAT_CPaint", 8)
        P.tube([(-cwt * 0.9, roof - 0.07, z0 + 0.14), (cwt * 0.9, roof - 0.07, z0 + 0.14)], 0.028, "MAT_CMetal", 10)
        P.cyl((-cx, floor + 0.20, z0 + 0.14), 0.055, 0.055, 0.34, 'y', "MAT_CRed", 16)       # extinguisher
        P.cyl((-cx, floor + 0.40, z0 + 0.14), 0.018, 0.018, 0.06, 'y', "MAT_CMetal", 10)
    else:
        # open greenhouse from the driver's seat: A-pillar trims, a slim header rail and a compact mirror
        rake_z = z1 - (z1 - z0) * 0.24
        for s in (-1, 1):
            P.tube([(s * cwb * 0.955, ys + 0.20, z1 - 0.07), (s * cwt * 0.93, roof - 0.015, rake_z)], 0.024, "MAT_CPlastic", 8)
        P.tube([(-cwt * 0.93, roof - 0.015, rake_z), (cwt * 0.93, roof - 0.015, rake_z)], 0.020, "MAT_CPlastic", 8)
        P.tube([(0.035, roof - 0.112, rake_z), (0.038, roof - 0.15, rake_z)], 0.0018, "MAT_CDial", 4)
        P.lathe([(0.0, -0.018), (0.015, -0.004), (0.015, 0.006), (0.0, 0.019)], "MAT_CPaint", (0.038, roof - 0.168, rake_z), 'y', 8)
    # rear-view mirror housing; the game lays a live picture of the road behind on its face
    mz = z1 - 0.44 if open_cab else z1 - (z1 - z0) * 0.24
    slab(P, (0, roof - 0.068, mz), (0.28, 0.092, 0.024), "MAT_CPlastic")
    body = P.finish(bevel=0.006, bev_seg=1, bev_angle=40, smooth=42)
    body.name = "Cockpit"
    hands = [hand(n, a) for n, a in HAND_ANGLES] + [forearm()]
    return hands + [body, wheel(), needle("NeedleSpeed", cx + 0.19, ys + 0.343, gz, 0.078), needle("NeedleRev", cx - 0.19, ys + 0.343, gz, 0.078)]


def build_all(only=None):
    register_mats({
        "MAT_CPlastic": dict(color=(0.028, 0.029, 0.033), rough=0.62),
        "MAT_CLeather": dict(color=(0.11, 0.052, 0.030), rough=0.52),
        "MAT_CFabric": dict(color=(0.085, 0.085, 0.095), rough=0.95),
        "MAT_CMetal": dict(color=(0.55, 0.57, 0.62), rough=0.24, metal=1.0),
        "MAT_CPaint": dict(color=(0.9, 0.30, 0.05), rough=0.38, metal=0.2),
        "MAT_CStitch": dict(color=(0.95, 0.55, 0.16), rough=0.7),
        "MAT_CGauge": dict(color=(0.006, 0.007, 0.010), rough=0.18),
        "MAT_CDial": dict(color=(0.85, 0.90, 0.95), rough=0.4, emit=(0.75, 0.85, 1.0), emit_k=1.1),
        "MAT_CNeedle": dict(color=(1.0, 0.16, 0.04), rough=0.4, emit=(1.0, 0.14, 0.03), emit_k=2.2),
        "MAT_CScreen": dict(color=(0.008, 0.030, 0.052), rough=0.08, emit=(0.02, 0.09, 0.16), emit_k=1.0),
        "MAT_CGlow": dict(color=(0.20, 0.85, 1.0), rough=0.4, emit=(0.20, 0.80, 1.0), emit_k=2.0),
        "MAT_CRubber": dict(color=(0.012, 0.012, 0.013), rough=0.92),
        "MAT_CRed": dict(color=(0.55, 0.025, 0.02), rough=0.35),
        "MAT_CGlove": dict(color=(0.035, 0.032, 0.034), rough=0.66),
    })
    for i, d in enumerate(TRUCKS):
        if only is not None and i not in only:
            continue
        clear_scene()
        export_glb(cockpit(d), "cockpit_" + d["name"].lower())


if __name__ == "__main__":
    reset()
    build_all()
