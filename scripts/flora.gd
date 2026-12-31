extends Node3D
## Meadows: camera-following rings of grass and flowers drawn entirely on the GPU (shaders/flora_ring.gdshader).

const TerrainGen := preload("res://scripts/terrain_gen.gd")
const Assets := preload("res://scripts/assets.gd")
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
var _layers: Array = []          # one per ring: {mat, mm, tile, radius, inner, nodes: {coord: node}, pool}
var _tg: RefCounted
var _mask: PackedByteArray
var _last := Vector3(1e9, 0, 1e9)
var _density := 1.0
var _span: Dictionary = {}       # tile -> Vector2(min, max) ground height, or (1, -1) when nothing grows there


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
	_tg = tg
	_mask = mask_tex.get_image().get_data()
	var himg := Image.create_from_data(TerrainGen.N, TerrainGen.N, false, Image.FORMAT_RF, tg.grid.to_byte_array())
	var height_tex := ImageTexture.create_from_image(himg)
	var look: Dictionary = LOOK[Net.map_idx]
	var cols := colors(Net.map_idx)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var q := Settings.quality()
	var reach: float = [0.62, 0.78, 1.0, 1.15][q]
	var bloom_reach: float = [0.5, 0.65, 0.9, 1.1][q]
	var segs := 2 if q <= 1 else 3
	_density = [0.45, 0.75, 1.0, 1.0][q]
	var common := {"heightmap": height_tex, "maskmap": mask_tex, "world_half": TerrainGen.HALF, "grid_n": float(TerrainGen.N),
		"col_lo": cols[0], "col_hi": cols[1], "col_tip": cols[2]}
	# dense blades close to the camera, broader tufts out to the middle distance
	_ring(_tuft(rng, 9, segs, 0.62, 0.042 if q > 1 else 0.05, 0.30), 0.55, 40.0 * reach, 0.0, common, {})
	_ring(_tuft(rng, 7, 2, 0.74, 0.11, 0.62), 1.6, 110.0 * reach, 40.0 * reach, common, {})
	var k := 0
	for f: Array in look["flowers"]:
		var tall: bool = f[1] == "tall"
		var mesh := _puff(rng) if f[1] == "puff" else _bloom(rng, 0.82 if tall else 0.42, 5 if tall else 6, 0.075 if tall else 0.065)
		_ring(mesh, 0.85 if tall else 0.7, 56.0 * bloom_reach, 0.0, common,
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
	for n in int(6400.0 * minf(total * 2.0, 1.0)):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(522.0 * 522.0, 628.0 * 628.0))
		var x := cos(a) * r
		var z := sin(a) * r
		if clump.get_noise_2d(x, z) < -0.18 or tg.road_lookup(x, z).x > 0.0:
			continue
		var pick := rng.randf() * total
		var k := 0 if pick < share[0] else (1 if pick < share[0] + share[1] else 2)
		var s := rng.randf_range(1.2, 2.1)
		(spots[k] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, tg.height(x, z) - 0.3, z)))
	for k in 3:
		var xfs: Array = spots[k]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Assets.meshes(["flora_pine_lod", "flora_leafy_lod", "flora_cherry_lod"][k])[0]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = tree_material(Net.map_idx, fam[k])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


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
	# one tile of cells, shared by every tile node of this ring; position comes from the node
	var per := maxi(int(round(14.0 / cell)), 8)
	var offs: Array[Vector2] = []
	for j in per:
		for i in per:
			offs.append(Vector2(i, j))
	# shuffled, so a lower density is simply the first part of the list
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
	mm.visible_instance_count = int(offs.size() * _density)
	_layers.append({"mat": mat, "mm": mm, "tile": per * cell, "radius": radius, "inner": inner, "nodes": {}, "pool": []})


