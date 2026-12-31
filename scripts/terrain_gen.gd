extends RefCounted
## Pure terrain data: heights, road, surfaces, mesh arrays, minimap and masks.
## Nothing here touches the scene tree, so a whole map can be generated on a background thread while
## the menu is up, and it is cached on disk so the same map + seed loads instantly the next time.

const Maps := preload("res://scripts/maps.gd")

const HALF := 640.0
const CELLS := 400
const N := CELLS + 1
const STEP := HALF * 2.0 / CELLS
const K := 8  # checkpoints per lap (Net.CP_COUNT)
const CHUNKS := 10
const RRES := 4.0
const ROAD_HALF := 8.5  # metres from the centre line that are fully road
const ROAD_BLEND := 22.0  # metres over which the shoulder melts into the hills
const MAP_PX := 256
const DEPTH_PX := 384
const VERSION := 5  # bump whenever the output changes: old cache files are then ignored
const KEEP_FILES := 6

var map_idx := 0
var world_seed := 0
var map: Dictionary
var water_level := -9999.0
var lake := Vector3.ZERO
var cp_pos: Array = []
var spline: Array = []
var road_w := PackedFloat32Array()
var road_h := PackedFloat32Array()
var rn := 0
var grid := PackedFloat32Array()
var sid := PackedByteArray()
var chunks: Array = []  # per chunk: [verts, normals, colors, uv, uv2, ao]
var minimap_rgb := PackedByteArray()
var depth_rf := PackedByteArray()
var mask_rgba := PackedByteArray()

var _noise := FastNoiseLite.new()
var _zone := FastNoiseLite.new()
var _dn := FastNoiseLite.new()
var _road_ready := false
var _amp := 0.0
var _ridge := 0.0
var _ter := 0.0
var _rule := 0
var _rows: Array = []


func setup(idx: int, seed_value: int) -> void:
	map_idx = clampi(idx, 0, Maps.MAPS.size() - 1)
	world_seed = seed_value
	map = Maps.get_map(map_idx).duplicate(true)
	water_level = float(map["water"])
	_amp = float(map["amp"])
	_ridge = float(map["ridge"])
	_ter = float(map["terrace"])
	_rule = int(map["rule"])
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = float(map["freq"]) * 0.62
	_noise.fractal_octaves = mini(int(map["oct"]), 3)
	_noise.fractal_gain = 0.42
	_zone.seed = seed_value + 17
	_zone.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_zone.frequency = 0.011
	_zone.fractal_octaves = 2
	_dn.seed = seed_value + 31
	_dn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_dn.frequency = 0.07


# ------------------------------------------------------------------ queries
## Terrain height WITHOUT the graded race road (smooth rolling hills).
func base_height(x: float, z: float) -> float:
	var n := _noise.get_noise_2d(x, z)
	var d := sqrt(x * x + z * z)
	var flat := smoothstep(30.0, 150.0, d)
	var h := (n * _amp + (sqrt(n * n + 0.03) - 0.173) * _ridge) * flat
	if _ter > 0.0:
		var t := h / _ter
		var f := floorf(t)
		h = (f + smoothstep(0.30, 0.70, t - f)) * _ter
	h += _dn.get_noise_2d(x, z) * 0.10 * flat
	var rim := smoothstep(HALF * 0.74, HALF * 0.97, d)
	h += rim * rim * 90.0
	if lake.z > 0.0:
		var ld := sqrt((x - lake.x) * (x - lake.x) + (z - lake.y) * (z - lake.y))
		if ld < lake.z * 1.45:
			h = lerpf(h, water_level - 3.2, 1.0 - smoothstep(lake.z * 0.72, lake.z * 1.45, ld))
	return h


