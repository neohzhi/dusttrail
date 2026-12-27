extends CanvasLayer
## The one screen for choosing what to play, used by the main menu and by the pause menu:
## game mode on the left, a paged map gallery in the middle, map details and round setup on the right.

signal confirmed(action: String, cfg: Dictionary)     # action: "solo" | "host" | "apply"

const UiTheme := preload("res://scripts/ui_theme.gd")
const Maps := preload("res://scripts/maps.gd")
const Modes := preload("res://scripts/modes.gd")
const PER_PAGE := 4
const TODS := ["Surprise me", "Day", "Golden hour", "Dawn", "Night"]

var cfg := {"mode": "race", "map": 0, "laps": 2, "tod": -1, "seed": 1337}
var in_game := false
var _root: Control
var _mode_btns: Array = []
var _grid: GridContainer
var _page := 0
var _page_lbl: Label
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
	layer = 7
	visible = false
	_root = Control.new()
	_root.theme = UiTheme.make_theme()
	UiTheme.full_rect(_root)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.035, 0.055, 0.96)
	UiTheme.full_rect(bg)
	_root.add_child(bg)
	var margin := MarginContainer.new()
	UiTheme.full_rect(margin)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	_root.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	var top := HBoxContainer.new()
	page.add_child(top)
	var title := Label.new()
	title.text = "SELECT EVENT"
	title.add_theme_font_override("font", UiTheme.display_font())
	title.add_theme_font_size_override("font_size", 36)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var back := Button.new()
	back.text = "BACK  (ESC)"
	back.pressed.connect(close)
	top.add_child(back)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_build_modes(body)
	_build_gallery(body)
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


func _build_modes(body: Control) -> void:
	var col := _column(body, 250.0, "1   GAME MODE")
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	col.add_child(sc)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var grp := ButtonGroup.new()
	for m in Modes.LIST:
		var b := Button.new()
		b.text = "%s\n%s" % [str(m["name"]).to_upper(), m["tag"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(0, 54)
		b.add_theme_font_size_override("font_size", 17)
		var c: Color = m["color"]
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var on: bool = st.ends_with("pressed")
			var sb := UiTheme.box(Color(c, 0.30) if on else Color(1, 1, 1, 0.09 if st == "hover" else 0.035), 8, 14, 4, 0, c)
			sb.border_width_left = 10 if on else 5
			sb.border_color = c
			b.add_theme_stylebox_override(st, sb)
		var id: String = m["id"]
		b.pressed.connect(func():
			cfg["mode"] = id
			_refresh())
		list.add_child(b)
		_mode_btns.append(b)


func _build_gallery(body: Control) -> void:
	var col := _column(body, 0.0, "2   MAP")
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_grid)
	var pager := HBoxContainer.new()
	pager.alignment = BoxContainer.ALIGNMENT_CENTER
	pager.add_theme_constant_override("separation", 16)
	col.add_child(pager)
	var prev := Button.new()
	prev.text = "<  PREV"
	prev.pressed.connect(func(): _turn(-1))
	pager.add_child(prev)
	_page_lbl = Label.new()
	_page_lbl.add_theme_color_override("font_color", UiTheme.ICE)
	pager.add_child(_page_lbl)
	var nxt := Button.new()
	nxt.text = "NEXT  >"
	nxt.pressed.connect(func(): _turn(1))
	pager.add_child(nxt)


func _build_detail(body: Control) -> void:
	var col := _column(body, 350.0, "3   SETUP")
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	_big = _picture(Vector2(0, 150))
	v.add_child(_big)
	_name = Label.new()
	_name.add_theme_font_override("font", UiTheme.display_font())
	_name.add_theme_font_size_override("font_size", 28)
	v.add_child(_name)
	_tags = UiTheme.muted("", 14)
	_tags.add_theme_color_override("font_color", UiTheme.ICE)
	_desc = UiTheme.muted("", 15)
	_stats = UiTheme.muted("", 15)
	_goal = UiTheme.muted("", 15)
	_goal.add_theme_color_override("font_color", Color("ffd24a"))
	for l in [_tags, _desc, _stats, _goal]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	_laps_row = _row(v, "LAPS")
	_laps = SpinBox.new()
	_laps.min_value = 1
	_laps.max_value = 9
	_laps.value = 2
	_laps.value_changed.connect(func(x): cfg["laps"] = int(x))
	_laps_row.add_child(_laps)
	var trow := _row(v, "TIME")
	_tod = OptionButton.new()
	for t in TODS:
		_tod.add_item(t)
	_tod.item_selected.connect(func(i): cfg["tod"] = i - 1)
	_tod.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(_tod)
	var srow := _row(v, "SEED")
	_seed = LineEdit.new()
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed.tooltip_text = "Same seed = same world"
	srow.add_child(_seed)
	var daily := Button.new()
	daily.text = "DAILY"
	daily.pressed.connect(func():
		var dt := Time.get_date_dict_from_system()
		_seed.text = str(dt["year"] * 10000 + dt["month"] * 100 + dt["day"]))
	srow.add_child(daily)

	var go := HBoxContainer.new()
	col.add_child(go)
	_solo = Button.new()
	_solo.theme_type_variation = "PrimaryButton"
	_solo.pressed.connect(func(): _confirm("apply" if in_game else "solo"))
	_host = Button.new()
	_host.theme_type_variation = "PrimaryButton"
	_host.pressed.connect(func(): _confirm("host"))
	for b in [_solo, _host]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 52)
		go.add_child(b)


