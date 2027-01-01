extends RefCounted
## Set dressing built from the Blender models in res://models: race gates, beacons, the start area, per-map landmarks and
## the trackside furniture (chevron boards, barriers, tyre stacks, flags, cones). Everything is placed deterministically
## from the shared world seed so every player sees the same world.

const Solid := preload("res://scripts/solid.gd")
const Assets := preload("res://scripts/assets.gd")


## Animates a node: constant spin + gentle bob (beacon crystal / halo).
class Spin extends Node3D:
	var spin := Vector3(0, 1.0, 0)
	var bob := 0.0
	var bob_speed := 1.6
	var _t := 0.0
	var _y0 := 0.0

	func _ready() -> void:
		_y0 = position.y
		_t = randf() * TAU

	func _process(delta: float) -> void:
		_t += delta
		rotation += spin * delta
		if bob > 0.0:
			position.y = _y0 + sin(_t * bob_speed) * bob


static func available() -> bool:
	return Assets.scene("gate") != null


# ------------------------------------------------------------------ race gate
static func gate_frame(parent: Node3D, p: Vector3, right: Vector3, half_w: float, top_y: float, gl: float, gr: float, led_mat: Material) -> bool:
	if not available():
		return false
	var gbasis := Basis(right, Vector3.UP, right.cross(Vector3.UP))
	var g := Node3D.new()
	g.transform = Transform3D(gbasis, Vector3(p.x, 0.0, p.z))
	parent.add_child(g)
	var swap := {"MAT_GateLED": led_mat}
	for side_i in 2:
		var sx := -1.0 if side_i == 0 else 1.0
		var ground: float = gl if side_i == 0 else gr
		var bottom := ground - 2.5
		var hgt := top_y - bottom + 0.6
		var shaft := Assets.part("gate", "PylonShaft", swap)
		shaft.position = Vector3(sx * half_w, bottom, 0)
		shaft.scale = Vector3(1, hgt / 10.0, 1)
		g.add_child(shaft)
		var base := Assets.part("gate", "PylonBase", swap)
		base.position = Vector3(sx * half_w, ground - 0.35, 0)
		g.add_child(base)
		var cap := Assets.part("gate", "PylonCap", swap)
		cap.position = Vector3(sx * half_w, top_y + 0.82, 0)
		g.add_child(cap)
		var led := Assets.part("gate", "LedShaft", swap)
		led.position = Vector3(sx * (half_w - 0.80), bottom + 0.5, 0.0)
		led.scale = Vector3(1, (hgt - 1.4) / 10.0, 1)
		g.add_child(led)
	var truss := Assets.part("gate", "Truss", swap)
	truss.position = Vector3(0, top_y + 0.25, 0)
	g.add_child(truss)
	var bar := Assets.part("gate", "LedBar", swap)
	bar.position = Vector3(0, top_y - 0.50, 0.30)
	bar.scale = Vector3((half_w * 2.0 - 0.6) / 17.0, 1, 1)
	g.add_child(bar)
	return true


# ------------------------------------------------------------------ beacon
static func beacon(parent: Node3D, pos: Vector3, gmin: float, gmax: float, glow: Material) -> bool:
	if Assets.scene("beacon") == null:
		return false
	var root := Node3D.new()
	root.position = Vector3(pos.x, gmax, pos.z)
	parent.add_child(root)
	# skirt that hides the slope under the plinth
	var skirt := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.3
	cm.bottom_radius = 2.5
	cm.height = (gmax - gmin) + 1.8
	cm.radial_segments = 8
	skirt.mesh = cm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.07, 0.075, 0.09)
	sm.metallic = 0.5
	sm.roughness = 0.4
	skirt.material_override = sm
	skirt.position.y = -cm.height * 0.5 + 0.2
	root.add_child(skirt)
	var swap := {"MAT_Glow": glow}
	var base := Assets.part("beacon", "BeaconBase", swap)
	root.add_child(base)
	var halo_pivot := Spin.new()
	halo_pivot.position = Vector3(0, 5.3, 0)
	halo_pivot.spin = Vector3(0.0, 0.9, 0.0)
	root.add_child(halo_pivot)
	var halo := Assets.part("beacon", "BeaconHalo", swap)
	halo.rotation = Vector3(0.35, 0, 0.2)
	halo_pivot.add_child(halo)
	var cr_pivot := Spin.new()
	cr_pivot.position = Vector3(0, 5.3, 0)
	cr_pivot.spin = Vector3(0.0, -1.4, 0.0)
	cr_pivot.bob = 0.18
	root.add_child(cr_pivot)
	var crystal := Assets.part("beacon", "BeaconCrystal", swap)
	cr_pivot.add_child(crystal)
	return true


