extends Control
## Crosshair for the grapple: a quiet dot while nothing is in reach, brackets that close on a spot that will hold,
## and while reeling a ring that drains with the winch energy.

const UiTheme := preload("res://scripts/ui_theme.gd")
const HudDraw := preload("res://scripts/hud_draw.gd")

var valid := false
var hooked := false
var dist := 0.0
var energy := 1.0          # 0..1
var _lock := 0.0           # 0 searching .. 1 locked, eased so the brackets glide instead of snapping
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(120, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	_lock = move_toward(_lock, 1.0 if valid or hooked else 0.0, delta * 7.0)
	if visible:
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var e := ease(_lock, -2.0)
	draw_circle(c, 3.2, Color(0, 0, 0, 0.35))
	draw_circle(c, 2.0, Color(1, 1, 1, lerpf(0.55, 1.0, e)))
	if e <= 0.01:
		return
	if hooked:
		draw_arc(c, 19.0, 0.0, TAU, 48, Color(0, 0, 0, 0.35), 5.0, true)
		draw_arc(c, 19.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(energy, 0.0, 1.0), 48, UiTheme.ACCENT, 3.0, true)
		for i in 3:          # chevrons running inward: the line is pulling
			var k := fmod(_t * 1.8 + i / 3.0, 1.0)
			var a := -PI * 0.5 + i * TAU / 3.0
			HudDraw.chevron(self, c + Vector2.from_angle(a) * lerpf(36.0, 25.0, k), a + PI, 4.0, Color(UiTheme.ACCENT, 1.0 - k), 2.0)
		HudDraw.pill(self, c + Vector2(0, 52), "REEL", "%d m" % int(dist), UiTheme.ACCENT, 1.0)
		return
	var r := lerpf(34.0, 17.0, e)
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		draw_arc(c, r, a - 0.36, a + 0.36, 10, Color(0, 0, 0, 0.4 * e), 5.0, true)
		draw_arc(c, r, a - 0.34, a + 0.34, 10, Color(UiTheme.GOOD, e), 2.4, true)
	HudDraw.pill(self, c + Vector2(0, 46), "WINCH", "%d m" % int(dist), UiTheme.GOOD, e)
