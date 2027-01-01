extends Control
## In-world waypoint markers drawn on the HUD: a diamond over the target with its distance, or an edge arrow when the
## target is off-screen / behind you. Used for the next race gate and the nearest free-roam beacons.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Prof := preload("res://scripts/prof.gd")
const HudDraw := preload("res://scripts/hud_draw.gd")

## Each marker: {"pos": Vector3, "color": Color, "label": String, "strong": bool, "kind": gate|beacon|air|drift|photo}
var markers: Array = []
var pulse := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	pulse += delta
	if not markers.is_empty():
		queue_redraw()


func _draw() -> void:
	Prof.b("ui.waypoints")
	_draw_impl()
	Prof.e("ui.waypoints")


func _draw_impl() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or markers.is_empty():
		return
	var view := get_viewport_rect().size
	var margin := Vector4(64.0, 118.0, 64.0, 150.0)   # left, top, right, bottom (keeps clear of the HUD panels)
	var centre := view * 0.5
	var used: Array[Rect2] = []                       # plates already placed, so two names never print on top of each other
	for m in markers:
		var wp: Vector3 = m["pos"]
		var col: Color = m["color"]
		var strong: bool = bool(m.get("strong", true))
		var kind: String = str(m.get("kind", "beacon"))
		var dist := cam.global_position.distance_to(wp)
		var behind := cam.is_position_behind(wp)
		# unproject_position already returns canvas-space coordinates (same space this Control draws in)
		var sp: Vector2 = cam.unproject_position(wp + Vector3(0, 3.0, 0))
		if behind:
			sp = centre - (sp - centre)
		var inside := not behind and sp.x > margin.x and sp.x < view.x - margin.z and sp.y > margin.y and sp.y < view.y - margin.w
		var a := 1.0 if strong else 0.6
		var lbl: String = str(m.get("label", ""))
		var txt := "%d m" % int(dist)
		var r := (19.0 if strong else 11.0) * clampf(1.1 - dist / 2000.0, 0.8, 1.1)
		if inside:
			var head := sp - Vector2(0, r + 20.0)
			# a hair-thin stem pins the floating badge to the spot it marks
			draw_line(head + Vector2(0, r), sp, Color(col, 0.55 * a), 1.5, true)
			draw_circle(sp, 3.0, Color(1, 1, 1, a))
			if strong:
				var wave := fmod(pulse * 0.8, 1.0)
				draw_arc(head, r + 3.0 + wave * 9.0, 0.0, TAU, 40, Color(col, (1.0 - wave) * 0.55), 1.5, true)
			HudDraw.badge(self, head, r, col, a, kind)
			if strong:
				var at := sp + Vector2(0, 18.0)
				for other: Rect2 in used:
					if other.grow(4.0).has_point(at) or other.grow(4.0).has_point(at + Vector2(50, 0)) or other.grow(4.0).has_point(at - Vector2(50, 0)):
						at.y = other.end.y + 16.0
				used.append(HudDraw.pill(self, at, lbl, txt, col, a))
		else:
			var d := sp - centre
			if d.length() < 1.0:
				d = Vector2(0, -1)
			var kx := (view.x * 0.5 - margin.x) / maxf(absf(d.x), 0.001)
			var ky := ((view.y - margin.w) - centre.y) / maxf(absf(d.y), 0.001) if d.y > 0.0 else (centre.y - margin.y) / maxf(absf(d.y), 0.001)
			var edge := centre + d * minf(kx, ky)
			if edge.x > view.x - 300.0 and edge.y > view.y - 356.0:
				edge.y = view.y - 358.0   # keep clear of the speedometer
			if edge.x > view.x - 260.0 and edge.y < 260.0:
				edge.y = 262.0            # and of the minimap
			var u := d.normalized()
			var er := r * 0.85
			HudDraw.badge(self, edge, er, col, a, kind)
			HudDraw.chevron(self, edge + u * (er + 9.0), u.angle(), 6.0, Color(col, a))
			if strong:
				HudDraw.pill(self, edge - u * (er + 30.0), "", txt, col, a, 16)
