extends RefCounted

const MeshKit := preload("res://scripts/mesh_kit.gd")
const Assets := preload("res://scripts/assets.gd")
const TruckLook := preload("res://scripts/truck_look.gd")
const TruckAttach := preload("res://scripts/truck_attach.gd")
## Truck catalogue + shared model builders (used by the real cars and the garage preview).

const COLORS := [
	Color(0.93, 0.34, 0.07), Color(0.09, 0.38, 0.78), Color(0.95, 0.72, 0.08),
	Color(0.12, 0.52, 0.34), Color(0.74, 0.08, 0.14), Color(0.86, 0.87, 0.89),
	Color(0.07, 0.07, 0.08), Color(0.52, 0.16, 0.68)]
const COLOR_NAMES := ["Sunset orange", "Cobalt", "Dune yellow", "Forest", "Crimson", "Salt white", "Midnight", "Ultraviolet"]

# Front of every truck is +Z.
const TRUCKS := [
	{
		"name": "Scout", "desc": "Light and quick. Great on flat trails, bounces about and struggles on steep climbs.",
		"mass": 900.0, "engine": 3300.0, "top_high": 34.0, "top_low": 12.0, "low_mult": 1.6, "grip": 3.2,
		"stiff": 52.0, "travel": 0.55, "max_steer": 0.55,
		"body": Vector3(1.8, 0.65, 3.7), "cab": Vector3(1.5, 0.7, 1.4), "cab_z": -0.3,
		"wx": 0.9, "wz": 1.3, "wr": 0.44, "ww": 0.32, "style": 0,
	},
	{
		"name": "Ranger", "desc": "The all-rounder. Decent speed, decent climbing, forgiving to drive.",
		"mass": 1100.0, "engine": 3600.0, "top_high": 30.0, "top_low": 11.0, "low_mult": 1.7, "grip": 3.4,
		"stiff": 48.0, "travel": 0.6, "max_steer": 0.5,
		"body": Vector3(1.9, 0.7, 4.0), "cab": Vector3(1.7, 0.75, 1.9), "cab_z": -0.4,
		"wx": 0.95, "wz": 1.4, "wr": 0.48, "ww": 0.4, "style": 1,
	},
	{
		"name": "Hauler", "desc": "Big, heavy and strong. Shrugs off bumps and shoves others around, but slow to turn.",
		"mass": 1700.0, "engine": 5800.0, "top_high": 24.0, "top_low": 9.0, "low_mult": 1.8, "grip": 3.7,
		"stiff": 60.0, "travel": 0.65, "max_steer": 0.42,
		"body": Vector3(2.1, 0.8, 4.8), "cab": Vector3(1.9, 0.9, 1.6), "cab_z": 1.1,
		"wx": 1.08, "wz": 1.75, "wr": 0.58, "ww": 0.5, "style": 2,
	},
	{
		"name": "Crawler", "desc": "Slow but unstoppable. Huge tyres, long suspension and a monster low range for rock climbing.",
		"mass": 1400.0, "engine": 6200.0, "top_high": 18.0, "top_low": 7.0, "low_mult": 2.4, "grip": 4.6,
		"stiff": 44.0, "travel": 0.85, "max_steer": 0.5,
		"body": Vector3(1.9, 0.6, 3.5), "cab": Vector3(1.5, 0.7, 1.4), "cab_z": -0.2,
		"wx": 1.15, "wz": 1.3, "wr": 0.62, "ww": 0.5, "style": 3,
	},
	{
		"name": "Buggy", "desc": "Feather-light tube frame. Rockets off the line, flies far, hates being bumped.",
		"mass": 720.0, "engine": 3100.0, "top_high": 35.0, "top_low": 11.0, "low_mult": 1.6, "grip": 3.5,
		"stiff": 40.0, "travel": 0.75, "max_steer": 0.58,
		"body": Vector3(1.6, 0.45, 3.3), "cab": Vector3(1.35, 0.78, 1.3), "cab_z": -0.25,
		"wx": 1.0, "wz": 1.35, "wr": 0.48, "ww": 0.42, "style": 4,
	},
	{
		"name": "Monster", "desc": "Colossal tyres and a huge engine. Drives over almost anything, including rivals.",
		"mass": 2000.0, "engine": 8200.0, "top_high": 23.0, "top_low": 9.0, "low_mult": 2.0, "grip": 4.2,
		"stiff": 46.0, "travel": 0.95, "max_steer": 0.45,
		"body": Vector3(2.0, 0.75, 3.9), "cab": Vector3(1.7, 0.8, 1.6), "cab_z": 0.05,
		"wx": 1.35, "wz": 1.55, "wr": 0.88, "ww": 0.7, "style": 5,
	},
	{
		"name": "Rally", "desc": "Rally-raid special: the fastest truck in the valley, sharp steering, modest climbing.",
		"mass": 1050.0, "engine": 4200.0, "top_high": 38.0, "top_low": 13.0, "low_mult": 1.5, "grip": 3.9,
		"stiff": 50.0, "travel": 0.65, "max_steer": 0.52,
		"body": Vector3(1.9, 0.62, 4.1), "cab": Vector3(1.6, 0.66, 1.8), "cab_z": -0.2,
		"wx": 1.0, "wz": 1.42, "wr": 0.5, "ww": 0.36, "style": 6,
	},
	{
		"name": "Nomad", "desc": "Expedition camper with a roof tent. Planted and sure-footed, made for the long view.",
		"mass": 1550.0, "engine": 5200.0, "top_high": 26.0, "top_low": 10.0, "low_mult": 1.9, "grip": 4.0,
		"stiff": 56.0, "travel": 0.7, "max_steer": 0.45,
		"body": Vector3(2.05, 0.8, 4.5), "cab": Vector3(1.85, 0.92, 1.5), "cab_z": 0.75,
		"wx": 1.06, "wz": 1.62, "wr": 0.56, "ww": 0.44, "style": 7,
	},
]


