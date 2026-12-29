extends RefCounted
## Driving model for the trucks, on top of a plain RigidBody3D: raycast suspension, slip-angle
## tyres, stability and drift control, rollover protection and air control.
##
## car.gd owns input and gameplay (nitro meter, rewards, sounds). Each physics tick it sets the
## control fields below and calls step(). SI units. +Z is forward, +X is the truck's left, and a
## positive steering angle or yaw rate turns left.

const Wheel := preload("res://scripts/truck_wheel.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")

const G := 9.8
const REAR_DRIVE_STYLES := [0, 1, 4]  # Scout, Ranger, Buggy; the rest drive all four
const REF_MASS := 1100.0  # heavier trucks launch and stop more lazily, lighter ones sharper

# --- suspension
const STATIC_LENGTH := 0.8  # suspension length at rest, in wheel radii (sets ride height)
const MIN_LENGTH := 0.25  # fully compressed length, in wheel radii
const DAMP_BUMP := 0.45  # damping ratios
const DAMP_REBOUND := 0.7
const BUMP_STOP := 5.0  # extra spring rate over the last part of the travel
const ANTI_ROLL := 0.7  # anti-roll bar rate relative to the spring
const MAX_LOAD := 7.0  # spring force cap, in multiples of the static load
const COM_HEIGHT := 1.4  # centre of mass above the road, in wheel radii (about bumper height)
# --- tyres
const PEAK_SLIP := 0.14  # slip angle of peak side grip, rad
const SLIDE_GRIP := 0.9  # share of the peak left when fully sliding
const LONG_GRIP := 1.2  # drive/brake friction relative to side friction
const LOW_RANGE_GRIP := 1.2
const FRONT_GRIP := 1.08  # sharp turn-in; the stability control below keeps the tail in line
const REAR_GRIP := 1.14
# tyre forces act this far below the centre of mass (wheel radii), not at road level. This sets body
# lean, squat and dive, and keeps the rollover threshold far above anything the tyres can produce.
const ROLL_ARM := 0.27
const PITCH_ARM := 0.36
const ROLLING := 0.015
# --- drivetrain and brakes, m/s^2
const DRIVE_ACCEL := 9.0
const LOW_ACCEL := 11.0
const REVERSE_ACCEL := 6.0
const BOOST_THRUST := 3.0  # nitro push on top of the engine
const BRAKE_DECEL := 10.0
const HANDBRAKE_DECEL := 3.0
const COAST_DECEL := 0.8
const PARK_SPEED := 1.5  # ground speed below which, with no drive input, the tyres hold the truck
const HANDBRAKE_PARK_SPEED := 6.0
# --- steering
const STEER_IN_TIME := 0.10  # s from centre to the current lock
const STEER_OUT_TIME := 0.07  # s to unwind or cross over
const CORNER_GRIP := 1.75  # extra side grip while the player steers: arcade turn-in that does not wash out
const CORNER_RATE := 9.0  # how fast that grip comes and goes, per second
# --- stability control (yaw, angular acceleration in rad/s^2)
const ESC_OVERSTEER := 7.0
const ESC_TURN_IN := 9.0
const ESC_SLIP_LIMIT := 0.17  # rad of body slip before the limiter steps in
const ESC_SLIP_GAIN := 16.0
const ESC_MAX := 10.0
const MAX_YAW_RATE := 2.3  # rad/s while touching the ground
# --- drifting
const DRIFT_ENTRY_SPEED := 8.0
const DRIFT_ANGLE := 0.38  # rad, holding lightly into the turn
const DRIFT_ANGLE_MAX := 0.62  # rad, full lock into the turn
const DRIFT_HANDBRAKE_ANGLE := 0.3
const DRIFT_REAR_GRIP := 0.65
const DRIFT_REAR_GRIP_HANDBRAKE := 0.45
const GRIP_BREAK_RATE := 6.0
const GRIP_RETURN_RATE := 2.0  # slow return so grip never snaps back mid-slide
# --- body control
const TILT_FREE := 0.25  # rad the body may lean from the ground before it is pushed back
const TILT_GAIN := 22.0
const ROLL_DAMP := 4.0
const PITCH_DAMP := 1.5
const DOWNFORCE := 3.0  # m/s^2 at 30 m/s
const MAX_TUMBLE := 2.2  # roll + pitch rate cap while touching the ground, rad/s
# --- air
const AIR_GRAVITY := 1.35  # less floaty jumps
const AIR_CONTROL := 2.6
const AIR_MAX_SPIN := 3.2
const AIR_LEVEL := 6.0
const AIR_LEVEL_DAMP := 3.0
const AIR_SETTLE := 0.08  # s airborne before auto-level starts
const AIR_INPUT_DELAY := 0.3  # s airborne before air control listens
const AIR_DEADZONE := 0.2
# --- sanity limits
const MAX_SPEED := 100.0
const MAX_SPIN := 8.0

