extends RefCounted
## Shared look for the menu, garage and HUD.

const BG := Color("090c13")
const PANEL := Color(0.055, 0.075, 0.125, 0.88)
const PANEL2 := Color("161e2f")
const PANEL3 := Color("222d43")
const LINE := Color("2e3d5a")
const EDGE := Color(1.0, 1.0, 1.0, 0.10)        # a soft glass hairline on every panel
const ACCENT := Color("ff6a2b")         # the one hot colour
const ACCENT_DK := Color("d94f14")
const SAND := Color("ffc870")
const TEXT := Color("f5f7fb")
const MUTED := Color("9aa6bd")
const GOOD := Color("7ee787")
const ICE := Color("45d4ff")            # nitro / boost
const SKEW := 0.0               # upright, rounded controls

static var _f_display: Font
static var _f_ui: Font
static var _f_body: Font


## Fonts are read as raw bytes so the game runs straight from the folder with no editor import step.
static func _load_font(path: String) -> Font:
	var f := FontFile.new()
	f.data = FileAccess.get_file_as_bytes(path)
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


static func display_font() -> Font:
	if _f_display == null:
		_f_display = _load_font("res://fonts/BarlowCondensed-ExtraBoldItalic.ttf")
	return _f_display


static func ui_font() -> Font:
	if _f_ui == null:
		_f_ui = _load_font("res://fonts/BarlowCondensed-SemiBold.ttf")
	return _f_ui


static func body_font() -> Font:
	if _f_body == null:
		_f_body = _load_font("res://fonts/Barlow-Regular.ttf")
	return _f_body


