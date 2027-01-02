extends VBoxContainer
## Settings pages (Graphics / Audio / Gameplay / Controls). Used by the main menu and the pause menu.

const UiTheme := preload("res://scripts/ui_theme.gd")
const ACTIONS := [
	["throttle", "Accelerate"], ["brake", "Brake / Reverse"], ["steer_left", "Steer left"], ["steer_right", "Steer right"],
	["handbrake", "Handbrake"], ["boost", "Boost"], ["gear_low", "Low range"], ["gear_high", "High range"], ["reset_car", "Flip upright"],
	["recover", "Back to checkpoint"], ["grapple", "Grapple hook (click: fire / release)"],
	["look_back", "Look behind (hold B or right mouse)"], ["cam_next", "Third person / driver view"], ["cam_reset", "Recenter camera"],
	["horn", "Horn"], ["headlights", "Headlights"], ["scoreboard", "Scoreboard (hold)"], ["map", "Full map"],
	["garage", "Garage"], ["start_race", "Start race (host)"],
]

var _rebinding := ""
var _rebind_btn: Button
var _bind_btns: Dictionary = {}
var _seg_groups: Dictionary = {}


func _ready() -> void:
	theme = UiTheme.make_theme()
	add_theme_constant_override("separation", 10)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(720, 380)
	add_child(tabs)
	var gfx := _page(tabs, "Graphics")
	_seg_row(gfx, "Quality", "quality", Settings.QUALITY_NAMES)
	gfx.add_child(UiTheme.muted("Low suits integrated graphics, Medium a GTX 1050-class laptop. Ultra adds screen-space reflections and volumetric fog.", 14))
	_toggle_row(gfx, "Post effects (vignette, speed blur)", "post_fx")
	_toggle_row(gfx, "Tracks, weather, splashes", "fx")
	_toggle_row(gfx, "Adaptive performance", "adaptive")
	_toggle_row(gfx, "Fullscreen  (F11)", "fullscreen")
	_toggle_row(gfx, "VSync", "vsync")
	_slider_row(gfx, "Field of view", "fov", -15.0, 25.0, 1.0, "%+d")
	var aud := _page(tabs, "Audio")
	_slider_row(aud, "Master volume", "master", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider_row(aud, "Music volume", "music", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider_row(aud, "Engine volume", "engine", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider_row(aud, "Tyre and road noise", "road", 0.0, 1.0, 0.05, "%d%%", 100.0)
	_slider_row(aud, "Effects volume", "sfx", 0.0, 1.0, 0.05, "%d%%", 100.0)
	var gp := _page(tabs, "Gameplay")
	_slider_row(gp, "Mouse sensitivity", "mouse_sens", 0.25, 3.0, 0.05, "%.2fx")
	_slider_row(gp, "AI racers in solo races", "bots", 0.0, 4.0, 1.0, "%d")
	_slider_row(gp, "AI skill: 0 Rookie, 1 Pro, 2 Legend", "ai_level", 0.0, 2.0, 1.0, "%d")
	_toggle_row(gp, "Invert mouse Y", "invert_y")
	_toggle_row(gp, "Camera shake and corner lean", "cam_shake")
	_toggle_row(gp, "Speed in mph", "mph")
	_toggle_row(gp, "Show controls hint", "hints")
	_toggle_row(gp, "Show FPS and ping", "show_fps")
	var ctl := _page(tabs, "Controls", true)
	_build_controls(ctl)
	tabs.get_tab_bar().focus_mode = Control.FOCUS_NONE


func _page(tabs: TabContainer, title: String, scroll: bool = false) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = title
	box.add_theme_constant_override("separation", 12)
	if scroll:
		var sc := ScrollContainer.new()
		sc.name = title
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(sc)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(box)
	else:
		tabs.add_child(box)
	return box


func _row(parent: Control, label: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 16)
	parent.add_child(r)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(300, 0)
	r.add_child(l)
	return r


func _seg_row(parent: Control, label: String, key: String, options: Array) -> void:
	var r := _row(parent, label)
	var grp := ButtonGroup.new()
	for i in options.size():
		var b := Button.new()
		b.text = str(options[i])
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = (int(Settings.v(key)) == i)
		b.custom_minimum_size = Vector2(96, 0)
		b.toggled.connect(func(on): if on: Settings.set_v(key, i))
		r.add_child(b)


func _toggle_row(parent: Control, label: String, key: String) -> void:
	var r := _row(parent, label)
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = bool(Settings.v(key))
	b.custom_minimum_size = Vector2(96, 0)
	b.text = "On" if b.button_pressed else "Off"
	b.toggled.connect(func(on):
		b.text = "On" if on else "Off"
		Settings.set_v(key, on))
	r.add_child(b)


func _slider_row(parent: Control, label: String, key: String, lo: float, hi: float, step: float, fmt: String, mult: float = 1.0) -> void:
	var r := _row(parent, label)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = float(Settings.v(key))
	sl.custom_minimum_size = Vector2(240, 26)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(sl)
	var vl := Label.new()
	vl.custom_minimum_size = Vector2(70, 0)
	r.add_child(vl)
	var upd := func(val: float):
		vl.text = (fmt % int(val * mult)) if fmt.contains("%d") else (fmt % val)
	upd.call(sl.value)
	sl.value_changed.connect(func(val):
		upd.call(val)
		Settings.set_v(key, val))


func _build_controls(parent: VBoxContainer) -> void:
	parent.add_child(UiTheme.muted("Click a binding, then press a key or mouse button. Esc cancels.", 14))
	for a in ACTIONS:
		var r := _row(parent, a[1])
		var b := Button.new()
		b.custom_minimum_size = Vector2(220, 0)
		b.text = Settings.binding_text(a[0])
		b.pressed.connect(func():
			_cancel_rebind()
			_rebinding = a[0]
			_rebind_btn = b
			b.text = "Press a key...")
		r.add_child(b)
		_bind_btns[a[0]] = b
	var reset := Button.new()
	reset.text = "Reset all to defaults"
	reset.pressed.connect(func():
		Settings.reset_bindings()
		_refresh_binds())
	parent.add_child(reset)
	parent.add_child(UiTheme.muted("Gamepad: RT/LT drive, left stick steer, right stick camera, A handbrake, B flip, X winch, Y camera, LB/RB low/high range, R3 look behind, L3 horn, D-pad up reel, Start pause, Back scoreboard.", 14))


func _refresh_binds() -> void:
	for a in _bind_btns.keys():
		(_bind_btns[a] as Button).text = Settings.binding_text(a)


func _cancel_rebind() -> void:
	if _rebinding != "":
		_refresh_binds()
	_rebinding = ""
	_rebind_btn = null


func _input(event: InputEvent) -> void:
	if _rebinding == "":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			_cancel_rebind()
			return
		Settings.rebind(_rebinding, event)
		_rebinding = ""
		_refresh_binds()
	elif event is InputEventMouseButton and event.pressed and _rebind_btn != null and not _rebind_btn.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
		Settings.rebind(_rebinding, event)
		_rebinding = ""
		_refresh_binds()


func is_rebinding() -> bool:
	return _rebinding != ""
