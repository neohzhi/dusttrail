extends Node
## Client-side rules for the round modes: rush timer, coin / stunt / photo scoring, the elimination call-outs,
## the time-trial ghost and medals. The host only decides when a round ends and who won.

const Teardown := preload("res://scripts/teardown.gd")
const Modes := preload("res://scripts/modes.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

const RUSH_START := 30.0
## Rush pays for the road actually ahead: the seconds a driver needs at a target pace that keeps rising.
const RUSH_PACE := 23.0        # m/s (83 km/h) for the first gates
const RUSH_PACE_UP := 0.6      # m/s faster with every gate
const RUSH_PACE_MAX := 34.0    # m/s (122 km/h): from about gate 18 only a driver who winches and boosts keeps up


static func rush_bonus(leg_metres: float, gate: int) -> float:
	return clampf(leg_metres / minf(RUSH_PACE_MAX, RUSH_PACE + RUSH_PACE_UP * gate), 3.0, 20.0)
const MEDALS := [["GOLD", 27.0, Color("ffd24a")], ["SILVER", 23.0, Color("d7dde6")], ["BRONZE", 19.0, Color("d8904c")]]   # name, lap speed m/s

var world: Node3D
var clock := 0.0               # seconds since GO
var score := 0
var time_left := 0.0
var retired := false           # this driver's round is over (rush out of time)
var shots: Dictionary = {}     # photo spot ids captured this round
var _sent := -1
var _send_cd := 0.0
var _style_base := 0
var _last_gate := 0
var _last_tick := 99
var _out_seen: Dictionary = {}
# ghost: flat [t, pos, quat] samples of the current lap and of the best one
var _rec: Array = []
var _best: Array = []
var _best_time := INF
var _rec_cd := 0.0
var _lap_t0 := 0.0
var _lap_no := 0
var _ghost: Node3D
var lap_length := 0.0


func setup(w: Node3D) -> void:
	world = w
	for k in world.K:
		var sp: PackedVector2Array = world._spline[k]
		for i in sp.size() - 1:
			lap_length += sp[i].distance_to(sp[i + 1])
	Profile.photo_taken.connect(_on_photo)


func begin() -> void:
	clock = 0.0
	score = 0
	_sent = -1
	_last_gate = 0
	_last_tick = 99
	retired = false
	shots.clear()
	_out_seen.clear()
	time_left = RUSH_START
	var mode := str(Net.race["mode"])
	var secs := float(Modes.get_mode(mode)["secs"])
	if secs > 0.0:
		time_left = secs
	if world._style != null:
		world._style.finish()      # a combo from before the round does not count towards it
	_style_base = world._style.session if world._style != null else 0
	_clear_ghost()
	_rec = []
	_lap_t0 = 0.0
	_lap_no = 0
	if mode == "trial":
		_load_ghost()


func medal_time(i: int) -> float:
	return lap_length / float(MEDALS[i][1])


func medal_for(t: float) -> Array:
	for i in MEDALS.size():
		if t <= medal_time(i):
			return MEDALS[i]
	return []


## Called every frame while the round runs. Returns the text for the top-of-screen panel.
func tick(delta: float, car: Node3D) -> String:
	clock += delta
	var mode := str(Net.race["mode"])
	var secs := float(Modes.get_mode(mode)["secs"])
	var my := Net.my_id()
	var progress := int(Net.race["progress"].get(my, 0))
	var head := str(Modes.get_mode(mode)["name"]).to_upper()
	match mode:
		"rush":
			if progress > _last_gate:
				_last_gate = progress
				var bonus := rush_bonus(world.leg_length(progress), progress)
				time_left += bonus
				world._feed.push("+%.1f s   gate %d" % [bonus, progress], UiTheme.GOOD)
				world._play("checkpoint")
			if not retired:
				time_left -= delta
				score = progress
				if time_left <= 0.0:
					time_left = 0.0
					retired = true
					car.locked = true
					Net.report_score(score, true)
					Profile.add_cash(20 * score, true)
					Profile.add_xp(10 * score, true)
					Profile.stat_max("rush_gates", float(score))
					world._show_msg("TIME!\n%d gates" % score, 4.0)
			_countdown_beeps(time_left)
			return "%s   %.1f s\nGates  %d" % [head, time_left, score]
		"coins", "stunt", "photo":
			time_left = maxf(0.0, secs - clock)
			if mode == "stunt" and world._style != null:
				if time_left <= 0.3:
					world._style.finish()
				score = world._style.live() - _style_base
			elif mode == "photo":
				score = shots.size()
			_report(delta)
			_countdown_beeps(time_left)
			var unit := {"coins": "Coins", "stunt": "Style", "photo": "Vistas"}[mode] as String
			var extra := " / %d" % world.vistas.spots.size() if mode == "photo" else ""
			return "%s   %s\n%s  %d%s%s" % [head, world._fmt_time(time_left).get_slice(".", 0), unit, score, extra, _leader_line()]
		"elim":
			var out: Dictionary = Net.race.get("out", {})
			for id in out.keys():
				if not _out_seen.has(id):
					_out_seen[id] = true
					world._feed.push("ELIMINATED   %s" % Net.players.get(id, "?"), Color(1.0, 0.35, 0.4))
					world._play("tick")
					if int(id) == my:
						car.locked = true
						world._show_msg("ELIMINATED", 3.5)
			var left := Net.players.size() - out.size()
			var warn := ""
			if not out.has(my):
				var order: Array = world._rank_list().filter(func(i): return not out.has(i))
				if order.size() > 1 and order.back() == my:
					warn = "\nYOU ARE LAST"
			return "%s   %d left%s" % [head, left, warn]
		"trial":
			_run_ghost(delta, car, progress)
			var lt := clock - _lap_t0
			var goal := ""
			for i in range(MEDALS.size()):
				if lt <= medal_time(i):
					goal = "\n%s pace  %s" % [MEDALS[i][0], world._fmt_time(medal_time(i))]
					break
			return "%s   lap %s%s" % [head, world._fmt_time(lt), goal]
	return ""


func _countdown_beeps(left: float) -> void:
	var s := int(ceil(left))
	if s <= 10 and s > 0 and s != _last_tick:
		_last_tick = s
		world._play("tick", -4.0)


func on_coin(chain: int) -> void:
	if str(Net.race["mode"]) == "coins" and Net.race["state"] == "racing":
		score += 1 + (1 if chain >= 6 else 0) + (1 if chain >= 14 else 0)


func _on_photo(spot_id: String) -> void:
	if str(Net.race["mode"]) != "photo" or Net.race["state"] != "racing" or shots.has(spot_id):
		return
	shots[spot_id] = true
	score = shots.size()
	Net.report_score(score, score >= world.vistas.spots.size())


func _report(delta: float) -> void:
	_send_cd -= delta
	if score != _sent and _send_cd <= 0.0:
		_send_cd = 0.4
		_sent = score
		Net.report_score(score)


## Flush the last points when the clock is about to run out.
func final_report() -> void:
	if str(Net.race["mode"]) in ["coins", "stunt", "photo"] and time_left < 0.6 and score != _sent:
		_sent = score
		Net.report_score(score)


func _leader_line() -> String:
	if Net.players.size() < 2:
		return ""
	var best := 0
	var top := 0
	for id in (Net.race.get("score", {}) as Dictionary).keys():
		if int(Net.race["score"][id]) > top:
			top = int(Net.race["score"][id])
			best = int(id)
	return "" if best == 0 or best == Net.my_id() else "\nLeader  %s  %d" % [Net.players.get(best, "?"), top]


# ------------------------------------------------------------------ time-trial ghost
func _ghost_path() -> String:
	return "user://ghost_m%ds%d.dat" % [Net.map_idx, Net.world_seed]


func _load_ghost() -> void:
	_best = []
	_best_time = INF
	var f := FileAccess.open(_ghost_path(), FileAccess.READ)
	if f == null:
		return
	var d: Variant = f.get_var()
	if d is Dictionary and d.has("t") and d.has("samples"):
		_best_time = float(d["t"])
		_best = d["samples"]


func _clear_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		Teardown.release(_ghost)
		_ghost.queue_free()
	_ghost = null


func _run_ghost(delta: float, car: Node3D, progress: int) -> void:
	var lap: int = progress / int(world.K)
	var lt := clock - _lap_t0
	if lap > _lap_no:
		_lap_no = lap
		var mine := lt
		var medal := medal_for(mine)
		if not medal.is_empty():
			world._feed.push("%s MEDAL   %s" % [medal[0], world._fmt_time(mine)], medal[2])
			Profile.add_cash({"GOLD": 250, "SILVER": 150, "BRONZE": 80}[medal[0]], true)
		if mine < _best_time and _rec.size() > 10:
			_best_time = mine
			_best = _rec.duplicate()
			var f := FileAccess.open(_ghost_path(), FileAccess.WRITE)
			if f != null:
				f.store_var({"t": _best_time, "samples": _best})
			world._feed.push("New ghost saved", Color(0.5, 0.85, 1.0))
		_rec = []
		_lap_t0 = clock
		lt = 0.0
	_rec_cd -= delta
	if _rec_cd <= 0.0:
		_rec_cd = 0.1
		_rec.append([lt, car.global_position, car.global_transform.basis.get_rotation_quaternion()])
	if _best.size() < 2:
		return
	if _ghost == null or not is_instance_valid(_ghost):
		_make_ghost(car)
	_ghost.visible = lt <= float(_best.back()[0]) + 1.0
	var i := clampi(_best.bsearch_custom([lt], func(a, b): return float(a[0]) < float(b[0])), 1, _best.size() - 1)
	var a: Array = _best[i - 1]
	var b: Array = _best[i]
	var k := clampf((lt - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0.0, 1.0)
	_ghost.global_transform = Transform3D(Basis((a[2] as Quaternion).slerp(b[2], k)), (a[1] as Vector3).lerp(b[1], k))


## A see-through copy of the player's truck: holographic, no collision.
func _make_ghost(car: Node3D) -> void:
	var root := Node3D.new()
	var model := TruckDefs.build_preview(car.def, TruckDefs.COLORS[car.color_idx], car.look)
	model.position.y = -float(car.def["wr"])
	root.add_child(model)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.85, 1.0, 0.28)
	m.emission_enabled = true
	m.emission = Color(0.2, 0.7, 1.0)
	m.emission_energy_multiplier = 0.9
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var stack: Array = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).material_override = m
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.append_array(n.get_children())
	world.add_child(root)
	_ghost = root


