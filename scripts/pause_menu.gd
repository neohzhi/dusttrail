extends Control
## In-game pause menu (the multiplayer world keeps running underneath).

signal resume
signal open_garage
signal leave
signal start_race
signal change_world(mode: String, map: int, seed_v: int, laps: int, ai: bool)

const UiTheme := preload("res://scripts/ui_theme.gd")
const Maps := preload("res://scripts/maps.gd")
const SettingsUI := preload("res://scripts/settings_ui.gd")

var _main: Control
var _settings: Control
var _sui: Control
var _host_box: VBoxContainer
var _leave_btn: Button
var _race_btn: Button
var _world_page: Control
var _sel_mode := "free"
var _sel_map := 0
var _mode_btns: Dictionary = {}
var _map_btns: Array = []
var _laps: SpinBox
var _seed: LineEdit
var _apply_btn: Button
var _note: Label
var _ai: CheckBox


func _ready() -> void:
	theme = UiTheme.make_theme()
	UiTheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.08, 0.72)
	UiTheme.full_rect(dim)
	add_child(dim)
	# ---- main page
	_main = CenterContainer.new()
	UiTheme.full_rect(_main)
	add_child(_main)
	var panel := PanelContainer.new()
	_main.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var t := Label.new()
	t.text = "PAUSED"
	t.add_theme_font_size_override("font_size", 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	box.add_child(UiTheme.muted("The game keeps running for other players.", 14))
	var res := _btn(box, "Resume", true)
	res.pressed.connect(func(): resume.emit())
	_btn(box, "Garage").pressed.connect(func(): open_garage.emit())
	_btn(box, "Settings & controls").pressed.connect(func(): _show_settings(true))
	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 12)
	box.add_child(_host_box)
	_host_box.add_child(UiTheme.heading("HOST"))
	_btn(_host_box, "Change mode / map").pressed.connect(func(): _show_world_page(true))
	_race_btn = _btn(_host_box, "Start race")
	_race_btn.pressed.connect(func(): start_race.emit())
	_leave_btn = _btn(box, "Leave game")
	_leave_btn.pressed.connect(_on_leave)
	# ---- settings page
	_settings = CenterContainer.new()
	UiTheme.full_rect(_settings)
	_settings.visible = false
	add_child(_settings)
	var sp := PanelContainer.new()
	_settings.add_child(sp)
	var sb := VBoxContainer.new()
	sp.add_child(sb)
	var st := Label.new()
	st.text = "SETTINGS"
	st.add_theme_font_size_override("font_size", 30)
	sb.add_child(st)
	_sui = SettingsUI.new()
	sb.add_child(_sui)
	_btn(sb, "Back").pressed.connect(func(): _show_settings(false))
	_build_world_page()


func _btn(parent: Control, text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		b.theme_type_variation = "PrimaryButton"
	parent.add_child(b)
	return b


func _on_leave() -> void:
	if _leave_btn.text == "Leave game":
		_leave_btn.text = "Click again to leave"
		get_tree().create_timer(2.5).timeout.connect(func(): _leave_btn.text = "Leave game")
	else:
		leave.emit()


func _build_world_page() -> void:
	_world_page = CenterContainer.new()
	UiTheme.full_rect(_world_page)
	_world_page.visible = false
	add_child(_world_page)
	var panel := PanelContainer.new()
	_world_page.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var t := Label.new()
	t.text = "CHANGE GAME"
	t.add_theme_font_override("font", UiTheme.display_font())
	t.add_theme_font_size_override("font_size", 40)
	box.add_child(t)
	box.add_child(UiTheme.heading("MODE"))
	var mrow := HBoxContainer.new()
	box.add_child(mrow)
	var mg := ButtonGroup.new()
	for md in [["free", "FREE ROAM"], ["race", "RACE"], ["crown", "CROWN CHASE"]]:
		var b := Button.new()
		b.text = md[1]
		b.toggle_mode = true
		b.theme_type_variation = "CompactButton"
		b.button_group = mg
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = md[0]
		b.pressed.connect(func():
			_sel_mode = key
			_refresh_world_page())
		mrow.add_child(b)
		_mode_btns[key] = b
	box.add_child(UiTheme.heading("MAP"))
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	var pg := ButtonGroup.new()
	for i in Maps.MAPS.size():
		var mb := Button.new()
		mb.text = str(Maps.MAPS[i]["name"])
		mb.toggle_mode = true
		mb.button_group = pg
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		mb.pressed.connect(func(): _sel_map = idx)
		grid.add_child(mb)
		_map_btns.append(mb)
	var orow := HBoxContainer.new()
	box.add_child(orow)
	var ll := Label.new()
	ll.text = "LAPS"
	ll.add_theme_color_override("font_color", UiTheme.SAND)
	orow.add_child(ll)
	_laps = SpinBox.new()
	_laps.min_value = 1
	_laps.max_value = 9
	_laps.value = 2
	orow.add_child(_laps)
	var sl := Label.new()
	sl.text = "SEED"
	sl.add_theme_color_override("font_color", UiTheme.SAND)
	orow.add_child(sl)
	_seed = LineEdit.new()
	_seed.custom_minimum_size = Vector2(120, 0)
	orow.add_child(_seed)
	_ai = CheckBox.new()
	_ai.text = "Race against AI drivers (solo only)"
	box.add_child(_ai)
	_note = UiTheme.muted("", 18)
	box.add_child(_note)
	_apply_btn = _btn(box, "APPLY AND RESTART", true)
	_apply_btn.pressed.connect(func():
		var sd := int(_seed.text) if _seed.text.is_valid_int() else Net.world_seed
		change_world.emit(_sel_mode, _sel_map, sd, int(_laps.value), _ai.button_pressed))
	_btn(box, "Back").pressed.connect(func(): _show_world_page(false))


func _refresh_world_page() -> void:
	_laps.editable = _sel_mode == "race"
	for k in _mode_btns.keys():
		(_mode_btns[k] as Button).set_pressed_no_signal(k == _sel_mode)
	for i in _map_btns.size():
		(_map_btns[i] as Button).set_pressed_no_signal(i == _sel_map)
	var solo := Net.real_player_count() == 1
	_ai.visible = _sel_mode == "race" and solo
	var txt := "Everyone in the game is moved to the new world." if not solo else "Starts a fresh world right away."
	if _sel_mode == "crown":
		txt += "  Crown Chase is built for 2+ players."
	_note.text = txt


func _show_world_page(on: bool) -> void:
	if on:
		_sel_mode = str(Net.race["mode"])
		_sel_map = Net.map_idx
		_seed.text = str(Net.world_seed)
		_laps.value = int(Net.race["laps"])
		_ai.button_pressed = Net.ai_race
		_refresh_world_page()
	_world_page.visible = on
	_main.visible = not on and not _settings.visible


func _show_settings(on: bool) -> void:
	_settings.visible = on
	_main.visible = not on
	if _world_page != null:
		_world_page.visible = false


func open() -> void:
	visible = true
	_show_settings(false)
	_main.visible = true
	_leave_btn.text = "Leave game"
	_host_box.visible = Net.is_host
	var racing: bool = Net.race["state"] == "racing" or Net.race["state"] == "countdown"
	_race_btn.visible = Net.race["mode"] == "race"
	_race_btn.disabled = racing


## Esc: back out of the settings page first, then close the menu.
func back() -> void:
	if _sui != null and (_sui as Object).has_method("is_rebinding") and _sui.is_rebinding():
		return
	if _world_page != null and _world_page.visible:
		_show_world_page(false)
	elif _settings.visible:
		_show_settings(false)
	else:
		resume.emit()