func _row(parent: Control, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(52, 0)
	l.add_theme_color_override("font_color", UiTheme.ICE)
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
	_page = int(cfg["map"]) / PER_PAGE
	_seed.text = str(cfg["seed"])
	_laps.set_value_no_signal(int(cfg["laps"]))
	_tod.select(clampi(int(cfg["tod"]) + 1, 0, TODS.size() - 1))
	visible = true
	_fill_page()
	_refresh()
	(_mode_btns[Modes.index_of(str(cfg["mode"]))] as Button).grab_focus()


func close() -> void:
	visible = false


func _pages() -> int:
	return (Maps.MAPS.size() + PER_PAGE - 1) / PER_PAGE


func _turn(d: int) -> void:
	_page = wrapi(_page + d, 0, _pages())
	_fill_page()


func _select_map(i: int) -> void:
	cfg["map"] = wrapi(i, 0, Maps.MAPS.size())
	if int(cfg["map"]) / PER_PAGE != _page:
		_page = int(cfg["map"]) / PER_PAGE
		_fill_page()
	_refresh()


func _fill_page() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for n in PER_PAGE:
		var i := _page * PER_PAGE + n
		if i >= Maps.MAPS.size():
			break
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(200, 150)
		b.set_meta("map", i)
		var pic := _picture(Vector2.ZERO)
		pic.texture = thumb(i)
		UiTheme.full_rect(pic)
		for side in [["offset_left", 4], ["offset_top", 4], ["offset_right", -4], ["offset_bottom", -4]]:
			pic.set(side[0], side[1])
		b.add_child(pic)
		var cap := Label.new()
		cap.text = "  %s" % str(Maps.MAPS[i]["name"]).to_upper()
		cap.add_theme_font_override("font", UiTheme.display_font())
		cap.add_theme_font_size_override("font_size", 21)
		cap.add_theme_stylebox_override("normal", UiTheme.box(Color(0.02, 0.03, 0.05, 0.74), 0, 6, 4, 0, Color.BLACK))
		cap.anchor_right = 1.0
		cap.anchor_top = 1.0
		cap.anchor_bottom = 1.0
		cap.offset_left = 4
		cap.offset_right = -4
		cap.offset_bottom = -4
		cap.grow_vertical = Control.GROW_DIRECTION_BEGIN
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cap)
		b.pressed.connect(func(): _select_map(i))
		_grid.add_child(b)
	_page_lbl.text = "PAGE %d / %d" % [_page + 1, _pages()]
	_mark()


func _mark() -> void:
	for b in _grid.get_children():
		var on: bool = int(b.get_meta("map", -1)) == int(cfg["map"])
		for st in ["normal", "hover", "pressed"]:
			(b as Button).add_theme_stylebox_override(st, UiTheme.box(Color(0.08, 0.1, 0.14), 6, 0, 0, 4, Color("ff5a2c") if on else (UiTheme.ICE if st == "hover" else Color(1, 1, 1, 0.12))))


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
		_solo.text = "LOAD FOR EVERYONE"
		_host.visible = false
	else:
		_host.visible = true
		var solo_ok: bool = mode["id"] != "crown"
		_solo.visible = solo_ok
		_solo.text = "PLAY"
		_host.text = "HOST LAN"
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
		_select_map(int(cfg["map"]) + (1 if (event as InputEventKey).physical_keycode == KEY_E else -1))
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_select_map(int(cfg["map"]) + (1 if (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER else -1))
	else:
		return
	get_viewport().set_input_as_handled()
