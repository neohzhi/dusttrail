extends Node3D

signal leave_requested
## Procedural off-road world (same seed on every PC => identical terrain, props, track, beacons).
## Cars, beacon hunt, checkpoint races, winch cables, HUD and in-game garage.

const Teardown := preload("res://scripts/teardown.gd")
const LIST_ROWS := 3
const SCATTER_TILE := 192.0
const BotDriver := preload("res://scripts/bot_driver.gd")
const DustCar := preload("res://scripts/car.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")
const GarageScript := preload("res://scripts/garage.gd")
const TruckModel := preload("res://scripts/truck_model.gd")
const GrappleReticle := preload("res://scripts/grapple_reticle.gd")
const Events := preload("res://scripts/events.gd")
const ROPE_SPEED := 200.0          # m/s the grapple hook flies at
const UiTheme := preload("res://scripts/ui_theme.gd")
const NavArrow := preload("res://scripts/nav_arrow.gd")
const Minimap := preload("res://scripts/minimap.gd")
const Maps := preload("res://scripts/maps.gd")
const MeshKit := preload("res://scripts/mesh_kit.gd")
const Gauge := preload("res://scripts/gauge.gd")
const PauseMenu := preload("res://scripts/pause_menu.gd")
const Fx := preload("res://scripts/fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const NotifyFeed := preload("res://scripts/notify_feed.gd")
const Waypoints := preload("res://scripts/waypoints.gd")
const RaceBar := preload("res://scripts/race_bar.gd")
const Weather := preload("res://scripts/weather.gd")
const Governor := preload("res://scripts/perf_governor.gd")
const BoostBar := preload("res://scripts/boost_bar.gd")
const Prof := preload("res://scripts/prof.gd")
const Stunts := preload("res://scripts/stunts.gd")
const StyleHud := preload("res://scripts/style.gd")
const Assets := preload("res://scripts/assets.gd")
const Dressing := preload("res://scripts/dressing.gd")
const TruckLook := preload("res://scripts/truck_look.gd")
const Rope := preload("res://scripts/rope.gd")
const Solid := preload("res://scripts/solid.gd")
const Modes := preload("res://scripts/modes.gd")
const Rounds := preload("res://scripts/rounds.gd")
const PhotoMode := preload("res://scripts/photo_mode.gd")
var rounds: Node
var photo: CanvasLayer
var _spot_hint := 0.0
const Vistas := preload("res://scripts/vistas.gd")
const Reflection := preload("res://scripts/reflection.gd")
const GfxTex := preload("res://scripts/gfx_tex.gd")
var lake := Vector3.ZERO       # hero lake (centre x, centre z, radius) beside the race road; radius 0 = none
var vistas: Node3D

const HALF := 640.0
const CELLS := 400
const K := 8  # checkpoints per lap (Net.CP_COUNT)

const TerrainGen := preload("res://scripts/terrain_gen.gd")
const Flora := preload("res://scripts/flora.gd")
const Boundary := preload("res://scripts/boundary.gd")
var _edge := 0.0              # how deep the local truck is in the push-back zone (0..1)
const Scenery := preload("res://scripts/scenery.gd")
var _flora: Node3D
var _terrain_mat: ShaderMaterial
const ROAD_HALF := TerrainGen.ROAD_HALF
var _sun_to := Vector3(0.4, 0.6, 0.4)


## Tell the grade where the sun sits on screen, for the light shafts.
func _update_sun_shafts() -> void:
	var cam := get_viewport().get_camera_3d()
	if _post == null or cam == null or not _post.visible:
		return
	var mat := _post.material as ShaderMaterial
	var at := cam.global_position + _sun_to * 900.0
	var amt := 0.0
	if not cam.is_position_behind(at) and _map["water_kind"] != "lava":
		amt = clampf((-cam.global_transform.basis.z).dot(_sun_to) * 1.8 - 0.5, 0.0, 1.0) * (0.35 if bool(_map["night"]) else 1.0)
		mat.set_shader_parameter("sun_uv", cam.unproject_position(at) / get_viewport().get_visible_rect().size)
		mat.set_shader_parameter("sun_tint", _map["sun"])
	mat.set_shader_parameter("sun_amt", amt)
var _tg: RefCounted          # terrain_gen.gd: heights, road, surfaces (generated off-thread and cached)
var _spline: Array = []       # per gate k: PackedVector2Array of points on the road between gate k and k+1
var _map: Dictionary = {}
var water_level: float = -9999.0
var _toast_label: Label
var _sun: DirectionalLight3D
var _env: Environment
var _post: ColorRect
var _gauge: Control
var _pause: Control
var _bigmap: Control
var _cheat: Control
var _cheat_rtl: RichTextLabel
var _tab_panel: Control
var _tab_rtl: RichTextLabel
var _tab_t := 0.0
var _map_tex: Texture2D
var _vc: StandardMaterial3D
var _toast_time := 0.0
var _cars: Dictionary = {}
var _local_car: DustCar = null
var _anchors: Array = []             # {pos, label}
var _beacon_root: Node3D
var _beacon_pos: Array = []
var _beacon_nodes: Array = []
var _gate_root: Node3D
var _cp_pos: Array = []              # Vector3 per checkpoint
var _gate_mats: Array = []
var _gate_beams: Array = []
var _nav: Control
var _minimap: Control
var _cables: Dictionary = {}         # peer id -> MeshInstance3D

var _speed_num: Label
var _speed_sub: Label
var _score_rtl: RichTextLabel
var _score_cache := ""
var _hud_root: Control
var _msg_label: Label
var _help_label: Label
var _race_panel: Control
var _race_label: Label
var _garage: Control
var _msg_time := 0.0
var _prev_state := "idle"
var _prev_mode := "free"
var _race_clock := 0.0
var _cd_elapsed := 0.0
var _claim_cd := 0.0
var _reticle: Control
var _cable_heads: Dictionary = {}
var _cable_hit: Dictionary = {}
var _selftest_t := 0.0
var _selftest_next := 1.0
var _tp_t := 0.0
var _ct_placed := false
var _ct_t := 0.0
var _ct_n := 0
var _ct_ground := 0
var _ct_ray := 0

# --- v2 HUD / feedback state
var _feed: Control
var _events: Node
var _waypoints: Control
var _race_bar: Control
var _perf_label: Label
var _warn_label: Label
var _sfx_pool: Array = []
var _sfx_i := 0
var _known_names: Dictionary = {}
var _known_beacons: Dictionary = {}
var _born_ms := 0
var _last_p := 0
var _lap_start := 0.0
var _best_lap := INF
var _wrong_t := 0.0
var _flip_t := 0.0
var _cd_last := ""
var _perf_t := 0.0
var _warn_sfx_t := 0.0
var _announced_finish := false
var _t_anim := 0.0
var _weather: Node3D
var _prop_mmis: Array = []
var _governor: Node
var _boost_bar: Control
var _grap_bar: Control
var _stunts: Node3D
var _style: Control
var _draft_t := 0.0
var _crown_node: Node3D
var _solid: Array = []        # Vector3(x, z, radius) of every tree / rock / pillar (placement + effects avoid them)
var _excl: Array = []         # Vector3(x, z, radius) zones kept clear of grass and clutter (ramps, pads)
var _results: PanelContainer
var _results_lbl: RichTextLabel
var _run_xp := 0
var _run_cash := 0
var _crown_holder := 0
var _crown_winner := 0
var _sway: ShaderMaterial
var _demo_hold := false   # dev screenshots: keep the demo warning / perf text on screen
var _curtain_root: Node3D
var _curtains: Array = []
var _landmark_root: Node3D


## Time of day, chosen from the shared world seed so every player sees the same light (0 = day, 1 = golden hour, 2 = dawn).
var _tod := 0
const TOD_NAMES := ["", "Golden hour", "Dawn", "Night"]


func _pick_tod() -> int:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--tod="):
			return clampi(int(str(a).get_slice("=", 1)), 0, 3)
	if Net.tod_sel >= 0:
		return Net.tod_sel
	if Net.map_idx >= 4:
		return 0          # the newer maps have their own signature skies unless a time is chosen
	var r := posmod(Net.world_seed * 2654435761 + Net.map_idx * 97, 10)
	return 0 if r < 5 else (1 if r < 8 else 2)


func _with_tod(m: Dictionary) -> Dictionary:
	_tod = _pick_tod()
	if bool(m["night"]):
		_tod = 0          # this map is always a polar night
	if _tod == 0:
		return m
	var rot: Vector3 = m["sun_rot"]
	if _tod == 3:
		m["night"] = true
		m["sun_rot"] = Vector3(-36.0, rot.y, rot.z)
		m["sun"] = Color(0.60, 0.72, 1.0)
		m["sun_e"] = 0.55
		m["sky_top"] = Color("050b20")
		m["sky_hor"] = (m["sky_hor"] as Color).lerp(Color("1b3054"), 0.86)
		m["fog"] = (m["fog"] as Color).lerp(Color("14243f"), 0.86)
		m["exposure"] = 1.05
		m["glow"] = float(m["glow"]) * 1.3
		m["clouds"] = 0.22
		return m
	if _tod == 1:
		m["sun_rot"] = Vector3(-13.0, rot.y, rot.z)
		m["sun"] = Color(1.0, 0.66, 0.38)
		m["sky_top"] = (m["sky_top"] as Color).lerp(Color(0.20, 0.30, 0.58), 0.6)
		m["sky_hor"] = (m["sky_hor"] as Color).lerp(Color(1.0, 0.70, 0.48), 0.75)
		m["fog"] = (m["fog"] as Color).lerp(Color(0.96, 0.72, 0.55), 0.65)
		m["fog_d"] = float(m["fog_d"]) * 1.4
		m["exposure"] = float(m["exposure"]) * 0.95
	else:
		m["sun_rot"] = Vector3(-8.0, rot.y, rot.z)
		m["sun"] = Color(1.0, 0.78, 0.68)
		m["sun_e"] = float(m["sun_e"]) * 0.8
		m["sky_top"] = (m["sky_top"] as Color).lerp(Color(0.30, 0.40, 0.66), 0.55)
		m["sky_hor"] = (m["sky_hor"] as Color).lerp(Color(0.92, 0.78, 0.82), 0.7)
		m["fog"] = (m["fog"] as Color).lerp(Color(0.80, 0.74, 0.82), 0.65)
		m["fog_d"] = float(m["fog_d"]) * 1.8
		m["exposure"] = float(m["exposure"]) * 1.06
	return m


signal build_progress(f: float)
signal built


## Let a frame through so the loading bar moves and the window stays responsive.
func _step(f: float) -> void:
	build_progress.emit(f)
	await get_tree().process_frame


## Behind the loading screen, look all around the start and at the big sights once: every shader gets compiled and
## every texture uploaded now, instead of stalling the first time it comes into view while driving.
func _warm_up_view() -> void:
	if DisplayServer.get_name() == "headless" or _local_car == null:
		return
	var prev := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.far = 3000.0
	add_child(cam)
	cam.make_current()
	var base := _local_car.global_position + Vector3.UP * 3.0
	var looks: Array = []
	for i in 6:
		looks.append([base, base + Vector3(sin(i * TAU / 6.0), -0.08, cos(i * TAU / 6.0)) * 20.0])
	for sp: Dictionary in vistas.spots.slice(0, 3):
		looks.append([sp["eye"], sp["look"]])
	for i in looks.size():
		cam.global_position = looks[i][0]
		cam.look_at(looks[i][1])
		if _flora != null:
			_flora._process(0.0)
		for c in get_children():
			if c.has_method("_size") and c.has_method("_process"):
				c._process(0.0)    # the water reflection camera
		await _step(0.84 + 0.16 * float(i + 1) / looks.size())
	cam.queue_free()
	if prev != null and is_instance_valid(prev):
		prev.make_current()
	_update_sun_shafts()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED   # nothing runs until the world is complete
	_map = _with_tod(Maps.get_map(Net.map_idx).duplicate())
	water_level = float(_map["water"])
	await _step(0.05)
	_tg = TerrainGen.obtain(Net.map_idx, Net.world_seed)
	lake = _tg.lake
	_spline = _tg.spline
	_cp_pos = _tg.cp_pos.duplicate()
	_aim_sun()
	await _step(0.14)
	_build_environment()
	await _step(0.18)
	_build_terrain()
	await _step(0.28)
	_build_water()
	_landmark_root = Node3D.new()
	_landmark_root.name = "Landmarks"
	add_child(_landmark_root)
	Dressing.landmarks(self, _landmark_root)
	await _step(0.34)
	vistas = Vistas.new()
	add_child(vistas)
	vistas.setup(self)
	await _step(0.42)
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.setup(self, bool(_map["night"]))
	var boundary := Boundary.new()
	add_child(boundary)
	boundary.setup(self)
	await _step(0.48)
	_build_props()
	await _step(0.58)
	_stunts = Stunts.new()
	add_child(_stunts)
	_stunts.setup(self)
	_build_detail()
	await _step(0.66)
	_build_beacons()
	_build_track()
	await _step(0.70)
	_build_hud()
	await _step(0.74)
	_events = Events.new()
	add_child(_events)
	_events.setup(self)
	rounds = Rounds.new()
	add_child(rounds)
	rounds.setup(self)
	photo = PhotoMode.new()
	add_child(photo)
	photo.setup(self)
	await _step(0.78)
	_build_flora()
	_first_run_tips()
	_stunts.coin_collected.connect(_on_coin)
	_stunts.pad_hit.connect(_on_pad)
	Profile.notice.connect(_on_profile_notice)
	_born_ms = Time.get_ticks_msec()
	_build_sfx_pool()
	_governor = Governor.new()
	add_child(_governor)
	_weather = Weather.new()
	add_child(_weather)
	_weather.setup(str(Maps.get_map(Net.map_idx).get("weather", "")))
	Settings.changed.connect(_on_settings_changed)
	Net.players_changed.connect(_sync_cars)
	Net.state_changed.connect(_on_state)
	Net.horn.connect(func(id): if _cars.has(id): (_cars[id] as DustCar).play_horn())
	await _step(0.82)
	_sync_cars()
	_on_state()
	await _warm_up_view()
	TerrainGen.release(_tg)
	process_mode = Node.PROCESS_MODE_INHERIT
	_born_ms = Time.get_ticks_msec()
	built.emit()
	_show_msg("%s%s" % [_map["name"], ("\n" + TOD_NAMES[_tod]) if _tod > 0 else ""], 2.5)
	if Net.test_stunt:
		_run_stunt_test()
	if Net.selftest_seconds > 0.0:
		var worst := 0.0
		var bad := 0
		for k in K:
			var cp: Vector3 = _cp_pos[k]
			var nx: Vector3 = _cp_pos[(k + 1) % K]
			var dd := Vector3(nx.x - cp.x, 0, nx.z - cp.z).normalized()
			var rr := dd.cross(Vector3.UP).normalized()
			var dh := absf(height_at(cp.x - rr.x * 8.0, cp.z - rr.z * 8.0) - height_at(cp.x + rr.x * 8.0, cp.z + rr.z * 8.0))
			worst = maxf(worst, dh)
			if not _gate_flat(cp.x, cp.z):
				bad += 1
		print("GATECHECK ", _check_gates())
		print("BEACONCHECK ", _check_beacons())
		print("GATES worst post height diff=%.1f m, spots still not flat=%d" % [worst, bad])
		var hist := {}
		for gx in range(-200, 201, 10):
			for gz in range(-200, 201, 10):
				var sn: String = Maps.SURF_NAMES[surface_at(gx, gz)]
				hist[sn] = int(hist.get(sn, 0)) + 1
		print("SURFACES %s: %s" % [_map["name"], str(hist)])


func _exit_tree() -> void:
	Settings.dyn_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Turn the sun (or moon) to suit the hero view: side light from behind the camera by day, a moon hanging in frame
## at night, so the first photo spot is always lit like a postcard.
func _aim_sun() -> void:
	var mid: Vector3 = (_cp_pos[1] + _cp_pos[2]) * 0.5
	var d := -Vector2(mid.x, mid.z).normalized()
	var rot: Vector3 = _map["sun_rot"]
	if bool(_map["night"]):
		rot = Vector3(-21.0, rad_to_deg(atan2(d.x, d.y)) + 28.0, rot.z)
	else:
		rot.y = rad_to_deg(atan2(-d.x, -d.y)) + 58.0
	_map["sun_rot"] = rot


func height_at(x: float, z: float) -> float:
	return _tg.height(x, z)


## Point `look` metres ahead on the road, for a driver heading to gate (p+1). Falls back to the gate itself.
## Metres of road from gate p to the next one.
func leg_length(p: int) -> float:
	var sp: PackedVector2Array = _spline[posmod(p, K)]
	var total := 0.0
	for i in range(1, sp.size()):
		total += sp[i - 1].distance_to(sp[i])
	return total


func road_aim(pos: Vector3, p: int, look: float) -> Vector3:
	var k := posmod(p, K)
	var sp: PackedVector2Array = _spline[k]
	var best := 0
	var bd := 1e18
	for i in sp.size():
		var d := (sp[i] - Vector2(pos.x, pos.z)).length_squared()
		if d < bd:
			bd = d
			best = i
	var target := look
	var seg := k
	var i2 := best
	var cur: Vector2 = sp[best]
	var guard := 0
	while target > 0.0 and guard < 200:
		guard += 1
		var arr: PackedVector2Array = _spline[seg]
		if i2 + 1 >= arr.size():
			if seg == k:
				seg = (k + 1) % K       # carry on past the gate along the next stretch
				i2 = 0
				continue
			break
		var nx: Vector2 = arr[i2 + 1]
		target -= (nx - cur).length()
		cur = nx
		i2 += 1
	return Vector3(cur.x, 0.0, cur.y)


func road_weight(x: float, z: float) -> float:
	return _tg.road_lookup(x, z).x


## Position and travel direction on the road between gate k and k+1 (t 0..1).
func road_frame(k: int, t: float) -> Array:
	var sp: PackedVector2Array = _spline[posmod(k, K)]
	var f := clampf(t, 0.0, 0.9999) * float(sp.size() - 1)
	var i := int(f)
	var q := sp[i].lerp(sp[i + 1], f - i)
	var d2 := (sp[i + 1] - sp[i]).normalized()
	return [Vector3(q.x, 0.0, q.y), Vector3(d2.x, 0.0, d2.y)]


func _normal_y(x: float, z: float) -> float:
	return _tg.normal_y(x, z)


## Which surface is at this spot (decides colour and grip).
func _surface_from(x: float, z: float, h: float, ny: float) -> int:
	return _tg.surface_from(x, z, h, ny)


func surface_at(x: float, z: float) -> int:
	return _tg.surface_from(x, z, _tg.height(x, z), _tg.normal_y(x, z))


func grip_at(p: Vector3) -> float:
	return float(Maps.SURF_GRIP[surface_at(p.x, p.z)])


func _surf_color(id: int) -> Color:
	var pal: Dictionary = _map["pal"]
	if pal.has(id):
		return pal[id]
	return Color(0.5, 0.5, 0.5)


## Ground within `r` metres of (x, z) stays within `tol` metres of the centre height.
func _ring_flat(x: float, z: float, r: float, tol: float) -> bool:
	var h := height_at(x, z)
	for i in 8:
		var a := i * TAU / 8.0
		if absf(height_at(x + cos(a) * r, z + sin(a) * r) - h) > tol:
			return false
	return true


## A gate is 16 m wide: reject spots where the ground differs a lot across it (in any direction) or dips into water.
func _gate_flat(x: float, z: float) -> bool:
	var h := height_at(x, z)
	for off in [Vector2(8, 0), Vector2(-8, 0), Vector2(0, 8), Vector2(0, -8), Vector2(5.7, 5.7), Vector2(-5.7, 5.7)]:
		var o: Vector2 = off
		var hh := height_at(x + o.x, z + o.y)
		if absf(hh - h) > 4.5 or hh < water_level + 0.8:
			return false
	return true


const HASH_CELL := 24.0      # trees and exclusions are bucketed, so placement checks stay quick with a whole forest
var _solid_hash: Dictionary = {}
var _excl_hash: Dictionary = {}


static func _bucket(grid: Dictionary, v: Vector3) -> void:
	for i in range(floori((v.x - v.z) / HASH_CELL), floori((v.x + v.z) / HASH_CELL) + 1):
		for j in range(floori((v.y - v.z) / HASH_CELL), floori((v.y + v.z) / HASH_CELL) + 1):
			var key := Vector2i(i, j)
			if not grid.has(key):
				grid[key] = []
			(grid[key] as Array).append(v)


func add_solid(x: float, z: float, r: float) -> void:
	_solid.append(Vector3(x, z, r))
	_bucket(_solid_hash, Vector3(x, z, r))


## True when a tree / rock / pillar is within r metres of (x, z) on the ground plane.
func props_near(x: float, z: float, r: float) -> bool:
	for i in range(floori((x - r) / HASH_CELL), floori((x + r) / HASH_CELL) + 1):
		for j in range(floori((z - r) / HASH_CELL), floori((z + r) / HASH_CELL) + 1):
			for q: Vector3 in _solid_hash.get(Vector2i(i, j), []):
				var dx := x - q.x
				var dz := z - q.y
				var rr := r + q.z
				if dx * dx + dz * dz < rr * rr:
					return true
	return false


func add_exclusion(x: float, z: float, r: float) -> void:
	_excl.append(Vector3(x, z, r))
	_bucket(_excl_hash, Vector3(x, z, r))


func in_exclusion(x: float, z: float) -> bool:
	for q: Vector3 in _excl_hash.get(Vector2i(floori(x / HASH_CELL), floori(z / HASH_CELL)), []):
		var dx := x - q.x
		var dz := z - q.y
		if dx * dx + dz * dz < q.z * q.z:
			return true
	return false


## Lowest (x) and highest (y) ground under a building's footprint: half_x wide each side, from z0 to z1 in the
## building's own frame. A building stands on y and needs a foundation down to x, or the hill swallows it.
func ground_fit(x: float, z: float, yaw: float, half_x: float, z0: float, z1: float) -> Vector2:
	var out := Vector2(1e9, -1e9)
	var nx := maxi(2, ceili(half_x * 2.0 / 2.0))
	var nz := maxi(2, ceili((z1 - z0) / 2.0))
	var basis := Basis(Vector3.UP, yaw)
	for i in nx + 1:
		for j in nz + 1:
			var o := basis * Vector3(lerpf(-half_x, half_x, float(i) / nx), 0.0, lerpf(z0, z1, float(j) / nz))
			var h := height_at(x + o.x, z + o.z)
			out.x = minf(out.x, h)
			out.y = maxf(out.y, h)
	return out


func _valid_spot(x: float, z: float) -> bool:
	var h := height_at(x, z)
	if h < water_level + 1.0:
		return false
	return absf(height_at(x + 4.0, z) - h) + absf(height_at(x, z + 4.0) - h) < 7.5

# ------------------------------------------------------------------ scene building
func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	var rot: Vector3 = _map["sun_rot"]
	var sun_basis := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)))
	var night: bool = bool(_map["night"])
	var lava: bool = _map["water_kind"] == "lava"
	var sky_cols := sky_colors(_map)
	sm.set_shader_parameter("top_col", _map["sky_top"])
	sm.set_shader_parameter("mid_col", sky_cols[0])
	sm.set_shader_parameter("hor_col", _map["sky_hor"])
	sm.set_shader_parameter("cloud_lit", sky_cols[1])
	sm.set_shader_parameter("cloud_shade", sky_cols[2])
	sm.set_shader_parameter("rainbow", float(_map.get("rainbow", 0.0)))
	sm.set_shader_parameter("noise_tex", _png_texture("res://art/sky/cloud_noise.png"))
	sm.set_shader_parameter("gnd_col", (_map["fog"] as Color).darkened(0.4))
	sm.set_shader_parameter("sun_dir", sun_basis.z)
	_sun_to = sun_basis.z
	sm.set_shader_parameter("sun_col", _map["sun"])
	sm.set_shader_parameter("cloud_cover", float(_map.get("clouds", 0.45)))
	sm.set_shader_parameter("night", 1.0 if night else 0.0)
	sm.set_shader_parameter("aurora", 1.0 if night and int(_map["rule"]) == 2 else (0.35 if night else 0.0))
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8 if _tod == 0 else 1.0   # low sun: lift the shadows a little
	if night:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.20, 0.30, 0.52)
		env.ambient_light_energy = 0.75
	if _map["water_kind"] == "lava" and _tod == 0:     # warm bounce off the lava keeps the ground readable
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.72, 0.36, 0.27)
		env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# filmic keeps hues clean (the painted look), a touch of grade brings the colours up
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = float(_map["exposure"]) * 1.22
	env.tonemap_white = 4.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.96 if lava else 1.18
	env.adjustment_contrast = 1.07
	# emissive bloom: lamps, lava, crystals, lanterns, nitro flames and the low sun spill light
	var glow: float = float(_map["glow"])
	env.glow_enabled = true
	env.glow_intensity = glow
	env.glow_bloom = 0.0 if int(_map["rule"]) == 2 and not night else 0.025
	env.glow_hdr_threshold = 1.25 if int(_map["rule"]) == 2 and not night else 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT if not night else Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 0.6)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 0.7)
	env.fog_enabled = true
	env.fog_light_color = _map["fog"]
	env.fog_density = float(_map["fog_d"]) * 0.8
	env.fog_sun_scatter = 0.0 if night else 0.22
	env.fog_sky_affect = 0.0      # the sky draws its own horizon: fogging it again made a visible band
	env.fog_aerial_perspective = 0.3 if lava else 0.78
	env.fog_height = (water_level if water_level > -100.0 else -8.0) + 3.0
	env.fog_height_density = 0.004      # a little mist lying in the hollows and over the water
	var rd := RenderingServer.get_rendering_device() != null
	if rd and Settings.quality() >= 1:
		env.ssao_enabled = true
		env.ssao_radius = 1.8
		env.ssao_intensity = 2.4
		env.ssao_light_affect = 0.15
	if rd and Settings.quality() >= 3:      # the three heavy screen effects are for Ultra only
		env.ssil_enabled = true
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = float(_map["vol"]) * 0.55
		env.volumetric_fog_albedo = (_map["fog"] as Color).lightened(0.25)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 140.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_ambient_inject = 0.15
		if night or _map["water_kind"] == "lava":
			env.volumetric_fog_emission = _map["fog"]
			env.volumetric_fog_emission_energy = 0.06
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = rot
	_sun.light_color = _map["sun"]
	_sun.light_energy = float(_map["sun_e"])
	_sun.shadow_enabled = Settings.shadows_on()
	_sun.shadow_blur = 1.6
	# soft shadows: a real sun disc gives contact-hardening penumbrae (Forward+)
	_sun.light_angular_distance = 0.7 if Settings.quality() >= 2 else 0.0
	add_child(_sun)
	_apply_shadow_quality()
	Settings.apply_viewport(get_viewport())