# --- controls, written by car.gd before every step
var throttle := 0.0
var brake := 0.0
var steer := 0.0  # -1 left .. +1 right
var handbrake := false
var locked := false  # held on the start grid
var winching := false
var low_range := false
var drive_force := 0.0  # N at standstill, all wheels together
var boosting := false
var top_speed := 30.0
var air_control := true  # off for AI drivers, whose in-air steering is not a stunt request

# --- results, read by car.gd
var wheels: Array = []
var contacts := 0
var steer_angle := 0.0
var drifting := false

var _car: RigidBody3D
var _world: Node
var _mu := 1.5
var _grip_upgrade := 1.0
var _steer_upgrade := 1.0
var _max_steer := 0.5
var _wheelbase := 2.6
var _wheel_radius := 0.45
var _spring := 0.0
var _damp_bump := 0.0
var _damp_rebound := 0.0
var _static_load := 0.0
var _rest_length := 0.4
var _min_length := 0.1
var _droop := 0.1
var _ground_normal := Vector3.UP
var _fwd_speed := 0.0  # motion terms, refreshed once per step
var _side_speed := 0.0
var _speed := 0.0  # over the ground plane of the world
var _slip := 0.0  # body slip angle: positive when travelling left of where the nose points
var _ray := PhysicsRayQueryParameters3D.new()
var _surface := 1.0  # average grip under the wheels
var _heft := 1.0
var _took_off := true  # latch the held inputs on the next airborne tick
var _rear_k := 1.0
var _corner_k := 1.0
var _drift_armed := false
var _drift_dir := 0.0
var _drift_exit_t := 0.0
var _drift_grace := 0.0
var _air_t := 0.0
var _latched_pitch := false  # input held through take-off is ignored until released
var _latched_roll := false


## Height of the car origin above flat ground at rest.
static func ride_height(def: Dictionary) -> float:
	var wr: float = def["wr"]
	return wr * (1.0 + STATIC_LENGTH) - TruckDefs.mount_y(def)


## Sets mass properties on `car` and builds its four wheels.
## `upgrades` holds the garage multipliers "grip", "susp" and "steer".
func setup(car: RigidBody3D, world: Node, def: Dictionary, upgrades: Dictionary) -> void:
	_car = car
	_world = world
	_grip_upgrade = float(upgrades.get("grip", 1.0))
	_steer_upgrade = float(upgrades.get("steer", 1.0))
	_mu = 0.8 + 0.2 * float(def["grip"])
	_max_steer = float(def["max_steer"])
	var wr: float = def["wr"]
	var wx: float = def["wx"]
	var wz: float = def["wz"]
	_wheelbase = 2.0 * wz
	_wheel_radius = wr

	var mass := car.mass
	_heft = sqrt(REF_MASS / mass)
	var freq := sqrt(float(def["stiff"]) * float(upgrades.get("susp", 1.0))) / 4.0  # Hz
	var omega := TAU * freq
	var share := mass * 0.25
	_spring = share * omega * omega
	_damp_bump = 2.0 * DAMP_BUMP * share * omega
	_damp_rebound = 2.0 * DAMP_REBOUND * share * omega
	_static_load = share * G
	_rest_length = wr * STATIC_LENGTH + G / (omega * omega)
	_min_length = wr * MIN_LENGTH
	_droop = float(def["travel"]) * 0.25

	_apply_mass_properties(def)
	_ray.collision_mask = car.collision_mask
	_ray.exclude = [car.get_rid()]

	var rwd := int(def["style"]) in REAR_DRIVE_STYLES
	wheels.clear()
	for spec: Array in [[-wx, wz], [wx, wz], [-wx, -wz], [wx, -wz]]:
		var w := Wheel.new()
		w.mount = Vector3(spec[0], TruckDefs.mount_y(def), spec[1])
		w.radius = wr
		w.front = float(spec[1]) > 0.0
		w.driven = not (w.front and rwd)
		w.reset(_rest_length - _static_load / _spring)
		car.add_child(w)
		wheels.append(w)


