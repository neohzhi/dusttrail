extends Control
## Garage screen. A full-screen 3D workshop (garage3d.gd) with a futuristic overlay:
##   left   - components: upgrades (Engine, Tyres, Suspension, Nitro, Winch) and customisation (body, stripes, trim, wheels, brakes, lamps, glow)
##   centre - clickable hotspot markers on the truck, camera shot bar, x-ray toggle
##   right  - context panel: tier ladder + upgrade button, or colour editor with finishes
## Used from the main menu and as an in-game overlay (G).

signal closed

const TruckDefs := preload("res://scripts/truck_defs.gd")
const TruckLook := preload("res://scripts/truck_look.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Garage3D := preload("res://scripts/garage3d.gd")
const Sfx := preload("res://scripts/sfx.gd")

const GL := Color("3fd8ff")
const PANEL_BG := Color(0.035, 0.05, 0.075, 0.86)
const UPGRADE_COMPS := ["engine", "tyres", "susp", "nitro", "winch"]
const PAINT_COMPS := ["body", "accent", "trim", "rims", "caliper", "lamps", "glow"]
const COMP_PART := {"body": "paint", "accent": "accent", "trim": "trim", "rims": "rims", "caliper": "caliper", "lamps": "lamps", "glow": "glow"}
const COMP_UP := {"engine": 0, "tyres": 1, "susp": 2, "nitro": 3, "winch": 4}
const COMP_NAME := {"engine": "ENGINE", "tyres": "TYRES", "susp": "SUSPENSION", "nitro": "NITRO", "winch": "WINCH",
	"body": "BODY PAINT", "accent": "STRIPES", "trim": "TRIM", "rims": "WHEELS", "caliper": "BRAKES", "lamps": "HEADLIGHTS", "glow": "UNDERGLOW"}
const TIER_NAMES := {
	"engine": ["Stock V6", "Cold-air intake", "Turbocharger", "Front-mount intercooler", "Race ECU & headers", "Plasma core"],
	"tyres": ["Stock all-terrain", "Mud compound", "Grippy tread", "Racing sidewall", "Deep-lug competition", "Magnetic-grip compound"],
	"susp": ["Stock coilovers", "Anti-roll bars", "Piggy-back reservoirs", "Long-travel arms", "Panhard & bracing", "Air-ride bags"],
	"nitro": ["Single bottle", "Twin bottles", "Triple bottles", "Brass manifold & purge", "Bottle warmers", "Plasma-charged tanks"],
	"winch": ["Stock winch", "Heavy-duty motor", "Synthetic rope", "Armoured guard", "Dual spool", "Magnetic grapple head"],
}
const EFFECT := {
	"engine": "+4% power and top speed",
	"tyres": "+4% grip",
	"susp": "+4% suspension stiffness, +3% steering response",
	"nitro": "-7% boost drain, +14% refill speed",
	"winch": "+12% winch energy, +6% pull speed, +15% recharge",
}
const COMP_BLURB := {
	"engine": "Power and top speed. The body goes see-through so you can watch each part go in.",
	"tyres": "Grip on dirt, sand and snow. Higher tiers add glowing compound bands to the tread.",
	"susp": "Softer landings and sharper steering over rough ground.",
	"nitro": "Bigger tank, slower burn, faster refill. The bottles sit on the truck for everyone to see.",
	"winch": "The grapple on your front bumper: more energy, faster reel-in, quicker recharge.",
}
const PRESETS := [0xed5712, 0x1761c7, 0xf2b814, 0x1f8557, 0xbd1424, 0xdcdee3, 0x121214, 0x8429ad,
	0x2fe0c3, 0xff4fa3, 0x9be32a, 0xc99a56, 0x50565e, 0x244020, 0xff8a1a, 0x6c8cff]

var bg_alpha: float = 1.0

var _truck := 1
var _look: Array = []
var _sel := "body"
var _container: SubViewportContainer
var _viewport: SubViewport
var _g3d: Node3D
var _built := false

var _truck_name: Label
var _truck_dots: HBoxContainer
var _wallet: Label
var _rows: Dictionary = {}
var _right: PanelContainer
var _right_body: VBoxContainer
var _shot_btns: Dictionary = {}
var _xray_btn: Button
var _equip_btn: Button
var _toast: Label
var _bars: Dictionary = {}
var _stage: Control
var _markers: Control
var _hover := ""
var _drag := false
var _drag_moved := 0.0
var _picker: ColorPicker
var _finish_btns: Array = []
var _hint: Label
var _upgrade_btn: Button
var _toast_tween: Tween


# ====================================================================== build
func _ready() -> void:
	theme = UiTheme.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiTheme.full_rect(self)
	visibility_changed.connect(_on_visibility)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.02, bg_alpha)
	UiTheme.full_rect(bg)
	add_child(bg)
	_container = SubViewportContainer.new()
	_container.stretch = true
	UiTheme.full_rect(_container)
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_container.add_child(_viewport)
	_build_ui()