## Height of the drawn ground (same triangles as the mesh and the collider).
func height(x: float, z: float) -> float:
	if grid.is_empty():
		return _analytic(x, z)
	var fx := clampf((x + HALF) / STEP, 0.0, CELLS - 0.0001)
	var fz := clampf((z + HALF) / STEP, 0.0, CELLS - 0.0001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := j * N + i
	if tx + tz <= 1.0:
		var h0 := grid[a]
		return h0 + (grid[a + 1] - h0) * tx + (grid[a + N] - h0) * tz
	var h1 := grid[a + N + 1]
	return h1 + (grid[a + N] - h1) * (1.0 - tx) + (grid[a + 1] - h1) * (1.0 - tz)


func normal_y(x: float, z: float) -> float:
	var hx := height(x + 2.0, z) - height(x - 2.0, z)
	var hz := height(x, z + 2.0) - height(x, z - 2.0)
	return 4.0 / sqrt(hx * hx + 16.0 + hz * hz)


func road_lookup(x: float, z: float) -> Vector2:
	var fx := (x + HALF) / RRES
	var fz := (z + HALF) / RRES
	if fx < 0.0 or fz < 0.0 or fx >= rn - 1 or fz >= rn - 1:
		return Vector2.ZERO
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := j * rn + i
	var w00 := road_w[a]
	var w10 := road_w[a + 1]
	var w01 := road_w[a + rn]
	var w11 := road_w[a + rn + 1]
	var w := lerpf(lerpf(w00, w10, tx), lerpf(w01, w11, tx), tz)
	if w <= 0.0005:
		return Vector2.ZERO
	# weight the heights by their road weights so empty neighbour cells do not drag the road down
	var k00 := w00 * (1.0 - tx) * (1.0 - tz)
	var k10 := w10 * tx * (1.0 - tz)
	var k01 := w01 * (1.0 - tx) * tz
	var k11 := w11 * tx * tz
	var ks := k00 + k10 + k01 + k11
	var h := road_h[a] * k00 + road_h[a + 1] * k10 + road_h[a + rn] * k01 + road_h[a + rn + 1] * k11
	return Vector2(w, h / maxf(ks, 0.00001))


func _analytic(x: float, z: float) -> float:
	var h := base_height(x, z)
	if _road_ready:
		var rw := road_lookup(x, z)
		if rw.x > 0.0:
			h = lerpf(h, rw.y, rw.x)
	return h


## Which surface is at this spot (decides colour and grip).
func surface_from(x: float, z: float, h: float, ny: float) -> int:
	if _road_ready and road_lookup(x, z).x > 0.5:
		return [Maps.DIRT, Maps.HARDPACK, Maps.GRAVEL, Maps.DIRT][_rule]
	var d := sqrt(x * x + z * z)
	var zv := _zone.get_noise_2d(x, z)
	var steep := ny < 0.80
	match _rule:
		0:  # Highlands
			if d < 40.0:
				return Maps.GRASS
			if steep:
				return Maps.ROCK
			if h > 26.0:
				return Maps.SNOW
			if h > 16.0:
				return Maps.ROCK
			if h < water_level + 2.2 or (zv > 0.30 and h < 8.0):
				return Maps.MUD
			return Maps.GRASS
		1:  # Dunes
			if d < 40.0:
				return Maps.SAND
			if steep and ny < 0.7:
				return Maps.ROCK
			if zv < -0.28:
				return Maps.HARDPACK
			if h < -5.0 and zv > 0.1:
				return Maps.GRAVEL
			return Maps.SAND
		2:  # Snow Peaks
			if d < 40.0:
				return Maps.SNOW
			if steep:
				return Maps.ROCK
			if h < -3.5:
				return Maps.ICE
			if zv > 0.4 and h < 8.0:
				return Maps.MUD
			return Maps.SNOW
		_:  # Badlands
			if d < 40.0:
				return Maps.DIRT
			if ny < 0.75:
				return Maps.ROCK
			if h < 2.5 and zv > -0.2:
				return Maps.GRAVEL
			if zv < -0.5:
				return Maps.SAND
			return Maps.DIRT


func surf_color(id: int) -> Color:
	var pal: Dictionary = map["pal"]
	return pal[id] if pal.has(id) else Color(0.5, 0.5, 0.5)


# ------------------------------------------------------------------ generation
func generate() -> void:
	_plan_gates()
	_plan_lake()
	_build_road()
	var rows: Array = []
	rows.resize(N)
	_rows = rows
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_height_row, N))
	var g := PackedFloat32Array()
	for j in N:
		g.append_array(_rows[j])
	grid = g
	var srows: Array = []
	srows.resize(N)
	_rows = srows
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_surface_row, N))
	_assemble()
	_build_maps()
	_rows = []


