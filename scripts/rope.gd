extends RefCounted
## Builds the winch line (a braided tube along a list of points) and the grappling hook at its end.

const Assets := preload("res://scripts/assets.gd")
const TruckLook := preload("res://scripts/truck_look.gd")

const RADIUS := 0.072
const SIDES := 8
const EYE := 0.34        # hook model: eye behind the origin, barbs in front
const TIPS := 0.58


## Rope material for a player's look: steel cable, synthetic rope in the stripe colour from winch tier 2, energised at tier 5.
static func material(look: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/rope.gdshader")
	var tier := TruckLook.level(look, 4)
	if tier >= 2:
		m.set_shader_parameter("rope_col", TruckLook.unpack(int(look[1])).darkened(0.15))
		m.set_shader_parameter("metal", 0.05)
	m.set_shader_parameter("energy_col", TruckLook.unpack(int(look[6])))
	m.set_shader_parameter("energy", 1.0 if tier >= 5 else 0.0)
	return m


static func hook_node(look: Array) -> Node3D:
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.emission = TruckLook.unpack(int(look[6]))
	glow.albedo_color = glow.emission
	glow.emission_energy_multiplier = 2.5
	var accent := StandardMaterial3D.new()
	accent.albedo_color = TruckLook.unpack(int(look[1]))
	accent.metallic = 0.3
	accent.roughness = 0.35
	var n: Node3D = Assets.make("hook", {"MAT_Core": glow, "MAT_Accent": accent})
	if n == null:
		n = Node3D.new()
	return n


## Place the hook so its barbs sit at `tip`, flying along `dir`. Returns the point where the rope ties on.
static func place_hook(hook: Node3D, tip: Vector3, dir: Vector3) -> Vector3:
	var z := dir.normalized()
	var x := Vector3.UP.cross(z) if absf(z.y) < 0.95 else Vector3.RIGHT.cross(z)
	x = x.normalized()
	var origin := tip - z * TIPS
	hook.global_transform = Transform3D(Basis(x, z.cross(x), z), origin)
	return origin - z * EYE


## Rebuild the tube along `pts` (world space; the MeshInstance3D must stay at the origin).
static func rebuild(mesh: ImmediateMesh, pts: Array) -> void:
	mesh.clear_surfaces()
	if pts.size() < 2:
		return
	var rings: Array = []
	var dist := 0.0
	var side := Vector3.RIGHT
	for i in pts.size():
		var p: Vector3 = pts[i]
		var a: Vector3 = pts[maxi(0, i - 1)]
		var b: Vector3 = pts[mini(pts.size() - 1, i + 1)]
		var t := (b - a).normalized()
		if t.length_squared() < 0.5:
			t = Vector3.FORWARD
		var s := t.cross(Vector3.UP)
		if s.length_squared() > 0.001:
			side = s.normalized()
		var up := side.cross(t).normalized()
		if i > 0:
			dist += p.distance_to(pts[i - 1])
		var ring: Array = []
		for k in SIDES + 1:
			var ang := TAU * float(k) / SIDES
			var nr := side * cos(ang) + up * sin(ang)
			ring.append([p + nr * RADIUS, nr, Vector2(dist, float(k) / SIDES)])
		rings.append(ring)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size() - 1:
		for k in SIDES:
			for v in [rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k], rings[i + 1][k + 1], rings[i][k + 1]]:
				mesh.surface_set_normal(v[1])
				mesh.surface_set_uv(v[2])
				mesh.surface_add_vertex(v[0])
	mesh.surface_end()
