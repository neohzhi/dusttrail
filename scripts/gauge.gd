extends Control
## Speedometer: big italic read-out over a segmented speed bar. Gear, range, surface and an rpm sliver.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Prof := preload("res://scripts/prof.gd")
const SEGS := 34
const W := 330.0
const H := 150.0

var speed_kmh := 0.0
var max_kmh := 120.0
var rpm := 0.2
var gear := 1
var low_range := false
var surface := "GRASS"
var truck := "RANGER"
var mph := false


func _init() -> void:
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	Prof.b("ui.gauge")
	_draw_impl()
	Prof.e("ui.gauge")


func _slant(x: float, y: float, w: float, h: float, k: float = 0.2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x + h * k, y), Vector2(x + w + h * k, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _draw_impl() -> void:
	var fd := UiTheme.display_font()
	var fu := UiTheme.ui_font()
	var disp := speed_kmh * (0.621371 if mph else 1.0)
	var disp_max := max_kmh * (0.621371 if mph else 1.0)
	var t := clampf(disp / disp_max, 0.0, 1.0)
	# plate
	draw_style_box(UiTheme.hud_panel(0.86), Rect2(0, 0, W, H))
	# speed number
	draw_string(fd, Vector2(20, 92), str(int(disp)), HORIZONTAL_ALIGNMENT_RIGHT, 190, 104, Color.WHITE)
	draw_string(fu, Vector2(222, 58), "MPH" if mph else "KM/H", HORIZONTAL_ALIGNMENT_LEFT, 80, 22, UiTheme.SAND)
	# gear + range
	var g := "R" if gear < 0 else str(gear)
	draw_string(fd, Vector2(222, 106), g, HORIZONTAL_ALIGNMENT_LEFT, 40, 46, UiTheme.ACCENT)
	draw_string(fu, Vector2(258, 84), "LOW" if low_range else "HIGH", HORIZONTAL_ALIGNMENT_LEFT, 56, 15, Color(1.0, 0.8, 0.4) if low_range else UiTheme.MUTED)
	draw_string(fu, Vector2(258, 99), "RANGE", HORIZONTAL_ALIGNMENT_LEFT, 56, 15, UiTheme.MUTED)
	# rpm sliver
	var rw := (W - 40.0) * clampf(rpm, 0.0, 1.0)
	draw_rect(Rect2(20, 112, W - 40.0, 3), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(20, 112, rw, 3), UiTheme.ICE.lerp(Color(1, 0.25, 0.2), smoothstep(0.78, 0.95, rpm)))
	# segmented speed bar
	var seg_w := (W - 40.0) / SEGS
	var lit := int(round(t * SEGS))
	for i in SEGS:
		var u := float(i) / float(SEGS - 1)
		var col := Color(1, 1, 1, 0.10)
		if i < lit:
			col = UiTheme.SAND.lerp(UiTheme.ACCENT, smoothstep(0.1, 0.6, u)).lerp(Color(1.0, 0.15, 0.2), smoothstep(0.75, 1.0, u))
		draw_colored_polygon(_slant(20.0 + i * seg_w, 124.0, seg_w - 2.0, 16.0, 0.0), col)
	# surface
	draw_string(fu, Vector2(34, 24), surface, HORIZONTAL_ALIGNMENT_LEFT, 150, 18, Color(1, 1, 1, 0.75))
