extends Node
## Menu + game flow.

const Teardown := preload("res://scripts/teardown.gd")
const GarageScript := preload("res://scripts/garage.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Showroom := preload("res://scripts/showroom.gd")
const Maps := preload("res://scripts/maps.gd")
const Modes := preload("res://scripts/modes.gd")
const PlaySelect := preload("res://scripts/play_select.gd")
const SettingsUI := preload("res://scripts/settings_ui.gd")
const TerrainGen := preload("res://scripts/terrain_gen.gd")
const LoadingScreen := preload("res://scripts/loading_screen.gd")
const Assets := preload("res://scripts/assets.gd")
const GfxTex := preload("res://scripts/gfx_tex.gd")
const Sfx := preload("res://scripts/sfx.gd")

var _menu: Control
var _garage: Control
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _select: Control
var _cfg := {"mode": "race", "map": 0, "laps": 2, "tod": -1, "seed": 1337}
var _ev_pic: TextureRect
var _ev_mode: Label
var _ev_map: Label
var _ev_info: Label
var _career_lbl: Label
var _career_bar: ProgressBar
var _career_list: Label
var _quick_start := false
var _menu_preview: Control
var _truck_name: Label
var _truck_paint: Label
var _host_list: ItemList
var _quick_btn: Button
var _solo_btn: Button
var _host_btn: Button
var _status: Label
var _world: Node3D = null
var _quitting := false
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
	_warm_up()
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
	elif spec.begins_with("select"):
		var parts2 := spec.split(":")
		_cfg["map"] = int(parts2[1]) if parts2.size() > 1 else 0
		_open_select()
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
	elif spec.begins_with("vista"):
		# vista[:0,2]  captures the framed view of those photo spots (all of them without a list)
		Settings.data["adaptive"] = false      # capture at full quality on any machine
		Settings.dyn_scale = 1.0
		for i in 12:
			await get_tree().process_frame
		var want: Array = []
		if spec.contains(":"):
			for x in spec.get_slice(":", 1).split(","):
				want.append(int(x))
		_world.photo.open(_world._local_car)
		_world.photo._ui.visible = false
		for n in _world.vistas.spots.size():
			if not want.is_empty() and not want.has(n):
				continue
			var sp: Dictionary = _world.vistas.spots[n]
			_world.photo.set_process(false)          # hold the framed shot wherever the truck is parked
			_world.photo._cam.global_position = sp["eye"]
			_world.photo._cam.look_at(sp["look"])
			_world.photo._cam.fov = 58.0
			for i in 5:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("/tmp/shot_vista_%d.png" % n)
			print("VISTA %d %s" % [n, sp["name"]])
		get_tree().quit()
		return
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
func _vscroll(parent: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


## Home screen: navigation on the left, your career and the next event on the right, the truck in the middle.
## Everything sits in containers, so text and buttons can never overlap; multiplayer opens in its own dialog.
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
	for side: Array in [[0.0, 0.42, false], [0.62, 1.0, true]]:      # soft scrims keep text readable over the 3D view
		var grad := Gradient.new()
		grad.set_color(0, Color(0.02, 0.03, 0.06, 0.0 if side[2] else 0.86))
		grad.set_color(1, Color(0.02, 0.03, 0.06, 0.70 if side[2] else 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		var shade := TextureRect.new()
		shade.texture = gt
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.anchor_left = side[0]
		shade.anchor_right = side[1]
		shade.anchor_bottom = 1.0
		_menu.add_child(shade)
	var margin := MarginContainer.new()
	UiTheme.full_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(page)
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(mid)

	# ---- left column: brand, navigation, challenges
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(360, 0)
	left.add_theme_constant_override("separation", 8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(left)
	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 14)
	left.add_child(brand)
	for part: Array in [["DUST", UiTheme.TEXT], ["TRAIL", UiTheme.ACCENT]]:
		var word := Label.new()
		word.text = part[0]
		word.add_theme_font_override("font", UiTheme.display_font())
		word.add_theme_font_size_override("font_size", 66)
		word.add_theme_color_override("font_color", part[1])
		brand.add_child(word)
	var tag := UiTheme.heading("OFF-ROAD RACING   •   LAN CO-OP")
	left.add_child(tag)
	var top_gap := Control.new()
	top_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(top_gap)
	var play := UiTheme.nav_button("PLAY", "play", true, 60.0)
	play.pressed.connect(_open_select)
	left.add_child(play)
	_quick_btn = UiTheme.nav_button("QUICK RACE", "bolt", false, 46.0)
	_quick_btn.pressed.connect(_on_quick)
	left.add_child(_quick_btn)
	var gbtn := UiTheme.nav_button("GARAGE", "truck", false, 46.0)
	gbtn.pressed.connect(_open_garage)
	left.add_child(gbtn)
	var mbtn := UiTheme.nav_button("MULTIPLAYER", "globe", false, 46.0)
	mbtn.pressed.connect(func(): _join_modal.visible = true)
	left.add_child(mbtn)
	var sbtn := UiTheme.nav_button("SETTINGS", "gear", false, 46.0)
	sbtn.pressed.connect(func(): _settings_page.visible = true)
	left.add_child(sbtn)
	var qbtn := UiTheme.nav_button("QUIT", "power", false, 46.0)
	qbtn.pressed.connect(_quit)
	left.add_child(qbtn)
	var low_gap := Control.new()
	low_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	low_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(low_gap)

	var centre := Control.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(centre)

	# ---- right column: career, next event
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(392, 0)
	right.add_theme_constant_override("separation", 12)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(right)
	_build_career(right)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(push)
	var card := PanelContainer.new()
	right.add_child(card)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 6)
	card.add_child(ev)
	ev.add_child(UiTheme.heading("NEXT EVENT"))
	_ev_pic = TextureRect.new()
	_ev_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ev_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_ev_pic.custom_minimum_size = Vector2(0, 150)
	_ev_pic.clip_contents = true
	ev.add_child(_ev_pic)
	_ev_mode = Label.new()
	_ev_mode.add_theme_font_override("font", UiTheme.display_font())
	_ev_mode.add_theme_font_size_override("font_size", 32)
	ev.add_child(_ev_mode)
	_ev_map = UiTheme.heading("")
	ev.add_child(_ev_map)
	_ev_info = UiTheme.muted("", 15)
	ev.add_child(_ev_info)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	ev.add_child(hrow)
	_solo_btn = Button.new()
	_solo_btn.theme_type_variation = "PrimaryButton"
	_solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solo_btn.pressed.connect(_on_solo)
	hrow.add_child(_solo_btn)
	_host_btn = Button.new()
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.pressed.connect(_on_host)
	hrow.add_child(_host_btn)
	var change := Button.new()
	change.text = "Change mode or map"
	change.pressed.connect(_open_select)
	ev.add_child(change)

	# ---- footer: driver, truck, status, network
	var bottom := PanelContainer.new()
	bottom.theme_type_variation = "InnerPanel"
	page.add_child(bottom)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	bottom.add_child(foot)
	var dl := UiTheme.heading("DRIVER")
	foot.add_child(dl)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.text = str(Settings.v("player_name"))
	_name_edit.text_changed.connect(func(t: String): Settings.set_v("player_name", t.strip_edges() if t.strip_edges() != "" else "Driver"))
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(200, 0)
	foot.add_child(_name_edit)
	_truck_name = Label.new()
	_truck_name.add_theme_font_override("font", UiTheme.display_font())
	_truck_name.add_theme_font_size_override("font_size", 26)
	foot.add_child(_truck_name)
	_truck_paint = UiTheme.muted("", 15)
	_truck_paint.autowrap_mode = TextServer.AUTOWRAP_OFF
	foot.add_child(_truck_paint)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("ffb08a"))
	foot.add_child(_status)
	var ips := Label.new()
	var host_ips := Net.local_ips()
	ips.text = "v%s   THIS PC  " % Net.VERSION + (host_ips[0] if host_ips.size() > 0 else "no network")
	ips.tooltip_text = "  /  ".join(host_ips)
	ips.mouse_filter = Control.MOUSE_FILTER_PASS
	ips.add_theme_color_override("font_color", UiTheme.MUTED)
	ips.add_theme_font_size_override("font_size", 15)
	foot.add_child(ips)

	_build_join_modal()
	var picker_layer := CanvasLayer.new()
	picker_layer.layer = 7
	add_child(picker_layer)
	_select = PlaySelect.new()
	picker_layer.add_child(_select)
	_select.confirmed.connect(_on_event_chosen)
	_load_cfg()
	_apply_cfg()


var _join_modal: Control


func _build_join_modal() -> void:
	_join_modal = Control.new()
	UiTheme.full_rect(_join_modal)
	_join_modal.visible = false
	_menu.add_child(_join_modal)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.80)
	UiTheme.full_rect(dim)
	_join_modal.add_child(dim)
	var centre := CenterContainer.new()
	UiTheme.full_rect(centre)
	_join_modal.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = "MULTIPLAYER"
	title.add_theme_font_override("font", UiTheme.display_font())
	title.add_theme_font_size_override("font_size", 34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func(): _join_modal.visible = false)
	head.add_child(close)
	box.add_child(UiTheme.heading("GAMES ON THIS NETWORK"))
	_host_list = ItemList.new()
	_host_list.custom_minimum_size = Vector2(0, 170)
	_host_list.item_activated.connect(func(_i): _on_join_selected())
	box.add_child(_host_list)
	var jb := Button.new()
	jb.text = "JOIN SELECTED"
	jb.theme_type_variation = "PrimaryButton"
	jb.pressed.connect(_on_join_selected)
	box.add_child(jb)
	box.add_child(UiTheme.heading("OR CONNECT BY IP ADDRESS"))
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	box.add_child(ip_row)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "e.g. 192.168.1.20"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_edit)
	var ip_btn := Button.new()
	ip_btn.text = "Join"
	ip_btn.custom_minimum_size = Vector2(110, 0)
	ip_btn.pressed.connect(_on_join_ip)
	ip_row.add_child(ip_btn)
	var host := Button.new()
	host.text = "Host a game with the next event"
	host.pressed.connect(func():
		_join_modal.visible = false
		_on_host())
	box.add_child(host)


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


