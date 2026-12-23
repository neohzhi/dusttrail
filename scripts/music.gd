extends Node
## Music player (autoload "Music"). Each theme is a seamless 4-bar loop split into six stems (pad, bass,
## drums, hats, arp, lead) that are synthesised once in a background thread (music_synth.gd) and played
## in sync through AudioStreamSynchronized. `intensity` (0..1) fades the layers in and out, so the
## soundtrack follows the driving. play_theme() crossfades between themes.

const Synth := preload("res://scripts/music_synth.gd")

var intensity := 0.4
var theme := ""
## 1.0 = normal, lower = the music is pushed back and muffled (pause menu, garage).
var duck_target := 1.0

var _bus := -1
var _lp: AudioEffectLowPassFilter
var _players: Array = []            # two A/B players
var _streams: Array = [null, null]  # AudioStreamSynchronized per player
var _cur := 0
var _fade := [0.0, 0.0]             # 0..1 per player
var _cache: Dictionary = {}         # theme -> Array of 6 AudioStreamWAV
var _it_smooth := 0.0
var _duck := 1.0
var _thread: Thread
var _thread_theme := ""
var _queue: Array = []
var _want := ""
var _enabled := false
var _debug := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_enabled = true
	_debug = "--musicdebug" in OS.get_cmdline_user_args()
	AudioServer.add_bus()
	_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_bus, "Music")
	AudioServer.set_bus_send(_bus, "Master")
	_lp = AudioEffectLowPassFilter.new()
	_lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(_bus, _lp)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(_bus, lim)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Music"
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)
	for t in Synth.THEMES.keys():
		_queue.append(str(t))


## Switch to a theme (e.g. "menu" or a map name). It starts as soon as it has been synthesised.
func play_theme(name: String) -> void:
	if not Synth.has_theme(name):
		name = "menu"
	_want = name
	if name in _queue:
		_queue.erase(name)
		_queue.push_front(name)


func _start_render(name: String) -> void:
	_thread_theme = name
	_thread = Thread.new()
	_thread.start(_render_job.bind(name))


func _render_job(name: String) -> Array:
	var syn := Synth.new()
	syn.set_theme(name)
	var stems: Array = syn.render_loop()
	var frames: int = (stems[0] as PackedFloat32Array).size() / 2
	var out: Array = []
	for st in stems:
		out.append(Synth.to_pcm16(st))
	return [out, frames]


func _make_streams(name: String, res: Array) -> void:
	var bytes: Array = res[0]
	var frames: int = res[1]
	var list: Array = []
	for b in bytes:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.stereo = true
		w.mix_rate = int(Synth.RATE)
		w.data = b
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = frames
		list.append(w)
	_cache[name] = list
	if _debug:
		print("MUSIC ready: ", name, "  frames=", frames)


func _begin(name: String) -> void:
	var nxt := 1 - _cur
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = 6
	var list: Array = _cache[name]
	for i in 6:
		sync.set_sync_stream(i, list[i])
		sync.set_sync_stream_volume(i, -60.0)
	_streams[nxt] = sync
	var p: AudioStreamPlayer = _players[nxt]
	p.stream = sync
	p.volume_db = -80.0
	p.play()
	_cur = nxt
	_fade[nxt] = 0.0
	theme = name
	if _debug:
		print("MUSIC begin: ", name)


func _process(delta: float) -> void:
	if not _enabled:
		return
	# background synthesis finished?
	if _thread != null and not _thread.is_alive():
		var res: Array = _thread.wait_to_finish()
		_thread = null
		_make_streams(_thread_theme, res)
	if _thread == null:
		var next := ""
		if _want != "" and not _cache.has(_want):
			next = _want
		else:
			for q in _queue:
				if not _cache.has(q):
					next = q
					break
		if next != "":
			_start_render(next)
	if _want != "" and _want != theme and _cache.has(_want):
		_begin(_want)
	# fades and layer mix
	_duck = move_toward(_duck, duck_target, delta * 2.5)
	_it_smooth = move_toward(_it_smooth, intensity, delta * 0.45)
	var level := float(Settings.v("music"))
	var gains := Synth.layer_gains(_it_smooth)
	for i in 2:
		var p: AudioStreamPlayer = _players[i]
		var up := (i == _cur)
		_fade[i] = clampf(_fade[i] + delta / (1.8 if up else 1.2) * (1.0 if up else -1.0), 0.0, 1.0)
		if _fade[i] <= 0.0 and not up:
			if p.playing:
				p.stop()
			continue
		p.volume_db = linear_to_db(maxf(0.0001, level * 0.8 * _duck * _fade[i] * _fade[i]))
		if up and _streams[i] != null:
			for k in 6:
				(_streams[i] as AudioStreamSynchronized).set_sync_stream_volume(k, linear_to_db(maxf(0.0001, gains[k])))
	if _lp != null:
		_lp.cutoff_hz = lerpf(1100.0, 20000.0, _duck * _duck)


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
