extends Node3D
## Headless physics regression suite:  godot --headless --fixed-fps 60 res://tests/physics_test.tscn
## Drives real trucks on synthetic ground through the normal input actions and prints measurements.
## Exits with code 1 on any failure. Add `-- --only=drift` to run the cases whose name matches,
## or `-- --truck=5` for a single truck.

const DustCar := preload("res://scripts/car.gd")
const HZ := 60.0
const TruckDefs := preload("res://scripts/truck_defs.gd")
const ACTIONS := ["throttle", "brake", "steer_left", "steer_right", "handbrake", "boost"]


class FakeWorld:
	extends Node3D
	const ROPE_SPEED := 150.0
	var water_level := -999.0
	var grip := 1.0

	func grip_at(_p: Vector3) -> float:
		return grip

	func surface_at(_x: float, _z: float) -> int:
		return 0

	func height_at(_x: float, _z: float) -> float:
		return -50.0

	func toast(_t: String) -> void:
		pass

	func grapple_fired(_car: Node) -> void:
		pass

	func grapple_impact(_p: Vector3, _car: Node) -> void:
		pass

	func _play(_n: String, _v: float = 0.0) -> void:
		pass


var world: FakeWorld
var car: DustCar
var _props: Array = []
var _fails := 0


func _ready() -> void:
	Net.in_game = true
	_run()


func _run() -> void:
	var only := ""
	var truck := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--truck="):
			truck = arg.trim_prefix("--truck=").to_int()
	var cases: Array[Callable] = [
		_settle,
		_accel,
		_boost,
		_brake,
		_corners,
		_slalom,
		_drift,
		_drop,
		_bump,
		_slope,
		_recover,
		_reverse,
		_counter_held,
		_spam,
		_walls,
		_tbone,
		_ramp,
		_sideways_landing,
		_side_slope,
		_steep_climb,
		_grapple,
		_hold_cases,
		_abuse,
		_response,
		_turn_in,
		_remote,
		_kicked_takeoff,
	]
	for t in TruckDefs.TRUCKS.size():
		if truck >= 0 and t != truck:
			continue
		print("--- ", TruckDefs.TRUCKS[t]["name"])
		for case in cases:
			if only == "" or String(case.get_method()).contains(only):
				await case.call(t)
	print("DONE  failures=%d" % _fails)
	if car != null:
		car.queue_free()  # its engine sound must stop before exit, or it is reported as leaked
	await get_tree().process_frame
	OS.delay_msec(150)  # real time, whatever --fixed-fps says: the audio thread lets go
	await get_tree().process_frame
	get_tree().quit(1 if _fails > 0 else 0)


# ------------------------------------------------------------ scaffolding
func _box(size: Vector3, xf: Transform3D) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.transform = xf
	add_child(sb)
	_props.append(sb)


func _setup(
	t: int, xf := Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0)), ground := Basis.IDENTITY
) -> void:
	_release()
	if car != null:
		car.queue_free()
	if world != null:
		world.queue_free()
	for p in _props:
		(p as Node).queue_free()
	_props.clear()
	await get_tree().physics_frame
	_box(Vector3(6000, 2, 6000), Transform3D(ground, ground * Vector3(0, -1, 0)))
	world = FakeWorld.new()
	add_child(world)
	car = DustCar.new()
	car.configure(t, 0)
	car.world = world
	add_child(car)
	car.setup(Net.my_id(), "T", xf)


func _release() -> void:
	for a in ACTIONS:
		Input.action_release(a)


func _hold(a: String, on: bool = true) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _step(n: int = 1) -> void:
	for i in n:
		await get_tree().physics_frame


func _fwd() -> float:
	return car.global_transform.basis.z.dot(car.linear_velocity)


func _beta() -> float:
	var v := car.linear_velocity
	if Vector2(v.x, v.z).length() < 3.0:
		return 0.0
	var b := car.global_transform.basis
	return rad_to_deg(atan2(b.x.dot(v), b.z.dot(v)))


func _upy() -> float:
	return car.global_transform.basis.y.y


func _run_up(target: float, max_s: float = 14.0) -> void:
	_hold("throttle")
	for i in int(max_s * HZ):
		await _step()
		if _fwd() >= target:
			break


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_fails += 1
	print("  %-22s %s  %s" % [label, "ok  " if ok else "FAIL", detail])


