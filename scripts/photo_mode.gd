extends CanvasLayer
## Photo mode: a free camera around the truck (or pre-framed on a photo spot), lens controls, looks and a shutter.
## The world keeps running for other players; only your controls are parked.

const UiTheme := preload("res://scripts/ui_theme.gd")
const LOOKS := ["Natural", "Vivid", "Golden film", "Noir", "Dream"]

var world: Node3D
var active := false
var spot: Dictionary = {}
var _cam: Camera3D
var _prev_cam: Camera3D
var _attr: CameraAttributesPractical
var _filter: ColorRect
var _ui: Control
var _info: Label
var _title: Label
var _flash: ColorRect
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _fov := 60.0
var _look := 0
var _dof := false
var _drag := false
var _busy := false
var _hidden: Array = []


func setup(w: Node3D) -> void:
	world = w
	layer = 4
	_cam = Camera3D.new()
	_cam.far = 2600.0
	_attr = CameraAttributesPractical.new()
	_cam.attributes = _attr
	world.add_child(_cam)
	_filter = ColorRect.new()
	_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/photo_filter.gdshader")
	_filter.material = fm
	add_child(_filter)
	_ui = Control.new()
	_ui.theme = UiTheme.make_theme()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	for bar_y in [0.0, 1.0]:
		var bar := PanelContainer.new()
		bar.add_theme_stylebox_override("panel", UiTheme.box(Color(0.02, 0.03, 0.05, 0.78), 10, 18, 8, 1, UiTheme.EDGE))
		bar.anchor_left = 0.5
		bar.anchor_right = 0.5
		bar.anchor_top = bar_y
		bar.anchor_bottom = bar_y
		bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
		bar.grow_vertical = Control.GROW_DIRECTION_END if bar_y == 0.0 else Control.GROW_DIRECTION_BEGIN
		bar.offset_top = 14.0 if bar_y == 0.0 else -14.0
		bar.offset_bottom = bar.offset_top
		_ui.add_child(bar)
		var lb := Label.new()
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 22 if bar_y == 0.0 else 16)
		bar.add_child(lb)
		if bar_y == 0.0:
			_title = lb
		else:
			_info = lb
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	visible = false


func open(car: Node3D) -> void:
	if active:
		return
	active = true
	visible = true
	_prev_cam = get_viewport().get_camera_3d()
	spot = world.vistas.nearest_spot(car.global_position)
	_roll = 0.0
	_fov = 60.0
	if spot.is_empty():
		var back := -car.global_transform.basis.z
		_cam.global_position = car.global_position + Vector3(back.x, 0, back.z).normalized().rotated(Vector3.UP, 0.7) * 8.0 + Vector3(0, 2.6, 0)
		_aim(car.global_position + Vector3(0, 1.0, 0))
	else:
		# pre-framed: the best angle on this vista, ready to shoot
		_cam.global_position = spot["eye"]
		_aim(spot["look"])
		_fov = 58.0
	_cam.make_current()
	_set_markers(false)
	_refresh()


func close() -> void:
	if not active or _busy:
		return
	active = false
	visible = false
	_set_markers(true)
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.make_current()


## Game markers (coins, beacons, spot rings and labels) stay out of the picture.
func _set_markers(on: bool) -> void:
	if not on:
		_hidden = []
		var list: Array = [world._beacon_root, world._stunts._coin_mmi]
		list.append_array(world._events.get_children())
		list.append_array(get_tree().get_nodes_in_group("photo_hide"))     # speed cameras
		for sp in world.vistas.spots:
			list.append(sp["node"])
		for n in list:
			if n is Node3D and (n as Node3D).visible:
				(n as Node3D).visible = false
				_hidden.append(n)
	else:
		for n in _hidden:
			if is_instance_valid(n):
				(n as Node3D).visible = true
		_hidden = []


func _aim(p: Vector3) -> void:
	var d := (p - _cam.global_position).normalized()
	_yaw = atan2(-d.x, -d.z)
	_pitch = asin(clampf(d.y, -0.99, 0.99))


