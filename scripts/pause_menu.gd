extends Control
## In-game pause menu (the multiplayer world keeps running underneath). A side panel; settings and the event
## picker open over it, inside this same Control, so they are always on top and clickable.

signal resume
signal open_garage
signal leave
signal start_race
signal change_world(mode: String, map: int, seed_v: int, laps: int, ai: bool)

const UiTheme := preload("res://scripts/ui_theme.gd")
const PlaySelect := preload("res://scripts/play_select.gd")
const Modes := preload("res://scripts/modes.gd")
const Maps := preload("res://scripts/maps.gd")
const SettingsUI := preload("res://scripts/settings_ui.gd")

var _main: Control
var _settings: Control
var _sui: Control
var _host_box: VBoxContainer
var _leave_btn: Button
var _race_btn: Button
var _now: Label
var _world_page: Control


func _ready() -> void:
	theme = UiTheme.make_theme()
	UiTheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.66)
	UiTheme.full_rect(dim)
	add_child(dim)
	# ---- side panel
	_main = MarginContainer.new()
	UiTheme.full_rect(_main)
	for side in ["left", "top", "bottom"]:
		_main.add_theme_constant_override("margin_" + side, 28)
	add_child(_main)
	var row := HBoxContainer.new()
	_main.add_child(row)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	row.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)
	var t := Label.new()
	t.text = "PAUSED"
	t.add_theme_font_override("font", UiTheme.display_font())
	t.add_theme_font_size_override("font_size", 52)
	box.add_child(t)
	_now = UiTheme.heading("")
	box.add_child(_now)
	box.add_child(UiTheme.muted("The game keeps running for other players.", 14))
	var res := UiTheme.nav_button("RESUME", "play", true, 58.0)
	res.pressed.connect(func(): resume.emit())
	box.add_child(res)
	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 9)
	box.add_child(_host_box)
	var change := UiTheme.nav_button("CHANGE MODE / MAP", "map")
	change.pressed.connect(func(): _show_world_page(true))
	_host_box.add_child(change)
	_race_btn = UiTheme.nav_button("START ROUND", "flag")
	_race_btn.pressed.connect(func(): start_race.emit())
	_host_box.add_child(_race_btn)
	var garage := UiTheme.nav_button("GARAGE", "truck")
	garage.pressed.connect(func(): open_garage.emit())
	box.add_child(garage)
	var opts := UiTheme.nav_button("SETTINGS", "gear")
	opts.pressed.connect(func(): _show_settings(true))
	box.add_child(opts)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)
	_leave_btn = UiTheme.nav_button("LEAVE GAME", "power")
	_leave_btn.pressed.connect(_on_leave)
	box.add_child(_leave_btn)
	# ---- settings page
	_settings = CenterContainer.new()
	UiTheme.full_rect(_settings)
	_settings.visible = false
	add_child(_settings)
	var sp := PanelContainer.new()
	_settings.add_child(sp)
	var sb := VBoxContainer.new()
	sb.add_theme_constant_override("separation", 10)
	sp.add_child(sb)
	var head := HBoxContainer.new()
	sb.add_child(head)
	var st := Label.new()
	st.text = "SETTINGS"
	st.add_theme_font_override("font", UiTheme.display_font())
	st.add_theme_font_size_override("font_size", 36)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(st)
	var close := Button.new()
	close.text = "Back"
	close.pressed.connect(func(): _show_settings(false))
	head.add_child(close)
	_sui = SettingsUI.new()
	sb.add_child(_sui)
	# ---- event picker, added last so it covers everything else
	_world_page = PlaySelect.new()
	add_child(_world_page)
	_world_page.closed.connect(func(): _main.visible = not _settings.visible)
	_world_page.confirmed.connect(_on_event_picked)


func _on_event_picked(_action: String, cfg: Dictionary) -> void:
	var mode := str(cfg["mode"])
	Net.tod_sel = int(cfg["tod"])
	var ai: bool = bool(Modes.get_mode(mode)["bots"]) and Net.real_player_count() == 1
	change_world.emit(mode, int(cfg["map"]), int(cfg["seed"]), int(cfg["laps"]), ai)


func _on_leave() -> void:
	if _leave_btn.text == "LEAVE GAME":
		_leave_btn.text = "PRESS AGAIN TO LEAVE"
		get_tree().create_timer(2.5).timeout.connect(func(): _leave_btn.text = "LEAVE GAME")
	else:
		leave.emit()


func _show_world_page(on: bool) -> void:
	if on:
		_main.visible = false
		_world_page.open({"mode": str(Net.race["mode"]), "map": Net.map_idx, "laps": int(Net.race["laps"]), "tod": Net.tod_sel, "seed": Net.world_seed}, true)
	else:
		_world_page.close()


func _show_settings(on: bool) -> void:
	_settings.visible = on
	if _world_page != null:
		_world_page.close()
	_main.visible = not on


func open() -> void:
	visible = true
	_show_settings(false)
	_leave_btn.text = "LEAVE GAME"
	_now.text = "%s   •   %s" % [str(Modes.get_mode(str(Net.race["mode"]))["name"]).to_upper(), str(Maps.get_map(Net.map_idx)["name"]).to_upper()]
	_host_box.visible = Net.is_host
	var racing: bool = Net.race["state"] == "racing" or Net.race["state"] == "countdown"
	_race_btn.visible = Modes.has_round(str(Net.race["mode"]))
	_race_btn.disabled = racing


## Esc: back out of the picker or the settings first, then close the menu.
func back() -> void:
	if _sui != null and (_sui as Object).has_method("is_rebinding") and _sui.is_rebinding():
		return
	if _world_page != null and _world_page.visible:
		_world_page.close()
	elif _settings.visible:
		_show_settings(false)
	else:
		resume.emit()
