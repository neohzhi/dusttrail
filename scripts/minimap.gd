extends Control
## Circular map. The HUD one follows the truck and turns with it; the big one (M) shows the whole playable area.

const Prof := preload("res://scripts/prof.gd")
const Boundary := preload("res://scripts/boundary.gd")
const HALF := 640.0

var size_px := 232.0
var follow := true
var view_m := 190.0      # metres from the centre of the circle to its rim
var tex: Texture2D
var data: Dictionary = {}

var _focus := Vector2.ZERO
var _f := Vector2(0, -1)   # world direction that points up
var _r := Vector2(1, 0)


func _init() -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _screen(p: Vector3) -> Vector2:
	var rel := Vector2(p.x, p.z) - _focus
	return Vector2(rel.dot(_r), -rel.dot(_f)) * ((size_px * 0.5 - 6.0) / view_m)


## Position on the map, held on the rim when it is out of view.
func _pin(p: Vector3) -> Vector2:
	var s := _screen(p)
	return Vector2(size_px, size_px) * 0.5 + s.limit_length(size_px * 0.5 - 14.0)


func _draw() -> void:
	Prof.b("ui.minimap")
	_draw_impl()
	Prof.e("ui.minimap")


func _draw_impl() -> void:
	if data.is_empty():
		return
	custom_minimum_size = Vector2(size_px, size_px)
	var c := Vector2(size_px, size_px) * 0.5
	var rim := size_px * 0.5 - 6.0
	var k := size_px / 232.0
	_focus = Vector2.ZERO
	_f = Vector2(0, -1)
	if follow:
		for pl: Dictionary in data["players"]:
			if pl["local"]:
				var d: Vector3 = pl["dir"]
				_focus = Vector2((pl["pos"] as Vector3).x, (pl["pos"] as Vector3).z)
				if Vector2(d.x, d.z).length() > 0.1:
					_f = Vector2(d.x, d.z).normalized()
	_r = Vector2(-_f.y, _f.x)
	draw_circle(c, rim + 6.0, Color(0.03, 0.05, 0.08, 0.62))
	if tex != null:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var metres := view_m / rim
		for i in 72:
			var s := Vector2.from_angle(TAU * i / 72.0) * rim
			var w := _focus + _r * (s.x * metres) - _f * (s.y * metres)
			pts.append(c + s)
			uvs.append(w / HALF * 0.5 + Vector2(0.5, 0.5))
		draw_colored_polygon(pts, Color(1.08, 1.08, 1.08, 0.94), uvs, tex)
	# the fence line
	var prev := Vector2.INF
	for i in 97:
		var a := TAU * i / 96.0
		var s := _screen(Vector3(cos(a), 0, sin(a)) * Boundary.RADIUS)
		if s.length() <= rim and prev != Vector2.INF and prev.length() <= rim:
			draw_line(c + prev, c + s, Color(1.0, 0.72, 0.35, 0.85), 2.0 * k, true)
		prev = s
	if data.get("track", data["mode"] == "race"):
		var cps: Array = data["cps"]
		for i in cps.size():
			var s0 := _screen(cps[i])
			var s1 := _screen(cps[(i + 1) % cps.size()])
			if s0.length() < rim and s1.length() < rim:
				draw_line(c + s0, c + s1, Color(1, 1, 1, 0.45), 2.0 * k, true)
		var nxt: int = int(data["next"])
		for i in cps.size():
			if i == nxt:
				draw_circle(_pin(cps[i]), 7.0 * k, Color(0.35, 0.95, 0.5))
				draw_arc(_pin(cps[i]), 10.5 * k, 0.0, TAU, 24, Color(0.35, 0.95, 0.5, 0.6), 2.0, true)
			elif _screen(cps[i]).length() < rim:
				draw_circle(c + _screen(cps[i]), 3.5 * k, Color(0.9, 0.93, 1.0) if i == 0 else Color(0.4, 0.65, 1.0))
	else:
		# only what this mode asks you to reach: photo spots in Photo Safari, beacons while exploring
		for mark: Dictionary in data["marks"]:
			var at := _screen(mark["pos"])
			var off := at.length() > rim - 8.0 * k
			var done: bool = mark["done"]
			if done and off:
				continue
			var col := Color(0.6, 0.62, 0.68, 0.8) if done else Color(1.0, 0.82, 0.22)
			if off:
				# out of view: an arrow on the rim says "that way", so it is never mistaken for a location
				var u := at.normalized()
				var side := Vector2(-u.y, u.x)
				var tip := c + u * (rim - 3.0 * k)
				draw_colored_polygon(PackedVector2Array([tip, tip - u * 9.0 * k + side * 5.0 * k, tip - u * 9.0 * k - side * 5.0 * k]), col)
				continue
			var q := c + at
			var d := 6.0 * k
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -d), q + Vector2(d, 0), q + Vector2(0, d), q + Vector2(-d, 0)]), col)
			draw_polyline(PackedVector2Array([q + Vector2(0, -d), q + Vector2(d, 0), q + Vector2(0, d), q + Vector2(-d, 0), q + Vector2(0, -d)]), Color(0.05, 0.07, 0.1, 0.9), 1.5 * k, true)
	for pl: Dictionary in data["players"]:
		var q2 := _pin(pl["pos"])
		var col: Color = pl["color"]
		if pl["local"]:
			var d: Vector3 = pl["dir"]
			var dv := Vector2(d.x, d.z).normalized()
			var f := Vector2(dv.dot(_r), -dv.dot(_f))
			var r := Vector2(-f.y, f.x)
			var tri := PackedVector2Array([q2 + f * 11.0 * k, q2 - f * 8.0 * k + r * 7.5 * k, q2 - f * 3.0 * k, q2 - f * 8.0 * k - r * 7.5 * k])
			draw_colored_polygon(tri, col)
			tri.append(tri[0])
			draw_polyline(tri, Color.WHITE, 1.8 * k, true)
		else:
			draw_circle(q2, 5.5 * k, col)
			draw_arc(q2, 5.5 * k, 0.0, TAU, 16, Color.WHITE, 1.2, true)
	draw_arc(c, rim + 1.0, 0.0, TAU, 96, Color(1, 1, 1, 0.85), 2.5 * k, true)
	draw_arc(c, rim + 5.0, 0.0, TAU, 96, Color(0, 0, 0, 0.35), 3.0 * k, true)
	var n := Vector2(Vector2(0, -1).dot(_r), -Vector2(0, -1).dot(_f))
	var at := c + n * (rim - 1.0)
	draw_circle(at, 10.0 * k, Color(0.08, 0.1, 0.15, 0.95))
	draw_string(ThemeDB.fallback_font, at + Vector2(-10.0, 5.0) * k, "N", HORIZONTAL_ALIGNMENT_CENTER, 20.0 * k, int(14.0 * k), Color.WHITE)
