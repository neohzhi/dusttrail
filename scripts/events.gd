extends Node
## Things to chase while roaming: supply AIRDROPS that fall from the sky, DRIFT ZONES that pay for sideways driving,
## and permanent SPEED TRAPS on the race road. One timed event is live at a time; a new one is announced every
## minute or so. Rewards are cash, XP and refilled nitro / grapple energy. Events are per-player (not network-synced).

const UiTheme := preload("res://scripts/ui_theme.gd")
const TruckModel := preload("res://scripts/truck_model.gd")
const Fx := preload("res://scripts/fx.gd")

const GAP_MIN := 35.0
const GAP_MAX := 60.0

var world: Node3D
var _rng := RandomNumberGenerator.new()
var _gap := 20.0
var _kind_i := 0
var _ev: Dictionary = {}           # the live event, empty when none
var _ev_nodes: Array = []
var _label: Label
var _panel: PanelContainer
var _traps: Array = []             # {pos, dir, cd, best, label}
var _t := 0.0


func setup(w: Node3D) -> void:
	world = w
	_rng.randomize()
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.hud_panel(0.8))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	_panel.position.y = 112.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(_panel)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 26)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_label)
	_panel.visible = false
	_build_traps()


# ------------------------------------------------------------------ speed traps
func _build_traps() -> void:
	var K: int = world.K
	var carbon := StandardMaterial3D.new()
	carbon.albedo_color = Color(0.09, 0.095, 0.11)
	carbon.metallic = 0.5
	carbon.roughness = 0.45
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.95, 0.75, 0.1)
	yellow.roughness = 0.6
	for k in K:
		if k % 2 != 1:
			continue
		var fr: Array = world.road_frame(k, 0.5)
		var pos: Vector3 = fr[0]
		var dir: Vector3 = fr[1]
		var right := dir.cross(Vector3.UP).normalized()
		var basis := Basis(right, Vector3.UP, right.cross(Vector3.UP))
		pos.y = world.height_at(pos.x, pos.z)
		var root := Node3D.new()
		root.position = pos
		root.basis = basis
		world.add_child(root)
		# flat timing strip painted across the road (follows the cross-slope)
		var hl: float = world.height_at(pos.x - right.x * 9.0, pos.z - right.z * 9.0)
		var hr: float = world.height_at(pos.x + right.x * 9.0, pos.z + right.z * 9.0)
		var strip := MeshInstance3D.new()
		strip.mesh = TruckModel.cbox(Vector3(18.0, 0.06, 1.1), 0.02)
		strip.material_override = world._glow_mat(Color(1.0, 0.25, 0.15), 1.1)
		strip.position = Vector3(0, ((hl + hr) * 0.5 - pos.y) + 0.07, 0)
		strip.rotation.z = atan2(hr - hl, 18.0)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(strip)
		# roadside radar mast with a camera head, on the right verge
		var mx := 11.8
		var mh: float = world.height_at(pos.x + right.x * mx, pos.z + right.z * mx) - pos.y
		var mast := MeshInstance3D.new()
		mast.mesh = TruckModel.cbox(Vector3(0.32, 5.2, 0.32), 0.07)
		mast.material_override = carbon
		mast.position = Vector3(mx, mh + 2.6, 0)
		root.add_child(mast)
		var head := MeshInstance3D.new()
		head.mesh = TruckModel.cbox(Vector3(1.3, 0.8, 1.0), 0.14)
		head.material_override = carbon
		head.position = Vector3(mx - 0.5, mh + 5.4, 0)
		head.rotation_degrees = Vector3(12, -90, 0)
		root.add_child(head)
		var lens := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.2
		lm.bottom_radius = 0.2
		lm.height = 0.1
		lens.mesh = lm
		lens.material_override = world._glow_mat(Color(1.0, 0.1, 0.08), 3.0)
		lens.position = Vector3(mx - 1.18, mh + 5.35, 0)
		lens.rotation_degrees = Vector3(0, 0, 90)
		root.add_child(lens)
		var sign := MeshInstance3D.new()
		sign.mesh = TruckModel.cbox(Vector3(1.9, 1.3, 0.08), 0.03)
		sign.material_override = yellow
		sign.position = Vector3(mx + 0.5, mh + 3.4, -14.0)
		root.add_child(sign)
		var spost := MeshInstance3D.new()
		spost.mesh = TruckModel.cbox(Vector3(0.12, 3.0, 0.12), 0.02)
		spost.material_override = carbon
		spost.position = Vector3(mx + 0.5, mh + 1.5, -14.0)
		root.add_child(spost)
		var lab := Label3D.new()
		lab.text = "SPEED\nCAMERA"
		lab.font = UiTheme.display_font()
		lab.font_size = 56
		lab.pixel_size = 0.0075
		lab.modulate = Color(0.1, 0.08, 0.02)
		lab.outline_size = 0
		lab.double_sided = true
		lab.position = Vector3(mx + 0.5, mh + 3.4, -14.06)
		lab.rotation.y = PI
		root.add_child(lab)
		var rec := Label3D.new()
		rec.text = "BEST --"
		rec.font = UiTheme.display_font()
		rec.font_size = 48
		rec.pixel_size = 0.009
		rec.outline_size = 8
		rec.modulate = Color(1.0, 0.85, 0.4)
		rec.double_sided = true
		rec.position = Vector3(mx - 0.1, mh + 6.4, 0)
		root.add_child(rec)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.9, 0.8)
		lamp.omni_range = 40.0
		lamp.light_energy = 0.0
		lamp.position = Vector3(mx - 1.0, mh + 5.4, 0)
		root.add_child(lamp)
		_traps.append({"pos": pos, "dir": dir, "cd": 0.0, "best": 0.0, "label": rec, "lamp": lamp})