# ------------------------------------------------------------ scenarios
func _settle(t: int) -> void:
	await _setup(t)
	await _step(240)
	var y0 := car.global_position
	await _step(120)
	var creep := car.global_position.distance_to(y0)
	_check(
		"settle",
		creep < 0.05 and _upy() > 0.99,
		"ride_y=%.3f creep=%.3f m up=%.3f" % [car.global_position.y, creep, _upy()]
	)


func _accel(t: int) -> void:
	await _setup(t)
	await _step(90)
	_hold("throttle")
	var at := {}
	var upmin := 1.0
	for i in int(14 * HZ):
		await _step()
		upmin = minf(upmin, _upy())
		if i + 1 in [60, 120, 180, 840]:
			at[i + 1] = _fwd() * 3.6
	_check(
		"accel",
		upmin > 0.95 and absf(car.global_position.x) < 3.0,
		(
			"km/h 1s=%.0f 2s=%.0f 3s=%.0f top=%.0f up_min=%.3f veer=%.2f m"
			% [at[60], at[120], at[180], at[840], upmin, car.global_position.x]
		)
	)


## Nitro must be clearly worth pressing, from a standstill and when already rolling.
func _boost(t: int) -> void:
	var gain: Array[float] = []
	for rolling: float in [0.0, 14.0]:
		var reached: Array[float] = []
		for boost: bool in [false, true]:
			await _setup(t)
			await _step(90)
			car.boost_energy = 100.0
			if rolling > 0.0:
				await _run_up(rolling)
			_hold("throttle")
			_hold("boost", boost)
			await _step(150)
			reached.append(_fwd())
		gain.append(reached[1] - reached[0])
	_check(
		"boost",
		gain[0] > 2.5 and gain[1] > 2.5 and _upy() > 0.95,
		"gain after 2.5 s: standstill %.1f m/s, rolling %.1f m/s" % [gain[0], gain[1]]
	)


func _brake(t: int) -> void:
	await _setup(t)
	await _step(90)
	await _run_up(20.0)
	_hold("throttle", false)
	_hold("brake")
	var from := car.global_position
	var secs := 0.0
	var upmin := 1.0
	while _fwd() > 1.0 and secs < 10.0:
		await _step()
		secs += 1.0 / HZ
		upmin = minf(upmin, _upy())
	_check(
		"brake 72-0",
		upmin > 0.95,
		"%.1f m in %.1f s up_min=%.3f" % [car.global_position.distance_to(from), secs, upmin]
	)


func _corners(t: int) -> void:
	await _corner(t, 14.0, 1.0)
	await _corner(t, 99.0, 1.0)
	await _corner(t, 99.0, 0.26)


func _corner(t: int, speed: float, grip: float) -> void:
	await _setup(t)
	world.grip = grip
	await _step(90)
	await _run_up(speed, 10.0)
	var v0 := _fwd()
	_hold("steer_left")
	var upmin := 1.0
	var betamax := 0.0
	var ratemax := 0.0
	for i in int(4 * HZ):
		await _step()
		upmin = minf(upmin, _upy())
		betamax = maxf(betamax, absf(_beta()))
		ratemax = maxf(ratemax, absf(car.angular_velocity.y))
	_check(
		"full lock %.0f g=%.2f" % [v0 * 3.6, grip],
		upmin > 0.85 and betamax < 30.0 and ratemax < 2.3,
		(
			"up_min=%.2f slip_max=%.0f deg yaw_max=%.2f rad/s end=%.0f km/h"
			% [upmin, betamax, ratemax, _fwd() * 3.6]
		)
	)


func _slalom(t: int) -> void:
	await _setup(t)
	await _step(90)
	await _run_up(99.0, 10.0)
	var upmin := 1.0
	var betamax := 0.0
	for k in 8:
		_hold("steer_left", k % 2 == 0)
		_hold("steer_right", k % 2 == 1)
		for i in 30:
			await _step()
			upmin = minf(upmin, _upy())
			betamax = maxf(betamax, absf(_beta()))
	_check(
		"slalom",
		upmin > 0.85 and betamax < 30.0,
		"up_min=%.2f slip_max=%.0f deg" % [upmin, betamax]
	)


