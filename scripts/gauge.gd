extends Control
## Round speedometer: speed arc with a rev line inside it, big read-out, gear badge, and nitro / grapple meters.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Prof := preload("res://scripts/prof.gd")
const W := 250.0
const H := 296.0
const FROM := PI * 0.75
const SWEEP := PI * 1.5

var speed_kmh := 0.0
var max_kmh := 120.0
var rpm := 0.2
var gear := 1
var low_range := false
var surface := "GRASS"
var truck := "RANGER"
var mph := false
var boost := 1.0
var boosting := false
var grapple := 1.0
var _back := UiTheme.box(Color(0.02, 0.03, 0.05, 0.6), 4, 0, 0)
var _fill := UiTheme.box(Color.WHITE, 4, 0, 0)


func _init() -> void:
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	Prof.b("ui.gauge")
	_draw_impl()
	Prof.e("ui.gauge")


func _text(font: Font, y: float, s: String, size: int, col: Color) -> void:
	draw_string_outline(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, W, size, 4, Color(0, 0, 0, 0.45))
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, W, size, col)


func _meter(y: float, v: float, col: Color, name_: String) -> void:
	var fu := UiTheme.ui_font()
	draw_string(fu, Vector2(14, y + 8), name_, HORIZONTAL_ALIGNMENT_LEFT, 70, 14, Color(1, 1, 1, 0.8))
	draw_style_box(_back, Rect2(80, y, W - 92, 8))
	if v > 0.01:
		_fill.bg_color = col
		draw_style_box(_fill, Rect2(80, y, (W - 92) * clampf(v, 0.0, 1.0), 8))


func _draw_impl() -> void:
	var fd := UiTheme.display_font()
	var fu := UiTheme.ui_font()
	var disp := speed_kmh * (0.621371 if mph else 1.0)
	var t := clampf(disp / (max_kmh * (0.621371 if mph else 1.0)), 0.0, 1.0)
	var c := Vector2(W * 0.5, 120.0)
	draw_circle(c, 114.0, Color(0.03, 0.05, 0.08, 0.52))
	draw_arc(c, 114.0, 0.0, TAU, 96, Color(1, 1, 1, 0.14), 1.5, true)
	draw_arc(c, 100.0, FROM, FROM + SWEEP, 80, Color(1, 1, 1, 0.14), 11.0, true)
	var seg := 48
	for i in int(ceil(t * seg)):
		var a0 := FROM + SWEEP * i / seg
		var a1 := minf(FROM + SWEEP * (i + 1) / seg, FROM + SWEEP * t)
		var u := float(i) / seg
		var col := Color(1.0, 0.93, 0.8).lerp(UiTheme.ACCENT, smoothstep(0.15, 0.65, u)).lerp(Color(1.0, 0.16, 0.22), smoothstep(0.75, 1.0, u))
		draw_arc(c, 100.0, a0, a1 + 0.01, 3, col, 11.0, true)
	for i in 11:
		var a := FROM + SWEEP * i / 10.0
		var d := Vector2.from_angle(a)
		draw_line(c + d * 86.0, c + d * (91.0 if i % 5 != 0 else 93.0), Color(1, 1, 1, 0.55), 1.5, true)
	var rev := clampf(rpm, 0.0, 1.0)
	draw_arc(c, 80.0, FROM, FROM + SWEEP * rev, 64, UiTheme.ICE.lerp(Color(1, 0.25, 0.2), smoothstep(0.78, 0.95, rpm)), 3.0, true)
	_text(fd, c.y + 24.0, str(int(disp)), 82, Color.WHITE)
	_text(fu, c.y + 46.0, "MPH" if mph else "KM/H", 17, UiTheme.SAND)
	_text(fu, c.y - 46.0, surface, 15, Color(1, 1, 1, 0.72))
	var badge := Vector2(c.x, c.y + 88.0)
	draw_circle(badge, 23.0, Color(0.05, 0.07, 0.11, 0.95))
	draw_arc(badge, 23.0, 0.0, TAU, 40, Color(1.0, 0.8, 0.4) if low_range else UiTheme.ACCENT, 2.5, true)
	_text(fd, badge.y + 12.0, "R" if gear < 0 else str(gear), 34, Color.WHITE)
	_meter(248.0, boost, UiTheme.ICE.lightened(0.3 if boosting else 0.0), "NITRO")
	_meter(272.0, grapple, UiTheme.SAND, "GRAPPLE")
