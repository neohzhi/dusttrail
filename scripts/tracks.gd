extends Node3D
## Tyre tracks: a ring buffer of flat, treaded quads stamped behind the two rear wheels on soft ground.
## One MultiMesh per truck (a single draw call). Purely visual, local to this PC, no collision.

const MAXN := 130            # stamps kept per wheel
const LIFE := 18.0          # seconds until a stamp has faded away
const STEP := 0.7           # metres of travel between stamps

# surface id -> [colour, alpha]; missing = no tracks (rock)
const STYLE := {
	0: [Color(0.03, 0.08, 0.02), 0.30],   # grass: flattened, darker
	1: [Color(0.05, 0.035, 0.02), 0.80],  # mud
	2: [Color(0.85, 0.93, 1.0), 0.22],    # ice scratches
	3: [Color(0.32, 0.22, 0.11), 0.62],   # sand
	5: [Color(0.42, 0.50, 0.64), 0.70],   # snow
	6: [Color(0.28, 0.25, 0.22), 0.30],   # gravel
	7: [Color(0.28, 0.20, 0.12), 0.24],   # hardpack
	8: [Color(0.20, 0.10, 0.06), 0.55],   # dirt
}

static var _tex: ImageTexture

var _mm: MultiMesh
var _alpha: PackedFloat32Array
var _rgb: PackedColorArray
var _age: PackedFloat32Array
var _head := [0, 0]
var _last: Array = [Vector3(1e9, 0, 0), Vector3(1e9, 0, 0)]
var _fade_t := 0.0
var _wx := 1.0
var _wz := 1.3
var _ww := 0.4
var _off := 0.0
var _hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0))


static func _make_tex() -> ImageTexture:
	if _tex != null:
		return _tex
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var ex := smoothstep(0.0, 5.0, float(x)) * smoothstep(0.0, 5.0, float(w - 1 - x))
			var cx := absf(float(x) - w * 0.5) / (w * 0.5)
			var band := fposmod(float(y) / 8.0 + cx * 0.55, 1.0)
			var tread := 1.0 if band < 0.5 else 0.5
			var ends := smoothstep(0.0, 6.0, float(y)) * smoothstep(0.0, 6.0, float(h - 1 - y))
			img.set_pixel(x, y, Color(1, 1, 1, ex * tread * ends))
	_tex = ImageTexture.create_from_image(img)
	return _tex


## Cross-section of a pressed-in trail: sloping walls at both edges, shallow chevron ridges on the floor.
static func _make_normal() -> ImageTexture:
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 32:
			var u := (x + 0.5) / 32.0
			var wall := 0.0
			if u < 0.28:
				wall = sin(u / 0.28 * PI)
			elif u > 0.72:
				wall = -sin((1.0 - u) / 0.28 * PI)
			var lug := 0.0
			if wall == 0.0:
				lug = 0.22 if ((y + int(absf(x - 15.5) * 0.7)) % 12) < 5 else -0.12
			var n := Vector3(wall * 0.7, lug, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func setup(def: Dictionary) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY     # stamps are written in world coordinates
	_wx = float(def["wx"])
	_wz = float(def["wz"])
	_ww = float(def["ww"])
	_off = float(def["wr"])
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.normal_enabled = true
	mat.normal_texture = _make_normal()
	mat.normal_scale = 1.4
	mat.albedo_texture = _make_tex()
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = -2
	pm.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = pm
	_mm.instance_count = MAXN * 2
	_alpha.resize(MAXN * 2)
	_rgb.resize(MAXN * 2)
	_age.resize(MAXN * 2)
	for i in MAXN * 2:
		_mm.set_instance_transform(i, _hidden)
		_age[i] = -1.0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-600, -150, -600), Vector3(1200, 400, 1200))
	# no visibility range: it is measured from this node (the map origin), so it hid every trail 70 m from there
	add_child(mmi)


## Called every physics frame by the truck that owns this trail.
func update(delta: float, xf: Transform3D, grounded: bool, speed: float, surf: int) -> void:
	_fade_t -= delta
	if _fade_t <= 0.0:
		_age_all(0.25 - _fade_t)
		_fade_t = 0.25
	if _mm == null or not grounded or speed < 2.0 or Settings.fx_level() < 1 or not STYLE.has(surf):
		return
	if surf == 0 and Settings.fx_level() < 2:
		return
	var world: Node = get_parent().world if get_parent() != null and "world" in get_parent() else null
	if world == null:
		return
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0
		var wp: Vector3 = xf * Vector3(sx * _wx, -_off * 0.4, -_wz)
		var prev: Vector3 = _last[side]
		var flat := Vector2(wp.x - prev.x, wp.z - prev.z)
		if flat.length() < STEP:
			continue
		# sit exactly on the terrain surface (same height function the ground is built from) and follow its slope
		var gx := wp.x
		var gz := wp.z
		var gy: float = world.height_at(gx, gz)
		if absf(gy - wp.y) > 1.8:
			continue                       # wheel is not really on the ground here
		if prev.x < 1e8:
			if absf(world.height_at(prev.x, prev.z) - prev.y) > 4.0:
				prev = wp - xf.basis.z * STEP
		_last[side] = Vector3(gx, gy, gz)
		var e := 0.6
		var n := Vector3(world.height_at(gx - e, gz) - world.height_at(gx + e, gz), 2.0 * e, world.height_at(gx, gz - e) - world.height_at(gx, gz + e)).normalized()
		var fwd := xf.basis.z
		fwd = (fwd - n * fwd.dot(n)).normalized()
		var right := n.cross(fwd).normalized()
		var b := Basis(right * _ww * 1.1, n, fwd * (STEP + 0.12))
		var slot: int = side * MAXN + int(_head[side])
		_head[side] = (int(_head[side]) + 1) % MAXN
		_mm.set_instance_transform(slot, Transform3D(b, Vector3(gx, gy, gz) + n * 0.035))
		var st: Array = STYLE[surf]
		_rgb[slot] = st[0]
		_alpha[slot] = float(st[1])
		_age[slot] = 0.0
		var c: Color = st[0]
		_mm.set_instance_color(slot, Color(c.r, c.g, c.b, float(st[1])))


func _age_all(dt: float) -> void:
	for i in _age.size():
		if _age[i] < 0.0:
			continue
		_age[i] += dt
		if _age[i] >= LIFE:
			_age[i] = -1.0
			_mm.set_instance_transform(i, _hidden)
			continue
		var f := 1.0 - _age[i] / LIFE
		var c := _rgb[i]
		_mm.set_instance_color(i, Color(c.r, c.g, c.b, _alpha[i] * f * f))
