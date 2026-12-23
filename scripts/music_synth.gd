extends RefCounted
## Procedural, adaptive soundtrack core. No audio files: everything is synthesised.
## Layers (pad, bass, drums, arpeggio, lead) fade in and out with `intensity` (0..1), so the music
## follows the driving. The same object renders live (music.gd) and offline (tools/music_render.gd).

const RATE := 22050.0
const NV := 7                       # polyphony of the pluck / bell / lead voice pool
const CH := {
	"M": [0, 4, 7], "m": [0, 3, 7], "m7": [0, 3, 7, 10], "M7": [0, 4, 7, 11],
	"sus2": [0, 2, 7], "sus4": [0, 5, 7], "d7": [0, 4, 7, 10],
}

## Themes. prog = [root offset from `root` in semitones, chord type] (one chord per bar).
## Patterns are 16 steps (1 = hit). bass: semitone offset from the chord root, -99 = rest.
const THEMES := {
	"menu": {
		"bpm": 92.0, "root": 57, "scale": [0, 3, 5, 7, 10], "swing": 0.06, "seed": 11,
		"prog": [[0, "m7"], [-4, "M7"], [3, "M"], [-2, "d7"]],
		"kick": [1,0,0,0, 0,0,0,0, 1,0,0,1, 0,0,0,0], "snare": [0,0,0,0, 1,0,0,0, 0,0,0,0, 1,0,0,0],
		"hat": [1,0,1,0, 1,0,1,1, 1,0,1,0, 1,0,1,0],
		"bass": [0,-99,-99,-99, -99,-99,12,-99, 0,-99,-99,7, -99,-99,-99,-99],
		"arp": [0,-1,1,-1, 2,-1,1,-1, 3,-1,2,-1, 1,-1,0,-1], "lead": [1,0,0,1, 0,0,1,0, 0,1,0,0, 1,0,0,0],
		"arp_kind": 0, "lead_kind": 2, "delay": 0.75, "density": 0.75, "pad_bright": 0.8,
	},
	"Highlands": {
		"bpm": 112.0, "root": 50, "scale": [0, 2, 4, 7, 9], "swing": 0.0, "seed": 23,
		"prog": [[0, "M"], [7, "M"], [9, "m"], [5, "M"]],
		"kick": [1,0,0,0, 0,0,0,0, 1,0,1,0, 0,0,0,0], "snare": [0,0,0,0, 1,0,0,0, 0,0,0,0, 1,0,0,1],
		"hat": [1,0,1,0, 1,0,1,0, 1,0,1,0, 1,0,1,1],
		"bass": [0,-99,0,-99, 7,-99,0,-99, 0,-99,0,-99, 7,-99,12,-99],
		"arp": [0,1,2,1, 0,1,2,3, 0,1,2,1, 0,1,2,3], "lead": [1,0,1,0, 0,1,0,0, 1,0,0,1, 0,0,1,0],
		"arp_kind": 0, "lead_kind": 3, "delay": 0.75, "density": 0.8, "pad_bright": 1.0,
	},
	"Dunes": {
		"bpm": 100.0, "root": 50, "scale": [0, 1, 4, 5, 7, 8, 10], "swing": 0.0, "seed": 37,
		"prog": [[0, "m"], [1, "M"], [0, "m"], [-2, "M"]],
		"kick": [1,0,0,0, 0,0,1,0, 0,0,1,0, 0,0,0,0], "snare": [0,0,0,0, 1,0,0,0, 0,0,0,0, 1,0,1,0],
		"hat": [1,1,0,1, 1,0,1,0, 1,1,0,1, 1,0,1,1],
		"bass": [0,-99,-99,0, -99,-99,1,-99, 0,-99,-99,0, -99,7,-99,-99],
		"arp": [0,-1,1,2, -1,1,0,-1, 2,-1,1,0, -1,2,1,-1], "lead": [1,0,1,1, 0,0,1,0, 1,0,1,0, 0,1,0,1],
		"arp_kind": 3, "lead_kind": 3, "delay": 0.5, "density": 0.85, "pad_bright": 0.7,
	},
	"Snow Peaks": {
		"bpm": 84.0, "root": 52, "scale": [0, 2, 3, 5, 7, 9, 10], "swing": 0.0, "seed": 41,
		"prog": [[0, "m7"], [-4, "M7"], [3, "M"], [-2, "sus2"]],
		"kick": [1,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0], "snare": [0,0,0,0, 0,0,0,0, 1,0,0,0, 0,0,0,0],
		"hat": [0,0,1,0, 0,0,1,0, 0,0,1,0, 0,0,1,0],
		"bass": [0,-99,-99,-99, -99,-99,-99,-99, 0,-99,-99,-99, 7,-99,-99,-99],
		"arp": [0,-1,2,-1, 1,-1,3,-1, 2,-1,1,-1, 0,-1,2,-1], "lead": [1,0,0,0, 0,0,1,0, 0,0,0,1, 0,0,0,0],
		"arp_kind": 1, "lead_kind": 1, "delay": 1.0, "density": 0.6, "pad_bright": 0.55,
	},
	"Badlands": {
		"bpm": 116.0, "root": 52, "scale": [0, 3, 5, 7, 10], "swing": 0.1, "seed": 53,
		"prog": [[0, "m"], [-4, "M"], [-2, "M"], [0, "m"]],
		"kick": [1,0,0,1, 0,0,1,0, 1,0,0,1, 0,0,1,0], "snare": [0,0,0,0, 1,0,0,0, 0,0,0,0, 1,0,0,0],
		"hat": [0,0,1,0, 0,0,1,0, 0,0,1,0, 0,0,1,1],
		"bass": [0,-99,0,0, -99,0,-99,0, 0,-99,0,0, -99,7,-99,5],
		"arp": [0,-1,-1,2, -1,-1,1,-1, 0,-1,-1,2, -1,3,-1,1], "lead": [1,0,0,1, 0,1,0,0, 1,0,0,1, 0,0,1,0],
		"arp_kind": 3, "lead_kind": 3, "delay": 0.75, "density": 0.8, "pad_bright": 0.75,
	},
}

