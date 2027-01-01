extends RefCounted
## AI racing driver. It plays by the player's rules (same physics, nitro meter, grapple energy and cooldown) and uses
## all of them: brakes for what is coming, handbrake-drifts hairpins, winches down straights and slings out of corners.

const DustCar := preload("res://scripts/car.gd")
const NAMES := ["Rookie", "Pro", "Legend"]
## per level: top-speed scale, lateral grip it dares to use, winch think interval, rubber band when trailing / leading
const LEVELS := [
	{"top": 0.92, "lat": 12.0, "think": 0.9, "chase": 1.06, "wait": 0.90, "winch": false},
	{"top": 1.04, "lat": 17.0, "think": 0.35, "chase": 1.16, "wait": 0.95, "winch": true},
	{"top": 1.10, "lat": 21.0, "think": 0.15, "chase": 1.24, "wait": 1.00, "winch": true},
]
const BRAKE := 14.0            # m/s^2 it plans its braking around
const LOOK := [14.0, 28.0, 46.0, 68.0]


static func level() -> Dictionary:
	return LEVELS[clampi(int(Settings.v("ai_level")), 0, LEVELS.size() - 1)]


## Fastest speed that still makes every bend in the next seventy metres.
static func _corner_speed(world: Node3D, pos: Vector3, p: int, lat: float) -> float:
	var best := 999.0
	var prev := Vector2(pos.x, pos.z)
	var a: Vector3 = world.road_aim(pos, p, 7.0)
	var mid := Vector2(a.x, a.z)
	for dist: float in LOOK:
		var n: Vector3 = world.road_aim(pos, p, dist)
		var nxt := Vector2(n.x, n.z)
		var d1 := mid - prev
		var d2 := nxt - mid
		if d1.length() > 2.0 and d2.length() > 2.0:
			var bend := absf(d1.angle_to(d2))
			if bend > 0.08:
				var radius := (d1.length() + d2.length()) * 0.5 / bend
				var v := sqrt(lat * radius)
				best = minf(best, sqrt(v * v + 2.0 * BRAKE * maxf(0.0, dist - 18.0)))
		prev = mid
		mid = nxt
	return maxf(best, 11.0)


## Somewhere worth hooking: a point on the road ahead (never past the next gate) with a clear line to it.
static func _anchor(world: Node3D, car: DustCar, p: int, gate_dist: float, reach: float) -> Vector3:
	var l := minf(reach, gate_dist + 5.0)
	if l < 26.0:
		return Vector3.INF
	var aim: Vector3 = world.road_aim(car.global_position, p, l)
	aim.y = float(world.height_at(aim.x, aim.z)) + 0.2
	if float(world.water_level) > -100.0 and aim.y < float(world.water_level) + 0.5:
		return Vector3.INF
	var from := car.hook_point() + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, aim + (aim - from).normalized() * 2.0, 1)
	q.exclude = [car.get_rid()]
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["position"] as Vector3).distance_to(aim) > 5.0:
		return Vector3.INF
	return (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.15


## Writes this tick's inputs into the car. `bs` is the driver's memory, `lead` = gates ahead of the player.
static func drive(world: Node3D, car: DustCar, bs: Dictionary, delta: float, p: int, gates: int, index: int, lead: int) -> void:
	var cfg := level()
	var pos := car.global_position
	var tgt: Vector3 = world._cp_pos[(p + 1) % gates]
	var gate_dist := Vector2(tgt.x - pos.x, tgt.z - pos.z).length()
	var spd := car.linear_velocity.length()
	var aim: Vector3 = world.road_aim(pos, p, 10.0 + spd * 0.55)
	if gate_dist < 22.0:
		var nxt: Vector3 = world._cp_pos[(p + 2) % gates]
		aim = tgt.lerp(nxt, (22.0 - gate_dist) / 22.0 * 0.35)
	var f := car.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var dd := Vector3(aim.x - pos.x, 0, aim.z - pos.z).normalized()
	var err := atan2(f.cross(dd).y, f.dot(dd))
	var turn := absf(err)

	var band := clampf(1.0 - float(lead) * 0.04, float(cfg["wait"]), float(cfg["chase"]))
	var topv: float = float(car.def["top_high"]) * (float(cfg["top"]) + 0.015 * index) * band
	var allow := minf(topv * 1.22, _corner_speed(world, pos, p, float(cfg["lat"]) * band))

	var thr := 1.0
	var brk := 0.0
	if spd > allow + 3.0:
		thr = 0.0
		brk = clampf((spd - allow) / 8.0, 0.25, 0.9)
	elif turn > 0.9 and spd > 14.0:
		thr = 0.5
		brk = 0.3

	# handbrake: a short pull throws the tail out in a hairpin, then the slide is held on the steering
	bs["hb"] = maxf(0.0, float(bs.get("hb", 0.0)) - delta)
	bs["hb_cd"] = maxf(0.0, float(bs.get("hb_cd", 0.0)) - delta)
	# look further than the steering does: the slide has to start before the bend, not in it
	var far: Vector3 = world.road_aim(pos, p, 14.0 + spd * 1.25)
	var bend := f.cross(Vector3(far.x - pos.x, 0, far.z - pos.z).normalized()).y
	if float(bs["hb_cd"]) <= 0.0 and absf(bend) > 0.11 and turn > 0.07 and turn < 1.4 and spd > 14.0:
		bs["hb"] = 1.3
		bs["hb_cd"] = 3.5
	var hand := float(bs["hb"]) > 0.0 and turn > 0.03

	bs["think"] = float(bs.get("think", 1.0 + index * 0.4)) - delta
	if car.winch_kind >= 0:
		var to := car.grapple_point - pos
		var side := absf(Vector2(f.x, f.z).angle_to(Vector2(to.x, to.z)))
		# let go before the rope drags the truck off its line, and keep the speed
		if car.grapple_age > 2.4 or to.length() < 14.0 or (car.grapple_age > 0.5 and side > 0.75):
			car._winch_release()
	elif bool(cfg["winch"]) and float(bs["think"]) <= 0.0:
		bs["think"] = float(cfg["think"])
		if car.grapple_cooldown <= 0.0 and car.grapple_energy >= 40.0 and turn < 0.45 and spd < 33.0 and car.global_transform.basis.y.y > 0.8:
			# straights: long pull. Bends: hook the exit and swing round on it.
			var reach := 75.0 if allow > spd + 6.0 else 46.0
			var point := _anchor(world, car, p, gate_dist, reach)
			if point != Vector3.INF:
				car.grapple_fire(point)

	var steer := clampf(-err * 2.6, -1.0, 1.0)
	if hand:
		steer = -signf(bend) * maxf(absf(steer), 0.8)      # commit to the slide: a drift needs real lock
		thr = 1.0
		brk = 0.0
	car.bot_in = Vector3(thr, brk, steer)
	car.bot_hand = hand
	car.bot_boost = turn < 0.22 and car.boost_energy > 18.0 and allow > spd + 4.0 and spd > 6.0 and car.winch_kind < 0
