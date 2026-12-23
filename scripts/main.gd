extends Node
## Menu + game flow.

const GarageScript := preload("res://scripts/garage.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Showroom := preload("res://scripts/showroom.gd")
const Maps := preload("res://scripts/maps.gd")
const SettingsUI := preload("res://scripts/settings_ui.gd")

var _menu: Control
var _garage: Control
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _seed_edit: LineEdit
var _btn_free: Button
var _btn_race: Button
var _btn_crown: Button
var _career_lbl: Label
var _career_bar: ProgressBar
var _career_list: Label
var _quick_start := false
var _laps_box: Control
var _laps_spin: SpinBox
var _menu_preview: Control
var _truck_name: Label
var _truck_paint: Label
var _host_list: ItemList
var _quick_btn: Button
var _solo_btn: Button
var _host_btn: Button
var _status: Label
var _world: Node3D = null
var _mode := "free"
var _map_idx := 0
var _map_btns: Array = []
var _map_desc: Label
var _args_map := 0
var _args_seed := 1337
var _settings_page: Control
var _args_mode := "free"
var _args_laps := 2


func _ready() -> void:
	get_tree().auto_accept_quit = false
	Net.game_started.connect(_on_game_started)
	Net.connection_failed.connect(func(): _back_to_menu("Could not connect. Check the IP and that the host is running.", true))
	Net.disconnected.connect(func(): _back_to_menu("The host left the game.", true))
	Net.hosts_changed.connect(_refresh_hosts)
	_build_menu()
	_build_garage()
	_build_settings_page()
	Music.intensity = 0.42
	Music.play_theme("menu")
	var args := OS.get_cmdline_user_args()
	var do_host := false
	var join_ip := ""
	for a in args:
		var s: String = a
		if s == "--autohost":
			do_host = true
		elif s.begins_with("--autojoin="):
			join_ip = s.get_slice("=", 1)
		elif s.begins_with("--mode="):
			_args_mode = s.get_slice("=", 1)
		elif s.begins_with("--seed="):
			_args_seed = int(s.get_slice("=", 1))
		elif s.begins_with("--map="):
			_args_map = int(s.get_slice("=", 1))
		elif s == "--mechtest":
			Net.test_mech = true
		elif s == "--claimtest":
			Net.test_claim = true
		elif s == "--lookback":
			Net.test_lookback = true
		elif s == "--camhold":
			Net.test_camhold = true
		elif s == "--camtest":
			Net.test_camtest = true
		elif s.begins_with("--cam="):
			Net.test_cam = int(s.get_slice("=", 1))
		elif s.begins_with("--laps="):
			_args_laps = int(s.get_slice("=", 1))
		elif s.begins_with("--truck="):
			Net.my_truck = int(s.get_slice("=", 1))
		elif s.begins_with("--color="):
			Net.my_color = int(s.get_slice("=", 1))
		elif s.begins_with("--spawnx="):
			Net.test_spawn_x = float(s.get_slice("=", 1))
		elif s == "--teleport-race":
			Net.test_teleport_race = true
		elif s == "--stunttest":
			Net.test_stunt = true
		elif s == "--autorace":
			Net.test_autorace = true
		elif s.begins_with("--swap-truck="):
			Net.test_swap = int(s.get_slice("=", 1))
		elif s.begins_with("--shot="):
			_shot_plan(s.get_slice("=", 1))
		elif s == "--garage-test":
			_garage_test()
		elif s == "--discover-test":
			Net.start_listening()
			get_tree().create_timer(5.0).timeout.connect(func():
				print("DISCOVERED: ", Net.found_hosts)
				get_tree().quit())
		elif s.begins_with("--perf="):
			_perf_frames = int(s.get_slice("=", 1))
		elif s == "--autodrive":
			Net.autodrive = true
		elif s.begins_with("--autosteer="):
			Net.autosteer = float(s.get_slice("=", 1))
		elif s.begins_with("--selftest="):
			Net.selftest_seconds = float(s.get_slice("=", 1))
	if do_host:
		Net.host_game("Host", _args_seed, _args_mode, _args_laps, _args_map)
	elif join_ip != "":
		Net.join_game(join_ip, "Guest")
	elif args.size() == 0:
		Net.start_listening()
	_update_truck_card()
	_refresh_hosts()


# ------------------------------------------------------------------ dev helpers (headless / screenshots)
func _shot_plan(spec: String) -> void:
	await get_tree().create_timer(1.2).timeout
	if spec.begins_with("garage"):
		# garage[:component[:buy|truckN]]  e.g. garage:engine:buy, garage:rims:truck2
		var parts := spec.split(":")
		_open_garage()
		await get_tree().create_timer(1.2).timeout
		if parts.size() > 2 and parts[2].begins_with("truck"):
			_garage._set_truck(int(parts[2].trim_prefix("truck")))
			await get_tree().create_timer(1.0).timeout
		if parts.size() > 1 and parts[1] in ["hero", "front", "side", "rear", "top"]:
			_garage._shot(parts[1])
			await get_tree().create_timer(1.6).timeout
		elif parts.size() > 1:
			_garage.select(parts[1])
			await get_tree().create_timer(1.4).timeout
		if parts.size() > 2 and parts[2] == "paint":
			_garage._set_part_color("paint", Color(0.08, 0.45, 1.0), true)
			_garage._set_finish(3)
			_garage._set_part_color("accent", Color(1.0, 0.85, 0.1), true)
			_garage._set_part_color("trim", Color(0.12, 0.12, 0.14), true)
			_garage._set_part_color("rims", Color(0.9, 0.2, 0.9), true)
			_garage._set_part_color("glow", Color(1.0, 0.2, 0.7), true)
			_garage._shot("hero")
			await get_tree().create_timer(1.8).timeout
		if parts.size() > 2 and parts[2] == "xray":
			_garage._xray_btn.button_pressed = true
			await get_tree().create_timer(1.0).timeout
		if parts.size() > 2 and parts[2] == "buy":
			Profile.cash = 99999
			_garage._do_upgrade(parts[1])
			await get_tree().create_timer(0.45).timeout
		await get_tree().create_timer(0.8).timeout
	elif spec == "race":
		_btn_race.button_pressed = true
		await get_tree().create_timer(0.6).timeout
	elif spec == "gamegarage":
		await get_tree().create_timer(4.0).timeout
		_world._garage.open()
		await get_tree().create_timer(1.0).timeout
	elif spec == "gamemsg":
		await get_tree().create_timer(4.0).timeout
		_world._show_msg("All beacons found!\nNew round starting soon", 20.0)
		await get_tree().create_timer(0.5).timeout
	elif spec == "gate" or spec == "gatefar":
		await get_tree().create_timer(3.0).timeout
		_world.debug_view_gate(40.0 if spec == "gatefar" else 22.0)
		await get_tree().create_timer(3.0).timeout
	elif spec == "leave":
		await get_tree().create_timer(3.0).timeout
		_back_to_menu("")
		await get_tree().create_timer(1.5).timeout
		_open_garage()
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()
		return
	elif spec.begins_with("ramp") or spec == "pad":
		await get_tree().create_timer(3.0).timeout
		Net.test_camhold = true
		if spec == "pad":
			_world.debug_view_pad()
		else:
			_world.debug_view_ramp(int(spec.trim_prefix("ramp")) if spec.length() > 4 else 0)
		await get_tree().create_timer(2.5).timeout
	elif spec == "results" or spec == "style":
		await get_tree().create_timer(3.0).timeout
		if spec == "style":
			_world._style.add("drift", 420.0, "DRIFT  x1.8")
			_world._style.add("air", 260.0, "BIG AIR  2.1s")
			_world._style.add("flip", 480.0, "FLIP x2")
			_world._style.add("coin", 30.0, "COINS x4")
		else:
			Net.race["finish"] = {1: 71.4}
			_world._run_cash = 420
			_world._run_xp = 260
			_world._show_results()
		await get_tree().create_timer(1.0).timeout
	elif spec == "beacon":
		await get_tree().create_timer(3.0).timeout
		_world.debug_view_beacon()
		await get_tree().create_timer(2.5).timeout
	elif spec == "settings":
		_settings_page.visible = true
		await get_tree().create_timer(0.8).timeout
	elif spec == "pause" or spec == "pausesettings":
		await get_tree().create_timer(4.0).timeout
		_world._pause.open()
		if spec == "pausesettings":
			_world._pause._show_settings(true)
		await get_tree().create_timer(0.8).timeout
	elif spec == "tab":
		await get_tree().create_timer(4.0).timeout
		Input.action_press("scoreboard")
		await get_tree().create_timer(0.8).timeout
	elif spec == "bigmap":
		await get_tree().create_timer(4.0).timeout
		_world._bigmap.visible = true
		await get_tree().create_timer(0.6).timeout
	elif spec == "cheat":
		await get_tree().create_timer(4.0).timeout
		_world._cheat.visible = true
		_world._refresh_cheat()
		await get_tree().create_timer(0.6).timeout
	elif spec == "racing":
		await get_tree().create_timer(17.0).timeout
	elif spec == "winch":
		await get_tree().create_timer(2.0).timeout
		var car = _world._local_car
		var fwd: Vector3 = car.global_transform.basis.z
		var side: Vector3 = car.global_transform.basis.x
		var pt: Vector3 = car.global_position + fwd * 16.0 + side * 6.0
		pt.y = _world.height_at(pt.x, pt.z) + 4.0
		car.grapple_fire(pt)
		await get_tree().create_timer(0.5).timeout
	elif spec == "drive":
		# wait for simulated time (physics frames), not wall-clock, so slow software rendering still gets a real drive
		var t0 := Engine.get_physics_frames()
		while Engine.get_physics_frames() - t0 < 600:
			await get_tree().process_frame
	elif spec == "curtain":
		await get_tree().create_timer(3.0).timeout
		_world.debug_view_curtain()
		await get_tree().create_timer(3.0).timeout
	elif spec == "water":
		await get_tree().create_timer(3.0).timeout
		_world.debug_view_water()
		await get_tree().create_timer(3.5).timeout
	elif spec == "boost":
		var b0 := Engine.get_physics_frames()
		while Engine.get_physics_frames() - b0 < 150:
			await get_tree().process_frame
		Input.action_press("boost")
		while Engine.get_physics_frames() - b0 < 260:
			await get_tree().process_frame
	elif spec == "feed":
		await get_tree().create_timer(4.0).timeout
		_world.debug_feed_demo()
		await get_tree().create_timer(1.2).timeout
	elif spec.begins_with("game") or spec == "cam":
		await get_tree().create_timer(5.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shot_%s.png" % spec)
	get_tree().quit()


func _garage_test() -> void:
	for t in TruckDefs.TRUCKS.size():
		var d := TruckDefs.get_def(t)
		var pv := TruckDefs.build_preview(d, TruckDefs.COLORS[t])
		add_child(pv)
		print("GARAGE ok: ", d["name"], " bars=", TruckDefs.stat_bars(d))
		pv.queue_free()
	_garage.open()
	for t in 4:
		_garage._set_truck(t)
	print("GARAGE UI ok")
	get_tree().quit()


# ------------------------------------------------------------------ menu
func _card(parent: Node, title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UiTheme.heading(title))
	return v


func _big_button(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(290, 52 if primary else 40)
	return b


func _panel(width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0)
	return p


func _vscroll(parent: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


func _nav_button(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.custom_minimum_size = Vector2(0, 52 if primary else 44)
	return b


## Home screen. Everything is laid out with containers on a 1280x720 logical canvas (the window only ever adds room),
## so nothing can overlap or be cut off; long lists scroll.
func _build_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_menu = Control.new()
	_menu.theme = UiTheme.make_theme()
	UiTheme.full_rect(_menu)
	layer.add_child(_menu)

	_menu_preview = Showroom.new()
	UiTheme.full_rect(_menu_preview)
	_menu.add_child(_menu_preview)

	var margin := MarginContainer.new()
	UiTheme.full_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(page)

	# ---------------- top bar: brand + profile
	var top := HBoxContainer.new()
	page.add_child(top)
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", -6)
	top.add_child(brand)
	var logo := RichTextLabel.new()
	logo.bbcode_enabled = true
	logo.fit_content = true
	logo.scroll_active = false
	logo.autowrap_mode = TextServer.AUTOWRAP_OFF
	logo.custom_minimum_size = Vector2(320, 0)
	logo.add_theme_font_override("normal_font", UiTheme.display_font())
	logo.add_theme_font_size_override("normal_font_size", 50)
	logo.text = "[color=#f4f1ea]DUST[/color] [color=#ff5a2c]TRAIL[/color]"
	brand.add_child(logo)
	var tag := Label.new()
	tag.text = "OFF-ROAD RACING  //  LAN CO-OP"
	tag.add_theme_font_size_override("font_size", 14)
	tag.add_theme_color_override("font_color", UiTheme.ICE)
	brand.add_child(tag)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_build_career(top)

	# ---------------- middle: navigation | showroom | event setup
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(mid)

	var left := _panel(300)
	mid.add_child(left)
	var nav := _vscroll(left)
	_quick_btn = _nav_button("QUICK RACE", true)
	_quick_btn.pressed.connect(_on_quick)
	nav.add_child(_quick_btn)
	var gbtn := _nav_button("GARAGE")
	gbtn.pressed.connect(_open_garage)
	nav.add_child(gbtn)
	var sbtn := _nav_button("SETTINGS & CONTROLS")
	sbtn.pressed.connect(func(): _settings_page.visible = true)
	nav.add_child(sbtn)
	var qbtn := _nav_button("QUIT")
	qbtn.pressed.connect(func(): get_tree().quit())
	nav.add_child(qbtn)
	nav.add_child(HSeparator.new())
	nav.add_child(UiTheme.heading("CHALLENGES"))
	_career_list = UiTheme.muted("", 16)
	nav.add_child(_career_list)
	Profile.changed.connect(_refresh_career)
	_refresh_career()

	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(gap)

	var right := _panel(440)
	mid.add_child(right)
	var rbox := VBoxContainer.new()
	right.add_child(rbox)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rbox.add_child(tabs)

	var play_p := MarginContainer.new()
	play_p.name = "EVENT"
	tabs.add_child(play_p)
	var host := _vscroll(play_p)
	host.add_child(UiTheme.heading("GAME MODE"))
	var seg := HBoxContainer.new()
	host.add_child(seg)
	var grp := ButtonGroup.new()
	var modes := [["free", "FREE ROAM", "Open world: hunt beacons, claim falling airdrops, clear drift zones, set speed-trap records, jump ramps"], ["race", "RACE", "Checkpoint laps on a graded road. Alone? AI racers join you."], ["crown", "CROWN", "Crown Chase: hold the crown to score, ram the holder to steal it. Needs 2+ players."]]
	for md in modes:
		var mb := Button.new()
		mb.text = md[1]
		mb.tooltip_text = md[2]
		mb.toggle_mode = true
		mb.theme_type_variation = "CompactButton"
		mb.button_group = grp
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 40)
		var key: String = md[0]
		mb.toggled.connect(func(on): if on: _set_mode(key))
		seg.add_child(mb)
		if key == "free":
			_btn_free = mb
		elif key == "race":
			_btn_race = mb
		else:
			_btn_crown = mb
	host.add_child(UiTheme.heading("WORLD"))
	var map_grid := GridContainer.new()
	map_grid.columns = 2
	map_grid.add_theme_constant_override("h_separation", 8)
	map_grid.add_theme_constant_override("v_separation", 8)
	host.add_child(map_grid)
	var map_grp := ButtonGroup.new()
	for mi in Maps.MAPS.size():
		var mb2 := Button.new()
		mb2.text = str(Maps.MAPS[mi]["name"])
		mb2.toggle_mode = true
		mb2.button_group = map_grp
		mb2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb2.custom_minimum_size = Vector2(0, 46)
		mb2.toggled.connect(func(on): if on: _set_map(mi))
		map_grid.add_child(mb2)
		_map_btns.append(mb2)
	_map_desc = UiTheme.muted("", 16)
	_map_desc.custom_minimum_size = Vector2(0, 40)
	host.add_child(_map_desc)
	var opts := HBoxContainer.new()
	host.add_child(opts)
	var sl := Label.new()
	sl.text = "SEED"
	sl.add_theme_color_override("font_color", UiTheme.ICE)
	opts.add_child(sl)
	_seed_edit = LineEdit.new()
	_seed_edit.text = "1337"
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_edit.tooltip_text = "Same seed = same world"
	opts.add_child(_seed_edit)
	var daily := Button.new()
	daily.text = "DAILY"
	daily.theme_type_variation = "CompactButton"
	daily.tooltip_text = "Today's shared seed: everyone who picks DAILY gets the same world and can compare times"
	daily.pressed.connect(func():
		var dt := Time.get_date_dict_from_system()
		_seed_edit.text = str(dt["year"] * 10000 + dt["month"] * 100 + dt["day"]))
	opts.add_child(daily)
	_laps_box = HBoxContainer.new()
	host.add_child(_laps_box)
	var ll := Label.new()
	ll.text = "LAPS"
	ll.add_theme_color_override("font_color", UiTheme.ICE)
	_laps_box.add_child(ll)
	_laps_spin = SpinBox.new()
	_laps_spin.min_value = 1
	_laps_spin.max_value = 9
	_laps_spin.value = 2
	_laps_spin.custom_minimum_size = Vector2(120, 0)
	_laps_box.add_child(_laps_spin)

	var join_p := MarginContainer.new()
	join_p.name = "JOIN"
	tabs.add_child(join_p)
	var join := VBoxContainer.new()
	join_p.add_child(join)
	join.add_child(UiTheme.heading("GAMES ON THIS NETWORK"))
	_host_list = ItemList.new()
	_host_list.custom_minimum_size = Vector2(0, 100)
	_host_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host_list.item_activated.connect(func(_i): _on_join_selected())
	join.add_child(_host_list)
	var jb := _nav_button("JOIN SELECTED", true)
	jb.pressed.connect(_on_join_selected)
	join.add_child(jb)
	join.add_child(UiTheme.heading("OR CONNECT BY IP"))
	var ip_row := HBoxContainer.new()
	join.add_child(ip_row)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "host IP, e.g. 192.168.1.20"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_edit)
	var ip_btn := Button.new()
	ip_btn.text = "JOIN"
	ip_btn.pressed.connect(_on_join_ip)
	ip_row.add_child(ip_btn)

	# start buttons are pinned under the tabs so they can never scroll out of reach
	var hrow := HBoxContainer.new()
	rbox.add_child(hrow)
	_solo_btn = _nav_button("SOLO vs AI", true)
	_solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solo_btn.pressed.connect(_on_solo)
	hrow.add_child(_solo_btn)
	_host_btn = _nav_button("HOST LAN", true)
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.pressed.connect(_on_host)
	hrow.add_child(_host_btn)
	tabs.tab_changed.connect(func(i: int): hrow.visible = (i == 0))

	# ---------------- bottom bar: driver, truck, network
	var bottom := PanelContainer.new()
	page.add_child(bottom)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	bottom.add_child(foot)
	var dl := Label.new()
	dl.text = "DRIVER"
	dl.add_theme_color_override("font_color", UiTheme.ICE)
	foot.add_child(dl)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.text = str(Settings.v("player_name"))
	_name_edit.text_changed.connect(func(t: String): Settings.set_v("player_name", t.strip_edges() if t.strip_edges() != "" else "Driver"))
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(190, 0)
	foot.add_child(_name_edit)
	_truck_name = Label.new()
	_truck_name.add_theme_font_override("font", UiTheme.display_font())
	_truck_name.add_theme_font_size_override("font_size", 28)
	foot.add_child(_truck_name)
	_truck_paint = Label.new()
	_truck_paint.add_theme_color_override("font_color", UiTheme.MUTED)
	foot.add_child(_truck_paint)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_theme_color_override("font_color", Color("ffb08a"))
	foot.add_child(_status)
	var ips := Label.new()
	var host_ips := Net.local_ips()
	ips.text = "v%s   THIS PC  " % Net.VERSION + (host_ips[0] if host_ips.size() > 0 else "no network")
	ips.tooltip_text = "  /  ".join(host_ips)
	ips.mouse_filter = Control.MOUSE_FILTER_PASS
	ips.add_theme_color_override("font_color", UiTheme.MUTED)
	ips.add_theme_font_size_override("font_size", 16)
	foot.add_child(ips)

	_btn_free.set_pressed_no_signal(true)
	(_map_btns[0] as Button).set_pressed_no_signal(true)
	_set_mode("free")
	_set_map(0)


func _build_settings_page() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_settings_page = Control.new()
	_settings_page.theme = UiTheme.make_theme()
	UiTheme.full_rect(_settings_page)
	_settings_page.visible = false
	layer.add_child(_settings_page)
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.022, 0.035, 0.97)
	UiTheme.full_rect(bg)
	_settings_page.add_child(bg)
	var center := CenterContainer.new()
	UiTheme.full_rect(center)
	_settings_page.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 640)
	center.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var t := Label.new()
	t.text = "SETTINGS & CONTROLS"
	t.add_theme_font_override("font", UiTheme.display_font())
	t.add_theme_font_size_override("font_size", 34)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(120, 42)
	back.pressed.connect(func(): _settings_page.visible = false)
	head.add_child(back)
	var body := _vscroll(box)
	var ui := SettingsUI.new()
	ui.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(ui)


func _build_garage() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_garage = GarageScript.new()
	_garage.visible = false
	_garage.closed.connect(_close_garage)
	layer.add_child(_garage)


func _set_map(i: int) -> void:
	_map_idx = i
	_map_desc.text = str(Maps.MAPS[i]["desc"])


func _set_mode(m: String) -> void:
	_mode = m
	_laps_box.visible = (m == "race")
	# the AI race only exists in race mode; the other modes start as a (LAN-joinable) host game
	_solo_btn.visible = (m == "race")
	_host_btn.text = {"race": "HOST LAN", "free": "START FREE ROAM", "crown": "HOST CROWN"}[m]
	_quick_btn.text = {"race": "QUICK RACE", "free": "FREE ROAM", "crown": "CROWN CHASE"}[m]


func _on_quick() -> void:
	if _mode == "race":
		_on_solo()
	else:
		_on_host()


## Profile chip in the top bar: level, cash, XP progress.
func _build_career(parent: Control) -> void:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	_career_lbl = Label.new()
	_career_lbl.add_theme_font_size_override("font_size", 19)
	_career_lbl.add_theme_color_override("font_color", UiTheme.SAND)
	v.add_child(_career_lbl)
	_career_bar = ProgressBar.new()
	_career_bar.show_percentage = false
	_career_bar.min_value = 0.0
	_career_bar.max_value = 1.0
	_career_bar.custom_minimum_size = Vector2(260, 7)
	v.add_child(_career_bar)


func _refresh_career() -> void:
	if _career_lbl == null or _career_list == null:
		return
	_career_lbl.text = "LEVEL %d      $%d      %d XP" % [Profile.level(), Profile.cash, Profile.xp]
	_career_bar.value = Profile.level_progress()
	var lines: Array = []
	for c in Profile.challenges["list"]:
		var d: Dictionary = c
		var mark := "\u2713" if bool(d["done"]) else "\u25cb"
		var prog := "" if bool(d["done"]) else "   (%d / %d)" % [int(float(d["prog"])), int(d["target"])]
		lines.append("%s  %s%s" % [mark, str(d["text"]), prog])
	_career_list.text = "\n".join(lines)


func _on_solo() -> void:
	var seed_v := int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1337
	var laps := int(_laps_spin.value)
	_quick_start = true
	var err := Net.host_game(_pname(), seed_v, "race", laps, _map_idx)
	Net.ai_race = err == OK
	if err != OK:
		_quick_start = false
		_set_status("Could not host (error %d). Is the game already running on this PC?" % err)


func _open_garage() -> void:
	_menu.visible = false
	_garage.open()


func _close_garage() -> void:
	_garage.visible = false
	if not Net.in_game:
		_menu.visible = true
	_update_truck_card()


func _update_truck_card() -> void:
	_truck_name.text = str(TruckDefs.get_def(Net.my_truck)["name"])
	_truck_paint.text = "custom paint" if Profile.looks.has(str(Net.my_truck)) else "%s paint" % TruckDefs.COLOR_NAMES[Net.my_color]
	_menu_preview.show_truck(Net.my_truck, Net.my_color)


func _pname() -> String:
	var n := _name_edit.text.strip_edges()
	n = n if n != "" else "Driver"
	Settings.set_v("player_name", n)
	return n


func _set_status(msg: String) -> void:
	_status.text = msg


func _on_host() -> void:
	var seed_v := int(_seed_edit.text) if _seed_edit.text.is_valid_int() else 1337
	var laps := int(_laps_spin.value) if _mode == "race" else 3
	var err := Net.host_game(_pname(), seed_v, _mode, laps, _map_idx)
	if err != OK:
		_set_status("Could not host (error %d). Is the game already running on this PC?" % err)


func _on_join_selected() -> void:
	var sel := _host_list.get_selected_items()
	if sel.is_empty() or _host_list.get_item_metadata(sel[0]) == null:
		_set_status("Pick a game from the list first, or type the host's IP.")
		return
	_join(str(_host_list.get_item_metadata(sel[0])))


func _on_join_ip() -> void:
	var ip := _ip_edit.text.strip_edges()
	if ip == "":
		_set_status("Type the host's IP address first.")
		return
	_join(ip)


func _join(ip: String) -> void:
	_status.add_theme_color_override("font_color", UiTheme.MUTED)
	_set_status("Connecting to %s ..." % ip)
	var err := Net.join_game(ip, _pname())
	if err != OK:
		_status.add_theme_color_override("font_color", Color("ff8d6a"))
		_set_status("Could not start the connection (error %d)." % err)


func _refresh_hosts() -> void:
	if _host_list == null:
		return
	_host_list.clear()
	if Net.found_hosts.is_empty():
		var i := _host_list.add_item("Searching for games on this network...")
		_host_list.set_item_disabled(i, true)
		_host_list.set_item_custom_fg_color(i, UiTheme.MUTED)
		return
	for ip in Net.found_hosts.keys():
		var h: Dictionary = Net.found_hosts[ip]
		var ver_txt := "" if str(h.get("ver", "")) == Net.VERSION else "    (build %s - same folder version recommended)" % str(h.get("ver", "?"))
		var i := _host_list.add_item("%s's game    %d/%d players    %s%s" % [h["name"], h["players"], h["max"], ip, ver_txt])
		_host_list.set_item_metadata(i, ip)


func _on_game_started(_seed: int) -> void:
	if _quick_start:
		_quick_start = false
		get_tree().create_timer(2.5).timeout.connect(func():
			if Net.in_game and Net.is_host:
				Net.host_start_race())
	Music.play_theme(str(Maps.get_map(Net.map_idx)["name"]))
	_menu.visible = false
	_garage.visible = false
	Net.stop_listening()
	if _world != null:
		_world.queue_free()
	_world = Node3D.new()
	_world.name = "World"
	_world.set_script(load("res://scripts/world.gd"))
	var t_build := Time.get_ticks_msec()
	add_child(_world)   # world.gd builds terrain / props / HUD synchronously in _ready
	_world.leave_requested.connect(func(): _back_to_menu(""))
	if _perf_frames > 0:
		print("PERF build_ms=", Time.get_ticks_msec() - t_build)
		_perf_tree()
		_perf_run()


func _back_to_menu(msg: String, is_error: bool = false) -> void:
	if _world != null:
		_world.queue_free()
		_world = null
	Net.leave()
	Music.intensity = 0.42
	Music.duck_target = 1.0
	Music.play_theme("menu")
	_menu.visible = true
	_garage.visible = false
	_status.add_theme_color_override("font_color", Color("ff8d6a") if is_error else UiTheme.MUTED)
	_set_status(msg)
	Net.start_listening()
	_refresh_hosts()
	if Net.selftest_seconds > 0.0:
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		Settings.set_v("fullscreen", not bool(Settings.v("fullscreen")))
	elif event.is_action_pressed("screenshot"):
		var dir := "user://screenshots"
		DirAccess.make_dir_recursive_absolute(dir)
		var path := "%s/dusttrail_%s.png" % [dir, Time.get_datetime_string_from_system().replace(":", "-")]
		get_viewport().get_texture().get_image().save_png(path)
	elif event.is_action_pressed("pause") and not Net.in_game:
		if _settings_page.visible:
			_settings_page.visible = false
		elif _garage.visible:
			_close_garage()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# tidy shutdown: free the running game (sounds, particles, network) before quitting
		if _world != null:
			_world.queue_free()
			_world = null
		Net.leave()
		await get_tree().process_frame
		get_tree().quit()


# ------------------------------------------------------------------ perf probe (dev):  --perf=<physics frames>
var _perf_frames := 0


func _perf_run() -> void:
	const ProfK := preload("res://scripts/prof.gd")
	ProfK.on = true
	var samples := 0
	var proc := 0.0
	var phys := 0.0
	var dc := 0.0
	var objs := 0.0
	var prims := 0.0
	var f0 := Engine.get_physics_frames()
	var warm := 120
	var wall0 := 0
	while Engine.get_physics_frames() - f0 < _perf_frames + warm:
		await get_tree().process_frame
		if Engine.get_physics_frames() - f0 > warm:
			if samples == 0:
				wall0 = Time.get_ticks_usec()
			samples += 1
			proc += Performance.get_monitor(Performance.TIME_PROCESS)
			phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
			prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var n := maxf(1.0, float(samples))
	print("PERF wall_ms_per_frame=%.1f" % ((Time.get_ticks_usec() - wall0) / 1000.0 / n))
	print("PERF frames=%d  script_process=%.3f ms  physics_process=%.3f ms  draw_calls=%.0f  objects=%.0f  prims=%.0f  nodes=%d  mem=%.0f MB  vram=%.0f MB" % [
		samples, proc / n * 1000.0, phys / n * 1000.0, dc / n, objs / n, prims / n,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	ProfK.report(samples)
	get_tree().quit()


## Dev: triangle budget per node group (no culling considered) - shows what dominates the primitive count.
func _perf_tree() -> void:
	var groups: Dictionary = {}
	var stack: Array = [_world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var tris := 0
		var inst := 1
		var mesh: Mesh = null
		if n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			inst = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		elif n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		tris = mesh.get_faces().size() / 3
		var key := "%s/%s" % [n.get_parent().name if n.get_parent() != null else "", n.name.rstrip("0123456789@")]
		if not groups.has(key):
			groups[key] = [0, 0, 0]
		groups[key][0] += tris * inst
		groups[key][1] += 1
		groups[key][2] += inst
	var keys: Array = groups.keys()
	keys.sort_custom(func(a, b): return groups[a][0] > groups[b][0])
	for k in keys.slice(0, 14):
		print("PERFTREE %-34s tris=%8d nodes=%4d instances=%6d" % [k, groups[k][0], groups[k][1], groups[k][2]])
