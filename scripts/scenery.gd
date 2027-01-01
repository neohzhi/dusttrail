extends Node3D
## Hand-built set pieces (art_src/props_scenery.py): a castle on the far ridge, a camp near the start,
## a house floating on the lake and farm cottages. Each one is solid and keeps trees and grass clear.

const Assets := preload("res://scripts/assets.gd")
const GfxTex := preload("res://scripts/gfx_tex.gd")

# per map: castle, camp, cottages
const HAS := [[true, true, 5], [true, true, 0], [true, true, 4], [true, true, 0],
	[true, true, 6], [true, true, 3], [false, true, 0], [true, true, 5]]

var world: Node3D
var _mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func setup(w: Node3D, night: bool) -> void:
	world = w
	_rng.seed = Net.world_seed * 31 + 9
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/painted.gdshader")
	_mat.set_shader_parameter("night", 1.0 if night else 0.0)
	_mat.set_shader_parameter("mask_tex", GfxTex.mask())
	var has: Array = HAS[Net.map_idx]
	if has[0]:
		_castle()
	if has[1]:
		_camp()
	var lake: Vector3 = w.get("lake")
	if lake.z > 0.0 and w.get("_map")["water_kind"] != "lava":
		var moor := _mooring(lake)
		if not moor.is_empty():
			var p: Vector3 = moor[0]
			var body := _place("lakehouse", p, float(moor[1]), 1.0, "Lake house")
			_solid_box(body, Vector3(0, 0.3, 0), Vector3(13.4, 1.6, 8.4))
			_solid_box(body, Vector3(-1.4, 3.2, 0), Vector3(7.6, 4.2, 6.0))
			w.add_solid(p.x, p.z, 8.5)
	_cottages(int(has[2]))


## Open water on the near side of the lake, off to one side of the hero view (so it never sits in the falls).
## Returns [position, yaw] with the whole hull over water, or nothing: a house floating on dry land is a buried house.
func _mooring(lake: Vector3) -> Array:
	var fwd := Vector2(1, 0)
	var spots: Array = world.vistas.spots
	if not spots.is_empty():
		var d: Vector3 = (spots[0]["look"] as Vector3) - (spots[0]["eye"] as Vector3)
		fwd = Vector2(d.x, d.z).normalized()
	var side := Vector2(-fwd.y, fwd.x)
	var c := Vector2(lake.x, lake.y)
	var yaw := _rng.randf() * TAU
	for o: Vector2 in [Vector2(0.45, 0.35), Vector2(-0.45, 0.35), Vector2(0.55, 0.1), Vector2(-0.55, 0.1),
			Vector2(0.25, 0.2), Vector2(-0.25, 0.2), Vector2(0.0, 0.0), Vector2(0.0, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]:
		var q := c + side * lake.z * o.x - fwd * lake.z * o.y
		for k in 4:
			var turn := yaw + k * PI * 0.25
			var fit: Vector2 = world.ground_fit(q.x, q.y, turn, 6.9, -4.4, 4.4)
			if fit.y < world.water_level - 0.55:
				return [Vector3(q.x, world.water_level - 0.15, q.y), turn]
	return []


## Marks a building so tests/world_test.gd can check the ground never covers its floor or leaves it in the air.
func _grounded(body: Node, foot: Vector3, floor_y: float, bottom: float, drop: float) -> void:
	body.add_to_group("grounded")
	body.set_meta("plot", [foot, floor_y, minf(bottom, floor_y - drop - 0.05)])


func _place(file: String, pos: Vector3, yaw: float, scale: float, label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.set_meta("label", label)
	for m: Mesh in Assets.meshes(file):
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = _mat
		mi.scale = Vector3.ONE * scale
		body.add_child(mi)
	add_child(body)
	return body


func _solid_box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	body.add_child(cs)


func _castle() -> void:
	# on the ridge ahead of the hero view, else wherever the dice say
	var a := _rng.randf() * TAU
	var spots: Array = world.vistas.spots
	if not spots.is_empty():
		var look: Vector3 = spots[0]["look"]
		var eye: Vector3 = spots[0]["eye"]
		a = atan2(look.z - eye.z, look.x - eye.x) + 0.34
	var r := 560.0
	var x := cos(a) * r
	var z := sin(a) * r
	var y := float(world.height_at(x, z))
	var body := _place("castle", Vector3(x, y - 4.0, z), atan2(-x, -z), 1.35, "Castle")
	var rc: Color = world.get("_map")["rock_col"]
	for m: Mesh in Assets.meshes("castle_rock"):
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = Assets.rock_material((rc * 0.7).clamp(), (rc * 1.5).clamp(), world.get("_map")["rock_top"], 0.0)
		mi.scale = Vector3.ONE * 1.35
		body.add_child(mi)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 66.0
	cyl.height = 70.0
	cs.shape = cyl
	cs.position.y = 8.0
	body.add_child(cs)
	world.add_solid(x, z, 70.0)
	world.add_exclusion(x, z, 70.0)


## A spot beside the road that is flat enough and free of everything else.
func _free_spot(rmin: float, rmax: float, clear: float) -> Vector3:
	for _try in 200:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(rmin, rmax)
		var x := cos(a) * r
		var z := sin(a) * r
		var h := float(world.height_at(x, z))
		if h < world.water_level + 1.2 or world.props_near(x, z, clear) or world.in_exclusion(x, z) or world._near_gate(Vector3(x, h, z)):
			continue
		var flat := true
		for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0, 0)]:
			var q := Vector2(x, z) + o * clear
			if absf(float(world.height_at(q.x, q.y)) - h) > 1.3 or world.road_weight(q.x, q.y) > 0.05:
				flat = false
		if flat:
			return Vector3(x, h, z)
	return Vector3.INF