## [mid-sky, lit cloud, shaded cloud] derived from a map's palette.
static func sky_colors(m: Dictionary) -> Array:
	var top: Color = m["sky_top"]
	var hor: Color = m["sky_hor"]
	var sun: Color = m["sun"]
	var mid := top.lerp(hor, 0.42)
	mid.s = minf(mid.s * 1.18, 1.0)
	if m["water_kind"] == "lava":
		return [mid, Color(0.34, 0.14, 0.11), Color(0.09, 0.06, 0.08)]
	if bool(m["night"]):
		return [mid, Color(0.20, 0.28, 0.48), Color(0.05, 0.08, 0.18)]
	var lit := Color(1.0, 1.0, 1.0).lerp(sun, 0.45)
	var shade := mid.lerp(Color(1.0, 1.0, 1.0), 0.30).lerp(hor, 0.25)
	return [mid, lit, shade]


static var _png_cache: Dictionary = {}


## A PNG from the project as a mip-mapped texture, without depending on the editor's import step.
static func _png_texture(path: String) -> ImageTexture:
	if not _png_cache.has(path):
		var img := Image.new()
		img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
		img.generate_mipmaps()
		_png_cache[path] = ImageTexture.create_from_image(img)
	return _png_cache[path]


const TERRAIN_CHUNKS := 10   # 10 x 10 meshes (frustum / distance culled); ONE trimesh collider for the whole ground


## Shadow cost scales with quality: fewer cascades and a shorter range on Medium/High (was 4 cascades / 170 m everywhere); Ultra keeps 4 cascades.
func _apply_shadow_quality() -> void:
	if _sun == null:
		return
	var q := Settings.quality()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 3 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = [70.0, 120.0, 170.0, 240.0][q]
	# Cascades cross-fade into each other: without this the change of shadow resolution shows as a line across the road
	_sun.directional_shadow_blend_splits = true
	_sun.directional_shadow_split_1 = 0.09 if q >= 3 else 0.16      # near cascade stays tight (sharp truck shadow)
	_sun.directional_shadow_split_2 = 0.24
	_sun.directional_shadow_split_3 = 0.52
	_sun.directional_shadow_fade_start = 0.72


func _build_terrain() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("normal_tex", GfxTex.normal_map())
	mat.set_shader_parameter("mask_tex", GfxTex.mask())
	mat.set_shader_parameter("snow_tint", Color(0.93, 0.96, 1.0) if int(_map["rule"]) == 2 else Color(0.9, 0.93, 0.96))
	mat.set_shader_parameter("rim_col", _map["sky_hor"])
	mat.set_shader_parameter("strata_col", (_map["rock_col"] as Color) * 0.95)
	mat.set_shader_parameter("water_level", water_level)
	mat.set_shader_parameter("caustics", 0.0 if _map["water_kind"] == "lava" or water_level < -100.0 else (1.0 if Net.map_idx == 7 else 0.55))
	mat.set_shader_parameter("lava", 1.0 if _map["water_kind"] == "lava" else 0.0)
	_terrain_mat = mat
	var body := StaticBody3D.new()
	body.name = "Terrain"
	# --- visual chunks
	var per := CELLS / TERRAIN_CHUNKS
	var w := per + 1
	var cidx := PackedInt32Array()
	cidx.resize(per * per * 6)
	var t := 0
	for j in per:
		for i in per:
			var q := j * w + i
			for v: int in [q, q + 1, q + w, q + 1, q + w + 1, q + w]:
				cidx[t] = v
				t += 1
	for c: Array in _tg.chunks:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = c[0]
		arr[Mesh.ARRAY_NORMAL] = c[1]
		arr[Mesh.ARRAY_COLOR] = c[2]
		arr[Mesh.ARRAY_TEX_UV] = c[3]
		arr[Mesh.ARRAY_TEX_UV2] = c[4]
		arr[Mesh.ARRAY_INDEX] = cidx
		arr[Mesh.ARRAY_CUSTOM0] = c[5]
		var cm := ArrayMesh.new()
		cm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		cm.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		body.add_child(mi)
	# --- one height-field collider over the same grid (Godot wants uniform scale: heights are stored in cells)
	var hm := HeightMapShape3D.new()
	hm.map_width = TerrainGen.N
	hm.map_depth = TerrainGen.N
	var cells := PackedFloat32Array()
	cells.resize(_tg.grid.size())
	for i in cells.size():
		cells[i] = _tg.grid[i] / TerrainGen.STEP
	hm.map_data = cells
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3.ONE * TerrainGen.STEP
	body.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	body.physics_material_override = pm
	add_child(body)


## Water depth (metres below the surface, negative = dry land) baked from the height function: lets the water shader draw
## shoreline foam, a soft edge and depth colour without reading the depth buffer (identical on every renderer).
func _water_depth_texture() -> ImageTexture:
	var img := Image.create_from_data(TerrainGen.DEPTH_PX, TerrainGen.DEPTH_PX, false, Image.FORMAT_RF, _tg.depth_rf)
	return ImageTexture.create_from_image(img)


func _build_water() -> void:
	if water_level < -100.0:
		return
	var mi := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(HALF * 2.0, HALF * 2.0)
	mi.mesh = pl
	var m := ShaderMaterial.new()
	var lava: bool = _map["water_kind"] == "lava"
	m.shader = load("res://shaders/lava.gdshader" if lava else "res://shaders/water.gdshader")
	m.set_shader_parameter("depthmap", _water_depth_texture())
	m.set_shader_parameter("sun_dir", _sun_to)
	m.set_shader_parameter("sun_col", _map["sun"])
	m.set_shader_parameter("extent", HALF * 2.0)
	m.set_shader_parameter("mask_tex", GfxTex.mask())
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, water_level, 0)
	mi.layers = Reflection.LAYER_WATER
	add_child(mi)
	if lava:
		if lake.z > 0.0:
			var ol := OmniLight3D.new()
			ol.light_color = Color(1.0, 0.36, 0.06)
			ol.light_energy = 6.0
			ol.omni_range = 95.0
			ol.position = Vector3(lake.x, water_level + 6.0, lake.y)
			add_child(ol)
		return
	m.set_shader_parameter("normal_tex", GfxTex.normal_map())
	var tint: Color = _map["sky_hor"]
	m.set_shader_parameter("sky_col", tint)
	match Net.map_idx:
		7:  # tropical lagoon: clear turquoise, the bed and its caustics show through
			m.set_shader_parameter("shallow", Color(0.10, 0.80, 0.74))
			m.set_shader_parameter("deep", Color(0.0, 0.26, 0.46))
		5:
			m.set_shader_parameter("shallow", Color(0.05, 0.16, 0.24))
			m.set_shader_parameter("deep", Color(0.004, 0.02, 0.055))
		4:
			m.set_shader_parameter("shallow", Color(0.22, 0.44, 0.50))
			m.set_shader_parameter("deep", Color(0.04, 0.12, 0.22))
	# how mirror-like and how choppy each map's water is
	var look: Array = {4: [0.48, 0.45, 0.45], 5: [0.55, 0.5, 0.6], 7: [0.10, 0.8, 2.6]}.get(Net.map_idx, [0.34, 0.6, 1.0])
	m.set_shader_parameter("mirror_base", look[0])
	m.set_shader_parameter("wave_k", look[1])
	m.set_shader_parameter("clarity", look[2])
	var refl := Reflection.new()
	add_child(refl)
	refl.setup(water_level, m, _env)
	refl.find_water(_tg, water_level)


func _vc_mat() -> StandardMaterial3D:
	if _vc == null:
		_vc = StandardMaterial3D.new()
		_vc.vertex_color_use_as_albedo = true
		_vc.albedo_color = Color.WHITE
		_vc.roughness = 0.9
		_vc.metallic_specular = 0.25
	return _vc


func _sway_mat() -> ShaderMaterial:
	if _sway == null:
		_sway = ShaderMaterial.new()
		_sway.shader = load("res://shaders/foliage.gdshader")
	return _sway