const STEMS := ["pad", "bass", "drums", "hats", "arp", "lead"]
const PREROLL_BARS := 1
const LOOP_BARS := 4

var theme_name := ""

var _th: Dictionary = {}
var _bpm := 100.0
var _acc := 0.0
var _step := 15
var _bar := 3
var _sps := 5000.0
var _rng := RandomNumberGenerator.new()
var _noise_prev := 0.0

# chord state
var _chord: Array = []
var _lead: Array = []               # 64 steps (4 bars) of midi notes / -1
var _pad_f := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _pad_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _pad_p1 := PackedFloat32Array([0.0, 0.2, 0.4, 0.6])
var _pad_p2 := PackedFloat32Array([0.5, 0.7, 0.9, 0.1])
var _pad_lp_l := 0.0
var _pad_lp_r := 0.0
var _lfo := 0.0

# bass
var _b_inc := 0.0
var _b_ph := 0.0
var _b_env := 0.0
var _b_dec := 0.9997
var _b_lp := 0.0
# drums
var _k_t := 99999.0
var _k_ph := 0.0
var _s_t := 99999.0
var _s_ph := 0.0
var _h_t := 99999.0
var _h_open := false
# voices
var _v_inc := PackedFloat64Array()
var _v_ph := PackedFloat64Array()
var _v_env := PackedFloat32Array()
var _v_dec := PackedFloat32Array()
var _v_amp := PackedFloat32Array()
var _v_kind := PackedInt32Array()
var _v_pan := PackedFloat32Array()
var _v_age := PackedFloat32Array()
var _vnext := 0
# delay (stereo ping-pong)
var _dl_l := PackedFloat32Array()
var _dl_r := PackedFloat32Array()
var _dl2_l := PackedFloat32Array()
var _dl2_r := PackedFloat32Array()
var _dl_i := 0
var _dl_n := 8000


func _init() -> void:
	_v_inc.resize(NV)
	_v_ph.resize(NV)
	_v_env.resize(NV)
	_v_dec.resize(NV)
	_v_amp.resize(NV)
	_v_kind.resize(NV)
	_v_pan.resize(NV)
	_v_age.resize(NV)
	_dl_l.resize(14000)
	_dl_r.resize(14000)
	_dl2_l.resize(14000)
	_dl2_r.resize(14000)
	_rng.seed = 1234


static func has_theme(n: String) -> bool:
	return THEMES.has(n)