static func get_def(i: int) -> Dictionary:
	return TRUCKS[clampi(i, 0, TRUCKS.size() - 1)]


static func mount_y(d: Dictionary) -> float:
	return float(d["wr"]) * 0.72


static func chassis_y(d: Dictionary) -> float:
	# height of the body centre above the car origin
	return float(d["wr"]) * 0.6 + 0.2


## Stat bars (0..1) shown in the garage.
static func stat_bars(d: Dictionary) -> Dictionary:
	return {
		"Top speed": float(d["top_high"]) / 38.0,
		"Climbing": clampf(float(d["engine"]) * float(d["low_mult"]) / float(d["mass"]) / 11.0, 0.0, 1.0),
		"Grip": float(d["grip"]) / 4.8,
		"Weight": float(d["mass"]) / 2000.0,
	}


# ---------------------------------------------------------------- materials
static func paint_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.62
	m.metallic_specular = 0.7
	m.roughness = 0.30
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.06
	m.vertex_color_use_as_albedo = true
	return m


static func plain_mat(c: Color, rough: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static var _tyre: StandardMaterial3D
static var _rim: StandardMaterial3D


static func tyre_mat() -> StandardMaterial3D:
	if _tyre == null:
		_tyre = plain_mat(Color(0.035, 0.035, 0.04), 0.86)
	return _tyre


static func rim_mat() -> StandardMaterial3D:
	if _rim == null:
		_rim = plain_mat(Color(0.20, 0.21, 0.23), 0.34, 0.95)
	return _rim


static func glass_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.08, 0.11, 0.62)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.3
	m.metallic_specular = 1.0
	m.roughness = 0.04
	return m


static func emit_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if nm != "":
		mi.name = nm
	parent.add_child(mi)
	return mi


static func _sbox(size: Vector3, e: float = 0.3) -> ArrayMesh:
	return MeshKit.super_box(size, e, 8, 12)


static var _mesh_cache: Dictionary = {}


