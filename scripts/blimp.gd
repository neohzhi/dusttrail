extends Node3D
## The Dust Trail airship: Blender hull, gondola and turning propellers, with the name painted on both flanks.
## Flies a lazy circle (orbit) or glides to a point (go_to), and is never solid: it stays far above the trucks.

const Assets := preload("res://scripts/assets.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

var centre := Vector3.ZERO
var radius := 0.0                # orbit radius; 0 = steer toward `target`
var speed := 0.025
var phase := 0.0
var target := Vector3.ZERO
var velocity := 60.0
var _props: Array = []
var _t := 0.0


func _ready() -> void:
	var model := Assets.make("blimp")
	if model == null:
		return
	add_child(model)
	for n in ["PropL", "PropR"]:
		var p := model.find_child(n + "*", true, false)
		if p != null:
			_props.append(p)
	for side in [-1.0, 1.0]:
		var lab := Label3D.new()
		lab.text = "DUST TRAIL"
		lab.font = UiTheme.display_font()
		lab.font_size = 220
		lab.pixel_size = 0.018
		lab.outline_size = 34
		lab.modulate = Color(1.0, 0.42, 0.08)
		lab.outline_modulate = Color(0.04, 0.05, 0.12)
		lab.double_sided = false
		lab.no_depth_test = false
		lab.position = Vector3(side * 6.75, 0.9, 0.5)
		lab.rotation.y = side * PI / 2.0
		add_child(lab)


func orbit(c: Vector3, r: float, start: float) -> void:
	centre = c
	radius = r
	phase = start
	_place_on_orbit()


func go_to(from: Vector3, to: Vector3) -> void:
	radius = 0.0
	position = from
	target = to


func _place_on_orbit() -> void:
	var a := phase + _t * speed
	position = centre + Vector3(cos(a) * radius, sin(_t * 0.21) * 2.5, sin(a) * radius)
	rotation.y = -a          # nose (+Z) along the direction of travel


func _process(delta: float) -> void:
	_t += delta
	for p in _props:
		(p as Node3D).rotate_object_local(Vector3.BACK, delta * 22.0)
	if radius > 0.0:
		_place_on_orbit()
		return
	var to := target - position
	if to.length() > 0.5:
		position += to.limit_length(velocity * delta * clampf(to.length() / 40.0, 0.15, 1.0))
		if Vector2(to.x, to.z).length() > 3.0:
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, delta * 2.0))
