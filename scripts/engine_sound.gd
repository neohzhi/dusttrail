extends Node
## Synthesised engine + driving sounds through an AudioStreamGenerator. One per truck.
## Layers: lumpy 4-stroke engine, boost turbo whine, exhaust pops on lift-off, tyre squeal when sliding,
## surface-dependent rolling noise (gravel / sand / snow / mud / hard ground) and wind rush.

const MIX := 22050.0

var rpm := 0.2
var throttle := 0.0
var speed := 0.0
var slip := 0.0            # sideways speed in m/s
var surface := 0           # surface id (see maps.gd)
var boosting := false
var airborne := false

var _player: Node
var _pb: AudioStreamGeneratorPlayback
var _p1 := 0.0
var _p2 := 0.0
var _p3 := 0.0
var _lump := 0.0
var _lp := 0.0
var _nlp := 0.0
var _road := 0.0
var _road2 := 0.0
var _wind := 0.0
var _turbo_ph := 0.0
var _turbo := 0.0
var _sq_ph := 0.0
var _sq_lfo := 0.0
var _sq_env := 0.0
var _pop_t := 99999.0
var _pop_env := 0.0
var _prev_thr := 0.0
var _rng := RandomNumberGenerator.new()


func setup(positional: bool, parent: Node3D) -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX
	gen.buffer_length = 0.12
	if positional:
		var p := AudioStreamPlayer3D.new()
		p.max_distance = 90.0
		p.unit_size = 9.0
		_player = p
	else:
		_player = AudioStreamPlayer.new()
	_player.stream = gen
	parent.add_child(_player)
	_player.play()
	_pb = _player.get_stream_playback()
	_rng.randomize()


## (road-noise level, road-noise brightness 0..1) for a surface id.
static func surface_noise(id: int) -> Vector2:
	match id:
		1: return Vector2(0.30, 0.08)     # mud: soft, wet
		2: return Vector2(0.12, 0.35)     # ice: faint hiss
		3: return Vector2(0.22, 0.18)     # sand
		4: return Vector2(0.28, 0.18)     # rock
		5: return Vector2(0.20, 0.09)     # snow: muffled
		6: return Vector2(0.34, 0.16)     # gravel: a low rumble, not a hiss
		7: return Vector2(0.28, 0.18)     # hardpack
		8: return Vector2(0.28, 0.13)     # dirt
	return Vector2(0.22, 0.10)             # grass


func _process(delta: float) -> void:
	# another truck out of earshot: do not synthesise 22,000 samples a second that nobody hears
	if _player is AudioStreamPlayer3D:
		var cam := get_viewport().get_camera_3d()
		var near: bool = cam != null and cam.global_position.distance_to((_player as Node3D).global_position) < 95.0
		if near != _player.playing:
			if near:
				_player.play()
				_pb = _player.get_stream_playback()
			else:
				_player.stop()
				_pb = null
	if _pb == null:
		return
	var avail := _pb.get_frames_available()
	if avail <= 0:
		return
	var vol_eng := float(Settings.v("engine"))
	# throttle lift-off while revving => exhaust pop
	if _prev_thr > 0.6 and throttle < 0.25 and rpm > 0.5:
		_pop_t = 0.0
		_pop_env = 1.0
	_prev_thr = throttle
	var f0 := 24.0 + 96.0 * rpm
	var vol := (0.2 + 0.6 * throttle) * vol_eng * 0.5
	var sn := surface_noise(surface)
	var sp := clampf(speed / 28.0, 0.0, 1.0)
	var road_lvl := (0.008 + 0.07 * sp) * sn.x * vol_eng * float(Settings.v("road")) * 2.0 * (0.15 if airborne else 1.0)
	var road_cut := 0.03 + 0.25 * sn.y
	var wind_lvl := pow(clampf(speed / 40.0, 0.0, 1.0), 2.0) * 0.2 * vol_eng
	var sq_target := clampf((slip - 3.5) / 7.0, 0.0, 1.0) * clampf(speed / 10.0, 0.0, 1.0)
	if surface == 1 or surface == 3 or surface == 5:
		sq_target *= 0.25
	if airborne:
		sq_target = 0.0
	var turbo_lvl := (0.12 if boosting else 0.0)
	var tw := 520.0 + 900.0 * rpm
	for i in avail:
		# engine: fundamental + octave + saw, with a firing-order "lump" that is strongest at idle
		_p1 = fmod(_p1 + f0 / MIX, 1.0)
		_p2 = fmod(_p2 + f0 * 2.01 / MIX, 1.0)
		_p3 = fmod(_p3 + f0 * 0.5 / MIX, 1.0)
		_lump = 0.65 + 0.35 * sin(TAU * _p3) * (1.0 - rpm * 0.7)
		var s := sin(TAU * _p1) * 0.55 + sin(TAU * _p2) * 0.26 + (_p1 * 2.0 - 1.0) * 0.2
		s *= _lump
		var n := _rng.randf_range(-1.0, 1.0)
		s += n * 0.05 * (0.4 + throttle)
		_lp += (s - _lp) * 0.3
		var o := _lp * vol
		# road / wind
		_nlp += (n - _nlp) * road_cut
		_road2 += (_nlp - _road2) * 0.5
		o += _road2 * road_lvl * 2.2
		_wind += (n - _wind) * 0.035
		o += _wind * wind_lvl * 3.0
		# turbo whine
		if turbo_lvl > 0.0 or _turbo > 0.001:
			_turbo += ((turbo_lvl) - _turbo) * 0.0006
			_turbo_ph = fmod(_turbo_ph + tw / MIX, 1.0)
			o += sin(TAU * _turbo_ph) * _turbo * vol_eng
		# tyre squeal: wobbling high tone + noise
		_sq_env += (sq_target - _sq_env) * 0.0016
		if _sq_env > 0.01:
			_sq_lfo += 7.0 / MIX
			_sq_ph = fmod(_sq_ph + (860.0 + 380.0 * sin(TAU * _sq_lfo) + 700.0 * sp) / MIX, 1.0)
			o += (sin(TAU * _sq_ph) * 0.6 + n * 0.5) * _sq_env * 0.12 * vol_eng
		# exhaust pop
		if _pop_env > 0.002:
			_pop_t += 1.0
			_pop_env = exp(-_pop_t / MIX * 38.0)
			o += (n * 0.8 + sin(TAU * 95.0 * _pop_t / MIX) * 0.5) * _pop_env * 0.35 * vol_eng
		_pb.push_frame(Vector2(o, o))


func _exit_tree() -> void:
	# release the generator playback explicitly so nothing is left alive at shutdown
	_pb = null
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_player.stream = null
