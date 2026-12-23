extends VehicleBody3D
## 4x4 truck. The owner's PC simulates the physics; other PCs show a smoothed copy.

const TruckDefs := preload("res://scripts/truck_defs.gd")
const TruckLook := preload("res://scripts/truck_look.gd")
const TruckAttach := preload("res://scripts/truck_attach.gd")
const CamRig := preload("res://scripts/cam_rig.gd")
const EngineSound := preload("res://scripts/engine_sound.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Tracks := preload("res://scripts/tracks.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Fx := preload("res://scripts/fx.gd")
const Prof := preload("res://scripts/prof.gd")

signal perfect_start
signal landed(air_time: float, spin: float)   # after a real jump (local truck only); spin = radians rotated in the air

var def: Dictionary = {}
var truck_idx: int = 1
var color_idx: int = 0
var peer_id: int = 1
var driver_name: String = "Driver"
var low_range: bool = false
var is_local: bool = false
var is_bot: bool = false              # AI racer (solo races): full physics on this PC, inputs from the world
var bot_in := Vector3.ZERO            # x = throttle, y = brake, z = steering
var bot_boost := false
var locked: bool = false            # held on the grid during a race countdown
var force_reel: bool = false
var world: Node = null
var spawn_xform: Transform3D = Transform3D.IDENTITY
var speed_kmh: float = 0.0
var winch_kind: int = -1                   # -1 idle, 2 grapple out (flying or hooked)

var cam: Camera3D
var surface_id: int = 0
var _body_vis: Node3D
var _windscreen: Node3D
var _cockpit: Node3D
var _cluster: Label3D
var _steer_mesh: Node3D
var _wheels: Array = []
var lights_on: bool = false
var braking: bool = false
var gear: int = 1
var rpm: float = 0.22
var _vis_wheels: Array = []
var _spin := 0.0
var _steer_vis := 0.0
var _spots: Array = []
var _dust: Array = []
var _dust_surf := -1
var _prev_vel := Vector3.ZERO
var _surf_t := 0.0
var _grounded := true
var _engine: Node
var _sfx: AudioStreamPlayer3D
var _thr_now := 0.0
static var _dust_mesh: QuadMesh
var _base_slip: float = 3.0
var _last_seq: int = -1
var _has_state := false
var _t_pos := Vector3.ZERO
var _t_rot := Quaternion.IDENTITY
var _t_vel := Vector3.ZERO
var _since := 0.0
var _net_tick := 0
var _air_t := 0.0
var _tracks: Node3D
var _paint: StandardMaterial3D
var _paint_base := Color.WHITE
var _paint_rough := 0.34
var _paint_coat := 0.7
var _dirt := 0.0
var _dirt_shown := -1.0
var _dirt_t := 0.0
var _splash_t := 0.0
var _splash_snd_t := 0.0
var _in_water := false
var _wade_t := 0.0
var _tag: Label3D
# --- boost + air control (v2.1)
const BOOST_MAX := 100.0
const BOOST_DRAIN := 34.0
const BOOST_REGEN := 7.0
var boost_energy := BOOST_MAX
var boosting := false
var _boost_idle := 0.0
var _boost_fx: GPUParticles3D
var _boost_snd_t := 0.0
var _in_pitch := 0.0
var _in_roll := 0.0
var _air_rot := 0.0
# --- career upgrades (local truck) + v3 mechanics
var draft := 0.0                    # 0..1 slipstream strength, set by the world
var _up_e := 1.0
var _up_steer := 1.0
var _boost_drain_k := 1.0
var _boost_regen_k := 1.0
var _hold_t := 0.0
var _was_locked := false
var _stuck_flip_t := 0.0
var _rwd := false
var _rear_k := 1.0
var _steer_in := 0.0
var _hb := false
var _hb_t := 0.0
var _drift_armed := false      # a drift only exists after the handbrake kicked it off; ordinary cornering never drifts
var _disarm_t := 0.0
var _drift_t := 0.0
var _drift_grace := 0.0
var drift_boost_flash := 0.0
var drifting := false
var _land_grace := 0.0
var _land_hspeed := 0.0
var _air_vel := Vector3.ZERO
var _air_start := Vector3.ZERO
var last_jump_dist := 0.0


var look: Array = []
var _look_mats: Dictionary = {}


func configure(truck: int, color: int, p_look: Variant = null) -> void:
	truck_idx = clampi(truck, 0, TruckDefs.TRUCKS.size() - 1)
	color_idx = clampi(color, 0, TruckDefs.COLORS.size() - 1)
	def = TruckDefs.get_def(truck_idx)
	look = TruckLook.sanitize(p_look, color_idx)


func loadout() -> Array:
	return [truck_idx, color_idx, look]


func _ready() -> void:
	if def.is_empty():
		configure(1, 0)
	mass = float(def["mass"])
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.5, 0)
	can_sleep = false
	continuous_cd = true
	collision_layer = 2   # cars live on layer 2; terrain/props on layer 1 (the camera ray only sees layer 1)
	collision_mask = 3
	_base_slip = float(def["grip"])

	var body: Vector3 = def["body"]
	var cab: Vector3 = def["cab"]
	var cy := TruckDefs.chassis_y(def)
	var s1 := CollisionShape3D.new()
	var b1 := BoxShape3D.new()
	b1.size = body
	s1.shape = b1
	s1.position = Vector3(0, cy, 0)
	add_child(s1)
	var s2 := CollisionShape3D.new()
	var b2 := BoxShape3D.new()
	b2.size = cab
	s2.shape = b2
	s2.position = Vector3(0, cy + body.y * 0.5 + cab.y * 0.5, float(def["cab_z"]))
	add_child(s2)