func _drift(t: int) -> void:
	await _setup(t)
	await _step(90)
	await _run_up(minf(20.0, float(car.def["top_high"]) * 0.75))
	_hold("steer_left")
	_hold("handbrake")
	var upmin := 1.0
	var betamax := 0.0
	var ratemax := 0.0
	var drift_frames := 0
	for i in int(5 * HZ):
		await _step()
		if i == 36:
			_hold("handbrake", false)
		upmin = minf(upmin, _upy())
		betamax = maxf(betamax, absf(_beta()))
		ratemax = maxf(ratemax, absf(car.angular_velocity.y))
		if car.drifting:
			drift_frames += 1
	var mid := _beta()
	_hold("steer_left", false)
	_hold("steer_right")
	await _step(30)
	_hold("steer_right", false)
	await _step(90)
	_check(
		"handbrake drift",
		upmin > 0.85 and betamax < 50.0 and absf(_beta()) < 8.0 and drift_frames > 90,
		(
			"slip_max=%.0f held=%.0f yaw_max=%.2f drift_s=%.1f recovered_slip=%.0f up_min=%.2f"
			% [betamax, mid, ratemax, drift_frames / HZ, _beta(), upmin]
		)
	)
	# worst case: handbrake and lock never released
	_hold("throttle")
	await _run_up(minf(20.0, float(car.def["top_high"]) * 0.75), 8.0)
	_hold("steer_left")
	_hold("handbrake")
	betamax = 0.0
	var turned := 0.0
	for i in int(5 * HZ):
		await _step()
		betamax = maxf(betamax, absf(_beta()))
		turned += absf(car.angular_velocity.y) / HZ
	_check(
		"handbrake held 5s",
		betamax < 60.0,
		"slip_max=%.0f turned=%.0f deg" % [betamax, rad_to_deg(turned)]
	)


func _drop(t: int) -> void:
	var tilt := Basis(Vector3.BACK, deg_to_rad(30.0)) * Basis(Vector3.RIGHT, deg_to_rad(20.0))
	await _setup(t, Transform3D(tilt, Vector3(0, 6.0, 0)))
	car.linear_velocity = Vector3(0, 0, 16)
	_hold("throttle")  # held through take-off, as players do
	await _step(240)
	_check(
		"tilted 6 m drop",
		_upy() > 0.95 and _fwd() > 8.0,
		"up=%.2f speed=%.0f km/h" % [_upy(), _fwd() * 3.6]
	)


func _bump(t: int) -> void:
	var worst := 1.0
	for h: float in [0.25, 0.45]:
		for target: float in [10.0, 22.0]:
			await _setup(t)
			_box(Vector3(2.0, h * 2.0, 1.2), Transform3D(Basis.IDENTITY, Vector3(-1.6, 0, 60)))
			await _step(60)
			await _run_up(target)
			for i in int(8 * HZ):
				await _step()
				worst = minf(worst, _upy())
				if car.global_position.z > 100.0:
					break
	_check("one-side bumps", worst > 0.7, "up_min=%.2f" % worst)


func _slope(t: int) -> void:
	var g := Basis(Vector3.RIGHT, deg_to_rad(-22.0))
	await _setup(t, Transform3D(g, g * Vector3(0, 0.9, 0)), g)
	await _step(180)
	var p := car.global_position
	await _step(300)
	var idle := car.global_position.distance_to(p)
	await _setup(t, Transform3D(g, g * Vector3(0, 0.9, 0)), g)
	_hold("throttle")
	await _step(30)
	p = car.global_position
	await _step(300)
	_check(
		"22 deg slope",
		idle < 0.2 and car.global_position.y > p.y + 4.0,
		"parked_creep=%.2f m climbed=%.1f m" % [idle, car.global_position.y - p.y]
	)


func _recover(t: int) -> void:
	for ang: float in [180.0, 90.0]:
		var xf := Transform3D(
			Basis(Vector3.UP, 2.6) * Basis(Vector3.BACK, deg_to_rad(ang)), Vector3(0, 2.0, 0)
		)
		await _setup(t, xf)
		await _step(360)
		var yaw := atan2(car.global_transform.basis.z.x, car.global_transform.basis.z.z)
		_check(
			"self-right from %d" % int(ang),
			_upy() > 0.95,
			"up=%.2f yaw=%.2f (start 2.60)" % [_upy(), yaw]
		)


