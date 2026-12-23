extends Control
## Crosshair for the grapple: dim ring while nothing is in reach, bright + range read-out when a hook would hold.

const UiTheme := preload("res://scripts/ui_theme.gd")

var valid := false
var hooked := false
var dist := 0.0
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(120, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	if visible:
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var col := Color(1, 1, 1, 0.35)
	var r := 14.0
	if hooked:
		col = UiTheme.ACCENT
		r = 12.0 + 2.0 * sin(_t * 14.0)
	elif valid:
		col = UiTheme.GOOD
		r = 18.0 - 3.0 * (0.5 + 0.5 * sin(_t * 6.0))
	draw_arc(c, r, 0.0, TAU, 40, col, 2.5, true)
	for i in 4:
		var a := float(i) * PI * 0.5 + (_t * 1.5 if valid and not hooked else 0.0)
		draw_line(c + Vector2(cos(a), sin(a)) * (r + 3.0), c + Vector2(cos(a), sin(a)) * (r + 10.0), col, 2.5, true)
	draw_circle(c, 2.0, col)
	if valid and not hooked:
		draw_string(UiTheme.ui_font(), c + Vector2(-60, r + 34), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 120, 22, col)