func _check_traps(delta: float, car: Node3D) -> void:
	for tr in _traps:
		tr["cd"] = maxf(0.0, float(tr["cd"]) - delta)
		var lamp: OmniLight3D = tr["lamp"]
		lamp.light_energy = maxf(0.0, lamp.light_energy - delta * 90.0)
		if float(tr["cd"]) > 0.0:
			continue
		var d: Vector3 = car.global_position - (tr["pos"] as Vector3)
		var along := d.dot(tr["dir"])
		var lateral := absf(d.dot((tr["dir"] as Vector3).cross(Vector3.UP).normalized()))
		if absf(along) < 2.2 and lateral < 9.5 and absf(d.y) < 5.0:
			tr["cd"] = 14.0
			(tr["lamp"] as OmniLight3D).light_energy = 14.0
			var kmh: float = car.speed_kmh
			if kmh < 60.0:
				world.toast("Speed trap: %d km/h - too slow to count" % int(kmh))
				continue
			var cash := int(maxf(0.0, kmh - 70.0) * 0.9)
			if kmh > float(tr["best"]):
				tr["best"] = kmh
				(tr["label"] as Label3D).text = "BEST %d" % int(kmh)
			_reward(cash, int(cash * 0.4), "SPEED TRAP  %d km/h" % int(kmh))
			Profile.stat_max("top_speed", kmh)


# ------------------------------------------------------------------ live events
func _process(delta: float) -> void:
	if world == null or world._local_car == null or not is_instance_valid(world._local_car):
		return
	var car: Node3D = world._local_car
	_t += delta
	_check_traps(delta, car)
	if str(Net.race["mode"]) != "free" or Net.ui_open:
		_panel.visible = false if _ev.is_empty() else _panel.visible
		return
	if _ev.is_empty():
		_panel.visible = false
		_gap -= delta
		if _gap <= 0.0:
			_start_event(car)
		return
	_update_event(delta, car)


func _pick_spot(car: Node3D, rmin: float, rmax: float, flat: bool) -> Vector3:
	for _try in 60:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(rmin, rmax)
		var x: float = car.global_position.x + cos(a) * r
		var z: float = car.global_position.z + sin(a) * r
		if Vector2(x, z).length() > world.HALF * 0.82:
			continue
		if not world._valid_spot(x, z):
			continue
		if flat and not world._ring_flat(x, z, 18.0, 2.2):
			continue
		return Vector3(x, world.height_at(x, z), z)
	return Vector3.ZERO


func _start_event(car: Node3D) -> void:
	_kind_i += 1
	if _kind_i % 2 == 1:
		var p := _pick_spot(car, 190.0, 420.0, false)
		if p == Vector3.ZERO:
			_gap = 6.0
			return
		_start_airdrop(p)
	else:
		var p2 := _pick_spot(car, 150.0, 320.0, true)
		if p2 == Vector3.ZERO:
			_gap = 6.0
			return
		_start_drift(p2)


func _clear_nodes() -> void:
	for n in _ev_nodes:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_ev_nodes.clear()


func _end_event(next_gap: float = -1.0) -> void:
	_ev = {}
	_clear_nodes()
	_panel.visible = false
	_gap = next_gap if next_gap > 0.0 else _rng.randf_range(GAP_MIN, GAP_MAX)


func _beam(p: Vector3, c: Color, h: float, r: float) -> Node3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.6
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	mi.mesh = cm
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/beam.gdshader")
	bm.set_shader_parameter("tint", c)
	mi.material_override = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p + Vector3(0, h * 0.5, 0)
	world.add_child(mi)
	_ev_nodes.append(mi)
	return mi


func markers() -> Array:
	if _ev.is_empty():
		return []
	var col: Color = _ev["color"]
	return [{"pos": _ev["pos"], "color": col, "label": str(_ev["title"]), "strong": true}]


