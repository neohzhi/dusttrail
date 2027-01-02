extends RigidBody3D
## 4x4 truck. The owner's PC simulates the physics; other PCs show a smoothed copy.

const Reflection := preload("res://scripts/reflection.gd")
const Teardown := preload("res://scripts/teardown.gd")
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
const TruckPhysics := preload("res://scripts/truck_physics.gd")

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
var bot_hand := false                   # AI handbrake, for drifting
var locked: bool = false            # held on the grid during a race countdown
var force_reel: bool = false
var world: Node = null
var spawn_xform: Transform3D = Transform3D.IDENTITY
var speed_kmh: float = 0.0
var steering := 0.0                        # front wheel angle, rad (+ = left)
var winch_kind: int = -1                   # -1 idle, 2 grapple out (flying or hooked)

var cam: Camera3D
var surface_id: int = 0
var _body_vis: Node3D
var _windscreen: Node3D
var _cockpit: Node3D
var _cluster: Label3D
var _steer_mesh: Node3D
var _needle_speed: Node3D
var _needle_rev: Node3D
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
var _last_seq: int = -1
var _has_state := false
var _t_pos := Vector3.ZERO
var _t_rot := Quaternion.IDENTITY
var _t_vel := Vector3.ZERO
var _since := 0.0
var _net_tick := 0
var _phys: TruckPhysics                    # only on the PC that simulates this truck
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
var _air_rot := 0.0
# --- career upgrades (local truck) + v3 mechanics
var draft := 0.0                    # 0..1 slipstream strength, set by the world
var _up_e := 1.0
var _boost_drain_k := 1.0
var _boost_regen_k := 1.0
var _hold_t := 0.0
var _was_locked := false
var _stuck_flip_t := 0.0
var _drift_t := 0.0
var drift_boost_flash := 0.0
var drifting := false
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
	can_sleep = false
	continuous_cd = true
	collision_layer = 2   # cars live on layer 2; terrain/props on layer 1 (the camera ray only sees layer 1)
	collision_mask = 3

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
	var upgrades := {}
	if is_local:
		_up_e = Profile.engine_mult(truck_idx)
		var susp := float(Profile.susp_level(truck_idx))
		upgrades = {"grip": Profile.grip_mult(truck_idx), "susp": 1.0 + 0.04 * susp, "steer": 1.0 + 0.03 * susp}
		_boost_drain_k = 1.0 - 0.07 * float(Profile.nitro_level(truck_idx))
		_boost_regen_k = 1.0 + 0.14 * float(Profile.nitro_level(truck_idx))
		var wl := float(Profile.winch_level(truck_idx))
		grap_max = GRAP_MAX * (1.0 + 0.12 * wl)
		grapple_energy = grap_max
		_grap_pull = GRAP_PULL_SPEED * (1.0 + 0.06 * wl)
		_grap_regen = GRAP_REGEN * (1.0 + 0.15 * wl)
		_grap_drain = GRAP_REEL_DRAIN * (1.0 - 0.06 * wl)
	_body_vis = TruckDefs.build_body(def, TruckDefs.COLORS[color_idx], look)
	add_child(_body_vis)
	_look_mats = _body_vis.get_meta("mats", {})
	TruckAttach.add_external(_body_vis, def, _look_mats, look)
	_windscreen = _body_vis.get_node_or_null("Windscreen")
	var wx: float = def["wx"]
	var wz: float = def["wz"]
	if is_local or is_bot:
		_phys = TruckPhysics.new()
		_phys.setup(self, world, def, upgrades)
		_phys.air_control = not is_bot
		for w: Node3D in _phys.wheels:
			w.add_child(TruckDefs.wheel_visual(def, _look_mats))
	else:
		_add_vis_wheel(-wx, wz, true)
		_add_vis_wheel(wx, wz, true)
		_add_vis_wheel(-wx, -wz, false)
		_add_vis_wheel(wx, -wz, false)
	_build_lights()
	if world != null and "_map" in world and bool(world._map.get("night", false)):
		set_lights(true)          # nobody should have to find the headlight key to see a polar night
		for sl: Node in _spots:
			(sl as SpotLight3D).light_energy = 9.0
			(sl as SpotLight3D).spot_range = 70.0
			(sl as SpotLight3D).spot_angle = 40.0
			(sl as SpotLight3D).rotation_degrees.x = 7.0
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