# ------------------------------------------------------------------ trackside
static func _place(parent: Node3D, mi: Node3D, pos: Vector3, yaw: float, scale: float = 1.0) -> Node3D:
	mi.position = pos
	mi.rotation.y = yaw
	if scale != 1.0:
		mi.scale = Vector3.ONE * scale
	parent.add_child(mi)
	return mi


## Everything that only exists in race mode: start area, chevrons, barriers, flags, tyres. `world` is world.gd.
static func race_dressing(world: Node3D, parent: Node3D, half_w: float) -> void:
	if Assets.scene("trackside") == null:
		return
	var cps: Array = world._cp_pos
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed + 777
	var road_half: float = world.ROAD_HALF
	# ---- start area around gate 0
	var p0: Vector3 = cps[0]
	var p1: Vector3 = cps[1]
	var d := Vector3(p1.x - p0.x, 0, p1.z - p0.z).normalized()
	var right := d.cross(Vector3.UP).normalized()
	var yaw_d := atan2(d.x, d.z)
	for s in [-1.0, 1.0]:
		var side: float = s
		# grandstand + pit tent, front faces the road
		var at: Vector3 = p0 + right * side * (road_half + 11.0) + d * 8.0
		var gmin := 1e9
		for dx in [-6.0, 0.0, 6.0]:
			for dz in [-3.0, 3.0]:
				var q: Vector3 = at + right * dx + d * dz
				gmin = minf(gmin, world.height_at(q.x, q.z))
		var face := -right * side
		var yaw := atan2(face.x, face.z)
		if side > 0.0:
			var gs := Assets.part("start_area", "Grandstand")
			_place(parent, gs, Vector3(at.x, gmin, at.z), yaw)
			var skirt := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(14.2, 6.0, 5.8)
			skirt.mesh = bm
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.32, 0.31, 0.30)
			sm.roughness = 0.95
			skirt.material_override = sm
			var off := Vector3(0, -2.9, -2.2).rotated(Vector3.UP, yaw)
			skirt.position = Vector3(at.x, gmin, at.z) + off
			skirt.rotation.y = yaw
			parent.add_child(skirt)
			Solid.node_body(parent, gs, "Grandstand")
			Solid.mesh_body(parent, bm, skirt.transform, "Grandstand")
		else:
			var tt := Assets.part("start_area", "PitTent")
			_place(parent, tt, Vector3(at.x, gmin, at.z), yaw)
			var skirt2 := MeshInstance3D.new()
			var bm2 := BoxMesh.new()
			bm2.size = Vector3(6.4, 4.0, 6.4)
			skirt2.mesh = bm2
			var sm2 := StandardMaterial3D.new()
			sm2.albedo_color = Color(0.32, 0.31, 0.30)
			skirt2.material_override = sm2
			skirt2.position = Vector3(at.x, gmin - 1.95, at.z)
			parent.add_child(skirt2)
			Solid.node_body(parent, tt, "Pit tent")
		# light towers flanking the start line
		for k in 2:
			var lt: Vector3 = p0 + right * side * (road_half + 4.5) + d * (-14.0 + k * 34.0)
			var lm := Assets.part("trackside", "LightTower")
			_place(parent, lm, Vector3(lt.x, world.height_at(lt.x, lt.z), lt.z), yaw)
			Solid.node_body(parent, lm, "Light tower")
	# billboard facing the starting grid
	var bb: Vector3 = p0 + d * 62.0 + right * (road_half + 9.0)
	var bbm := Assets.part("trackside", "Billboard")
	_place(parent, bbm, Vector3(bb.x, world.height_at(bb.x, bb.z), bb.z), atan2(-d.x, -d.z) + 0.25)
	Solid.node_body(parent, bbm, "Billboard")
	# barriers lining the start straight
	for s in [-1.0, 1.0]:
		var side2: float = s
		for k in 10:
			var bp: Vector3 = p0 + right * side2 * (road_half + 0.6) + d * (-26.0 + k * 3.0)
			if absf(-26.0 + k * 3.0) < 4.0:
				continue
			var gy: float = world.height_at(bp.x, bp.z)
			var bi := Assets.part("trackside", "Barrier")
			_place(parent, bi, Vector3(bp.x, gy, bp.z), yaw_d)
			Solid.node_body(parent, bi, "Barrier")
	# cones marking the grid boxes
	for row in 4:
		for col_s in [-1.0, 1.0]:
			var cp_: Vector3 = p0 - d * (3.0 + row * 8.0) + right * (col_s * 7.0)
			_place(parent, Assets.part("trackside", "Cone"), Vector3(cp_.x, world.height_at(cp_.x, cp_.z), cp_.z), rng.randf() * TAU)
	# ---- per-gate dressing: flags + tyre stacks
	for k in cps.size():
		var p: Vector3 = cps[k]
		var nx: Vector3 = cps[(k + 1) % cps.size()]
		var dd := Vector3(nx.x - p.x, 0, nx.z - p.z).normalized()
		var rr := dd.cross(Vector3.UP).normalized()
		var yw := atan2(dd.x, dd.z)
		for s in [-1.0, 1.0]:
			var side3: float = s
			var fp: Vector3 = p + rr * side3 * (half_w + 3.5)
			_place(parent, Assets.part("trackside", "Flag"), Vector3(fp.x, world.height_at(fp.x, fp.z), fp.z), yw + (PI if side3 > 0.0 else 0.0))
			var tp: Vector3 = p + rr * side3 * (half_w + 5.5) - dd * 2.0
			var ty: float = world.height_at(tp.x, tp.z)
			var ts := _place(parent, Assets.part("trackside", "TireStack"), Vector3(tp.x, ty, tp.z), yw)
			Solid.node_body(parent, ts, "Tyres")
	# ---- chevron boards on the outside of bends
	var placed := 0
	for k in cps.size():
		var sp: PackedVector2Array = world._spline[k]
		var step := 3
		var last_i := -99
		var i := step
		while i < sp.size() - step - 1:
			var a := (sp[i] - sp[i - step]).normalized()
			var b := (sp[i + step] - sp[i]).normalized()
			var turn: float = a.x * b.y - a.y * b.x
			if absf(turn) > 0.13 and i - last_i >= 2 and placed < 140:
				last_i = i
				var dir3 := Vector3(b.x, 0, b.y)
				var r3 := dir3.cross(Vector3.UP).normalized()
				var turn_right: bool = dir3.dot(Vector3(a.x, 0, a.y).cross(Vector3.UP)) > 0.0
				var outside: float = -1.0 if turn_right else 1.0
				var q := Vector3(sp[i].x, 0, sp[i].y) + r3 * outside * (road_half + 3.2)
				var qy: float = world.height_at(q.x, q.z)
				var ch := Assets.part("trackside", "Chevron")
				var yaw_c := atan2(-dir3.x, -dir3.z)
				ch.position = Vector3(q.x, qy, q.z)
				ch.rotation.y = yaw_c
				if not turn_right:
					ch.scale.x = -1.0
				parent.add_child(ch)
				placed += 1
			i += 1


