extends Node3D
## Meadows: camera-following rings of grass and flowers drawn entirely on the GPU (shaders/flora_ring.gdshader).

const TerrainGen := preload("res://scripts/terrain_gen.gd")
const Reflection := preload("res://scripts/reflection.gd")

# per map: grass [shade, sun, tip], flowers [[colour, kind, patch threshold], ...], glow
const LOOK := [
	{"grass": ["3d8a28", "79b82f", "c6e057"], "flowers": [["ffd21f", "tall", 0.56], ["f6f6ee", "puff", 0.68]], "glow": 0.0},
	{"grass": ["9c8440", "c6a85a", "ecd68e"], "flowers": [["ff8a2a", "low", 0.76]], "glow": 0.0, "density": 0.3},
	{"grass": ["7b8468", "a9ad88", "ddd9b4"], "flowers": [["a8d2ff", "low", 0.72]], "glow": 0.0},
	{"grass": ["8c5a28", "bd8434", "e6b95c"], "flowers": [["e63a1e", "tall", 0.66]], "glow": 0.0, "density": 0.65},
	{"grass": ["3f9134", "82c13c", "cfe56a"], "flowers": [["ff94c0", "low", 0.55], ["5aa8ff", "tall", 0.66]], "glow": 0.0},
	{"grass": ["1f4a50", "3b7672", "76b6a8"], "flowers": [["4fd4ff", "low", 0.55], ["9a7cff", "tall", 0.72]], "glow": 1.5},
	{"grass": ["34201a", "5c321e", "a65a26"], "flowers": [["ff6a14", "low", 0.78]], "glow": 2.2, "density": 0.28},
	{"grass": ["2f8e36", "6cc23a", "cdea58"], "flowers": [["ffffff", "low", 0.62], ["ff5438", "tall", 0.70]], "glow": 0.0},
]

var world: Node3D
var _mats: Array[ShaderMaterial] = []
var _mmis: Array[MultiMeshInstance3D] = []
var _radius: Array[float] = []


## [shade, sun, tip, bark, snow] per tree family; a map may override a family.
const TREES := {
	"leafy": ["2c6624", "62a430", "bcdc50", "5c3f29", 0.0],
	"cherry": ["c4527f", "f48cb6", "ffd8e6", "4a2e27", 0.0],
	"fpine": ["143a2a", "2c6a3c", "6fa04a", "4a3424", 0.0],
}
const TREE_OVERRIDES := {
	2: {"fpine": ["1d3d3a", "35605a", "86aaa2", "4a3424", 0.85]},
	3: {"leafy": ["8a3510", "d2701d", "f6bc3c", "4e3020", 0.0]},
	5: {"fpine": ["10303a", "1f5058", "5d96a0", "2c2420", 0.7]},
	7: {"leafy": ["1c6a2c", "4cae36", "c8e852", "5c3f29", 0.0]},
}
static var _tree_mats: Dictionary = {}


static func tree_material(map_idx: int, family: String) -> ShaderMaterial:
	var c: Array = (TREE_OVERRIDES.get(map_idx, {}) as Dictionary).get(family, TREES[family])
	var key := "%s%s" % [family, str(c)]
	if not _tree_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/tree_leaves.gdshader")
		var img := Image.new()
		img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://art/flora/atlas.png"))
		img.generate_mipmaps()
		m.set_shader_parameter("atlas", ImageTexture.create_from_image(img))
		m.set_shader_parameter("col_lo", Color(c[0]))
		m.set_shader_parameter("col_hi", Color(c[1]))
		m.set_shader_parameter("col_tip", Color(c[2]))
		m.set_shader_parameter("bark", Color(c[3]))
		m.set_shader_parameter("snow", float(c[4]))
		_tree_mats[key] = m
	return _tree_mats[key]


static func colors(map_idx: int) -> Array:
	var l: Dictionary = LOOK[map_idx]
	var g: Array = l["grass"]
	return [Color(g[0]), Color(g[1]), Color(g[2]), Color((l["flowers"] as Array)[0][0])]


