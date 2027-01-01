extends Node3D
## The 3D garage bay: workshop environment, glossy holo-floor, studio lighting, the truck on its dais with its upgrade hardware,
## a spring camera with authored shots per component, x-ray and upgrade animations. The UI (garage.gd) drives it.

const Teardown := preload("res://scripts/teardown.gd")
const Assets := preload("res://scripts/assets.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")
const TruckLook := preload("res://scripts/truck_look.gd")
const TruckAttach := preload("res://scripts/truck_attach.gd")
const Sfx := preload("res://scripts/sfx.gd")

signal shot_changed(id: String)

const FLOOR_Y := 0.03

## component id -> [hotspot empty, yaw (deg, 0 = in front of the truck, 90 = its right side), pitch, distance, fov, auto x-ray]
const SHOTS := {
	"hero": ["HS_Body", 36.0, 11.0, 9.6, 36.0, false],
	"front": ["HS_Body", 0.0, 5.0, 9.0, 36.0, false],
	"side": ["HS_Body", 90.0, 3.0, 8.6, 36.0, false],
	"rear": ["HS_Body", 180.0, 9.0, 9.0, 36.0, false],
	"top": ["HS_Body", 0.0, 80.0, 11.0, 36.0, false],
	"body": ["HS_Body", 34.0, 14.0, 8.8, 36.0, false],
	"engine": ["HS_Engine", 26.0, 46.0, 4.3, 42.0, true],
	"tyres": ["HS_Tyre", 66.0, 5.0, 3.7, 38.0, false],
	"susp": ["HS_Susp", 64.0, 12.0, 3.4, 44.0, true],
	"nitro": ["HS_Nitro", 158.0, 40.0, 3.4, 40.0, false],
	"winch": ["HS_Winch", 26.0, 12.0, 2.6, 42.0, false],
	"accent": ["HS_Accent", 20.0, 40.0, 6.4, 38.0, false],
	"trim": ["HS_Trim", 30.0, 10.0, 5.8, 38.0, false],
	"rims": ["HS_Rim", 90.0, 1.0, 3.2, 36.0, false],
	"caliper": ["HS_Rim", 84.0, 1.0, 2.5, 34.0, false],
	"lamps": ["HS_Lamps", 20.0, 5.0, 3.0, 38.0, false],
	"glow": ["HS_Glow", 70.0, 1.5, 7.0, 40.0, false],
}
const UP_IDX := {"engine": 0, "tyres": 1, "susp": 2, "nitro": 3, "winch": 4}

var camera: Camera3D
var def: Dictionary = {}
var look: Array = []
var truck: Node3D
var body: Node3D
var attach: Node3D
var mats: Dictionary = {}
var wheels: Dictionary = {}          # "FR" "FL" "RR" "RL" -> Node3D
var shot_id := "hero"
var xray_on := false

var _mirror: Node3D
var _xray_mat: ShaderMaterial
var _holo_mat: ShaderMaterial
var _xray_user := -1                 # -1 follow the shot, 0 forced off, 1 forced on
var _xray_tween: Tween
var _ghost: Array = []
var _grip_rings: Array = []
var _cyan_mat: StandardMaterial3D
var _glow_light: OmniLight3D
var _head_lights: Array = []
var _fx_light: OmniLight3D
var _t := 0.0
# spring camera
var _tgt := Vector3.ZERO
var _tgt_d := Vector3.ZERO
var _yaw := 36.0
var _yaw_d := 36.0
var _pitch := 11.0
var _pitch_d := 11.0
var _dist := 7.4
var _dist_d := 7.4
var _fov := 38.0
var _fov_d := 38.0
var _shot_dist := 7.4
var _shake := 0.0
var _punch := 0.0
var _idle := 0.0