func _height_row(j: int) -> void:
	var row := PackedFloat32Array()
	row.resize(N)
	var z := -HALF + j * STEP
	for i in N:
		var x := -HALF + i * STEP
		var h := base_height(x, z)
		var rw := road_lookup(x, z)
		if rw.x > 0.0:
			h = lerpf(h, rw.y, rw.x)
		row[i] = h
	_rows[j] = row


## One row of per-vertex data: surface id, normal, colour, material masks and baked ambient occlusion.
func _surface_row(j: int) -> void:
	var ids := PackedByteArray()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ao := PackedFloat32Array()
	var verts := PackedVector3Array()
	ids.resize(N)
	nrm.resize(N)
	col.resize(N)
	uv.resize(N)
	uv2.resize(N)
	ao.resize(N)
	verts.resize(N)
	var z := -HALF + j * STEP
	var jm := maxi(j - 1, 0) * N
	var jp := mini(j + 1, N - 1) * N
	var row := j * N
	var j3m := maxi(j - 3, 0) * N
	var j3p := mini(j + 3, N - 1) * N
	var j7m := maxi(j - 7, 0) * N
	var j7p := mini(j + 7, N - 1) * N
	for i in N:
		var x := -HALF + i * STEP
		var h := grid[row + i]
		var n := Vector3(
			grid[row + maxi(i - 1, 0)] - grid[row + mini(i + 1, N - 1)], 2.0 * STEP, grid[jm + i] - grid[jp + i]
		).normalized()
		var s := surface_from(x, z, h, n.y)
		var c := surf_color(s)
		c.a = road_lookup(x, z).x
		var i3m := maxi(i - 3, 0)
		var i3p := mini(i + 3, N - 1)
		var i7m := maxi(i - 7, 0)
		var i7p := mini(i + 7, N - 1)
		var occ := (
			(
				maxf(0.0, grid[row + i3m] - h)
				+ maxf(0.0, grid[row + i3p] - h)
				+ maxf(0.0, grid[j3m + i] - h)
				+ maxf(0.0, grid[j3p + i] - h)
			) / (3.0 * STEP)
			+ (
				maxf(0.0, grid[j7m + i7m] - h)
				+ maxf(0.0, grid[j7m + i7p] - h)
				+ maxf(0.0, grid[j7p + i7m] - h)
				+ maxf(0.0, grid[j7p + i7p] - h)
			) / (7.0 * STEP)
		)
		ids[i] = s
		nrm[i] = n
		col[i] = c
		uv[i] = Vector2(1.0 if s == Maps.ICE else 0.0, 1.0 if s == Maps.SNOW else 0.0)
		uv2[i] = Vector2(1.0 if s == Maps.MUD else 0.0, 1.0 if s == Maps.SAND else (0.5 if s == Maps.GRAVEL else 0.0))
		ao[i] = clampf(1.0 - occ * 0.55, 0.45, 1.0)
		verts[i] = Vector3(x, h, z)
	_rows[j] = [ids, nrm, col, uv, uv2, ao, verts]


func _assemble() -> void:
	var ids := PackedByteArray()
	for j in N:
		ids.append_array(_rows[j][0])
	sid = ids
	chunks = []
	var per := CELLS / CHUNKS
	for cj in CHUNKS:
		for ci in CHUNKS:
			var cv := PackedVector3Array()
			var cn := PackedVector3Array()
			var cc := PackedColorArray()
			var cu := PackedVector2Array()
			var cu2 := PackedVector2Array()
			var cao := PackedFloat32Array()
			var a := ci * per
			var b := a + per + 1
			for j in range(cj * per, cj * per + per + 1):
				var r: Array = _rows[j]
				cn.append_array((r[1] as PackedVector3Array).slice(a, b))
				cc.append_array((r[2] as PackedColorArray).slice(a, b))
				cu.append_array((r[3] as PackedVector2Array).slice(a, b))
				cu2.append_array((r[4] as PackedVector2Array).slice(a, b))
				cao.append_array((r[5] as PackedFloat32Array).slice(a, b))
				cv.append_array((r[6] as PackedVector3Array).slice(a, b))
			chunks.append([cv, cn, cc, cu, cu2, cao])