## A free spot whose whole footprint is level enough, and the height to stand the building on.
func _level_spot(rmin: float, rmax: float, clear: float, half: Vector2, max_drop: float) -> Array:
	for _try in 40:
		var p := _free_spot(rmin, rmax, clear)
		if p == Vector3.INF:
			break
		var yaw := _rng.randf() * TAU
		var fit: Vector2 = world.ground_fit(p.x, p.z, yaw, half.x, -half.y, half.y)
		if fit.y - fit.x <= max_drop:
			return [Vector3(p.x, fit.y + 0.03, p.z), yaw, fit.x]
	return []


func _camp() -> void:
	var spot := _level_spot(30.0, 140.0, 8.0, Vector2(9.6, 5.4), 0.8)
	if spot.is_empty():
		return
	var p: Vector3 = spot[0]
	var body := _place("camp", p, float(spot[1]), 1.15, "Camp")
	_grounded(body, Vector3(9.6, -5.4, 5.4), p.y, float(spot[2]), 0.8)
	_solid_box(body, Vector3(0, 0.55, 0), Vector3(4.6, 1.1, 3.4))
	for px: float in [-6.3, 6.3]:
		for pz: float in [-4.5, 4.5]:
			_solid_box(body, Vector3(px, 1.0, pz), Vector3(0.25, 2.0, 0.25))
	world.add_solid(p.x, p.z, 8.0)
	world.add_exclusion(p.x, p.z, 11.0)
	var fire := OmniLight3D.new()
	fire.position = Vector3(7.6, 1.0, 2.6) * 1.15
	fire.light_color = Color(1.0, 0.55, 0.2)
	fire.light_energy = 2.4
	fire.omni_range = 11.0
	body.add_child(fire)
	_solid_box(body, Vector3(8.7, 0.3, 3.0), Vector3(1.8, 0.6, 1.8))


func _cottages(n: int) -> void:
	for i in n:
		var file: String = "cottage_a" if i % 3 != 2 else "cottage_b"
		var w := 9.2 if file == "cottage_a" else 11.5
		var spot := _level_spot(90.0, 430.0, 9.0, Vector2(w * 0.5 + 0.4, 4.0), 1.2)
		if spot.is_empty():
			continue
		var p: Vector3 = spot[0]
		var body := _place(file, p, float(spot[1]), 1.15, "Cottage")
		# the model's own stone footing reaches 1.7 m below the floor, more than the drop allowed above
		_grounded(body, Vector3(w * 0.5 + 0.4, -4.0, 4.0), p.y, p.y - 1.7, 0.0)
		_solid_box(body, Vector3(0, 2.2, 0), Vector3(w, 4.6, 7.2))
		world.add_solid(p.x, p.z, 7.5)
		world.add_exclusion(p.x, p.z, 6.0)