func _apply_mass_properties(def: Dictionary) -> void:
	var body: Vector3 = def["body"]
	var cab: Vector3 = def["cab"]
	var w := body.x
	var h := body.y + cab.y
	var d := body.z
	var m12 := _car.mass / 12.0
	_car.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_car.center_of_mass = Vector3(0, float(def["wr"]) * COM_HEIGHT - ride_height(def), 0)
	# heavier than a plain box, mostly about yaw and roll: this is what gives the trucks their weight
	_car.inertia = Vector3(
		m12 * (h * h + d * d) * 1.4, m12 * (w * w + d * d) * 1.5, m12 * (w * w + h * h) * 2.0
	)
	var mat := PhysicsMaterial.new()
	mat.friction = 0.25  # the body slides off walls and rocks instead of catching and tumbling
	mat.bounce = 0.0
	_car.physics_material_override = mat
	_car.contact_monitor = true  # tells "lying on its roof" apart from "in the air"
	_car.max_contacts_reported = 4


## Clears all dynamic state (after a respawn or teleport).
func reset() -> void:
	steer_angle = 0.0
	drifting = false
	contacts = 0
	_rear_k = 1.0
	_corner_k = 1.0
	_drift_armed = false
	_drift_dir = 0.0
	_drift_exit_t = 0.0
	_drift_grace = 0.0
	_air_t = 0.0
	_latched_pitch = false
	_latched_roll = false
	_took_off = true
	_ground_normal = Vector3.UP
	_surface = 1.0
	_car.gravity_scale = 1.0
	for w: Wheel in wheels:
		w.reset(_rest_length - _static_load / _spring)


func step(delta: float) -> void:
	var xf := _car.global_transform.orthonormalized()
	_probe_wheels(xf)
	_suspension(xf)
	_update_motion(xf)
	_update_steering(delta)
	_update_drift(delta)
	_tyres(delta, xf)
	_boost_thrust(xf)
	if contacts > 0:
		_took_off = true
		_air_t = 0.0
		_car.gravity_scale = 1.0
		_stability(xf)
	elif _car.get_contact_count() > 0:
		_air_t = 0.0  # resting or sliding on the body: neither air control nor auto-level
		_car.gravity_scale = 1.0
	else:
		_air(delta, xf)
	_water_drag(xf)
	_limit_velocities(xf)
	_animate(delta)


func _update_motion(xf: Transform3D) -> void:
	var v := _car.linear_velocity
	_fwd_speed = v.dot(xf.basis.z)
	_side_speed = v.dot(xf.basis.x)
	_speed = Vector2(v.x, v.z).length()
	_slip = atan2(_side_speed, _fwd_speed) if _speed > 3.0 and _fwd_speed > 0.0 else 0.0


# ------------------------------------------------------------------ suspension
func _probe_wheels(xf: Transform3D) -> void:
	contacts = 0
	var normal_sum := Vector3.ZERO
	var grip_sum := 0.0
	var space := _car.get_world_3d().direct_space_state
	var up := xf.basis.y
	for w: Wheel in wheels:
		_probe_wheel(space, xf, up, w)
		if not w.grounded:
			continue
		contacts += 1
		normal_sum += w.normal
		w.surface_grip = 1.0
		if _world != null and _world.has_method("grip_at"):
			w.surface_grip = float(_world.grip_at(w.contact))
		grip_sum += w.surface_grip
	_ground_normal = normal_sum.normalized() if contacts > 0 else Vector3.UP
	_surface = grip_sum / contacts if contacts > 0 else 1.0