## Minimap picture, water-depth field and the vegetation mask, all sampled from the finished grid.
func _build_maps() -> void:
	var light := Vector3(-0.5, 0.8, -0.3).normalized()
	var rgb := PackedByteArray()
	rgb.resize(MAP_PX * MAP_PX * 3)
	var k := 0
	for j in MAP_PX:
		var z := (float(j) / (MAP_PX - 1) * 2.0 - 1.0) * HALF
		var gj := int(round((z + HALF) / STEP))
		for i in MAP_PX:
			var x := (float(i) / (MAP_PX - 1) * 2.0 - 1.0) * HALF
			var gi := int(round((x + HALF) / STEP))
			var a := gj * N + gi
			var h := grid[a]
			var nrm := Vector3(
				grid[gj * N + maxi(gi - 1, 0)] - grid[gj * N + mini(gi + 1, CELLS)],
				2.0 * STEP,
				grid[maxi(gj - 1, 0) * N + gi] - grid[mini(gj + 1, CELLS) * N + gi]
			).normalized()
			var c := surf_color(sid[a])
			if h < water_level:
				c = Color(0.20, 0.45, 0.66)
			elif road_lookup(x, z).x > 0.5:
				c = Color(0.86, 0.73, 0.50)
			var shade := clampf(0.55 + 0.7 * nrm.dot(light), 0.35, 1.15)
			c = Color(c.r * shade, c.g * shade, c.b * shade)
			c = c.lerp(Color(0.08, 0.09, 0.11), smoothstep(HALF * 0.78, HALF, sqrt(x * x + z * z)))
			rgb[k] = c.r8
			rgb[k + 1] = c.g8
			rgb[k + 2] = c.b8
			k += 3
	minimap_rgb = rgb
	if water_level > -100.0:
		var dep := PackedFloat32Array()
		dep.resize(DEPTH_PX * DEPTH_PX)
		for j in DEPTH_PX:
			var z := (float(j) + 0.5) / DEPTH_PX * HALF * 2.0 - HALF
			for i in DEPTH_PX:
				dep[j * DEPTH_PX + i] = water_level - height((float(i) + 0.5) / DEPTH_PX * HALF * 2.0 - HALF, z)
		depth_rf = dep.to_byte_array()
	# vegetation mask, one texel per grid vertex: R = grass grows here, G = road, B = flower meadows
	var ok: Array = map["grass_ok"]
	var mask := PackedByteArray()
	mask.resize(N * N * 4)
	var meadow := FastNoiseLite.new()
	meadow.seed = world_seed + 71
	meadow.frequency = 0.018
	meadow.fractal_octaves = 2
	for j in N:
		var z := -HALF + j * STEP
		for i in N:
			var x := -HALF + i * STEP
			var a := j * N + i
			var h := grid[a]
			var road := road_lookup(x, z).x
			var grows := 0
			if ok.has(int(sid[a])) and h > water_level + 0.4 and road < 0.45:
				grows = int(255.0 * clampf(1.0 - road * 2.2, 0.0, 1.0))
			mask[a * 4] = grows
			mask[a * 4 + 1] = int(road * 255.0)
			mask[a * 4 + 2] = int(clampf(meadow.get_noise_2d(x, z) * 2.4 - 0.15, 0.0, 1.0) * 255.0)
			mask[a * 4 + 3] = 255
	mask_rgba = mask