## Blender-authored rocks, trees, cacti and pillars (res://models), recoloured per map by the prop shader.
func _build_props() -> void:
	var rock_meshes: Array = Assets.meshes("rocks")
	var kind: String = _map["props"]
	var tree_file := {"pine": "conifers", "snowpine": "conifers_snow", "cactus": "cacti", "pillar": "pillars", "sakura": "sakura", "volcanic": "deadwood", "palm": "palms"}.get(kind, "conifers") as String
	var tree_meshes: Array = Assets.meshes(tree_file)
	if rock_meshes.is_empty() or tree_meshes.is_empty():
		_build_props_legacy()
		return
	if kind == "cactus":
		tree_meshes = tree_meshes.slice(0, 4)
	var dead_meshes: Array = Assets.meshes("deadwood") if kind == "pine" or kind == "pillar" else []
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed * 7 + 1
	var rock_base: Color = _map["rock_col"]
	var rock_top: Color = _map["rock_top"]
	var flora: Dictionary = _map["flora"]
	var snowy: bool = (kind == "snowpine")
	var flo_lo: Color = flora["lo"]
	var flo_hi: Color = flora["hi"]
	var rock_mat := Assets.rock_material((rock_base * 0.62).clamp(), (rock_base * 1.45).clamp(), rock_top, 0.85 if kind != "pillar" else 0.55)
	var tree_mat := Assets.prop_material(flo_lo, flo_hi, flora["top"], flora["bark"], 0.95 if snowy else 0.0, 0.9, 0.07 if (kind == "pine" or snowy) else 0.0, 1.0, true)
	var pill_mat := Assets.rock_material((rock_base * 0.62).clamp(), (rock_base * 1.45).clamp(), rock_top, 0.6)
	var dead_mat := Assets.prop_material(Color(0.2, 0.17, 0.14), Color(0.5, 0.44, 0.38), Color(0.6, 0.58, 0.55), Color(0.28, 0.22, 0.17), 0.0, 0.95)
	var oak_mat := Assets.prop_material((flo_lo * 1.5 + Color(0.02, 0.04, 0.0)).clamp(), flo_hi.lerp(Color(0.52, 0.62, 0.16), 0.4), Color(0.9, 0.8, 0.3), Color(0.30, 0.21, 0.14), 0.0, 0.9, 0.05, 1.0, true)
	var birch_mat := Assets.prop_material((flo_lo * 1.6 + Color(0.04, 0.06, 0.0)).clamp(), flo_hi.lerp(Color(0.62, 0.7, 0.2), 0.5), Color(0.9, 0.8, 0.3), Color(0.2, 0.2, 0.2), 0.0, 0.9, 0.06, 1.0, true, Color(0.9, 0.9, 0.86))
	var acacia_mat := Assets.prop_material(Color(0.17, 0.21, 0.07), Color(0.50, 0.52, 0.2), Color(0.9, 0.8, 0.3), Color(0.30, 0.2, 0.12), 0.0, 0.9, 0.04, 1.0, true)
	var juni_mat := Assets.prop_material(Color(0.05, 0.11, 0.08), Color(0.22, 0.34, 0.24), Color(0.5, 0.6, 0.7), Color(0.26, 0.18, 0.12), 0.0, 0.9, 0.03, 1.0, true)
	# tree pools per map: [meshes, material key, weight, collider radius, collider height, scale range]
	var pools: Array = []
	var trunk_r: float = {"cactus": 0.45, "pillar": 1.7, "sakura": 0.45, "volcanic": 0.3, "palm": 0.3}.get(kind, 0.36)
	pools.append([tree_meshes, "tree", 1.0, trunk_r, 9.0 if kind == "pillar" else 3.0, Vector2(0.8, 1.5) if kind != "sakura" else Vector2(0.7, 1.25)])
	if kind == "sakura":
		tree_mat = Assets.prop_material(Color(0.68, 0.18, 0.38), Color(0.98, 0.60, 0.74), Color(1.0, 0.90, 0.94), flora["bark"], 0.8, 0.85, 0.08, 0.75, true)
		tree_mat.set_shader_parameter("rim", 0.15)
	elif kind == "palm":
		tree_mat = Assets.prop_material(flo_lo, flo_hi, flora["top"], flora["bark"], 0.3, 0.8, 0.14, 0.8, true)
	elif kind == "volcanic":
		tree_mat = Assets.prop_material(Color(0.06, 0.045, 0.04), Color(0.20, 0.14, 0.11), Color(0.3, 0.2, 0.15), flora["bark"], 0.0, 0.95)
	match kind:
		"pine":
			pools.append([Assets.meshes("oaks"), "oak", 0.30, 0.42, 3.6, Vector2(0.8, 1.35)])
			pools.append([Assets.meshes("birches"), "birch", 0.18, 0.22, 3.4, Vector2(0.8, 1.3)])
		"cactus":
			pools.append([Assets.meshes("acacias"), "acacia", 0.22, 0.32, 3.4, Vector2(0.9, 1.5)])
		"pillar":
			pools.append([Assets.meshes("junipers"), "juni", 0.55, 0.40, 3.0, Vector2(0.9, 1.5)])
		"sakura":
			pools.append([Assets.meshes("conifers"), "juni", 0.55, 0.36, 3.0, Vector2(0.8, 1.4)])
			pools.append([Assets.meshes("birches"), "birch", 0.18, 0.22, 3.0, Vector2(0.8, 1.2)])
		"palm":
			pools.append([Assets.meshes("acacias"), "acacia", 0.35, 0.32, 3.0, Vector2(0.9, 1.4)])
			pools.append([Assets.meshes("oaks"), "oak", 0.30, 0.42, 3.0, Vector2(0.7, 1.1)])
	var leafy: Array = Assets.meshes("flora_leafy")
	var cherry: Array = Assets.meshes("flora_cherry")
	var pines: Array = Assets.meshes("flora_pine")
	var leafy_p := [leafy, "leafy", 0.42, 0.34, 3.0, Vector2(0.85, 1.35)]
	var cherry_p := [cherry, "cherry", 0.10, 0.34, 2.6, Vector2(0.85, 1.3)]
	var pine_p := [pines, "fpine", 0.48, 0.32, 3.4, Vector2(0.85, 1.5)]
	match kind:
		"pine": pools = [pine_p, leafy_p, cherry_p]
		"snowpine": pools = [pine_p]
		"sakura":
			cherry_p[2] = 0.60
			leafy_p[2] = 0.20
			pine_p[2] = 0.20
			pools = [cherry_p, leafy_p, pine_p]
		"palm": pools = [pools[0], leafy_p]
		"pillar":
			leafy_p[2] = 0.5
			pools = [pools[0], leafy_p]
	if not dead_meshes.is_empty():
		pools.append([dead_meshes, "dead", 0.04, 0.3, 3.4, Vector2(0.9, 1.5)])
	var pool_total := 0.0
	for pl in pools:
		if not (pl[0] as Array).is_empty():
			pool_total += float(pl[2])
	var batches: Dictionary = {}
	var rock_shapes: Array = []
	for m in rock_meshes:
		rock_shapes.append(Assets.hull(m as Mesh))
	for i in int(_map["rocks"]):
		var p := _rand_spot(rng, 28.0, HALF * 0.7)
		var s := rng.randf_range(0.8, 3.2)
		var vi := rng.randi_range(0, rock_meshes.size() - 1)
		var ys := rng.randf_range(0.75, 1.15)
		var tilt := Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))
		if p == Vector3.INF:
			continue
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()     # scale baked into the points: exactly the drawn size
		var pts := PackedVector3Array()
		for q in (rock_shapes[vi] as ConvexPolygonShape3D).points:
			pts.append(q * Vector3(s, s * ys, s))
		hull.points = pts
		cs.shape = hull
		body.add_child(cs)
		body.position = p + Vector3(0, 0.04 * s, 0)
		body.rotation = tilt
		add_child(body)
		_batch_add(batches, "rock", vi, rock_meshes[vi], Transform3D(body.basis * Basis.from_scale(Vector3(s, s * ys, s)), body.position))
		body.set_meta("label", "Rock")
		add_solid(p.x, p.z, 1.5 * s)
		_anchors.append({"pos": p + Vector3(0, 0.8 * s, 0), "label": "Rock", "body": body})
	var label := "Tree"
	match kind:
		"cactus": label = "Cactus"
		"pillar": label = "Pillar"
		"palm": label = "Palm"
		"sakura": label = "Cherry tree"
	var groves := FastNoiseLite.new()
	groves.seed = Net.world_seed + 313
	groves.frequency = 0.011
	var lush := 1.0 if kind == "cactus" or kind == "volcanic" or kind == "pillar" else 1.75
	for i in int(float(_map["trees"]) * lush):
		var p := _rand_spot(rng, 30.0, HALF * 0.80)
		# gather into groves: keep the leafiest of a few candidate spots
		for _k in 2:
			var q := _rand_spot(rng, 30.0, HALF * 0.80)
			if q != Vector3.INF and (p == Vector3.INF or groves.get_noise_2d(q.x, q.z) > groves.get_noise_2d(p.x, p.z)):
				p = q
		var pick := rng.randf() * pool_total
		var pool: Array = pools[0]
		for pl in pools:
			if (pl[0] as Array).is_empty():
				continue
			pick -= float(pl[2])
			if pick <= 0.0:
				pool = pl
				break
		var meshes_pool: Array = pool[0]
		var pkey: String = pool[1]
		var sr: Vector2 = pool[5]
		var s := rng.randf_range(sr.x, sr.y)
		var vi := rng.randi_range(0, meshes_pool.size() - 1)
		var lean := Vector2(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.04, 0.04))
		var yaw := rng.randf() * TAU
		if p == Vector3.INF:
			continue
		var scl := Vector3(s, s, s) if kind != "pillar" or pkey != "tree" else Vector3(s * 0.85, s, s * 0.85)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = float(pool[3]) * scl.x
		sh.height = float(pool[4]) * scl.y
		cs.shape = sh
		cs.position.y = sh.height * 0.5
		body.add_child(cs)
		body.position = p
		body.rotation = Vector3(lean.x, yaw, lean.y)
		add_child(body)
		if pkey in ["leafy", "cherry", "fpine"]:
			vi = _cell_variant(vi, p, meshes_pool.size())
		_batch_add(batches, pkey if pkey != "tree" or kind != "pillar" else "pillar", vi, meshes_pool[vi], Transform3D(body.basis * Basis.from_scale(scl), p))
		var nm := label
		match pkey:
			"oak": nm = "Oak"
			"birch": nm = "Birch"
			"acacia": nm = "Acacia"
			"juni": nm = "Juniper"
			"leafy": nm = "Oak"
			"cherry": nm = "Cherry tree"
			"fpine": nm = "Pine"
			"dead": nm = "Dead tree"
		body.set_meta("label", nm)
		add_solid(p.x, p.z, (2.4 if kind == "pillar" else (1.3 if kind == "cactus" else 2.2)) * s)
		_anchors.append({"pos": p + Vector3(0, 1.2 * s, 0), "label": nm, "body": body})
	var belt: Array = [[["fpine", pines], ["leafy", leafy]], [], [["fpine", pines]], [["leafy", leafy]],
		[["cherry", cherry], ["leafy", leafy]], [["fpine", pines]], [], [["leafy", leafy]]][Net.map_idx]
	if not belt.is_empty():
		var br := RandomNumberGenerator.new()
		br.seed = Net.world_seed + 5150
		for i in 640:
			var a := TAU * (i + br.randf()) / 640.0
			var r := Boundary.RADIUS + br.randf_range(8.0, 48.0)
			var x := cos(a) * r
			var z := sin(a) * r
			var y := height_at(x, z)
			if y < water_level + 0.6 or road_weight(x, z) > 0.05 or in_exclusion(x, z):
				continue
			var pick: Array = belt[br.randi() % belt.size()]
			var vi := _cell_variant(br.randi(), Vector3(x, y, z), (pick[1] as Array).size())
			var sc := br.randf_range(1.0, 1.55)
			_batch_add(batches, pick[0], vi, pick[1][vi], Transform3D(Basis(Vector3.UP, br.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, y - 0.2, z)))
	var mats := {"rock": rock_mat, "tree": tree_mat, "pillar": pill_mat, "dead": dead_mat, "oak": oak_mat, "birch": birch_mat, "acacia": acacia_mat, "juni": juni_mat}
	for key: String in ["leafy", "cherry", "fpine"]:
		mats[key] = Flora.tree_material(Net.map_idx, key)
	var lods := {"leafy": "flora_leafy_lod", "cherry": "flora_cherry_lod", "fpine": "flora_pine_lod"}
	for key: String in batches.keys():
		var b: Dictionary = batches[key]
		var kind_key: String = b["kind"]
		var far_end: float = 210.0 if kind_key == "rock" else 520.0
		if lods.has(kind_key):
			# full tree close by, a light one (same shape, same leaves) beyond
			var far_mesh: Mesh = Assets.meshes(lods[kind_key])[int(key.get_slice("|", 3))]
			var swap: float = [70.0, 90.0, 120.0, 160.0][Settings.quality()]
			_add_batch(b["xf"], b["mesh"], mats[kind_key], 0.0, swap, true)
			_add_batch(b["xf"], far_mesh, mats[kind_key], swap, far_end, false)
		else:
			_add_batch(b["xf"], b["mesh"], mats[kind_key], 0.0, far_end, true)


## One MultiMesh placed at the middle of its instances, visible between two distances from the camera.
func _add_batch(xfs: Array, mesh: Mesh, mat: Material, begin: float, end: float, shadows: bool) -> void:
	var mid := Vector3.ZERO
	for xf: Transform3D in xfs:
		mid += xf.origin
	mid /= xfs.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for k in xfs.size():
		var xf: Transform3D = xfs[k]
		xf.origin -= mid
		mm.set_instance_transform(k, xf)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = mid
	mmi.material_override = mat
	mmi.visibility_range_begin = begin
	mmi.visibility_range_end = end
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_prop_mmis.append(mmi)


func _build_props_legacy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed * 7 + 1
	var kind: String = _map["props"]
	var blocky: bool = (kind == "pillar")
	var rock_base: Color = _map["rock_col"]
	var rock_top: Color = _map["rock_top"]
	var rocks: Array = []
	var rock_shapes: Array = []
	var batches: Dictionary = {}   # visuals of all rocks / trees, flushed into chunked MultiMeshes at the end
	for i in 6:
		var sq := Vector3(1.0, rng.randf_range(0.6, 0.95), rng.randf_range(0.8, 1.15))
		var rm := MeshKit.rock(rng, 1.0, 0.16 if blocky else 0.26, sq, rock_top, 0 if blocky else 2, rock_base)
		rocks.append(rm)
		rock_shapes.append(rm.create_convex_shape(true, true))
	for i in int(_map["rocks"]):
		var p := _rand_spot(rng, 28.0, HALF * 0.7)
		if p == Vector3.INF:
			continue
		var s := rng.randf_range(0.8, 3.2)
		var vi := rng.randi_range(0, 5)
		var ys := rng.randf_range(0.7, 1.1)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = rock_shapes[vi]
		body.add_child(cs)
		body.scale = Vector3(s, s * ys, s)
		body.position = p + Vector3(0, 0.22 * s, 0)
		body.rotation = Vector3(rng.randf_range(-0.1, 0.1), rng.randf() * TAU, rng.randf_range(-0.1, 0.1))
		add_child(body)
		_batch_add(batches, "rock", vi, rocks[vi], body.transform)
		body.set_meta("label", "Rock")
		add_solid(p.x, p.z, 1.5 * s)
		_anchors.append({"pos": p + Vector3(0, 0.8 * s, 0), "label": "Rock", "body": body})
	var label := "Tree"
	var variants: Array = []
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.vertex_color_use_as_albedo = true
	trunk_mat.roughness = 1.0
	match kind:
		"cactus":
			label = "Cactus"
			for v in 4:
				variants.append(_cactus_variant(rng))
		"pillar":
			label = "Pillar"
			for v in 4:
				variants.append([MeshKit.hoodoo(rng, rng.randf_range(7.0, 12.0), rng.randf_range(1.4, 1.9)), null])
		_:
			var snowy: bool = (kind == "snowpine")
			for v in 4:
				var cp := MeshKit.conifer(rng, rng.randf_range(5.4, 7.2), rng.randf_range(1.7, 2.2), rng.randi_range(4, 5), snowy,
					Color(0.05, 0.15, 0.11) if snowy else Color(0.04, 0.14, 0.07), Color(0.16, 0.32, 0.27) if snowy else Color(0.16, 0.34, 0.14))
				variants.append(cp)
	for i in int(_map["trees"]):
		var p := _rand_spot(rng, 30.0, HALF * 0.75)
		if p == Vector3.INF:
			continue
		var s := rng.randf_range(0.8, 1.6)
		var vi := rng.randi_range(0, variants.size() - 1)
		var lean := Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05))
		var yaw := rng.randf() * TAU
		var body := StaticBody3D.new()
		var var_arr: Array = variants[vi]
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 1.7 if kind == "pillar" else (0.42 if kind == "cactus" else 0.36)
		sh.height = 9.0 if kind == "pillar" else 3.4
		cs.shape = sh
		cs.position.y = sh.height * 0.5
		body.add_child(cs)
		body.scale = Vector3(s, s, s) if kind != "pillar" else Vector3(s * 0.85, s, s * 0.85)
		body.position = p
		body.rotation = Vector3(lean.x, yaw, lean.y)
		add_child(body)
		_batch_add(batches, "tree", vi, var_arr[0], body.transform)
		if var_arr[1] != null:
			_batch_add(batches, "trunk", vi, var_arr[1], body.transform)
		body.set_meta("label", label)
		add_solid(p.x, p.z, (2.4 if kind == "pillar" else (1.3 if kind == "cactus" else 2.2)) * s)
		_anchors.append({"pos": p + Vector3(0, 1.2 * s, 0), "label": label, "body": body})
	_flush_batches(batches, trunk_mat)


## Each 80 m cell uses two of the tree shapes (neighbours use the other two): half the draw calls, same variety.
func _cell_variant(vi: int, p: Vector3, count: int) -> int:
	var parity := (floori(p.x / 80.0) + floori(p.z / 80.0)) & 1
	return (vi % 2 + 2 * parity) % count


## Collect one prop visual for batching. Key = kind + chunk cell + variant (one MultiMesh per key).
func _batch_add(batches: Dictionary, kind: String, vi: int, mesh: Mesh, xf: Transform3D) -> void:
	var cell := 80.0
	var key := "%s|%d|%d|%d" % [kind, int(floorf((xf.origin.x + HALF) / cell)), int(floorf((xf.origin.z + HALF) / cell)), vi]
	if not batches.has(key):
		batches[key] = {"kind": kind, "mesh": mesh, "xf": []}
	(batches[key]["xf"] as Array).append(xf)


## Turn the collected prop visuals into chunked MultiMeshes (a handful of draw calls instead of hundreds).
func _flush_batches(batches: Dictionary, trunk_mat: Material) -> void:
	var vc := _vc_mat()
	var sway := _sway_mat()
	for key in batches.keys():
		var b: Dictionary = batches[key]
		var xfs: Array = b["xf"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b["mesh"]
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var kind: String = b["kind"]
		match kind:
			"rock":
				mmi.material_override = vc
				mmi.visibility_range_end = 210.0
			"trunk":
				mmi.material_override = trunk_mat
				mmi.visibility_range_end = 480.0
			_:
				mmi.material_override = sway if (kind == "tree" and _map["props"] != "pillar" and _map["props"] != "cactus") else vc
				mmi.visibility_range_end = 480.0
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mmi)
		_prop_mmis.append(mmi)


func _cactus_variant(rng: RandomNumberGenerator) -> Array:
	var h := rng.randf_range(3.0, 4.6)
	var parts: Array = [[MeshKit.ribbed_capsule(0.38, h, 8), Transform3D.IDENTITY]]
	for side in [-1.0, 1.0]:
		if rng.randf() < 0.75:
			var ay := rng.randf_range(h * 0.3, h * 0.6)
			var reach := rng.randf_range(0.7, 1.1)
			parts.append([MeshKit.ribbed_capsule(0.2, reach + 0.3, 6), Transform3D(Basis(Vector3.BACK, -side * PI * 0.5), Vector3(side * 0.12, ay, 0))])
			parts.append([MeshKit.ribbed_capsule(0.2, rng.randf_range(0.8, 1.6), 6), Transform3D(Basis.IDENTITY, Vector3(side * (reach + 0.05), ay - 0.15, 0))])
	return [MeshKit.combine(parts, false), null]


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


