"""Dust Trail art pipeline - shared Blender helpers (run with bpy 5.x, headless).

Conventions (see blender-skills: naming, polycount budgets, godot-export):
  * all modelling is done in GAME space: +Y up, +Z forward, +X right, 1 unit = 1 m.
    Vertices are converted to Blender space only when the object is created, so
    the exported GLB (+Y up) matches the game's coordinates 1:1.
  * SM_ meshes, MAT_ materials, COL_Export collection.
  * vertex colour channels are consumed by the game shaders:
      R = baked ambient occlusion, G = 'top' mask (moss/snow/sand), B = tone variation,
      A = part id (1 = main surface, 0 = secondary such as bark / trunk).
"""
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, noise

# game (x, y, z) -> blender (x, -z, y)   (proper rotation, winding preserved)
GM = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
OUT = os.environ.get("DT_OUT", "/home/claude/out_glb")
os.makedirs(OUT, exist_ok=True)


# ------------------------------------------------------------------ scene / materials
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = 'METRIC'
    return sc


MATS = {}


def mat(name, color=(0.5, 0.5, 0.5), rough=0.6, metal=0.0, emit=None, emit_k=0.0, alpha=1.0, spec=0.5, coat=0.0):
    """Principled BSDF material that survives glTF export. Cached by name."""
    if name in MATS and name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = spec
    if coat > 0 and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
    if emit is not None:
        b.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
        b.inputs["Emission Strength"].default_value = emit_k
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = 'BLENDED'
        except Exception:
            pass
    MATS[name] = True
    return m


# ------------------------------------------------------------------ part = bmesh in game space + per-face material
class Part:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def mi(self, matname):
        if matname not in self.mats:
            self.mats.append(matname)
        return self.mats.index(matname)

    # ---- primitives
    def cube(self, c, s, m, bevel=None):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        for v in r['verts']:
            v.co = Vector((v.co.x * s[0] + c[0], v.co.y * s[1] + c[1], v.co.z * s[2] + c[2]))
        self._tag(r['verts'], m)
        return r['verts']

    def _tag(self, verts, m):
        i = self.mi(m)
        fs = set()
        for v in verts:
            for f in v.link_faces:
                fs.add(f)
        for f in fs:
            if all(vv in verts for vv in f.verts):
                f.material_index = i

    def ring_pts(self, pts, m):
        """Add a closed loop of points as verts; returns the verts."""
        return [self.bm.verts.new(Vector(p)) for p in pts]

    def loft(self, rings, m, cap0=True, cap1=True):
        """rings: list of lists of 3D points (same count). Quad strips between rings, n-gon caps."""
        i = self.mi(m)
        vr = [[self.bm.verts.new(Vector(p)) for p in ring] for ring in rings]
        n = len(vr[0])
        fs = []
        for a in range(len(vr) - 1):
            for k in range(n):
                k2 = (k + 1) % n
                try:
                    f = self.bm.faces.new((vr[a][k], vr[a][k2], vr[a + 1][k2], vr[a + 1][k]))
                    f.material_index = i
                    fs.append(f)
                except ValueError:
                    pass
        for ring, flag in ((vr[0], cap0), (vr[-1], cap1)):
            if flag:
                try:
                    f = self.bm.faces.new(ring)
                    f.material_index = i
                    fs.append(f)
                except ValueError:
                    pass
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        return vr

    def cyl(self, c, r0, r1, length, axis, m, segs=16, caps=True):
        """Cone/cylinder from centre c along axis ('x','y','z') of given length."""
        ax = {'x': Vector((1, 0, 0)), 'y': Vector((0, 1, 0)), 'z': Vector((0, 0, 1))}[axis]
        up = Vector((0, 1, 0)) if axis != 'y' else Vector((1, 0, 0))
        u = ax.cross(up).normalized()
        w = ax.cross(u).normalized()
        rings = []
        for t in (-0.5, 0.5):
            r = r0 if t < 0 else r1
            ring = []
            for k in range(segs):
                a = math.tau * k / segs
                ring.append(Vector(c) + ax * (t * length) + (u * math.cos(a) + w * math.sin(a)) * r)
            rings.append(ring)
        return self.loft(rings, m, caps, caps)

    def tube(self, pts, r, m, segs=8, closed=False):
        """Bent tube along polyline pts (roll cages, racks, cables)."""
        pts = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                d = pts[1] - p
            elif i == len(pts) - 1:
                d = p - pts[i - 1]
            else:
                d = (pts[i + 1] - p).normalized() + (p - pts[i - 1]).normalized()
            d = d.normalized()
            ref = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
            u = d.cross(ref).normalized()
            w = d.cross(u).normalized()
            ring = []
            for k in range(segs):
                a = math.tau * k / segs
                ring.append(p + (u * math.cos(a) + w * math.sin(a)) * r)
            rings.append(ring)
        return self.loft(rings, m, True, True)

    def lathe(self, profile, m, c=(0, 0, 0), axis='y', segs=24, cap=True):
        """profile: [(radius, height)] spun around axis through c."""
        ax = {'x': (Vector((0, 1, 0)), Vector((0, 0, 1)), Vector((1, 0, 0))),
              'y': (Vector((1, 0, 0)), Vector((0, 0, 1)), Vector((0, 1, 0))),
              'z': (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))}[axis]
        u, w, h = ax
        rings = []
        for (r, hh) in profile:
            ring = []
            for k in range(segs):
                a = math.tau * k / segs
                ring.append(Vector(c) + h * hh + (u * math.cos(a) + w * math.sin(a)) * r)
            rings.append(ring)
        return self.loft(rings, m, cap and profile[0][0] > 1e-4, cap and profile[-1][0] > 1e-4)

    def quad(self, a, b, c, d, m):
        f = self.bm.faces.new([self.bm.verts.new(Vector(p)) for p in (a, b, c, d)])
        f.material_index = self.mi(m)
        return f

    # ---- finishing
    def merge_close(self, dist=1e-4):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts[:], dist=dist)

    def finish(self, bevel=0.0, bev_seg=2, bev_angle=32, subsurf=0, smooth=38, collection=None, split_by=None):
        """Create the Blender object (converted from game space). Returns the object."""
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.transform(bm, matrix=GM, verts=bm.verts[:])
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for mn in self.mats:
            me.materials.append(MAT_LOOKUP(mn))
        ob = bpy.data.objects.new(self.name, me)
        (collection or bpy.context.scene.collection).objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        if bevel > 0:
            md = ob.modifiers.new("Bevel", 'BEVEL')
            md.width = bevel
            md.segments = bev_seg
            md.limit_method = 'ANGLE'
            md.angle_limit = math.radians(bev_angle)
            md.harden_normals = False
            bpy.ops.object.modifier_apply(modifier=md.name)
        if subsurf > 0:
            md = ob.modifiers.new("Sub", 'SUBSURF')
            md.levels = subsurf
            md.render_levels = subsurf
            bpy.ops.object.modifier_apply(modifier=md.name)
        if smooth is not None:
            try:
                bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth))
            except Exception:
                bpy.ops.object.shade_smooth()
        return ob