func _plan_gates() -> void:
	# Gates sit on a wide, irregular loop: 280-520 m between neighbours.
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 555
	var a0 := rng.randf() * TAU
	cp_pos = []
	for k in K:
		var pos := Vector3.ZERO
		for _try in 60:
			var a := a0 + k * TAU / K + rng.randf_range(-0.16, 0.16)
			var r := HALF * rng.randf_range(0.36, 0.66)
			var x := cos(a) * r
			var z := sin(a) * r
			pos = Vector3(x, base_height(x, z), z)
			if _valid_spot(x, z) and _gate_flat(x, z):
				break
		cp_pos.append(pos)


func _valid_spot(x: float, z: float) -> bool:
	var h := base_height(x, z)
	if h < water_level + 1.0:
		return false
	return absf(base_height(x + 4.0, z) - h) + absf(base_height(x, z + 4.0) - h) < 7.5


func _gate_flat(x: float, z: float) -> bool:
	var h := base_height(x, z)
	for o: Vector2 in [Vector2(8, 0), Vector2(-8, 0), Vector2(0, 8), Vector2(0, -8), Vector2(5.7, 5.7), Vector2(-5.7, 5.7)]:
		var hh := base_height(x + o.x, z + o.y)
		if absf(hh - h) > 4.5 or hh < water_level + 0.8:
			return false
	return true


## Maps with open water (or lava) get a lake beside the second road stretch.
func _plan_lake() -> void:
	lake = Vector3.ZERO
	if water_level < -100.0:
		return
	var a: Vector3 = cp_pos[1]
	var b: Vector3 = cp_pos[2]
	var mid := (a + b) * 0.5
	var inward := -Vector2(mid.x, mid.z).normalized()
	var c := Vector2(mid.x, mid.z) + inward * 82.0
	lake = Vector3(c.x, c.y, 50.0)


static func _cr(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _build_road() -> void:
	var seg_n := 56
	var pts := PackedVector2Array()
	spline = []
	for k in K:
		var a: Vector3 = cp_pos[(k - 1 + K) % K]
		var b: Vector3 = cp_pos[k]
		var c: Vector3 = cp_pos[(k + 1) % K]
		var e: Vector3 = cp_pos[(k + 2) % K]
		var sp := PackedVector2Array()
		for i in seg_n:
			sp.append(_cr(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), Vector2(e.x, e.z), float(i) / float(seg_n)))
		sp.append(Vector2(c.x, c.z))
		spline.append(sp)
		pts.append_array(sp.slice(0, seg_n))
	var m := pts.size()
	var hh := PackedFloat32Array()
	hh.resize(m)
	for i in m:
		hh[i] = base_height(pts[i].x, pts[i].y)
	# low-pass the profile along the road (a long gentle grade instead of every little hill), three passes
	for _pass in 3:
		var tmp := hh.duplicate()
		for i in m:
			var acc := 0.0
			for o in range(-6, 7):
				acc += hh[posmod(i + o, m)]
			tmp[i] = acc / 13.0
		hh = tmp
	for i in m:
		hh[i] = maxf(hh[i], water_level + 1.4)
	rn = int(HALF * 2.0 / RRES) + 1
	road_w.resize(rn * rn)
	road_h.resize(rn * rn)
	road_w.fill(0.0)
	road_h.fill(0.0)
	var best := PackedFloat32Array()
	best.resize(rn * rn)
	best.fill(1e9)
	var reach := ROAD_HALF + ROAD_BLEND
	var cr := int(ceil(reach / RRES))
	for i in m:
		var q := pts[i]
		var ci := int(round((q.x + HALF) / RRES))
		var cj := int(round((q.y + HALF) / RRES))
		for j in range(maxi(cj - cr, 0), mini(cj + cr, rn - 1) + 1):
			var gz := -HALF + j * RRES
			var dz := gz - q.y
			for ii in range(maxi(ci - cr, 0), mini(ci + cr, rn - 1) + 1):
				var dx := -HALF + ii * RRES - q.x
				var d := sqrt(dx * dx + dz * dz)
				var idx := j * rn + ii
				if d < best[idx] and d < reach:
					best[idx] = d
					road_w[idx] = 1.0 - smoothstep(ROAD_HALF, reach, d)
					road_h[idx] = hh[i]
	_road_ready = true