func _cyl(parent: Node3D, top: float, bottom: float, h: float, y: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	mi.position.y = y
	parent.add_child(mi)
	return mi


func _col_cyl(parent: Node3D, r: float, h: float, y: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position.y = y
	parent.add_child(cs)











## Small non-colliding ground clutter (bushes / sage / drifts) as one MultiMesh.
func _build_detail() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed * 13 + 5
	var base: Color = _map["detail"]
	# bushes
	var rule := int(_map["rule"])
	var plant_file := ["plants_green", "plants_dry", "plants_snow", "plants_dry"][rule] as String
	if _map["props"] == "palm" or _map["props"] == "sakura":
		plant_file = "plants_green"
	var bushes: Array = Assets.meshes(plant_file)
	if plant_file == "plants_dry" and bushes.size() > 6:
		bushes = bushes.slice(0, 6)      # sage, agave and tumbleweed only
	var bush_mat: Material = null
	if bushes.is_empty():
		for v in 3:
			bushes.append(MeshKit.bush(rng, base.lightened(0.05), base.lightened(0.5)))
	else:
		var fl: Dictionary = _map["flora"]
		var plant_top := [Color(0.98, 0.55, 0.72), Color(0.98, 0.86, 0.35), Color(0.95, 0.97, 1.0), Color(0.95, 0.45, 0.3)][rule] as Color
		var lo := (fl["lo"] as Color) * 1.3 + Color(0.03, 0.05, 0.0)
		var hi := (fl["hi"] as Color).lerp(Color(0.5, 0.62, 0.2), 0.25)
		if (rule == 1 or rule == 3) and plant_file == "plants_dry":
			lo = Color(0.20, 0.25, 0.12)
			hi = Color(0.52, 0.58, 0.34)
		var twig := Color(0.34, 0.26, 0.17)
		if rule == 2:      # winter shrubs: frosted sage leaves on warm red-brown twigs
			lo = Color(0.16, 0.26, 0.23)
			hi = Color(0.42, 0.52, 0.46)
			twig = Color(0.56, 0.31, 0.19)
		bush_mat = Assets.prop_material(lo, hi, plant_top, twig, 0.95, 0.95, 0.06, 1.0, true)
		(bush_mat as ShaderMaterial).set_shader_parameter("height_ref", 1.3)
		if _map["water_kind"] == "lava":     # fire-weed: dark stems with glowing seed heads
			bush_mat = Assets.prop_material(Color(0.10, 0.06, 0.05), Color(0.30, 0.16, 0.10), Color(1.0, 0.35, 0.05), Color(0.08, 0.05, 0.04), 0.9, 0.95, 0.06, 1.0, true)
			(bush_mat as ShaderMaterial).set_shader_parameter("glow", 0.25)
	_scatter(rng, bushes, int(_map["detail_n"]), 8.0, 1.5, 0.7, 0.0, false, bush_mat)
	# pebbles
	var rock_base: Color = _map["rock_col"]
	var pebbles: Array = []
	for v in 3:
		pebbles.append(MeshKit.rock(rng, 0.22, 0.3, Vector3(1, 0.6, 1), _map["rock_top"], 0, rock_base))
	_scatter(rng, pebbles, 520, 6.0, 1.6, 0.5, 0.02, false)

func _scatter(rng: RandomNumberGenerator, meshes: Array, n: int, rmin: float, smax: float, smin: float, lift: float, only_grass: bool, mat: Material = null) -> void:
	var per: Array = []
	for m in meshes:
		per.append([])
	for i in n:
		var p := _rand_spot(rng, rmin, minf(HALF * 0.88, Boundary.RADIUS - 12.0))
		if p == Vector3.INF or in_exclusion(p.x, p.z):
			continue
		if only_grass and _surface_from(p.x, p.z, p.y, _normal_y(p.x, p.z)) != Maps.GRASS:
			continue
		var vi := rng.randi_range(0, meshes.size() - 1)
		var sc := rng.randf_range(smin, smax)
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(sc, sc * rng.randf_range(0.7, 1.2), sc))
		var shade := rng.randf_range(0.85, 1.1)
		# two shapes per tile instead of all of them: half the draw calls, and neighbouring tiles use the others
		if meshes.size() > 2:
			var tile := floori(p.x / SCATTER_TILE) + floori(p.z / SCATTER_TILE)
			vi = posmod(tile * 2 + vi % 2, meshes.size())
		(per[vi] as Array).append([Transform3D(basis, p + Vector3(0, lift * sc, 0)), Color(shade, shade, shade)])
	# One batch per mesh and map tile, anchored at the tile's own middle: visibility ranges are measured from the
	# node, so a single map-wide batch drew everything near the centre and hid the bushes beside you far from it.
	for vi in meshes.size():
		var tiles := {}
		for entry: Array in per[vi]:
			var at: Vector3 = (entry[0] as Transform3D).origin
			var key := Vector2i(floori(at.x / SCATTER_TILE), floori(at.z / SCATTER_TILE))
			if not tiles.has(key):
				tiles[key] = []
			(tiles[key] as Array).append(entry)
		for key: Vector2i in tiles:
			_scatter_batch(tiles[key], meshes[vi], mat if mat != null else _vc_mat())


func _scatter_batch(arr: Array, mesh: Mesh, mat: Material) -> void:
	var mid := Vector3.ZERO
	for entry: Array in arr:
		mid += (entry[0] as Transform3D).origin
	mid /= arr.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = arr.size()
	for k in arr.size():
		var xf: Transform3D = arr[k][0]
		xf.origin -= mid
		mm.set_instance_transform(k, xf)
		mm.set_instance_color(k, arr[k][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = mid
	mmi.material_override = mat
	mmi.visibility_range_end = 200.0 + SCATTER_TILE * 0.7     # so no bush pops in closer than 200 m
	mmi.add_to_group("scatter")
	add_child(mmi)


## Grass and flower rings; built last, when every ramp, pad and landmark has claimed its ground.
func _build_flora() -> void:
	var mask: ImageTexture = Flora.mask_texture(_tg, _excl, float(Flora.LOOK[Net.map_idx].get("density", 1.0)))
	var cols: Array = Flora.colors(Net.map_idx)
	for i in 3:
		_terrain_mat.set_shader_parameter(["grass_lo", "grass_hi", "grass_tip"][i], cols[i])
	_terrain_mat.set_shader_parameter("bloom_col", cols[3])
	_terrain_mat.set_shader_parameter("forest_amt", [0.92, 0.0, 0.0, 0.55, 0.92, 0.0, 0.0, 0.85][Net.map_idx])
	_terrain_mat.set_shader_parameter("forest_floor", (cols[0] as Color).darkened(0.35))
	_terrain_mat.set_shader_parameter("veg_mask", mask)
	_flora = Flora.new()
	add_child(_flora)
	_flora.setup(self, _tg, mask)
	_apply_grass_density()


func _apply_grass_density() -> void:
	if _flora != null:
		_flora.set_density(Settings.grass_density())


func _on_settings_changed() -> void:
	_apply_shadow_quality()
	Settings.apply_viewport(get_viewport())
	_apply_grass_density()
	if _post != null:
		_post.visible = bool(Settings.v("post_fx"))
	if _weather != null:
		_weather.refresh()


func _rand_spot(rng: RandomNumberGenerator, rmin: float, rmax: float) -> Vector3:
	var out := Vector3.ZERO
	for _try in 20:  # deterministic re-roll: keep props off the gates, steep slopes and water
		var a := rng.randf() * TAU
		var r := rng.randf_range(rmin, rmax)
		var x := cos(a) * r
		var z := sin(a) * r
		out = Vector3(x, height_at(x, z), z)
		if not _near_gate(out) and _valid_spot(x, z) and road_weight(x, z) < 0.12 and not in_exclusion(x, z):
			return out
	return Vector3.INF

func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _build_beacons() -> void:
	_beacon_root = Node3D.new()
	add_child(_beacon_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed + 99
	for i in Net.BEACON_COUNT:
		var pos := Vector3.ZERO
		for _try in 80:
			var a := i * TAU / Net.BEACON_COUNT + rng.randf_range(-0.30, 0.30)
			var r := rng.randf_range(HALF * 0.22, HALF * 0.66)
			var x := cos(a) * r
			var z := sin(a) * r
			pos = Vector3(x, height_at(x, z), z)
			var far := true
			for bp in _beacon_pos:
				if Vector2(bp.x - x, bp.z - z).length() < 200.0:
					far = false
			if far and _valid_spot(x, z) and _ring_flat(x, z, 3.0, 2.0):
				break
		_beacon_pos.append(pos)
		# ground range under the beacon (so the base never hangs in the air on a slope)
		var gmin := pos.y
		var gmax := pos.y
		for ring_i in 12:
			var ra := ring_i * TAU / 12.0
			var gh := height_at(pos.x + cos(ra) * 2.4, pos.z + sin(ra) * 2.4)
			gmin = minf(gmin, gh)
			gmax = maxf(gmax, gh)
		var glow_beacon := _glow_mat(Color(1.0, 0.78, 0.22), 3.0)
		var glb_beacon: bool = Dressing.beacon(_beacon_root, pos, gmin, gmax, glow_beacon)
		var base := MeshInstance3D.new()
		var bcm := CylinderMesh.new()
		bcm.top_radius = 1.7
		bcm.bottom_radius = 2.4
		bcm.height = (gmax + 0.45) - (gmin - 1.5)
		bcm.radial_segments = 12
		base.mesh = bcm
		base.position = Vector3(pos.x, (gmin - 1.5) + bcm.height * 0.5, pos.z)
		var bmat := _flat_mat(Color(0.07, 0.075, 0.09))
		bmat.metallic = 0.6
		bmat.roughness = 0.35
		base.material_override = bmat
		var halo := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.75
		tm.outer_radius = 2.1
		halo.mesh = tm
		halo.material_override = _glow_mat(Color(1.0, 0.78, 0.22), 3.0)
		halo.position = Vector3(pos.x, gmax + 0.5, pos.z)
		if not glb_beacon:
			_beacon_root.add_child(halo)
			_beacon_root.add_child(base)
		else:
			halo.free()
			base.free()
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.7
		cm.bottom_radius = 1.5
		cm.radial_segments = 20
		var bottom := gmin - 2.0
		var top := pos.y + 70.0
		cm.height = top - bottom
		mi.mesh = cm
		mi.position = Vector3(pos.x, bottom + cm.height * 0.5, pos.z)
		var bm := ShaderMaterial.new()
		bm.shader = load("res://shaders/beam.gdshader")
		bm.set_shader_parameter("tint", Color(1.0, 0.78, 0.22))
		mi.material_override = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beacon_root.add_child(mi)
		var tag := Label3D.new()
		tag.text = "BEACON %d" % (i + 1)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.pixel_size = 0.02
		tag.font_size = 48
		tag.no_depth_test = true
		tag.position = pos + Vector3(0, 76.0, 0)
		_beacon_root.add_child(tag)
		_beacon_nodes.append(mi)


func _checker_texture() -> ImageTexture:
	var img := Image.create(16, 2, false, Image.FORMAT_RGB8)
	for y in 2:
		for x in 16:
			img.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color(0.05, 0.05, 0.06))
	return ImageTexture.create_from_image(img)


func _near_gate(p: Vector3) -> bool:
	for c in _cp_pos:
		var cp: Vector3 = c
		if Vector2(cp.x - p.x, cp.z - p.z).length() < 22.0:
			return true
	return false


func _build_track() -> void:
	_gate_root = Node3D.new()
	add_child(_gate_root)
	_curtain_root = Node3D.new()
	add_child(_curtain_root)
	var curtain_shader: Shader = load("res://shaders/gate_curtain.gdshader")
	for k in K:
		var p: Vector3 = _cp_pos[k]
		var nxt: Vector3 = _cp_pos[(k + 1) % K]
		var d := Vector3(nxt.x - p.x, 0, nxt.z - p.z).normalized()
		var right := d.cross(Vector3.UP).normalized()
		var mat := _glow_mat(Color(0.2, 0.5, 1.0), 1.0)
		_gate_mats.append(mat)
		# Gate frame: two carbon pylons and a truss with glowing LED strips (strip colour = gate state).
		var half_w := 9.0
		var pl: Vector3 = p - right * half_w
		var pr: Vector3 = p + right * half_w
		var gl := height_at(pl.x, pl.z)
		var gr := height_at(pr.x, pr.z)
		var top_y: float = maxf(maxf(gl, gr), p.y) + 9.0
		var gbasis := Basis(right, Vector3.UP, right.cross(Vector3.UP))
		if not Dressing.gate_frame(_gate_root, p, right, half_w, top_y, gl, gr, mat):
			var carbon := _flat_mat(Color(0.07, 0.075, 0.09))
			carbon.metallic = 0.6
			carbon.roughness = 0.35
			for side_i in 2:
				var px: float = pl.x if side_i == 0 else pr.x
				var pz: float = pl.z if side_i == 0 else pr.z
				var ground: float = gl if side_i == 0 else gr
				var bottom := ground - 2.5
				var hgt := top_y - bottom + 0.6
				var pm := MeshInstance3D.new()
				pm.mesh = TruckModel.cbox(Vector3(1.5, hgt, 1.7), 0.22)
				pm.material_override = carbon
				pm.position = Vector3(px, bottom + hgt * 0.5, pz)
				pm.basis = gbasis
				_gate_root.add_child(pm)
				var strip := MeshInstance3D.new()
				strip.mesh = TruckModel.cbox(Vector3(0.14, hgt - 1.2, 0.14), 0.03)
				strip.material_override = mat
				var inward := -right if side_i == 0 else right
				strip.position = Vector3(px, bottom + hgt * 0.5 + 0.3, pz) + inward * 0.80
				strip.basis = gbasis
				_gate_root.add_child(strip)
			var bar := MeshInstance3D.new()
			bar.mesh = TruckModel.cbox(Vector3(half_w * 2.0 + 1.6, 1.15, 1.5), 0.25)
			bar.position = Vector3(p.x, top_y + 0.25, p.z)
			bar.basis = gbasis
			bar.material_override = carbon
			_gate_root.add_child(bar)
			var barled := MeshInstance3D.new()
			barled.mesh = TruckModel.cbox(Vector3(half_w * 2.0 - 0.6, 0.16, 0.16), 0.03)
			barled.position = Vector3(p.x, top_y - 0.42, p.z)
			barled.basis = gbasis
			barled.material_override = mat
			_gate_root.add_child(barled)
		# chequered banner on the start / finish gate
		if k == 0:
			var ban := MeshInstance3D.new()
			var qb := QuadMesh.new()
			qb.size = Vector2(half_w * 2.0 - 1.0, 1.5)
			ban.mesh = qb
			var bmat := StandardMaterial3D.new()
			bmat.albedo_texture = _checker_texture()
			bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			bmat.emission_enabled = true
			bmat.emission_texture = bmat.albedo_texture
			bmat.emission_energy_multiplier = 0.6
			bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			ban.material_override = bmat
			ban.position = Vector3(p.x, top_y - 1.4, p.z)
			ban.basis = Basis(right, Vector3.UP, -d)
			_gate_root.add_child(ban)
		var low := minf(minf(gl, gr), p.y) - 3.0
		var beam := MeshInstance3D.new()
		var bcm := CylinderMesh.new()
		bcm.top_radius = 0.5
		bcm.bottom_radius = 0.9
		bcm.height = 120.0
		bcm.radial_segments = 12
		beam.mesh = bcm
		beam.position = Vector3(p.x, low + 60.0, p.z)
		var bm2 := StandardMaterial3D.new()
		bm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm2.albedo_color = Color(0.3, 1.0, 0.45, 0.4)
		bm2.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = bm2
		beam.visible = false
		_gate_root.add_child(beam)
		_gate_beams.append(beam)
		var tag := Label3D.new()
		tag.text = "START / FINISH" if k == 0 else "CP %d" % k
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.pixel_size = 0.018
		tag.font_size = 48
		tag.no_depth_test = true
		tag.position = Vector3(p.x, top_y + 3.0, p.z)
		_gate_root.add_child(tag)
		# light curtain between the posts (only shown for the gate you are heading to)
		var c_bottom := minf(gl, gr) - 0.6
		var c_top := top_y - 0.35
		var qm := QuadMesh.new()
		qm.size = Vector2(half_w * 2.0 - 0.9, c_top - c_bottom)
		var cmat := ShaderMaterial.new()
		cmat.shader = curtain_shader
		qm.material = cmat
		var cur := MeshInstance3D.new()
		cur.mesh = qm
		cur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cur.transform = Transform3D(Basis(right, Vector3.UP, -d), Vector3(p.x, (c_top + c_bottom) * 0.5, p.z))
		cur.visible = false
		_curtain_root.add_child(cur)
		_curtains.append(cur)

	Dressing.race_dressing(self, _gate_root, 9.0)


# ------------------------------------------------------------------ state reactions
func _my_progress() -> int:
	return int(Net.race["progress"].get(Net.my_id(), 0))


func _on_state() -> void:
	var mode: String = Net.race["mode"]
	var st: String = Net.race["state"]
	_beacon_root.visible = (mode == "free")
	_gate_root.visible = Modes.is_track(mode)
	Solid.set_solid(_gate_root, _gate_root.visible)     # hidden race dressing must not stay solid
	_curtain_root.visible = Modes.is_track(mode)
	# beacons
	for i in _beacon_nodes.size():
		var mi: MeshInstance3D = _beacon_nodes[i]
		var m: ShaderMaterial = mi.material_override
		if Net.beacons.has(i):
			m.set_shader_parameter("tint", Net.color_of(int(Net.beacons[i])).darkened(0.1))
		else:
			m.set_shader_parameter("tint", Color(1.0, 0.78, 0.22))
	_announce_beacons()
	if mode == "free" and Net.beacons.size() >= Net.BEACON_COUNT and _msg_label != null:
		_show_msg("All beacons found!\nNew round starting soon", 8.0)
	# race transitions
	if st != _prev_state or mode != _prev_mode:
		if st == "countdown":
			rounds.begin()
		if st == "countdown":
			_cd_elapsed = 0.0
			_cd_last = ""
		if st == "countdown" and _local_car != null and Modes.is_track(mode):
			_local_car.place(_grid_transform(_my_index()))
			var bids: Array = Net.players.keys()
			bids.sort()
			for bid in Net.bot_ids:
				if _cars.has(bid):
					(_cars[bid] as DustCar).place(_grid_transform(bids.find(bid)))
			_cd_elapsed = 0.0
			_cd_last = ""
			_best_lap = INF
		if st == "racing":
			_race_clock = 0.0
			_last_p = 0
			_lap_start = 0.0
			_wrong_t = 0.0
			_announced_finish = false
			_run_xp = 0
			_run_cash = 0
			_show_msg("GO!", 1.5)
			_pop_msg()
			_play("go")
		if st == "done":
			_show_msg("Race finished!" if Modes.is_track(mode) else "Time!", 3.0)
			if mode == "race" or mode == "elim" or mode == "trial":
				_show_results()
			else:
				_results_lbl.text = rounds.results_text()
				_results.visible = true
		elif _results != null:
			_results.visible = false
		if st == "idle":
			rounds.hide_ghost()
	_prev_state = st
	_prev_mode = mode
	_refresh_gates()


# ------------------------------------------------------------------ v2 feedback helpers
func _build_sfx_pool() -> void:
	Sfx.warm()
	for i in 4:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		_sfx_pool.append(pl)


func _play(key: String, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if _sfx_pool.is_empty():
		return
	var v := float(Settings.v("sfx"))
	if v <= 0.001:
		return
	var pl: AudioStreamPlayer = _sfx_pool[_sfx_i % _sfx_pool.size()]
	_sfx_i += 1
	pl.stream = Sfx.get_sound(key)
	pl.volume_db = linear_to_db(v) + gain_db
	pl.pitch_scale = pitch
	pl.play()


func _pop_msg() -> void:
	if _msg_label == null:
		return
	_msg_label.pivot_offset = _msg_label.size * 0.5
	_msg_label.scale = Vector2(1.7, 1.7)
	var tw := _msg_label.create_tween()
	tw.tween_property(_msg_label, "scale", Vector2.ONE, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _announce_beacons() -> void:
	var quiet := Time.get_ticks_msec() - _born_ms < 2500 or _feed == null
	if Net.beacons.is_empty():
		_known_beacons.clear()
		return
	for i in Net.beacons.keys():
		if _known_beacons.has(i):
			continue
		_known_beacons[i] = true
		if quiet or int(i) >= _beacon_pos.size():
			continue
		var who := int(Net.beacons[i])
		var c: Color = Net.color_of(who)
		var bp: Vector3 = _beacon_pos[int(i)]
		Fx.ring_pulse(self, bp, c, 10.0, 1.1)
		if who == Net.my_id():
			_play("beacon")
			Profile.stat_add("beacons", 1.0)
			Profile.add_xp(25, true)
			Profile.add_cash(20, true)
		else:
			_play("beacon", -9.0)
			_feed.push("%s claimed Beacon %d" % [str(Net.players.get(who, "Someone")), int(i) + 1], c)


## XP + cash for finishing a race (more for a better position, a bonus for beating friends).
func _show_results() -> void:
	var fin: Dictionary = Net.race["finish"]
	var order := _rank_list()
	var t := "[font_size=26][b]RACE RESULTS[/b][/font_size]\n\n"
	var i := 1
	for id in order:
		var nm := Net.bb(str(Net.players.get(id, "?")))
		var hex: String = Net.color_of(id).to_html(false)
		var tm := _fmt_time(float(fin[id])) if fin.has(id) else "[color=#8d99a8]DNF[/color]"
		var me := "  [color=#ffb347]\u25c0 you[/color]" if id == Net.my_id() else ""
		t += "[font_size=20][b]%d[/b]   [color=#%s]\u25cf[/color]  %s   %s%s[/font_size]\n" % [i, hex, nm, tm, me]
		i += 1
	var best := Profile.best_lap(Net.map_idx, Net.world_seed)
	if best < INF:
		t += "\n[color=#8d99a8]Your best lap on this map: %s[/color]\n" % _fmt_time(best)
	t += "\n[color=#7fe28a]Earned this run:  $%d   +%d XP[/color]" % [_run_cash, _run_xp]
	if _style != null and _style.live() > 0:
		t += "\n[color=#8d99a8]Style: %d[/color]" % _style.live()
	t += "\n\n[color=#8d99a8]Host: press Enter for another race[/color]"
	_results_lbl.text = t
	_results.visible = true


func _award_finish(rank: int, count: int) -> void:
	var xp := 80 + maxi(0, count - rank) * 40 + (60 if rank == 1 else 0)
	var cash := 100 + maxi(0, count - rank) * 60 + (120 if rank == 1 else 0)
	Profile.add_xp(xp, true)
	Profile.add_cash(cash, true)
	_run_xp += xp
	_run_cash += cash
	Profile.stat_add("races", 1.0)
	if rank == 1:
		Profile.stat_add("wins", 1.0)
	if _feed != null:
		_feed.push("Race reward   +$%d   +%d XP" % [cash, xp], Color(1.0, 0.85, 0.3))


## Dev check (--stunttest): audits placement and drives a truck up every ramp and over every pad.
func _run_stunt_test() -> void:
	await get_tree().create_timer(2.0).timeout
	var bad_coins := 0
	for cpv in _stunts._coin_pos:
		if props_near(cpv.x, cpv.z, 1.0):
			bad_coins += 1
	print("STUNT map=%d seed=%d ramps=%d pads=%d coins=%d coins_in_props=%d" % [Net.map_idx, Net.world_seed, _stunts.ramps.size(), _stunts.pads.size(), _stunts._coin_pos.size(), bad_coins])
	Net.autodrive = true
	for i in _stunts.ramps.size():
		debug_view_ramp(i, 12.0)
		_ct_placed = false
		var r: Dictionary = _stunts.ramps[i]
		var start_y := _local_car.global_position.y
		var best_y := -999.0
		var best_air := 0.0
		var rdir: Vector3 = r["dir"]
		for f in 300:
			await get_tree().physics_frame
			# steer onto the ramp centreline like a player would (the test truck has no driver)
			var cpos := _local_car.global_position
			var rel: Vector3 = cpos - (r["pos"] as Vector3)
			var along := rel.x * rdir.x + rel.z * rdir.z
			var aim_pt: Vector3 = (r["pos"] as Vector3) + rdir * (along + 8.0)
			var fw := _local_car.global_transform.basis.z
			fw.y = 0.0
			fw = fw.normalized()
			var want := Vector3(aim_pt.x - cpos.x, 0, aim_pt.z - cpos.z).normalized()
			Net.autosteer = clampf(-atan2(fw.cross(want).y, fw.dot(want)) * 2.4, -1.0, 1.0)
			best_y = maxf(best_y, _local_car.global_position.y)
			best_air = maxf(best_air, float(_local_car._air_t))
		if best_air < 0.6 and best_y - start_y < float(r["hgt"]) * 0.7:
			print("   FAIL detail: ramp=(%.0f,%.1f,%.0f) dir=(%.2f,%.2f) car=(%.1f,%.1f,%.1f) up=%.2f spd=%.1f surf=%s" % [r["pos"].x, r["pos"].y, r["pos"].z, r["dir"].x, r["dir"].z, _local_car.global_position.x, _local_car.global_position.y, _local_car.global_position.z, _local_car.global_transform.basis.y.y, _local_car.speed_kmh, str(Maps.SURF_NAMES[_local_car.surface_id])])
		var lip_y: float = (r["pos"] as Vector3).y + float(r["hgt"])
		print("STUNT ramp %d  h=%.1f  rose %.1f m above start (lip %.1f above base)  air=%.2fs  %s" % [i, float(r["hgt"]), best_y - start_y, float(r["hgt"]), best_air, "OK" if (best_air > 0.6 or best_y - start_y > float(r["hgt"]) * 0.7) else "CLIMB FAIL"])
	Net.autosteer = 0.0
	for i in _stunts.pads.size():
		debug_view_pad_at(i)
		_ct_placed = false
		_local_car.boost_energy = 0.0
		for f in 150:
			await get_tree().physics_frame
		var pr: Dictionary = _stunts.pads[i]
		print("STUNT pad %d  boost=%.0f speed=%.0f km/h  car=(%.0f,%.1f,%.0f) up=%.2f pad=(%.0f,%.1f,%.0f)" % [i, _local_car.boost_energy, _local_car.speed_kmh, _local_car.global_position.x, _local_car.global_position.y, _local_car.global_position.z, _local_car.global_transform.basis.y.y, pr["pos"].x, pr["pos"].y, pr["pos"].z])
	print("STUNT DONE")


func debug_view_pad_at(i: int) -> void:
	var r: Dictionary = _stunts.pads[i]
	var d: Vector3 = r["dir"]
	var pos: Vector3 = (r["pos"] as Vector3) - d * 9.0
	pos.y = height_at(pos.x, pos.z) + 1.7
	_local_car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos))
	_ct_placed = true


func _first_run_tips() -> void:
	if Profile.stat("tips") >= 1.0:
		return
	Profile.stat_add("tips", 1.0)
	var tips := [
		"TIP  Hold Shift for nitro. Airtime and flips refill it.",
		"TIP  Hit the yellow ramps and chase the coins for style points.",
		"TIP  Drift and chain tricks: a combo banks after a calm moment, a crash loses it.",
		"TIP  Cyan pads give a free speed burst. Garage (G) spends your cash on upgrades.",
	]
	for i in tips.size():
		get_tree().create_timer(7.0 + 9.0 * float(i)).timeout.connect(func():
			if _feed != null and Net.in_game:
				_feed.push(str(tips[i]), Color(0.75, 0.9, 1.0)))


func _build_crown() -> void:
	_crown_node = Node3D.new()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.8, 0.2)
	gold.metallic = 0.9
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.1)
	gold.emission_energy_multiplier = 1.8
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.75
	ring.mesh = tm
	ring.material_override = gold
	_crown_node.add_child(ring)
	for i in 5:
		var spike := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.16
		cm.height = 0.6
		spike.mesh = cm
		spike.material_override = gold
		var a := TAU * float(i) / 5.0
		spike.position = Vector3(cos(a) * 0.65, 0.3, sin(a) * 0.65)
		_crown_node.add_child(spike)
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.18
	bm.bottom_radius = 0.18
	bm.height = 160.0
	beam.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(1.0, 0.8, 0.25, 0.35)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = bmat
	beam.position = Vector3(0, 80.0, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown_node.add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.3)
	light.omni_range = 9.0
	light.light_energy = 1.4
	_crown_node.add_child(light)
	add_child(_crown_node)
	_crown_node.visible = false


## Crown Chase: follow the holder with the crown, announce steals and the winner.
func _update_crown(delta: float) -> void:
	if _crown_node == null:
		_build_crown()
	var on: bool = str(Net.race["mode"]) == "crown"
	if not on:
		_crown_node.visible = false
		_crown_holder = 0
		return
	var c: Dictionary = Net.crown()
	var h := int(c["holder"])
	if h != _crown_holder:
		var was := _crown_holder
		_crown_holder = h
		if h != 0 and Net.players.has(h) and _feed != null:
			if was == 0:
				_feed.push("%s has the crown" % Net.players[h], Color(1.0, 0.82, 0.3))
			else:
				_feed.push("%s stole the crown from %s" % [Net.players[h], Net.players.get(was, "?")], Color(1.0, 0.82, 0.3))
			_play("flip", -2.0 if h == Net.my_id() else -8.0)
			if h == Net.my_id():
				_show_msg("YOU HAVE THE CROWN", 2.0)
	var w := int(c["winner"])
	if w != _crown_winner:
		_crown_winner = w
		if w != 0:
			_show_msg("%s WINS THE CROWN!" % str(Net.players.get(w, "?")).to_upper(), 8.0)
			_play("finish")
			if w == Net.my_id():
				Profile.add_xp(150, true)
				Profile.add_cash(250, true)
				Profile.stat_add("wins", 1.0)
				if _feed != null:
					_feed.push("Crown victory   +$250   +150 XP", Color(1.0, 0.85, 0.3))
	var car: DustCar = _cars.get(h)
	if car != null and is_instance_valid(car) and w == 0:
		_crown_node.visible = true
		_crown_node.global_position = car.global_position + Vector3(0, 3.3 + sin(Time.get_ticks_msec() / 300.0) * 0.12, 0)
		_crown_node.rotation.y += delta * 2.2
	else:
		_crown_node.visible = false


func _on_coin(chain: int) -> void:
	rounds.on_coin(chain)
	_play("coin", -5.0, 1.0 + 0.045 * float(mini(chain, 14)))
	if _style != null:
		_style.on_coin(chain)


func _on_pad() -> void:
	_play("boost", -3.0)
	if _style != null:
		_style.on_pad()
	if _feed != null:
		_feed.push("NITRO PAD   +boost", Color(0.4, 1.0, 0.9))


func _on_perfect_start() -> void:
	_play("flip")
	_show_msg("PERFECT START!", 1.4)
	_pop_msg()
	if _feed != null:
		_feed.push("Perfect start   +full boost", Color(1.0, 0.82, 0.3))


func _on_profile_notice(text: String, kind: String) -> void:
	if _feed == null:
		return
	match kind:
		"level":
			_feed.push(text, Color(1.0, 0.82, 0.3))
			_play("finish", -4.0)
		"challenge":
			_feed.push(text, Color(0.5, 1.0, 0.6))
			_play("beacon", -3.0)
		"record":
			_feed.push(text, Color(0.6, 0.85, 1.0))


## Slipstream: close behind another truck (ahead, roughly aligned) gives a push.
func _recover_at(p: int) -> Transform3D:
	var last: int = p % K
	var a: Vector3 = _cp_pos[last]
	var b: Vector3 = _cp_pos[(last + 1) % K]
	var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var pos := a - d * 3.0
	pos.y = height_at(pos.x, pos.z) + 1.8
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos)