func _load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://event.cfg") == OK:
		for k in _cfg.keys():
			_cfg[k] = cf.get_value("event", k, _cfg[k])
	_cfg["map"] = clampi(int(_cfg["map"]), 0, Maps.MAPS.size() - 1)


func _apply_cfg() -> void:
	if not Net.in_game:
		TerrainGen.prebuild.call_deferred(int(_cfg["map"]), int(_cfg["seed"]))
	var m := Modes.get_mode(str(_cfg["mode"]))
	var map: Dictionary = Maps.get_map(int(_cfg["map"]))
	_ev_pic.texture = PlaySelect.thumb(int(_cfg["map"]))
	_ev_mode.text = str(m["name"]).to_upper()
	_ev_mode.add_theme_color_override("font_color", m["color"])
	_ev_map.text = str(map["name"]).to_upper()
	var laps := "%d laps   •   " % int(_cfg["laps"]) if m["laps"] else ""
	_ev_info.text = "%s%s\n%s" % [laps, PlaySelect.TODS[clampi(int(_cfg["tod"]) + 1, 0, 4)], m["goal"]]
	_solo_btn.visible = m["id"] != "crown"
	_solo_btn.text = "PLAY"
	_host_btn.text = "HOST LAN"


func _open_select() -> void:
	_select.open(_cfg, false)


