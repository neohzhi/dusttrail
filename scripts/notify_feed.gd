extends Control
## Small stack of fading notifications (top-right, under the minimap): joins, beacon claims, lap times...

const UiTheme := preload("res://scripts/ui_theme.gd")
const MAX_ITEMS := 5
const HOLD := 4.2

var _box: VBoxContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(320, 0)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_box)


## `text` is plain text (no BBCode). `color` tints the accent bar.
func push(text: String, color: Color = UiTheme.ACCENT) -> void:
	while _box.get_child_count() >= MAX_ITEMS:
		var old := _box.get_child(0)
		_box.remove_child(old)
		old.queue_free()
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.hud_panel(0.7)
	sb.border_width_left = 4
	sb.border_color = color
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	row.modulate.a = 0.0
	_box.add_child(row)
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.18)
	tw.tween_interval(HOLD)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)