## Three rays following the wheel's profile (front, bottom, back), so kerbs and rocks are climbed
## smoothly and cannot slip between the probes.
func _probe_wheel(space: PhysicsDirectSpaceState3D, xf: Transform3D, up: Vector3, w: Wheel) -> void:
	var lift := w.radius * 0.5
	var max_length := _rest_length + _droop
	var best := INF
	w.grounded = false
	for k: float in [0.0, 0.7, -0.7]:
		var circle := sqrt(1.0 - k * k) * w.radius
		var from := xf * (w.mount + Vector3(0, lift, k * w.radius))
		var to := from - up * (lift + max_length + circle)
		_ray.from = from
		_ray.to = to
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.dot(up) < 0.3:
			continue  # a wall, not ground
		var length: float = from.distance_to(hit["position"]) - lift - circle
		if length < best:
			best = length
			w.grounded = true
			w.normal = n
			w.contact = hit["position"]
	w.length = clampf(best, _min_length, max_length) if w.grounded else max_length


func _suspension(xf: Transform3D) -> void:
	var up := xf.basis.y
	var com := xf.basis * _car.center_of_mass
	var stop := _min_length + (_rest_length - _min_length) * 0.3
	for w: Wheel in wheels:
		w.load_n = 0.0
		if not w.grounded:
			continue
		var v := _car.linear_velocity + _car.angular_velocity.cross(xf.basis * w.mount - com)
		var rate := -v.dot(up)  # positive while compressing
		w.load_n = _spring * (_rest_length - w.length)
		w.load_n += (_damp_bump if rate > 0.0 else _damp_rebound) * rate
		w.load_n += _spring * BUMP_STOP * maxf(0.0, stop - w.length)
	# anti-roll bar on each axle: moves load to the more compressed side and resists body roll
	for axle in 2:
		var a: Wheel = wheels[axle * 2]
		var b: Wheel = wheels[axle * 2 + 1]
		if a.grounded and b.grounded:
			var bar := (b.length - a.length) * _spring * ANTI_ROLL
			a.load_n += bar
			b.load_n -= bar
	for w: Wheel in wheels:
		w.load_n = clampf(w.load_n, 0.0, _static_load * MAX_LOAD)
		if w.load_n <= 0.0:
			continue
		var dir := up if w.normal.dot(up) > 0.9 else (w.normal + up).normalized()
		_car.apply_force(dir * w.load_n, xf.basis * w.mount)


# ------------------------------------------------------------------ steering and drift
## Largest useful steering angle: what the tyres can actually turn at this speed, plus a little
## slip. Full lock at low speed, a few degrees flat out, so a key press can never spin the truck.
func _steer_limit(speed: float) -> float:
	var grip_accel := _mu * _surface * _grip_upgrade * G * 0.9 * CORNER_GRIP
	var geometric := atan(_wheelbase * grip_accel / maxf(speed * speed, 1.0))
	return minf(_max_steer * _steer_upgrade, geometric + PEAK_SLIP * 0.6)


func _update_steering(delta: float) -> void:
	var want_k := 1.0 if locked else lerpf(1.0, CORNER_GRIP, clampf(absf(steer), 0.0, 1.0))
	_corner_k = move_toward(_corner_k, want_k, CORNER_RATE * delta)
	var limit := _steer_limit(_speed)
	var target := 0.0 if locked else -steer * limit
	# counter-steer assist: the front wheels follow where the truck is really going
	if not locked and _speed > 6.0:
		if _drift_armed:
			target += _slip * 0.8
		elif absf(_slip) > 0.2:
			target += (_slip - signf(_slip) * 0.2) * 0.8
	target = clampf(target, -_max_steer * 1.2, _max_steer * 1.2)
	var rate := maxf(absf(target), limit) / STEER_IN_TIME
	if absf(target) < absf(steer_angle) or target * steer_angle < 0.0:
		rate = maxf(absf(steer_angle), limit) / STEER_OUT_TIME
	steer_angle = move_toward(steer_angle, target, rate * delta)


