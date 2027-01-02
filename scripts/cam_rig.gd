extends Camera3D
## Player camera: third person (default) and the driver's own eyes, C to switch. Holding look-back (B or right mouse)
## turns either one around. Mouse / right stick look freely; third person never clips into hills.

signal mode_changed(mode_name: String)

const SENS := 0.0028
const MODES := [
	{"name": "Third person", "type": 0, "dist": 10.0, "h": 1.7, "pitch": 0.30, "look": 3.5, "fov": 68.0},
	{"name": "Driver view", "type": 1, "fov": 82.0},
]

var car: RigidBody3D
var world: Node
var mode: int = 0
var yaw_off: float = 0.0
var pitch_off: float = 0.0

var _idle := 0.0
var _cur_yaw := 0.0
var _dist_cur := 10.0
var _allowed := 10.0
var _fov_cur := 68.0
var _want_dir := Vector3.ZERO     # camera offset direction (unit) from pivot, set each frame
var _pivot := Vector3.ZERO
var _full := 10.0
var _shake := 0.0
var _t := 0.0
var _roll := 0.0


func setup(c: RigidBody3D, w: Node) -> void:
	car = c
	world = w
	top_level = true
	near = 0.12
	far = 2600.0
	_cur_yaw = _car_yaw()
	_fov_cur = float(MODES[mode]["fov"])
	if Net.test_cam >= 0:
		mode = posmod(Net.test_cam, MODES.size())
	_apply_mode_extras()
	make_current()


func _car_yaw() -> float:
	var f := car.global_transform.basis.z
	return atan2(f.x, f.z)


func set_mode(i: int) -> void:
	mode = posmod(i, MODES.size())
	yaw_off = 0.0
	pitch_off = 0.0
	_dist_cur = float(MODES[mode].get("dist", 4.0))
	_apply_mode_extras()
	mode_changed.emit(str(MODES[mode]["name"]))


func _apply_mode_extras() -> void:
	if car != null and car.has_method("set_cockpit_view"):
		car.set_cockpit_view(int(MODES[mode]["type"]) == 1)


func _unhandled_input(event: InputEvent) -> void:
	if car == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := event as InputEventMouseMotion
		var sens := SENS * float(Settings.v("mouse_sens"))
		yaw_off -= m.relative.x * sens
		pitch_off += m.relative.y * sens * (-1.0 if bool(Settings.v("invert_y")) else 1.0)
		_idle = 0.0
		_clamp_offsets()
	elif event.is_action_pressed("cam_next"):
		set_mode(mode + 1)
	elif event.is_action_pressed("cam_reset"):
		yaw_off = 0.0
		pitch_off = 0.0


func shake(amount: float) -> void:
	if bool(Settings.v("cam_shake")):
		_shake = maxf(_shake, amount)


func _clamp_offsets() -> void:
	var t: int = int(MODES[mode]["type"])
	if t == 1:
		yaw_off = clampf(yaw_off, -2.2, 2.2)
		pitch_off = clampf(pitch_off, -0.9, 0.8)
	else:
		yaw_off = wrapf(yaw_off, -PI, PI)
		pitch_off = clampf(pitch_off, -0.5, 1.0)