func setup(id: int, p_name: String, xform: Transform3D) -> void:
	peer_id = id
	driver_name = p_name
	name = "Car_%d" % id
	spawn_xform = xform
	global_transform = xform
	is_local = (id == Net.my_id()) and id >= 0
	if is_local:
		_up_e = Profile.engine_mult(truck_idx)
		_base_slip = float(def["grip"]) * Profile.grip_mult(truck_idx)
		_up_steer = 1.0 + 0.03 * float(Profile.susp_level(truck_idx))
		_boost_drain_k = 1.0 - 0.07 * float(Profile.nitro_level(truck_idx))
		_boost_regen_k = 1.0 + 0.14 * float(Profile.nitro_level(truck_idx))
		var wl := float(Profile.winch_level(truck_idx))
		grap_max = GRAP_MAX * (1.0 + 0.12 * wl)
		grapple_energy = grap_max
		_grap_pull = GRAP_PULL_SPEED * (1.0 + 0.06 * wl)
		_grap_regen = GRAP_REGEN * (1.0 + 0.15 * wl)
		_grap_cd = GRAP_COOLDOWN * (1.0 - 0.08 * wl)
		_grap_drain = GRAP_REEL_DRAIN * (1.0 - 0.06 * wl)
	_body_vis = TruckDefs.build_body(def, TruckDefs.COLORS[color_idx], look)
	add_child(_body_vis)
	_look_mats = _body_vis.get_meta("mats", {})
	TruckAttach.add_external(_body_vis, def, _look_mats, look)
	_windscreen = _body_vis.get_node_or_null("Windscreen")
	var wx: float = def["wx"]
	var wz: float = def["wz"]
	if is_local or is_bot:
		_rwd = int(def["style"]) <= 1        # Scout and Ranger are rear-drive (tail-happy); Hauler and Crawler stay four-wheel drive
		_add_wheel(-wx, wz, true)
		_add_wheel(wx, wz, true)
		_add_wheel(-wx, -wz, false)
		_add_wheel(wx, -wz, false)
	else:
		_add_vis_wheel(-wx, wz, true)
		_add_vis_wheel(wx, wz, true)
		_add_vis_wheel(-wx, -wz, false)
		_add_vis_wheel(wx, -wz, false)
	_build_lights()
	_build_dust()
	_build_boost_fx()
	_tracks = Tracks.new()
	add_child(_tracks)
	_tracks.setup(def)
	_paint = _body_vis.get_meta("paint_mat", null)
	if _paint != null:
		_paint_base = _paint.albedo_color
		_paint_rough = _paint.roughness
		_paint_coat = _paint.clearcoat
	_engine = EngineSound.new()
	add_child(_engine)
	_engine.setup(not is_local, self)
	_sfx = AudioStreamPlayer3D.new()
	_sfx.max_distance = 120.0
	_sfx.unit_size = 10.0
	add_child(_sfx)
	if is_local:
		_build_cockpit()
		cam = CamRig.new()
		add_child(cam)
		cam.setup(self, world)
	elif not is_bot:
		freeze = true
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		var tag := Label3D.new()
		tag.text = driver_name
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0, 2.8, 0)
		tag.pixel_size = 0.012
		tag.font_size = 48
		tag.outline_size = 12
		tag.no_depth_test = true
		add_child(tag)
		_tag = tag


func _add_wheel(x: float, z: float, steer: bool) -> void:
	var wr: float = def["wr"]
	var w := VehicleWheel3D.new()
	w.position = Vector3(x, TruckDefs.mount_y(def), z)
	w.use_as_traction = (not steer) or not _rwd
	w.use_as_steering = steer
	w.wheel_radius = wr
	w.wheel_rest_length = wr * 0.94
	w.suspension_travel = float(def["travel"])
	w.suspension_stiffness = float(def["stiff"]) * (1.0 + 0.04 * float(Profile.susp_level(truck_idx)))
	w.suspension_max_force = float(def["mass"]) * 13.0
	var sk := sqrt(float(def["stiff"]) * (1.0 + 0.04 * float(Profile.susp_level(truck_idx))))
	w.damping_compression = 0.26 * 2.0 * sk     # critically-damped-ish: the old 3.8 rebound made trucks pogo over bumps
	w.damping_relaxation = 0.48 * 2.0 * sk
	w.wheel_friction_slip = float(def["grip"])
	w.wheel_roll_influence = 0.08
	w.add_child(TruckDefs.wheel_visual(def, _look_mats))
	add_child(w)
	_wheels.append(w)


func _add_vis_wheel(x: float, z: float, front: bool) -> void:
	# other players' trucks have no vehicle physics here, so wheels are driven by hand (spin + steer)
	var n := TruckDefs.wheel_visual(def, _look_mats)
	n.position = Vector3(x, 0.0, z)
	add_child(n)
	_vis_wheels.append({"node": n, "front": front})


func _build_lights() -> void:
	var body: Vector3 = def["body"]
	var cy := TruckDefs.chassis_y(def)
	for sx in [-1.0, 1.0]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(sx * body.x * 0.34, cy + 0.14, body.z * 0.5 + 0.12)
		sl.rotation_degrees = Vector3(4, 180, 0)
		sl.spot_range = 48.0
		sl.spot_angle = 34.0
		sl.spot_attenuation = 0.8
		sl.light_energy = 3.2
		sl.light_color = Color(1.0, 0.95, 0.82)
		sl.visible = false
		add_child(sl)
		_spots.append(sl)


func play_horn() -> void:
	_sfx.stream = Sfx.horn()
	_sfx.volume_db = 2.0
	_sfx.play()


func play_thud(strength: float) -> void:
	if _sfx.playing and _sfx.stream == Sfx.horn():
		return
	_sfx.stream = Sfx.thud()
	_sfx.volume_db = lerpf(-14.0, 3.0, strength)
	_sfx.play()


func set_lights(on: bool) -> void:
	lights_on = on
	for sl in _spots:
		(sl as Node3D).visible = on
	if _body_vis != null and _body_vis.has_meta("head_mat"):
		(_body_vis.get_meta("head_mat") as StandardMaterial3D).emission_energy_multiplier = 2.2 if on else 0.9


func set_braking(on: bool) -> void:
	if on == braking:
		return
	braking = on
	if _body_vis != null and _body_vis.has_meta("tail_mat"):
		(_body_vis.get_meta("tail_mat") as StandardMaterial3D).emission_energy_multiplier = 3.2 if on else 0.5