## Heights and "what grows here" as textures. Exclusions (ramps, pads, landmarks) are stamped out of the mask.
static func mask_texture(tg: RefCounted, exclusions: Array, density: float = 1.0) -> ImageTexture:
	var mask: PackedByteArray = tg.mask_rgba.duplicate()
	var n: int = TerrainGen.N
	var step: float = TerrainGen.STEP
	if density < 1.0:
		for i in n * n:
			mask[i * 4] = int(mask[i * 4] * density)
	for e: Vector3 in exclusions:
		var r := e.z + 0.8
		var ci := int(round((e.x + TerrainGen.HALF) / step))
		var cj := int(round((e.y + TerrainGen.HALF) / step))
		var cr := int(ceil(r / step))
		for j in range(maxi(cj - cr, 0), mini(cj + cr, n - 1) + 1):
			for i in range(maxi(ci - cr, 0), mini(ci + cr, n - 1) + 1):
				var dx := i * step - TerrainGen.HALF - e.x
				var dz := j * step - TerrainGen.HALF - e.y
				if dx * dx + dz * dz < r * r:
					mask[(j * n + i) * 4] = 0
	return ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, mask))


func setup(w: Node3D, tg: RefCounted, mask_tex: Texture2D) -> void:
	world = w
	var himg := Image.create_from_data(TerrainGen.N, TerrainGen.N, false, Image.FORMAT_RF, tg.grid.to_byte_array())
	var height_tex := ImageTexture.create_from_image(himg)
	var look: Dictionary = LOOK[Net.map_idx]
	var cols := colors(Net.map_idx)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var q := Settings.quality()
	var reach: float = [0.7, 0.85, 1.0, 1.15][q]
	var common := {"heightmap": height_tex, "maskmap": mask_tex, "world_half": TerrainGen.HALF, "grid_n": float(TerrainGen.N),
		"col_lo": cols[0], "col_hi": cols[1], "col_tip": cols[2]}
	# dense blades close to the camera, broader tufts out to the middle distance
	_ring(_tuft(rng, 9, 3, 0.62, 0.042, 0.30), 0.55, 40.0 * reach, 0.0, common, {})
	_ring(_tuft(rng, 7, 2, 0.74, 0.11, 0.62), 1.5, 125.0 * reach, 38.0 * reach, common, {})
	var k := 0
	for f: Array in look["flowers"]:
		var tall: bool = f[1] == "tall"
		var mesh := _puff(rng) if f[1] == "puff" else _bloom(rng, 0.82 if tall else 0.42, 5 if tall else 6, 0.075 if tall else 0.065)
		_ring(mesh, 0.85 if tall else 0.7, 62.0 * reach, 0.0, common,
			{"patchy": 1.0, "patch_shift": 13.7 * (k + 1), "patch_min": float(f[2]), "petal": Color(f[0]), "glow": float(look["glow"])})
		k += 1
	_rim_forest(rng)


## Forest belt on the steep outer rim, so the world's edge is a wooded ridge instead of a bare slope.
func _rim_forest(rng: RandomNumberGenerator) -> void:
	var fam: Array = ["fpine", "leafy", "cherry"]
	var share: Array = [[0.7, 0.28, 0.02], [], [1.0, 0.0, 0.0], [0.0, 0.25, 0.0], [0.25, 0.25, 0.5], [1.0, 0.0, 0.0], [], [0.2, 0.8, 0.0]][Net.map_idx]
	if share.is_empty():
		return
	var tg: RefCounted = world.get("_tg")
	var clump := FastNoiseLite.new()
	clump.seed = Net.world_seed + 77
	clump.frequency = 0.014
	var total: float = share[0] + share[1] + share[2]
	var spots: Array = [[], [], []]
	for n in int(5200.0 * minf(total * 2.0, 1.0)):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(522.0 * 522.0, 628.0 * 628.0))
		var x := cos(a) * r
		var z := sin(a) * r
		if clump.get_noise_2d(x, z) < -0.18 or tg.road_lookup(x, z).x > 0.0:
			continue
		var pick := rng.randf() * total
		var k := 0 if pick < share[0] else (1 if pick < share[0] + share[1] else 2)
		var s := rng.randf_range(1.0, 1.9)
		(spots[k] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, tg.height(x, z) - 0.3, z)))
	for k in 3:
		var xfs: Array = spots[k]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _lump(fam[k] == "fpine")
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var c: Array = (TREE_OVERRIDES.get(Net.map_idx, {}) as Dictionary).get(fam[k], TREES[fam[k]])
		var mat := StandardMaterial3D.new()
		mat.albedo_color = (Color(c[0]) as Color).lerp(Color(c[1]), 0.6)
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


