extends Control
## Screen-space arrow that points toward the next target (relative to the camera).

const UiTheme := preload("res://scripts/ui_theme.gd")

var angle: float = 0.0     # radians, clockwise from "straight ahead"
var label: String = ""
var active: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(150, 112)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if not active:
		return
	var c := Vector2(75, 44)
	draw_circle(c, 40.0, Color(0.03, 0.035, 0.06, 0.7))
	draw_arc(c, 40.0, 0.0, TAU, 48, Color(UiTheme.GOOD, 0.9), 2.5)
	draw_set_transform(c, angle, Vector2.ONE)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -30), Vector2(20, 20), Vector2(0, 8), Vector2(-20, 20)]), UiTheme.GOOD)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var f := UiTheme.display_font()
	draw_string_outline(f, Vector2(0, 104), label, HORIZONTAL_ALIGNMENT_CENTER, 150, 30, 6, Color(0, 0, 0, 0.9))
	draw_string(f, Vector2(0, 104), label, HORIZONTAL_ALIGNMENT_CENTER, 150, 30, Color.WHITE)