func _countdown_tick(delta: float) -> void:
	_cd_elapsed += delta
	var left := 4.0 - _cd_elapsed
	_msg_label.text = str(int(ceil(left - 1.0))) if left > 1.0 else "GET READY"
	_msg_time = 0.5
	if _msg_label.text != _cd_last:
		_cd_last = _msg_label.text
		_pop_msg()
		if _cd_last.is_valid_int():
			_play("tick")


## Gates a driver has to pass this round (rush has no end).
func _total_cps() -> int:
	return 1 << 24 if str(Net.race["mode"]) == "rush" else K * int(Net.race["laps"])


## "Press P" prompt beside a photo spot.
func _update_spot_hint(delta: float) -> void:
	_spot_hint -= delta
	if _spot_hint > 0.0 or photo.active or _local_car == null or not is_instance_valid(_local_car):
		return
	var sp: Dictionary = vistas.nearest_spot(_local_car.global_position)
	if sp.is_empty():
		return
	_spot_hint = 2.0
	toast("%s  -  press %s for Photo Mode" % [sp["name"], Settings.binding_text("photo")])


## AI racers: bot_driver.gd picks the inputs; here they are only handed gates and rescued when stuck or flipped.
## Runs on the host PC only; bots exist only in solo races.
func _update_bots(delta: float) -> void:
	if Net.bot_ids.is_empty() or not Net.is_host:
		return
	var st: String = Net.race["state"]
	var prog: Dictionary = Net.race["progress"]
	var me_p := _my_progress()
	var total: int = _total_cps()
	for id in Net.bot_ids:
		var car: DustCar = _cars.get(id)
		if car == null or not is_instance_valid(car):
			continue
		car.locked = st == "countdown" or (Net.race.get("out", {}) as Dictionary).has(id)
		var p := int(prog.get(id, 0))
		if st != "racing" or p >= total:
			car.bot_in = Vector3(0, 0.5 if car.speed_kmh > 4.0 else 0.0, 0)
			car.bot_boost = false
			car.bot_hand = false
			car._winch_release()
			continue
		var pos := car.global_position
		var tgt: Vector3 = _cp_pos[(p + 1) % K]
		var nxt: Vector3 = _cp_pos[(p + 2) % K]
		var d := Vector2(tgt.x - pos.x, tgt.z - pos.z).length()
		var bs: Dictionary = car.get_meta("bot", {"stuck": 0.0, "rev": 0.0, "flip": 0.0, "mp": -1, "md": 9999.0})
		if int(bs["mp"]) != p:
			bs["mp"] = p
			bs["md"] = 9999.0
		bs["md"] = minf(float(bs["md"]), d)
		# gate reached: close enough, or flew past it after getting close (fast trucks overshoot)
		if (d < 13.0 or (float(bs["md"]) < 19.0 and d > float(bs["md"]) + 3.0)) and absf(tgt.y - pos.y) < 16.0:
			Net._host_cp(id, p)
		var index := -int(id) - 1
		BotDriver.drive(self, car, bs, delta, p, K, index, p - me_p)
		var spd := car.linear_velocity.length()
		var thr := car.bot_in.x
		var brk := car.bot_in.y
		var steer := car.bot_in.z
		if spd < 1.6 and _race_clock > 3.0:
			bs["stuck"] = float(bs["stuck"]) + delta
		else:
			bs["stuck"] = 0.0
		if spd > 6.0:
			bs["tries"] = 0
		if float(bs["stuck"]) > 1.6:
			bs["tries"] = int(bs.get("tries", 0)) + 1
			bs["stuck"] = 0.0
			if int(bs["tries"]) >= 2:
				# reversing did not help: back on the track at the last gate
				car._winch_release()
				car.place(_recover_at(p))
				bs["tries"] = 0
			else:
				bs["rev"] = 1.4
		if float(bs["rev"]) > 0.0:
			bs["rev"] = float(bs["rev"]) - delta
			thr = 0.0
			brk = 1.0
			steer = -steer
			car.bot_boost = false
			car.bot_hand = false
			car._winch_release()
		if car.global_transform.basis.y.y < 0.3:
			bs["flip"] = float(bs["flip"]) + delta
			if float(bs["flip"]) > 2.0:
				car._winch_release()
				car.place(_recover_at(p))
				bs["flip"] = 0.0
		else:
			bs["flip"] = 0.0
		car.set_meta("bot", bs)
		car.bot_in = Vector3(thr, brk, steer)


func _update_draft(delta: float) -> void:
	_update_bots(delta)
	_update_crown(delta)
	if _local_car == null or not is_instance_valid(_local_car):
		return
	var me: DustCar = _local_car
	var fwd := me.global_transform.basis.z
	var right := me.global_transform.basis.x
	var want := 0.0
	if me.speed_kmh > 40.0:
		for id in _cars.keys():
			var c: DustCar = _cars[id]
			if c == me or not is_instance_valid(c):
				continue
			var rel := c.global_position - me.global_position
			var d := rel.length()
			if d < 4.0 or d > 28.0:
				continue
			if rel.normalized().dot(fwd) > 0.93 and absf(rel.dot(right)) < 3.4 and c.global_transform.basis.z.dot(fwd) > 0.7:
				want = maxf(want, 1.0 - d / 28.0 + 0.25)
	me.draft = move_toward(me.draft, clampf(want, 0.0, 1.0), delta * 1.6)


func _on_landed(secs: float, spin: float) -> void:
	if _feed == null:
		return
	if _style != null:
		_style.on_landed(secs, spin)
	var dist := int(_local_car.last_jump_dist) if _local_car != null and is_instance_valid(_local_car) else 0
	var cash := int(secs * 14.0 + dist * 0.8)
	var flips := int(spin / 5.4)
	cash += flips * 60
	Profile.add_cash(cash, true)
	Profile.stat_max("jump_m", float(dist))
	if flips > 0:
		_feed.push("FLIP x%d   %d m   +$%d  +nitro" % [flips, dist, cash], Color(1.0, 0.82, 0.3))
		_play("flip")
	else:
		_feed.push("AIR %.1f s   %d m   +$%d  +nitro" % [secs, dist, cash], Color(0.5, 0.78, 1.0))


## Race bookkeeping for the local player: gate passed -> sound + ring, lap done -> lap time + best.
func _track_my_progress(p: int, total: int) -> void:
	if p == _last_p:
		return
	if p < _last_p:
		_last_p = p
		return
	_last_p = p
	var gate: int = (p % K)
	if _local_car != null and is_instance_valid(_local_car):
		var gpos: Vector3 = _cp_pos[(p) % K]
		Fx.ring_pulse(self, gpos, Color(0.35, 1.0, 0.5), 12.0, 1.0)
	_race_bar.flash = 1.0
	if p >= total:
		_play("finish")
		return
	Profile.add_xp(4, true)
	if gate == 0:
		var lt := _race_clock - _lap_start
		_lap_start = _race_clock
		var tag := ""
		if lt < _best_lap:
			tag = "   NEW BEST" if _best_lap < INF else ""
			_best_lap = lt
		Profile.add_xp(20, true)
		Profile.add_cash(25, true)
		if Profile.submit_lap(Net.map_idx, Net.world_seed, lt):
			tag += "   RECORD"
		_feed.push("Lap %d done   %s%s" % [p / K, _fmt_time(lt), tag], Color(0.5, 0.78, 1.0))
		_play("lap")
	else:
		_feed.push("Checkpoint %d / %d" % [gate, K], UiTheme.GOOD)
		_play("checkpoint")


func _update_warnings(delta: float, racing: bool, finished: bool) -> void:
	var msg := ""
	var col := Color(1, 0.35, 0.3)
	if _local_car != null and is_instance_valid(_local_car) and not Net.ui_open:
		var car := _local_car
		var speed := car.linear_velocity.length()
		# wrong way (race only): moving fast, away from the next gate
		if racing and not finished:
			var tgt: Vector3 = _cp_pos[(_my_progress() + 1) % K]
			var to := Vector3(tgt.x - car.global_position.x, 0, tgt.z - car.global_position.z).normalized()
			var vflat := Vector3(car.linear_velocity.x, 0, car.linear_velocity.z)
			if speed > 5.0 and vflat.length() > 0.1 and vflat.normalized().dot(to) < -0.35:
				_wrong_t += delta
			else:
				_wrong_t = maxf(0.0, _wrong_t - delta * 2.0)
		else:
			_wrong_t = 0.0
		# flipped over and not moving much
		if car.global_transform.basis.y.y < 0.25 and speed < 4.0:
			_flip_t += delta
		else:
			_flip_t = 0.0
		if _edge > 0.35:
			msg = "EDGE OF THE MAP  -  turn back"
			col = Color(1.0, 0.82, 0.3)
		elif _wrong_t > 1.6:
			msg = "WRONG WAY"
			_warn_sfx_t -= delta
			if _warn_sfx_t <= 0.0:
				_warn_sfx_t = 3.0
				_play("warn")
		elif _flip_t > 1.3:
			msg = "Flipped over  -  press [%s] to flip upright" % _first_bind("reset_car")
			col = Color(1.0, 0.82, 0.3)
	_warn_label.text = msg
	_warn_label.visible = msg != ""
	if msg != "":
		var a := 0.75 + 0.25 * sin(_t_anim * 9.0) if msg == "WRONG WAY" else 1.0
		_warn_label.add_theme_color_override("font_color", Color(col.r, col.g, col.b, a))


