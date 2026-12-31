extends Node
## Planar reflection: a small camera mirrored across the water plane renders the world (without water and grass) into
## a texture the water shader samples. Always on, from the first frame, on every quality level (only its size differs).

const LAYER_WATER := 2
const LAYER_GRASS := 4

var level := 0.0
var material: ShaderMaterial
var _vp: SubViewport
var _cam: Camera3D


func setup(p_level: float, mat: ShaderMaterial, env: Environment) -> void:
	level = p_level
	material = mat
	_vp = SubViewport.new()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = _size()
	_vp.mesh_lod_threshold = 8.0
	_vp.positional_shadow_atlas_size = 0
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.cull_mask = 0xFFFFF & ~(LAYER_WATER | LAYER_GRASS)
	var e := env.duplicate() as Environment
	e.volumetric_fog_enabled = false
	e.ssao_enabled = false
	e.ssil_enabled = false
	e.ssr_enabled = false
	e.glow_enabled = false
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.tonemap_exposure = 1.0
	_cam.environment = e
	_vp.add_child(_cam)
	_cam.make_current()
	material.set_shader_parameter("reflection_tex", _vp.get_texture())


## Where there is open water, sampled on a coarse grid. The mirror pass draws the whole scene again, so it is
## skipped on frames where none of these can be seen.
var spots := PackedVector3Array()
var _seen := 3


func find_water(tg: RefCounted, level_y: float) -> void:
	spots = PackedVector3Array()
	for j in range(-38, 39):
		for i in range(-38, 39):
			var x := i * 16.0
			var z := j * 16.0
			if float(tg.height(x, z)) < level_y - 0.2:
				spots.append(Vector3(x, level_y, z))


func _water_in_view(cam: Camera3D) -> bool:
	var at := cam.global_position
	for p in spots:
		var d := at.distance_squared_to(p)
		if d < 900.0 or (d < 250000.0 and cam.is_position_in_frustum(p)):
			return true
	return false


func _size() -> Vector2i:
	return [Vector2i(320, 180), Vector2i(384, 216), Vector2i(640, 360), Vector2i(960, 540)][Settings.quality()]


func _process(_delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	material.set_shader_parameter("has_reflection", 1.0 if main != null else 0.0)
	if main == null:
		return
	_seen = 3 if _water_in_view(main) else maxi(_seen - 1, 0)    # a few frames of grace avoids flicker at the edge
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _seen > 0 else SubViewport.UPDATE_DISABLED
	if _seen == 0:
		return
	if _vp.size != _size():
		_vp.size = _size()
	var x := main.global_transform.basis.x
	var y := main.global_transform.basis.y
	var z := main.global_transform.basis.z
	# mirror across y = level; the up column is negated to stay right-handed (the shader flips the image back)
	var b := Basis(Vector3(x.x, -x.y, x.z), Vector3(-y.x, y.y, -y.z), Vector3(z.x, -z.y, z.z))
	var o := main.global_position
	_cam.global_transform = Transform3D(b, Vector3(o.x, 2.0 * level - o.y, o.z))
	_cam.fov = main.fov
	_cam.near = main.near
	_cam.far = main.far
	_cam.keep_aspect = main.keep_aspect