## Live parts of the modelled interior: the digital speed readout, a turning wheel and sweeping gauge needles.
var _hand_spin: Node3D
var _arms: Array = []
var _driver_parts: Array[Node3D] = []
var _mirror_vp: SubViewport
var _mirror_cam: Camera3D


func _build_cockpit() -> void:
	_cockpit = Node3D.new()
	_cockpit.visible = false
	add_child(_cockpit)
	var L: Dictionary = _body_vis.get_meta("layout", {})
	if L.is_empty():
		return
	var ys: float = L["ys"]
	var z1: float = L["zc1"]
	var cx := -0.36                                  # driver sits on the right-hand side (+X is the truck's left)
	_cluster = Label3D.new()
	_cluster.font = UiTheme.display_font()
	_cluster.font_size = 96
	_cluster.pixel_size = 0.0007
	_cluster.modulate = Color(1.0, 0.9, 0.7)
	_cluster.outline_size = 0
	_cluster.position = Vector3(cx, ys + 0.345, z1 - 0.442)
	_cluster.rotation_degrees = Vector3(0, 180, 0)
	_cluster.text = "0"
	_cockpit.add_child(_cluster)
	var interior := _body_vis.get_node_or_null("Cockpit")
	if interior == null:
		return
	_needle_speed = interior.find_child("NeedleSpeed*", true, false) as Node3D
	_needle_rev = interior.find_child("NeedleRev*", true, false) as Node3D
	var sw := interior.find_child("SteeringWheel*", true, false) as Node3D
	if sw != null:
		var pivot := Node3D.new()
		pivot.position = Vector3(cx, ys + 0.31, z1 - 0.61)
		pivot.rotation_degrees = Vector3(-68, 0, 0)
		interior.add_child(pivot)
		sw.get_parent().remove_child(sw)
		sw.owner = null
		sw.transform = Transform3D.IDENTITY
		pivot.add_child(sw)
		_steer_mesh = sw
		_build_driver(interior, pivot, cx, ys, z1)
	_build_mirror(L)


## The driver's gloved hands ride round with the wheel; each sleeve is aimed from a fixed elbow to its wrist.
## They exist only for the view from the seat.
func _build_driver(interior: Node3D, pivot: Node3D, cx: float, ys: float, z1: float) -> void:
	_hand_spin = Node3D.new()
	pivot.add_child(_hand_spin)
	var sleeve := interior.find_child("Forearm*", true, false) as MeshInstance3D
	for side: Array in [["HandL*", 30.0, 1.0], ["HandR*", 150.0, -1.0]]:
		var hand := interior.find_child(side[0], true, false) as Node3D
		if hand == null or sleeve == null:
			return
		hand.get_parent().remove_child(hand)
		hand.owner = null
		hand.transform = Transform3D.IDENTITY
		_hand_spin.add_child(hand)
		var arm := sleeve.duplicate() as MeshInstance3D
		arm.owner = null
		interior.add_child(arm)
		var a := deg_to_rad(float(side[1]))
		_arms.append({"node": arm, "wrist": Vector3(cos(a) * 0.151, 0.052, sin(a) * 0.151 - 0.06),
				"elbow": Vector3(cx + 0.27 * float(side[2]), ys + 0.10, z1 - 0.92), "pivot": pivot})
		_driver_parts.append(hand)
		_driver_parts.append(arm)


## A live mirror on the windscreen frame: a small, cheap render (no grass, short view, every third frame) that only
## runs while you are in the driver's seat. Off on Low and Medium.
func _build_mirror(L: Dictionary) -> void:
	if not is_local or int(Settings.v("quality")) < 2:
		return
	_mirror_vp = SubViewport.new()
	_mirror_vp.size = Vector2i(384, 112)
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mirror_vp)
	_mirror_cam = Camera3D.new()
	_mirror_cam.fov = 30.0
	_mirror_cam.near = 0.3
	_mirror_cam.far = 280.0
	_mirror_cam.cull_mask = 0xFFFFF & ~Reflection.LAYER_GRASS
	_mirror_vp.add_child(_mirror_cam)
	_mirror_cam.current = true
	var open_cab := int(def["style"]) in [3, 4]
	var z := float(L["zc1"]) - 0.44 if open_cab else float(L["zc1"]) - (float(L["zc1"]) - float(L["zc0"])) * 0.24
	var glass := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.262, 0.076)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _mirror_vp.get_texture()
	mat.albedo_color = Color(0.86, 0.88, 0.92)
	mat.uv1_scale = Vector3(-1, 1, 1)          # a mirror swaps left and right
	mat.uv1_offset = Vector3(1, 0, 0)
	quad.material = mat
	glass.mesh = quad
	glass.position = Vector3(0, float(L["roof_y"]) - 0.068, z - 0.0135)
	glass.rotation_degrees.y = 180.0
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cockpit.add_child(glass)