# ------------------------------------------------------------------ cache
const _FIELDS := ["lake", "cp_pos", "spline", "road_w", "road_h", "rn", "grid", "sid", "chunks", "minimap_rgb", "depth_rf", "mask_rgba"]

static var _jobs: Dictionary = {}  # key -> Thread that is generating it
static var _ready_data: Dictionary = {}  # key -> generator (the most recent few)
static var _mutex := Mutex.new()


static func _key(idx: int, seed_value: int) -> String:
	return "%d_%d_%d_%d" % [VERSION, idx, seed_value, hash(str(Maps.get_map(idx)))]


static func _path(key: String) -> String:
	return "user://cache/terrain_%s.bin" % key


## Start making a map in the background (safe to call often; does nothing if it is already there).
static func prebuild(idx: int, seed_value: int) -> void:
	var key := _key(idx, seed_value)
	_reap()
	if _ready_data.has(key) or _jobs.has(key) or not _jobs.is_empty():
		return
	var t := Thread.new()
	_jobs[key] = t
	t.start(_produce.bind(idx, seed_value, key))


static func busy() -> bool:
	for t: Thread in _jobs.values():
		if t.is_alive():
			return true
	return false


## The finished terrain for a map, waiting for (or doing) the work as needed.
static func obtain(idx: int, seed_value: int) -> RefCounted:
	var key := _key(idx, seed_value)
	if _jobs.has(key):
		(_jobs[key] as Thread).wait_to_finish()
		_jobs.erase(key)
	_reap()
	_mutex.lock()
	var have: RefCounted = _ready_data.get(key)
	_mutex.unlock()
	if have != null:
		return have
	return _produce(idx, seed_value, key)


## Join any finished background threads (and all of them at shutdown).
static func _reap(all: bool = false) -> void:
	for key: String in _jobs.keys():
		var t: Thread = _jobs[key]
		if all or not t.is_alive():
			t.wait_to_finish()
			_jobs.erase(key)


## Once the meshes are on the GPU the vertex arrays are dead weight: drop them (the disk cache brings them back).
static func release(gen: RefCounted) -> void:
	_mutex.lock()
	for key: String in _ready_data.keys():
		if _ready_data[key] == gen:
			_ready_data.erase(key)
	_mutex.unlock()
	gen.chunks = []
	gen.depth_rf = PackedByteArray()


static func shutdown() -> void:
	_reap(true)
	_ready_data.clear()


static func _produce(idx: int, seed_value: int, key: String) -> RefCounted:
	var gen: RefCounted = load("res://scripts/terrain_gen.gd").new()
	gen.setup(idx, seed_value)
	if not gen.load_from(_path(key)):
		gen.generate()
		gen.save_to(_path(key))
	_mutex.lock()
	while _ready_data.size() >= 2:
		_ready_data.erase(_ready_data.keys()[0])
	_ready_data[key] = gen
	_mutex.unlock()
	return gen


func load_from(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 1024:
		return false
	var data: Variant = f.get_var()
	if not (data is Dictionary) or not (data as Dictionary).has_all(_FIELDS):
		return false
	for k: String in _FIELDS:
		set(k, data[k])
	_road_ready = true
	return chunks.size() == CHUNKS * CHUNKS and grid.size() == N * N


func save_to(path: String) -> void:
	DirAccess.make_dir_recursive_absolute("user://cache")
	var data := {}
	for k: String in _FIELDS:
		data[k] = get(k)
	# write beside, then rename, so a half-written file is never read
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(data)
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)
	_prune()


## Keep only the newest few maps on disk.
static func _prune() -> void:
	var dir := DirAccess.open("user://cache")
	if dir == null:
		return
	var files: Array = []
	for name in dir.get_files():
		if name.begins_with("terrain_"):
			files.append([FileAccess.get_modified_time("user://cache/" + name), name])
	files.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in range(KEEP_FILES, files.size()):
		dir.remove(files[i][1])