# ------------------------------------------------------------------ landmarks (always visible)
const PLAN := [
	{"Watchtower": 3, "Cabin": 3, "Windmill": 2},
	{"PumpJack": 4, "Windmill": 1, "RadioMast": 1, "RockArch": 3},
	{"RadioMast": 2, "Cabin": 4, "Watchtower": 2},
	{"RockArch": 5, "PumpJack": 2, "Watchtower": 1, "Windmill": 1},
]

## name -> [size, centre offset, clear radius, footprint (half width, back z, front z), foundation?, max ground drop]
const LM := {
	"Watchtower": [Vector3(3.2, 12.0, 3.2), Vector3(0, 6.0, 0), 9.0, Vector3(1.8, -1.8, 1.8), false, 0.7],
	"Cabin": [Vector3(7.4, 4.6, 7.4), Vector3(0, 2.3, 0), 11.0, Vector3(3.8, -3.7, 5.4), true, 1.5],
	"Windmill": [Vector3(2.6, 10.0, 2.6), Vector3(0, 5.0, 0), 9.0, Vector3(1.5, -1.5, 1.5), false, 0.7],
	"RadioMast": [Vector3(3.6, 38.0, 3.6), Vector3(0, 19.0, 0), 12.0, Vector3(3.6, -2.2, 2.2), true, 1.5],
	"PumpJack": [Vector3(9.5, 3.6, 3.4), Vector3(-1.2, 1.8, 0.2), 10.0, Vector3(4.8, -1.8, 1.8), true, 1.3],
}