func _reverse(t: int) -> void:
	await _setup(t)
	await _step(90)
	_hold("brake")
	await _step(180)
	_hold("steer_left")
	var upmin := 1.0
	var ratemax := 0.0
	for i in 180:
		await _step()
		upmin = minf(upmin, _upy())
		ratemax = maxf(ratemax, absf(car.angular_velocity.y))
	var back := _fwd()
	_hold("brake", false)
	_hold("steer_left", false)
	_hold("throttle")
	await _step(150)
	_check(
		"reverse",
		back < -2.0 and upmin > 0.9 and ratemax < 2.0 and _fwd() > 3.0,
		"reverse=%.0f km/h yaw_max=%.2f then_fwd=%.0f km/h" % [back * 3.6, ratemax, _fwd() * 3.6]
	)


## Counter-steer held long after a drift must not throw the truck into the opposite drift.
func _counter_held(t: int) -> void:
	await _setup(t)
	await _step(90)
	await _run_up(minf(20.0, float(car.def["top_high"]) * 0.75))
	_hold("steer_left")
	_hold("handbrake")
	await _step(36)
	_hold("handbrake", false)
	await _step(90)
	_hold("steer_left", false)
	_hold("steer_right")
	var opposite := 0.0
	for i in int(3 * HZ):
		await _step()
		opposite = maxf(opposite, _beta())
	_check(
		"counter-steer held",
		opposite < 14.0 and not car.drifting,
		"opposite_slip=%.0f deg drifting=%s" % [opposite, car.drifting]
	)


func _spam(t: int) -> void:
	await _setup(t)
	await _step(90)
	await _run_up(99.0, 10.0)
	var upmin := 1.0
	var betamax := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + t
	for k in 60:
		_hold("steer_left", rng.randf() < 0.45)
		_hold("steer_right", rng.randf() < 0.45)
		_hold("handbrake", rng.randf() < 0.35)
		_hold("throttle", rng.randf() < 0.8)
		_hold("brake", rng.randf() < 0.15)
		for i in rng.randi_range(3, 20):
			await _step()
			upmin = minf(upmin, _upy())
			betamax = maxf(betamax, absf(_beta()))
	_check(
		"random input spam",
		upmin > 0.85 and betamax < 65.0,
		"up_min=%.2f slip_max=%.0f deg" % [upmin, betamax]
	)


func _walls(t: int) -> void:
	var upmin := 1.0
	var spin := 0.0
	for ang: float in [0.0, 30.0, 65.0]:
		await _setup(t)
		_box(Vector3(40, 4, 1), Transform3D(Basis(Vector3.UP, deg_to_rad(ang)), Vector3(0, 2, 70)))
		await _step(60)
		await _run_up(99.0, 4.0)
		for i in int(5 * HZ):
			await _step()
			upmin = minf(upmin, _upy())
			spin = maxf(spin, car.angular_velocity.length())
	_check(
		"wall strikes",
		upmin > 0.7 and spin < 5.0,
		"up_min=%.2f spin_max=%.1f rad/s" % [upmin, spin]
	)


func _tbone(t: int) -> void:
	await _setup(t)
	var other: DustCar = DustCar.new()
	other.configure((t + 1) % TruckDefs.TRUCKS.size(), 1)
	other.world = world
	other.is_bot = true
	add_child(other)
	other.setup(-1, "B", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.9, 0.8, 45)))
	await _step(60)
	await _run_up(99.0, 4.0)
	var upmin := 1.0
	var other_min := 1.0
	for i in int(5 * HZ):
		await _step()
		upmin = minf(upmin, _upy())
		other_min = minf(other_min, other.global_transform.basis.y.y)
	other.queue_free()
	_check(
		"truck-to-truck",
		upmin > 0.6 and other_min > 0.6,
		"up_min=%.2f other_up_min=%.2f" % [upmin, other_min]
	)


