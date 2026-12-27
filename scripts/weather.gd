extends Node3D
## Ambient particles that follow the camera: drifting pollen, wind-blown sand, snowfall, red dust.
## Uses its own particle system (never the world's seeded RNG), so every player's world stays identical.

const Fx := preload("res://scripts/fx.gd")

var kind := ""
var _gp: GPUParticles3D


func setup(p_kind: String) -> void:
	kind = p_kind
	top_level = true
	if kind == "":
		return
	_gp = GPUParticles3D.new()
	_gp.lifetime = 7.0
	_gp.preprocess = 7.0
	_gp.local_coords = false
	_gp.visibility_aabb = AABB(Vector3(-70, -40, -70), Vector3(140, 80, 140))
	_gp.draw_pass_1 = Fx.soft_quad()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	match kind:
		"snow":
			pm.emission_box_extents = Vector3(42, 16, 42)
			pm.direction = Vector3(0.35, -1, 0.15)
			pm.spread = 22.0
			pm.initial_velocity_min = 1.3
			pm.initial_velocity_max = 2.4
			pm.scale_min = 0.07
			pm.scale_max = 0.16
			pm.color = Color(1, 1, 1, 0.85)
			_gp.position = Vector3(0, 8, 0)
		"dust":
			pm.emission_box_extents = Vector3(46, 5, 46)
			pm.direction = Vector3(1, 0.04, 0.35)
			pm.spread = 10.0
			pm.initial_velocity_min = 7.0
			pm.initial_velocity_max = 12.0
			pm.scale_min = 0.07
			pm.scale_max = 0.16
			pm.color = Color(0.93, 0.82, 0.6, 0.5)
			_gp.position = Vector3(0, 2.5, 0)
		"petals":
			pm.emission_box_extents = Vector3(38, 9, 38)
			pm.direction = Vector3(0.6, -0.5, 0.3)
			pm.spread = 40.0
			pm.gravity = Vector3(0.1, -0.25, 0.05)
			pm.initial_velocity_min = 0.6
			pm.initial_velocity_max = 1.8
			pm.scale_min = 0.08
			pm.scale_max = 0.15
			pm.color = Color(1.0, 0.70, 0.82, 0.95)
			_gp.position = Vector3(0, 5, 0)
		"ash":
			pm.emission_box_extents = Vector3(42, 12, 42)
			pm.direction = Vector3(0.3, 0.5, 0.2)
			pm.spread = 60.0
			pm.gravity = Vector3(0.05, 0.06, 0.0)
			pm.initial_velocity_min = 0.4
			pm.initial_velocity_max = 1.6
			pm.scale_min = 0.05
			pm.scale_max = 0.13
			pm.color = Color(1.0, 0.42, 0.10, 0.9)
			_gp.position = Vector3(0, 4, 0)
		"embers":
			pm.emission_box_extents = Vector3(46, 6, 46)
			pm.direction = Vector3(1, 0.12, 0.2)
			pm.spread = 14.0
			pm.initial_velocity_min = 3.5
			pm.initial_velocity_max = 7.0
			pm.scale_min = 0.07
			pm.scale_max = 0.17
			pm.color = Color(0.9, 0.5, 0.3, 0.5)
			_gp.position = Vector3(0, 3, 0)
		_:   # "motes": pollen / dust specks floating in sunlight
			pm.emission_box_extents = Vector3(36, 6, 36)
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 0.15
			pm.initial_velocity_max = 0.7
			pm.damping_min = 0.1
			pm.damping_max = 0.3
			pm.scale_min = 0.05
			pm.scale_max = 0.11
			pm.color = Color(1.0, 0.96, 0.75, 0.65)
			_gp.position = Vector3(0, 3, 0)
	_gp.process_material = pm
	add_child(_gp)
	refresh()


## Re-read the quality / effects settings (called when settings change).
func refresh() -> void:
	if _gp == null:
		return
	var n := Settings.weather_amount()
	_gp.emitting = n > 0
	_gp.visible = n > 0
	if n > 0:
		_gp.amount = n


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		global_position = cam.global_position