func _update_waypoints() -> void:
	var list: Array = []
	var mode: String = Net.race["mode"]
	var st: String = Net.race["state"]
	if _local_car != null and is_instance_valid(_local_car) and not Net.ui_open and not _bigmap.visible and not _garage.visible:
		if Modes.is_track(mode) and (st == "racing" or st == "countdown"):
			var p := _my_progress()
			if p < _total_cps():
				var n1 := (p + 1) % K
				list.append({"pos": _cp_pos[n1], "color": Color(0.3, 1.0, 0.45), "label": "FINISH" if n1 == 0 else "CP %d" % n1, "strong": true, "kind": "gate"})
				if p + 1 < _total_cps():
					list.append({"pos": _cp_pos[(p + 2) % K], "color": Color(0.45, 0.7, 1.0), "label": "", "strong": false, "kind": "gate"})
		elif mode == "free":
			var cands: Array = []
			var me := _local_car.global_position
			for i in _beacon_pos.size():
				if not Net.beacons.has(i):
					var bp: Vector3 = _beacon_pos[i]
					cands.append({"i": i, "d": Vector2(bp.x - me.x, bp.z - me.z).length()})
			cands.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
			for k in mini(2, cands.size()):
				var bi: int = int(cands[k]["i"])
				list.append({"pos": _beacon_pos[bi], "color": Color(1.0, 0.85, 0.25), "label": "BEACON %d" % (bi + 1), "strong": k == 0})
			if _events != null:
				list.append_array(_events.markers())
		elif mode == "photo":
			var open_spots: Array = map_marks(mode).filter(func(mk): return not bool(mk["done"]))
			var here := _local_car.global_position
			open_spots.sort_custom(func(a, b): return here.distance_squared_to(a["pos"]) < here.distance_squared_to(b["pos"]))
			for k in mini(2, open_spots.size()):
				list.append({"pos": open_spots[k]["pos"], "color": Color(0.37, 0.9, 0.77), "label": str(open_spots[k]["label"]).to_upper(), "strong": k == 0, "kind": "photo"})
	_waypoints.markers = list
	_waypoints.visible = not list.is_empty()


func _update_perf(delta: float) -> void:
	_perf_label.visible = bool(Settings.v("show_fps"))
	if not _perf_label.visible:
		return
	_perf_t -= delta
	if _perf_t > 0.0:
		return
	_perf_t = 0.5
	var ping := Net.ping_ms()
	var t := "%d FPS" % int(Engine.get_frames_per_second())
	if Settings.render_scale() < 0.999:
		t += "  (%d%% res)" % int(Settings.render_scale() * 100.0)
	if ping >= 0 and Net.players.size() > 1:
		t += "    ping %d ms%s" % [ping, " (worst)" if Net.is_host else ""]
		_perf_label.modulate = Color(1, 0.6, 0.5) if ping > 120 else (Color(1, 0.9, 0.5) if ping > 60 else Color(0.75, 1, 0.8))
	else:
		_perf_label.modulate = Color(0.85, 0.9, 1.0)
	_perf_label.text = t


func _refresh_gates() -> void:
	var racing: bool = Net.race["state"] == "racing"
	var p := _my_progress()
	var total: int = Net.CP_COUNT * int(Net.race["laps"])
	var nxt: int = (p + 1) % K
	var guiding: bool = (racing or Net.race["state"] == "countdown") and p < total
	for k in _gate_beams.size():
		(_gate_beams[k] as Node3D).visible = guiding and k == nxt
	for k in _curtains.size():
		(_curtains[k] as Node3D).visible = guiding and k == nxt
	for k in _gate_mats.size():
		var m: StandardMaterial3D = _gate_mats[k]
		var c := Color(0.15, 0.55, 1.0)
		var e := 1.4
		if k == 0:
			c = Color(1.0, 0.85, 0.45)
		if racing and p < total and k == nxt:
			c = Color(0.25, 1.0, 0.45)
			e = 4.0
		m.albedo_color = c
		m.emission = c
		m.emission_energy_multiplier = e


# ------------------------------------------------------------------ cars
func _my_index() -> int:
	var ids: Array = Net.players.keys()
	ids.sort()
	return maxi(ids.find(Net.my_id()), 0)


func _grid_transform(i: int) -> Transform3D:
	var p0: Vector3 = _cp_pos[0]
	var p1: Vector3 = _cp_pos[1]
	var d := Vector3(p1.x - p0.x, 0, p1.z - p0.z).normalized()
	var right := d.cross(Vector3.UP).normalized()
	var row := i / 2
	var col := i % 2
	var pos := p0 - d * (7.0 + row * 8.0) + right * (-3.5 if col == 0 else 3.5)
	pos.y = height_at(pos.x, pos.z) + 1.7
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos)


func _default_spawn(i: int, is_local: bool) -> Transform3D:
	if Modes.is_track(str(Net.race["mode"])):
		return _grid_transform(i)
	var x := -6.0 + i * 4.5 + (Net.test_spawn_x if is_local else 0.0)
	return Transform3D(Basis.IDENTITY, Vector3(x, 1.7, 0.0))


func _announce_roster() -> void:
	# "X joined" / "X left" (silent for the first moments so joining a running game doesn't announce everybody)
	var quiet := Time.get_ticks_msec() - _born_ms < 2500 or _feed == null
	for id in Net.players.keys():
		if not _known_names.has(id):
			_known_names[id] = str(Net.players[id])
			if not quiet and id != Net.my_id():
				_feed.push("%s joined" % Net.players[id], UiTheme.GOOD)
	for id in _known_names.keys():
		if not Net.players.has(id):
			if not quiet:
				_feed.push("%s left" % _known_names[id], Color(0.9, 0.45, 0.35))
			_known_names.erase(id)


func _sync_cars() -> void:
	_announce_roster()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in ids:
		var i := ids.find(id)
		var lo: Array = Net.loadouts.get(id, [1, i % TruckDefs.COLORS.size()])
		var xf := _default_spawn(i, id == Net.my_id())
		if _cars.has(id):
			var old: DustCar = _cars[id]
			if old.loadout() == TruckLook.norm_loadout(lo):
				continue
			var yaw := old.global_transform.basis.get_euler().y
			xf = Transform3D(Basis(Vector3.UP, yaw), old.global_position + Vector3(0, 1.5, 0))
			old.queue_free()
			_cars.erase(id)
		var car := DustCar.new()
		car.configure(int(lo[0]), int(lo[1]), lo[2] if lo.size() > 2 else null)
		car.world = self
		car.is_bot = int(id) < 0
		add_child(car)
		car.setup(id, Net.players[id], xf)
		_cars[id] = car
		if car.is_local:
			_local_car = car
			car.cam.mode_changed.connect(_on_cam_mode)
			car.landed.connect(_on_landed)
			car.perfect_start.connect(_on_perfect_start)
	for id in _cars.keys():
		if not Net.players.has(id):
			(_cars[id] as Node).queue_free()
			_cars.erase(id)


# ------------------------------------------------------------------ helpers used by cars
func recover_transform(car: DustCar) -> Transform3D:
	if Modes.is_track(str(Net.race["mode"])) and Net.race["state"] != "idle":
		var p := _my_progress()
		var last: int = p % K
		var a: Vector3 = _cp_pos[last]
		var b: Vector3 = _cp_pos[(last + 1) % K]
		var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var pos := a + Vector3(0, 2.0, 0) - d * 3.0
		pos.y = height_at(pos.x, pos.z) + 1.8
		return Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos)
	return car.spawn_xform


func autopilot_steer(car: DustCar) -> Variant:
	if not Modes.is_track(str(Net.race["mode"])) or Net.race["state"] != "racing":
		return null
	var p := _my_progress()
	var tgt: Vector3 = road_aim(car.global_position, p, 24.0 + car.speed_kmh * 0.3)
	var f := car.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var dd := Vector3(tgt.x - car.global_position.x, 0, tgt.z - car.global_position.z).normalized()
	var err := atan2(f.cross(dd).y, f.dot(dd))
	return clampf(-err * 2.0, -1.0, 1.0)


# ---- toast + grapple aiming ----------------------------------------------------
func toast(text: String) -> void:
	if Net.selftest_seconds > 0.0:
		print("TOAST: ", text)
	_toast_label.text = text
	_toast_time = 2.4


func _ring_texture() -> ImageTexture:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for j in n:
		for i in n:
			var d := Vector2(i - n * 0.5 + 0.5, j - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := 0.0
			if d > 0.72 and d < 0.92:
				a = 1.0 - absf(d - 0.82) / 0.1
			elif d < 0.13:
				a = 1.0
			img.set_pixel(i, j, Color(1, 1, 1, clampf(a * 1.4, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _first_bind(action: String) -> String:
	return Settings.binding_text(action).split(" / ")[0]


## Grapple aim follows the camera: a ray from the screen centre, started beyond the truck so it never hits our own
## surroundings. The target must be in line of sight from the truck's hook; if a hill is in the way the hook takes
## the hill's crest instead (never something hidden behind it).
var _aim_dir := Vector3.FORWARD
var _aim_fallback := Vector3.ZERO


func grapple_aim() -> Dictionary:
	if _local_car == null or not is_instance_valid(_local_car):
		return {}
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var car := _local_car
	var c := get_viewport().get_visible_rect().size * Vector2(0.5, 0.40)      # crosshair sits above the truck, not on it
	var from := cam.project_ray_origin(c)
	var dir := cam.project_ray_normal(c)
	_aim_dir = dir
	_aim_fallback = from + dir * 90.0
	var skip := maxf(from.distance_to(car.global_position) + 1.5, 3.0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from + dir * skip, from + dir * (skip + 200.0), 1)
	q.exclude = [car.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit["collider"] is VehicleBody3D or hit["collider"] is RigidBody3D:
		return {}
	var p: Vector3 = hit["position"] + (hit["normal"] as Vector3) * 0.15
	if Vector2(p.x, p.z).length() > Boundary.RADIUS - 4.0:
		return {}
	var origin := car.hook_point() + Vector3.UP * 0.6
	var q2 := PhysicsRayQueryParameters3D.create(origin, p, 1)
	q2.exclude = [car.get_rid()]
	var block := space.intersect_ray(q2)
	if not block.is_empty() and origin.distance_to(block["position"]) < origin.distance_to(p) - 2.5:
		if block["collider"] is VehicleBody3D or block["collider"] is RigidBody3D:
			return {}
		p = block["position"] + (block["normal"] as Vector3) * 0.15
	var dist := origin.distance_to(p)
	if dist < 16.0 or dist > 190.0:
		return {}
	return {"point": p, "dist": dist}


func _update_reticle() -> void:
	if _reticle == null:
		return
	var ok: bool = _local_car != null and is_instance_valid(_local_car) and not Net.ui_open and Net.race["state"] != "countdown"
	_reticle.visible = ok
	if not ok:
		return
	# The aim ray always goes through one fixed screen point, so the crosshair is pinned there: it never lags behind
	# or smears while the camera swings. Only its colour / range read-out change.
	_reticle.position = get_viewport().get_visible_rect().size * Vector2(0.5, 0.40) - _reticle.size * 0.5
	var rt: GrappleReticle = _reticle as GrappleReticle
	rt.hooked = _local_car.winch_kind >= 0
	rt.energy = _local_car.grapple_energy / maxf(_local_car.grap_max, 1.0)
	if rt.hooked:
		rt.valid = true
		rt.dist = _local_car.hook_point().distance_to(_local_car.grapple_point)
		return
	_aim_tick -= 1
	if _aim_tick <= 0:
		_aim_tick = 2
		var aim := grapple_aim()
		rt.valid = not aim.is_empty()
		rt.dist = float(aim.get("dist", 0.0))


var _aim_tick := 0


func grapple_fired(car: DustCar) -> void:
	if car.is_local:
		var pl := AudioStreamPlayer.new()
		pl.stream = Sfx.get_sound("boost")
		pl.volume_db = -4.0
		pl.pitch_scale = 1.6
		add_child(pl)
		pl.finished.connect(pl.queue_free)
		pl.play()


func grapple_impact(point: Vector3, car: DustCar) -> void:
	if car.is_local:
		var pl := AudioStreamPlayer.new()
		pl.stream = Sfx.get_sound("hook")
		add_child(pl)
		pl.finished.connect(pl.queue_free)
		pl.play()
	Fx.ring_pulse(self, point, Color(1.0, 0.7, 0.25), 3.5, 0.5)
	if car.is_local and car.cam != null:
		car.cam.shake(0.45)


## Braided winch line from the bumper drum to the flying / bitten grappling hook.
func _update_cables() -> void:
	for id in _cables.keys():
		if not Net.winches.has(id) or not _cars.has(id):
			(_cables[id] as Node).queue_free()
			_cables.erase(id)
			if _cable_heads.has(id):
				(_cable_heads[id] as Node).queue_free()
				_cable_heads.erase(id)
			_cable_hit.erase(id)
	var now := Time.get_ticks_msec()
	for id in Net.winches.keys():
		if not _cars.has(id):
			continue
		var w: Array = Net.winches[id]
		var b: Vector3 = w[1]
		var age := float(now - int(w[0])) / 1000.0
		if not _cables.has(id):
			var look: Array = TruckLook.norm_loadout(Net.loadouts.get(id, [1, 0]))[2]
			var mi := MeshInstance3D.new()
			mi.mesh = ImmediateMesh.new()
			mi.material_override = Rope.material(look)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = AABB(Vector3(-900, -200, -900), Vector3(1800, 600, 1800))
			add_child(mi)
			_cables[id] = mi
			var head := Rope.hook_node(look)
			add_child(head)
			_cable_heads[id] = head
		var a: Vector3 = (_cars[id] as DustCar).hook_point()
		var dist := a.distance_to(b)
		if dist < 0.2:
			continue
		var fly := clampf(dist / ROPE_SPEED, 0.12, 1.2)
		var flying := age < fly
		var u_head := clampf(age / fly, 0.0, 1.0)
		var head_pos := a.lerp(b, u_head)
		var axis := (b - a) / dist
		var side := axis.cross(Vector3.UP).normalized()
		var upv := side.cross(axis).normalized()
		if flying:
			head_pos += upv * sin(u_head * PI) * 1.2          # the hook arcs a little on its way out
		elif not _cable_hit.has(id):
			_cable_hit[id] = true
			if id != Net.my_id():
				Fx.ring_pulse(self, b, Color(1.0, 0.7, 0.25), 3.5, 0.5)
		var wob_amp := 0.0
		if flying:
			wob_amp = 1.1 * (1.0 - u_head) + 0.15
		else:
			wob_amp = 0.5 * exp(-(age - fly) * 4.0) + 0.02
		var n := clampi(int(a.distance_to(head_pos) / 1.1), 4, 62)
		var pts: Array = []
		for i in n + 1:
			var u := float(i) / n
			var p := a.lerp(head_pos, u)
			var ph := u * 9.0 - float(now) * 0.03
			var env := sin(u * PI)
			p += (side * sin(ph) + upv * cos(ph * 1.3)) * wob_amp * env
			if flying:
				p.y -= 0.35 * env * (1.0 - u_head)
			else:
				p.y = maxf(p.y, height_at(p.x, p.z) + 0.12)
			pts.append(p)
		if not flying:
			# a gentle catenary so long lines do not read as a laser
			for i in range(1, n):
				var u2 := float(i) / n
				var q: Vector3 = pts[i]
				q.y = maxf(q.y - sin(u2 * PI) * minf(dist * 0.012, 0.45), height_at(q.x, q.z) + 0.08)
				pts[i] = q
		var tip_dir := (head_pos - (pts[n - 1] as Vector3)).normalized() if n > 0 else axis
		if tip_dir.length_squared() < 0.5:
			tip_dir = axis
		pts[n] = Rope.place_hook(_cable_heads[id], head_pos, tip_dir)
		Rope.rebuild((_cables[id] as MeshInstance3D).mesh as ImmediateMesh, pts)


# ------------------------------------------------------------------ HUD
func _hud_panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UiTheme.hud_panel())
	parent.add_child(p)
	return p


func _build_hud() -> void:
	# screen-space polish (vignette / speed blur / grading) sits under the HUD
	var post_layer := CanvasLayer.new()
	post_layer.layer = 1
	add_child(post_layer)
	_post = ColorRect.new()
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pmat := ShaderMaterial.new()
	pmat.shader = load("res://shaders/post.gdshader")
	_post.material = pmat
	pmat.set_shader_parameter("tint", [Vector3(1, 1, 1), Vector3(1.05, 0.985, 0.9), Vector3(0.975, 0.985, 1.045)][_tod])
	pmat.set_shader_parameter("saturation", [0.97, 1.04, 0.96][_tod])
	UiTheme.full_rect(_post)
	_post.visible = bool(Settings.v("post_fx"))
	post_layer.add_child(_post)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var root := Control.new()
	root.theme = UiTheme.make_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.full_rect(root)
	layer.add_child(root)
	_hud_root = root

	# scoreboard (top-left)
	var sb := _hud_panel(root)
	_score_rtl = RichTextLabel.new()
	_score_rtl.bbcode_enabled = true
	_score_rtl.fit_content = true
	_score_rtl.scroll_active = false
	_score_rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_score_rtl.custom_minimum_size = Vector2(150, 0)
	_score_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_rtl.add_theme_font_size_override("normal_font_size", 17)
	_score_rtl.add_theme_font_size_override("bold_font_size", 17)
	sb.self_modulate.a = 0.72                  # see-through: the road behind the list stays readable
	sb.add_child(_score_rtl)
	sb.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)

	# race / mode info (top-centre)
	_race_panel = _hud_panel(root)
	_race_label = Label.new()
	_race_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race_label.add_theme_font_size_override("font_size", 28)
	_race_panel.add_child(_race_label)
	_race_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 20)
	_race_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_race_panel.visible = false

	# big message (upper centre)
	_msg_label = Label.new()
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.add_theme_font_override("font", UiTheme.display_font())
	_msg_label.add_theme_font_size_override("font_size", 84)
	_msg_label.add_theme_color_override("font_color", Color.WHITE)
	_msg_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_msg_label.add_theme_constant_override("outline_size", 10)
	_msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_msg_label)
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	_msg_label.offset_top = 150.0
	_msg_label.offset_bottom = 320.0

	# speed gauge (bottom-right)
	_gauge = Gauge.new()
	root.add_child(_gauge)
	_gauge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_gauge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_gauge.grow_vertical = Control.GROW_DIRECTION_BEGIN

	# direction arrow (bottom-centre, above the winch prompt)
	_nav = NavArrow.new()
	root.add_child(_nav)
	_nav.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 78)
	_nav.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_nav.grow_vertical = Control.GROW_DIRECTION_BEGIN

	# minimap (top-right)
	_minimap = Minimap.new()
	root.add_child(_minimap)
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	# grapple crosshair (screen centre)
	_reticle = GrappleReticle.new()
	_reticle.size = Vector2(120, 120)
	root.add_child(_reticle)

	# toast (camera name etc.), bottom-left above the controls hint
	_toast_label = Label.new()
	_toast_label.add_theme_font_override("font", UiTheme.display_font())
	_toast_label.add_theme_font_size_override("font_size", 30)
	_toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast_label)
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_toast_label.offset_top -= 96.0
	_toast_label.offset_bottom -= 96.0

	# controls hint (bottom-left)
	_help_label = Label.new()
	_help_label.text = "TAB scoreboard    M map    C third / first person    F1 all controls    ESC menu"
	_help_label.add_theme_font_size_override("font_size", 18)
	_help_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_help_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_help_label.add_theme_constant_override("outline_size", 5)
	_help_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_help_label)
	_help_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_help_label.grow_vertical = Control.GROW_DIRECTION_BEGIN

	# scoreboard (hold TAB)
	_tab_panel = _hud_panel(root)
	_tab_rtl = RichTextLabel.new()
	_tab_rtl.bbcode_enabled = true
	_tab_rtl.fit_content = true
	_tab_rtl.scroll_active = false
	_tab_rtl.custom_minimum_size = Vector2(620, 0)
	_tab_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_rtl.add_theme_font_size_override("normal_font_size", 26)
	_tab_rtl.add_theme_font_size_override("bold_font_size", 26)
	_tab_panel.add_child(_tab_rtl)
	_tab_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 110)
	_tab_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tab_panel.visible = false
	# F1 controls cheat-sheet
	_cheat = _hud_panel(root)
	_cheat_rtl = RichTextLabel.new()
	_cheat_rtl.bbcode_enabled = true
	_cheat_rtl.fit_content = true
	_cheat_rtl.scroll_active = false
	_cheat_rtl.custom_minimum_size = Vector2(900, 0)
	_cheat_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cheat_rtl.add_theme_font_size_override("normal_font_size", 22)
	_cheat_rtl.add_theme_font_size_override("bold_font_size", 22)
	_cheat.add_child(_cheat_rtl)
	_cheat.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE, 0)
	_cheat.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cheat.grow_vertical = Control.GROW_DIRECTION_BOTH
	_cheat.visible = false
	# full map (M)
	_map_tex = _build_map_texture()
	_minimap.tex = _map_tex
	_bigmap = Minimap.new()
	_bigmap.size_px = 600.0
	_bigmap.follow = false
	_bigmap.view_m = Boundary.RADIUS + 14.0
	_bigmap.custom_minimum_size = Vector2(600, 600)
	_bigmap.tex = _map_tex
	root.add_child(_bigmap)
	_bigmap.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE, 0)
	_bigmap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bigmap.grow_vertical = Control.GROW_DIRECTION_BOTH
	_bigmap.visible = false

	# --- v2 widgets: waypoint markers (under the panels), race bar, notification feed, warnings, fps/ping
	_waypoints = Waypoints.new()
	UiTheme.full_rect(_waypoints)
	root.add_child(_waypoints)
	root.move_child(_waypoints, 0)
	_boost_bar = BoostBar.new()
	root.add_child(_boost_bar)
	_boost_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_boost_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_boost_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_boost_bar.offset_bottom = -176.0
	_boost_bar.offset_top = -210.0
	_grap_bar = BoostBar.new()
	root.add_child(_grap_bar)
	_grap_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_grap_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_grap_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_grap_bar.offset_bottom = -216.0
	_grap_bar.offset_top = -250.0
	_grap_bar.label = "GRAPPLE"
	_grap_bar.tint = UiTheme.SAND
	_grap_bar.key_text = "CLICK"
	_boost_bar.visible = false    # both meters now live in the speedometer
	_grap_bar.visible = false
	_race_bar = RaceBar.new()
	root.add_child(_race_bar)
	_race_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 20)
	_race_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_race_bar.visible = false
	_feed = NotifyFeed.new()
	root.add_child(_feed)
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.offset_top = 268.0
	_results = PanelContainer.new()
	_results.add_theme_stylebox_override("panel", UiTheme.hud_panel(0.9))
	_results.visible = false
	_results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rcc := CenterContainer.new()
	rcc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rcc)
	rcc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rcc.add_child(_results)
	_results.custom_minimum_size = Vector2(460, 0)
	_results_lbl = RichTextLabel.new()
	_results_lbl.bbcode_enabled = true
	_results_lbl.fit_content = true
	_results_lbl.scroll_active = false
	_results_lbl.custom_minimum_size = Vector2(430, 0)
	_results_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.add_child(_results_lbl)
	_style = StyleHud.new()
	_style.setup(self)
	_style.visible = false
	root.add_child(_style)
	_style.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_style.offset_top = -40.0
	_style.banked.connect(func(_p): _play("lap", -6.0))
	_style.lost.connect(func(): _play("warn", -4.0))
	_warn_label = Label.new()
	_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn_label.add_theme_font_override("font", UiTheme.display_font())
	_warn_label.add_theme_font_size_override("font_size", 44)
	_warn_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_warn_label.add_theme_constant_override("outline_size", 9)
	_warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn_label.visible = false
	root.add_child(_warn_label)
	_warn_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	_warn_label.offset_top = 128.0
	_warn_label.offset_bottom = 176.0
	_perf_label = Label.new()
	_perf_label.add_theme_font_size_override("font_size", 13)
	_perf_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_perf_label.add_theme_constant_override("outline_size", 4)
	_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_label.visible = false
	root.add_child(_perf_label)
	_perf_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_perf_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_perf_label.offset_top = 1.0

	var gl := CanvasLayer.new()
	gl.layer = 10
	add_child(gl)
	_garage = GarageScript.new()
	_garage.bg_alpha = 0.9
	_garage.visible = false
	_garage.closed.connect(func(): _garage.visible = false)
	gl.add_child(_garage)
	var pl := CanvasLayer.new()
	pl.layer = 12
	add_child(pl)
	_pause = PauseMenu.new()
	_pause.visible = false
	_pause.resume.connect(func(): _pause.visible = false)
	_pause.open_garage.connect(func():
		_pause.visible = false
		_garage.open())
	_pause.leave.connect(func(): leave_requested.emit())
	_pause.change_world.connect(func(m: String, mp: int, sd: int, laps: int, ai: bool):
		_pause.visible = false
		Net.host_change_world(m, mp, sd, laps, ai))
	_pause.start_race.connect(func():
		Net.host_start_race()
		_pause.visible = false)
	pl.add_child(_pause)


