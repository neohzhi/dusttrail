extends Control
## Small line icons drawn in code, so they stay crisp at any resolution.

var kind := "play"
var color := Color.WHITE


func _init(k: String = "play", c: Color = Color.WHITE, size_px: float = 24.0) -> void:
	kind = k
	color = c
	custom_minimum_size = Vector2(size_px, size_px)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _line(pts: Array, w: float = 2.2) -> void:
	var u := size.x / 24.0
	var p := PackedVector2Array()
	for q: Vector2 in pts:
		p.append(q * u)
	draw_polyline(p, color, w * u, true)


func _draw() -> void:
	var u := size.x / 24.0
	var c := Vector2(12, 12) * u
	match kind:
		"play":
			draw_colored_polygon(PackedVector2Array([Vector2(7, 4) * u, Vector2(20, 12) * u, Vector2(7, 20) * u]), color)
		"bolt":
			draw_colored_polygon(PackedVector2Array([Vector2(13, 2) * u, Vector2(5, 14) * u, Vector2(11, 14) * u, Vector2(10, 22) * u, Vector2(19, 9) * u, Vector2(13, 9) * u]), color)
		"truck":
			_line([Vector2(2, 16), Vector2(2, 9), Vector2(13, 9), Vector2(13, 5), Vector2(18, 5), Vector2(22, 11), Vector2(22, 16), Vector2(2, 16)])
			draw_circle(Vector2(7, 17) * u, 3.2 * u, color)
			draw_circle(Vector2(17, 17) * u, 3.2 * u, color)
		"globe":
			draw_arc(c, 9.5 * u, 0, TAU, 40, color, 2.0 * u, true)
			_line([Vector2(2.5, 12), Vector2(21.5, 12)], 1.8)
			draw_set_transform(c, 0.0, Vector2(0.45, 1.0))
			draw_arc(Vector2.ZERO, 9.5 * u, 0, TAU, 40, color, 3.0 * u, true)
			draw_set_transform(Vector2.ZERO)
		"gear":
			draw_arc(c, 6.0 * u, 0, TAU, 32, color, 3.4 * u, true)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				draw_line(c + d * 7.0 * u, c + d * 10.5 * u, color, 3.4 * u, true)
		"power":
			draw_arc(c + Vector2(0, 1) * u, 8.5 * u, -PI * 0.34, PI * 1.34, 40, color, 2.4 * u, true)
			_line([Vector2(12, 2), Vector2(12, 12)], 2.4)
		"back":
			_line([Vector2(15, 4), Vector2(7, 12), Vector2(15, 20)], 2.8)
		"flag":
			_line([Vector2(5, 22), Vector2(5, 3), Vector2(19, 3), Vector2(16, 8), Vector2(19, 13), Vector2(5, 13)])
		"map":
			_line([Vector2(3, 6), Vector2(9, 3), Vector2(15, 6), Vector2(21, 3), Vector2(21, 18), Vector2(15, 21), Vector2(9, 18), Vector2(3, 21), Vector2(3, 6)])
			_line([Vector2(9, 3), Vector2(9, 18)], 1.6)
			_line([Vector2(15, 6), Vector2(15, 21)], 1.6)
		"car_select":
			_line([Vector2(3, 17), Vector2(5, 9), Vector2(19, 9), Vector2(21, 17), Vector2(3, 17)])
