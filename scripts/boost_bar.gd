extends Control
## Nitro meter above the speedometer: fills as you stunt, drains while boosting.

const UiTheme := preload("res://scripts/ui_theme.gd")

var value := 1.0          # 0..1
var boosting := false
var key_text := "SHIFT"
var label := "NITRO"
var tint := UiTheme.ICE
var cooling := 0.0        # seconds of cooldown left (shown as a dim fill + number)
var _glow := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(330, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_glow = move_toward(_glow, 1.0 if boosting else 0.0, delta * 6.0)
	if visible:
		queue_redraw()


func _poly(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _draw() -> void:
	var fu := UiTheme.ui_font()
	var v := clampf(value, 0.0, 1.0)
	draw_style_box(UiTheme.box(Color(0.03, 0.045, 0.07, 0.80), 9, 0, 0, 1, UiTheme.EDGE), Rect2(0, 0, 330, 34))
	draw_colored_polygon(_poly(12, 21, 306, 7), Color(1, 1, 1, 0.1))
	var col := tint.lerp(Color.WHITE, _glow * 0.5)
	if (v < 0.2 and not boosting) or cooling > 0.0:
		col = Color(0.95, 0.3, 0.25) if cooling <= 0.0 else Color(0.6, 0.62, 0.7)
	if v > 0.002:
		draw_colored_polygon(_poly(12, 21, 306.0 * v, 7), col)
	if _glow > 0.01:
		draw_colored_polygon(_poly(10, 18, 306.0 * v + 4.0, 13), Color(0.4, 0.9, 1.0, 0.25 * _glow))
	draw_string(fu, Vector2(12, 17), label if cooling <= 0.0 else "%s  %.1fs" % [label, cooling], HORIZONTAL_ALIGNMENT_LEFT, 160, 15, tint)
	if v > 0.0:
		draw_string(fu, Vector2(218, 17), "[%s]" % key_text, HORIZONTAL_ALIGNMENT_RIGHT, 100, 15, UiTheme.MUTED)