func _update_cockpit() -> void:
	if _steer_mesh != null:
		_steer_mesh.rotation.y = steering * 3.0
	var k := clampf(absf(speed_kmh) / 150.0, 0.0, 1.0)
	if _needle_speed != null:
		_needle_speed.rotation.z = lerpf(-2.35, 2.35, k)
	if _needle_rev != null:
		# revs climb through each of five imaginary gears
		var rev := 0.12 + 0.8 * fposmod(k * 4.999, 1.0) if k > 0.01 else 0.08
		_needle_rev.rotation.z = lerpf(-2.35, 2.35, rev)
	var seated := _cockpit != null and _cockpit.visible
	if seated:
		_cluster.text = str(int(speed_kmh))
	if _hand_spin != null and seated:
		_hand_spin.rotation.y = clampf(steering * 3.0, -1.15, 1.15)     # hands stop where arms would cross
		for arm: Dictionary in _arms:
			var wrist: Vector3 = (arm["pivot"] as Node3D).transform * _hand_spin.transform * (arm["wrist"] as Vector3)
			var along: Vector3 = wrist - (arm["elbow"] as Vector3)
			var side := Vector3.UP.cross(along).normalized()
			(arm["node"] as Node3D).transform = Transform3D(Basis(side, along.normalized().cross(side), along), arm["elbow"])
	if _mirror_vp != null and seated and Engine.get_process_frames() % 3 == 0:
		var back := Vector3(0.0, float(layout()["roof_y"]) + 0.05, -float((def["body"] as Vector3).z) * 0.5 - 0.3)
		_mirror_cam.global_transform = global_transform * Transform3D(Basis(Vector3.RIGHT, -0.10), back)
		_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func layout() -> Dictionary:
	return _body_vis.get_meta("layout", {}) if _body_vis != null else {}


func set_cockpit_view(on: bool) -> void:
	if _cockpit != null:
		_cockpit.visible = on
	for part: Node3D in _driver_parts:
		part.visible = on
	if _body_vis != null:
		for ch in _body_vis.get_children():
			if str(ch.name).begins_with("Roof"):
				(ch as Node3D).visible = not on
	if _windscreen != null:
		_windscreen.visible = not on


func _surface_step() -> void:
	if world != null and world.has_method("surface_at"):
		surface_id = int(world.surface_at(global_position.x, global_position.z))


func hook_point() -> Vector3:
	var body: Vector3 = def["body"]
	return to_global(Vector3(0, TruckDefs.chassis_y(def) + 0.1, body.z * 0.5 + 0.15))


# ------------------------------------------------------------------ physics
func _physics_process(delta: float) -> void:
	if not Net.in_game:
		return
	speed_kmh = linear_velocity.length() * 3.6
	if is_local or is_bot:
		# a physics blow-up (deep overlap, extreme impact) must never leave the truck lost
		if not (global_position.is_finite() and linear_velocity.is_finite() and angular_velocity.is_finite()):
			respawn()
			return
		Prof.b("c.drive")
		_drive(delta)
		Prof.e("c.drive")
		_recover_step(delta)
		Prof.b("c.surface_step")
		_surface_step()
		Prof.e("c.surface_step")
		Prof.b("c.winch_step")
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
		var any_contact := _phys.contacts > 0
		# air time: only counts while the truck is the right way up (a flipped truck is not "flying")
		if any_contact or global_transform.basis.y.y < 0.25:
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
			_air_rot += angular_velocity.length() * delta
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
		place(world.recover_transform(self))
		_winch_release()

	if Input.is_action_just_pressed("horn") and not Net.ui_open and not is_bot:
		play_horn()
		Net.send_horn()
	if Input.is_action_just_pressed("headlights") and not Net.ui_open and not is_bot:
		set_lights(not lights_on)

	var fwd_speed: float = global_transform.basis.z.dot(linear_velocity)
	var top_speed: float = float(def["top_low"]) if low_range else float(def["top_high"])
	var force: float = float(def["engine"]) * (float(def["low_mult"]) if low_range else 1.0)
	force *= _up_e * 4.0                        # "engine" is per wheel
	top_speed *= 1.0 + (_up_e - 1.0) * 0.6
	if draft > 0.0:
		force *= 1.0 + 0.2 * draft
		top_speed *= 1.0 + 0.07 * draft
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
	else:
		_boost_idle += delta
		if _boost_idle > 1.2:
			boost_energy = minf(BOOST_MAX, boost_energy + BOOST_REGEN * _boost_regen_k * delta)

	var hand := bot_hand if is_bot else (not Net.ui_open and Input.is_action_pressed("handbrake"))
	if locked:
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

	_phys.throttle = thr
	_phys.brake = brk
	_phys.steer = steer_in
	_phys.handbrake = hand
	_phys.locked = locked
	_phys.winching = winch_kind >= 0
	_phys.low_range = low_range
	_phys.drive_force = force
	_phys.boosting = boosting
	_phys.top_speed = top_speed
	_phys.step(delta)
	steering = _phys.steer_angle

	_thr_now = thr
	set_braking(brk > 0.05 and fwd_speed > 0.5 or hand)
	_update_gearbox(thr, fwd_speed, top_speed)
	_drift_reward(delta)