## A drift starts with the handbrake at speed. It lasts while the player keeps steering into the
## turn and ends on release or counter-steer. Ordinary cornering never drifts.
func _update_drift(delta: float) -> void:
	var can_start := handbrake and not locked and _speed > DRIFT_ENTRY_SPEED and _fwd_speed > 4.0
	if can_start and contacts >= 2 and not _drift_armed:
		_drift_armed = true
		_drift_dir = 0.0
		_drift_exit_t = 0.0
	if _drift_armed:
		var want := -steer
		# the direction only flips with the handbrake held, so counter-steer ends a drift cleanly
		if absf(want) > 0.3 and (_drift_dir == 0.0 or (handbrake and absf(_slip) < 0.14)):
			_drift_dir = signf(want)
		var holding := want * _drift_dir > 0.3 and throttle > 0.1
		var over := not handbrake and not holding and absf(_slip) < 0.16
		_drift_exit_t = _drift_exit_t + delta if over else 0.0
		if locked or _speed < 6.0 or _fwd_speed < 2.0 or _drift_exit_t > 0.3 or _air_t > 0.5:
			_drift_armed = false
			_drift_dir = 0.0

	var want_k := 1.0
	if _drift_armed:
		want_k = DRIFT_REAR_GRIP_HANDBRAKE if handbrake else DRIFT_REAR_GRIP
	var k_rate := GRIP_BREAK_RATE if want_k < _rear_k else GRIP_RETURN_RATE
	_rear_k = move_toward(_rear_k, want_k, k_rate * delta)

	var sliding := _drift_armed and contacts > 0 and _speed > 8.0 and absf(_slip) > 0.17
	_drift_grace = 0.3 if sliding else maxf(0.0, _drift_grace - delta)
	drifting = _drift_armed and _drift_grace > 0.0


## Yaw rate the drift controller aims for, and the angular acceleration needed to get there.
func _drift_yaw_accel(yaw_rate: float) -> float:
	var into := clampf(-steer * _drift_dir, -1.0, 1.0)
	var angle := 0.0
	if _drift_dir != 0.0:
		if into > 0.2:
			angle = lerpf(DRIFT_ANGLE, DRIFT_ANGLE_MAX, into)
		elif handbrake and into > -0.2:
			angle = DRIFT_HANDBRAKE_ANGLE
	if throttle < 0.1 and not handbrake:
		angle *= 0.5
	var turn_accel := _mu * _surface * _grip_upgrade * G * 0.7
	var path := _drift_dir * turn_accel / maxf(_speed, 8.0) * clampf(0.45 + 0.45 * into, 0.0, 0.9)
	var target_slip := -_drift_dir * angle  # nose inside the turn: velocity on the outside
	var want_rate := path + (_slip - target_slip) * 3.2
	return clampf((want_rate - yaw_rate) * 6.0, -ESC_MAX, ESC_MAX)


# ------------------------------------------------------------------ tyres
func _tyres(delta: float, xf: Transform3D) -> void:
	if contacts == 0:
		return
	var fwd := _fwd_speed
	var drive := 0.0  # total drive force, + forward
	var decel := 0.0  # total brake deceleration
	var climb := xf.basis.z.y  # sine of the pitch: the force cap never limits climbing
	var accel_cap := (LOW_ACCEL if low_range else DRIVE_ACCEL) * _heft
	var stop := BRAKE_DECEL * _heft
	var both := throttle > 0.1 and brake > 0.1
	if both:
		decel = stop * brake
	elif brake > 0.01:
		if fwd > 1.5:
			decel = stop * brake
		else:
			var taper := clampf(1.0 + fwd / 8.0, 0.0, 1.0)
			var cap := _car.mass * (REVERSE_ACCEL + G * maxf(0.0, -climb))
			drive = -minf(drive_force * 0.55 * brake * taper, cap)
	elif throttle > 0.01:
		if fwd < -1.5:
			decel = stop * throttle  # still rolling backwards: stop first
		else:
			var taper := clampf(1.0 - maxf(fwd, 0.0) / top_speed, 0.0, 1.0)
			var cap := _car.mass * (accel_cap + G * maxf(0.0, climb))
			drive = minf(drive_force * throttle * taper, cap)
	elif not winching:
		decel = COAST_DECEL
	if locked:
		drive = 0.0

	# speed along the ground, so the bounce of a landing does not release the parking hold
	var speed := _car.linear_velocity.slide(_ground_normal).length()
	var idle := is_zero_approx(drive) and not winching and speed < PARK_SPEED
	var park := locked or idle or (both and speed < 1.5)
	park = park or (handbrake and speed < HANDBRAKE_PARK_SPEED)

	var driven_down := 0
	for w: Wheel in wheels:
		if w.grounded and w.driven:
			driven_down += 1
	# locked differentials: a lifted wheel's share goes to the wheels still on the ground
	var per_wheel := drive / driven_down if driven_down > 0 else 0.0
	for w: Wheel in wheels:
		if not w.grounded or w.load_n <= 0.0:
			continue
		if park:
			_hold_wheel(delta, xf, w)
		else:
			_drive_wheel(delta, xf, w, per_wheel if w.driven else 0.0, decel)


