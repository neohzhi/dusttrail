import bpy, math
from mathutils import Vector
from lib import *
from trucks import box
from internals import mk
register_mats({"MAT_Steel": dict(color=(0.62, 0.64, 0.68), rough=0.3, metal=1.0), "MAT_Core": dict(color=(0.1, 0.9, 1.0), rough=0.2, emit=(0.1, 0.85, 1.0), emit_k=4.0),
               "MAT_Accent": dict(color=(0.95, 0.95, 0.95), rough=0.35, metal=0.3), "MAT_Dark": dict(color=(0.02, 0.02, 0.025), rough=0.45, metal=0.35)})

def build_hook():
    """Four-fluke grappling hook, pointing along +Z (the flight direction), eye at -Z for the rope."""
    P = mk("Hook")
    # shank with a collar and forged eye ring
    P.cyl((0, 0, 0.0), 0.045, 0.06, 0.50, 'z', "MAT_Steel", 10)
    P.lathe([(0.075, -0.02), (0.075, 0.02)], "MAT_Accent", c=(0, 0, 0.12), axis='z', segs=12, cap=False)
    ring = []
    for i in range(14):
        a = math.tau * i / 14
        ring.append((math.cos(a) * 0.075, math.sin(a) * 0.075 + 0.0, -0.30))
    for i in range(14):
        pass
    # eye: torus-like tube ring lying in the XY plane behind the shank
    pts = [(math.cos(math.tau * i / 16) * 0.085, math.sin(math.tau * i / 16) * 0.085, -0.34) for i in range(17)]
    P.tube(pts, 0.018, "MAT_Steel", 6)
    # four curved flukes
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        path = [(c * 0.03, s * 0.03, 0.17), (c * 0.11, s * 0.11, 0.22), (c * 0.20, s * 0.20, 0.31), (c * 0.24, s * 0.24, 0.44), (c * 0.21, s * 0.21, 0.54)]
        P.tube(path, 0.03, "MAT_Steel", 6)
        # barbed tip
        P.cyl((c * 0.20, s * 0.20, 0.585), 0.0, 0.03, 0.09, 'z', "MAT_Steel", 6)
    # glowing core ring (shown on the top winch tier)
    P.lathe([(0.065, -0.006), (0.065, 0.006)], "MAT_Core", c=(0, 0, 0.0), axis='z', segs=16, cap=False)
    ob = P.finish(bevel=0.003, bev_seg=1, bev_angle=40, smooth=50)
    paint_vc(ob, lambda p, n, mi: (1.0, 1.0, 1.0, 1.0))
    bake_ao(ob, samples=8, dist=0.2, dense=0.04, floor=0.4)
    ao_to_gray(ob)
    ob.name = "Hook"
    return ob

if __name__ == "__main__":
    reset(); clear_scene()
    export_glb([build_hook()], "hook")