func _on_event_chosen(action: String, cfg: Dictionary) -> void:
	_cfg.merge(cfg, true)
	_apply_cfg()
	var cf := ConfigFile.new()
	for k in _cfg.keys():
		cf.set_value("event", k, _cfg[k])
	cf.save("user://event.cfg")
	if action == "host":
		_on_host()
	else:
		_on_solo()


func _on_quick() -> void:
	_cfg["mode"] = "race"
	_apply_cfg()
	_on_solo()


## Career card: level, money, experience and today's challenges.
func _build_career(parent: Control) -> void:
	var p := PanelContainer.new()
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	_career_lbl = Label.new()
	_career_lbl.add_theme_font_override("font", UiTheme.display_font())
	_career_lbl.add_theme_font_size_override("font_size", 26)
	_career_lbl.add_theme_color_override("font_color", UiTheme.SAND)
	v.add_child(_career_lbl)
	_career_bar = ProgressBar.new()
	_career_bar.show_percentage = false
	_career_bar.min_value = 0.0
	_career_bar.max_value = 1.0
	_career_bar.custom_minimum_size = Vector2(0, 7)
	v.add_child(_career_bar)
	v.add_child(UiTheme.heading("CHALLENGES"))
	_career_list = UiTheme.muted("", 14)
	v.add_child(_career_list)
	Profile.changed.connect(_refresh_career)
	_refresh_career()


func _refresh_career() -> void:
	if _career_lbl == null or _career_list == null or not is_instance_valid(_career_lbl):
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


## Start the chosen event on this PC (AI rivals join the modes that need them).
func _on_solo() -> void:
	_start(str(_cfg["mode"]) != "crown" and bool(Modes.get_mode(str(_cfg["mode"]))["bots"]))


func _on_host() -> void:
	_start(false)