static func landmarks(world: Node3D, parent: Node3D) -> void:
	if Assets.scene("landmarks") == null:
		return
	var plan: Dictionary = PLAN[int(world._map["rule"])] if Net.map_idx < 4 else {}
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed * 3 + 4242
	var spots: Array = []
	var half: float = world.HALF
	for kind in plan.keys():
		for n in int(plan[kind]):
			var found := false
			var pos := Vector3.ZERO
			var yaw := 0.0
			for _try in 260:
				var a := rng.randf() * TAU
				var r := rng.randf_range(110.0, half * 0.80)
				var x := cos(a) * r
				var z := sin(a) * r
				var h: float = world.height_at(x, z)
				if not world._valid_spot(x, z) or world.road_weight(x, z) > 0.04 or world.in_exclusion(x, z):
					continue
				if not world._ring_flat(x, z, 6.0, 2.2 if kind != "RockArch" else 4.0):
					continue
				var ok := true
				for sp in spots:
					if Vector2((sp as Vector3).x - x, (sp as Vector3).z - z).length() < 130.0:
						ok = false
				for c in world._cp_pos:
					if Vector2((c as Vector3).x - x, (c as Vector3).z - z).length() < 60.0:
						ok = false
				var turn := rng.randf() * TAU
				if ok and LM.has(kind):
					var foot: Vector3 = LM[kind][3]
					var fit: Vector2 = world.ground_fit(x, z, turn, foot.x, foot.y, foot.z)
					ok = fit.y - fit.x <= float(LM[kind][5]) and fit.x > world.water_level + 0.3
				if ok:
					yaw = turn
					pos = Vector3(x, h, z)
					found = true
					break
			if not found:
				continue
			spots.append(pos)
			_spawn_landmark(world, parent, kind, pos, yaw)


static func _spawn_landmark(world: Node3D, parent: Node3D, kind: String, pos: Vector3, yaw: float) -> void:
	var gmin := pos.y
	var gmax := pos.y
	if LM.has(kind):
		var foot: Vector3 = LM[kind][3]
		var fit: Vector2 = world.ground_fit(pos.x, pos.z, yaw, foot.x, foot.y, foot.z)
		gmin = fit.x
		gmax = fit.y
	else:
		for i in 8:
			var a := i * TAU / 8.0
			gmax = maxf(gmax, world.height_at(pos.x + cos(a) * 4.5, pos.z + sin(a) * 4.5))
	# buildings stand on the high side of their plot (on a foundation); open towers let the slope take their feet
	var base_y := gmax + 0.05 if LM.has(kind) and bool(LM[kind][4]) else gmin + 0.1
	var mi: MeshInstance3D
	if kind == "RockArch":
		mi = Assets.part("rock_arch", "RockArch")
		if mi == null:
			return
		# rock-shaded like the map's rocks
		var mp: Dictionary = world._map
		mi.material_override = Assets.prop_material((mp["rock_col"] as Color) * 0.6, (mp["rock_col"] as Color) * 1.35, mp["rock_top"], Color(0.2, 0.15, 0.1), 0.8)
		var sc := 1.25
		mi.position = Vector3(pos.x, gmax - 0.5, pos.z)
		mi.rotation.y = yaw
		mi.scale = Vector3.ONE * sc
		parent.add_child(mi)
		var ab := Solid.node_body(parent, mi, "Arch")
		for s in [-1.0, 1.0]:
			world.add_exclusion(pos.x + cos(yaw) * s * 7.0 * sc, pos.z - sin(yaw) * s * 7.0 * sc, 6.0)
		world.add_exclusion(pos.x, pos.z, 16.0)
		world._anchors.append({"pos": pos + Vector3(0, 10.5, 0), "label": "Arch", "body": ab})
		return
	mi = Assets.part("landmarks", kind)
	if mi == null:
		return
	mi.position = Vector3(pos.x, base_y, pos.z)
	mi.rotation.y = yaw
	mi.visibility_range_end = 900.0
	parent.add_child(mi)
	var info: Array = LM[kind]
	var body := Solid.node_body(parent, mi, kind)
	if bool(info[4]):
		var foot: Vector3 = info[3]
		var bottom := gmin - 0.6
		var sk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(foot.x * 2.0 - 0.4, base_y + 0.04 - bottom, foot.z - foot.y - 0.2)
		sk.mesh = bm
		var rc: Color = world._map["rock_col"]
		sk.material_override = Assets.rock_material((rc * 0.8).clamp(), (rc * 1.4).clamp(), (rc * 1.15).clamp(), 0.0)
		var centre := Basis(Vector3.UP, yaw) * Vector3(0, 0, (foot.y + foot.z) * 0.5)
		sk.position = Vector3(pos.x + centre.x, base_y + 0.04 - bm.size.y * 0.5, pos.z + centre.z)
		sk.rotation.y = yaw
		parent.add_child(sk)
		Solid.mesh_body(parent, bm, sk.transform, kind)
		mi.add_to_group("grounded")
		mi.set_meta("plot", [foot, base_y, bottom])
	world.add_exclusion(pos.x, pos.z, float(info[2]))
	if kind == "Watchtower" or kind == "RadioMast":
		var top := 12.0 if kind == "Watchtower" else 38.0
		world._anchors.append({"pos": Vector3(pos.x, base_y + top, pos.z), "label": "Tower", "body": body})