static func _get_dust_mesh() -> QuadMesh:
	if _dust_mesh == null:
		_dust_mesh = QuadMesh.new()
		_dust_mesh.size = Vector2(1, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.vertex_color_use_as_albedo = true
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		m.albedo_texture = gt
		_dust_mesh.material = m
	return _dust_mesh


## Rear flames while boosting (also shown on other players' trucks through the car-state flags).
func _build_boost_fx() -> void:
	var gp := GPUParticles3D.new()
	gp.amount = 26
	gp.lifetime = 0.3
	gp.local_coords = true
	gp.emitting = false
	gp.draw_pass_1 = Fx.glow_quad()
	gp.visibility_aabb = AABB(Vector3(-3, -2, -6), Vector3(6, 4, 8))
	gp.position = Vector3(0, 0.45, -float(def["wz"]) - 1.15)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.05, -1)
	pm.spread = 9.0
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 9.5
	pm.scale_min = 0.28
	pm.scale_max = 0.55
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	ramp.colors = PackedColorArray([Color(0.7, 0.9, 1.0, 1.0), Color(1.0, 0.8, 0.35, 0.95), Color(1.0, 0.38, 0.1, 0.55), Color(0.4, 0.1, 0.05, 0.0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	gp.process_material = pm
	add_child(gp)
	_boost_fx = gp


func _build_dust() -> void:
	var wx: float = def["wx"]
	var wz: float = def["wz"]
	var wr: float = def["wr"]
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var gp := GPUParticles3D.new()
			gp.amount = 22
			gp.lifetime = 0.9
			gp.local_coords = false
			gp.emitting = false
			gp.draw_pass_1 = _get_dust_mesh()
			gp.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 8, 16))
			gp.position = Vector3(sx * wx, -wr + 0.12, sz * wz - 0.2)
			var pm := ParticleProcessMaterial.new()
			pm.direction = Vector3(0, 1, -0.3)
			pm.spread = 40.0
			pm.initial_velocity_min = 0.8
			pm.initial_velocity_max = 3.4
			pm.gravity = Vector3(0, -1.6, 0)
			pm.damping_min = 0.8
			pm.damping_max = 1.8
			pm.scale_min = 0.9
			pm.scale_max = 2.1
			var ramp := Gradient.new()
			ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
			ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
			var rt := GradientTexture1D.new()
			rt.gradient = ramp
			pm.color_ramp = rt
			pm.color = Color(0.6, 0.55, 0.45)
			gp.process_material = pm
			add_child(gp)
			_dust.append(gp)


func _dust_color(id: int) -> Color:
	match id:
		1: return Color(0.24, 0.17, 0.11)
		2, 5: return Color(0.95, 0.97, 1.0)
		3: return Color(0.86, 0.73, 0.5)
		4: return Color(0.6, 0.58, 0.56)
		6: return Color(0.7, 0.62, 0.5)
		7: return Color(0.72, 0.6, 0.44)
		8: return Color(0.62, 0.4, 0.28)
	return Color(0.52, 0.5, 0.38)


func _update_dust(speed_ms: float, surf: int, grounded: bool, slip: float = 0.0) -> void:
	var on := Settings.particles_on() and grounded and (speed_ms > 5.0 or slip > 2.5)
	var ratio := clampf(speed_ms / 16.0 + slip / 9.0, 0.15, 1.0)
	for gp in _dust:
		var g: GPUParticles3D = gp
		g.emitting = on
		g.amount_ratio = ratio
		if surf != _dust_surf:
			(g.process_material as ParticleProcessMaterial).color = _dust_color(surf)
	_dust_surf = surf


## Visual-only extras shared by local and remote trucks: tyre tracks, mud build-up, water splash.
func _update_extras(delta: float, speed: float, grounded: bool) -> void:
	if _boost_fx != null:
		var on := boosting and Settings.particles_on()
		if _boost_fx.emitting != on:
			_boost_fx.emitting = on
	if _tracks != null:
		_tracks.update(delta, global_transform, grounded, speed, surface_id)
	var wl: float = world.water_level if world != null else -999.0
	var in_water := global_position.y < wl + 0.3
	# mud / dirt builds up on soft ground and washes off in water
	if in_water:
		_dirt = maxf(0.0, _dirt - delta * 0.45)
	elif grounded and speed > 3.0:
		var gain := 0.0
		if surface_id == 1 or surface_id == 8:
			gain = 0.035
		elif surface_id == 3 or surface_id == 6:
			gain = 0.012
		_dirt = minf(1.0, _dirt + gain * delta * clampf(speed / 12.0, 0.2, 1.5))
	_dirt_t -= delta
	if _dirt_t <= 0.0:
		_dirt_t = 0.3
		if _paint != null and absf(_dirt - _dirt_shown) > 0.015:
			_dirt_shown = _dirt
			_paint.albedo_color = _paint_base.lerp(_paint_base * Color(0.5, 0.38, 0.28), _dirt * 0.8)
			_paint.roughness = lerpf(_paint_rough, 0.92, _dirt)
			_paint.clearcoat = _paint_coat * (1.0 - _dirt)
	# splash while ploughing through water. In/out uses hysteresis so bobbing on the surface cannot retrigger the sound.
	_splash_t -= delta
	_splash_snd_t -= delta
	var was_in := _in_water
	if _in_water:
		_in_water = global_position.y < wl + 0.65
	else:
		_in_water = global_position.y < wl + 0.2
	if _in_water and speed > 3.0 and Settings.fx_level() >= 1 and world != null:
		if _splash_t <= 0.0:
			_splash_t = 0.2
			var at := Vector3(global_position.x, wl + 0.1, global_position.z) + global_transform.basis.z * 1.6
			Fx.splash(world, at, clampf(speed / 12.0, 0.3, 1.5))
	# one splash when entering at speed, then only a soft, rare wade sound (no more machine-gun "pak pak pak")
	if _sfx != null and _splash_snd_t <= 0.0 and speed > 4.0:
		var loud := 0.0
		if _in_water and not was_in:
			loud = 1.0
		elif _in_water and speed > 9.0 and _splash_snd_t < -1.6:
			loud = 0.35
		if loud > 0.0:
			_splash_snd_t = 0.8 if loud >= 1.0 else 0.0
			_sfx.stream = Sfx.get_sound("splash")
			_sfx.pitch_scale = randf_range(0.85, 1.1)
			_sfx.volume_db = linear_to_db(maxf(0.001, float(Settings.v("sfx")))) - 2.0 + (0.0 if loud >= 1.0 else -9.0)
			_sfx.play()
			if loud < 1.0:
				_splash_snd_t = 0.0
			_splash_snd_t = maxf(_splash_snd_t, 0.0)
			_wade_t = 0.0


func _update_gearbox(thr: float, fwd_speed: float, top_speed: float) -> void:
	var ratio := clampf(absf(fwd_speed) / top_speed, 0.0, 1.0)
	if fwd_speed < -0.8:
		gear = -1
		rpm = lerpf(rpm, clampf(0.25 + absf(fwd_speed) / 12.0 * 0.6, 0.2, 1.0), 0.25)
		return
	var g := clampi(int(ratio * 5.0) + 1, 1, 5)
	var frac := ratio * 5.0 - float(g - 1)
	gear = g
	var target := 0.22 + 0.66 * clampf(frac, 0.0, 1.0) + 0.1 * thr
	rpm = lerpf(rpm, clampf(target, 0.18, 1.0), 0.25)


func _cmat(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _cp(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Interior: dashboard with a live digital cluster, steering wheel, seats, pillars, mirror, door cards, headliner.
func _build_cockpit() -> void:
	_cockpit = Node3D.new()
	_cockpit.visible = false
	add_child(_cockpit)
	var L: Dictionary = _body_vis.get_meta("layout", {})
	if L.is_empty():
		return
	var ys: float = L["ys"]
	var roof: float = L["roof_y"]
	var z1: float = L["zc1"]
	var z0: float = L["zc0"]
	var cwb: float = L["cwb"]
	var cwt: float = L["cwt"]
	var TM := preload("res://scripts/truck_model.gd")
	var plastic := _cmat(Color(0.07, 0.07, 0.08), 0.8)
	var leather := _cmat(Color(0.13, 0.10, 0.09), 0.65)
	var trim := _cmat(Color(0.35, 0.36, 0.40), 0.3, 0.9)
	var accent := _cmat(Color(0.85, 0.3, 0.1), 0.6)
	var cx := -0.36                                  # driver sits on the right-hand side (+X is the truck's left)
	# dashboard: rounded slab, hooded binnacle, centre stack
	_cp(_cockpit, TM.cbox(Vector3(cwb * 1.9, 0.30, 0.52), 0.09), plastic, Vector3(0, ys + 0.13, z1 - 0.30))
	_cp(_cockpit, TM.cbox(Vector3(cwb * 1.9, 0.05, 0.42), 0.02), leather, Vector3(0, ys + 0.30, z1 - 0.33))
	_cp(_cockpit, TM.cbox(Vector3(0.62, 0.20, 0.26), 0.06), plastic, Vector3(cx, ys + 0.36, z1 - 0.30), Vector3(-14, 0, 0))
	var screen := _cp(_cockpit, TM.cbox(Vector3(0.52, 0.12, 0.012), 0.01), _cmat(Color(0.02, 0.03, 0.04), 0.2), Vector3(cx, ys + 0.34, z1 - 0.435), Vector3(-14, 180, 0))
	_cp(_cockpit, TM.cbox(Vector3(0.30, 0.34, 0.14), 0.05), plastic, Vector3(0.0, ys + 0.14, z1 - 0.42))
	_cp(_cockpit, TM.cbox(Vector3(0.22, 0.10, 0.01), 0.01), TM._emit(Color(0.2, 0.7, 1.0), 1.2), Vector3(0.0, ys + 0.20, z1 - 0.495), Vector3(0, 180, 0))
	for i in 3:
		_cp(_cockpit, TM.cbox(Vector3(0.05, 0.05, 0.02), 0.01), trim, Vector3(-0.08 + i * 0.08, ys + 0.09, z1 - 0.495), Vector3(0, 180, 0))
	# live cluster text
	_cluster = Label3D.new()
	_cluster.font = UiTheme.display_font()
	_cluster.font_size = 96
	_cluster.pixel_size = 0.0014
	_cluster.modulate = Color(1.0, 0.9, 0.7)
	_cluster.outline_size = 0
	_cluster.position = Vector3(cx, ys + 0.345, z1 - 0.442)
	_cluster.rotation_degrees = Vector3(-14, 180, 0)
	_cluster.text = "0"
	_cockpit.add_child(_cluster)
	# steering wheel on a column
	var pivot := Node3D.new()
	pivot.position = Vector3(cx, ys + 0.33, z1 - 0.62)
	pivot.rotation_degrees = Vector3(-68, 0, 0)
	_cockpit.add_child(pivot)
	_steer_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.135
	tm.outer_radius = 0.178
	tm.rings = 28
	tm.ring_segments = 10
	(_steer_mesh as MeshInstance3D).mesh = tm
	(_steer_mesh as MeshInstance3D).material_override = leather
	pivot.add_child(_steer_mesh)
	for ang in [0.0, 120.0, 240.0]:
		var spoke := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.16, 0.022, 0.04)
		spoke.mesh = sm
		spoke.material_override = trim
		spoke.position = Vector3(cos(deg_to_rad(ang)) * 0.075, 0, sin(deg_to_rad(ang)) * 0.075)
		spoke.rotation.y = -deg_to_rad(ang)
		_steer_mesh.add_child(spoke)
	_cp(_steer_mesh, CylinderMesh.new(), accent, Vector3.ZERO).scale = Vector3(0.05, 0.03, 0.05)
	_cp(_cockpit, TM.cbox(Vector3(0.10, 0.10, 0.34), 0.03), plastic, Vector3(cx, ys + 0.20, z1 - 0.76))
	# seats and console
	for sx: float in [cx, -cx]:
		_cp(_cockpit, TM.cbox(Vector3(0.50, 0.14, 0.52), 0.06), leather, Vector3(sx, ys - 0.14, z1 - 1.12))
		_cp(_cockpit, TM.cbox(Vector3(0.48, 0.62, 0.12), 0.06), leather, Vector3(sx, ys + 0.18, z1 - 1.40), Vector3(-9, 0, 0))
		_cp(_cockpit, TM.cbox(Vector3(0.22, 0.18, 0.09), 0.04), leather, Vector3(sx, ys + 0.60, z1 - 1.44), Vector3(-9, 0, 0))
	_cp(_cockpit, TM.cbox(Vector3(0.22, 0.20, 0.8), 0.05), plastic, Vector3(0, ys - 0.08, z1 - 0.95))
	_cp(_cockpit, TM.cbox(Vector3(0.05, 0.22, 0.05), 0.02), trim, Vector3(0.0, ys + 0.1, z1 - 0.78), Vector3(25, 0, 0))   # shifter
	# A-pillars, headliner, door cards
	for sx: float in [-1.0, 1.0]:
		var p0 := Vector3(sx * cwb * 0.96, ys + 0.08, z1 - 0.04)
		var p1 := Vector3(sx * cwt * 0.93, roof - 0.04, z1 - (z1 - z0) * 0.30)
		var mid := (p0 + p1) * 0.5
		var dv := p1 - p0
		var pillar := _cp(_cockpit, TM.cbox(Vector3(0.09, dv.length(), 0.09), 0.03), plastic, mid)
		pillar.basis = Basis.looking_at(dv.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
		_cp(_cockpit, TM.cbox(Vector3(0.05, 0.42, z1 - z0 - 0.5), 0.02), plastic, Vector3(sx * (cwb - 0.03), ys + 0.02, (z0 + z1) * 0.5 - 0.1))
		_cp(_cockpit, TM.cbox(Vector3(0.04, 0.10, 0.34), 0.02), accent, Vector3(sx * (cwb - 0.06), ys + 0.10, z1 - 1.05))
	_cp(_cockpit, TM.cbox(Vector3(cwt * 1.8, 0.05, z1 - z0 - 0.45), 0.02), _cmat(Color(0.16, 0.16, 0.17), 0.9), Vector3(0, roof - 0.05, (z0 + z1) * 0.5 - 0.1))
	# rear-view mirror
	_cp(_cockpit, TM.cbox(Vector3(0.22, 0.065, 0.035), 0.015), plastic, Vector3(0, roof - 0.17, z1 - 0.55))
	_cp(_cockpit, TM.cbox(Vector3(0.025, 0.12, 0.025), 0.005), trim, Vector3(0, roof - 0.12, z1 - 0.52))
	_cp(_cockpit, TM.cbox(Vector3(0.2, 0.045, 0.005), 0.004), _cmat(Color(0.25, 0.3, 0.36), 0.05, 1.0), Vector3(0, roof - 0.17, z1 - 0.572))


func layout() -> Dictionary:
	return _body_vis.get_meta("layout", {}) if _body_vis != null else {}


func set_cockpit_view(on: bool) -> void:
	if _cockpit != null:
		_cockpit.visible = on
	if _body_vis != null:
		for ch in _body_vis.get_children():
			if str(ch.name).begins_with("Roof"):
				(ch as Node3D).visible = not on
	if _windscreen != null:
		_windscreen.visible = not on


func _surface_step() -> void:
	if world == null or not world.has_method("grip_at"):
		return
	for w in _wheels:
		var wh: VehicleWheel3D = w
		wh.wheel_friction_slip = _base_slip * float(world.grip_at(wh.global_position)) * (_rear_k if wh.position.z < 0.0 else 1.0)
	surface_id = int(world.surface_at(global_position.x, global_position.z))
	var wl: float = world.water_level
	if global_position.y < wl + 0.35:
		var depth := clampf((wl + 0.35 - global_position.y) / 1.2, 0.0, 1.0)
		apply_central_force(-linear_velocity * mass * (0.9 + depth * 2.2))


func hook_point() -> Vector3:
	var body: Vector3 = def["body"]
	return to_global(Vector3(0, TruckDefs.chassis_y(def) + 0.1, body.z * 0.5 + 0.15))


# ------------------------------------------------------------------ physics
func _physics_process(delta: float) -> void:
	if not Net.in_game:
		return
	speed_kmh = linear_velocity.length() * 3.6
	if is_local or is_bot:
		Prof.b("c.drive")
		_drive(delta)
		Prof.e("c.drive")
		_stability(delta)
		Prof.b("c.surface_step")
		_surface_step()
		Prof.e("c.surface_step")
		Prof.b("c.winch_step")
		if is_local:
			_winch_step(delta)
		Prof.e("c.winch_step")
		var dv := (linear_velocity - _prev_vel).length()
		if dv > 4.5:
			if dv > 8.0 and world != null:
				Fx.sparks(world, global_position + Vector3(0, 0.7, 0), clampf(dv / 16.0, 0.3, 1.0))
			play_thud(clampf(dv / 14.0, 0.0, 1.0))
			if cam != null:
				cam.shake(clampf(dv / 14.0, 0.0, 1.0))
		_engine.rpm = rpm
		_engine.throttle = _thr_now
		_engine.speed = linear_velocity.length()
		_engine.slip = absf(global_transform.basis.x.dot(linear_velocity))
		_engine.surface = surface_id
		_engine.boosting = boosting
		_engine.airborne = _air_t > 0.25
		_prev_vel = linear_velocity
		var any_contact := false
		for w in _wheels:
			if (w as VehicleWheel3D).is_in_contact():
				any_contact = true
		# air time: only counts while the truck is the right way up (a flipped truck is not "flying")
		if any_contact or global_transform.basis.y.y < 0.25:
			if _air_t >= 0.5 and any_contact:
				_land_grace = 0.55
				_land_hspeed = Vector2(_air_vel.x, _air_vel.z).length()
			if _air_t >= 0.9 and any_contact:
				last_jump_dist = Vector2(global_position.x - _air_start.x, global_position.z - _air_start.z).length()
				var spun := _air_rot
				boost_energy = minf(BOOST_MAX, boost_energy + 10.0 + 14.0 * minf(_air_t, 3.0) + (25.0 if spun >= 5.2 else 0.0))
				landed.emit(_air_t, spun)
			_air_t = 0.0
			_air_rot = 0.0
		else:
			if _air_t <= 0.0:
				_air_start = global_position
			_air_t += delta
			_air_vel = linear_velocity
			_air_rot += angular_velocity.length() * delta
			if _air_t > 0.3 and not Net.ui_open:
				# air control: nose up/down with throttle/brake, roll with steering (capped, so it can never spin out of control)
				angular_velocity += (global_transform.basis.x * _in_pitch + global_transform.basis.z * _in_roll) * 2.6 * delta
				if angular_velocity.length() > 3.2:
					angular_velocity = angular_velocity.normalized() * 3.2
		var slip_v := absf(global_transform.basis.x.dot(linear_velocity))
		Prof.b("c.dust")
		_update_dust(linear_velocity.length(), surface_id, any_contact, slip_v)
		Prof.e("c.dust")
		Prof.b("c.extras")
		_update_extras(delta, linear_velocity.length(), any_contact)
		Prof.e("c.extras")
		_net_tick += 1
		if is_local and _net_tick % 2 == 0:
			Net.send_car_state(global_position, global_transform.basis.get_rotation_quaternion(), linear_velocity, steering, (1 if lights_on else 0) | (2 if braking else 0) | (4 if boosting else 0))
		if global_position.y < -80.0:
			respawn()
	else:
		_remote_step(delta)


func _drive(delta: float) -> void:
	var thr: float = Input.get_action_strength("throttle")
	var brk: float = Input.get_action_strength("brake")
	var steer_in: float = Input.get_axis("steer_left", "steer_right")
	if Net.autodrive:
		thr = 1.0
		brk = 0.0
		steer_in = Net.autosteer
	if world != null and world.has_method("autopilot_steer") and Net.test_teleport_race == false and Net.test_autorace:
		var ap: Variant = world.autopilot_steer(self)
		if ap != null:
			thr = 0.8
			brk = 0.0
			steer_in = float(ap)
	if Net.ui_open:
		thr = 0.0
		brk = 0.0
		steer_in = 0.0
	if is_bot:
		thr = bot_in.x
		brk = bot_in.y
		steer_in = bot_in.z
	if Net.ui_open or is_bot:
		pass
	elif Input.is_action_just_pressed("gear_low"):
		low_range = true
	if Net.ui_open or is_bot:
		pass
	elif Input.is_action_just_pressed("gear_high"):
		low_range = false
	if Net.ui_open or is_bot:
		pass
	elif Input.is_action_just_pressed("reset_car"):
		respawn_here()
	if not is_bot and Input.is_action_just_pressed("recover") and world != null and world.has_method("recover_transform"):
		global_transform = world.recover_transform(self)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_winch_release()

	if Input.is_action_just_pressed("horn") and not Net.ui_open and not is_bot:
		play_horn()
		Net.send_horn()
	if Input.is_action_just_pressed("headlights") and not Net.ui_open and not is_bot:
		set_lights(not lights_on)

	var fwd := global_transform.basis.z
	var fwd_speed: float = fwd.dot(linear_velocity)
	var top_speed: float = float(def["top_low"]) if low_range else float(def["top_high"])
	var force: float = float(def["engine"]) * (float(def["low_mult"]) if low_range else 1.0)
	force *= _up_e
	top_speed *= 1.0 + (_up_e - 1.0) * 0.6
	if draft > 0.0:
		force *= 1.0 + 0.2 * draft
		top_speed *= 1.0 + 0.07 * draft
	_in_pitch = clampf(thr - brk, -1.0, 1.0)
	_in_roll = steer_in
	# boost: more push and a higher speed cap while the meter lasts; never while winching, locked or in a menu
	var want_boost: bool = (bot_boost if is_bot else (Input.is_action_pressed("boost") and not Net.ui_open)) and not locked and thr > 0.1 and boost_energy > 0.5
	if want_boost and not boosting and _boost_snd_t <= 0.0 and world != null and boost_energy > 8.0:
		_boost_snd_t = 1.2
		world.call("_play", "boost", -2.0)
	boosting = want_boost
	_boost_snd_t -= delta
	if boosting:
		boost_energy = maxf(0.0, boost_energy - BOOST_DRAIN * _boost_drain_k * delta)
		_boost_idle = 0.0
		top_speed *= 1.22
		force *= 1.55
	else:
		_boost_idle += delta
		if _boost_idle > 1.2:
			boost_energy = minf(BOOST_MAX, boost_energy + BOOST_REGEN * _boost_regen_k * delta)
	var taper: float = clampf(1.0 - absf(fwd_speed) / top_speed, 0.0, 1.0)

	var br := 0.0
	var eng := 0.0
	if thr > 0.01:
		eng = force * thr * taper
	if brk > 0.01:
		if fwd_speed > 1.5:
			br = brk * 40.0
		else:
			eng = -force * 0.55 * brk * clampf(1.0 - absf(fwd_speed) / 8.0, 0.0, 1.0)
	if thr < 0.01 and brk < 0.01:
		br = 3.0
	_hb = not is_bot and Input.is_action_pressed("handbrake") and not Net.ui_open
	var spd0 := linear_velocity.length()
	var lat0 := global_transform.basis.x.dot(linear_velocity)
	if _hb:
		if spd0 < 9.0:
			br = 60.0                # slow: a real handbrake that stops the truck
			eng = 0.0
		else:
			br = 6.0                 # fast: the rear tyres let go instead (see _rear_k) and a drift can start
			if fwd_speed > 2.0:
				_drift_armed = true
	if _drift_armed and not _hb and absf(lat0) < 1.3:
		_disarm_t += delta           # the slide is over: back to normal grip handling
		if _disarm_t > 0.4:
			_drift_armed = false
	else:
		_disarm_t = 0.0
	if winch_kind >= 0 and thr < 0.01 and brk < 0.01:
		br = 0.0
	if locked:
		eng = 0.0
		br = 60.0
		steer_in = 0.0
		_hold_t = _hold_t + delta if thr > 0.8 else 0.0
		_was_locked = true
	elif _was_locked:
		# rev start: throttle held for the last moments of the countdown gives a launch
		_was_locked = false
		if _hold_t > 0.08 and _hold_t < 1.4 and thr > 0.5:
			boost_energy = BOOST_MAX
			linear_velocity += global_transform.basis.z * 6.0
			perfect_start.emit()
		_hold_t = 0.0
	engine_force = eng * (2.0 if _rwd else 1.0)
	brake = br
	_thr_now = thr
	set_braking(brk > 0.05 and fwd_speed > 0.5 or (not is_bot and Input.is_action_pressed("handbrake")))
	_update_gearbox(thr, fwd_speed, top_speed)

	_steer_in = steer_in
	var limit: float = float(def["max_steer"]) * _up_steer * clampf(1.0 - absf(fwd_speed) / 55.0, 0.35, 1.0)
	var target := -steer_in * limit
	var spd := linear_velocity.length()
	# automatic counter-steer: the wheels follow the direction the truck is actually sliding, so drifts are catchable
	if spd > 7.0 and fwd_speed > 2.0 and not locked:
		var lat := global_transform.basis.x.dot(linear_velocity)
		var slip_ang := atan2(lat, fwd_speed)
		if _drift_armed:
			target = clampf(target + clampf(slip_ang * 1.7, -limit, limit) * 0.9, -limit * 1.4, limit * 1.4)
		elif absf(slip_ang) > 0.4:
			target = clampf(target + clampf(slip_ang * 1.2, -limit, limit) * 0.5, -limit * 1.2, limit * 1.2)     # only catches a real spin-out
	var rate := lerpf(5.2, 2.4, clampf(spd / 30.0, 0.0, 1.0))
	steering = move_toward(steering, target, delta * rate)
	# rear grip: handbrake lets the tail go; hard throttle plus lock gives a controllable power-slide on the rear-drive trucks
	var want_k := 1.0
	if _hb and spd >= 9.0:
		_hb_t += delta
		want_k = lerpf(0.55, 0.80, clampf((_hb_t - 0.45) / 0.6, 0.0, 1.0))      # a tap kicks the tail out, holding it lets grip creep back
	elif _drift_armed and _rwd and thr > 0.7 and absf(steer_in) > 0.5 and spd > 6.0:
		want_k = 0.78
	if not _hb:
		_hb_t = 0.0
	_rear_k = move_toward(_rear_k, want_k, delta * (9.0 if want_k < _rear_k else 3.0))


## While airborne near the ground: level the truck out to the slope and cushion a hard drop (no more nose-dives).
func _landing_assist(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 9.0, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var h: float = global_position.y - (hit["position"] as Vector3).y
	var n: Vector3 = hit["normal"]
	var near := clampf(1.0 - (h - 1.0) / 8.0, 0.0, 1.0)
	var up := global_transform.basis.y
	var axis := up.cross(n)
	apply_torque((axis * 7.0 - angular_velocity * 1.6) * mass * near * 0.9)
	if linear_velocity.y < -7.0 and h < 3.5:
		apply_central_force(Vector3.UP * mass * clampf((-linear_velocity.y - 6.0) * 3.4, 0.0, 30.0))


## Driving aids: speed-dependent downforce, anti-roll torque, and a calm auto-recovery for trucks stuck on their roof.
func _stability(delta: float) -> void:
	var up := global_transform.basis.y
	var fwd := global_transform.basis.z
	var contact := 0
	for w in _wheels:
		if (w as VehicleWheel3D).is_in_contact():
			contact += 1
	var v := linear_velocity.length()
	if contact >= 2 and up.y > 0.35:
		apply_central_force(-up * mass * clampf(v * v / 900.0, 0.0, 1.0) * 9.0)           # pushes the tyres into the ground at speed
		var roll := global_transform.basis.x.y                                              # >0 leaning right
		var wr := angular_velocity.dot(fwd)
		apply_torque(fwd * (roll * 5.5 - wr * 0.9) * mass * clampf(0.35 + v / 12.0, 0.0, 1.0) * float(def["wx"]) * 0.8)
	elif contact == 0 and _air_t > 0.25:
		_landing_assist(delta)
	# drifting: help the nose into the turn, calm runaway spins, and pay nitro for holding a long slide
	var lat_v := global_transform.basis.x.dot(linear_velocity)
	var slide := _drift_armed and contact >= 1 and v > 8.0 and absf(lat_v) > 2.4 and up.y > 0.6
	_drift_grace = 0.3 if slide else maxf(0.0, _drift_grace - delta)
	drifting = slide or _drift_grace > 0.0
	if drifting:
		_drift_t += delta
		var vdir := linear_velocity.normalized()
		var slip := atan2(lat_v, maxf(global_transform.basis.z.dot(linear_velocity), 0.5))
		# steer-in: the nose follows the stick; slip limiter: never let the tail swing past ~35 degrees (no more 360 spins)
		var into := 1.0
		if signf(slip) == signf(_steer_in):
			into = clampf(1.0 - (absf(slip) - 0.30) / 0.30, 0.0, 1.0)      # stop turning the nose further once the slide is deep
		var tq := -_steer_in * mass * 2.6 * into - angular_velocity.y * mass * 1.1
		var over := absf(slip) - 0.50
		if over > 0.0:
			tq += signf(slip) * over * mass * 34.0
		apply_torque(Vector3.UP * tq)
		if absf(angular_velocity.y) > 2.3:
			angular_velocity.y = clampf(angular_velocity.y, -2.3, 2.3)
		# a good drift keeps its speed: give back what the sliding tyres scrub off
		apply_central_force(vdir * mass * clampf(absf(lat_v) * 1.3 + 2.0, 0.0, 15.0))
		boost_energy = minf(BOOST_MAX, boost_energy + 8.0 * delta)
	else:
		if _drift_t > 0.9 and contact >= 2 and v > 8.0:
			var kick := clampf(_drift_t * 1.8, 2.0, 8.5)
			apply_central_impulse(global_transform.basis.z * mass * kick)
			drift_boost_flash = 1.0
			if is_local and world != null:
				world.toast("DRIFT BOOST  +%d km/h" % int(kick * 3.6))
				if cam != null:
					cam.shake(0.3)
		_drift_t = 0.0
	drift_boost_flash = maxf(0.0, drift_boost_flash - delta * 2.0)
	# after a jump the horizontal speed is carried through the touchdown instead of being eaten by the suspension
	if _land_grace > 0.0:
		_land_grace -= delta
		var hv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		var want := _land_hspeed * 0.93
		if contact >= 1 and hv.length() < want and hv.length() > 0.5:
			var nv := hv.normalized() * lerpf(hv.length(), want, 0.5)
			linear_velocity.x = nv.x
			linear_velocity.z = nv.z
		if linear_velocity.y < -2.0 and contact >= 1:
			linear_velocity.y *= 0.55
	# roof-flip recovery
	if up.y < 0.15 and v < 2.5 and not Net.ui_open:
		_stuck_flip_t += delta
		if _stuck_flip_t > 2.6:
			_stuck_flip_t = 0.0
			var p := global_position + Vector3(0, 1.6, 0)
			global_transform = Transform3D(Basis(Vector3.UP, global_transform.basis.get_euler().y), p)
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
	else:
		_stuck_flip_t = 0.0


# ------------------------------------------------------------------ grapple
## One button does everything: click to fire the hook at whatever the crosshair is on, the rope flies out, bites,
## then reels the truck in hard; click again to let go and keep the speed. No separate hook/reel/target keys.
const GRAP_RANGE := 190.0
const GRAP_PULL_SPEED := 34.0      # m/s the winch tries to reach along the rope
const GRAP_ACCEL := 26.0           # m/s^2 cap
const GRAP_MAX := 100.0
var grap_max := GRAP_MAX
var _grap_pull := GRAP_PULL_SPEED
var _grap_regen := GRAP_REGEN
var _grap_cd := GRAP_COOLDOWN
var _grap_drain := GRAP_REEL_DRAIN
const GRAP_FIRE_COST := 22.0       # energy to launch the hook
const GRAP_REEL_DRAIN := 16.0      # energy per second while reeling
const GRAP_REGEN := 9.0            # per second once the cooldown is over
const GRAP_COOLDOWN := 2.5         # seconds after every release before the hook can be fired again
var grapple_energy := GRAP_MAX
var grapple_cooldown := 0.0
const GRAP_DONE_DIST := 9.0        # auto-release when this close to the anchor
var grapple_point := Vector3.ZERO
var grapple_age := 0.0             # seconds since fired
var grapple_fly := 0.0             # seconds the hook needs to reach the anchor
var _grap_stuck := 0.0


func grapple_hooked() -> bool:
	return winch_kind >= 0 and grapple_age >= grapple_fly


func _winch_step(delta: float) -> void:
	if world == null:
		return
	if Input.is_action_just_pressed("grapple") and not Net.ui_open and not locked:
		if winch_kind >= 0:
			_winch_release()
		elif grapple_cooldown > 0.0:
			world.toast("Grapple recharging  %.1fs" % grapple_cooldown)
		elif grapple_energy < GRAP_FIRE_COST:
			world.toast("Grapple needs energy")
		else:
			var aim: Dictionary = world.grapple_aim()
			if aim.is_empty():
				world.toast("Nothing to hook - aim at a tree, rock or hillside")
			else:
				grapple_fire(aim["point"])
	if winch_kind < 0:
		angular_damp = 0.0
		grapple_cooldown = maxf(0.0, grapple_cooldown - delta)
		if grapple_cooldown <= 0.0:
			grapple_energy = minf(grap_max, grapple_energy + _grap_regen * delta)
		return
	grapple_age += delta
	if grapple_age >= grapple_fly:
		grapple_energy = maxf(0.0, grapple_energy - _grap_drain * delta)
		if grapple_energy <= 0.0:
			_winch_release("Grapple out of energy")
			return
	var hook := hook_point()
	var to := grapple_point - hook
	var dist := to.length()
	if grapple_age < grapple_fly:
		return                                  # hook still in the air
	if not _grap_landed:
		_grap_landed = true
		world.grapple_impact(grapple_point, self)
	if dist < GRAP_DONE_DIST:
		_winch_release()
		return
	if dist > GRAP_RANGE + 40.0 or locked:
		_winch_release()
		return
	var dir := to / dist
	var ramp := clampf((grapple_age - grapple_fly) * 3.0, 0.0, 1.0)
	var v_close := linear_velocity.dot(dir)
	var a := clampf((_grap_pull - v_close) * 2.2, 0.0, GRAP_ACCEL) * ramp
	apply_central_force(dir * mass * a)
	angular_damp = 1.6
	# rope slipping / pinned behind a hill: let go instead of dragging forever
	if grapple_age - grapple_fly > 1.4 and v_close < 1.2:
		_grap_stuck += delta
		if _grap_stuck > 0.9:
			_winch_release("Hook slipped")
	else:
		_grap_stuck = 0.0


var _grap_landed := false


func grapple_fire(point: Vector3) -> void:
	grapple_energy = maxf(0.0, grapple_energy - GRAP_FIRE_COST)
	grapple_point = point
	grapple_age = 0.0
	grapple_fly = clampf(hook_point().distance_to(point) / world.ROPE_SPEED, 0.12, 1.2)
	winch_kind = 2
	_grap_landed = false
	_grap_stuck = 0.0
	Net.set_grapple(true, point)
	world.grapple_fired(self)


func _winch_release(msg: String = "") -> void:
	if winch_kind >= 0:
		winch_kind = -1
		grapple_cooldown = _grap_cd
		Net.set_grapple(false)
		if msg != "" and world != null:
			world.toast(msg)
	angular_damp = 0.0
	force_reel = false


func get_velocity() -> Vector3:
	return linear_velocity if (is_local or is_bot) else _t_vel


# ------------------------------------------------------------------ respawn helpers
func place(xform: Transform3D) -> void:
	_prev_vel = Vector3.ZERO
	_air_t = 0.0
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0


func respawn_here() -> void:
	var yaw := global_transform.basis.get_euler().y
	place(Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3(0, 2.0, 0)))


func respawn() -> void:
	place(spawn_xform)


# ------------------------------------------------------------------ remote copy
func _remote_step(delta: float) -> void:
	var st = Net.remote_states.get(peer_id, null)
	if st == null:
		return
	if int(st["seq"]) != _last_seq:
		_last_seq = int(st["seq"])
		_t_pos = st["pos"]
		_t_rot = st["rot"]
		_t_vel = st["vel"]
		_steer_vis = float(st.get("steer", 0.0))
		var fl := int(st.get("flags", 0))
		if (fl & 1 != 0) != lights_on:
			set_lights(fl & 1 != 0)
		set_braking(fl & 2 != 0)
		boosting = fl & 4 != 0
		_since = 0.0
		if not _has_state or global_position.distance_to(_t_pos) > 15.0:
			_has_state = true
			global_transform = Transform3D(Basis(_t_rot), _t_pos)
	_since += delta
	var pred := _t_pos + _t_vel * minf(_since, 0.25)
	var k := clampf(delta * 14.0, 0.0, 1.0)
	var q := global_transform.basis.get_rotation_quaternion().slerp(_t_rot, k)
	global_transform = Transform3D(Basis(q), global_position.lerp(pred, k))
	# hand-driven wheels: roll with ground speed, front pair follows the steering
	var wr: float = def["wr"]
	_spin += global_transform.basis.z.dot(_t_vel) / wr * delta
	for vw in _vis_wheels:
		var d: Dictionary = vw
		var b := Basis(Vector3.UP, _steer_vis) if d["front"] else Basis.IDENTITY
		(d["node"] as Node3D).basis = b * Basis(Vector3.RIGHT, _spin)
	_surf_t -= delta
	if _surf_t <= 0.0 and world != null:
		_surf_t = 0.3
		surface_id = int(world.surface_at(global_position.x, global_position.z))
	_update_dust(_t_vel.length(), surface_id, absf(_t_vel.y) < 5.0, absf(global_transform.basis.x.dot(_t_vel)))
	_update_extras(delta, _t_vel.length(), absf(_t_vel.y) < 5.0)
	if _tag != null:
		var lag := _since > 1.0
		_tag.modulate = Color(1.0, 0.55, 0.45) if lag else Color.WHITE
		var want := "%s  (lag)" % driver_name if lag else driver_name
		if _tag.text != want:
			_tag.text = want
	var fs := global_transform.basis.z.dot(_t_vel)
	_update_gearbox(clampf(absf(fs) / 8.0, 0.0, 1.0), fs, float(def["top_high"]))
	_engine.rpm = rpm
	_engine.throttle = clampf(absf(fs) / 12.0, 0.1, 0.8)
	_engine.speed = _t_vel.length()
	_engine.slip = absf(global_transform.basis.x.dot(_t_vel))
	_engine.surface = surface_id
	_engine.boosting = boosting


func _process(_delta: float) -> void:
	if _steer_mesh != null and _cockpit != null and _cockpit.visible:
		_steer_mesh.rotation.y = -steering * 3.0
		if _cluster != null:
			_cluster.text = str(int(speed_kmh))