func _start(ai: bool) -> void:
	if _starting:
		return
	_starting = true
	var veil := _loading_veil(str(Maps.get_map(int(_cfg["map"]))["name"]))
	# let the loading card paint before the world is built
	await get_tree().process_frame
	await get_tree().process_frame
	_launch(ai)
	if not Net.in_game:
		veil.queue_free()      # hosting failed: the menu shows why
	_starting = false


func _launch(ai: bool) -> void:
	_quick_start = ai
	Net.tod_sel = int(_cfg["tod"])
	var err := Net.host_game(_pname(), int(_cfg["seed"]), str(_cfg["mode"]), int(_cfg["laps"]), int(_cfg["map"]))
	Net.ai_race = ai and err == OK
	if err != OK:
		_quick_start = false
		_set_status("Could not host (error %d). Is the game already running on this PC?" % err)


var _starting := false


var _veil: CanvasLayer


func _loading_veil(map_name: String) -> CanvasLayer:
	if _veil != null and is_instance_valid(_veil) and not _veil.is_queued_for_deletion() and not _veil.done:
		return _veil
	_veil = LoadingScreen.new()
	add_child(_veil)
	_veil.setup(map_name)
	return _veil


## While the menu is up, do the slow loading early (a little each frame) and generate the chosen map's
## terrain on a background thread, so pressing Play or Host has little left to do.
var _warm_shaders: Array = []


func _warm_up() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if Net.in_game or not is_inside_tree():
		return
	TerrainGen.prebuild(int(_cfg["map"]), int(_cfg["seed"]))
	GfxTex.mask()
	await get_tree().process_frame
	GfxTex.normal_map()
	Sfx.warm()
	await get_tree().process_frame
	for f in DirAccess.get_files_at("res://shaders"):
		if f.ends_with(".gdshader"):
			_warm_shaders.append(load("res://shaders/" + f))
	for f in DirAccess.get_files_at("res://models"):
		if Net.in_game or _quitting or not is_inside_tree():
			return
		if not f.ends_with(".glb") or f.begins_with("cockpit_") or f.begins_with("inner_"):
			continue
		await get_tree().process_frame
		var file := f.get_basename()
		if file == "rocks":
			for mesh: Mesh in Assets.meshes(file):
				Assets.hull(mesh)
				await get_tree().process_frame
		else:
			Assets.scene(file)


func _exit_tree() -> void:
	TerrainGen.shutdown()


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
	var quick := _quick_start
	_quick_start = false
	Music.play_theme(str(Maps.get_map(Net.map_idx)["name"]))
	_menu.visible = false
	_garage.visible = false
	Net.stop_listening()
	if _world != null:
		_world.queue_free()
	var veil := _loading_veil(str(Maps.get_map(Net.map_idx)["name"]))
	_world = Node3D.new()
	_world.name = "World"
	_world.set_script(load("res://scripts/world.gd"))
	var t_build := Time.get_ticks_msec()
	_world.build_progress.connect(veil.progress)
	_world.built.connect(func():
		veil.finish()
		if quick:
			get_tree().create_timer(2.5).timeout.connect(func():
				if Net.in_game and Net.is_host:
					Net.host_start_race())
		if _perf_frames > 0:
			print("PERF build_ms=", Time.get_ticks_msec() - t_build)
			_perf_tree()
			_perf_run())
	add_child(_world)   # world.gd builds itself in stages so the loading bar keeps moving
	_world.leave_requested.connect(func(): _back_to_menu(""))


func _back_to_menu(msg: String, is_error: bool = false) -> void:
	if _veil != null and is_instance_valid(_veil):
		_veil.queue_free()
		_veil = null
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
		if _join_modal.visible:
			_join_modal.visible = false
		elif _settings_page.visible:
			_settings_page.visible = false
		elif _garage.visible:
			_close_garage()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()
	elif what == NOTIFICATION_PREDELETE:
		Teardown.release(self)      # covers every way the game can end: world, garage and menu previews


## Tidy shutdown for the Quit button and the window's close button: free the running game
## (particles, network), silence every sound, and give the audio thread a moment to let go of it
## before quitting. A sound still playing at exit is reported as a leaked object.
func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	if _world != null:
		_world.queue_free()
		_world = null
	Net.leave()
	Music.set_process(false)        # or its cross-fade would start the menu theme again
	for type in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in get_tree().root.find_children("*", type, true, false):
			player.call("stop")
	await get_tree().create_timer(0.15).timeout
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