## Tyre (surface 0) + alloy rim (surface 1). Axle along X, centred on the origin.
static func wheel_mesh(d: Dictionary) -> ArrayMesh:
	var key := "wheel_%s" % d["name"]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var wr: float = d["wr"]
	var ww: float = d["ww"]
	var rim_r := wr * 0.60
	var prof := PackedVector2Array([
		Vector2(rim_r, -ww * 0.44), Vector2(wr * 0.80, -ww * 0.52), Vector2(wr * 0.95, -ww * 0.47), Vector2(wr * 0.995, -ww * 0.32),
		Vector2(wr, -ww * 0.2), Vector2(wr, ww * 0.2), Vector2(wr * 0.995, ww * 0.32), Vector2(wr * 0.95, ww * 0.47),
		Vector2(wr * 0.80, ww * 0.52), Vector2(rim_r, ww * 0.44)])
	var tire := MeshKit.lathe(prof, 32, true, Color(0.07, 0.07, 0.075))
	# tread lugs (chevron pattern)
	var lugs: Array = []
	var lug := MeshKit.super_box(Vector3(ww * 0.34, ww * 0.34, wr * 0.075), 0.35, 4, 6)
	var n := 24
	for i in n:
		var a := TAU * i / float(n)
		for side in [-1.0, 1.0]:
			var b := Basis(Vector3.UP, PI * 0.5 - a)
			b = b * Basis(Vector3.BACK, side * 0.5)
			var off: float = ww * 0.2 * side
			var pos := Vector3(cos(a) * (wr + 0.004), off, sin(a) * (wr + 0.004))
			lugs.append([lug, Transform3D(b, pos)])
	var all := MeshKit.combine([[tire, Transform3D.IDENTITY]] + lugs, false)
	# rim
	var rp := PackedVector2Array([Vector2(0.02, -ww * 0.36), Vector2(rim_r * 0.42, -ww * 0.40), Vector2(rim_r * 0.94, -ww * 0.34), Vector2(rim_r, -ww * 0.42), Vector2(rim_r, ww * 0.42),
		Vector2(rim_r * 0.94, ww * 0.34), Vector2(rim_r * 0.42, ww * 0.40), Vector2(0.02, ww * 0.36)])
	var rim_parts: Array = [[MeshKit.lathe(rp, 24, true, Color(0.78, 0.8, 0.84)), Transform3D.IDENTITY]]
	var spoke := MeshKit.super_box(Vector3(rim_r * 1.78, ww * 0.1, rim_r * 0.16), 0.3, 4, 6)
	for k in 3:
		for side in [-1.0, 1.0]:
			var sb := Basis(Vector3.UP, k * PI / 3.0 + 0.2)
			rim_parts.append([spoke, Transform3D(sb, Vector3(0, side * ww * 0.37, 0))])
	var nut := MeshKit.lathe(PackedVector2Array([Vector2(0.001, 0.0), Vector2(0.03, 0.0), Vector2(0.03, 0.03), Vector2(0.001, 0.03)]), 6, false, Color(0.5, 0.5, 0.55))
	for k in 5:
		var a2 := TAU * k / 5.0
		for side in [-1.0, 1.0]:
			rim_parts.append([nut, Transform3D(Basis.IDENTITY, Vector3(cos(a2) * rim_r * 0.3, side * ww * 0.37 - 0.01, sin(a2) * rim_r * 0.3))])
	MeshKit.combine(rim_parts, false, all)
	_mesh_cache[key] = all
	return all


## Blender wheel (res://models/wheel_<name>.glb): tyre + alloy + brake, axle along X, centred on the origin. Rim, caliper and
## sidewall-ring colours come from `mats` (the truck's live look materials).
static var _default_mats: Dictionary = {}


static func _wheel_glb(d: Dictionary, mats: Dictionary) -> Node3D:
	var n: Node3D = Assets.instance("wheel_" + String(d["name"]).to_lower())
	if n == null:
		return null
	if mats.is_empty():
		if _default_mats.is_empty():
			_default_mats = TruckLook.make_mats(TruckLook.default_look(0))
		mats = _default_mats
	var swap := {}
	for k in ["MAT_Rim", "MAT_RimBright", "MAT_Red", "MAT_Accent"]:
		swap[k] = mats[k]
	Assets.dress(n, swap)
	return n


static func wheel_visual(d: Dictionary, mats: Dictionary = {}) -> Node3D:
	var glb := _wheel_glb(d, mats)
	if glb != null:
		return glb
	var root := Node3D.new()
	var mesh := wheel_mesh(d)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation_degrees = Vector3(0, 0, 90)   # lathe axis Y -> axle X
	mi.set_surface_override_material(0, tyre_mat())
	mi.set_surface_override_material(1, rim_mat())
	root.add_child(mi)
	return root


# ---------------------------------------------------------------- bodywork
const TruckModel := preload("res://scripts/truck_model.gd")


## Body without wheels. Origin = car origin (wheel centres at y = 0), front = +Z.
static func build_body(d: Dictionary, color: Color, look: Array = []) -> Node3D:
	return TruckModel.build(d, color, look)


## Full static model (body + 4 wheels) for the garage preview. Standing on y = 0.
static func build_preview(d: Dictionary, color: Color, look: Array = []) -> Node3D:
	var root := Node3D.new()
	var body := build_body(d, color, look)
	body.position.y = float(d["wr"])
	root.add_child(body)
	var mats: Dictionary = body.get_meta("mats", {})
	var lk: Array = look if look.size() == TruckLook.N else TruckLook.default_look(0)
	TruckAttach.add_external(body, d, mats, lk)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w := wheel_visual(d, mats)
			w.position = Vector3(float(d["wx"]) * sx, float(d["wr"]), float(d["wz"]) * sz)
			if sx > 0.0:
				w.rotation.y = PI
			root.add_child(w)
	return root
