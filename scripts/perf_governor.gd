extends Node
## Adaptive performance: if the frame rate stays clearly below target, lower the cheapest-to-lose detail step by step
## (grass, shadow range, weather, then effects/shadows). When the game has been smooth for a long time it tries to step back up,
## and if that immediately hurts it steps down again and stays there for a while (no flapping).

signal level_changed(level: int, went_down: bool)

const WARMUP := 10.0       # ignore the load phase
const WINDOW := 2.0        # seconds per measurement window
const DOWN_AFTER := 4.0    # seconds of bad windows before stepping down
const UP_AFTER := 30.0     # seconds of smooth running before trying to step up
const LOCK_SECS := 120.0   # after a failed step-up, stay down this long

var level := 0
var _age := 0.0
var _win_t := 0.0
var _win_n := 0
var _bad := 0.0
var _good := 0.0
var _lock := 0.0
var _just_up_t := 0.0


func _process(delta: float) -> void:
	if not bool(Settings.v("adaptive")):
		if level != 0:
			_set_level(0, false)
		return
	_age += delta
	if _lock > 0.0:
		_lock -= delta
	if _just_up_t > 0.0:
		_just_up_t -= delta
	if delta > 0.4 or Net.ui_open:
		return          # hitches / paused menus must not trigger a downgrade
	_win_t += delta
	_win_n += 1
	if _win_t >= WINDOW:
		var fps := float(_win_n) / _win_t
		_win_t = 0.0
		_win_n = 0
		if _age > WARMUP:
			evaluate(fps, WINDOW, _target_fps())


func _target_fps() -> float:
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz < 30.0:
		hz = 60.0
	return minf(hz, 75.0)


## One measurement window. Public so it can be unit-tested with synthetic frame rates.
func evaluate(fps: float, secs: float, target: float) -> void:
	var low := target * 0.85
	if fps < low:
		_bad += secs
		_good = 0.0
		if _just_up_t > 0.0 and level > 0:
			# the step up we just tried did not hold: go back down and don't try again for a while
			_lock = LOCK_SECS
			_bad = 0.0
			_set_level(level + 1 if level < 3 else level, true)
			return
		if _bad >= DOWN_AFTER and level < 3:
			_bad = 0.0
			_set_level(level + 1, true)
	else:
		_bad = 0.0
		if fps >= target * 0.95 and level > 0 and _lock <= 0.0:
			_good += secs
			if _good >= UP_AFTER:
				_good = 0.0
				_just_up_t = 8.0
				_set_level(level - 1, false)
		else:
			_good = maxf(0.0, _good - secs * 0.5)


func _set_level(n: int, went_down: bool) -> void:
	level = clampi(n, 0, 3)
	Settings.gov_level = level
	Settings.changed.emit()
	level_changed.emit(level, went_down)
