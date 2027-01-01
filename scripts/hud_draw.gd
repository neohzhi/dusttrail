extends RefCounted
## One visual language for everything drawn over the world: dark glass, a thin accent ring, soft shadow, one pill of text.

const UiTheme := preload("res://scripts/ui_theme.gd")
const GLASS := Color(0.035, 0.05, 0.08, 0.72)


static func shadow(ci: CanvasItem, at: Vector2, r: float, a: float) -> void:
	for i in 3:
		ci.draw_circle(at + Vector2(0, 2.0 + i), r + 1.5 * i, Color(0, 0, 0, 0.11 * a))


static func badge(ci: CanvasItem, at: Vector2, r: float, col: Color, a: float, kind: String) -> void:
	shadow(ci, at, r, a)
	ci.draw_circle(at, r, Color(GLASS, GLASS.a * a))
	ci.draw_arc(at, r, 0.0, TAU, 48, Color(col, a), 2.0, true)
	icon(ci, at, r * 0.52, Color(1, 1, 1, a), col, kind)


static func icon(ci: CanvasItem, at: Vector2, s: float, ink: Color, col: Color, kind: String) -> void:
	match kind:
		"gate":          # pennant flag
			ci.draw_line(at + Vector2(-0.55, -0.95) * s, at + Vector2(-0.55, 0.95) * s, ink, 2.0, true)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.45, -0.95) * s, at + Vector2(0.95, -0.5) * s, at + Vector2(-0.45, 0.0) * s]), Color(col, ink.a))
		"air":           # parachute crate
			ci.draw_arc(at + Vector2(0, -0.15) * s, 0.85 * s, PI, TAU, 20, ink, 2.0, true)
			ci.draw_line(at + Vector2(-0.85, -0.15) * s, at + Vector2(0, 0.5) * s, ink, 1.5, true)
			ci.draw_line(at + Vector2(0.85, -0.15) * s, at + Vector2(0, 0.5) * s, ink, 1.5, true)
			ci.draw_rect(Rect2(at + Vector2(-0.35, 0.45) * s, Vector2(0.7, 0.55) * s), Color(col, ink.a))
		"drift":         # two swept tyre marks
			for dx: float in [-0.45, 0.45]:
				ci.draw_arc(at + Vector2(dx - 0.5, 0.35) * s, 0.95 * s, -1.5, 0.35, 12, ink, 2.0, true)
		"photo":         # camera
			ci.draw_rect(Rect2(at + Vector2(-0.95, -0.5) * s, Vector2(1.9, 1.3) * s), ink, false, 2.0)
			ci.draw_rect(Rect2(at + Vector2(-0.4, -0.8) * s, Vector2(0.8, 0.3) * s), ink)
			ci.draw_arc(at + Vector2(0, 0.15) * s, 0.36 * s, 0.0, TAU, 16, Color(col, ink.a), 2.0, true)
		_:               # beacon gem
			var d := PackedVector2Array([at + Vector2(0, -s), at + Vector2(0.75, 0) * s, at + Vector2(0, s), at + Vector2(-0.75, 0) * s])
			ci.draw_colored_polygon(d, Color(col, ink.a))
			d.append(d[0])
			ci.draw_polyline(d, ink, 1.5, true)


## A rounded text plate centred on `at`; "title" is tinted, "value" is white. Returns the plate so callers can stack.
static func pill(ci: CanvasItem, at: Vector2, title: String, value: String, col: Color, a: float, size: int = 17) -> Rect2:
	var f := UiTheme.ui_font()
	var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if title != "" else 0.0
	var vw := f.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var gap := 8.0 if title != "" else 0.0
	var box := Rect2(at - Vector2((tw + gap + vw) * 0.5 + 10.0, size * 0.72), Vector2(tw + gap + vw + 20.0, size * 1.44))
	var sb := UiTheme.box(Color(GLASS, GLASS.a * a), int(box.size.y * 0.5))
	sb.shadow_color = Color(0, 0, 0, 0.28 * a)
	sb.shadow_size = 5
	ci.draw_style_box(sb, box)
	var base := Vector2(box.position.x + 10.0, at.y + size * 0.36)
	if title != "":
		ci.draw_string(f, base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))
	ci.draw_string(f, base + Vector2(tw + gap, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, a))
	return box


static func chevron(ci: CanvasItem, at: Vector2, angle: float, s: float, col: Color, width: float = 3.0) -> void:
	var f := Vector2.from_angle(angle)
	var r := Vector2(-f.y, f.x)
	ci.draw_polyline(PackedVector2Array([at - f * s * 0.5 + r * s, at + f * s * 0.5, at - f * s * 0.5 - r * s]), col, width, true)