## Parked: static friction cancels both the remaining creep and gravity along the slope.
func _hold_wheel(delta: float, xf: Transform3D, w: Wheel) -> void:
	var n := w.normal
	var offset := xf * Vector3(w.mount.x, _car.center_of_mass.y, w.mount.z) - xf.origin
	var com := xf.basis * _car.center_of_mass
	var v := _car.linear_velocity + _car.angular_velocity.cross(offset - com)
	var tangent := v - n * v.dot(n)
	var gravity := Vector3.DOWN * G
	var slope := gravity - n * gravity.dot(n)
	var force := -(tangent * (_car.mass * 0.25 / delta) * 0.5 + slope * (_car.mass / contacts))
	var grip := _mu * w.surface_grip * _grip_upgrade * LONG_GRIP
	_car.apply_force(force.limit_length(grip * w.load_n), offset)


func _drive_wheel(delta: float, xf: Transform3D, w: Wheel, drive: float, decel: float) -> void:
	var n := w.normal
	var heading := xf.basis.z
	if w.front:
		heading = heading.rotated(xf.basis.y, steer_angle)
	var f := heading - n * heading.dot(n)
	if f.length_squared() < 0.0001:
		return
	f = f.normalized()
	var s := n.cross(f)

	var com := _car.center_of_mass
	var side_at := xf.basis * Vector3(w.mount.x, com.y - _wheel_radius * ROLL_ARM, w.mount.z)
	var long_at := xf.basis * Vector3(w.mount.x, com.y - _wheel_radius * PITCH_ARM, w.mount.z)
	var v := _car.linear_velocity + _car.angular_velocity.cross(side_at - xf.basis * com)
	var v_long := v.dot(f)
	var v_side := v.dot(s)

	var share := _car.mass * 0.25
	var grip_load := w.load_n
	if grip_load > _static_load:
		grip_load = _static_load + (grip_load - _static_load) * 0.6  # load sensitivity
	var balance := FRONT_GRIP if w.front else REAR_GRIP * _rear_k
	var mu := _mu * w.surface_grip * _grip_upgrade
	var mu_side := mu * (1.0 if _drift_armed else _corner_k)

	# along the wheel: drive, brakes, handbrake (rear only) and rolling resistance
	var resist := decel * share * (1.2 if w.front else 0.8) + ROLLING * grip_load
	if handbrake and not w.front:
		resist += HANDBRAKE_DECEL * share * 2.0
	var fx := drive - signf(v_long) * minf(resist, absf(v_long) * share / delta)
	var fx_max := mu * LONG_GRIP * (LOW_RANGE_GRIP if low_range else 1.0) * grip_load
	fx = clampf(fx, -fx_max, fx_max)
	var used := absf(fx) / fx_max if fx_max > 0.0 else 0.0

	# across the wheel: slip-angle curve inside a friction ellipse, never more than stops the slide
	var alpha := atan2(absf(v_side), maxf(absf(v_long), 2.0))
	var fy_max := mu_side * balance * grip_load * _tyre_curve(alpha) * sqrt(1.0 - 0.5 * used * used)
	var fy := -signf(v_side) * minf(fy_max, absf(v_side) * share / delta * 0.5)

	_car.apply_force(f * fx, long_at)
	_car.apply_force(s * fy, side_at)