MAT_REG = {}


def register_mats(d):
    """d: name -> kwargs for mat()."""
    for k, v in d.items():
        MAT_REG[k] = v


def MAT_LOOKUP(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    kw = MAT_REG.get(name, {})
    return mat(name, **kw)


# ------------------------------------------------------------------ vertex colours
def color_attr(ob, name="Col"):
    me = ob.data
    if name in me.color_attributes:
        return me.color_attributes[name]
    return me.color_attributes.new(name, 'BYTE_COLOR', 'CORNER')


def paint_vc(ob, fn, name="Col"):
    """fn(world_pos_blender, normal_blender, material_index) -> (r,g,b,a) game-space-agnostic."""
    me = ob.data
    ca = color_attr(ob, name)
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = list(me.color_attributes.keys()).index(name)
    mw = ob.matrix_world
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index]
            p = mw @ v.co
            n = (mw.to_3x3() @ v.normal).normalized()
            # blender -> game for the callback
            gp = Vector((p.x, p.z, -p.y))
            gn = Vector((n.x, n.z, -n.y))
            ca.data[li].color = fn(gp, gn, poly.material_index)


def bake_ao(ob, samples=24, dist=2.5, name="Col", dense=0.07, mix=1.0, floor=0.15):
    """Bake ambient occlusion into vertex colour R (G/B/A untouched) using a dense proxy, then transfer.
    Falls back to nothing when Cycles bake is unavailable."""
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    sc.render.bake.target = 'VERTEX_COLORS'
    sc.render.bake.use_clear = True
    # dense proxy
    proxy = ob.copy()
    proxy.data = ob.data.copy()
    proxy.name = ob.name + "_bakeproxy"
    bpy.context.scene.collection.objects.link(proxy)
    bm = bmesh.new()
    bm.from_mesh(proxy.data)
    for _ in range(4):
        long_edges = [e for e in bm.edges if e.calc_length() > dense * 1.6]
        if not long_edges:
            break
        bmesh.ops.subdivide_edges(bm, edges=long_edges, cuts=1, use_grid_fill=True)
        if len(bm.verts) > 160000:
            break
    bm.to_mesh(proxy.data)
    bm.free()
    for a in list(proxy.data.color_attributes.keys()):
        proxy.data.color_attributes.remove(proxy.data.color_attributes[a])
    ca = proxy.data.color_attributes.new("AO", 'FLOAT_COLOR', 'POINT')
    proxy.data.color_attributes.active_color = ca
    for o in bpy.context.selected_objects:
        o.select_set(False)
    hidden = []
    for o in bpy.data.objects:
        if o is not proxy:
            hidden.append((o, o.hide_render))
            o.hide_render = True
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    w = bpy.data.worlds.new("w") if not bpy.context.scene.world else bpy.context.scene.world
    bpy.context.scene.world = w
    w.use_nodes = True
    for n in w.node_tree.nodes:
        if n.type == 'BACKGROUND':
            n.inputs[0].default_value = (1, 1, 1, 1)
    sc.cycles.ao_bounces = 0
    sc.world.light_settings.distance = dist
    try:
        bpy.ops.object.bake(type='AO')
    except Exception as e:
        print("bake failed", e)
        bpy.data.objects.remove(proxy, do_unlink=True)
        for o, h in hidden:
            o.hide_render = h
        return
    for o, h in hidden:
        if o.name in bpy.data.objects:
            o.hide_render = h
    # transfer proxy AO to the real mesh: nearest vertex
    from mathutils.kdtree import KDTree
    pme = proxy.data
    kd = KDTree(len(pme.vertices))
    for v in pme.vertices:
        kd.insert(v.co, v.index)
    kd.balance()
    ao_vals = [pme.color_attributes["AO"].data[i].color[0] for i in range(len(pme.vertices))]
    me = ob.data
    ca2 = color_attr(ob, name)
    me.color_attributes.active_color = ca2
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index]
            # average of the 3 nearest dense verts (smooths bake noise)
            hits = kd.find_n(v.co, 3)
            a = sum(ao_vals[h[1]] for h in hits) / len(hits)
            a = floor + (1.0 - floor) * min(1.0, max(0.0, a))
            c = ca2.data[li].color
            ca2.data[li].color = (c[0] * (1 - mix) + a * mix if mix < 1 else a, c[1], c[2], c[3])
    bpy.data.objects.remove(proxy, do_unlink=True)


