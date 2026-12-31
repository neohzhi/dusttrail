extends Control
## The one screen for choosing what to play, used by the main menu and the pause menu: game mode on the left,
## all eight maps in the middle, details and round setup on the right. A plain Control (no layer of its own),
## so it always sits on top of whatever opened it.

signal confirmed(action: String, cfg: Dictionary)     # action: "solo" | "host" | "apply"
signal closed

const UiTheme := preload("res://scripts/ui_theme.gd")
const UiIcon := preload("res://scripts/ui_icon.gd")
const Maps := preload("res://scripts/maps.gd")
const Modes := preload("res://scripts/modes.gd")
const TODS := ["Surprise me", "Day", "Golden hour", "Dawn", "Night"]

var cfg := {"mode": "race", "map": 0, "laps": 2, "tod": -1, "seed": 1337}
var in_game := false
var _mode_btns: Array = []
var _map_btns: Array = []
var _big: TextureRect
var _name: Label
var _tags: Label
var _desc: Label
var _stats: Label
var _goal: Label
var _laps_row: Control
var _laps: SpinBox
var _tod: OptionButton
var _seed: LineEdit
var _solo: Button
var _host: Button

static var _thumbs: Dictionary = {}


## Map preview picture (loaded straight from the file, so no editor import step is needed).
static func thumb(i: int) -> Texture2D:
	if not _thumbs.has(i):
		var tex: Texture2D = null
		var bytes := FileAccess.get_file_as_bytes("res://art/thumbs/map_%d.jpg" % i)
		var img := Image.new()
		if not bytes.is_empty() and img.load_jpg_from_buffer(bytes) == OK:
			tex = ImageTexture.create_from_image(img)
		else:
			var g := Gradient.new()
			var m: Dictionary = Maps.get_map(i)
			g.colors = PackedColorArray([m["sky_top"], m["sky_hor"]])
			var gt := GradientTexture2D.new()
			gt.gradient = g
			gt.fill_to = Vector2(0, 1)
			tex = gt
		_thumbs[i] = tex
	return _thumbs[i]


func _ready() -> void:
	visible = false
	theme = UiTheme.make_theme()
	UiTheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.035, 0.062, 0.975)
	UiTheme.full_rect(bg)
	add_child(bg)
	var margin := MarginContainer.new()
	UiTheme.full_rect(margin)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var top := HBoxContainer.new()
	page.add_child(top)
	var title := Label.new()
	title.text = "CHOOSE YOUR EVENT"
	title.add_theme_font_override("font", UiTheme.display_font())
	title.add_theme_font_size_override("font_size", 38)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var back := Button.new()
	back.text = "Back  (Esc)"
	back.pressed.connect(close)
	top.add_child(back)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_build_modes(body)
	_build_maps(body)
	_build_detail(body)


func _column(parent: Control, width: float, heading: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0)
	if width <= 0.0:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UiTheme.heading(heading))
	return v


func _scroller(parent: Control, separation: int) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	parent.add_child(sc)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", separation)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	return list


func _build_modes(body: Control) -> void:
	var list := _scroller(_column(body, 264.0, "GAME MODE"), 4)
	var grp := ButtonGroup.new()
	for m: Dictionary in Modes.LIST:
		var b := Button.new()
		b.text = str(m["name"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(0, 46)
		b.tooltip_text = str(m["tag"])
		b.add_theme_font_override("font", UiTheme.display_font())
		b.add_theme_font_size_override("font_size", 22)
		var c: Color = m["color"]
		for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var on: bool = st.ends_with("pressed")
			var sb := UiTheme.box(Color(c, 0.34) if on else Color(1, 1, 1, 0.11 if st == "hover" else 0.04), 10, 18, 4)
			sb.border_width_left = 8 if on else 4
			sb.border_color = c
			b.add_theme_stylebox_override(st, sb)
		var id: String = m["id"]
		b.pressed.connect(func():
			cfg["mode"] = id
			_refresh())
		list.add_child(b)
		_mode_btns.append(b)


func _build_maps(body: Control) -> void:
	var col := _column(body, 0.0, "MAP")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(grid)
	for i in Maps.MAPS.size():
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 4)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var b := Button.new()
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(120, 110)
		var pic := _picture(Vector2.ZERO)
		pic.texture = thumb(i)
		UiTheme.full_rect(pic)
		pic.offset_left = 4
		pic.offset_top = 4
		pic.offset_right = -4
		pic.offset_bottom = -4
		b.add_child(pic)
		b.pressed.connect(func():
			cfg["map"] = i
			_refresh())
		card.add_child(b)
		var cap := Label.new()
		cap.text = str(Maps.MAPS[i]["name"])
		cap.add_theme_font_override("font", UiTheme.display_font())
		cap.add_theme_font_size_override("font_size", 19)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.custom_minimum_size = Vector2(0, 26)
		card.add_child(cap)
		_map_btns.append(b)


func _build_detail(body: Control) -> void:
	var col := _column(body, 344.0, "SETUP")
	var v := _scroller(col, 6)
	_big = _picture(Vector2(0, 120))
	v.add_child(_big)
	_name = Label.new()
	_name.add_theme_font_override("font", UiTheme.display_font())
	_name.add_theme_font_size_override("font_size", 28)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_name)
	_tags = UiTheme.muted("", 13)
	_tags.add_theme_color_override("font_color", UiTheme.ICE)
	_desc = UiTheme.muted("", 14)
	_stats = UiTheme.muted("", 14)
	_goal = UiTheme.muted("", 14)
	_goal.add_theme_color_override("font_color", UiTheme.SAND)
	for l: Label in [_tags, _goal, _desc, _stats]:
		v.add_child(l)

	_laps_row = _row(col, "Laps")
	_laps = SpinBox.new()
	_laps.min_value = 1
	_laps.max_value = 9
	_laps.value = 2
	_laps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_laps.value_changed.connect(func(x): cfg["laps"] = int(x))
	_laps_row.add_child(_laps)
	var trow := _row(col, "Time")
	_tod = OptionButton.new()
	for t: String in TODS:
		_tod.add_item(t)
	_tod.item_selected.connect(func(i): cfg["tod"] = i - 1)
	_tod.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(_tod)
	var srow := _row(col, "Seed")
	_seed = LineEdit.new()
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed.tooltip_text = "Same seed = same world"
	srow.add_child(_seed)
	var daily := Button.new()
	daily.text = "Daily"
	daily.pressed.connect(func():
		var dt := Time.get_date_dict_from_system()
		_seed.text = str(dt["year"] * 10000 + dt["month"] * 100 + dt["day"]))
	srow.add_child(daily)

	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 8)
	col.add_child(go)
	_solo = Button.new()
	_solo.theme_type_variation = "PrimaryButton"
	_solo.pressed.connect(func(): _confirm("apply" if in_game else "solo"))
	_host = Button.new()
	_host.pressed.connect(func(): _confirm("host"))
	for b: Button in [_solo, _host]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 52)
		go.add_child(b)