func _ready() -> void:
	_xray_mat = ShaderMaterial.new()
	_xray_mat.shader = load("res://shaders/xray.gdshader")
	_holo_mat = ShaderMaterial.new()
	_holo_mat.shader = load("res://shaders/holo.gdshader")
	_build_environment()
	_build_lighting()
	camera = Camera3D.new()
	camera.current = true
	camera.near = 0.05
	camera.far = 60.0
	add_child(camera)
	_fx_light = OmniLight3D.new()
	_fx_light.light_energy = 0.0
	_fx_light.omni_range = 7.0
	_fx_light.light_cull_mask = 1
	add_child(_fx_light)


## See teardown.gd: without this Forward+ prints "material is null" when the garage is freed.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Teardown.release(self)


# ------------------------------------------------------------------ environment
func _emissive(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.vertex_color_use_as_albedo = false
	return m


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.03)
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.62, 0.68, 0.78)
	psm.sky_horizon_color = Color(0.55, 0.60, 0.68)
	psm.ground_horizon_color = Color(0.30, 0.32, 0.36)
	psm.ground_bottom_color = Color(0.05, 0.06, 0.08)
	psm.sky_energy_multiplier = 1.0
	sky.sky_material = psm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.40, 0.50)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.13, 0.18)
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.12
	we.environment = env
	add_child(we)
	var room: Node3D = Assets.instance("garage")
	if room == null:
		return
	_cyan_mat = _emissive(Color(0.1, 0.85, 1.0), 2.6)
	var swap := {
		"MAT_LightPanel": _emissive(Color(1.0, 0.93, 0.80), 3.5),
		"MAT_Cyan": _cyan_mat,
		"MAT_Magenta": _emissive(Color(0.9, 0.2, 1.0), 3.0),
		"MAT_Screen": _emissive(Color(0.1, 0.9, 0.8), 1.6),
	}
	Assets.dress(room, swap)
	var nodes: Array = []
	Assets._walk(room, nodes)
	for n in nodes:
		var mi := n as MeshInstance3D
		mi.layers = 3
		if mi.name == "Shell":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name == "Floor":
			var fm := StandardMaterial3D.new()
			fm.albedo_color = Color(0.045, 0.05, 0.06, 0.80)
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fm.metallic = 0.35
			fm.metallic_specular = 1.0
			fm.roughness = 0.07
			fm.cull_mode = BaseMaterial3D.CULL_BACK
			mi.material_override = fm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(room)
	# soft light shafts from the ceiling panels + floating dust motes
	var bm := Shader.new()
	bm.code = (load("res://shaders/beam.gdshader") as Shader).code
	for p in [Vector3(-2.7, 0, -4.6), Vector3(2.7, 0, -4.6), Vector3(-2.7, 0, 0.0), Vector3(2.7, 0, 0.0), Vector3(-2.7, 0, 4.6), Vector3(2.7, 0, 4.6)]:
		var b := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.25
		cm.bottom_radius = 2.0
		cm.height = 5.2
		cm.radial_segments = 20
		b.mesh = cm
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/beam.gdshader")
		b.material_override = sm
		b.position = Vector3(p.x, 2.9, p.z)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
	var motes := CPUParticles3D.new()
	motes.amount = 90
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(6.0, 2.4, 6.5)
	motes.position = Vector3(0, 2.6, 0)
	motes.gravity = Vector3(0, 0.02, 0)
	motes.initial_velocity_min = 0.02
	motes.initial_velocity_max = 0.12
	motes.direction = Vector3(0, 1, 0)
	motes.spread = 180.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	motes.mesh = qm
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.albedo_color = Color(0.7, 0.9, 1.0, 0.55)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	motes.material_override = mm
	add_child(motes)