## A cheap far-off tree (a few dozen triangles), shaded darker underneath.
static func _lump(conifer: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var tiers: Array = [[1.0, 2.6, 5.2], [3.4, 1.9, 7.4], [5.4, 1.2, 9.4]]
	var rings: Array = [[1.4, 1.2], [2.8, 2.9], [4.6, 2.7], [6.0, 1.5], [6.6, 0.05]]
	var tris: Array = []
	if conifer:
		for t: Array in tiers:
			for i in sides:
				var a0 := TAU * i / sides
				var a1 := TAU * (i + 1) / sides
				tris.append([Vector3(cos(a0) * t[1], t[0], sin(a0) * t[1]), Vector3(0, t[2], 0), Vector3(cos(a1) * t[1], t[0], sin(a1) * t[1])])
	else:
		for k in rings.size() - 1:
			for i in sides:
				var p: Array = []
				for q: Vector2i in [Vector2i(k, i), Vector2i(k + 1, i), Vector2i(k + 1, i + 1), Vector2i(k, i + 1)]:
					var a := TAU * (q.y + 0.5 * (q.x % 2)) / sides
					var bump := 1.0 + 0.22 * sin(q.x * 3.7 + (q.y % sides) * 5.1)
					p.append(Vector3(cos(a) * rings[q.x][1] * bump, rings[q.x][0], sin(a) * rings[q.x][1] * bump))
				tris.append([p[0], p[1], p[2]])
				tris.append([p[0], p[2], p[3]])
	for t: Array in tris:
		for v: Vector3 in t:
			st.set_color(Color.WHITE * clampf(0.45 + v.y * 0.09, 0.45, 1.1))
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _ring(mesh: ArrayMesh, cell: float, radius: float, inner: float, common: Dictionary, extra: Dictionary) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/flora_ring.gdshader")
	for key: String in common:
		mat.set_shader_parameter(key, common[key])
	for key: String in extra:
		mat.set_shader_parameter(key, extra[key])
	mat.set_shader_parameter("cell", cell)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("inner", inner)
	var offs: Array[Vector2] = []
	var cr := int(ceil(radius / cell))
	var rmin := maxf(inner * 0.65 - cell, 0.0) / cell
	for j in range(-cr, cr + 1):
		for i in range(-cr, cr + 1):
			var d := sqrt(float(i * i + j * j))
			if d * cell <= radius and d >= rmin:
				offs.append(Vector2(i, j))
	# shuffled, so lowering the density just shows the first part of the list
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + offs.size()
	for i in range(offs.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp := offs[i]
		offs[i] = offs[j]
		offs[j] = tmp
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = offs.size()
	var buf := PackedFloat32Array()
	buf.resize(offs.size() * 16)
	for i in offs.size():
		var b := i * 16
		buf[b] = 1.0
		buf[b + 5] = 1.0
		buf[b + 10] = 1.0
		buf[b + 12] = offs[i].x
		buf[b + 13] = offs[i].y
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-700, -80, -700), Vector3(1400, 300, 1400))  # the shader moves the instances
	mmi.layers = Reflection.LAYER_GRASS
	add_child(mmi)
	_mats.append(mat)
	_mmis.append(mmi)
	_radius.append(radius)


func set_density(d: float) -> void:
	for m in _mmis:
		m.multimesh.visible_instance_count = int(m.multimesh.instance_count * clampf(d, 0.0, 1.0))
		m.visible = d > 0.01


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var car: Node3D = world.get("_local_car")
	var push := car.global_position if car != null and is_instance_valid(car) else Vector3(0, -1000, 0)
	for i in _mats.size():
		# lean the ring ahead of the camera: that is where the blades are seen
		_mats[i].set_shader_parameter("center", cam.global_position + fwd * _radius[i] * 0.34)
		_mats[i].set_shader_parameter("push_pos", push)


