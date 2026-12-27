extends Node
## Planar reflection: a half-resolution camera mirrored across the water plane renders the world (without water and
## grass) into a texture that the water shader samples. Active on High / Ultra while there is water near the camera.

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
	_vp.size = Vector2i(640, 360)
	_vp.mesh_lod_threshold = 4.0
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


func _process(_delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	var on: bool = main != null and Settings.quality() >= 2 and Settings.gov_level < 2
	material.set_shader_parameter("has_reflection", 1.0 if on else 0.0)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	var want := Vector2i(get_viewport().get_visible_rect().size * 0.5)
	want = Vector2i(clampi(want.x, 320, 960), clampi(want.y, 180, 540))
	if _vp.size != want:
		_vp.size = want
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