func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 24, 0)
	sun.light_energy = 0.2
	sun.light_color = Color(0.75, 0.85, 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 26.0
	sun.light_cull_mask = 1
	add_child(sun)
	var key := SpotLight3D.new()
	key.position = Vector3(3.5, 5.6, 4.5)
	key.light_color = Color(1.0, 0.95, 0.86)
	key.light_energy = 4.6
	key.spot_range = 22.0
	key.spot_angle = 40.0
	key.spot_attenuation = 1.0
	key.shadow_enabled = true
	key.light_cull_mask = 1
	add_child(key)
	key.look_at_from_position(key.position, Vector3(0, 0.8, 0))
	for cfg in [[Vector3(-5.5, 3.4, -5.5), Color(0.30, 0.85, 1.0), 6.0], [Vector3(6.0, 3.0, -4.5), Color(0.85, 0.45, 1.0), 4.5]]:
		var rim := SpotLight3D.new()
		rim.position = cfg[0]
		rim.light_color = cfg[1]
		rim.light_energy = cfg[2]
		rim.spot_range = 18.0
		rim.spot_angle = 38.0
		rim.light_cull_mask = 1
		add_child(rim)
		rim.look_at_from_position(rim.position, Vector3(0, 0.8, 0))
	# ceiling fill for the room only (the truck ignores these layers)
	for z in [-5.0, 0.0, 5.0]:
		var o := OmniLight3D.new()
		o.position = Vector3(0, 5.0, z)
		o.omni_range = 13.0
		o.light_energy = 1.1
		o.light_color = Color(1.0, 0.92, 0.8)
		o.light_cull_mask = 2
		add_child(o)
	_glow_light = OmniLight3D.new()
	_glow_light.position = Vector3(0, 0.25, 0)
	_glow_light.omni_range = 4.6
	_glow_light.light_energy = 1.6
	_glow_light.light_cull_mask = 1
	add_child(_glow_light)


# ------------------------------------------------------------------ truck
func set_truck(idx: int, p_look: Array, animate: bool = true) -> void:
	look = p_look.duplicate()
	xray_on = false
	def = TruckDefs.get_def(idx)
	for n in [truck, _mirror]:
		if n != null:
			Teardown.release(n as Node)
			(n as Node).queue_free()
	for l in _head_lights:
		(l as Node).queue_free()
	_head_lights.clear()
	_grip_rings.clear()
	_ghost.clear()
	wheels = {}
	truck = Node3D.new()
	truck.position.y = FLOOR_Y
	add_child(truck)
	body = TruckDefs.build_body(def, Color.WHITE, look)
	body.position.y = float(def["wr"])
	truck.add_child(body)
	mats = body.get_meta("mats")
	attach = TruckAttach.build(def, mats, look, false)
	if attach != null:
		body.add_child(attach)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w := TruckDefs.wheel_visual(def, mats)
			w.position = Vector3(float(def["wx"]) * sx, float(def["wr"]), float(def["wz"]) * sz)
			if sx > 0.0:
				w.rotation.y = PI
			truck.add_child(w)
			wheels[("F" if sz > 0.0 else "R") + ("R" if sx > 0.0 else "L")] = w
	_build_grip_rings()
	# headlight beams
	var lay: Dictionary = body.get_meta("layout")
	for sx in [-1.0, 1.0]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(float(lay["hw"]) * 0.7 * sx, float(lay["ys"]) - 0.2, float(lay["zf"]) + 0.1)
		sl.rotation_degrees = Vector3(4, 180, 0)
		sl.spot_range = 14.0
		sl.spot_angle = 26.0
		sl.light_energy = 1.4
		sl.light_color = TruckLook.unpack(int(look[5]))
		sl.light_cull_mask = 3
		body.add_child(sl)
		_head_lights.append(sl)
	# reflection under the glossy floor
	_mirror = truck.duplicate()
	_mirror.position.y = -FLOOR_Y
	_mirror.scale = Vector3(1, -1, 1)
	for n in _walk_meshes(_mirror):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l in _lights_in(_mirror):
		l.queue_free()
	add_child(_mirror)
	_apply_internal_visibility()
	look_updated()
	go_shot(shot_id, true)
	if animate:
		_reveal()


func _walk_meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_walk_meshes(c))
	return out


func _lights_in(n: Node) -> Array:
	var out: Array = []
	if n is Light3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_lights_in(c))
	return out


