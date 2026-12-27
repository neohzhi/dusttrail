extends Control
## Top-down map: course gates (race) or beacons (free roam) and every player.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Prof := preload("res://scripts/prof.gd")
var size_px := 230.0
var tex: Texture2D
const HALF := 640.0

var data: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _m(p: Vector3) -> Vector2:
	return Vector2((p.x / HALF * 0.5 + 0.5) * size_px, (p.z / HALF * 0.5 + 0.5) * size_px)


func _draw() -> void:
	Prof.b("ui.minimap")
	_draw_impl()
	Prof.e("ui.minimap")


func _draw_impl() -> void:
	if data.is_empty():
		return
	var k := size_px / 190.0
	draw_style_box(UiTheme.hud_panel(0.9), Rect2(Vector2.ZERO, Vector2(size_px, size_px)))
	if tex != null:
		var pad := 6.0 * k
		draw_texture_rect(tex, Rect2(Vector2(pad, pad), Vector2(size_px - pad * 2.0, size_px - pad * 2.0)), false, Color(1, 1, 1, 0.92))
	var centre := Vector2(size_px, size_px) * 0.5
	if data.get("track", data["mode"] == "race"):
		var cps: Array = data["cps"]
		var pts := PackedVector2Array()
		for p in cps:
			pts.append(_m(p))
		if pts.size() > 1:
			pts.append(pts[0])
			draw_polyline(pts, Color(1, 1, 1, 0.55), 2.0 * k)
		var nxt: int = int(data["next"])
		for i in cps.size():
			var q := _m(cps[i])
			if i == nxt:
				draw_circle(q, 6.0 * k, Color("4cc46a"))
			elif i == 0:
				draw_rect(Rect2(q - Vector2(4, 4) * k, Vector2(8, 8) * k), Color(0.9, 0.9, 0.95))
			else:
				draw_circle(q, 3.5 * k, Color(0.3, 0.55, 1.0))
	else:
		var bs: Array = data["beacons"]
		var taken: Array = data["taken"]
		for i in bs.size():
			draw_circle(_m(bs[i]), 4.5 * k, Color(0.5, 0.5, 0.5, 0.7) if taken[i] else Color(1.0, 0.85, 0.2))
	for pl in data["players"]:
		var q2 := _m(pl["pos"])
		var col: Color = pl["color"]
		if pl["local"]:
			var d: Vector3 = pl["dir"]
			var f := Vector2(d.x, d.z).normalized()
			var r := Vector2(-f.y, f.x)
			draw_colored_polygon(PackedVector2Array([q2 + f * 9.0 * k, q2 - f * 6.0 * k + r * 5.5 * k, q2 - f * 6.0 * k - r * 5.5 * k]), col)
			draw_polyline(PackedVector2Array([q2 + f * 9.0 * k, q2 - f * 6.0 * k + r * 5.5 * k, q2 - f * 6.0 * k - r * 5.5 * k, q2 + f * 9.0 * k]), Color.WHITE, 1.5)
		else:
			draw_circle(q2, 5.0 * k, col)
			draw_arc(q2, 5.0 * k, 0.0, TAU, 12, Color.BLACK, 1.0)
