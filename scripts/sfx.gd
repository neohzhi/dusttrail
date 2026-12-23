extends RefCounted
## Procedurally generated one-shot sounds (no audio files needed).

static var _horn: AudioStreamWAV
static var _thud: AudioStreamWAV


static func _wav(samples: PackedFloat32Array, rate: int = 22050) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


static func horn() -> AudioStreamWAV:
	if _horn == null:
		var n := int(22050 * 0.55)
		var s := PackedFloat32Array()
		s.resize(n)
		for i in n:
			var t := float(i) / 22050.0
			var env := minf(1.0, t / 0.015) * (1.0 - smoothstep(0.42, 0.55, t))
			var a := sin(TAU * 392.0 * t) + 0.35 * sin(TAU * 784.0 * t) + 0.2 * sin(TAU * 1176.0 * t)
			var b := sin(TAU * 494.0 * t) + 0.35 * sin(TAU * 988.0 * t)
			var sq := signf(sin(TAU * 392.0 * t)) * 0.18 + signf(sin(TAU * 494.0 * t)) * 0.18
			s[i] = (a * 0.28 + b * 0.28 + sq) * env * 0.5
		_horn = _wav(s)
	return _horn


static func thud() -> AudioStreamWAV:
	if _thud == null:
		var n := int(22050 * 0.4)
		var s := PackedFloat32Array()
		s.resize(n)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var lp := 0.0
		for i in n:
			var t := float(i) / 22050.0
			var env := exp(-t * 11.0)
			lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.18
			s[i] = (sin(TAU * (70.0 - 40.0 * t) * t) * 0.8 + lp * 0.7) * env
		_thud = _wav(s)
	return _thud


# ------------------------------------------------------------------ event sounds (all synthesised, cached)
static var _cache: Dictionary = {}


static func _tone_buf(n: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(n)
	return b


## Pre-build every event sound once (called when the world loads) so nothing hitches on first use.
static func warm() -> void:
	for k in ["tick", "go", "checkpoint", "beacon", "finish", "hook", "splash", "lap", "warn", "boost", "flip", "coin", "click", "hover", "upgrade", "xray"]:
		get_sound(k)


static func get_sound(key: String) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var w: AudioStreamWAV
	match key:
		"tick": w = _wav(_notes([[880.0, 0.0, 0.11]], 0.11, 0.6))
		"go": w = _wav(_notes([[1320.0, 0.0, 0.42], [1980.0, 0.0, 0.42]], 0.42, 0.55))
		"checkpoint": w = _wav(_notes([[1046.5, 0.0, 0.14], [1568.0, 0.07, 0.26]], 0.33, 0.5))
		"lap": w = _wav(_notes([[784.0, 0.0, 0.14], [1046.5, 0.1, 0.14], [1318.5, 0.2, 0.3]], 0.52, 0.5))
		"beacon": w = _wav(_notes([[523.3, 0.0, 0.3], [659.3, 0.09, 0.3], [784.0, 0.18, 0.3], [1046.5, 0.27, 0.45]], 0.75, 0.45))
		"finish": w = _wav(_notes([[523.3, 0.0, 0.22], [659.3, 0.16, 0.22], [784.0, 0.32, 0.22], [1046.5, 0.5, 0.7], [1318.5, 0.5, 0.7]], 1.2, 0.4))
		"warn": w = _wav(_notes([[330.0, 0.0, 0.16], [262.0, 0.14, 0.24]], 0.4, 0.5))
		"boost": w = _wav(_whoosh())
		"flip": w = _wav(_notes([[659.3, 0.0, 0.12], [880.0, 0.07, 0.12], [1174.7, 0.14, 0.12], [1568.0, 0.21, 0.4]], 0.6, 0.45))
		"coin": w = _wav(_notes([[1318.5, 0.0, 0.09], [1975.5, 0.05, 0.2]], 0.26, 0.5))
		"upgrade": w = _wav(_notes([[392.0, 0.0, 0.18], [523.3, 0.08, 0.18], [659.3, 0.16, 0.18], [784.0, 0.24, 0.2], [1046.5, 0.32, 0.5], [1568.0, 0.36, 0.7], [2093.0, 0.42, 0.7]], 1.15, 0.42))
		"xray": w = _wav(_whoosh())
		"click": w = _wav(_notes([[660.0, 0.0, 0.06]], 0.07, 0.45))
		"hover": w = _wav(_notes([[990.0, 0.0, 0.04]], 0.05, 0.22))
		"hook": w = _wav(_clack())
		"splash": w = _wav(_splash())
		_: w = _wav(_tone_buf(10))
	_cache[key] = w
	return w


## Bell-like notes: [freq, start_s, length_s]. Slight detune + harmonics, soft attack, exponential decay.
static func _notes(notes: Array, total: float, gain: float) -> PackedFloat32Array:
	var rate := 22050
	var n := int(rate * total)
	var s := _tone_buf(n)
	for nt in notes:
		var f: float = nt[0]
		var t0: float = nt[1]
		var dur: float = nt[2]
		var i0 := int(t0 * rate)
		var cnt := mini(int(dur * rate), n - i0)
		for i in cnt:
			var t := float(i) / rate
			var env := minf(1.0, t / 0.006) * exp(-t * (3.2 / maxf(dur, 0.05)) * 1.6)
			var v := sin(TAU * f * t) + 0.32 * sin(TAU * f * 2.0 * t) + 0.12 * sin(TAU * f * 3.01 * t)
			s[i0 + i] += v * env * gain * 0.5
	for i in n:
		s[i] = clampf(s[i], -0.95, 0.95)
	return s


static func _clack() -> PackedFloat32Array:
	var rate := 22050
	var n := int(rate * 0.16)
	var s := _tone_buf(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 38.0)
		s[i] = (rng.randf_range(-1.0, 1.0) * 0.5 + sin(TAU * 1900.0 * t) * 0.35 + sin(TAU * 740.0 * t) * 0.4) * env * 0.7
	return s


static func _splash() -> PackedFloat32Array:
	var rate := 22050
	var n := int(rate * 0.55)
	var s := _tone_buf(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var env := minf(1.0, t / 0.02) * exp(-t * 6.0)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * (0.55 - 0.4 * minf(t * 2.0, 1.0))
		s[i] = lp * env * 0.9
	return s


static func _whoosh() -> PackedFloat32Array:
	var rate := 22050
	var n := int(rate * 0.7)
	var s := _tone_buf(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var env := minf(1.0, t / 0.05) * exp(-t * 3.2)
		var cut := 0.08 + 0.5 * minf(t * 2.2, 1.0)          # rising filter = "rush"
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cut
		s[i] = (lp * 0.9 + sin(TAU * (180.0 + 520.0 * t) * t) * 0.25) * env * 0.8
	return s
