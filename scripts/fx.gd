extends RefCounted
## One-shot visual effects (ring pulses, sparks, splashes). All local to this PC, never networked, never touches physics.

static var _soft: QuadMesh
static var _ring: TorusMesh


static func soft_quad() -> QuadMesh:
	if _soft == null:
		_soft = QuadMesh.new()
		_soft.size = Vector2(1, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.vertex_color_use_as_albedo = true
		m.disable_receive_shadows = true
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 48
		gt.height = 48
		m.albedo_texture = gt
		_soft.material = m
	return _soft


## An expanding, fading ring on the ground (beacon claimed, gate passed).
static func ring_pulse(parent: Node, pos: Vector3, color: Color, radius_end: float = 8.0, secs: float = 0.9) -> void:
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.9
		_ring.outer_radius = 1.0
		_ring.rings = 40
		_ring.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	mat.disable_receive_shadows = true
	var mi := MeshInstance3D.new()
	mi.mesh = _ring
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3(0, 0.3, 0)
	mi.scale = Vector3.ONE * 0.6
	parent.add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius_end, radius_end * 0.4, radius_end), secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, secs)
	tw.chain().tween_callback(mi.queue_free)


static func _burst(parent: Node, pos: Vector3, color: Color, amount: int, vmin: float, vmax: float, grav: float, life: float, smin: float, smax: float, additive: bool, spread: float = 65.0) -> void:
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = life
	gp.one_shot = true
	gp.explosiveness = 1.0
	gp.local_coords = false
	gp.draw_pass_1 = soft_quad() if not additive else _additive_quad()
	gp.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 14, 24))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = spread
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = Vector3(0, grav, 0)
	pm.scale_min = smin
	pm.scale_max = smax
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	pm.color = color
	gp.process_material = pm
	gp.position = pos
	parent.add_child(gp)
	gp.emitting = true
	gp.finished.connect(gp.queue_free)


static var _add_quad: QuadMesh


## Soft additive billboard quad (flames, sparks).
static func glow_quad() -> QuadMesh:
	return _additive_quad()


static func _additive_quad() -> QuadMesh:
	if _add_quad == null:
		_add_quad = QuadMesh.new()
		_add_quad.size = Vector2(1, 1)
		var m := (soft_quad().material as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_add_quad.material = m
	return _add_quad


static func sparks(parent: Node, pos: Vector3, strength: float = 1.0) -> void:
	_burst(parent, pos, Color(1.0, 0.72, 0.3), int(8 + 14 * strength), 3.0, 4.0 + 6.0 * strength, -14.0, 0.55, 0.05, 0.13, true, 80.0)


static func splash(parent: Node, pos: Vector3, strength: float = 1.0) -> void:
	_burst(parent, pos, Color(0.82, 0.92, 1.0, 0.85), int(10 + 14 * strength), 1.5, 3.0 + 3.0 * strength, -9.0, 0.9, 0.18, 0.42, false, 50.0)


## Small coloured pop (coin pick-up, pad hit).
static func pop(parent: Node, pos: Vector3, color: Color, strength: float = 1.0) -> void:
	if Settings.fx_level() < 1:
		return
	_burst(parent, pos, color, int(10 + 10 * strength), 2.0, 5.0, -6.0, 0.5, 0.25, 0.5, true, 180.0)