## Take a ramp flat out while holding throttle and steering, as players do.
func _ramp(t: int) -> void:
	await _setup(t)
	var th := deg_to_rad(18.0)
	var len := 12.0
	var c := Vector3(
		0, len * 0.5 * sin(th) - 0.5 * cos(th), 80.0 + len * 0.5 * cos(th) + 0.5 * sin(th)
	)
	_box(Vector3(14, 1, len), Transform3D(Basis(Vector3.RIGHT, -th), c))
	await _step(60)
	_hold("throttle")
	var air := 0.0
	var worst_land := 1.0
	var upmin := 1.0
	for i in int(12 * HZ):
		await _step()
		if car.global_position.z > 76.0 and car.global_position.z < 82.0:
			_hold("steer_left")  # already held when the wheels leave the lip
		var was := air
		air = car._air_t
		if was > 0.5 and air == 0.0:
			worst_land = minf(worst_land, _upy())
			_hold("steer_left", false)
		upmin = minf(upmin, _upy())
		if car.global_position.z > 170.0:
			break
	_check(
		"ramp, inputs held",
		upmin > 0.8 and worst_land > 0.85,
		"up_min=%.2f up_on_landing=%.2f" % [upmin, worst_land]
	)


func _sideways_landing(t: int) -> void:
	await _setup(t, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 3.0, 0)))
	car.linear_velocity = Vector3(0, 0, 20)
	var upmin := 1.0
	for i in 300:
		await _step()
		upmin = minf(upmin, _upy())
	_check("sideways landing", upmin > 0.75, "up_min=%.2f" % upmin)


## Drive across a 30 degree side slope and turn uphill and downhill.
func _side_slope(t: int) -> void:
	var g := Basis(Vector3.BACK, deg_to_rad(30.0))
	await _setup(t, Transform3D(g, g * Vector3(0, 0.9, 0)), g)
	await _step(90)
	_hold("throttle")
	var upmin := 1.0
	var n := g.y
	for k in 4:
		_hold("steer_left", k == 1)
		_hold("steer_right", k == 3)
		for i in 60:
			await _step()
			upmin = minf(upmin, car.global_transform.basis.y.dot(n))
	_check("30 deg side slope", upmin > 0.85, "lean_from_ground_min=%.2f" % upmin)


func _steep_climb(t: int) -> void:
	var g := Basis(Vector3.RIGHT, deg_to_rad(-35.0))
	await _setup(t, Transform3D(g, g * Vector3(0, 0.9, 0)), g)
	_hold("throttle")
	await _step(60)
	var y := car.global_position.y
	await _step(240)
	_check(
		"35 deg climb",
		car.global_position.y > y + 3.0,
		"climbed=%.1f m" % (car.global_position.y - y)
	)


func _grapple(t: int) -> void:
	var upmin := 1.0
	var moved := 0.0
	for target: Vector3 in [Vector3(45, 14, 5), Vector3(-6, 25, 40)]:
		await _setup(t)
		await _step(90)
		var from := car.global_position
		car.grapple_fire(target)
		for i in int(4 * HZ):
			await _step()
			upmin = minf(upmin, _upy())
		await _step(180)
		moved = maxf(moved, car.global_position.distance_to(from))
	_check(
		"grapple yank",
		upmin > 0.5 and _upy() > 0.95 and moved > 10.0,
		"up_min=%.2f up_end=%.2f moved=%.0f m" % [upmin, _upy(), moved]
	)


func _hold_cases(t: int) -> void:
	var g := Basis(Vector3.RIGHT, deg_to_rad(-22.0))
	var xf := Transform3D(g, g * Vector3(0, 0.9, 0))
	await _setup(t, xf, g)
	car.locked = true
	_hold("throttle")
	await _step(180)
	var p := car.global_position
	await _step(120)
	var grid := car.global_position.distance_to(p)
	car.locked = false
	_hold("brake")  # throttle and brake together must hold, not creep or reverse
	await _step(120)
	p = car.global_position
	await _step(120)
	var both := car.global_position.distance_to(p)
	_release()
	Net.ui_open = true
	await _step(120)
	p = car.global_position
	await _step(120)
	var paused := car.global_position.distance_to(p)
	Net.ui_open = false
	_check(
		"holds on slope",
		grid < 0.05 and both < 0.05 and paused < 0.05,
		"grid=%.3f both_pedals=%.3f menu=%.3f m" % [grid, both, paused]
	)