## Nitro is a thruster: it pushes the body directly, so tyre grip cannot swallow it.
func _boost_thrust(xf: Transform3D) -> void:
	if not boosting or locked or contacts < 2:
		return
	var room := clampf((top_speed - _fwd_speed) / (top_speed * 0.2), 0.0, 1.0)
	var dir := xf.basis.z.slide(_ground_normal).normalized()
	_car.apply_central_force(dir * _car.mass * BOOST_THRUST * _heft * room)


static func _tyre_curve(alpha: float) -> float:
	var x := alpha / PEAK_SLIP
	if x < 1.0:
		return sin(x * PI * 0.5)
	return lerpf(1.0, SLIDE_GRIP, clampf((x - 1.0) / 3.0, 0.0, 1.0))


# ------------------------------------------------------------------ body control
func _stability(xf: Transform3D) -> void:
	var up := xf.basis.y
	var v := _car.linear_velocity
	var w := _car.angular_velocity
	var yaw_rate := w.dot(up)

	if contacts >= 2 and up.y > 0.35:
		var down := clampf(v.length_squared() / 900.0, 0.0, 1.0) * DOWNFORCE
		_car.apply_central_force(-up * _car.mass * down)

	# yaw: follow the steering, and never let the tail overtake the nose
	if contacts >= 2 and v.length() > 2.0 and not locked:
		var accel := 0.0
		if _drift_armed:
			accel = _drift_yaw_accel(yaw_rate)
			if throttle > 0.1 and _fwd_speed < top_speed * 0.95:
				# give back most of the speed the sliding tyres scrub off
				var push := clampf(absf(_side_speed) * 0.7, 0.0, 6.0) * throttle
				_car.apply_central_force(Vector3(v.x, 0, v.z).normalized() * _car.mass * push)
		else:
			var want := _fwd_speed * tan(steer_angle) / _wheelbase
			var max_rate := _mu * _surface * _grip_upgrade * G * _corner_k / maxf(absf(_fwd_speed), 1.0)
			want = clampf(want, -max_rate, max_rate)
			var over := absf(yaw_rate) > absf(want) + 0.1
			accel = (want - yaw_rate) * (ESC_OVERSTEER if over else ESC_TURN_IN)
			if not winching and _fwd_speed > 3.0 and absf(_slip) > ESC_SLIP_LIMIT:
				accel += (_slip - signf(_slip) * ESC_SLIP_LIMIT) * ESC_SLIP_GAIN
			accel = clampf(accel, -ESC_MAX, ESC_MAX)
		_torque(xf, up * accel * clampf(_surface, 0.45, 1.0))

	# roll and pitch: damp, and push back before a lean can turn into a rollover
	if up.dot(_ground_normal) > 0.1:
		var assist := -xf.basis.z * w.dot(xf.basis.z) * ROLL_DAMP
		assist -= xf.basis.x * w.dot(xf.basis.x) * PITCH_DAMP
		var axis := up.cross(_ground_normal)
		var tilt := up.angle_to(_ground_normal)
		if tilt > TILT_FREE and axis.length_squared() > 0.0001:
			assist += axis.normalized() * (tilt - TILT_FREE) * TILT_GAIN
		_torque(xf, assist)


## Applies a world-space angular acceleration, independent of the truck's inertia.
func _torque(xf: Transform3D, accel: Vector3) -> void:
	_car.apply_torque(xf.basis * (_car.inertia * (xf.basis.inverse() * accel)))