static func hz(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


static func wrap_note(n: int, lo: int, hi: int) -> int:
	while n < lo:
		n += 12
	while n > hi:
		n -= 12
	return n


func set_theme(name: String) -> void:
	if not THEMES.has(name):
		name = "menu"
	theme_name = name
	_th = THEMES[name]
	_bpm = float(_th["bpm"])
	_sps = RATE * 60.0 / _bpm / 4.0
	_dl_n = clampi(int(RATE * 60.0 / _bpm * float(_th["delay"])), 2000, 13900)
	_step = 15
	_bar = 3 - PREROLL_BARS
	_acc = 0.0
	_build_lead()


func _chord_for(bar: int) -> Array:
	var pr: Array = _th["prog"]
	var p: Array = pr[bar % pr.size()]
	var rt: int = int(_th["root"]) + int(p[0])
	var tones: Array = CH[str(p[1])]
	var out: Array = []
	for t in tones:
		out.append(rt + int(t))
	return out


## Deterministic 4-bar lead phrase: random walk through the scale, snapping strong beats to chord tones.
func _build_lead() -> void:
	_lead.clear()
	_rng.seed = int(_th["seed"]) * 7919
	var sc: Array = _th["scale"]
	var rhythm: Array = _th["lead"]
	var density: float = float(_th["density"])
	var deg := sc.size()
	var base := int(_th["root"]) + 12
	for bar in 4:
		var chord := _chord_for(bar)
		var pcs: Array = []
		for c in chord:
			pcs.append(int(c) % 12)
		for step in 16:
			var note := -1
			var on := int(rhythm[step]) == 1 and _rng.randf() < density
			if bar == 3 and step >= 12:
				on = on and step == 12
			if on:
				deg += [-2, -1, -1, 0, 1, 1, 2][_rng.randi() % 7]
				deg = clampi(deg, 1, sc.size() * 2 - 1)
				note = base + int(sc[deg % sc.size()]) + 12 * (deg / sc.size())
				if step % 4 == 0:
					var best := note
					var bd := 99
					for d in range(-3, 4):
						if pcs.has(posmod(note + d, 12)) and absi(d) < bd:
							bd = absi(d)
							best = note + d
					note = best
				note = wrap_note(note, 64, 88)
			_lead.append(note)


func _set_chord(bar: int) -> void:
	_chord = _chord_for(bar)
	var n := _chord.size()
	for k in 4:
		var note: int
		if k < n:
			note = wrap_note(int(_chord[k]), 50, 66)
		else:
			note = wrap_note(int(_chord[0]) + 12, 55, 72)
		_pad_t[k] = hz(note)
		if _pad_f[k] == 0.0:
			_pad_f[k] = _pad_t[k]


func _voice(note: int, amp: float, dec_s: float, kind: int, pan: float) -> void:
	var v := _vnext
	_vnext = (_vnext + 1) % NV
	_v_inc[v] = hz(note) / RATE
	_v_ph[v] = 0.0
	_v_env[v] = 1.0
	_v_dec[v] = exp(-1.0 / (RATE * maxf(dec_s, 0.02)))
	_v_amp[v] = amp
	_v_kind[v] = kind
	_v_pan[v] = pan
	_v_age[v] = 0.0


func _trigger() -> void:
	_step = (_step + 1) % 16
	if _step == 0:
		_bar += 1
		_set_chord(_bar)
	var swing: float = float(_th["swing"])
	_sps = RATE * 60.0 / _bpm / 4.0 * (1.0 + swing if _step % 2 == 0 else 1.0 - swing)
	if (_th["kick"] as Array)[_step] == 1:
		_k_t = 0.0
		_k_ph = 0.0
	if (_th["snare"] as Array)[_step] == 1:
		_s_t = 0.0
		_s_ph = 0.0
	if (_th["hat"] as Array)[_step] == 1:
		_h_t = 0.0
		_h_open = (_step % 8 == 6)
	var bn: int = int((_th["bass"] as Array)[_step])
	if bn != -99 and not _chord.is_empty():
		var rn := wrap_note(int(_chord[0]) + bn, 31, 50)
		_b_inc = hz(rn) / RATE
		_b_env = 1.0
		_b_dec = exp(-1.0 / (RATE * (0.28 if _bpm > 105.0 else 0.4)))
	var ai: int = int((_th["arp"] as Array)[_step])
	if ai >= 0 and not _chord.is_empty():
		var ex: Array = []
		for c in _chord:
			ex.append(wrap_note(int(c), 60, 71))
		for c in _chord:
			ex.append(wrap_note(int(c), 60, 71) + 12)
		var kind: int = int(_th["arp_kind"])
		_voice(int(ex[ai % ex.size()]), 0.4 if kind != 1 else 0.36, 0.34 if kind != 1 else 1.1, kind, -0.4 if _step % 8 < 4 else 0.4)
	var li := (_bar % 4) * 16 + _step
	if li < _lead.size() and int(_lead[li]) > 0:
		_voice(int(_lead[li]), 0.85, 0.6, int(_th["lead_kind"]), 0.0)


## How the layers should be mixed for a given intensity (0..1): linear gain per stem, in STEMS order.
static func layer_gains(it: float) -> PackedFloat32Array:
	var g := PackedFloat32Array([
		0.55 + 0.25 * it,
		smoothstep(0.14, 0.30, it),
		smoothstep(0.30, 0.45, it),
		smoothstep(0.22, 0.40, it),
		smoothstep(0.50, 0.66, it),
		smoothstep(0.74, 0.92, it),
	])
	for i in g.size():
		g[i] *= 0.5          # headroom: the full mix of all six stems must stay below 0 dBFS
	return g


static func loop_frames(name: String) -> int:
	var bpm: float = float((THEMES.get(name, THEMES["menu"]) as Dictionary)["bpm"])
	return int(round(RATE * 60.0 / bpm / 4.0 * 16.0 * LOOP_BARS))


## Render one seamless 4-bar loop of the current theme as six separate stems (interleaved stereo float,
## 2 floats per frame, in STEMS order). A short pre-roll makes delay tails wrap around correctly.
func render_loop() -> Array:
	if _th.is_empty():
		set_theme("menu")
	set_theme(theme_name)
	var base_sps := RATE * 60.0 / _bpm / 4.0
	var pre := int(round(base_sps * 16.0 * PREROLL_BARS))
	var n := int(round(base_sps * 16.0 * LOOP_BARS))
	var stems: Array = []
	for k in 6:
		var a := PackedFloat32Array()
		a.resize(n * 2)
		stems.append(a)
	var pad_s: PackedFloat32Array = stems[0]
	var bass_s: PackedFloat32Array = stems[1]
	var drum_s: PackedFloat32Array = stems[2]
	var hat_s: PackedFloat32Array = stems[3]
	var arp_s: PackedFloat32Array = stems[4]
	var lead_s: PackedFloat32Array = stems[5]
	var dly := _dl_n
	var tau := TAU
	var fb := 0.42
	var cut_base := 0.17 * float(_th["pad_bright"]) + 0.05
	for i in (pre + n):
		_acc -= 1.0
		if _acc <= 0.0:
			_acc += _sps
			_trigger()
		var nz := _rng.randf() * 2.0 - 1.0
		var hp := nz - _noise_prev
		_noise_prev = nz

		var kick := 0.0
		if _k_t < 9000.0:
			var kt := _k_t / RATE
			_k_ph += (46.0 + 120.0 * exp(-kt * 38.0)) / RATE
			kick = sin(tau * _k_ph) * exp(-kt * 10.0) * 0.9
			_k_t += 1.0
		var snare := 0.0
		if _s_t < 9000.0:
			var st := _s_t / RATE
			_s_ph += 185.0 / RATE
			snare = (nz * 0.6 + sin(tau * _s_ph) * 0.35) * exp(-st * 17.0) * 0.55
			_s_t += 1.0
		var hat := 0.0
		if _h_t < 6000.0:
			var ht := _h_t / RATE
			hat = (hp * 0.6 + _noise_prev * 0.0) * exp(-ht * (22.0 if _h_open else 75.0)) * 0.26
			_h_t += 1.0
		var duck := 1.0 - 0.3 * exp(-_k_t / RATE * 9.0)

		var pl := 0.0
		var pr := 0.0
		for k in 4:
			_pad_f[k] += (_pad_t[k] - _pad_f[k]) * 0.0006
			var inc := _pad_f[k] / RATE
			_pad_p1[k] += inc * 1.004
			if _pad_p1[k] >= 1.0:
				_pad_p1[k] -= 1.0
			_pad_p2[k] += inc * 0.996
			if _pad_p2[k] >= 1.0:
				_pad_p2[k] -= 1.0
			pl += _pad_p1[k] * 2.0 - 1.0 + (_pad_p2[k] * 2.0 - 1.0) * 0.3
			pr += _pad_p2[k] * 2.0 - 1.0 + (_pad_p1[k] * 2.0 - 1.0) * 0.3
		_lfo += 0.00004
		var cut := cut_base * (1.0 + 0.35 * sin(tau * _lfo * 3.0))
		_pad_lp_l += (pl * 0.1 - _pad_lp_l) * cut
		_pad_lp_r += (pr * 0.1 - _pad_lp_r) * cut

		var bass := 0.0
		if _b_env > 0.001:
			_b_ph += _b_inc
			if _b_ph >= 1.0:
				_b_ph -= 1.0
			var raw := (_b_ph * 2.0 - 1.0) * 0.5 + sin(tau * _b_ph) * 0.8
			_b_lp += (raw - _b_lp) * (0.06 + 0.2 * _b_env)
			bass = _b_lp * _b_env * 0.6 * duck
			_b_env *= _b_dec

		var al := 0.0
		var ar := 0.0
		var ll := 0.0
		var lr := 0.0
		for v in NV:
			var e := _v_env[v]
			if e < 0.0008:
				continue
			var ph := _v_ph[v]
			var s := 0.0
			match _v_kind[v]:
				0:
					s = sin(tau * ph) + 0.5 * sin(tau * ph * 2.0) * e + 0.22 * sin(tau * ph * 3.0) * e * e
				1:
					s = sin(tau * ph) + 0.55 * sin(tau * ph * 2.76) * e + 0.25 * sin(tau * ph * 5.4) * e * e
				2:
					var tri := absf(fmod(ph, 1.0) * 2.0 - 1.0) * 2.0 - 1.0
					s = tri * 0.8 + sin(tau * ph * 2.0) * 0.15
					s *= 1.0 + 0.04 * sin(tau * _v_age[v] * 5.5)
				_:
					var fp := fmod(ph, 1.0)
					s = (fp * 2.0 - 1.0) * 0.5 * (0.35 + 0.65 * e) + sin(tau * ph) * 0.5 + 0.25 * sin(tau * ph * 2.0) * e
			_v_ph[v] = ph + _v_inc[v]
			_v_env[v] = e * _v_dec[v]
			_v_age[v] += 1.0 / RATE
			var amp := _v_amp[v] * minf(1.0, _v_age[v] * 400.0) * e * s * 0.5
			var pan := _v_pan[v]
			var wl := 1.0 - maxf(pan, 0.0) * 0.8
			var wr := 1.0 + minf(pan, 0.0) * 0.8
			if _v_amp[v] >= 0.55:
				ll += amp * wl
				lr += amp * wr
			else:
				al += amp * wl
				ar += amp * wr

		var di := (_dl_i + 14000 - dly) % 14000
		var d1l := _dl_l[di]
		var d1r := _dl_r[di]
		_dl_l[_dl_i] = al * 0.9 + d1r * fb
		_dl_r[_dl_i] = ar * 0.9 + d1l * fb
		var d2l := _dl2_l[di]
		var d2r := _dl2_r[di]
		_dl2_l[_dl_i] = ll * 0.9 + d2r * fb
		_dl2_r[_dl_i] = lr * 0.9 + d2l * fb
		_dl_i = (_dl_i + 1) % 14000

		if i >= pre:
			var o := (i - pre) * 2
			pad_s[o] = _sat(_pad_lp_l * duck * 1.9)
			pad_s[o + 1] = _sat(_pad_lp_r * duck * 1.9)
			bass_s[o] = _sat(bass)
			bass_s[o + 1] = bass_s[o]
			drum_s[o] = _sat(kick + snare)
			drum_s[o + 1] = drum_s[o]
			hat_s[o] = _sat(hat)
			hat_s[o + 1] = hat_s[o]
			arp_s[o] = _sat(al + d1l * 0.6)
			arp_s[o + 1] = _sat(ar + d1r * 0.6)
			lead_s[o] = _sat(ll + d2l * 0.6)
			lead_s[o + 1] = _sat(lr + d2r * 0.6)
	return stems


static func _sat(x: float) -> float:
	return x / (1.0 + absf(x) * 0.5)


## Pack an interleaved float stem into 16-bit PCM bytes.
static func to_pcm16(a: PackedFloat32Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(a.size() * 2)
	for i in a.size():
		b.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32000.0))
	return b
