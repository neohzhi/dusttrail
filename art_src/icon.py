"""Game icon: a Cycles render of the Monster truck mid-jump, composited over a blazing sunset.
Run with Blender's Python (needs Pillow and numpy):  python icon.py  ->  ../icon.png and ../icon.ico"""
import math, os, random, sys, tempfile
import bpy
from mathutils import Vector, Euler

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 1024


def render_truck(out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", "truck_monster.glb"))
    body = list(bpy.context.selected_objects)
    rig = bpy.data.objects.new("rig", None)
    sc.collection.objects.link(rig)
    for o in body:
        if o.parent is None:
            o.parent = rig
    wx, wz = 1.35, 1.55
    for sx in (-1, 1):
        for sz in (-1, 1):
            bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", "wheel_monster.glb"))
            for o in list(bpy.context.selected_objects):
                if o.parent is None:
                    o.parent = rig
                    o.location = o.location + Vector((sx * wx, -sz * wz, -0.12))
                    o.rotation_mode = "XYZ"
                    if sz > 0:
                        o.rotation_euler = (o.rotation_euler.x, o.rotation_euler.y, o.rotation_euler.z + sx * 0.22)
    paint = {"MAT_Paint": ((1.0, 0.16, 0.004), 0.30, 0.25), "MAT_Accent": ((1.0, 0.78, 0.05), 0.35, 0.2),
             "MAT_Rim": ((0.05, 0.05, 0.06), 0.35, 0.8), "MAT_RimBright": ((1.0, 0.45, 0.05), 0.25, 1.0),
             "MAT_Glass": ((0.015, 0.05, 0.09), 0.04, 0.6), "MAT_Chrome": ((0.9, 0.9, 0.95), 0.12, 1.0)}
    for m in bpy.data.materials:
        key = m.name.split(".")[0]
        if not m.use_nodes:
            m.use_nodes = True
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        for link in list(b.inputs["Base Color"].links):
            if key in paint:
                m.node_tree.links.remove(link)
        if key in paint:
            col, rough, metal = paint[key]
            b.inputs["Base Color"].default_value = (*col, 1.0)
            b.inputs["Roughness"].default_value = rough
            b.inputs["Metallic"].default_value = metal
            b.inputs["Alpha"].default_value = 1.0
        if key in ("MAT_LED", "MAT_Head", "MAT_Amber"):
            b.inputs["Emission Color"].default_value = (1.0, 0.86, 0.55, 1.0)
            b.inputs["Emission Strength"].default_value = 9.0
    # leaping: nose up, slight roll
    rig.rotation_euler = Euler((math.radians(-10), math.radians(8), math.radians(40)), "XYZ")

    cam = bpy.data.cameras.new("cam")
    cam.lens = 62
    co = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(co)
    co.location = (0.0, -12.6, 0.15)
    co.rotation_euler = (Vector((0, 0, 0.75)) - co.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = co

    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.20, 0.09, 0.22, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    def light(kind, loc, color, power, size=3.0):
        l = bpy.data.lights.new(kind, "AREA")
        l.energy = power
        l.color = color
        l.size = size
        o = bpy.data.objects.new(kind, l)
        sc.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    light("key", (-5, -8, 6), (1.0, 0.90, 0.76), 1900, 4.0)
    light("top", (1, -2, 7), (1.0, 0.82, 0.55), 900, 3.0)
    light("fill", (8, -6, -1), (0.25, 0.65, 1.0), 420, 5.0)
    light("rim", (5.5, 5.0, 4.0), (1.0, 0.50, 0.12), 2400, 2.0)
    light("rim2", (-6.5, 4.0, 1.0), (1.0, 0.12, 0.45), 1500, 2.0)
    light("under", (0, -2, -5), (1.0, 0.40, 0.08), 350, 5.0)

    sc.render.engine = "CYCLES"
    sc.cycles.samples = 56
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = S
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)


def composite(truck_png):
    import numpy as np
    from PIL import Image, ImageDraw, ImageFilter, ImageChops
    rnd = random.Random(7)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)

    def grad(stops):
        t = yy / (S - 1)
        out = np.zeros((S, S, 3), np.float32)
        for c in range(3):
            out[..., c] = np.interp(t, [s[0] for s in stops], [s[1][c] for s in stops])
        return out
    sky = grad([(0.0, (18, 8, 58)), (0.28, (86, 18, 112)), (0.5, (214, 38, 96)), (0.68, (255, 106, 30)), (1.0, (255, 196, 60))])
    cx, cy, rad = S * 0.52, S * 0.50, S * 0.345
    r = np.hypot(xx - cx, yy - cy)
    # sun rays
    ang = np.arctan2(yy - cy, xx - cx)
    rays = (np.sin(ang * 18.0) > 0.2).astype(np.float32) * np.clip(1.0 - r / (S * 0.82), 0, 1)
    sky += rays[..., None] * np.array([70, 46, 22], np.float32)
    halo = np.exp(-np.maximum(r - rad, 0) / (S * 0.085))
    sky += halo[..., None] * np.array([150, 90, 20], np.float32)
    sun = np.zeros_like(sky)
    t = np.clip((yy - (cy - rad)) / (2 * rad), 0, 1)
    for c, (a, b) in enumerate(((255, 255), (246, 92), (170, 28))):
        sun[..., c] = a + (b - a) * t
    mask = np.clip(rad - r + 1.0, 0, 1)
    # retro cuts through the lower half of the sun
    for i in range(6):
        y0 = cy + rad * (0.20 + i * 0.135)
        mask *= 1.0 - ((yy > y0) & (yy < y0 + 7 + i * 3.6)).astype(np.float32)
    sky = sky * (1 - mask[..., None]) + sun * mask[..., None]
    for _ in range(150):
        x, y = rnd.randrange(S), rnd.randrange(int(S * 0.3))
        sky[y:y + 2, x:x + 2] = 255
    img = Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    def ridge(base, amp, colour, seed, jag):
        rr = random.Random(seed)
        pts = [(0, S)]
        x = 0
        while x <= S:
            pts.append((x, base - rr.random() * amp - (amp * 0.9 if abs(x - S * 0.5) > S * 0.3 else 0)))
            x += jag
        pts += [(S, base - amp), (S, S)]
        ImageDraw.Draw(img).polygon(pts, fill=colour)
    ridge(S * 0.72, S * 0.10, (108, 20, 92, 255), 3, 92)
    ridge(S * 0.79, S * 0.07, (62, 10, 66, 255), 5, 70)
    ridge(S * 0.89, S * 0.05, (28, 5, 36, 255), 9, 120)

    def dust(n, centre, spread, colours, rmin, rmax, blur):
        layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for _ in range(n):
            x = centre[0] + rnd.gauss(0, spread[0])
            y = centre[1] + rnd.gauss(0, spread[1])
            rr = rnd.uniform(rmin, rmax)
            d.ellipse((x - rr, y - rr, x + rr, y + rr), fill=rnd.choice(colours))
        return layer.filter(ImageFilter.GaussianBlur(blur))
    img.alpha_composite(dust(260, (S * 0.5, S * 0.95), (S * 0.29, S * 0.040), [(255, 138, 40, 120), (255, 188, 90, 110), (190, 62, 60, 140)], 14, 60, 17))
    img.alpha_composite(dust(90, (S * 0.45, S * 0.95), (S * 0.25, S * 0.028), [(255, 214, 140, 120), (255, 160, 70, 120)], 8, 30, 7))

    # speed streaks
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(46):
        y = rnd.uniform(S * 0.30, S * 0.86)
        x = rnd.choice([rnd.uniform(-60, S * 0.16), rnd.uniform(S * 0.82, S * 1.02)])
        d.line((x, y, x + rnd.uniform(70, 210), y - rnd.uniform(14, 40)), fill=(255, 236, 190, rnd.randint(110, 220)), width=rnd.randint(3, 9))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(1.2)))

    truck = Image.open(truck_png).convert("RGBA")
    box = truck.getbbox()
    truck = truck.crop(box)
    k = min(S * 0.95 / truck.width, S * 0.78 / truck.height)
    truck = truck.resize((int(truck.width * k), int(truck.height * k)), Image.LANCZOS)
    pos = ((S - truck.width) // 2, int(S * 0.53 - truck.height * 0.5))
    full = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    full.paste(truck, pos, truck)
    alpha = full.getchannel("A")
    # hot outline + glow so the silhouette reads even at 32 px
    edge = alpha.filter(ImageFilter.GaussianBlur(5)).point(lambda a: max(0, min(255, (a - 14) * 14)))
    glow = Image.new("RGBA", (S, S), (255, 214, 90, 0))
    glow.putalpha(edge.filter(ImageFilter.GaussianBlur(22)).point(lambda a: int(a * 0.85)))
    img.alpha_composite(glow)
    line = Image.new("RGBA", (S, S), (24, 4, 30, 0))
    line.putalpha(edge)
    img.alpha_composite(line)
    img.alpha_composite(full)
    # thrown dirt in front of the wheels
    img.alpha_composite(dust(60, (S * 0.25, S * 0.88), (S * 0.10, S * 0.035), [(255, 170, 70, 130), (150, 50, 46, 150), (255, 214, 130, 110)], 8, 34, 8))
    big = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for _ in range(70):
        a = rnd.uniform(2.4, 3.9)
        dist = rnd.uniform(S * 0.14, S * 0.44)
        x, y = 2 * (S * 0.46 + math.cos(a) * dist), 2 * (S * 0.82 + math.sin(a) * dist * 0.45)
        rr = rnd.uniform(5, 19)
        d.polygon([(x + math.cos(k * 1.26 + a) * rr * rnd.uniform(0.5, 1.3), y + math.sin(k * 1.26 + a) * rr * rnd.uniform(0.5, 1.3)) for k in range(5)], fill=rnd.choice([(46, 12, 32, 255), (255, 176, 70, 255), (126, 40, 40, 255)]))
    img.alpha_composite(big.resize((S, S), Image.LANCZOS))
    # bloom
    arr = np.asarray(img.convert("RGB")).astype(np.float32)
    bright = Image.fromarray(np.clip((arr - 205) * 3.2, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(20))
    img = ImageChops.screen(img.convert("RGB"), bright).convert("RGBA")

    # rounded tile with a bright double rim
    big = S * 2
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle((8, 8, big - 8, big - 8), radius=int(big * 0.215), fill=255)
    m = m.resize((S, S), Image.LANCZOS)
    rim = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(rim)
    d.rounded_rectangle((10, 10, big - 10, big - 10), radius=int(big * 0.213), outline=(255, 208, 74, 255), width=46)
    d.rounded_rectangle((58, 58, big - 58, big - 58), radius=int(big * 0.19), outline=(22, 6, 36, 255), width=20)
    img.alpha_composite(rim.resize((S, S), Image.LANCZOS))
    img.putalpha(m)
    return img


if __name__ == "__main__":
    truck = os.path.join(tempfile.gettempdir(), "dt_icon_truck.png")
    if "--composite-only" not in sys.argv:
        render_truck(truck)
    icon = composite(truck)
    icon.resize((512, 512), 1).save(os.path.join(ROOT, "icon.png"), optimize=True)
    icon.save(os.path.join(ROOT, "icon.ico"), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("icon written")
