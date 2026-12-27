extends Control
## In-game pause menu (the multiplayer world keeps running underneath).

signal resume
signal open_garage
signal leave
signal start_race
signal change_world(mode: String, map: int, seed_v: int, laps: int, ai: bool)

const UiTheme := preload("res://scripts/ui_theme.gd")
const PlaySelect := preload("res://scripts/play_select.gd")
const Modes := preload("res://scripts/modes.gd")
const SettingsUI := preload("res://scripts/settings_ui.gd")

var _main: Control
var _settings: Control
var _sui: Control
var _host_box: VBoxContainer
var _leave_btn: Button
var _race_btn: Button
var _world_page: CanvasLayer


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
	_world_page = PlaySelect.new()
	add_child(_world_page)
	_world_page.confirmed.connect(func(_action: String, cfg: Dictionary):
		var mode := str(cfg["mode"])
		Net.tod_sel = int(cfg["tod"])
		var ai: bool = bool(Modes.get_mode(mode)["bots"]) and Net.real_player_count() == 1
		change_world.emit(mode, int(cfg["map"]), int(cfg["seed"]), int(cfg["laps"]), ai))


func _show_world_page(on: bool) -> void:
	if on:
		_world_page.open({"mode": str(Net.race["mode"]), "map": Net.map_idx, "laps": int(Net.race["laps"]), "tod": Net.tod_sel, "seed": Net.world_seed}, true)
	else:
		_world_page.close()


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
	_race_btn.visible = Modes.has_round(str(Net.race["mode"]))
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
