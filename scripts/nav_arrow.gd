extends Control
## Screen-space arrow that points toward the next target (relative to the camera).

const UiTheme := preload("res://scripts/ui_theme.gd")
const HudDraw := preload("res://scripts/hud_draw.gd")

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
	HudDraw.shadow(self, c, 30.0, 1.0)
	draw_circle(c, 30.0, HudDraw.GLASS)
	draw_arc(c, 30.0, 0.0, TAU, 48, Color(1, 1, 1, 0.14), 1.5, true)
	# a lit slice of the rim and two stacked chevrons both point the way to the gate
	draw_arc(c, 30.0, angle - PI * 0.5 - 0.45, angle - PI * 0.5 + 0.45, 16, UiTheme.GOOD, 3.5, true)
	var u := Vector2.from_angle(angle - PI * 0.5)
	HudDraw.chevron(self, c + u * 8.0, angle - PI * 0.5, 10.0, UiTheme.GOOD, 4.0)
	HudDraw.chevron(self, c - u * 7.0, angle - PI * 0.5, 10.0, Color(UiTheme.GOOD, 0.45), 4.0)
	HudDraw.pill(self, Vector2(75, 96), "GATE", label, UiTheme.GOOD, 1.0, 21)
