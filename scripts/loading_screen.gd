extends CanvasLayer
## Full-screen loading card with a live progress bar. It stays up while the world is built in stages and every
## material has been drawn once, then fades away.

const UiTheme := preload("res://scripts/ui_theme.gd")

var _bar: ProgressBar
var _root: Control
var _shown := 0.0
var _goal := 0.02
var done := false          # fading out: a new load must make its own screen, this one is about to free itself


func setup(map_name: String) -> void:
	layer = 100
	_root = Control.new()
	_root.theme = UiTheme.make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.07, 0.12, 0.22))
	grad.set_color(1, Color(0.02, 0.03, 0.06))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(0, 1)
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 72)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(box)
	var title := Label.new()
	title.text = map_name.to_upper()
	title.add_theme_font_override("font", UiTheme.display_font())
	title.add_theme_font_size_override("font_size", 72)
	box.add_child(title)
	var tip := Label.new()
	var tips := ["Hold Shift for nitro. Airtime and flips refill it.", "Handbrake into a corner to drift.",
		"Press M for the full map, C to change camera.", "Click to fire the grapple and swing out of trouble."]
	tip.text = tips[randi() % tips.size()]
	tip.add_theme_color_override("font_color", Color(0.72, 0.80, 0.92))
	tip.add_theme_font_size_override("font_size", 22)
	box.add_child(tip)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.max_value = 1.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.12)
	back.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.42, 0.17)
	fill.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("background", back)
	_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_bar)


func progress(f: float) -> void:
	_goal = maxf(_goal, f)


func finish() -> void:
	done = true
	_bar.value = 1.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _goal, delta * 1.6)
	_bar.value = _shown