# ------------------------------------------------------------------ meshes (UV.y = height factor, A = petal)
static func _blade(st: SurfaceTool, base: Vector3, dir: Vector3, h: float, w: float, lean: float, segs: int) -> void:
	var side := Vector3(-dir.z, 0, dir.x) * w * 0.5
	var pts: Array = []
	for s in segs + 1:
		var t := float(s) / segs
		var p := base + dir * lean * t * t + Vector3(0, h * t * (1.0 - 0.18 * t), 0)
		var half := side * (1.0 - t * 0.92)
		pts.append([p - half, p + half, t])
	for s in segs:
		var a: Array = pts[s]
		var b: Array = pts[s + 1]
		for v: Array in [[a[0], a[2]], [b[0], b[2]], [a[1], a[2]], [a[1], a[2]], [b[0], b[2]], [b[1], b[2]]]:
			st.set_color(Color(1, 1, 1, 0))
			st.set_uv(Vector2(0, v[1]))
			st.set_normal(dir)
			st.add_vertex(v[0])


static func _tuft(rng: RandomNumberGenerator, blades: int, segs: int, h: float, w: float, spread: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var a := TAU * i / blades + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var base := dir * rng.randf_range(0.02, spread * 0.7)
		_blade(st, base, dir, h * rng.randf_range(0.55, 1.15), w * rng.randf_range(0.8, 1.2), h * rng.randf_range(0.12, 0.55), segs)
	return st.commit()


static func _petal_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, shade: Array, t: float) -> void:
	var v := [a, b, c]
	for i in 3:
		st.set_color(Color(shade[i], shade[i], shade[i], 1.0))
		st.set_uv(Vector2(0, t))
		st.set_normal(Vector3.UP)
		st.add_vertex(v[i])


static func _bloom(rng: RandomNumberGenerator, h: float, petals: int, size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU * k / 5.0 + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a), 0, sin(a))
		var base := dir * rng.randf_range(0.0, 0.22)
		var sh := h * rng.randf_range(0.65, 1.15)
		var lean := rng.randf_range(0.03, 0.14)
		_blade(st, base, dir, sh, 0.018, lean, 2)
		_blade(st, base, dir.rotated(Vector3.UP, 1.9), sh * 0.45, 0.06, 0.16, 1)
		var top := base + dir * lean + Vector3(0, sh * 0.82, 0)
		var t := clampf(sh / maxf(h, 0.01), 0.0, 1.0)
		for p in petals:
			var a0 := TAU * p / petals
			var a1 := TAU * (p + 0.82) / petals
			var am := (a0 + a1) * 0.5
			var r0 := Vector3(cos(a0), 0.35, sin(a0)) * size * 0.78
			var r1 := Vector3(cos(a1), 0.35, sin(a1)) * size * 0.78
			var tip := Vector3(cos(am), 0.42, sin(am)) * size * 1.25
			_petal_tri(st, top, top + r0, top + tip, [0.55, 1.0, 1.1], t)
			_petal_tri(st, top, top + tip, top + r1, [0.55, 1.1, 1.0], t)
	return st.commit()


## Dandelion clocks: thin stems with a little faceted white ball.
static func _puff(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := TAU * k / 3.0 + rng.randf()
		var dir := Vector3(cos(a), 0, sin(a))
		var sh := rng.randf_range(0.45, 0.8)
		_blade(st, dir * 0.12, dir, sh, 0.014, 0.08, 2)
		var c := dir * 0.2 + Vector3(0, sh * 0.82, 0)
		for n in 26:
			var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			var side := v.cross(Vector3(0.3, 1.0, 0.1)).normalized() * 0.014
			_petal_tri(st, c, c + v * 0.085 + side, c + v * 0.085 - side, [0.75, 1.1, 1.1], 1.0)
	return st.commit()
