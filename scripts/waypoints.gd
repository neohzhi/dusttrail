extends Control
## In-world waypoint markers drawn on the HUD: a diamond over the target with its distance, or an edge arrow when the
## target is off-screen / behind you. Used for the next race gate and the nearest free-roam beacons.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Prof := preload("res://scripts/prof.gd")

## Each marker: {"pos": Vector3, "color": Color, "label": String, "strong": bool}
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
	var font := ThemeDB.fallback_font
	for m in markers:
		var wp: Vector3 = m["pos"]
		var col: Color = m["color"]
		var strong: bool = bool(m.get("strong", true))
		var dist := cam.global_position.distance_to(wp)
		var behind := cam.is_position_behind(wp)
		# unproject_position already returns canvas-space coordinates (same space this Control draws in)
		var sp: Vector2 = cam.unproject_position(wp + Vector3(0, 3.0, 0))
		if behind:
			sp = centre - (sp - centre)
		var inside := not behind and sp.x > margin.x and sp.x < view.x - margin.z and sp.y > margin.y and sp.y < view.y - margin.w
		var a := 1.0 if strong else 0.55
		var txt := "%d m" % int(dist)
		var lbl: String = str(m.get("label", ""))
		if inside:
			var sz := clampf(15.0 - dist * 0.01, 9.0, 15.0) * (1.0 + 0.08 * sin(pulse * 4.0)) * (1.0 if strong else 0.7)
			var pts := PackedVector2Array([sp + Vector2(0, -sz * 1.3), sp + Vector2(sz, 0), sp + Vector2(0, sz * 1.3), sp + Vector2(-sz, 0)])
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.22 * a))
			pts.append(pts[0])
			draw_polyline(pts, Color(col.r, col.g, col.b, a), 2.5, true)
			draw_circle(sp, 3.0, Color(1, 1, 1, a))
			_text(font, sp + Vector2(0, sz * 1.3 + 20.0), txt, 17, Color(1, 1, 1, a))
			if lbl != "" and dist > 60.0:
				_text(font, sp + Vector2(0, -sz * 1.3 - 8.0), lbl, 14, Color(col.r, col.g, col.b, a))
		else:
			var d := sp - centre
			if d.length() < 1.0:
				d = Vector2(0, -1)
			var kx := (view.x * 0.5 - margin.x) / maxf(absf(d.x), 0.001)
			var ky := ((view.y - margin.w) - centre.y) / maxf(absf(d.y), 0.001) if d.y > 0.0 else (centre.y - margin.y) / maxf(absf(d.y), 0.001)
			var edge := centre + d * minf(kx, ky)
			if edge.x > view.x - 280.0 and edge.y > view.y - 270.0:
				edge.y = view.y - 272.0   # keep clear of the speedometer
			var ang := d.angle()
			draw_set_transform(edge, ang, Vector2.ONE)
			var tri := PackedVector2Array([Vector2(16, 0), Vector2(-9, -11), Vector2(-3, 0), Vector2(-9, 11)])
			draw_colored_polygon(tri, Color(col.r, col.g, col.b, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var off := -d.normalized() * 34.0
			_text(font, edge + off + Vector2(0, 6), txt, 16, Color(1, 1, 1, a))


func _text(font: Font, p: Vector2, s: String, size: int, c: Color) -> void:
	var w := 140.0
	var at := p - Vector2(w * 0.5, 0)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, 5, Color(0, 0, 0, 0.85 * c.a))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, c)