## Drifting pays nitro, and a long held slide earns a kick on the way out.
func _drift_reward(delta: float) -> void:
	drifting = _phys.drifting
	if drifting:
		_drift_t += delta
		boost_energy = minf(BOOST_MAX, boost_energy + 8.0 * delta)
	else:
		if _drift_t > 0.9 and _phys.contacts >= 2 and linear_velocity.length() > 8.0:
			var kick := clampf(_drift_t * 1.8, 2.0, 8.5)
			apply_central_impulse(Vector3(linear_velocity.x, 0.0, linear_velocity.z).normalized() * mass * kick)
			drift_boost_flash = 1.0
			if is_local and world != null:
				world.toast("DRIFT BOOST  +%d km/h" % int(kick * 3.6))
				if cam != null:
					cam.shake(0.3)
		_drift_t = 0.0
	drift_boost_flash = maxf(0.0, drift_boost_flash - delta * 2.0)


## Rights a truck left stranded on its side or roof.
func _recover_step(delta: float) -> void:
	var up_y := global_transform.basis.y.y
	var stranded := up_y < 0.15 or (up_y < 0.35 and _phys.contacts <= 1)
	if stranded and linear_velocity.length() < 2.5 and not Net.ui_open:
		_stuck_flip_t += delta
		if _stuck_flip_t > 2.6:
			place(_upright_transform(1.6))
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
var _grap_drain := GRAP_REEL_DRAIN
const GRAP_FIRE_COST := 22.0       # energy to launch the hook
const GRAP_REEL_DRAIN := 16.0      # energy per second while reeling
const GRAP_REGEN := 9.0            # energy per second while the rope is away; there is no cooldown between shots
var grapple_energy := GRAP_MAX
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
	if is_local and Input.is_action_just_pressed("grapple") and not Net.ui_open and not locked:
		if winch_kind >= 0:
			_winch_release()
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
		grapple_energy = minf(grap_max, grapple_energy + _grap_regen * delta)
		return
	grapple_age += delta
	if grapple_age >= grapple_fly:
		grapple_energy = maxf(0.0, grapple_energy - _grap_drain * delta)
		if grapple_energy <= 0.0:
			_winch_release("Grapple out of energy" if is_local else "")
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
			_winch_release("Hook slipped" if is_local else "")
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
	Net.set_grapple(true, point, peer_id if is_bot else 0)
	world.grapple_fired(self)


func _winch_release(msg: String = "") -> void:
	if winch_kind >= 0:
		winch_kind = -1
		Net.set_grapple(false, Vector3.ZERO, peer_id if is_bot else 0)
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
	_air_rot = 0.0
	_drift_t = 0.0
	_stuck_flip_t = 0.0
	drifting = false
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0
	if _phys != null:
		_phys.reset()


## Upright above the current spot, keeping the compass heading even from a side, roof or nose landing.
func _upright_transform(lift: float) -> Transform3D:
	var f := global_transform.basis.z
	if Vector2(f.x, f.z).length() < 0.3:        # nose straight up or down: the roof gives the heading
		f = global_transform.basis.y * (-1.0 if f.y > 0.0 else 1.0)
	return Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), global_position + Vector3(0, lift, 0))


func respawn_here() -> void:
	place(_upright_transform(2.0))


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
	_update_cockpit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Teardown.release(self)