## Spawned inside an obstacle, thrown from height, teleported mid-drift.
func _abuse(t: int) -> void:
	await _setup(t)
	_box(Vector3(1.0, 1.0, 1.0), Transform3D(Basis.IDENTITY, Vector3(0.3, 0.6, 0.4)))
	await _step(240)
	var finite := car.global_position.is_finite() and car.linear_velocity.length() < 30.0
	await _setup(t, Transform3D(Basis.IDENTITY, Vector3(0, 25.0, 0)))
	await _step(360)
	var high := _upy()
	await _run_up(16.0)
	_hold("steer_left")
	_hold("handbrake")
	await _step(60)
	car.respawn_here()
	_release()
	await _step(120)
	_check(
		"overlap/25m/respawn",
		(
			finite
			and high > 0.95
			and not car.drifting
			and car.linear_velocity.length() < 1.0
			and _upy() > 0.99
		),
		(
			"overlap_ok=%s up_after_25m=%.2f after_respawn speed=%.2f"
			% [finite, high, car.linear_velocity.length()]
		)
	)


## Heavy but not sluggish: the turn builds over a few tenths of a second.
func _response(t: int) -> void:
	await _setup(t)
	await _step(90)
	await _run_up(14.0)
	_hold("steer_left")
	var rates: Array[float] = []
	for i in 90:
		await _step()
		rates.append(absf(car.angular_velocity.y))
	var peak: float = rates.max()
	var frames := 0
	while rates[frames] < peak * 0.8:
		frames += 1
	var secs := (frames + 1) / HZ
	_check("steering response", secs > 0.1 and secs < 0.6, "80%% of turn rate after %.2f s" % secs)


## Arcade agility: a quarter turn at road speed must come quickly and on a tight line.
func _turn_in(t: int) -> void:
	for speed: float in [14.0, 24.0]:
		await _setup(t)
		await _step(90)
		await _run_up(speed, 12.0)
		var from := car.global_position
		var yaw0 := car.global_transform.basis.z
		_hold("steer_left")
		var frames := 0
		while frames < 600 and yaw0.angle_to(car.global_transform.basis.z) < PI * 0.5:
			await _step()
			frames += 1
		var secs := frames / HZ
		var span := Vector2(car.global_position.x - from.x, car.global_position.z - from.z).length()
		_check("quarter turn %d" % int(speed * 3.6), secs < (2.0 if speed < 20.0 else 2.9), "%.2f s, %.0f m across" % [secs, span])
		_release()


## Another player's truck is a frozen puppet driven by network state: no physics model at all.
func _remote(t: int) -> void:
	await _setup(t)
	var other: DustCar = DustCar.new()
	other.configure(t, 1)
	other.world = world
	add_child(other)
	other.setup(2, "R", Transform3D(Basis.IDENTITY, Vector3(12, 1.0, 0)))
	Net.remote_states[2] = {
		"seq": 1,
		"pos": Vector3(12, 1.0, 5),
		"rot": Quaternion.IDENTITY,
		"vel": Vector3(0, 0, 10),
		"steer": 0.2
	}
	await _step(60)
	var ok := other.freeze and other.global_position.is_finite() and other.global_position.z > 4.0
	other.respawn_here()
	await _step(5)
	Net.remote_states.erase(2)
	other.queue_free()
	_check("remote truck", ok, "frozen=%s" % ok)


## A kerb or ramp edge kicks the tail up; a little steering in the air must not let it front-flip.
func _kicked_takeoff(t: int) -> void:
	var results: Array[float] = []
	for bot: bool in [false, true]:
		await _setup(t)
		var truck := car
		if bot:
			truck = DustCar.new()
			truck.configure(t, 1)
			truck.world = world
			truck.is_bot = true
			add_child(truck)
			car.queue_free()
		truck.setup(
			-1 if bot else Net.my_id(), "K", Transform3D(Basis.IDENTITY, Vector3(30, 5.0, 0))
		)
		truck.linear_velocity = Vector3(0, 4.0, 18)
		truck.angular_velocity = Vector3(1.8, 0, 0)  # nose dropping fast
		truck.bot_in = Vector3(1.0, 0.0, 0.3)
		_hold("throttle", not bot)
		var lowest := 1.0
		for i in 150:
			await _step()
			if i == 30 and not bot:
				_hold("steer_left")  # a tap to line up the landing
			if i == 45:
				_hold("steer_left", false)
			lowest = minf(lowest, truck.global_transform.basis.y.y)
		results.append(lowest)
		if bot:
			truck.queue_free()
			car = null
	_check(
		"kicked take-off",
		results[0] > 0.75 and results[1] > 0.75,
		"up_min player=%.2f ai=%.2f" % [results[0], results[1]]
	)