func _row(parent: Control, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(52, 0)
	l.add_theme_color_override("font_color", UiTheme.MUTED)
	h.add_child(l)
	return h


func _picture(min_size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.custom_minimum_size = min_size
	t.clip_contents = true
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func open(current: Dictionary, p_in_game: bool) -> void:
	cfg.merge(current, true)
	in_game = p_in_game
	_seed.text = str(cfg["seed"])
	_laps.set_value_no_signal(int(cfg["laps"]))
	_tod.select(clampi(int(cfg["tod"]) + 1, 0, TODS.size() - 1))
	visible = true
	_refresh()
	(_mode_btns[Modes.index_of(str(cfg["mode"]))] as Button).grab_focus()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _mark() -> void:
	for i in _map_btns.size():
		var on: bool = i == int(cfg["map"])
		var b: Button = _map_btns[i]
		for st: String in ["normal", "hover", "pressed"]:
			var edge: Color = UiTheme.ACCENT if on else (UiTheme.ICE if st == "hover" else Color(1, 1, 1, 0.12))
			b.add_theme_stylebox_override(st, UiTheme.box(Color(0.08, 0.1, 0.14), 8, 0, 0, 4, edge))


func _refresh() -> void:
	var i := int(cfg["map"])
	var m: Dictionary = Maps.get_map(i)
	var mode := Modes.get_mode(str(cfg["mode"]))
	for k in _mode_btns.size():
		(_mode_btns[k] as Button).set_pressed_no_signal(Modes.LIST[k]["id"] == cfg["mode"])
	_big.texture = thumb(i)
	_name.text = str(m["name"]).to_upper()
	_tags.text = str(m["tags"])
	_desc.text = str(m["desc"])
	var line := "Photo spots captured: %d / %d" % [mini(Profile.photos_on_map(i), 3), 3]
	var best := Profile.stat("%s_%d" % [mode["id"], i])
	if best > 0.0:
		line += "\nYour best in this mode: %d" % int(best)
	_stats.text = line
	_goal.text = "%s\n%s" % [mode["desc"], mode["goal"]]
	_laps_row.visible = bool(mode["laps"])
	if in_game:
		_solo.text = "LOAD FOR ALL"
		_solo.visible = true
		_host.visible = false
	else:
		_host.visible = true
		_solo.visible = mode["id"] != "crown"
		_solo.text = "PLAY"
		_host.text = "Host LAN"
	_mark()


func _confirm(action: String) -> void:
	cfg["seed"] = int(_seed.text) if _seed.text.is_valid_int() else 1337
	cfg["laps"] = int(_laps.value)
	close()
	confirmed.emit(action, cfg.duplicate())


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode in [KEY_Q, KEY_E]:
		cfg["map"] = wrapi(int(cfg["map"]) + (1 if (event as InputEventKey).physical_keycode == KEY_E else -1), 0, Maps.MAPS.size())
		_refresh()
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		cfg["map"] = wrapi(int(cfg["map"]) + (1 if (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), 0, Maps.MAPS.size())
		_refresh()
	else:
		return
	get_viewport().set_input_as_handled()