func _shell_meshes() -> Array:
	var out: Array = []
	for c in body.get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out


func _build_grip_rings() -> void:
	var wr: float = def["wr"]
	var ww: float = def["ww"]
	for key in wheels.keys():
		var w: Node3D = wheels[key]
		for i in 5:
			var tm := TorusMesh.new()
			tm.inner_radius = wr - 0.004
			tm.outer_radius = wr + 0.018
			tm.rings = 48
			tm.ring_segments = 6
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			mi.rotation_degrees = Vector3(0, 0, 90)
			mi.position.x = [0.0, -0.22, 0.22, -0.11, 0.11][i] * ww * 1.2
			mi.material_override = mats["MAT_Core"]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			w.add_child(mi)
			_grip_rings.append([i, mi])


func look_updated() -> void:
	## Re-apply colours and levels from `look` without rebuilding anything.
	if mats.is_empty():
		return
	TruckLook.apply_look(mats, look)
	if attach != null:
		TruckAttach.set_levels(attach, look)
	var lv := TruckLook.level(look, 1)
	for r in _grip_rings:
		(r[1] as MeshInstance3D).visible = int(r[0]) < lv
	var gc := TruckLook.unpack(int(look[6]))
	_glow_light.light_color = gc
	_xray_mat.set_shader_parameter("rim_color", gc)
	for l in _head_lights:
		(l as SpotLight3D).light_color = TruckLook.unpack(int(look[5]))
	_apply_internal_visibility()


func _apply_internal_visibility() -> void:
	if attach == null:
		return
	var groups: Dictionary = attach.get_meta("groups", {})
	if groups.has(0):                       # engine: only visible through the x-ray shell
		var lv := TruckLook.level(look, 0)
		for tier in (groups[0] as Dictionary).keys():
			for mi in groups[0][tier]:
				(mi as MeshInstance3D).visible = xray_on and int(tier) <= lv


# ------------------------------------------------------------------ x-ray
func set_xray_user(v: int) -> void:
	_xray_user = v
	_update_xray()


func _update_xray() -> void:
	var auto: bool = bool((SHOTS[shot_id] as Array)[5])
	var want := auto if _xray_user < 0 else (_xray_user == 1)
	if want == xray_on:
		if want:
			_apply_shell(_xray_mat)
		return
	xray_on = want
	Sfx_play("xray")
	if _xray_tween != null:
		_xray_tween.kill()
	_xray_tween = create_tween()
	if want:
		_apply_shell(_xray_mat)
		_xray_mat.set_shader_parameter("strength", 0.0)
		_xray_tween.tween_method(func(v: float): _xray_mat.set_shader_parameter("strength", v), 0.0, 1.0, 0.55)
		_apply_internal_visibility()
	else:
		_xray_tween.tween_method(func(v: float): _xray_mat.set_shader_parameter("strength", v), 1.0, 0.0, 0.45)
		_xray_tween.tween_callback(func():
			if not xray_on:
				_apply_shell(null)
				_apply_internal_visibility())
	if shot_id == "susp":
		pass


func _apply_shell(m: Material) -> void:
	if body == null:
		return
	for mi in _shell_meshes():
		(mi as MeshInstance3D).material_override = m
	var ghost_wheels := (m != null and shot_id == "susp")
	for key in wheels.keys():
		for mi in _walk_meshes(wheels[key]):
			if (mi as MeshInstance3D).mesh is TorusMesh:
				continue
			(mi as MeshInstance3D).material_override = m if ghost_wheels else null


func _reveal() -> void:
	## Scan-in effect when a truck appears: x-ray fades out from a full hologram to the solid paint.
	_apply_shell(_xray_mat)
	if _xray_tween != null:
		_xray_tween.kill()
	_xray_tween = create_tween()
	_xray_mat.set_shader_parameter("strength", 1.0)
	_xray_tween.tween_method(func(v: float): _xray_mat.set_shader_parameter("strength", v), 1.0, 0.0, 0.9)
	_xray_tween.tween_callback(func():
		if not xray_on:
			_apply_shell(null))
	_update_xray_after_reveal()