# ------------------------------------------------------------------ air
func _air(delta: float, xf: Transform3D) -> void:
	var pitch := clampf(throttle - brake, -1.0, 1.0) if air_control else 0.0
	var roll := steer if air_control else 0.0
	if _took_off:
		_took_off = false
		# leaving the ground mid-corner: shed most of the yaw spin so a jump never turns into a tumble
		var spin_up := xf.basis.y
		_car.angular_velocity -= spin_up * _car.angular_velocity.dot(spin_up) * 0.65
		_latched_pitch = absf(pitch) > AIR_DEADZONE
		_latched_roll = absf(roll) > AIR_DEADZONE
	_latched_pitch = _latched_pitch and absf(pitch) > AIR_DEADZONE
	_latched_roll = _latched_roll and absf(roll) > AIR_DEADZONE
	_air_t += delta
	_car.gravity_scale = AIR_GRAVITY if _air_t > 0.15 and not winching else 1.0
	if _air_t <= AIR_SETTLE:
		return
	var jumping := _air_t > AIR_INPUT_DELAY  # anything shorter is a bump
	if not jumping or _latched_pitch or locked or absf(pitch) <= AIR_DEADZONE:
		pitch = 0.0
	if not jumping or _latched_roll or locked or absf(roll) <= AIR_DEADZONE:
		roll = 0.0
	if pitch != 0.0 or roll != 0.0:
		var spin := (xf.basis.x * pitch + xf.basis.z * roll) * AIR_CONTROL * delta
		_car.angular_velocity = (_car.angular_velocity + spin).limit_length(AIR_MAX_SPIN)
	_level_for_landing(xf, pitch != 0.0, roll != 0.0)


## Rotates towards the slope below (keeping any spin) and cushions a hard drop. Each axis the player
## is steering is left alone; the other one is still caught.
func _level_for_landing(xf: Transform3D, pitching: bool, rolling: bool) -> void:
	var from := _car.global_position
	_ray.from = from
	_ray.to = from + Vector3.DOWN * 12.0
	var hit := _car.get_world_3d().direct_space_state.intersect_ray(_ray)
	var n := Vector3.UP
	var height := 12.0
	if not hit.is_empty():
		n = hit["normal"]
		height = from.y - (hit["position"] as Vector3).y
	var near := clampf(1.0 - (height - 1.0) / 11.0, 0.3, 1.0)
	var up := xf.basis.y
	var axis := up.cross(n)
	if up.dot(n) < 0.0:
		# past 90 degrees: barrel-roll upright, which keeps the heading (a somersault would reverse it)
		axis = xf.basis.z * (-1.0 if axis.dot(xf.basis.z) < 0.0 else 1.0) * up.angle_to(n)
	elif axis.length_squared() > 0.000001:
		axis = axis.normalized() * up.angle_to(n)
	var tumble := _car.angular_velocity - up * _car.angular_velocity.dot(up)
	var accel := (axis * AIR_LEVEL - tumble * AIR_LEVEL_DAMP) * near
	if pitching:
		accel -= xf.basis.x * accel.dot(xf.basis.x)
	if rolling:
		accel -= xf.basis.z * accel.dot(xf.basis.z)
	_torque(xf, accel)
	if _car.linear_velocity.y < -7.0 and height < 3.5:
		var cushion := clampf((-_car.linear_velocity.y - 6.0) * 3.4, 0.0, 30.0)
		_car.apply_central_force(Vector3.UP * _car.mass * cushion)


# ------------------------------------------------------------------ misc
func _water_drag(xf: Transform3D) -> void:
	if _world == null or not "water_level" in _world:
		return
	var level: float = _world.water_level
	if xf.origin.y < level + 0.35:
		var depth := clampf((level + 0.35 - xf.origin.y) / 1.2, 0.0, 1.0)
		_car.apply_central_force(-_car.linear_velocity * _car.mass * (0.9 + depth * 2.2))


## Caps that stop crashes and wall hits from turning into endless spinning.
func _limit_velocities(xf: Transform3D) -> void:
	if _car.linear_velocity.length() > MAX_SPEED:
		_car.linear_velocity = _car.linear_velocity.limit_length(MAX_SPEED)
	var w := _car.angular_velocity
	if contacts > 0:
		var up := xf.basis.y
		var yaw := w.dot(up)
		var tumble := (w - up * yaw).limit_length(MAX_TUMBLE)
		w = tumble + up * clampf(yaw, -MAX_YAW_RATE, MAX_YAW_RATE)
	w = w.limit_length(MAX_SPIN)
	if not w.is_equal_approx(_car.angular_velocity):
		_car.angular_velocity = w


func _animate(delta: float) -> void:
	for w: Wheel in wheels:
		var stopped := handbrake and not w.front
		var free := throttle * 30.0 if w.driven else 0.0
		w.animate(delta, steer_angle, _fwd_speed, free, stopped)