static func box(color: Color, radius: int = 14, pad_h: int = 14, pad_v: int = 8, border: int = 0, border_color: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	if border > 0:
		s.set_border_width_all(border)
		s.border_color = border_color
	return s


static func hud_panel(alpha: float = 0.80) -> StyleBoxFlat:
	return box(Color(0.03, 0.045, 0.07, alpha), 12, 16, 10, 1, EDGE)


## Primary-style plate (name kept for older callers): a rounded button face, never skewed, so it stays inside its rect.
static func slant(color: Color, pad_h: int = 18, pad_v: int = 8, border: int = 0, border_color: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	return box(color, 9, pad_h, pad_v, border, border_color)


static func _soft(sb: StyleBoxFlat, size: int = 16, alpha: float = 0.38) -> StyleBoxFlat:
	sb.shadow_color = Color(0, 0, 0, alpha)
	sb.shadow_size = size
	sb.shadow_offset = Vector2(0, size * 0.3)
	return sb


static func _button_styles(t: Theme, type: String, pad_h: int, pad_v: int) -> void:
	t.set_stylebox("normal", type, box(Color(1, 1, 1, 0.065), 12, pad_h, pad_v, 1, Color(1, 1, 1, 0.10)))
	t.set_stylebox("hover", type, box(Color(1, 1, 1, 0.14), 12, pad_h, pad_v, 1, Color(ACCENT, 0.85)))
	t.set_stylebox("pressed", type, box(Color(ACCENT, 0.30), 12, pad_h, pad_v, 2, ACCENT))
	t.set_stylebox("hover_pressed", type, box(Color(ACCENT, 0.38), 12, pad_h, pad_v, 2, ACCENT))
	t.set_stylebox("disabled", type, box(Color(1, 1, 1, 0.03), 12, pad_h, pad_v, 1, Color(1, 1, 1, 0.05)))
	var ring := box(Color(0, 0, 0, 0), 12, pad_h, pad_v, 2, ICE)
	ring.draw_center = false
	t.set_stylebox("focus", type, ring)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, type, TEXT)
	t.set_color("font_disabled_color", type, Color(TEXT, 0.35))


static func make_theme() -> Theme:
	var t := Theme.new()
	var ui := ui_font()
	t.default_font = body_font()
	t.default_font_size = 17
	t.set_color("font_color", "Label", TEXT)

	t.set_stylebox("panel", "PanelContainer", _soft(box(PANEL, 18, 18, 16, 1, EDGE)))
	t.set_type_variation("InnerPanel", "PanelContainer")
	t.set_stylebox("panel", "InnerPanel", box(Color(1, 1, 1, 0.045), 14, 14, 12, 1, Color(1, 1, 1, 0.07)))

	for type in ["Button", "OptionButton", "MenuButton"]:
		_button_styles(t, type, 16, 9)
		t.set_font("font", type, ui)
		t.set_font_size("font_size", type, 18)
	t.set_type_variation("PrimaryButton", "Button")
	_button_styles(t, "PrimaryButton", 20, 12)
	t.set_stylebox("normal", "PrimaryButton", _soft(box(ACCENT, 12, 20, 12), 10, 0.30))
	t.set_stylebox("hover", "PrimaryButton", _soft(box(Color("ff8247"), 12, 20, 12, 2, Color(1, 1, 1, 0.65)), 14, 0.40))
	t.set_stylebox("pressed", "PrimaryButton", box(ACCENT_DK, 12, 20, 12))
	t.set_stylebox("hover_pressed", "PrimaryButton", box(ACCENT_DK, 12, 20, 12))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "PrimaryButton", Color.WHITE)
	t.set_font("font", "PrimaryButton", display_font())
	t.set_font_size("font_size", "PrimaryButton", 24)
	t.set_type_variation("CompactButton", "Button")
	_button_styles(t, "CompactButton", 10, 4)
	t.set_font_size("font_size", "CompactButton", 15)
	t.set_type_variation("ArrowButton", "Button")
	_button_styles(t, "ArrowButton", 8, 4)

	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.35), 10, 12, 8, 1, Color(1, 1, 1, 0.14)))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0.35), 10, 12, 8, 2, ICE))
	t.set_stylebox("read_only", "LineEdit", box(Color(0, 0, 0, 0.2), 10, 12, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.7))

	for type in ["CheckButton", "CheckBox"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(st, type, box(Color(1, 1, 1, 0.06 if st.begins_with("hover") else 0.0), 8, 8, 4))
		var ring := box(Color(0, 0, 0, 0), 8, 8, 4, 2, ICE)
		ring.draw_center = false
		t.set_stylebox("focus", type, ring)

	var groove := box(Color(1, 1, 1, 0.14), 4, 0, 4)
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, 4, 0, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(Color("ff8247"), 4, 0, 4))

	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0.18), 14, 16, 14))
	t.set_stylebox("tabbar_background", "TabContainer", box(Color(0, 0, 0, 0), 0, 0, 0))
	var on := box(Color(1, 1, 1, 0.10), 10, 18, 8)
	on.border_width_bottom = 3
	on.border_color = ACCENT
	t.set_stylebox("tab_selected", "TabContainer", on)
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(1, 1, 1, 0.02), 10, 18, 8))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(1, 1, 1, 0.08), 10, 18, 8))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", TEXT)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_font("font", "TabContainer", ui)
	t.set_font_size("font_size", "TabContainer", 18)

	for bar in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, box(Color(1, 1, 1, 0.04), 4, 3, 3))
		t.set_stylebox("grabber", bar, box(Color(1, 1, 1, 0.22), 4, 3, 3))
		t.set_stylebox("grabber_highlight", bar, box(Color(1, 1, 1, 0.38), 4, 3, 3))
		t.set_stylebox("grabber_pressed", bar, box(ACCENT, 4, 3, 3))

	t.set_stylebox("panel", "ItemList", box(Color(0, 0, 0, 0.28), 12, 8, 8, 1, Color(1, 1, 1, 0.08)))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", box(Color(ACCENT, 0.35), 8, 6, 4))
	t.set_stylebox("selected_focus", "ItemList", box(Color(ACCENT, 0.45), 8, 6, 4))
	t.set_color("font_color", "ItemList", TEXT)

	t.set_stylebox("background", "ProgressBar", box(Color(1, 1, 1, 0.12), 4, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, 4, 0, 0))

	t.set_stylebox("panel", "PopupMenu", _soft(box(PANEL2, 12, 8, 8, 1, EDGE)))
	t.set_stylebox("hover", "PopupMenu", box(Color(ACCENT, 0.35), 8, 6, 4))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_stylebox("panel", "TooltipPanel", box(PANEL2, 8, 10, 6, 1, EDGE))
	t.set_color("font_color", "TooltipLabel", TEXT)
	var line := StyleBoxLine.new()
	line.color = Color(1, 1, 1, 0.10)
	t.set_stylebox("separator", "HSeparator", line)
	return t


static func heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", ui_font())
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(ICE, 0.95))
	return l


static func muted(text: String, size: int = 19) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", MUTED)
	l.add_theme_font_override("font", body_font())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func full_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## A big menu entry: icon on the left, label, filled with the accent colour when it is the main action.
static func nav_button(text: String, icon_name: String, primary: bool = false, height: float = 52.0) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_override("font", display_font())
	b.add_theme_font_size_override("font_size", 28 if primary else 23)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	var states := ["normal", "hover", "pressed", "hover_pressed"]
	for st: String in states:
		var lit := st != "normal"
		var fill: Color = (Color("ff8247") if st == "hover" else (ACCENT_DK if lit else ACCENT)) if primary else Color(1, 1, 1, 0.15 if lit else 0.07)
		var sb := box(fill, 14, 62, 6, 1, Color(1, 1, 1, 0.55 if st == "hover" else 0.09))
		b.add_theme_stylebox_override(st, sb)
	var ic: Control = load("res://scripts/ui_icon.gd").new(icon_name, Color.WHITE, 26.0)
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_left = 20.0
	ic.offset_right = 46.0
	ic.offset_top = -13.0
	ic.offset_bottom = 13.0
	b.add_child(ic)
	return b
