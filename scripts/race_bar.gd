extends Control
## Race read-out (top-centre): position, lap, checkpoint pips and the running time.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Prof := preload("res://scripts/prof.gd")

var pos := 1
var total := 1
var lap := 1
var laps := 3
var cp := 0
var cp_count := 8
var time_text := "0:00.0"
var best_text := ""
var flash := 0.0          # 0..1, set to 1 when a gate is passed; decays here


func _init() -> void:
	custom_minimum_size = Vector2(560, 92)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if flash > 0.0:
		flash = maxf(0.0, flash - delta * 2.2)
	if visible:
		queue_redraw()


func _draw() -> void:
	Prof.b("ui.racebar")
	_draw_impl()
	Prof.e("ui.racebar")


func _sl(x: float, y: float, w: float, h: float, k: float = 0.2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x + h * k, y), Vector2(x + w + h * k, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _draw_impl() -> void:
	var fd := UiTheme.display_font()
	var fu := UiTheme.ui_font()
	draw_colored_polygon(_sl(0, 0, 540, 92, 0.1), Color(0.03, 0.035, 0.06, 0.78))
	draw_colored_polygon(_sl(0, 0, 150, 92, 0.1), UiTheme.ACCENT.lerp(Color.WHITE, flash * 0.5))
	# position
	draw_string(fu, Vector2(20, 24), "POS", HORIZONTAL_ALIGNMENT_LEFT, 100, 18, Color(0.1, 0.03, 0.01))
	draw_string(fd, Vector2(18, 80), str(pos), HORIZONTAL_ALIGNMENT_LEFT, 80, 72, Color(0.08, 0.03, 0.01))
	var nw := fd.get_string_size(str(pos), HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
	draw_string(fu, Vector2(24 + nw, 80), "/ %d" % total, HORIZONTAL_ALIGNMENT_LEFT, 60, 26, Color(0.1, 0.03, 0.01, 0.8))
	# lap + pips
	draw_string(fu, Vector2(176, 32), "LAP", HORIZONTAL_ALIGNMENT_LEFT, 60, 18, UiTheme.SAND)
	draw_string(fd, Vector2(218, 34), "%d / %d" % [mini(lap, laps), laps], HORIZONTAL_ALIGNMENT_LEFT, 120, 34, Color.WHITE)
	for i in cp_count:
		var x := 178.0 + i * 24.0
		var done := i < cp
		var col := UiTheme.GOOD if done else Color(1, 1, 1, 0.16)
		if i == cp:
			col = UiTheme.SAND
		draw_colored_polygon(_sl(x, 52, 18, 12, 0.5), col)
		if i == cp:
			draw_colored_polygon(_sl(x - 2, 50, 22, 16, 0.5), Color(UiTheme.SAND, 0.3))
	# time
	draw_string(fu, Vector2(392, 26), "TIME", HORIZONTAL_ALIGNMENT_LEFT, 110, 18, UiTheme.SAND)
	draw_string(fd, Vector2(388, 66), time_text, HORIZONTAL_ALIGNMENT_LEFT, 150, 44, Color.WHITE)
	if best_text != "":
		draw_string(fu, Vector2(392, 86), best_text, HORIZONTAL_ALIGNMENT_LEFT, 150, 16, UiTheme.ICE)