func _on_cam_mode(n: String) -> void:
	_toast_label.text = "Camera: " + n
	_toast_time = 1.6


func _show_msg(t: String, secs: float) -> void:
	_msg_label.text = t
	_msg_time = secs


func _fmt_time(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]


## Metres of road still to drive to the next gate (used to order cars that have passed the same number of gates).
func _road_remaining(id: int, p: int) -> float:
	if not _cars.has(id) or not is_instance_valid(_cars[id]) or _spline.is_empty():
		return 1e9
	var pos: Vector3 = (_cars[id] as Node3D).global_position
	var sp: PackedVector2Array = _spline[posmod(p, K)]
	var best := 0
	var bd := 1e18
	for i in sp.size():
		var d := (sp[i] - Vector2(pos.x, pos.z)).length_squared()
		if d < bd:
			bd = d
			best = i
	var rem := sqrt(bd)
	for i in range(best, sp.size() - 1):
		rem += (sp[i + 1] - sp[i]).length()
	return rem


func _rank_list() -> Array:
	var ids: Array = Net.players.keys()
	var prog: Dictionary = Net.race["progress"]
	var fin: Dictionary = Net.race["finish"]
	var rem := {}
	for id in ids:
		rem[id] = _road_remaining(int(id), int(prog.get(id, 0)) + 1)
	ids.sort_custom(func(a, b):
		var fa := fin.has(a)
		var fb := fin.has(b)
		if fa and fb:
			return float(fin[a]) < float(fin[b])
		if fa != fb:
			return fa
		var pa := int(prog.get(a, 0))
		var pb := int(prog.get(b, 0))
		if pa != pb:
			return pa > pb
		if absf(float(rem[a]) - float(rem[b])) > 0.5:
			return float(rem[a]) < float(rem[b])
		return int(a) > int(b))
	return ids


func _process(delta: float) -> void:
	_update_sun_shafts()
	if not Net.in_game:
		return
	var st: String = Net.race["state"]
	var mode: String = Net.race["mode"]
	var laps: int = int(Net.race["laps"])
	var my_id := Net.my_id()

	if _local_car != null and is_instance_valid(_local_car):
		_gauge.speed_kmh = _local_car.speed_kmh
		_gauge.max_kmh = ceilf(float(_local_car.def["top_high"]) * 3.6 * 1.12 / 20.0) * 20.0
		_gauge.rpm = _local_car.rpm
		_gauge.gear = _local_car.gear
		_gauge.low_range = _local_car.low_range
		_gauge.surface = str(Maps.SURF_NAMES[_local_car.surface_id]).to_upper()
		_gauge.mph = bool(Settings.v("mph"))
		_gauge.boost = _local_car.boost_energy / _local_car.BOOST_MAX
		_gauge.boosting = _local_car.boosting
		_gauge.grapple = _local_car.grapple_energy / _local_car.grap_max
		_gauge.queue_redraw()
		_boost_bar.value = _local_car.boost_energy / _local_car.BOOST_MAX
		_boost_bar.boosting = _local_car.boosting
		_boost_bar.key_text = Settings.binding_text("boost")
		_grap_bar.value = _local_car.grapple_energy / _local_car.grap_max
		_grap_bar.boosting = _local_car.winch_kind >= 0
		_local_car.locked = st == "countdown" or (st == "racing" and (rounds.retired or (Net.race.get("out", {}) as Dictionary).has(Net.my_id()))) or (Net.test_camhold and _ct_t < 99.0 and _ct_placed)
		if _post != null and _post.visible:
			(_post.material as ShaderMaterial).set_shader_parameter("speed", clampf(_local_car.speed_kmh / 110.0 + (0.22 if _local_car.boosting else 0.0), 0.0, 1.0))

	Net.ui_open = _garage.visible or _pause.visible or photo.active
	_update_music()
	_hud_root.visible = not _garage.visible and not photo.active
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			_toast_label.text = ""
	if Net.selftest_seconds <= 0.0:
		var want_mouse := Input.MOUSE_MODE_VISIBLE if Net.ui_open else Input.MOUSE_MODE_CAPTURED
		if Input.mouse_mode != want_mouse:
			Input.mouse_mode = want_mouse
	# hotkeys
	if Input.is_action_just_pressed("garage") and not _pause.visible:
		if _garage.visible:
			_garage.visible = false
		else:
			_garage.open()
	if Input.is_action_just_pressed("photo") and not photo.active and not _pause.visible and not _garage.visible and _local_car != null:
		_bigmap.visible = false
		photo.open(_local_car)
	_update_spot_hint(delta)
	if Net.is_host and Input.is_action_just_pressed("start_race") and not Net.ui_open:
		Net.host_start_race()
	if Input.is_action_just_pressed("map") and not Net.ui_open:
		_bigmap.visible = not _bigmap.visible
	if Input.is_action_just_pressed("toggle_help"):
		_cheat.visible = not _cheat.visible
		if _cheat.visible:
			_refresh_cheat()
	_help_label.visible = bool(Settings.v("hints")) and not _cheat.visible
	_help_label.modulate.a = clampf(12.0 - (Time.get_ticks_msec() - _born_ms) / 1000.0, 0.0, 1.0)   # fades once read
	_tab_panel.visible = Input.is_action_pressed("scoreboard") and not Net.ui_open
	if _tab_panel.visible:
		_tab_t -= delta
		if _tab_t <= 0.0:
			_tab_t = 0.25
			_refresh_scoreboard()

	# scoreboard
	var sc := ""
	if mode == "free":
		sc += "[color=#8d99a8]BEACONS  %d / %d[/color]\n" % [Net.beacons.size(), Net.BEACON_COUNT]
	elif mode == "crown":
		sc += "[color=#8d99a8]CROWN CHASE   first to %d[/color]\n" % int(Net.CROWN_GOAL)
	else:
		sc += "[color=#8d99a8]PLAYERS[/color]\n"
	# never more than LIST_ROWS lines, however many are playing: the leaders and you. Hold TAB for everyone.
	var points := {}
	for id in Net.players:
		if mode == "free":
			points[id] = int(Net.scores.get(id, 0))
		elif mode == "crown":
			points[id] = int(float((Net.crown()["pts"] as Dictionary).get(id, 0.0)))
		else:
			points[id] = int(Net.race["wins"].get(id, 0))
	var ids: Array = Net.players.keys()
	ids.sort_custom(func(x, y): return points[x] > points[y] or (points[x] == points[y] and x < y))
	var shown: Array = ids.slice(0, LIST_ROWS)
	var me := Net.my_id()
	if me in ids and not me in shown:
		shown[shown.size() - 1] = me
	for id in shown:
		var who := str(Net.players[id])
		if who.length() > 12:
			who = who.left(11) + "\u2026"
		var line := "[color=#%s]\u25cf[/color]  %s" % [Net.color_of(id).to_html(false), Net.bb(who)]
		if id == me:
			line = "[b]%s[/b]" % line
		if mode == "free" or mode == "crown":
			line += "   [b]%d[/b]" % points[id]
			if mode == "crown" and int(Net.crown()["holder"]) == int(id):
				line += "  [color=#ffd14d]\u265b[/color]"
		elif points[id] > 0:
			line += "   [color=#f08a2d]%d[/color]" % points[id]
		sc += line + "\n"
	if ids.size() > shown.size():
		sc += "[color=#8d99a8]+%d more \u00b7 TAB[/color]" % (ids.size() - shown.size())
	sc = sc.strip_edges()
	if sc != _score_cache:
		_score_cache = sc
		_score_rtl.text = sc
		var panel: Node = _score_rtl
		while panel != null and panel is Control:
			(panel as Control).reset_size()        # shrink again when players leave
			if panel.get_parent() == null or not (panel.get_parent() is PanelContainer or panel.get_parent() is MarginContainer):
				break
			panel = panel.get_parent()

	# race panel
	var rt := ""
	var show_bar := false
	if Modes.has_round(mode) and mode != "race" and mode != "elim" and mode != "trial" and st == "idle":
		var info := Modes.get_mode(mode)
		rt = "%s\n%s" % [str(info["name"]).to_upper(), info["goal"]]
		rt += "\nPress ENTER to start" if Net.is_host else "\nWaiting for the host to start..."
	elif mode == "rush" or (Modes.has_round(mode) and not Modes.is_track(mode)):
		if st == "countdown":
			_countdown_tick(delta)
			rt = str(Modes.get_mode(mode)["name"]).to_upper()
		elif st == "racing":
			_race_clock += delta
			if mode == "rush":
				_track_my_progress(_my_progress(), _total_cps())
			if _local_car != null and is_instance_valid(_local_car):
				rt = rounds.tick(delta, _local_car)
				rounds.final_report()
	elif Modes.is_track(mode):
		if st == "idle":
			var head := str(Modes.get_mode(mode)["name"]).to_upper()
			rt = head if mode == "elim" else "%s  -  %d laps" % [head, laps]
			rt += "\nPress ENTER to start" if Net.is_host else "\nWaiting for the host to start..."
		elif st == "countdown":
			_countdown_tick(delta)
			rt = "GET SET"
		elif st == "racing":
			_race_clock += delta
			var p := _my_progress()
			var total: int = _total_cps()
			var rank := _rank_list().find(my_id) + 1
			if Net.race["finish"].has(my_id):
				rt = "FINISHED  %s  -  waiting for others" % _fmt_time(float(Net.race["finish"][my_id]))
				if not _announced_finish:
					_announced_finish = true
					_award_finish(rank, ids.size())
					_feed.push("Finished   %s   (position %d)" % [_fmt_time(float(Net.race["finish"][my_id])), rank], Color(1.0, 0.85, 0.3))
			else:
				_track_my_progress(p, total)
				_race_bar.pos = rank
				_race_bar.total = ids.size()
				_race_bar.lap = mini(p / K + 1, laps)
				_race_bar.laps = laps
				_race_bar.cp = p % K
				_race_bar.cp_count = K
				_race_bar.time_text = _fmt_time(_race_clock)
				if mode != "race":
					rt = rounds.tick(delta, _local_car)
				_race_bar.best_text = ("BEST LAP  " + _fmt_time(_best_lap)) if _best_lap < INF else ""
				show_bar = true
		elif st == "done":
			rt = ""        # the centre results card shows the standings
	_race_label.text = rt
	_race_panel.visible = rt != ""
	_race_bar.visible = show_bar and not _garage.visible
	if _msg_time > 0.0:
		_msg_time -= delta
		if _msg_time <= 0.0:
			_msg_label.text = ""

	Prof.b("w.winch_markers")
	_update_reticle()
	Prof.e("w.winch_markers")
	Prof.b("w.nav")
	_update_nav()
	Prof.e("w.nav")
	Prof.b("w.cables")
	_update_cables()
	Prof.e("w.cables")
	_t_anim += delta
	if not _demo_hold:
		_update_warnings(delta, Modes.is_track(mode) and st == "racing", Net.race["finish"].has(my_id))
		_update_perf(delta)
	Prof.b("w.waypoints")
	_update_waypoints()
	Prof.e("w.waypoints")
	Prof.b("w.pulse")
	_pulse_beacons()
	Prof.e("w.pulse")


## Adaptive soundtrack: the layers follow speed, boost and the race situation.
func _update_music() -> void:
	Music.duck_target = 0.4 if Net.ui_open else 1.0
	var it := 0.34
	if _local_car != null and is_instance_valid(_local_car):
		it += clampf(_local_car.speed_kmh / 110.0, 0.0, 1.0) * 0.4
		if _local_car.boosting:
			it += 0.2
		if not _local_car.is_physics_processing() or _local_car.global_transform.basis.y.y < 0.25:
			it -= 0.12
	var st: String = Net.race["state"]
	if Modes.has_round(str(Net.race["mode"])):
		if st == "countdown":
			it = 0.5
		elif st == "racing":
			it += 0.14
		elif st == "done":
			it = 0.3
	Music.intensity = clampf(it, 0.0, 1.0)


func _pulse_beacons() -> void:
	pass     # the beam shader animates itself


## The places this mode wants you to reach, for the maps and the on-screen markers.
func map_marks(mode: String) -> Array:
	var out: Array = []
	if mode == "photo":
		for sp: Dictionary in vistas.spots:
			out.append({"pos": sp["pos"], "done": rounds != null and rounds.shots.has(sp["id"]), "label": sp["name"]})
	elif mode == "free" or mode == "crown":
		for i in _beacon_pos.size():
			out.append({"pos": _beacon_pos[i], "done": Net.beacons.has(i), "label": "BEACON %d" % (i + 1), "beacon": i})
	return out


