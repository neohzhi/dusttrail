extends RefCounted
## Procedural mesh helpers: smooth rounded boxes, lathes (tyres, lenses), faceted rocks, low-poly trees.
## Everything is built once and cached by the callers.

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
	# Godot front faces are clockwise: for an outward-facing triangle, cross(b-a, c-a) points inward.
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)


static func _finish(st: SurfaceTool, smooth: bool, into: ArrayMesh = null) -> ArrayMesh:
	if smooth:
		st.index()
	st.generate_normals()
	return st.commit(into)


## Rounded box (superellipsoid). e small = boxier. shape_fn(Vector3) -> Vector3 can bend the result.
static func super_box(size: Vector3, e: float = 0.22, lat: int = 14, lon: int = 22, dirt: float = 0.0, shape_fn: Callable = Callable()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var grid: Array = []
	for i in lat + 1:
		var th := -PI * 0.5 + PI * i / float(lat)
		var row: Array = []
		for j in lon + 1:
			var ph := -PI + TAU * j / float(lon)
			var ct := signf(cos(th)) * pow(absf(cos(th)), e)
			var stt := signf(sin(th)) * pow(absf(sin(th)), e)
			var cp := signf(cos(ph)) * pow(absf(cos(ph)), e)
			var sp := signf(sin(ph)) * pow(absf(sin(ph)), e)
			var v := Vector3(h.x * ct * cp, h.y * stt, h.z * ct * sp)
			if shape_fn.is_valid():
				v = shape_fn.call(v)
			row.append(v)
		grid.append(row)
	var mud := Color(0.30, 0.23, 0.16)
	for i in lat:
		for j in lon:
			var v00: Vector3 = grid[i][j]
			var v10: Vector3 = grid[i + 1][j]
			var v01: Vector3 = grid[i][j + 1]
			var v11: Vector3 = grid[i + 1][j + 1]
			var cols: Array = []
			for v in [v00, v10, v01, v11]:
				var t: float = (v.y / maxf(h.y, 0.001)) * 0.5 + 0.5
				var k: float = dirt * (1.0 - smoothstep(0.0, 0.5, t))
				cols.append(Color.WHITE.lerp(mud, k))
			var mid: Vector3 = (v00 + v11) * 0.5
			_tri(st, v00, v10, v01, cols[0], cols[1], cols[2], mid)
			_tri(st, v01, v10, v11, cols[2], cols[1], cols[3], mid)
	return _finish(st, true)


## Surface of revolution around Y. profile = Vector2(radius, y) from bottom to top along the OUTER surface.
static func lathe(profile: PackedVector2Array, seg: int = 24, smooth: bool = true, col: Color = Color.WHITE, into: ArrayMesh = null) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var p0 := profile[i]
		var p1 := profile[i + 1]
		var t := p1 - p0
		var nrm := Vector2(t.y, -t.x)
		for s in seg:
			var a0 := TAU * s / float(seg)
			var a1 := TAU * (s + 1) / float(seg)
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v01 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v10 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			var am := (a0 + a1) * 0.5
			var out := Vector3(cos(am) * nrm.x, nrm.y, sin(am) * nrm.x)
			_tri(st, v00, v10, v01, col, col, col, out)
			_tri(st, v01, v10, v11, col, col, col, out)
	return _finish(st, smooth, into)


## Merge meshes (surface 0 of each) with transforms into one surface.
static func combine(parts: Array, smooth: bool = false, into: ArrayMesh = null) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		st.append_from(p[0], 0, p[1])
	if smooth:
		st.index()
	return st.commit(into)


static func _ico() -> Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in v.size():
		v[i] = (v[i] as Vector3).normalized()
	var f: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	return [v, f]


## Faceted boulder: icosphere with random displacement, per-face colour (lighter on top).
static func rock(rng: RandomNumberGenerator, radius: float = 1.0, rough: float = 0.28, squash: Vector3 = Vector3.ONE, top_col: Color = Color(1, 1, 1), subdiv: int = 1, base_col: Color = Color(0.8, 0.8, 0.8)) -> ArrayMesh:
	var base := _ico()
	var verts: Array = base[0]
	var faces: Array = base[1]
	for _s in subdiv:
		var cache := {}
		var nf: Array = []
		for f in faces:
			var m: Array = []
			for k in 3:
				var a: int = f[k]
				var b: int = f[(k + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not cache.has(key):
					verts.append(((verts[a] as Vector3) + (verts[b] as Vector3)).normalized())
					cache[key] = verts.size() - 1
				m.append(cache[key])
			nf.append([f[0], m[0], m[2]])
			nf.append([f[1], m[1], m[0]])
			nf.append([f[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		faces = nf
	# sculpt: 3D noise displacement + a few cutting planes (angular fractures) + flat bottom
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX
	nz.frequency = 1.1
	nz.fractal_octaves = 3
	var planes: Array = []
	for _p in rng.randi_range(3, 6):
		var pn := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1.0), rng.randf_range(-1, 1)).normalized()
		planes.append([pn, rng.randf_range(0.62, 0.86)])
	var pos: Array = []
	for i in verts.size():
		var vv: Vector3 = verts[i]
		var d := 1.0 + nz.get_noise_3dv(vv * 1.6) * rough * 1.9 + rng.randf_range(-rough, rough) * 0.18
		var q := Vector3(vv.x * squash.x, vv.y * squash.y, vv.z * squash.z) * d
		for pl in planes:
			var ex := q.dot(pl[0]) - float(pl[1])
			if ex > 0.0:
				q -= (pl[0] as Vector3) * ex
		q.y = maxf(q.y, -0.38 * squash.y)
		pos.append(q * radius)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for f in faces:
		var p: Array = [pos[f[0]], pos[f[1]], pos[f[2]]]
		var nrm: Vector3 = ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).normalized()
		var cen: Vector3 = (p[0] + p[1] + p[2]) / 3.0
		var up := clampf(nrm.y, 0.0, 1.0)
		# strata bands + patchy staining; lighter / mossy on upward-facing planes
		var band := 0.5 + 0.5 * sin(cen.y / maxf(radius, 0.01) * 9.0 + nz.get_noise_3dv(cen * 0.9) * 5.0)
		var c := base_col * (0.80 + 0.28 * band) * (0.9 + 0.22 * (0.5 + 0.5 * nz.get_noise_3dv(cen * 3.1 + Vector3(9, 3, 1))))
		c = c.lerp(top_col, smoothstep(0.45, 0.92, up) * (0.55 + 0.45 * (0.5 + 0.5 * nz.get_noise_3dv(cen * 2.0))))
		c = c.lerp(c * 0.55, smoothstep(0.0, -0.9, nrm.y) * 0.5)
		c.a = 1.0
		_tri(st, p[0], p[1], p[2], c, c, c, cen)
	return _finish(st, false)


## Low-poly conifer: stacked ruffled cones + trunk. Returns [leaves_mesh, trunk_mesh].
static func conifer(rng: RandomNumberGenerator, height: float = 6.0, radius: float = 1.9, tiers: int = 4, snow: bool = false, deep: Color = Color(0.07, 0.24, 0.11), tip: Color = Color(0.20, 0.45, 0.20)) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var seg := 11
	var n_t := tiers + 2
	var y0 := height * 0.18
	for t in n_t:
		var f := float(t) / n_t
		var r := radius * (1.05 - f * 0.78)
		var y_base := y0 + f * height * 0.70
		var th := (height - y_base) * (0.34 if t < n_t - 1 else 1.0)
		var tw := rng.randf_range(0.0, TAU)
		var outer: Array = []
		var inner: Array = []
		for s in seg:
			var a := tw + TAU * s / float(seg)
			var rr := r * rng.randf_range(0.68, 1.12)
			var sag := rng.randf_range(0.0, 0.32) * r                 # drooping bough tips
			outer.append(Vector3(cos(a) * rr, y_base - sag, sin(a) * rr))
			var a2 := a + rng.randf_range(-0.12, 0.12)
			inner.append(Vector3(cos(a2) * rr * 0.52, y_base + th * 0.30 + rng.randf_range(-0.1, 0.12), sin(a2) * rr * 0.52))
		var apex := Vector3(0, y_base + th, 0)
		var cen := Vector3(0, y_base + th * 0.4, 0)
		for s in seg:
			var s2 := (s + 1) % seg
			var o1: Vector3 = outer[s]
			var o2: Vector3 = outer[s2]
			var i1: Vector3 = inner[s]
			var i2: Vector3 = inner[s2]
			var jit := rng.randf_range(0.86, 1.1)
			var c_out := deep.lerp(tip, 0.12 + f * 0.5) * jit
			var c_mid := deep.lerp(tip, 0.38 + f * 0.5) * jit
			var c_top := deep.lerp(tip, 0.62 + f * 0.38) * jit
			var nrm := (o2 - o1).cross(i1 - o1).normalized()
			var sn := snow and absf(nrm.y) > 0.25
			if sn:
				c_mid = Color(0.9, 0.95, 1.0)
				c_top = Color(0.96, 0.98, 1.0)
			c_out.a = 1.0
			c_mid.a = 1.0
			c_top.a = 1.0
			_tri(st, o1, o2, i1, c_out, c_out, c_mid, (o1 + o2 + i1) / 3.0 - cen)
			_tri(st, o2, i2, i1, c_out, c_mid, c_mid, (o2 + i2 + i1) / 3.0 - cen)
			_tri(st, i1, i2, apex, c_mid, c_mid, c_top, (i1 + i2 + apex) / 3.0 - cen)
			_tri(st, o1, o2, Vector3(0, y_base - 0.25, 0), c_out * 0.4, c_out * 0.4, c_out * 0.25, Vector3(0, -1, 0))
	var leaves := _finish(st, false)
	var trunk := lathe(PackedVector2Array([Vector2(0.62, -0.25), Vector2(0.40, height * 0.06), Vector2(0.30, height * 0.32), Vector2(0.18, height * 0.62)]), 9, true, Color(0.27, 0.19, 0.12))
	return [leaves, trunk]


## Ribbed saguaro-style trunk (capsule with scalloped surface).
static func ribbed_capsule(radius: float, length: float, ribs: int = 8, col: Color = Color(0.22, 0.47, 0.24)) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 12
	var seg := ribs * 3
	var prof: Array = []
	for i in rings + 1:
		var u := float(i) / rings
		var y := u * length
		var cap := 1.0
		if u < 0.12:
			cap = sqrt(maxf(0.0, 1.0 - pow((0.12 - u) / 0.12, 2.0)))
		elif u > 0.88:
			cap = sqrt(maxf(0.0, 1.0 - pow((u - 0.88) / 0.12, 2.0)))
		prof.append(Vector2(radius * maxf(cap, 0.02), y))
	for i in rings:
		var p0: Vector2 = prof[i]
		var p1: Vector2 = prof[i + 1]
		for s in seg:
			var a0 := TAU * s / float(seg)
			var a1 := TAU * (s + 1) / float(seg)
			var k0 := 1.0 + 0.10 * cos(a0 * ribs)
			var k1 := 1.0 + 0.10 * cos(a1 * ribs)
			var v00 := Vector3(cos(a0) * p0.x * k0, p0.y, sin(a0) * p0.x * k0)
			var v01 := Vector3(cos(a1) * p0.x * k1, p0.y, sin(a1) * p0.x * k1)
			var v10 := Vector3(cos(a0) * p1.x * k0, p1.y, sin(a0) * p1.x * k0)
			var v11 := Vector3(cos(a1) * p1.x * k1, p1.y, sin(a1) * p1.x * k1)
			var am := (a0 + a1) * 0.5
			var out := Vector3(cos(am), 0.2, sin(am))
			var c := col.lerp(col.lightened(0.18), 0.5 + 0.5 * cos(am * ribs))
			_tri(st, v00, v10, v01, c, c, c, out)
			_tri(st, v01, v10, v11, c, c, c, out)
	return _finish(st, true)


## Layered sandstone hoodoo: wobbly stacked bands, mushroom cap.
static func hoodoo(rng: RandomNumberGenerator, height: float = 9.0, radius: float = 1.7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var bands := [Color(0.62, 0.30, 0.18), Color(0.74, 0.44, 0.26), Color(0.52, 0.25, 0.16), Color(0.80, 0.55, 0.34), Color(0.58, 0.28, 0.17)]
	var rings := 10
	var seg := 10
	var rows: Array = []
	for i in rings + 1:
		var u := float(i) / rings
		var r := radius * (1.0 - 0.38 * u) + radius * 0.5 * smoothstep(0.82, 1.0, u)   # waist then mushroom cap
		var y := u * height
		var ring: Array = []
		for s in seg:
			var a := TAU * s / float(seg)
			ring.append(Vector3(cos(a) * r * rng.randf_range(0.9, 1.1), y, sin(a) * r * rng.randf_range(0.9, 1.1)))
		rows.append(ring)
	for i in rings:
		var c: Color = bands[(i / 2) % bands.size()] * rng.randf_range(0.92, 1.06)
		c.a = 1.0
		for s in seg:
			var a: Vector3 = rows[i][s]
			var b: Vector3 = rows[i][(s + 1) % seg]
			var a2: Vector3 = rows[i + 1][s]
			var b2: Vector3 = rows[i + 1][(s + 1) % seg]
			var out := Vector3((a.x + b.x) * 0.5, 0.0, (a.z + b.z) * 0.5)
			_tri(st, a, a2, b, c, c, c, out)
			_tri(st, b, a2, b2, c, c, c, out)
	var top: Array = rows[rings]
	for s in seg:
		var a: Vector3 = top[s]
		var b: Vector3 = top[(s + 1) % seg]
		_tri(st, a, b, Vector3(0, height + 0.25, 0), Color(0.45, 0.22, 0.14), Color(0.45, 0.22, 0.14), Color(0.5, 0.26, 0.17), Vector3(0, 1, 0))
	return _finish(st, false)


## Clump of squashed blobs used as a bush / shrub.
static func bush(rng: RandomNumberGenerator, dark: Color, light: Color) -> ArrayMesh:
	var parts: Array = []
	for i in 3:
		var m := rock(rng, rng.randf_range(0.34, 0.5), 0.14, Vector3(1.0, 0.75, 1.0), light, 1, dark)
		var off := Vector3(rng.randf_range(-0.35, 0.35), 0.1 + i * 0.08, rng.randf_range(-0.35, 0.35))
		parts.append([m, Transform3D(Basis.IDENTITY, off)])
	return combine(parts, false)


## Grass tuft: crossed tapered blades, vertex colour dark at base -> light at tip, UV.y = 1 at base .. 0 at tip.
static func grass_tuft(rng: RandomNumberGenerator, base: Color, tip: Color, blades: int = 7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for b in blades:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * rng.randf_range(0.035, 0.06)
		var root := d * rng.randf_range(0.02, 0.22)
		var h := rng.randf_range(0.45, 0.95)
		var lean := d * rng.randf_range(0.05, 0.28)
		var p0 := root - side
		var p1 := root + side
		var pt := root + lean + Vector3(0, h, 0)
		var pm0 := root - side * 0.65 + lean * 0.4 + Vector3(0, h * 0.5, 0)
		var pm1 := root + side * 0.65 + lean * 0.4 + Vector3(0, h * 0.5, 0)
		var cb := base
		var cm := base.lerp(tip, 0.5)
		var ct := tip
		var back := -d
		# UV.y for wind weight: base 1, tip 0
		for tri in [[p0, p1, pm0, cb, cb, cm, 1.0, 1.0, 0.5], [pm0, p1, pm1, cm, cb, cm, 0.5, 1.0, 0.5], [pm0, pm1, pt, cm, cm, ct, 0.5, 0.5, 0.0]]:
			var pa: Vector3 = tri[0]
			var pb: Vector3 = tri[1]
			var pc: Vector3 = tri[2]
			if (pb - pa).cross(pc - pa).dot(back) > 0.0:
				var tmp: Vector3 = pb
				pb = pc
				pc = tmp
				var tu: float = tri[7]
				tri[7] = tri[8]
				tri[8] = tu
				var tcc: Color = tri[4]
				tri[4] = tri[5]
				tri[5] = tcc
			st.set_color(tri[3])
			st.set_uv(Vector2(0, tri[6]))
			st.add_vertex(pa)
			st.set_color(tri[4])
			st.set_uv(Vector2(0, tri[7]))
			st.add_vertex(pb)
			st.set_color(tri[5])
			st.set_uv(Vector2(0, tri[8]))
			st.add_vertex(pc)
	st.generate_normals()
	return st.commit()