func _update_xray_after_reveal() -> void:
	xray_on = false
	_update_xray()


func Sfx_play(key: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_sound(key)
	p.volume_db = -8.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


# ------------------------------------------------------------------ camera
func _shot_target(hs_key: String) -> Vector3:
	var hs: Dictionary = attach.get_meta("hs") if attach != null else {}
	var p: Vector3 = hs.get(hs_key, Vector3.ZERO)
	if hs_key == "HS_Body":
		p.y -= 0.35
	return body.global_transform * p


func go_shot(id: String, instant: bool = false) -> void:
	if not SHOTS.has(id) or body == null:
		return
	var changed := id != shot_id
	shot_id = id
	var s: Array = SHOTS[id]
	var sc := pow(float((def["body"] as Vector3).z) / 4.0, 0.55)
	_tgt_d = _shot_target(s[0])
	_yaw_d = s[1]
	_pitch_d = s[2]
	_shot_dist = float(s[3]) * sc
	_dist_d = _shot_dist
	_fov_d = s[4]
	_idle = 0.0
	if instant:
		_tgt = _tgt_d
		_yaw = _yaw_d
		_pitch = _pitch_d
		_dist = _dist_d
		_fov = _fov_d
	else:
		# take the shortest way round
		_yaw = _yaw_d + wrapf(_yaw - _yaw_d, -180.0, 180.0)
	_update_xray()
	if changed:
		shot_changed.emit(id)


func orbit(dx: float, dy: float) -> void:
	_yaw_d -= dx * 0.30
	_pitch_d = clampf(_pitch_d + dy * 0.22, -4.0, 86.0)
	_idle = 0.0


func zoom(step: float) -> void:
	_dist_d = clampf(_dist_d * (1.0 - step * 0.09), _shot_dist * 0.5, _shot_dist * 1.6)
	_idle = 0.0


func shake(a: float) -> void:
	_shake = maxf(_shake, a)


func punch(d: float) -> void:
	_punch = d


func _process(delta: float) -> void:
	_t += delta
	if camera == null or body == null:
		return
	if shot_id == "hero" or shot_id == "body":
		_idle += delta
		if _idle > 5.0:
			_yaw_d += 7.0 * delta
	var k := 1.0 - exp(-delta * 5.5)
	_tgt = _tgt.lerp(_tgt_d, k)
	_yaw = lerpf(_yaw, _yaw_d, k)
	_pitch = lerpf(_pitch, _pitch_d, k)
	_dist = lerpf(_dist, _dist_d, k)
	_fov = lerpf(_fov, _fov_d, k)
	_punch = lerpf(_punch, 0.0, 1.0 - exp(-delta * 4.0))
	_shake = lerpf(_shake, 0.0, 1.0 - exp(-delta * 5.0))
	var yr := deg_to_rad(_yaw)
	var pr := deg_to_rad(_pitch)
	var d := _dist - _punch
	var pos := _tgt + Vector3(sin(yr) * cos(pr), sin(pr), cos(yr) * cos(pr)) * d
	pos.x = clampf(pos.x, -8.8, 8.8)
	pos.z = clampf(pos.z, -11.2, 11.2)
	pos.y = clampf(pos.y, 0.25, 5.2)
	if _shake > 0.002:
		pos += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * _shake * 0.12
	camera.global_position = pos
	camera.look_at(_tgt, Vector3.UP)
	camera.fov = _fov
	if _cyan_mat != null:
		_cyan_mat.emission_energy_multiplier = 2.4 + 0.8 * sin(_t * 1.7)
	if _glow_light != null:
		_glow_light.light_energy = 1.3 + 0.35 * sin(_t * 2.1)
	var gc := TruckLook.unpack(int(look[6])) if look.size() == TruckLook.N else Color(0.1, 0.85, 1.0)
	_holo_mat.set_shader_parameter("tint", gc)


# ------------------------------------------------------------------ hotspots
func marker_world(comp: String) -> Vector3:
	var lay: Dictionary = body.get_meta("layout")
	var hs: Dictionary = attach.get_meta("hs") if attach != null else {}
	var wx: float = def["wx"]
	var wz: float = def["wz"]
	var wr: float = def["wr"]
	var ww: float = def["ww"]
	var p := Vector3.ZERO
	match comp:
		"body": p = Vector3(0, float(lay["roof_y"]) + 0.12, (float(lay["zc0"]) + float(lay["zc1"])) * 0.5)
		"engine": p = Vector3(0, float(lay["ys"]) + 0.12, (hs.get("HS_Engine", Vector3.ZERO) as Vector3).z)
		"tyres": p = Vector3(wx, 0.05, wz + wr)
		"susp": p = Vector3(wx + 0.05, wr * 1.16, wz)
		"nitro": p = (hs.get("HS_Nitro", Vector3.ZERO) as Vector3) + Vector3(0, 0.26, 0)
		"winch": p = (hs.get("HS_Winch", Vector3.ZERO) as Vector3) + Vector3(0, 0.12, 0.18)
		"accent": p = (hs.get("HS_Accent", Vector3.ZERO) as Vector3) + Vector3(0, 0.06, 0)
		"trim": p = hs.get("HS_Trim", Vector3.ZERO)
		"rims": p = Vector3(wx + ww * 0.5 + 0.03, -wr * 0.05, wz)
		"caliper": p = Vector3(wx + ww * 0.5 + 0.03, wr * 0.36, wz)
		"lamps": p = hs.get("HS_Lamps", Vector3.ZERO)
		"glow": p = hs.get("HS_Glow", Vector3.ZERO)
	return body.global_transform * p


## comp id -> [screen position, facing 0..1] for the UI marker layer.
func marker_screen(comp: String) -> Array:
	var wp := marker_world(comp)
	if camera.is_position_behind(wp):
		return [Vector2(-999, -999), 0.0]
	var c := truck.global_position + Vector3(0, 0.9, 0)
	var to_cam := (camera.global_position - c).normalized()
	var out := (wp - c).normalized()
	return [camera.unproject_position(wp), clampf(out.dot(to_cam) * 0.5 + 0.55, 0.0, 1.0)]


# ------------------------------------------------------------------ upgrade previews + animation
func ghost(up_idx: int, on: bool) -> void:
	## Hologram of the NEXT tier of an upgrade (shown while hovering the upgrade button).
	for mi in _ghost:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_override = null
	_ghost.clear()
	if attach != null:
		TruckAttach.set_levels(attach, look)
		_apply_internal_visibility()
	if not on or attach == null:
		return
	var groups: Dictionary = attach.get_meta("groups", {})
	if not groups.has(up_idx):
		return
	_ghost_tier = TruckLook.level(look, up_idx) + 1
	if _ghost_tier > 5 or not (groups[up_idx] as Dictionary).has(_ghost_tier):
		return
	_holo_mat.set_shader_parameter("strength", 0.9)
	for mi in groups[up_idx][_ghost_tier]:
		(mi as MeshInstance3D).visible = true
		(mi as MeshInstance3D).material_override = _holo_mat
		_ghost.append(mi)


var _ghost_tier := 0


func play_upgrade(comp: String, new_level: int, text: String) -> void:
	var up: int = UP_IDX[comp]
	look[TruckLook.LV + up] = new_level
	ghost(up, false)
	TruckAttach.set_levels(attach, look)
	_apply_internal_visibility()
	look_updated()
	# materialise the new tier from a hologram
	var groups: Dictionary = attach.get_meta("groups", {})
	if groups.has(up) and (groups[up] as Dictionary).has(new_level):
		for mi in groups[up][new_level]:
			(mi as MeshInstance3D).visible = true
			(mi as MeshInstance3D).material_override = _holo_mat
			var tw := create_tween()
			_holo_mat.set_shader_parameter("strength", 1.0)
			tw.tween_method(func(v: float): _holo_mat.set_shader_parameter("strength", v), 1.0, 0.0, 0.9)
			tw.tween_callback(func():
				if is_instance_valid(mi):
					(mi as MeshInstance3D).material_override = null)
	var gc := TruckLook.unpack(int(look[6]))
	var pos := marker_world(comp)
	_burst(pos, gc, text)
	shake(1.0)
	punch(0.35)
	Sfx_play("upgrade")


func burst_paint(comp: String) -> void:
	## Small sparkle when a colour is applied.
	_burst(marker_world(comp), Color(1, 1, 1), "", true)


func _burst(pos: Vector3, c: Color, text: String, small: bool = false) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.emitting = true
	sp.amount = 28 if small else 90
	sp.lifetime = 1.1 if small else 1.5
	sp.explosiveness = 1.0
	sp.direction = Vector3.UP
	sp.spread = 180.0
	sp.initial_velocity_min = 0.8 if small else 1.8
	sp.initial_velocity_max = 2.0 if small else 4.6
	sp.gravity = Vector3(0, -2.6, 0)
	sp.scale_amount_min = 0.6
	sp.scale_amount_max = 1.4
	var sm := SphereMesh.new()
	sm.radius = 0.02
	sm.height = 0.04
	sm.radial_segments = 6
	sm.rings = 3
	sp.mesh = sm
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = c.lerp(Color.WHITE, 0.4)
	sp.material_override = pm
	root.add_child(sp)
	if not small:
		for i in 2:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.46
			tm.outer_radius = 0.5
			tm.rings = 40
			tm.ring_segments = 6
			ring.mesh = tm
			var rm := ShaderMaterial.new()
			rm.shader = load("res://shaders/holo.gdshader")
			rm.set_shader_parameter("tint", c)
			rm.set_shader_parameter("strength", 1.6)
			ring.material_override = rm
			ring.rotation_degrees = Vector3(0, 0, 0) if i == 0 else Vector3(90, 0, 0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(ring)
			var tw := create_tween().set_parallel(true)
			tw.tween_property(ring, "scale", Vector3.ONE * (3.6 + i * 1.4), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tw.tween_method(func(v: float): rm.set_shader_parameter("strength", v), 1.6, 0.0, 0.9)
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.16
		cm.height = 5.0
		beam.mesh = cm
		var bm := ShaderMaterial.new()
		bm.shader = load("res://shaders/holo.gdshader")
		bm.set_shader_parameter("tint", c)
		bm.set_shader_parameter("strength", 1.2)
		beam.material_override = bm
		beam.position.y = 2.2
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(beam)
		var tw2 := create_tween().set_parallel(true)
		tw2.tween_property(beam, "scale", Vector3(0.1, 1.0, 0.1), 0.8).set_ease(Tween.EASE_IN)
		tw2.tween_method(func(v: float): bm.set_shader_parameter("strength", v), 1.2, 0.0, 0.8)
		_fx_light.global_position = pos + Vector3(0, 0.4, 0)
		_fx_light.light_color = c
		_fx_light.light_energy = 7.0
		create_tween().tween_property(_fx_light, "light_energy", 0.0, 0.9)
	if text != "":
		var lb := Label3D.new()
		lb.text = text
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.font_size = 64
		lb.pixel_size = 0.0036
		lb.outline_size = 18
		lb.modulate = Color(1, 1, 1, 1)
		lb.outline_modulate = Color(0.02, 0.05, 0.08, 0.9)
		lb.position = Vector3(0, 0.5, 0)
		root.add_child(lb)
		var tw3 := create_tween().set_parallel(true)
		tw3.tween_property(lb, "position:y", 1.9, 1.5).set_ease(Tween.EASE_OUT)
		tw3.tween_property(lb, "modulate:a", 0.0, 0.5).set_delay(1.0)
	get_tree().create_timer(2.4).timeout.connect(root.queue_free)