func _build_ui() -> void:
	var vg := TextureRect.new()
	var gt := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0))
	grad.set_color(1, Color(0, 0.01, 0.02, 0.62))
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.95)
	vg.texture = gt
	vg.stretch_mode = TextureRect.STRETCH_SCALE
	vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.full_rect(vg)
	add_child(vg)
	_stage = Control.new()
	UiTheme.full_rect(_stage)
	_stage.gui_input.connect(_stage_input)
	_stage.mouse_exited.connect(func(): _set_hover(""))
	add_child(_stage)
	_markers = Control.new()
	UiTheme.full_rect(_markers)
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.draw.connect(_draw_markers)
	add_child(_markers)

	# ---- top bar
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UiTheme.box(Color(0.02, 0.03, 0.05, 0.70), 0, 28, 10))
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	top.add_child(th)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", -2)
	title_box.custom_minimum_size = Vector2(250, 0)
	th.add_child(title_box)
	var title := Label.new()
	title.text = "GARAGE"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_font_override("font", UiTheme.display_font())
	title_box.add_child(title)
	var sub := Label.new()
	sub.text = "WORKSHOP  //  BAY 01"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", GL)
	title_box.add_child(sub)
	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(sp1)
	var prev := _round_btn("<")
	prev.pressed.connect(func(): _set_truck(_truck - 1))
	th.add_child(prev)
	var tb := VBoxContainer.new()
	tb.custom_minimum_size = Vector2(300, 0)
	tb.add_theme_constant_override("separation", 0)
	th.add_child(tb)
	_truck_name = Label.new()
	_truck_name.add_theme_font_size_override("font_size", 34)
	_truck_name.add_theme_font_override("font", UiTheme.display_font())
	_truck_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tb.add_child(_truck_name)
	_truck_dots = HBoxContainer.new()
	_truck_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_truck_dots.add_theme_constant_override("separation", 6)
	tb.add_child(_truck_dots)
	var nxt := _round_btn(">")
	nxt.pressed.connect(func(): _set_truck(_truck + 1))
	th.add_child(nxt)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(sp2)
	_wallet = Label.new()
	_wallet.add_theme_font_size_override("font_size", 20)
	_wallet.add_theme_color_override("font_color", UiTheme.SAND)
	_wallet.custom_minimum_size = Vector2(190, 0)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	th.add_child(_wallet)
	var back := Button.new()
	back.text = "BACK"
	back.tooltip_text = "Esc"
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size = Vector2(130, 0)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func(): closed.emit())
	th.add_child(back)

	# ---- left panel: components
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UiTheme.box(PANEL_BG, 14, 12, 12, 1, Color(GL, 0.28)))
	left.anchor_left = 0.0
	left.anchor_right = 0.0
	left.anchor_top = 0.0
	left.anchor_bottom = 1.0
	left.offset_left = 22
	left.offset_right = 322
	left.offset_top = 92
	left.offset_bottom = -24
	add_child(left)
	var lscroll := ScrollContainer.new()
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(lscroll)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 5)
	lscroll.add_child(lv)
	lv.add_child(_section("UPGRADES", "5 parts  -  watch them fit"))
	for c in UPGRADE_COMPS:
		lv.add_child(_make_row(c))
	lv.add_child(_section("CUSTOMISE", "every part, any colour"))
	for c in PAINT_COMPS:
		lv.add_child(_make_row(c))
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(0, 6)
	lv.add_child(sep)
	lv.add_child(_section("PERFORMANCE", "with your upgrades"))
	for stat in ["Top speed", "Climbing", "Grip", "Weight"]:
		var r := HBoxContainer.new()
		var l := Label.new()
		l.text = stat
		l.add_theme_font_size_override("font_size", 15)
		l.custom_minimum_size = Vector2(96, 0)
		r.add_child(l)
		var sb := StatBar.new()
		sb.custom_minimum_size = Vector2(0, 14)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(sb)
		lv.add_child(r)
		_bars[stat] = sb
	var rand_btn := Button.new()
	rand_btn.text = "RANDOMISE LOOK"
	rand_btn.focus_mode = Control.FOCUS_NONE
	rand_btn.pressed.connect(_randomise)
	lv.add_child(rand_btn)
	var reset_btn := Button.new()
	reset_btn.text = "RESET ALL COLOURS"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_reset_all)
	lv.add_child(reset_btn)

	# ---- right panel: context
	_right = PanelContainer.new()
	_right.add_theme_stylebox_override("panel", UiTheme.box(PANEL_BG, 14, 18, 16, 1, Color(GL, 0.28)))
	_right.anchor_left = 1.0
	_right.anchor_right = 1.0
	_right.anchor_top = 0.0
	_right.anchor_bottom = 1.0
	_right.offset_left = -400
	_right.offset_right = -22
	_right.offset_top = 92
	_right.offset_bottom = -92
	_right.clip_contents = true
	add_child(_right)
	var rs := ScrollContainer.new()
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right.add_child(rs)
	_right_body = VBoxContainer.new()
	_right_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_body.add_theme_constant_override("separation", 10)
	rs.add_child(_right_body)

	# ---- bottom row: camera shots + x-ray | equip (one container, so they can never overlap)
	var row := HBoxContainer.new()
	row.anchor_left = 0.0
	row.anchor_right = 1.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = 338
	row.offset_right = -22
	row.offset_top = -78
	row.offset_bottom = -20
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", UiTheme.box(Color(0.02, 0.03, 0.05, 0.82), 12, 10, 6, 1, Color(GL, 0.25)))
	row.add_child(bottom)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	var bh := HBoxContainer.new()
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_theme_constant_override("separation", 5)
	bottom.add_child(bh)
	var cam_lbl := Label.new()
	cam_lbl.text = "CAMERA"
	cam_lbl.add_theme_font_size_override("font_size", 13)
	cam_lbl.add_theme_color_override("font_color", GL)
	bh.add_child(cam_lbl)
	cam_lbl.custom_minimum_size = Vector2(56, 0)
	for s in [["hero", "HERO"], ["front", "FRONT"], ["side", "SIDE"], ["rear", "REAR"], ["top", "TOP"]]:
		var b := Button.new()
		b.text = s[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "CompactButton"
		b.custom_minimum_size = Vector2(62, 38)
		var id: String = s[0]
		b.pressed.connect(func(): _shot(id))
		bh.add_child(b)
		_shot_btns[id] = b
	bh.add_child(VSeparator.new())
	_xray_btn = Button.new()
	_xray_btn.text = "X-RAY  [X]"
	_xray_btn.toggle_mode = true
	_xray_btn.focus_mode = Control.FOCUS_NONE
	_xray_btn.theme_type_variation = "CompactButton"
	_xray_btn.custom_minimum_size = Vector2(96, 38)
	_xray_btn.toggled.connect(_on_xray_toggled)
	bh.add_child(_xray_btn)

	# ---- equip button + hints
	_equip_btn = Button.new()
	_equip_btn.theme_type_variation = "PrimaryButton"
	_equip_btn.focus_mode = Control.FOCUS_NONE
	_equip_btn.custom_minimum_size = Vector2(300, 52)
	_equip_btn.pressed.connect(_equip)
	row.add_child(_equip_btn)
	_hint = UiTheme.muted("Drag: orbit    Wheel: zoom    Tab: next part    X: x-ray    Enter: equip", 13)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_stylebox_override("normal", UiTheme.box(Color(0.01, 0.02, 0.035, 0.66), 8, 10, 1))
	_hint.add_theme_color_override("font_color", Color(0.82, 0.86, 0.93))
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = -245
	_hint.offset_right = 205
	_hint.offset_top = -106
	_hint.offset_bottom = -84
	add_child(_hint)
	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_font_override("font", UiTheme.display_font())
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_left = -300
	_toast.offset_right = 300
	_toast.offset_top = 104
	_toast.offset_bottom = 140
	_toast.modulate.a = 0.0
	add_child(_toast)


func _round_btn(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.theme_type_variation = "ArrowButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(46, 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _section(title: String, sub: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -1)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 17)
	t.add_theme_color_override("font_color", GL)
	v.add_child(t)
	v.add_child(UiTheme.muted(sub, 12))
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 2)
	v.add_child(pad)
	return v


func _make_row(c: String) -> Control:
	var r := Row.new()
	r.comp = c
	r.title = COMP_NAME[c]
	r.is_upgrade = UPGRADE_COMPS.has(c)
	r.pressed.connect(func(): select(c))
	r.mouse_entered.connect(func(): _set_hover(c))
	r.mouse_exited.connect(func():
		if _hover == c:
			_set_hover(""))
	_rows[c] = r
	return r


func _on_xray_toggled(on: bool) -> void:
	if _g3d != null:
		_g3d.set_xray_user(1 if on else 0)


# ====================================================================== open / state
func open() -> void:
	_ensure_3d()
	_truck = Net.my_truck
	_load_look(_truck)
	_g3d.set_truck(_truck, _look, false)
	_g3d.go_shot("hero", true)
	visible = true
	_on_visibility()
	select("body")
	_refresh_all()


func _ensure_3d() -> void:
	if _built:
		return
	_built = true
	_g3d = Garage3D.new()
	_viewport.add_child(_g3d)
	_g3d.shot_changed.connect(_on_shot_changed)


func _on_visibility() -> void:
	if _viewport == null:
		return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (visible and _built) else SubViewport.UPDATE_DISABLED


func _load_look(truck: int) -> void:
	_look = TruckLook.for_player(truck, Net.my_color if truck == Net.my_truck else 0)


func _set_truck(i: int) -> void:
	_truck = posmod(i, TruckDefs.TRUCKS.size())
	_load_look(_truck)
	_g3d.set_truck(_truck, _look, true)
	_ui_sound("hover")
	select(_sel)
	_refresh_all()


func _save() -> void:
	Profile.save_look(_truck, _look)


func _sync3d() -> void:
	_g3d.look = _look.duplicate()
	_g3d.look_updated()


func _refresh_all() -> void:
	var d := TruckDefs.get_def(_truck)
	_truck_name.text = str(d["name"]).to_upper()
	for c in _truck_dots.get_children():
		c.queue_free()
	for i in TruckDefs.TRUCKS.size():
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(22 if i == _truck else 8, 4)
		dot.color = GL if i == _truck else Color(1, 1, 1, 0.25)
		_truck_dots.add_child(dot)
	_wallet.text = "LEVEL %d    $%d" % [Profile.level(), Profile.cash]
	for c in _rows.keys():
		var r: Row = _rows[c]
		if r.is_upgrade:
			var up: int = COMP_UP[c]
			r.level = Profile.up_level(_truck, up)
			var cost := Profile.up_cost(_truck, up)
			r.tag = "MAX" if cost <= 0 else "$%d" % cost
			r.can_buy = cost > 0 and Profile.cash >= cost
			r.maxed = cost <= 0
		else:
			r.swatch = TruckLook.part_color(_look, COMP_PART[c])
		r.selected = (c == _sel)
		r.queue_redraw()
	_refresh_stats()
	_refresh_equip_state()
	if _g3d != null:
		for id in _shot_btns.keys():
			(_shot_btns[id] as Button).set_pressed_no_signal(_g3d.shot_id == id)
	_markers.queue_redraw()


func _refresh_stats(next_up: int = -1) -> void:
	var d := TruckDefs.get_def(_truck)
	var bars := TruckDefs.stat_bars(d)
	var em := Profile.engine_mult(_truck)
	var gm := Profile.grip_mult(_truck)
	var cur := {"Top speed": minf(1.0, float(bars["Top speed"]) * em), "Climbing": minf(1.0, float(bars["Climbing"]) * em),
		"Grip": minf(1.0, float(bars["Grip"]) * gm), "Weight": float(bars["Weight"])}
	var nxt := cur.duplicate()
	if next_up == 0:
		nxt["Top speed"] = minf(1.0, float(bars["Top speed"]) * (em + 0.04))
		nxt["Climbing"] = minf(1.0, float(bars["Climbing"]) * (em + 0.04))
	elif next_up == 1:
		nxt["Grip"] = minf(1.0, float(bars["Grip"]) * (gm + 0.04))
	for k in _bars.keys():
		var sb: StatBar = _bars[k]
		sb.value = float(cur[k])
		sb.ghost = float(nxt[k])
		sb.queue_redraw()


# ====================================================================== selection
func select(comp: String) -> void:
	_sel = comp
	if _g3d != null:
		_g3d.ghost(0, false)
		_g3d.set_xray_user(-1)
		_g3d.go_shot(comp)
		_xray_btn.set_pressed_no_signal(_g3d.xray_on)
	for c in _rows.keys():
		(_rows[c] as Row).selected = (c == comp)
		(_rows[c] as Row).queue_redraw()
	_build_right()
	_markers.queue_redraw()


func _shot(id: String) -> void:
	_g3d.go_shot(id)
	_g3d.ghost(0, false)
	_refresh_all()


func _on_shot_changed(_id: String) -> void:
	for id in _shot_btns.keys():
		(_shot_btns[id] as Button).set_pressed_no_signal(_g3d.shot_id == id)
	_xray_btn.set_pressed_no_signal(_g3d.xray_on)


func _ui_sound(key: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_sound(key)
	p.volume_db = -10.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _toast_msg(t: String, c: Color = Color.WHITE) -> void:
	_toast.text = t
	_toast.add_theme_color_override("font_color", c)
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


# ====================================================================== right panel
func _clear_right() -> void:
	for c in _right_body.get_children():
		_right_body.remove_child(c)
		c.queue_free()
	_upgrade_btn = null
	_picker = null
	_finish_btns.clear()


func _build_right() -> void:
	_clear_right()
	if UPGRADE_COMPS.has(_sel):
		_build_upgrade_panel(_sel)
	else:
		_build_paint_panel(_sel)


func _big_title(t: String, tag: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	var tg := Label.new()
	tg.text = tag
	tg.add_theme_font_size_override("font_size", 13)
	tg.add_theme_color_override("font_color", GL)
	v.add_child(tg)
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 38)
	l.add_theme_font_override("font", UiTheme.display_font())
	v.add_child(l)
	return v


func _build_upgrade_panel(comp: String) -> void:
	var up: int = COMP_UP[comp]
	var lv := Profile.up_level(_truck, up)
	_right_body.add_child(_big_title(COMP_NAME[comp], "TIER %d / %d" % [lv, Profile.MAX_UP]))
	_right_body.add_child(UiTheme.muted(COMP_BLURB[comp], 15))
	_right_body.add_child(HSeparator.new())
	var names: Array = TIER_NAMES[comp]
	for t in range(Profile.MAX_UP + 1):
		var row := TierRow.new()
		row.tier = t
		row.title = names[t]
		row.state = 0 if t < lv else (1 if t == lv else (2 if t == lv + 1 else 3))
		_right_body.add_child(row)
	_right_body.add_child(HSeparator.new())
	_right_body.add_child(UiTheme.muted("Each tier: " + EFFECT[comp], 14))
	var cost := Profile.up_cost(_truck, up)
	_upgrade_btn = Button.new()
	_upgrade_btn.theme_type_variation = "PrimaryButton"
	_upgrade_btn.focus_mode = Control.FOCUS_NONE
	_upgrade_btn.custom_minimum_size = Vector2(0, 54)
	_upgrade_btn.add_theme_font_size_override("font_size", 24)
	_upgrade_btn.clip_text = true
	if cost <= 0:
		_upgrade_btn.text = "FULLY UPGRADED"
		_upgrade_btn.disabled = true
	elif Profile.cash < cost:
		_upgrade_btn.text = "NEED $%d MORE" % (cost - Profile.cash)
		_upgrade_btn.disabled = true
	else:
		_upgrade_btn.text = "UPGRADE  $%d" % cost
	_upgrade_btn.pressed.connect(func(): _do_upgrade(comp))
	_upgrade_btn.mouse_entered.connect(func():
		_g3d.ghost(up, true)
		_refresh_stats(up))
	_upgrade_btn.mouse_exited.connect(func():
		_g3d.ghost(up, false)
		_refresh_stats())
	_right_body.add_child(_upgrade_btn)
	_right_body.add_child(UiTheme.muted("Hover UPGRADE to preview the next part as a hologram. Space also buys.", 13))


func _do_upgrade(comp: String) -> void:
	var up: int = COMP_UP[comp]
	var before := Profile.up_level(_truck, up)
	if not Profile.buy_upgrade(_truck, up):
		_toast_msg("Not enough cash", Color(1, 0.5, 0.4))
		return
	_look[TruckLook.LV + up] = before + 1
	_save()
	_g3d.look = _look.duplicate()
	_g3d.play_upgrade(comp, before + 1, "%s  TIER %d" % [COMP_NAME[comp], before + 1])
	_toast_msg("%s  -  %s" % [COMP_NAME[comp], (TIER_NAMES[comp] as Array)[before + 1]], GL)
	var r: Row = _rows[comp]
	r.flash = 1.0
	create_tween().tween_property(r, "flash", 0.0, 1.0)
	_refresh_all()
	_build_right()


func _build_paint_panel(comp: String) -> void:
	var part: String = COMP_PART[comp]
	_right_body.add_child(_big_title(TruckLook.PART_LABEL[part], "CUSTOMISE"))
	_right_body.add_child(UiTheme.muted(TruckLook.PART_HINT[part], 14))
	if part == "paint":
		_right_body.add_child(UiTheme.heading("FINISH"))
		var fg := GridContainer.new()
		fg.columns = 3
		fg.add_theme_constant_override("h_separation", 6)
		fg.add_theme_constant_override("v_separation", 6)
		for i in TruckLook.FINISHES.size():
			var b := Button.new()
			b.text = TruckLook.FINISHES[i]
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = TruckLook.FINISH_HINT[i]
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.button_pressed = (int(_look[7]) == i)
			b.pressed.connect(func(): _set_finish(i))
			fg.add_child(b)
			_finish_btns.append(b)
		_right_body.add_child(fg)
	_right_body.add_child(UiTheme.heading("PRESETS"))
	var gridc := GridContainer.new()
	gridc.columns = 8
	gridc.add_theme_constant_override("h_separation", 5)
	gridc.add_theme_constant_override("v_separation", 5)
	for hexv in PRESETS:
		var sw := Button.new()
		var c := TruckLook.unpack(int(hexv))
		sw.custom_minimum_size = Vector2(34, 30)
		sw.focus_mode = Control.FOCUS_NONE
		sw.tooltip_text = "#" + c.to_html(false).to_upper()
		for st in ["normal", "pressed", "focus"]:
			sw.add_theme_stylebox_override(st, UiTheme.box(c, 8, 0, 0, 1, Color(1, 1, 1, 0.18)))
		sw.add_theme_stylebox_override("hover", UiTheme.box(c.lightened(0.15), 8, 0, 0, 2, Color.WHITE))
		sw.pressed.connect(func(): _set_part_color(part, c, true))
		gridc.add_child(sw)
	_right_body.add_child(gridc)
	_right_body.add_child(UiTheme.heading("COLOUR"))
	_picker = ColorPicker.new()
	_picker.picker_shape = ColorPicker.SHAPE_VHS_CIRCLE
	_picker.edit_alpha = false
	_picker.presets_visible = false
	_picker.sampler_visible = false
	_picker.color_modes_visible = false
	_picker.sliders_visible = false
	_picker.hex_visible = true
	_picker.can_add_swatches = false
	_picker.color = TruckLook.part_color(_look, part)
	_picker.color_changed.connect(func(c: Color): _set_part_color(part, c))
	_right_body.add_child(_picker)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	if part != "paint":
		var match_b := Button.new()
		match_b.text = "MATCH BODY"
		match_b.focus_mode = Control.FOCUS_NONE
		match_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		match_b.pressed.connect(func(): _set_part_color(part, TruckLook.part_color(_look, "paint"), true))
		hb.add_child(match_b)
	var rb := Button.new()
	rb.text = "RESET PART"
	rb.focus_mode = Control.FOCUS_NONE
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb.pressed.connect(func(): _reset_part(part))
	hb.add_child(rb)
	_right_body.add_child(hb)


func _set_part_color(part: String, c: Color, from_preset: bool = false) -> void:
	TruckLook.set_part(_look, part, c)
	_sync3d()
	_save()
	if from_preset:
		if _picker != null:
			_picker.color = c
		_g3d.burst_paint(_sel)
	for k in _rows.keys():
		var r: Row = _rows[k]
		if not r.is_upgrade:
			r.swatch = TruckLook.part_color(_look, COMP_PART[k])
			r.queue_redraw()
	_refresh_equip_state()


func _set_finish(i: int) -> void:
	_look[7] = i
	_sync3d()
	_save()
	for j in _finish_btns.size():
		(_finish_btns[j] as Button).set_pressed_no_signal(j == i)
	_g3d.burst_paint("body")
	_ui_sound("click")
	_refresh_equip_state()


func _reset_part(part: String) -> void:
	var d := TruckLook.default_look(Net.my_color if _truck == Net.my_truck else 0)
	var idx: int = TruckLook.PARTS.find(part)
	_look[idx] = d[idx]
	if part == "paint":
		_look[7] = 0
	_sync3d()
	_save()
	_build_right()
	_refresh_all()


func _reset_all() -> void:
	var d := TruckLook.default_look(Net.my_color if _truck == Net.my_truck else 0)
	for i in 8:
		_look[i] = d[i]
	_sync3d()
	_save()
	_toast_msg("Colours reset", GL)
	_build_right()
	_refresh_all()


func _randomise() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var hue := rng.randf()
	TruckLook.set_part(_look, "paint", Color.from_hsv(hue, rng.randf_range(0.55, 0.95), rng.randf_range(0.55, 0.95)))
	TruckLook.set_part(_look, "accent", Color.from_hsv(fmod(hue + rng.randf_range(0.3, 0.6), 1.0), rng.randf_range(0.0, 0.8), rng.randf_range(0.8, 1.0)))
	TruckLook.set_part(_look, "trim", Color.from_hsv(hue, rng.randf_range(0.0, 0.25), rng.randf_range(0.04, 0.2)))
	TruckLook.set_part(_look, "rims", Color.from_hsv(fmod(hue + 0.5, 1.0), rng.randf_range(0.0, 0.5), rng.randf_range(0.25, 0.9)))
	TruckLook.set_part(_look, "caliper", Color.from_hsv(rng.randf(), 0.9, 0.9))
	TruckLook.set_part(_look, "glow", Color.from_hsv(rng.randf(), 0.85, 1.0))
	_look[7] = rng.randi_range(0, TruckLook.FINISHES.size() - 1)
	_sync3d()
	_save()
	_g3d.go_shot("hero")
	_g3d.burst_paint("body")
	_toast_msg("New look", GL)
	_build_right()
	_refresh_all()


func _refresh_equip_state() -> void:
	var equipped := (_truck == Net.my_truck and _look == Net.my_look)
	_equip_btn.text = "EQUIPPED  -  CLOSE" if equipped else "EQUIP & EXIT"


func _equip() -> void:
	var best := 0
	var bd := 9.0
	var pc := TruckLook.unpack(int(_look[0]))
	for i in TruckDefs.COLORS.size():
		var c: Color = TruckDefs.COLORS[i]
		var dd := absf(c.r - pc.r) + absf(c.g - pc.g) + absf(c.b - pc.b)
		if dd < bd:
			bd = dd
			best = i
	Net.set_loadout(_truck, best, _look)
	_save()
	closed.emit()


# ====================================================================== stage interaction (orbit / zoom / hotspots)
func _stage_input(e: InputEvent) -> void:
	if _g3d == null:
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_g3d.zoom(1.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_g3d.zoom(-1.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_drag = true
				_drag_moved = 0.0
				if mb.double_click:
					_g3d.go_shot(_g3d.shot_id)
			else:
				if _drag and _drag_moved < 6.0 and mb.button_index == MOUSE_BUTTON_LEFT:
					var hit := _marker_at(mb.position)
					if hit != "":
						select(hit)
				_drag = false
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _drag:
			_drag_moved += mm.relative.length()
			_g3d.orbit(mm.relative.x, mm.relative.y)
		else:
			_set_hover(_marker_at(mm.position))
			_stage.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover != "" else Control.CURSOR_ARROW


func _marker_at(p: Vector2) -> String:
	var best := ""
	var bd := 26.0
	for c in _rows.keys():
		var m: Array = _g3d.marker_screen(c)
		var d: float = (m[0] as Vector2).distance_to(p)
		if d < bd and float(m[1]) > 0.25:
			bd = d
			best = c
	return best


func _set_hover(c: String) -> void:
	if c == _hover:
		return
	_hover = c
	if c != "":
		_ui_sound("hover")
	for k in _rows.keys():
		(_rows[k] as Row).hovered_ext = (k == c)
		(_rows[k] as Row).queue_redraw()
	_markers.queue_redraw()


func _process(_delta: float) -> void:
	if not visible or _g3d == null:
		return
	_markers.queue_redraw()
	if Input.is_key_pressed(KEY_LEFT):
		_g3d.orbit(-3.0, 0)
	if Input.is_key_pressed(KEY_RIGHT):
		_g3d.orbit(3.0, 0)
	if Input.is_key_pressed(KEY_UP):
		_g3d.zoom(0.25)
	if Input.is_key_pressed(KEY_DOWN):
		_g3d.zoom(-0.25)


func _draw_markers() -> void:
	if _g3d == null or not _g3d.is_inside_tree() or _g3d.body == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var font := UiTheme.ui_font()
	for c in _rows.keys():
		var m: Array = _g3d.marker_screen(c)
		var p: Vector2 = m[0]
		var f: float = m[1]
		if p.x < -500:
			continue
		var sel: bool = (c == _sel)
		var hov: bool = (c == _hover)
		var col := UiTheme.ACCENT if UPGRADE_COMPS.has(c) else GL
		var a := (0.95 if (sel or hov) else 0.55) * clampf(f * 1.4, 0.15, 1.0)
		var r := 10.0 + (3.0 if hov else 0.0) + (2.0 * sin(t * 4.0) if sel else 0.0)
		_markers.draw_circle(p, r + 6.0, Color(col, 0.10 * a))
		_markers.draw_arc(p, r, 0.0, TAU, 28, Color(col, a), 2.0, true)
		_markers.draw_circle(p, 3.5 if not sel else 5.0, Color(1, 1, 1, a))
		if sel:
			_markers.draw_arc(p, r + 8.0, t * 2.0, t * 2.0 + PI * 1.2, 20, Color(col, a * 0.8), 2.0, true)
		if hov or sel:
			var label: String = COMP_NAME[c]
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			var bx := Rect2(p + Vector2(18, -13), Vector2(tw + 18, 26))
			_markers.draw_rect(bx, Color(0.02, 0.04, 0.06, 0.88))
			_markers.draw_rect(Rect2(bx.position, Vector2(3, 26)), col)
			_markers.draw_string(font, bx.position + Vector2(10, 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	var ke := event as InputEventKey
	var k: Key = ke.keycode
	var all: Array = UPGRADE_COMPS + PAINT_COMPS
	match k:
		KEY_ESCAPE:
			closed.emit()
		KEY_ENTER, KEY_KP_ENTER:
			_equip()
		KEY_TAB:
			var i := all.find(_sel)
			select(all[posmod(i + (-1 if ke.shift_pressed else 1), all.size())])
		KEY_Q, KEY_BRACKETLEFT:
			_set_truck(_truck - 1)
		KEY_E, KEY_BRACKETRIGHT:
			_set_truck(_truck + 1)
		KEY_X:
			_xray_btn.button_pressed = not _xray_btn.button_pressed
		KEY_F, KEY_HOME:
			_g3d.go_shot(_g3d.shot_id)
		KEY_SPACE:
			if UPGRADE_COMPS.has(_sel):
				_do_upgrade(_sel)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			select(UPGRADE_COMPS[int(k) - int(KEY_1)])
		KEY_6, KEY_7, KEY_8, KEY_9:
			select(PAINT_COMPS[int(k) - int(KEY_6)])
		KEY_0:
			select(PAINT_COMPS[4])
		_:
			return
	get_viewport().set_input_as_handled()


# ====================================================================== custom controls
class Row extends Button:
	var comp := ""
	var title := ""
	var is_upgrade := true
	var level := 0
	var tag := ""
	var can_buy := false
	var maxed := false
	var swatch := Color.WHITE
	var selected := false
	var hovered_ext := false
	var flash := 0.0

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 46)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _process(_d: float) -> void:
		if flash > 0.0:
			queue_redraw()

	func _draw() -> void:
		var hov := is_hovered() or hovered_ext
		var bg := Color(0.10, 0.13, 0.18, 0.75)
		if selected:
			bg = Color(0.10, 0.28, 0.36, 0.92)
		elif hov:
			bg = Color(0.13, 0.18, 0.25, 0.9)
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		var acc := Color("ff5a2c") if is_upgrade else Color("3fd8ff")
		draw_rect(Rect2(0, 0, 4 if selected else 2, size.y), acc if (selected or hov) else Color(acc, 0.45))
		if flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, flash * 0.35))
		var f: Font = UiTheme.ui_font()
		draw_string(f, Vector2(16, 20 if is_upgrade else 29), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		if is_upgrade:
			for i in 5:
				draw_rect(Rect2(16 + i * 15, 29, 11, 6), Color("3fd8ff") if i < level else Color(1, 1, 1, 0.16))
			var tc := Color(0.55, 1.0, 0.45) if can_buy else (Color(0.6, 0.65, 0.75) if maxed else Color(0.95, 0.55, 0.45))
			var tw := f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string(f, Vector2(size.x - tw - 14, 28), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tc)
		else:
			draw_circle(Vector2(size.x - 26, size.y * 0.5), 11, Color(0, 0, 0, 0.5))
			draw_circle(Vector2(size.x - 26, size.y * 0.5), 9, swatch)


class TierRow extends Control:
	var tier := 0
	var title := ""
	var state := 3    # 0 owned, 1 installed, 2 next, 3 locked

	func _init() -> void:
		custom_minimum_size = Vector2(0, 34)

	func _draw() -> void:
		var f: Font = UiTheme.ui_font()
		var cy := size.y * 0.5
		var acc := Color("3fd8ff")
		if state == 2:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.35, 0.17, 0.14))
			draw_rect(Rect2(0, 0, 3, size.y), Color("ff5a2c"))
		elif state == 1:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.3, 0.4, 0.55))
		var cc := acc if state <= 1 else (Color("ff5a2c") if state == 2 else Color(1, 1, 1, 0.22))
		draw_circle(Vector2(18, cy), 9, Color(0, 0, 0, 0.5))
		if state <= 1:
			draw_circle(Vector2(18, cy), 7, cc)
		else:
			draw_arc(Vector2(18, cy), 7, 0, TAU, 20, cc, 2.0, true)
			draw_string(f, Vector2(14.5, cy + 4), str(tier), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cc)
		var col := Color.WHITE if state <= 2 else Color(1, 1, 1, 0.45)
		draw_string(f, Vector2(38, cy + 6), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
		var tg := "INSTALLED" if state == 1 else ("NEXT" if state == 2 else "")
		if tg != "":
			var tw := f.get_string_size(tg, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(f, Vector2(size.x - tw - 8, cy + 5), tg, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, acc if state == 1 else Color("ff5a2c"))


class StatBar extends Control:
	var value := 0.0
	var ghost := 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.08))
		if ghost > value:
			draw_rect(Rect2(0, 0, size.x * ghost, size.y), Color(0.3, 1.0, 0.5, 0.55))
		draw_rect(Rect2(0, 0, size.x * value, size.y), Color("3fd8ff"))