## Ground height range of a tile, or (1, -1) when the mask says nothing grows there.
func _tile_span(tile: float, at: Vector2i) -> Vector2:
	var key := Vector3i(at.x, at.y, int(tile * 10.0))
	if not _span.has(key):
		var lo := 1e9
		var hi := -1e9
		var grows := false
		var n: int = TerrainGen.N
		var steps := maxi(int(ceil(tile / TerrainGen.STEP)), 1)
		for j in steps + 1:
			for i in steps + 1:
				var x := (at.x + float(i) / steps) * tile
				var z := (at.y + float(j) / steps) * tile
				var gi := clampi(int(round((x + TerrainGen.HALF) / TerrainGen.STEP)), 0, n - 1)
				var gj := clampi(int(round((z + TerrainGen.HALF) / TerrainGen.STEP)), 0, n - 1)
				grows = grows or _mask[(gj * n + gi) * 4] > 0
				var h: float = _tg.grid[gj * n + gi]
				lo = minf(lo, h)
				hi = maxf(hi, h)
		_span[key] = Vector2(lo, hi) if grows else Vector2(1.0, -1.0)
	return _span[key]


## Keep exactly the tiles that can show blades around the camera. Tiles are only added or dropped where every
## blade in them is already faded to nothing, so the change is never visible.
func _retile(at: Vector3) -> void:
	var p := Vector2(at.x, at.z)
	for l: Dictionary in _layers:
		var tile: float = l["tile"]
		var reach: float = l["radius"] + 8.0
		var hole: float = float(l["inner"]) * 0.74 - 8.0
		var want: Dictionary = {}
		for j in range(floori((p.y - reach) / tile), floori((p.y + reach) / tile) + 1):
			for i in range(floori((p.x - reach) / tile), floori((p.x + reach) / tile) + 1):
				var lo := Vector2(i, j) * tile
				var hi := lo + Vector2(tile, tile)
				if p.distance_to(p.clamp(lo, hi)) > reach:
					continue
				var far_corner := Vector2(maxf(absf(p.x - lo.x), absf(p.x - hi.x)), maxf(absf(p.y - lo.y), absf(p.y - hi.y)))
				if hole > 0.0 and far_corner.length() < hole:
					continue
				var span := _tile_span(tile, Vector2i(i, j))
				if span.x <= span.y:
					want[Vector2i(i, j)] = span
		var nodes: Dictionary = l["nodes"]
		var pool: Array = l["pool"]
		for c: Vector2i in nodes.keys():
			if not want.has(c):
				(nodes[c] as Node3D).visible = false
				pool.append(nodes[c])
				nodes.erase(c)
		for c: Vector2i in want:
			if nodes.has(c):
				continue
			var mmi: MultiMeshInstance3D = pool.pop_back() if not pool.is_empty() else null
			if mmi == null:
				mmi = MultiMeshInstance3D.new()
				mmi.multimesh = l["mm"]
				mmi.material_override = l["mat"]
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.layers = Reflection.LAYER_GRASS
				add_child(mmi)
			var span: Vector2 = want[c]
			mmi.position = Vector3(c.x * tile, 0, c.y * tile)
			mmi.custom_aabb = AABB(Vector3(-1.0, span.x - 1.0, -1.0), Vector3(tile + 2.0, span.y - span.x + 3.5, tile + 2.0))
			mmi.visible = true
			nodes[c] = mmi


func set_density(d: float) -> void:
	visible = d > 0.01


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	if Vector2(at.x - _last.x, at.z - _last.z).length() > 3.0:
		_last = at
		_retile(at)
	var car: Node3D = world.get("_local_car")
	var push := car.global_position if car != null and is_instance_valid(car) else Vector3(0, -1000, 0)
	for l: Dictionary in _layers:
		var mat: ShaderMaterial = l["mat"]
		mat.set_shader_parameter("cam_pos", at)
		mat.set_shader_parameter("push_pos", push)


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
	for k in 4:
		var a := TAU * k / 4.0 + rng.randf_range(-0.4, 0.4)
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