func hide_ghost() -> void:
	_clear_ghost()


# ------------------------------------------------------------------ results card
func results_text() -> String:
	var mode := str(Net.race["mode"])
	var m := Modes.get_mode(mode)
	var t := "[font_size=26][b]%s  -  RESULTS[/b][/font_size]\n\n" % str(m["name"]).to_upper()
	var sc: Dictionary = Net.race.get("score", {})
	var ids: Array = Net.players.keys()
	ids.sort_custom(func(a, b): return int(sc.get(a, 0)) > int(sc.get(b, 0)))
	var i := 1
	for id in ids:
		var me := "  [color=#ffb347]< you[/color]" if id == Net.my_id() else ""
		var val := int(sc.get(id, 0))
		if id == Net.my_id():
			val = maxi(val, score)
		t += "[font_size=20][b]%d[/b]   [color=#%s]*[/color]  %s   %d %s%s[/font_size]\n" % [i, Net.color_of(id).to_html(false), Net.bb(str(Net.players.get(id, "?"))), val, {"rush": "gates", "coins": "coins", "stunt": "points", "photo": "vistas"}.get(mode, ""), me]
		i += 1
	var key := "%s_%d" % [mode, Net.map_idx]
	var prev := Profile.stat(key)
	if float(score) > prev:
		t += "\n[color=#ffd24a]NEW PERSONAL BEST[/color]"
		Profile.stat_max(key, float(score))
	elif prev > 0:
		t += "\n[color=#8d99a8]Personal best on this map: %d[/color]" % int(prev)
	var cash := 40 + score * int({"rush": 15, "coins": 3, "stunt": 0, "photo": 60}.get(mode, 0)) + (score / 20 if mode == "stunt" else 0)
	Profile.add_cash(cash, true)
	Profile.add_xp(40 + cash / 3, true)
	t += "\n[color=#7fe28a]Earned:  $%d[/color]" % cash
	t += "\n\n[color=#8d99a8]Host: ENTER to play again    ESC to change mode[/color]"
	return t