# ------------------------------------------------------------------ export
def export_glb(objs, name, extras=True):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT, name + ".glb")
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=False, export_yup=True,
              export_cameras=False, export_lights=False, export_extras=True, export_texcoords=False,
              export_normals=True, export_materials='EXPORT', export_animations=False,
              export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True)
    try:
        bpy.ops.export_scene.gltf(**kw)
    except TypeError:
        for k in ('export_vertex_color', 'export_active_vertex_color_when_no_material'):
            kw.pop(k, None)
        bpy.ops.export_scene.gltf(**kw)
    tris = 0
    for o in objs:
        if o.data is not None:
            tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("EXPORT %-28s %7d tris  %6.1f KB" % (name, tris, os.path.getsize(path) / 1024.0))
    return path


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)


def join(objs, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    return ob


def seeded(seed):
    r = random.Random(seed)
    return r


def fbm(p, octaves=4, lac=2.0, gain=0.5, seed=0.0):
    v, a, f = 0.0, 0.5, 1.0
    for _ in range(octaves):
        v += a * noise.noise(Vector((p.x * f + seed, p.y * f + seed * 1.7, p.z * f - seed * 0.6)))
        f *= lac
        a *= gain
    return v


def ao_to_gray(ob, dust=None, name="Col"):
    """Truck-style vertex colours: multiply AO (from R) into a neutral/dust-tinted RGB so the game can use it as albedo."""
    me = ob.data
    ca = me.color_attributes[name]
    mw = ob.matrix_world
    for poly in me.polygons:
        for li in poly.loop_indices:
            c = ca.data[li].color
            ao = c[0]
            k = 1.0
            tint = (1.0, 1.0, 1.0)
            if dust is not None:
                v = me.vertices[me.loops[li].vertex_index]
                gy = (mw @ v.co).z      # blender z == game y
                f = max(0.0, min(1.0, (dust[0] - gy) / dust[0])) * dust[1]
                tint = (1 - f * 0.06, 1 - f * 0.20, 1 - f * 0.38)
            ca.data[li].color = (ao * tint[0], ao * tint[1], ao * tint[2], 1.0)