# ---- airdrop
func _start_airdrop(p: Vector3) -> void:
	var crate := Node3D.new()
	world.add_child(crate)
	crate.position = p + Vector3(0, 95.0, 0)
	_ev_nodes.append(crate)
	var box := MeshInstance3D.new()
	box.mesh = TruckModel.cbox(Vector3(1.7, 1.3, 1.7), 0.12)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.85, 0.35, 0.08)
	bm.roughness = 0.55
	bm.metallic = 0.3
	box.material_override = bm
	box.position = Vector3(0, 0.65, 0)
	crate.add_child(box)
	var band := MeshInstance3D.new()
	band.mesh = TruckModel.cbox(Vector3(1.76, 0.18, 1.76), 0.05)
	band.material_override = world._glow_mat(Color(1.0, 0.85, 0.2), 1.6)
	band.position = Vector3(0, 0.8, 0)
	crate.add_child(band)
	var chute := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.6
	sm.height = 3.6
	sm.is_hemisphere = true
	chute.mesh = sm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.95, 0.93, 0.88)
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cmat.roughness = 0.9
	chute.material_override = cmat
	chute.position = Vector3(0, 5.2, 0)
	crate.add_child(chute)
	for i in 4:
		var rope := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.02
		rm.bottom_radius = 0.02
		rm.height = 5.2
		rope.mesh = rm
		rope.material_override = cmat
		var a := TAU * float(i) / 4.0
		rope.position = Vector3(cos(a) * 1.7, 2.9, sin(a) * 1.7)
		rope.rotation = Vector3(-sin(a) * 0.34, 0, cos(a) * 0.34)
		crate.add_child(rope)
	_beam(p, Color(1.0, 0.45, 0.15), 130.0, 1.2)
	_ev = {"kind": "air", "pos": p, "node": crate, "chute": chute, "left": 100.0, "landed": false, "color": Color(1.0, 0.55, 0.2), "title": "AIRDROP"}
	_announce("AIRDROP INBOUND", Color(1.0, 0.7, 0.3))


# ---- drift zone
func _start_drift(p: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 29.4
	tm.outer_radius = 30.0
	tm.rings = 64
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = world._glow_mat(Color(0.25, 0.85, 1.0), 2.4)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = p + Vector3(0, 0.5, 0)
	world.add_child(ring)
	_ev_nodes.append(ring)
	_beam(p, Color(0.25, 0.85, 1.0), 90.0, 1.0)
	_ev = {"kind": "drift", "pos": p, "left": 90.0, "pts": 0.0, "goal": 1800.0, "color": Color(0.3, 0.88, 1.0), "title": "DRIFT ZONE"}
	_announce("DRIFT ZONE OPEN", Color(0.4, 0.9, 1.0))


func _announce(text: String, c: Color) -> void:
	if world._feed != null:
		world._feed.push(text, c)
	world.toast(text)


func _update_event(delta: float, car: Node3D) -> void:
	_ev["left"] = float(_ev["left"]) - delta
	var pos: Vector3 = _ev["pos"]
	var flat := Vector2(car.global_position.x - pos.x, car.global_position.z - pos.z).length()
	_panel.visible = true
	if _ev["kind"] == "air":
		var crate: Node3D = _ev["node"]
		if not bool(_ev["landed"]):
			crate.position.y = maxf(pos.y, crate.position.y - 9.5 * delta)
			crate.rotation.y += delta * 0.3
			if crate.position.y <= pos.y + 0.01:
				_ev["landed"] = true
				(_ev["chute"] as Node3D).visible = false
				Fx.ring_pulse(world, pos + Vector3(0, 0.3, 0), Color(1.0, 0.7, 0.3), 7.0, 0.8)
		_label.text = "AIRDROP   %d m   %ds%s" % [int(flat), int(_ev["left"]), "" if bool(_ev["landed"]) else "   (landing)"]
		if bool(_ev["landed"]) and flat < 7.0 and absf(car.global_position.y - pos.y) < 6.0:
			var cash := 200 + _rng.randi_range(0, 140)
			_reward(cash, 80, "AIRDROP CLAIMED")
			car.boost_energy = car.BOOST_MAX
			car.grapple_energy = car.grap_max
			world.toast("Nitro and grapple refilled")
			_end_event()
			return
	else:
		var inside := flat < 30.0
		if inside and car.drifting:
			_ev["pts"] = float(_ev["pts"]) + car.speed_kmh * delta * 2.6
		_label.text = "DRIFT ZONE   %d / %d   %ds%s" % [int(_ev["pts"]), int(_ev["goal"]), int(_ev["left"]), "" if inside else "   (%d m)" % int(flat)]
		if float(_ev["pts"]) >= float(_ev["goal"]):
			_reward(350, 140, "DRIFT ZONE CLEARED")
			_end_event()
			return
	if float(_ev["left"]) <= 0.0:
		if _ev["kind"] == "drift" and float(_ev["pts"]) > 200.0:
			var part := int(float(_ev["pts"]) * 0.08)
			_reward(part, part / 3, "TIME UP  %d pts" % int(_ev["pts"]))
		else:
			world.toast("%s expired" % str(_ev["title"]).capitalize())
		_end_event()


func _reward(cash: int, xp: int, text: String) -> void:
	Profile.add_cash(cash, true)
	Profile.add_xp(xp, true)
	world._run_cash += cash
	world._run_xp += xp
	if world._feed != null:
		world._feed.push("%s   +$%d  +%d XP" % [text, cash, xp], Color(1.0, 0.85, 0.3))