func _framed() -> bool:
	if spot.is_empty():
		return false
	var to := (spot["look"] as Vector3) - _cam.global_position
	return _cam.global_position.distance_to(spot["pos"]) < 40.0 and (-_cam.global_transform.basis.z).angle_to(to) < deg_to_rad(_fov * 0.5)


func _refresh() -> void:
	var title := "PHOTO MODE"
	if not spot.is_empty():
		title = "%s   %s" % [str(spot["name"]).to_upper(), "(captured before)" if Profile.photos.has(spot["id"]) else "(not captured yet)"]
	_title.text = title
	_info.text = "SPACE take photo   drag look   WASD move   Q/E down/up   wheel zoom   Z/X tilt\nF  look: %s      G  depth of field: %s      H  hide this      P / ESC  back" % [LOOKS[_look], "on" if _dof else "off"]
	(_filter.material as ShaderMaterial).set_shader_parameter("look", _look)
	_attr.dof_blur_far_enabled = _dof
	_attr.dof_blur_far_distance = 60.0
	_attr.dof_blur_far_transition = 90.0
	_attr.dof_blur_amount = 0.09


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var handled := true
	if event.is_action_pressed("pause") or event.is_action_pressed("photo"):
		close()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_fov = maxf(18.0, _fov - 4.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_fov = minf(100.0, _fov + 4.0)
	elif event is InputEventMouseMotion and _drag:
		var rel := (event as InputEventMouseMotion).relative
		_yaw -= rel.x * 0.004
		_pitch = clampf(_pitch - rel.y * 0.004, -1.45, 1.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_SPACE, KEY_ENTER: snap()
			KEY_F:
				_look = (_look + 1) % LOOKS.size()
				_refresh()
			KEY_G:
				_dof = not _dof
				_refresh()
			KEY_H: _ui.visible = not _ui.visible
			_: handled = false
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A:
		snap()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not active:
		return
	var mv := Vector3.ZERO
	mv.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)) + Input.get_joy_axis(0, JOY_AXIS_LEFT_X) * float(absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_X)) > 0.2)
	mv.z = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)) + Input.get_joy_axis(0, JOY_AXIS_LEFT_Y) * float(absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)) > 0.2)
	mv.y = float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.2:
		_yaw -= rx * delta * 1.8
	if absf(ry) > 0.2:
		_pitch = clampf(_pitch - ry * delta * 1.4, -1.45, 1.45)
	_roll += (float(Input.is_physical_key_pressed(KEY_Z)) - float(Input.is_physical_key_pressed(KEY_X))) * delta * 0.5
	_cam.rotation = Vector3(_pitch, _yaw, _roll)
	var speed := 26.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 9.0
	var p := _cam.global_position + Basis(Vector3.UP, _yaw) * Vector3(mv.x, 0, mv.z) * speed * delta + Vector3(0, mv.y * speed * delta, 0)
	# stay near the truck and above the ground
	var car: Node3D = world._local_car
	if car != null and is_instance_valid(car):
		var off := p - car.global_position
		if off.length() > 70.0:
			p = car.global_position + off.normalized() * 70.0
	p.y = maxf(p.y, maxf(world.height_at(p.x, p.z), world.water_level) + 0.5)
	_cam.global_position = p
	_cam.fov = _fov


## Take the picture: hide the panels for one frame, save the frame, then reward a well-framed vista.
func snap() -> void:
	if _busy:
		return
	_busy = true
	var ui_was := _ui.visible
	_ui.visible = false
	var framed := _framed()
	var path := ""
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("user://photos")
		path = "user://photos/dusttrail_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
		get_viewport().get_texture().get_image().save_png(path)
	_ui.visible = ui_was
	_flash.color.a = 0.9
	create_tween().tween_property(_flash, "color:a", 0.0, 0.45)
	world._play("flip", -2.0, 1.6)
	if framed:
		Profile.capture_spot(str(spot["id"]), str(spot["name"]))
	_title.text = ("VISTA CAPTURED" if framed else "PHOTO SAVED") + ("" if path == "" else "   " + ProjectSettings.globalize_path(path).get_file())
	_busy = false
