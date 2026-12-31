extends Control
## Style combos: drifting, big air, flips, splashes, coins, nitro pads and slipstreaming build a combo that
## is banked (cash + XP) when you stop for a moment, and lost if you crash. HUD widget + scoring in one.

const UiTheme := preload("res://scripts/ui_theme.gd")

signal banked(points: int)
signal lost

var world: Node
var total := 0.0
var mult := 1.0
var timer := 0.0
var session := 0
var _kinds: Dictionary = {}
var _popups: Array = []              # {text, t, color}
var _bank_text := ""
var _bank_t := 0.0
var _lost_t := 0.0
var _pulse := 0.0
var _drift_on := false
var _water_on := false
var _speed_on := false
var _prev_v := Vector3.ZERO
var _km_t := 0.0
var _topspeed_t := 0.0
var _chain_label_t := 0.0

const WINDOW := 2.6          # seconds without a new scoring event before the combo banks


func _init() -> void:
	custom_minimum_size = Vector2(300, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(w: Node) -> void:
	world = w


## Add points of a kind to the running combo. Distinct kinds raise the multiplier.
func add(kind: String, pts: float, label: String = "") -> void:
	if pts <= 0.0:
		return
	if not _kinds.has(kind):
		_kinds[kind] = 0
		mult = clampf(1.0 + 0.4 * float(_kinds.size() - 1), 1.0, 6.0)
	_kinds[kind] = int(_kinds[kind]) + 1
	total += pts
	timer = WINDOW
	_pulse = 1.0
	if label != "":
		_popup(label, kind)


func _popup(text: String, kind: String) -> void:
	for p in _popups:
		if str((p as Dictionary)["kind"]) == kind:
			(p as Dictionary)["t"] = 0.0
			(p as Dictionary)["text"] = text
			return
	var col := Color(1.0, 0.82, 0.3)
	match kind:
		"drift": col = Color(1.0, 0.55, 0.25)
		"air", "flip": col = Color(0.5, 0.8, 1.0)
		"splash": col = Color(0.45, 0.9, 1.0)
		"coin": col = Color(1.0, 0.85, 0.2)
		"pad", "boost": col = Color(0.4, 1.0, 0.9)
		"draft": col = Color(0.85, 0.7, 1.0)
	_popups.append({"text": text, "t": 0.0, "color": col, "kind": kind})
	while _popups.size() > 5:
		_popups.remove_at(0)


func _bank() -> void:
	var pts := int(round(total * mult))
	if pts >= 20:
		var cash := maxi(1, pts / 14)
		var xp := maxi(1, pts / 30)
		Profile.add_cash(cash, true)
		Profile.add_xp(xp, true)
		Profile.stat_max("combo_max", float(pts))
		session += pts
		_bank_text = "COMBO BANKED   +%d   ($%d  +%d XP)" % [pts, cash, xp]
		_bank_t = 3.2
		banked.emit(pts)
	_reset()


## Everything earned so far, including the combo still running.
func live() -> int:
	return session + (int(round(total * mult)) if total > 0.0 else 0)


## Time is up: whatever combo is running counts.
func finish() -> void:
	if total > 0.0:
		_bank()


func _reset() -> void:
	total = 0.0
	mult = 1.0
	timer = 0.0
	_kinds.clear()


func lose() -> void:
	if total >= 60.0:
		_lost_t = 2.0
		lost.emit()
	_reset()


## Called by the world when the truck lands after a real jump.
func on_landed(secs: float, spin: float) -> void:
	var flips := int(spin / 5.4)
	Profile.stat_add("air_s", secs)
	var pts := 55.0 * secs
	if secs >= 1.6:
		add("air", pts, "BIG AIR  %.1fs" % secs)
	else:
		add("air", pts, "AIR  %.1fs" % secs)
	if flips > 0:
		Profile.stat_add("flips", float(flips))
		add("flip", 240.0 * flips, "FLIP x%d" % flips if flips > 1 else "FLIP!")


func on_coin(chain: int) -> void:
	add("coin", 8.0 + 2.0 * minf(float(chain), 10.0), "COINS x%d" % chain if chain > 1 else "COIN")


func on_pad() -> void:
	add("pad", 60.0, "NITRO PAD")


func _physics_process(delta: float) -> void:
	if world == null or not Net.in_game:
		return
	var car: Node = world._local_car
	if car == null or not is_instance_valid(car):
		return
	var rb := car as RigidBody3D
	var v := rb.linear_velocity
	var speed := v.length()
	var kmh := speed * 3.6
	var up_y: float = rb.global_transform.basis.y.y
	var slip := absf(rb.global_transform.basis.x.dot(v))
	var air: float = float(car._air_t)
	var grounded := air < 0.12
	# lifetime stats
	_km_t += delta
	Profile.stat_add("km", speed * delta / 1000.0)
	_topspeed_t -= delta
	if _topspeed_t <= 0.0:
		_topspeed_t = 0.5
		Profile.stat_max("top_kmh", kmh)
	# crash: a big sudden loss of speed ends the combo
	var dv := (v - _prev_v).length()
	_prev_v = v
	if dv > 9.5 and total > 0.0:
		lose()
	if up_y < 0.05 and total > 0.0 and air < 0.2:
		lose()
	# drifting
	var drifting: bool = grounded and speed > 9.0 and slip > 3.2 and up_y > 0.6 and not bool(car.locked)
	if drifting:
		var k := clampf(slip / 5.0, 0.6, 2.2) * clampf(speed / 18.0, 0.5, 1.6)
		add("drift", 30.0 * k * delta, "DRIFT" if not _drift_on else "DRIFT  x%.1f" % k)
		Profile.stat_add("drift_m", speed * delta)
	_drift_on = drifting
	# splashing through water
	var wl: float = world.water_level
	var in_water: bool = rb.global_position.y < wl + 0.35 and speed > 8.0
	if in_water:
		add("splash", 16.0 * delta, "SPLASH")
	# speed / boost / slipstream
	if kmh > 100.0 and grounded:
		add("speed", 9.0 * delta, "SPEED" if not _speed_on else "")
	_speed_on = kmh > 100.0
	if car.boosting:
		add("boost", 10.0 * delta, "NITRO")
	if float(car.draft) > 0.2:
		add("draft", 24.0 * float(car.draft) * delta, "SLIPSTREAM")
	# bank when nothing new has happened for a while
	if total > 0.0:
		timer -= delta
		if timer <= 0.0:
			_bank()


func _process(delta: float) -> void:
	_pulse = maxf(0.0, _pulse - delta * 4.0)
	_bank_t = maxf(0.0, _bank_t - delta)
	_lost_t = maxf(0.0, _lost_t - delta)
	for p in _popups:
		(p as Dictionary)["t"] = float((p as Dictionary)["t"]) + delta
	_popups = _popups.filter(func(p): return float((p as Dictionary)["t"]) < 1.6)
	visible = total > 0.0 or _bank_t > 0.0 or _lost_t > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	var f := ThemeDB.fallback_font
	if total > 0.0:
		var pts := int(round(total * mult))
		draw_style_box(UiTheme.hud_panel(0.74), Rect2(Vector2.ZERO, Vector2(300, 92)))
		draw_string(f, Vector2(18, 24), "STYLE", HORIZONTAL_ALIGNMENT_LEFT, 120, 13, UiTheme.MUTED)
		var sz := 44 + int(_pulse * 8.0)
		draw_string(f, Vector2(18, 66), str(pts), HORIZONTAL_ALIGNMENT_LEFT, 200, sz, Color(1, 0.86, 0.35).lerp(Color.WHITE, _pulse * 0.5))
		draw_string(f, Vector2(214, 64), "x%.1f" % mult, HORIZONTAL_ALIGNMENT_LEFT, 80, 30, UiTheme.ACCENT)
		var frac := clampf(timer / WINDOW, 0.0, 1.0)
		draw_rect(Rect2(18, 78, 264, 5), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(18, 78, 264 * frac, 5), Color(1.0, 0.72, 0.2) if frac > 0.3 else Color(1.0, 0.4, 0.3))
		var y := 116.0
		for i in range(_popups.size() - 1, -1, -1):
			var p: Dictionary = _popups[i]
			var a := 1.0 - clampf((float(p["t"]) - 1.1) / 0.5, 0.0, 1.0)
			var c: Color = p["color"]
			draw_string(f, Vector2(20, y), str(p["text"]), HORIZONTAL_ALIGNMENT_LEFT, 280, 17, Color(c.r, c.g, c.b, a))
			y += 22.0
	if _bank_t > 0.0:
		var a2 := clampf(_bank_t / 0.6, 0.0, 1.0)
		draw_string(f, Vector2(20, 20 if total <= 0.0 else 190), _bank_text, HORIZONTAL_ALIGNMENT_LEFT, 420, 18, Color(0.45, 1.0, 0.6, a2))
	if _lost_t > 0.0:
		# sits on the "STYLE" caption line, right of it, so it never covers the score
		var la := clampf(_lost_t / 0.6, 0.0, 1.0)
		draw_string(f, Vector2(120 if total > 0.0 else 20, 24 if total > 0.0 else 20), "COMBO LOST", HORIZONTAL_ALIGNMENT_RIGHT if total > 0.0 else HORIZONTAL_ALIGNMENT_LEFT, 162 if total > 0.0 else 300, 20, Color(1.0, 0.4, 0.35, la))
