extends RefCounted
## Shared look for the menu, garage and HUD.

const BG := Color("07080d")
const PANEL := Color(0.035, 0.05, 0.075, 0.92)
const PANEL2 := Color("141b28")
const PANEL3 := Color("1f2939")
const LINE := Color("2b3a50")
const EDGE := Color(0.247, 0.847, 1.0, 0.30)   # the cyan hairline every panel carries
const ACCENT := Color("ff5a2c")        # flare: the one hot colour
const ACCENT_DK := Color("d23d14")
const SAND := Color("ffc46b")
const TEXT := Color("f4f1ea")
const MUTED := Color("8c93a8")
const GOOD := Color("8dff5a")
const ICE := Color("3fd8ff")           # nitro / boost
const SKEW := -0.20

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


static func box(color: Color, radius: int = 10, pad_h: int = 14, pad_v: int = 8, border: int = 0, border_color: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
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


static func _button_styles(t: Theme, type: String, pad_h: int, pad_v: int) -> void:
	t.set_stylebox("normal", type, box(PANEL3, 9, pad_h, pad_v, 1, LINE))
	t.set_stylebox("hover", type, box(PANEL3.lightened(0.10), 9, pad_h, pad_v, 1, ICE))
	t.set_stylebox("pressed", type, box(Color("12404f"), 9, pad_h, pad_v, 2, ICE))
	t.set_stylebox("hover_pressed", type, box(Color("175062"), 9, pad_h, pad_v, 2, ICE))
	t.set_stylebox("disabled", type, box(PANEL2, 9, pad_h, pad_v, 1, LINE))
	t.set_stylebox("focus", type, box(Color(0, 0, 0, 0), 9, pad_h, pad_v, 2, SAND))
	t.set_color("font_color", type, TEXT)
	t.set_color("font_hover_color", type, Color.WHITE)
	t.set_color("font_pressed_color", type, Color.WHITE)
	t.set_color("font_hover_pressed_color", type, Color.WHITE)
	t.set_color("font_disabled_color", type, MUTED)


static func make_theme() -> Theme:
	var t := Theme.new()
	ThemeDB.fallback_font = ui_font()
	t.default_font = ui_font()
	t.default_font_size = 20

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "RichTextLabel", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", ui_font())
	t.set_font("bold_font", "RichTextLabel", display_font())

	# --- panels: dark glass with a cyan hairline
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 14, 18, 14, 1, EDGE))
	t.set_type_variation("InnerPanel", "PanelContainer")
	t.set_stylebox("panel", "InnerPanel", box(PANEL2, 10, 12, 10, 1, LINE))

	# --- buttons
	_button_styles(t, "Button", 16, 7)
	t.set_font_size("font_size", "Button", 20)

	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", box(ACCENT, 10, 20, 9))
	t.set_stylebox("hover", "PrimaryButton", box(ACCENT.lightened(0.14), 10, 20, 9, 2, Color.WHITE))
	t.set_stylebox("pressed", "PrimaryButton", box(ACCENT_DK, 10, 20, 9))
	t.set_stylebox("disabled", "PrimaryButton", box(PANEL3, 10, 20, 9, 1, LINE))
	t.set_stylebox("focus", "PrimaryButton", box(Color(0, 0, 0, 0), 10, 20, 9, 2, Color.WHITE))
	t.set_color("font_color", "PrimaryButton", Color("160a05"))
	t.set_color("font_hover_color", "PrimaryButton", Color("160a05"))
	t.set_color("font_pressed_color", "PrimaryButton", Color.WHITE)
	t.set_color("font_disabled_color", "PrimaryButton", MUTED)
	t.set_font("font", "PrimaryButton", display_font())
	t.set_font_size("font_size", "PrimaryButton", 26)

	t.set_type_variation("CompactButton", "Button")
	_button_styles(t, "CompactButton", 10, 6)
	t.set_font_size("font_size", "CompactButton", 18)

	t.set_type_variation("ArrowButton", "Button")
	_button_styles(t, "ArrowButton", 14, 4)
	t.set_font_size("font_size", "ArrowButton", 28)

	# --- inputs
	var le_n := box(PANEL2, 8, 12, 7, 1, LINE)
	var le_f := box(PANEL2, 8, 12, 7, 2, ICE)
	t.set_stylebox("normal", "LineEdit", le_n)
	t.set_stylebox("focus", "LineEdit", le_f)
	t.set_stylebox("read_only", "LineEdit", le_n)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", ICE)
	t.set_color("font_color", "SpinBox", TEXT)

	# --- list
	var empty := StyleBoxEmpty.new()
	t.set_stylebox("panel", "ItemList", box(PANEL2, 10, 6, 6, 1, LINE))
	t.set_stylebox("focus", "ItemList", empty)
	t.set_stylebox("selected", "ItemList", box(Color("12404f"), 6, 8, 5, 1, ICE))
	t.set_stylebox("selected_focus", "ItemList", box(Color("12404f"), 6, 8, 5, 1, ICE))
	t.set_stylebox("hovered", "ItemList", box(PANEL3, 6, 8, 5))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", Color.WHITE)
	t.set_constant("v_separation", "ItemList", 6)
	t.set_font_size("font_size", "ItemList", 20)

	# --- tabs
	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0), 0, 0, 8))
	for tn in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", tn, box(Color("12404f"), 9, 22, 6, 2, ICE))
		t.set_stylebox("tab_unselected", tn, box(PANEL3, 9, 22, 6, 1, LINE))
		t.set_stylebox("tab_hovered", tn, box(PANEL3.lightened(0.1), 9, 22, 6, 1, ICE))
		t.set_color("font_selected_color", tn, Color.WHITE)
		t.set_color("font_unselected_color", tn, TEXT)
		t.set_color("font_hovered_color", tn, Color.WHITE)
		t.set_font_size("font_size", tn, 20)
	t.set_stylebox("tab_focus", "TabContainer", empty)
	t.set_constant("h_separation", "TabBar", 8)

	# --- sliders
	t.set_stylebox("slider", "HSlider", box(PANEL3, 3, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", box(ICE, 3, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ICE.lightened(0.15), 3, 0, 3))
	var gtex := GradientTexture2D.new()
	var gg := Gradient.new()
	gg.offsets = PackedFloat32Array([0.0, 0.82, 1.0])
	gg.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	gtex.gradient = gg
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 22
	gtex.height = 22
	t.set_icon("grabber", "HSlider", gtex)
	t.set_icon("grabber_highlight", "HSlider", gtex)
	t.set_icon("grabber_disabled", "HSlider", gtex)
	# --- scrollbars
	t.set_stylebox("scroll", "VScrollBar", box(PANEL2, 4, 3, 3))
	t.set_stylebox("grabber", "VScrollBar", box(PANEL3.lightened(0.15), 4, 3, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(PANEL3.lightened(0.3), 4, 3, 3))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ICE, 4, 3, 3))
	# --- progress bars
	t.set_stylebox("background", "ProgressBar", box(PANEL3, 4, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box(ICE, 4, 0, 0))
	# --- check boxes / option buttons
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_color", "CheckButton", TEXT)
	_button_styles(t, "OptionButton", 14, 6)

	var sep := StyleBoxLine.new()
	sep.color = LINE
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 8)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	return t


## Section heading used on cards.
static func heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", ICE)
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