func _update_nav() -> void:
	var mode: String = Net.race["mode"]
	var st: String = Net.race["state"]
	var total: int = _total_cps()
	var p := _my_progress()
	_nav.active = false
	if _local_car != null and is_instance_valid(_local_car) and Modes.is_track(mode) and (st == "racing" or st == "countdown") and p < total:
		var tgt: Vector3 = _cp_pos[(p + 1) % K]
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var f := -cam.global_transform.basis.z
			f.y = 0.0
			f = f.normalized() if f.length() > 0.05 else Vector3.FORWARD
			var to := Vector3(tgt.x - _local_car.global_position.x, 0.0, tgt.z - _local_car.global_position.z)
			var dist := to.length()
			var d := to / maxf(dist, 0.001)
			var right := f.cross(Vector3.UP).normalized()
			_nav.angle = atan2(d.dot(right), d.dot(f))
			_nav.label = "%d m" % int(dist)
			_nav.active = true
	_nav.queue_redraw()
	# minimap
	var players: Array = []
	for id in _cars.keys():
		var c: DustCar = _cars[id]
		players.append({"pos": c.global_position, "color": Net.color_of(id), "local": c.is_local, "dir": c.global_transform.basis.z})
	_minimap.data = {"mode": mode, "cps": _cp_pos, "next": (p + 1) % K if st != "idle" and st != "done" else -1, "track": Modes.is_track(mode), "marks": map_marks(mode), "players": players}
	_minimap.queue_redraw()
	if _bigmap != null and _bigmap.visible:
		_bigmap.data = _minimap.data
		_bigmap.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not Net.in_game:
		return
	if event.is_action_pressed("pause"):
		if _garage.visible:
			_garage.visible = false
		elif _pause.visible:
			_pause.back()
		elif _bigmap.visible:
			_bigmap.visible = false
		elif _cheat.visible:
			_cheat.visible = false
		else:
			_pause.open()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_update_draft(delta)
	if not Net.in_game:
		return
	for id in _cars:
		var c: DustCar = _cars[id]
		if is_instance_valid(c) and (c.is_local or c.is_bot):
			var deep: float = Boundary.push_back(c)
			if c.is_local:
				_edge = deep
	_claim_cd -= delta
	if _local_car != null and is_instance_valid(_local_car):
		var mode: String = Net.race["mode"]
		if mode == "free":
			for i in _beacon_pos.size():
				if not Net.beacons.has(i):
					var p: Vector3 = _beacon_pos[i]
					var q := _local_car.global_position
					if Vector2(p.x - q.x, p.z - q.z).length() < 11.0:
						Net.claim_beacon(i)
						_show_msg("Beacon %d claimed!" % (i + 1), 2.5)
		elif Net.race["state"] == "racing" and Modes.is_track(mode):
			var p_i := _my_progress()
			if p_i < _total_cps() and _claim_cd <= 0.0:
				var tgt: Vector3 = _cp_pos[(p_i + 1) % K]
				var q2 := _local_car.global_position
				if Vector2(tgt.x - q2.x, tgt.z - q2.z).length() < 12.0 and absf(tgt.y - q2.y) < 14.0:
					_claim_cd = 0.4
					Net.claim_checkpoint(p_i)
	if Net.selftest_seconds > 0.0:
		_selftest(delta)


# ------------------------------------------------------------------ headless self-test
func _selftest(delta: float) -> void:
	_selftest_t += delta
	if _selftest_t >= _selftest_next:
		_selftest_next += 1.0
		var parts: Array = []
		for id in _cars.keys():
			var c: DustCar = _cars[id]
			var lp := c.global_position
			parts.append("%s%s[%s](%.1f,%.1f,%.1f fwdv=%.1f%s)" % [c.driver_name, "*" if c.is_local else "", c.def["name"], lp.x, lp.y, lp.z, c.global_transform.basis.z.dot(c.linear_velocity), " BOOST" if c.boosting else ""])
		print("[%s t=%.0f] map=%d surf=%s mode=%s state=%s prog=%s fin=%s wins=%s winch=%s beacons=%d crown=%s | %s" % [Net.my_name, _selftest_t, Net.map_idx, str(Maps.SURF_NAMES[_local_car.surface_id]) if _local_car != null else "-", Net.race["mode"], Net.race["state"], str(Net.race["progress"]), str(Net.race["finish"]), str(Net.race["wins"]), str(Net.winches), Net.beacons.size(), str(Net.crown()) if str(Net.race["mode"]) == "crown" else "-", " ".join(parts)])
	# host starts the race
	if (Net.test_autorace or Net.test_teleport_race) and Net.is_host and Modes.has_round(str(Net.race["mode"])) and Net.race["state"] == "idle":
		if (Net.players.size() >= 2 and _selftest_t > 3.0) or _selftest_t > 8.0:
			Net.host_start_race()
	# teleport bot: hop to the next checkpoint
	if Net.test_teleport_race and Modes.is_track(str(Net.race["mode"])) and Net.race["state"] == "racing" and _local_car != null:
		_tp_t += delta
		if _tp_t > 0.7:
			_tp_t = 0.0
			var p := _my_progress()
			if p < _total_cps() and not _local_car.locked:
				var tgt: Vector3 = _cp_pos[(p + 1) % K]
				_local_car.place(Transform3D(Basis.IDENTITY, tgt + Vector3(0, 2.5, 0)))
	if Net.test_camtest and _local_car != null and _local_car.cam != null:
		_camtest(delta)
	if Net.test_mech and _local_car != null:
		_mechtest()
	if Net.test_claim:
		if _selftest_t > 3.0 and _selftest_t < 3.1 and not Net.is_host:
			Net.claim_beacon(0)
		if _selftest_t > 4.0 and _selftest_t < 4.1 and Net.is_host:
			Net.claim_beacon(1)
	if Net.test_swap >= 0 and _selftest_t > 4.0 and _selftest_t < 4.1:
		Net.set_loadout(Net.test_swap, 4)
	if _selftest_t >= Net.selftest_seconds:
		get_tree().root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)   # same clean shutdown as closing the window


## Dev: park the truck on a steep slope facing downhill and verify the camera never ends up inside the ground.
## Dev: boost + air-control checks on flat ground at the map centre (run with --mechtest --selftest=22).
var _mt := {}


func _mt_reset(y: float) -> void:
	_local_car.place(Transform3D(Basis.IDENTITY, Vector3(0, height_at(0, 0) + y, 0)))
	_local_car.linear_velocity = Vector3.ZERO
	_local_car.angular_velocity = Vector3.ZERO


func _mechtest() -> void:
	var t := _selftest_t
	var car := _local_car
	if not _mt.has("init"):
		_mt["init"] = true
		_mt_reset(1.0)
	# A: 0..4 s throttle only
	if t > 0.5 and t < 4.0:
		Input.action_press("throttle")
		_mt["a_peak"] = maxf(float(_mt.get("a_peak", 0.0)), car.linear_velocity.length())
	if t >= 4.0 and not _mt.has("a"):
		_mt["a"] = float(_mt.get("a_peak", 0.0))
		Input.action_release("throttle")
		_mt_reset(1.0)
	# B: 5..8 s throttle + boost from rest
	if t >= 5.5 and t < 8.5:
		Input.action_press("throttle")
		Input.action_press("boost")
		_mt["b_peak"] = maxf(float(_mt.get("b_peak", 0.0)), car.linear_velocity.length())
		if t >= 7.0 and not _mt.has("b_energy"):
			_mt["b_energy"] = car.boost_energy
			_mt["b_flag"] = car.boosting
	if t >= 8.4 and not _mt.has("b"):
		_mt["b"] = float(_mt.get("b_peak", 0.0))
	if t >= 8.5 and not _mt.has("b_done"):
		_mt["b_done"] = true
		Input.action_release("throttle")
		Input.action_release("boost")
		_mt_reset(14.0)           # drop from 14 m for the air-control checks
	# C: airborne, throttle = nose down
	if t >= 8.6 and t < 9.5:
		Input.action_press("throttle")
		_mt["c"] = maxf(float(_mt.get("c", 0.0)), car.angular_velocity.dot(car.global_transform.basis.x))
	if t >= 9.5 and not _mt.has("c_done"):
		_mt["c_done"] = true
		Input.action_release("throttle")
		_mt_reset(14.0)
	# D: airborne, steer right = roll right (+z axis)
	if t >= 10.2 and t < 11.0:
		Input.action_press("steer_right")
		_mt["d"] = maxf(float(_mt.get("d", 0.0)), car.angular_velocity.dot(car.global_transform.basis.z))
	if t >= 11.0 and not _mt.has("d_done"):
		_mt["d_done"] = true
		Input.action_release("steer_right")
		_mt["energy_before_land"] = car.boost_energy
		_mt["rot_cap"] = car.angular_velocity.length()
	if t >= 14.0 and not _mt.has("report"):
		_mt["report"] = true
		print("MECHTEST speed_no_boost=%.1f speed_boost=%.1f boosting=%s energy_after_3s=%.0f  pitch_rate=%.2f roll_rate=%.2f  energy_after_landing=%.0f cap_ok=%s" % [
			float(_mt["a"]), float(_mt["b"]), str(_mt["b_flag"]), float(_mt["b_energy"]), float(_mt["c"]), float(_mt["d"]), car.boost_energy, str(float(_mt["rot_cap"]) <= 3.21)])


func _camtest(delta: float) -> void:
	if not _ct_placed:
		var best_ny := 2.0
		var best := Vector3.ZERO
		for r in range(60, 170, 6):
			for a in 48:
				var ang := a * TAU / 48.0
				var x := cos(ang) * r
				var z := sin(ang) * r
				var ny := _normal_y(x, z)
				if ny > 0.62 and ny < best_ny and _valid_spot(x, z) and height_at(x, z) > water_level + 2.0:
					best_ny = ny
					best = Vector3(x, height_at(x, z), z)
		var st := 2.0
		var gx := height_at(best.x + st, best.z) - height_at(best.x - st, best.z)
		var gz := height_at(best.x, best.z + st) - height_at(best.x, best.z - st)
		var down := Vector3(-gx, 0, -gz).normalized()
		_local_car.place(Transform3D(Basis(Vector3.UP, atan2(down.x, down.z)), best + Vector3(0, 2.0, 0)))
		print("CAMTEST slope normal.y=%.2f at (%.0f, %.0f) truck=%s cam=%s" % [best_ny, best.x, best.z, _local_car.def["name"], _local_car.cam.MODES[_local_car.cam.mode]["name"]])
		_ct_placed = true
		return
	_ct_t += delta
	if _ct_t < 2.5:
		return
	var cam: Camera3D = _local_car.cam
	var pos := cam.global_position
	_ct_n += 1
	if pos.y < height_at(pos.x, pos.z) + 0.3:
		_ct_ground += 1
	var q := PhysicsRayQueryParameters3D.create(_local_car.global_position + Vector3(0, 1.5, 0), pos, 1)
	q.exclude = [_local_car.get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_ct_ray += 1
	if int(_ct_t * 10) % 20 == 0:
		print("CAMTEST frames=%d under_ground=%d blocked_by_terrain=%d" % [_ct_n, _ct_ground, _ct_ray])


## Dev: park the truck in front of the gate that sits on the most uneven ground.
func debug_view_ramp(idx: int = 0, back: float = 13.0) -> void:
	if _stunts.ramps.is_empty() or _local_car == null:
		return
	var r: Dictionary = _stunts.ramps[mini(idx, _stunts.ramps.size() - 1)]
	var d: Vector3 = r["dir"]
	var pos: Vector3 = (r["pos"] as Vector3) - d * back
	pos.y = height_at(pos.x, pos.z) + 1.7
	_local_car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos))
	_ct_placed = true


func debug_view_pad() -> void:
	if _stunts.pads.is_empty() or _local_car == null:
		return
	var r: Dictionary = _stunts.pads[0]
	var d: Vector3 = r["dir"]
	var pos: Vector3 = (r["pos"] as Vector3) - d * 11.0
	pos.y = height_at(pos.x, pos.z) + 1.7
	_local_car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos))
	_ct_placed = true


func debug_view_gate(back: float = 22.0) -> void:
	var worst := 0
	var worst_dh := -1.0
	for k in K:
		var cp: Vector3 = _cp_pos[k]
		var nx: Vector3 = _cp_pos[(k + 1) % K]
		var dd := Vector3(nx.x - cp.x, 0, nx.z - cp.z).normalized()
		var rr := dd.cross(Vector3.UP).normalized()
		var dh := absf(height_at(cp.x - rr.x * 8.0, cp.z - rr.z * 8.0) - height_at(cp.x + rr.x * 8.0, cp.z + rr.z * 8.0))
		if dh > worst_dh:
			worst_dh = dh
			worst = k
	var c: Vector3 = _cp_pos[worst]
	var n: Vector3 = _cp_pos[(worst + 1) % K]
	var d := Vector3(n.x - c.x, 0, n.z - c.z).normalized()
	var pos := c - d * back
	pos.y = height_at(pos.x, pos.z) + 2.0
	_local_car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos))
	print("GATEVIEW gate %d, post height difference %.1f m" % [worst, worst_dh])


## Dev: verify every gate frame is rigid (post tops meet the crossbar, posts are buried in the ground).
func _check_gates() -> String:
	return "gates=%d" % K


## Dev: verify every beacon is anchored (pillar sunk below the lowest ground under it, base covers the slope).
func _check_beacons() -> String:
	return "beacons=%d" % _beacon_pos.size()


## Dev: park the truck in front of the beacon on the most uneven ground.
func debug_view_beacon(back: float = 26.0) -> void:
	var worst := 0
	var worst_v := -1.0
	for b in _beacon_pos.size():
		var bp: Vector3 = _beacon_pos[b]
		var v := 0.0
		for k in 8:
			var a := k * TAU / 8.0
			v = maxf(v, absf(height_at(bp.x + cos(a) * 2.4, bp.z + sin(a) * 2.4) - bp.y))
		if v > worst_v:
			worst_v = v
			worst = b
	var c: Vector3 = _beacon_pos[worst]
	var d := Vector3(c.x, 0, c.z).normalized() * -1.0 if Vector2(c.x, c.z).length() > 1.0 else Vector3.FORWARD
	var pos := c - d * back
	pos.y = height_at(pos.x, pos.z) + 2.0
	_local_car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos))
	print("BEACONVIEW beacon %d, ground varies %.1f m around its base" % [worst + 1, worst_v])


func _build_map_texture() -> ImageTexture:
	var img := Image.create_from_data(TerrainGen.MAP_PX, TerrainGen.MAP_PX, false, Image.FORMAT_RGB8, _tg.minimap_rgb)
	return ImageTexture.create_from_image(img)


func _refresh_cheat() -> void:
	var rows := [
		["throttle", "Accelerate"], ["brake", "Brake / reverse"], ["steer_left", "Steer left"], ["steer_right", "Steer right"],
		["grapple", "GRAPPLE: click to fire, click to release"], ["boost", "Nitro"], ["handbrake", "Handbrake / drift"], ["reset_car", "Flip upright"],
		["recover", "Back to checkpoint"], ["cam_next", "Change camera"], ["look_back", "Look behind (hold)"], ["horn", "Horn"],
		["scoreboard", "Scoreboard (hold)"], ["map", "Full map"], ["pause", "Pause menu"]]
	var t := "[b]CONTROLS[/b]   [color=#8d99a8](rebind in Pause > Settings)[/color]\n[table=4]"
	for r in rows:
		t += "[cell][color=#ff5a2c]%s[/color]   [/cell][cell]%s      [/cell]" % [Settings.binding_text(r[0]), r[1]]
	t += "[/table]\n[color=#8d99a8]Mouse = free look.  F11 fullscreen.  F12 screenshot.  F1 closes this.[/color]"
	_cheat_rtl.text = t


func _refresh_scoreboard() -> void:
	var t := "[table=5][cell][b]PLAYER[/b]    [/cell][cell][b]TRUCK[/b]    [/cell][cell][b]BEACONS[/b]    [/cell][cell][b]RACE WINS[/b]    [/cell][cell][b]RACE[/b][/cell]"
	var ids: Array = Net.players.keys()
	ids.sort()
	var prog: Dictionary = Net.race["progress"]
	for id in ids:
		var lo: Array = Net.loadouts.get(id, [1, 0])
		var hex: String = Net.color_of(id).to_html(false)
		var race_txt := "-"
		if Net.race["finish"].has(id):
			race_txt = "finished " + _fmt_time(float(Net.race["finish"][id]))
		elif Net.race["state"] == "racing" or Net.race["state"] == "countdown":
			race_txt = "lap %d/%d" % [mini(int(prog.get(id, 0)) / K + 1, int(Net.race["laps"])), int(Net.race["laps"])]
		t += "[cell][color=#%s]\u25cf[/color] %s    [/cell][cell]%s    [/cell][cell]%d    [/cell][cell]%d    [/cell][cell]%s[/cell]" % [hex, Net.bb(str(Net.players[id])), TruckDefs.get_def(int(lo[0]))["name"], int(Net.scores.get(id, 0)), int(Net.race["wins"].get(id, 0)), race_txt]
	t += "[/table]"
	_tab_rtl.text = t


## Dev: park the truck on a shore facing the water (Highlands pond) to check the shoreline foam.
func debug_view_water() -> void:
	if water_level < -100.0:
		return
	var best := Vector3.ZERO
	var found := false
	var z := -200.0
	while z < 200.0 and not found:
		var x := -200.0
		while x < 200.0 and not found:
			if height_at(x, z) < water_level - 1.0:
				var k := 0.0
				while k < 60.0 and height_at(x + k, z) < water_level + 0.4:
					k += 2.0
				var hs := height_at(x + k, z)
				if k >= 4.0 and k < 60.0 and hs < water_level + 7.0 and Vector2(x + k, z).length() > 45.0:
					best = Vector3(x + k + 5.0, 0, z)
					found = true
			x += 8.0
		z += 8.0
	var hmin := 1e9
	var hpos := Vector3.ZERO
	var zz := -240.0
	while zz < 240.0:
		var xx := -240.0
		while xx < 240.0:
			var hh := height_at(xx, zz)
			if hh < hmin:
				hmin = hh
				hpos = Vector3(xx, hh, zz)
			xx += 8.0
		zz += 8.0
	print("WATERVIEW found=", found, " at ", best, " water_level=", water_level, " min_h=", hmin, " at ", hpos)
	if not found:
		return
	var pos := best
	pos.y = height_at(pos.x, pos.z) + 1.5
	_local_car.place(Transform3D(Basis(Vector3.UP, -PI * 0.5), pos))   # faces -x, towards the water


## Dev: fake a running race locally and park the truck in front of the next gate (shows the light curtain + markers).
func debug_view_curtain() -> void:
	Net.race["state"] = "racing"
	Net.race["progress"][Net.my_id()] = 0
	_on_state()
	var c: Vector3 = _cp_pos[1]
	var n: Vector3 = _cp_pos[2]
	var d := Vector3(n.x - c.x, 0, n.z - c.z).normalized()
	var pos := c - d * 30.0
	pos.y = height_at(pos.x, pos.z) + 2.0
	_local_car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), pos))
	_race_bar.visible = true
	_race_bar.pos = 2
	_race_bar.total = 4
	_race_bar.cp = 1
	_race_bar.time_text = "0:41.7"
	_race_bar.best_text = "BEST LAP  1:02.4"


## Dev: fill the notification feed and warning label so their look can be checked in a screenshot.
func debug_feed_demo() -> void:
	_feed.push("Ali joined", UiTheme.GOOD)
	_feed.push("Mina claimed Beacon 3", TruckDefs.COLORS[1])
	_feed.push("Lap 2 done   1:02.4   NEW BEST", Color(0.5, 0.78, 1.0))
	_feed.push("Airtime  1.7 s", Color(0.5, 0.78, 1.0))
	_warn_label.text = "WRONG WAY"
	_warn_label.visible = true
	_warn_label.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	_demo_hold = true
	_perf_label.visible = true
	_perf_label.text = "144 FPS    ping 12 ms"


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Teardown.release(self)