func _physics_process(_delta: float) -> void:
	# ray test from the pivot toward the wanted camera spot (orbit views only)
	if car == null or int(MODES[mode]["type"]) == 1 or _want_dir == Vector3.ZERO:
		_allowed = _full
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_pivot, _pivot + _want_dir * _full, 1)
	q.exclude = [car.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		_allowed = _full
	else:
		_allowed = maxf(0.9, _pivot.distance_to(hit["position"]) - 0.6)


func _process(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		return
	_update_cam(delta)
	if _shake > 0.001:
		_t += delta * 60.0
		var a := _shake * 0.12
		global_position += global_transform.basis * Vector3(sin(_t * 1.7) * a, cos(_t * 2.3) * a, 0.0)
		_shake = move_toward(_shake, 0.0, delta * 1.8)


func _update_cam(delta: float) -> void:
	var m: Dictionary = MODES[mode]
	var t: int = int(m["type"])
	var look_back := Input.is_action_pressed("look_back") or Net.test_lookback
	var back := PI if look_back else 0.0

	# right stick
	var sx := Input.get_axis("cam_left", "cam_right")
	var sy := Input.get_axis("cam_up", "cam_down")
	if absf(sx) > 0.15 or absf(sy) > 0.15:
		yaw_off -= sx * 2.6 * delta
		pitch_off += sy * 1.7 * delta
		_idle = 0.0
		_clamp_offsets()
	# drift back behind the car when you stop looking around
	_idle += delta
	if _idle > 1.3:
		var k := 1.0 - exp(-delta * 2.2)
		yaw_off = lerpf(yaw_off, 0.0, k)
		pitch_off = lerpf(pitch_off, 0.0, k)

	var scale := float((car.def["body"] as Vector3).z) / 4.0
	var target_yaw := _car_yaw()
	var flat := car.global_transform.basis.z
	flat.y = 0.0
	if flat.length() > 0.25:
		_cur_yaw = lerp_angle(_cur_yaw, target_yaw, 1.0 - exp(-delta * 7.5))

	var want_fov: float = float(m["fov"]) + float(Settings.v("fov")) + clampf(car.speed_kmh / 90.0, 0.0, 1.0) * 7.0 + (5.0 if car.boosting else 0.0)
	_fov_cur = lerpf(_fov_cur, want_fov, 1.0 - exp(-delta * 4.0))
	fov = _fov_cur

	if t == 1:
		_first_person(look_back)
		_want_dir = Vector3.ZERO
		return

	var yaw: float
	var pitch: float = clampf(float(m["pitch"]) + pitch_off, -0.2, 1.45)
	var dist: float = float(m["dist"]) * scale
	yaw = _cur_yaw + yaw_off + back
	_pivot = car.global_position + Vector3(0, float(m["h"]) * (0.8 + scale * 0.2) + (scale - 1.0) * 0.8, 0)
	var dir := Vector3(sin(yaw), 0.0, cos(yaw))        # direction the camera faces
	_want_dir = -dir * cos(pitch) + Vector3.UP * sin(pitch)
	_full = dist
	# shrink fast when something is in the way, relax slowly when it clears
	var allowed := minf(_allowed, dist)
	if allowed < _dist_cur:
		_dist_cur = allowed
	else:
		_dist_cur = lerpf(_dist_cur, allowed, 1.0 - exp(-delta * 2.5))
	var pos := _pivot + _want_dir * _dist_cur
	# never dip under the terrain surface
	if world != null and world.has_method("height_at"):
		var g: float = world.height_at(pos.x, pos.z) + 0.9
		if pos.y < g:
			pos.y = g
	global_position = pos
	var look_at_pt := _pivot + dir * float(m["look"]) * scale
	if look_at_pt.distance_to(pos) > 0.05:
		look_at(look_at_pt, Vector3.UP)
	# lean into corners (a few degrees, scales with speed); off when "camera shake" is off
	var want_roll := 0.0
	if t == 0 and bool(Settings.v("cam_shake")):
		want_roll = clampf(car.steering * clampf(car.speed_kmh / 70.0, 0.0, 1.0) * 0.12, -0.07, 0.07)
	_roll = lerpf(_roll, want_roll, 1.0 - exp(-delta * 4.5))
	if absf(_roll) > 0.0005:
		rotate_object_local(Vector3.BACK, _roll)


func _first_person(look_back: bool) -> void:
	var L: Dictionary = car.layout()
	var local: Vector3
	var pitch := pitch_off
	var yaw := yaw_off
	if look_back:
		# rear camera on the tail: a clean view of who is behind, with no seats or cargo in the way
		local = Vector3(0.0, float(L["roof_y"]) - 0.05, -float((car.def["body"] as Vector3).z) * 0.5 - 0.45)
		pitch += 0.12
		yaw += PI
	else:
		# driver's eyes: right-hand seat, just under the headliner, chin slightly down toward the road
		local = Vector3(-0.36, minf(float(L["ys"]) + 0.62, float(L["roof_y"]) - 0.11), float(L["zc1"]) - 1.02)
		pitch += 0.07
	var vb := car.global_transform.basis * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	global_transform = Transform3D(vb * Basis(Vector3.UP, PI), car.to_global(local))
