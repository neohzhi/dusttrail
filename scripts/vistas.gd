extends Node3D
## Everything that makes a map worth photographing: a ring of distant peaks, per-map hero set pieces placed beside the
## race road (waterfalls, arches, torii, lighthouse, volcano ...), sky life, and the marked photo spots that frame them.
## Deterministic: built from the road and the world seed, so every player sees the same scenery.

const Solid := preload("res://scripts/solid.gd")
const Blimp := preload("res://scripts/blimp.gd")
const Assets := preload("res://scripts/assets.gd")
const GfxTex := preload("res://scripts/gfx_tex.gd")
const Fx := preload("res://scripts/fx.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

var world: Node3D
var spots: Array = []          # {id, name, pos, look, node}
var _rng := RandomNumberGenerator.new()
var _map: Dictionary
var _spin: Array = []          # [node, radians per second]
var _drift: Array = []         # [node, centre, radius, speed, phase]
var _t := 0.0


func setup(w: Node3D) -> void:
	world = w
	_map = w._map
	_rng.seed = Net.world_seed * 17 + Net.map_idx * 101 + 9
	var night: bool = bool(_map["night"])
	var heroes: Array = _map["heroes"]
	var peak_dir := Vector3(0.6, 0, -0.8).normalized()
	for i in heroes.size():
		var v := _view(i)
		if i == 0:
			peak_dir = Vector3(v["at"].x, 0, v["at"].z) - Vector3(v["eye"].x, 0, v["eye"].z)
			peak_dir = peak_dir.normalized()
		match str(heroes[i]):
			"falls": _falls(v)
			"arch": _arch(i)
			"balloons": _balloons(v)
			"pyramids": _pyramids(v)
			"obelisks": _obelisks(v)
			"crystals": _crystals(v, Color(0.25, 0.75, 1.0), 1.4, "Ice Spires")
			"obsidian": _crystals(v, Color(1.0, 0.22, 0.05), 0.55, "Obsidian Field")
			"lanterns": _sky_lanterns(v)
			"hoodoos": _hoodoos(v)
			"sakura": _great_sakura(v)
			"torii": _torii(i)
			"lighthouse": _lighthouse(v)
			"bergs": _bergs(v)
			"volcano": _volcano_view(v, peak_dir)
			"seastacks": _seastacks(v)
	# keep the speed-gantry footings (built later by events.gd) free of trees and rocks
	for k in world.K:
		if k % 2 != 1:
			continue
		var fr: Array = world.road_frame(k, 0.5)
		var rt := (fr[1] as Vector3).cross(Vector3.UP).normalized()
		for side in [-11.8, 11.8]:
			world.add_exclusion(fr[0].x + rt.x * side, fr[0].z + rt.z * side, 4.5)
	_backdrop(str(_map["backdrop"]), peak_dir)
	_birds(night)
	# the airship tours every map, low enough to make a fine subject
	var ship := Blimp.new()
	add_child(ship)
	ship.orbit(Vector3(0, 92.0, 0), 250.0, _rng.randf() * TAU)


func _process(delta: float) -> void:
	_t += delta
	for s in _spin:
		(s[0] as Node3D).rotation.y += float(s[1]) * delta
	for d in _drift:
		var a: float = float(d[4]) + _t * float(d[3])
		var c: Vector3 = d[1]
		(d[0] as Node3D).position = c + Vector3(cos(a) * float(d[2]), sin(_t * 0.3 + float(d[4])) * 3.0, sin(a) * float(d[2]))


# ------------------------------------------------------------------ placement helpers
## A road viewpoint and the place its subject should stand. Hero 0 looks across the hero lake when the map has one.
func _view(i: int) -> Dictionary:
	var k: int = [1, 4, 6, 2][i % 4]
	var fr: Array = world.road_frame(k, 0.5)
	var q: Vector3 = fr[0]
	var inward := -Vector3(q.x, 0, q.z).normalized()
	var at := q + inward * 70.0
	var lake: Vector3 = world.lake
	if i == 0 and lake.z > 0.0:
		var c := Vector3(lake.x, 0, lake.y)
		var best := 1e18
		for s in 41:
			var p: Vector3 = world.road_frame(1, s / 40.0)[0]
			if p.distance_squared_to(c) < best:
				best = p.distance_squared_to(c)
				q = p
		inward = (c - q).normalized()
		at = c + inward * (lake.z * 0.34)
		q = c - inward * (lake.z + 4.0)         # the viewpoint stands on the near shore, mirror in front
	q.y = maxf(world.height_at(q.x, q.z), world.water_level)
	at.y = world.height_at(at.x, at.z)
	# stand high enough to see over any rise between the viewpoint and the subject
	for n in range(2, 13):
		var t := n / 20.0
		var p := q.lerp(at, t)
		q.y = maxf(q.y, (world.height_at(p.x, p.z) - t * (at.y + 6.0)) / (1.0 - t) - 3.0)
	return {"eye": q, "at": at, "dir": inward, "right": inward.cross(Vector3.UP).normalized(), "k": k}


## A second viewpoint on the hero lake shore, turned `angle` radians from the road side.
func _shore(angle: float) -> Vector3:
	var lake: Vector3 = world.lake
	var c := Vector3(lake.x, 0, lake.y)
	var road: Vector3 = world.road_frame(1, 0.5)[0]
	var p := c + Vector3(road.x - c.x, 0, road.z - c.z).normalized().rotated(Vector3.UP, angle) * (lake.z + 4.0)
	p.y = maxf(world.height_at(p.x, p.z), world.water_level)
	return p


## Keep trees and rocks off the set piece and out of the line of sight that frames it.
func _clear(v: Dictionary, r: float) -> void:
	var a: Vector3 = v["eye"]
	var b: Vector3 = v["at"]
	var n := int(a.distance_to(b) / 9.0) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		world.add_exclusion(p.x, p.z, lerpf(9.0, r, float(i) / n))


func _spot(title: String, eye: Vector3, look: Vector3) -> void:
	var to := Vector3(look.x - eye.x, 0, look.z - eye.z).normalized()
	var side := to.cross(Vector3.UP).normalized()
	var p := eye + side * 6.0
	p.y = world.height_at(p.x, p.z)
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.1
	tm.outer_radius = 2.4
	ring.mesh = tm
	ring.material_override = _glow(Color(1.0, 0.78, 0.25), 2.2)
	ring.position.y = 0.25
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var lb := Label3D.new()
	lb.font = UiTheme.display_font()
	lb.text = "PHOTO SPOT\n" + title.to_upper()
	lb.font_size = 72
	lb.outline_size = 16
	lb.pixel_size = 0.009
	lb.modulate = Color(1.0, 0.9, 0.6)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position.y = 3.6
	lb.visibility_range_end = 75.0
	lb.visibility_range_begin = 7.0
	root.add_child(lb)
	world.add_exclusion(p.x, p.z, 6.0)
	spots.append({"id": "%d:%d" % [Net.map_idx, spots.size()], "name": title, "pos": p, "eye": eye + Vector3(0, 4.6, 0), "look": look, "node": root})


func nearest_spot(p: Vector3, maxd: float = 15.0) -> Dictionary:
	for s in spots:
		var q: Vector3 = s["pos"]
		if Vector2(q.x - p.x, q.z - p.z).length() < maxd:
			return s
	return {}


func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


## Make a placed set piece solid (exactly its visible triangles) and let the winch hook on to it.
func _solid(mi: Node3D, hook_h: float = 0.0) -> void:
	var b: StaticBody3D
	if mi is MeshInstance3D:
		b = Solid.mesh_body(self, (mi as MeshInstance3D).mesh, mi.transform)
	else:
		b = Solid.node_body(self, mi)
	if hook_h > 0.0:
		world._anchors.append({"pos": mi.position + Vector3(0, hook_h, 0), "label": "Landmark", "body": b})


func _mesh(mesh: Mesh, mat: Material, xf: Transform3D, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.transform = xf
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _model(file: String, pos: Vector3, yaw: float, s: float = 1.0, swap: Dictionary = {}) -> Node3D:
	var n := Assets.make(file, swap)
	if n == null:
		return null
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	add_child(n)
	return n


func _rock_mat(glow: float = 0.0, detail: float = 1.0) -> ShaderMaterial:
	var rc: Color = _map["rock_col"]
	var m := Assets.rock_material((rc * 0.62).clamp(), (rc * 1.4).clamp(), _map["rock_top"], 0.9)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("detail", detail)
	return m


func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


# ------------------------------------------------------------------ set pieces
func _falls(v: Dictionary) -> void:
	var at: Vector3 = v["at"]
	var eye: Vector3 = v["eye"]
	var wl: float = world.water_level
	var base := Vector3(at.x, (wl - 1.2) if wl > -100.0 else at.y - 1.0, at.z)
	var yaw := _yaw_to(base, eye)
	var meshes := Assets.meshes("cliff")
	if meshes.is_empty():
		return
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 1.15)
	_solid(_mesh(meshes[0], _rock_mat(), Transform3D(basis, base)), 20.0)
	_clear(v, 34.0)
	# old pines on the crest and boulders at the foot settle the wall into the landscape
	var pines := Assets.meshes("conifers_snow" if int(_map["rule"]) == 2 else "conifers")
	var boulders := Assets.meshes("rocks")
	var fl: Dictionary = _map["flora"]
	var pm := Assets.prop_material(fl["lo"], fl["hi"], fl["top"], fl["bark"], 0.3, 0.9, 0.06, 0.8, true)
	if not pines.is_empty() and _map["props"] != "palm":
		for x in [-19.0, -14.5, -9.0, -6.0, 6.5, 10.0, 15.0, 20.0]:
			var crest := 26.0 * (1.0 - 0.55 * pow(absf(x) / 23.0, 2.2)) - 1.6
			var lp := Vector3(x, crest, -9.5 - _rng.randf() * 3.0)
			_mesh(pines[_rng.randi() % pines.size()], pm, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.9, 1.5)), base + basis * lp))
	for x in [-27.0, -23.0, 23.5, 28.0]:
		var bs := _rng.randf_range(2.6, 4.6)
		_solid(_mesh(boulders[_rng.randi() % boulders.size()], _rock_mat(), Transform3D(Basis(Vector3.UP, x).scaled(Vector3.ONE * bs), base + basis * Vector3(x, 0.8, _rng.randf_range(-3.0, 1.0)))))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 20
	for j in rows:
		var t0 := float(j) / rows
		var t1 := float(j + 1) / rows
		var pts := []
		for t in [t0, t1]:
			var y: float = 23.4 * (1.0 - t)
			var z := -5.6 + 9.6 * sqrt(t)
			var w := lerpf(2.4, 4.4, t)
			pts.append([Vector3(-w, y, z), Vector3(w, y, z), 1.0 - t])
		for tri in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
			var row: Array = pts[tri[1]]
			st.set_uv(Vector2(tri[0], row[2]))
			st.add_vertex(row[tri[0]])
	var wm := ShaderMaterial.new()
	wm.shader = load("res://shaders/waterfall.gdshader")
	wm.set_shader_parameter("mask_tex", GfxTex.mask())
	wm.set_shader_parameter("bright", 0.55 if _map["night"] else 1.0)
	_mesh(st.commit(), wm, Transform3D(basis, base), false)
	var foot := base + basis * Vector3(0, 1.6, 4.5)
	_mist(foot, Vector3(5.5, 0.6, 3.0), 70, 3.5, Color(0.9, 0.96, 1.0, 0.16), 2.2)
	_spot("Silver Falls", eye, base + Vector3(0, 11.0, 0))


func _mist(pos: Vector3, box: Vector3, amount: int, size: float, col: Color, rise: float) -> void:
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = 5.0
	gp.preprocess = 5.0
	gp.draw_pass_1 = Fx.soft_quad()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = rise * 0.4
	pm.initial_velocity_max = rise
	pm.gravity = Vector3(0.25, 0, 0.1)
	pm.scale_min = size * 0.6
	pm.scale_max = size * 1.5
	pm.color = col
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	gp.process_material = pm
	gp.position = pos
	gp.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 120, 80))
	add_child(gp)


## A colossal natural arch spanning the road.
func _arch(i: int) -> void:
	var k: int = [2, 3, 6][i % 3]
	var fr: Array = world.road_frame(k, 0.55)
	var p: Vector3 = fr[0]
	var d: Vector3 = fr[1]
	p.y = world.height_at(p.x, p.z)
	var src := Assets.meshes("rock_arch")
	if src.is_empty():
		return
	var yaw := atan2(d.x, d.z)
	var sc := Vector3(2.15, 2.5, 2.4)
	var mat := _rock_mat()
	if _map["backdrop"] == "alps" and Net.map_idx == 2:
		mat = Assets.prop_material(Color(0.20, 0.45, 0.66), Color(0.66, 0.86, 1.0), Color(0.95, 0.98, 1.0), Color(0.2, 0.3, 0.4), 0.9, 0.18)
		mat.set_shader_parameter("rim", 0.9)
	_solid(_mesh(src[0], mat, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(sc), p + Vector3(0, -1.5, 0))), 16.0)
	var right := d.cross(Vector3.UP).normalized()
	for s in [-1.0, 1.0]:
		world.add_exclusion(p.x + right.x * s * 14.0, p.z + right.z * s * 14.0, 12.0)
	var eye: Vector3 = world.road_frame(k, 0.55 - 48.0 / 420.0)[0]
	eye.y = world.height_at(eye.x, eye.z)
	_clear({"eye": eye, "at": p}, 14.0)
	_spot("Titan Arch", eye, p + Vector3(0, 13.0, 0))


func _torii(i: int) -> void:
	var k: int = [2, 3, 6][i % 3]
	var lamp := _glow(Color(1.0, 0.62, 0.25), 3.2)
	for n in 4:
		var fr: Array = world.road_frame(k, 0.42 + n * 0.06)
		var p: Vector3 = fr[0]
		var d: Vector3 = fr[1]
		p.y = world.height_at(p.x, p.z)
		var yaw := atan2(d.x, d.z)
		_solid(_model("torii", p, yaw), 9.0)
	for n in 16:
		var fr2: Array = world.road_frame(k, 0.32 + n * 0.028)
		var q: Vector3 = fr2[0]
		var rt := (fr2[1] as Vector3).cross(Vector3.UP).normalized()
		for s in [-1.0, 1.0]:
			var lp: Vector3 = q + rt * s * 11.4
			lp.y = world.height_at(lp.x, lp.z)
			_solid(_model("lantern", lp, 0.0, 1.15, {"MAT_Lamp": lamp}))
			world.add_exclusion(lp.x, lp.z, 4.0)
	var eye: Vector3 = world.road_frame(k, 0.33)[0]
	eye.y = world.height_at(eye.x, eye.z)
	var at: Vector3 = world.road_frame(k, 0.48)[0]
	at.y = world.height_at(at.x, at.z) + 6.0
	_spot("Torii Path", eye, at)


func _great_sakura(v: Dictionary) -> void:
	var at: Vector3 = v["at"]
	var wl: float = world.water_level
	var y: float = maxf(at.y, wl + 0.6) if wl > -100.0 else at.y
	var base := Vector3(at.x, y - 0.6, at.z)
	var pink := Assets.prop_material(Color(0.66, 0.16, 0.36), Color(0.98, 0.58, 0.72), Color(1.0, 0.92, 0.96), Color(0.34, 0.20, 0.15), 0.8, 0.85, 0.08, 0.75, true)
	pink.set_shader_parameter("rim", 0.15)
	pink.set_shader_parameter("glow", 0.02)
	pink.set_shader_parameter("height_ref", 9.0)
	var trees := Assets.meshes("sakura")
	if trees.is_empty():
		return
	# a small rock island carries the old tree over the water
	var rocks := Assets.meshes("rocks")
	_solid(_mesh(rocks[0], _rock_mat(), Transform3D(Basis.from_scale(Vector3(12.0, 3.4, 12.0)), base + Vector3(0, -0.5, 0))))
	_solid(_mesh(trees[0], pink, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * 6.2), base)), 18.0)
	_clear(v, 24.0)
	var side: Vector3 = v["right"]
	for s in [-1.0, 1.0]:
		var p: Vector3 = base + side * s * 58.0 + (v["dir"] as Vector3) * 34.0
		p.y = world.height_at(p.x, p.z) - 0.3
		_solid(_mesh(trees[1 if s > 0.0 else 2], pink, Transform3D(Basis(Vector3.UP, s * 2.0).scaled(Vector3.ONE * 1.7), p)))
	_mist(base + Vector3(0, 9.0, 0), Vector3(16, 6, 16), 90, 0.22, Color(1.0, 0.72, 0.84, 0.95), -1.0)
	_spot("The Elder Blossom", v["eye"], base + Vector3(0, 19.0, 0))


func _pyramids(v: Dictionary) -> void:
	var dir: Vector3 = v["dir"]
	var right: Vector3 = v["right"]
	var at: Vector3 = v["eye"] + dir * 150.0
	var sand: Color = _map["rock_col"]
	for s in [[0.0, 0.0, 74.0], [62.0, 40.0, 46.0], [-70.0, 58.0, 36.0]]:
		var p: Vector3 = at + right * s[0] + dir * s[1]
		p.y = world.height_at(p.x, p.z) - 3.0
		var w: float = s[2]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tiers := int(w / 2.6)
		for i in tiers:
			var h0 := w * 0.66 * i / tiers
			var h1 := w * 0.66 * (i + 1) / tiers
			var r0 := w * 0.5 * (1.0 - float(i) / tiers)
			var r1 := r0 - w * 0.5 / tiers * 0.45
			var shade := 1.0 - (i % 2) * 0.09 - _rng.randf() * 0.07
			var c := Color((sand.r * 1.35) * shade, (sand.g * 1.25) * shade, sand.b * shade)
			var r2 := w * 0.5 * (1.0 - float(i + 1) / tiers)
			for a in 4:
				var u := Vector3(cos(a * PI / 2.0 + PI / 4.0), 0, sin(a * PI / 2.0 + PI / 4.0)) * 1.4142
				var n := Vector3(cos((a + 1) * PI / 2.0 + PI / 4.0), 0, sin((a + 1) * PI / 2.0 + PI / 4.0)) * 1.4142
				_quad(st, u * r0 + Vector3.UP * h0, n * r0 + Vector3.UP * h0, n * r1 + Vector3.UP * h1, u * r1 + Vector3.UP * h1, c)
				_quad(st, u * r1 + Vector3.UP * h1, n * r1 + Vector3.UP * h1, n * r2 + Vector3.UP * h1, u * r2 + Vector3.UP * h1, c.darkened(0.2))
		st.generate_normals()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.9
		m.normal_enabled = true
		m.normal_texture = GfxTex.normal_map()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.09
		m.rim_enabled = true
		m.rim = 0.3
		_solid(_mesh(st.commit(), m, Transform3D(Basis.IDENTITY, p)), w * 0.3)
		var cap := CylinderMesh.new()
		cap.top_radius = 0.0
		cap.bottom_radius = w * 0.075
		cap.height = w * 0.085
		cap.radial_segments = 4
		cap.rings = 1
		_mesh(cap, _glow(Color(1.0, 0.72, 0.22), 1.6), Transform3D(Basis(Vector3.UP, PI / 4.0), p + Vector3(0, w * 0.66 + cap.height * 0.5, 0)))
		world.add_exclusion(p.x, p.z, w * 0.72)
	_clear({"eye": v["eye"], "at": at}, 40.0)
	at.y = world.height_at(at.x, at.z)
	_spot("Kings of the Sand", v["eye"], at + Vector3(0, 22.0, 0))


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_smooth_group(-1)
	for p in [a, c, b, a, d, c]:
		st.add_vertex(p)


func _obelisks(v: Dictionary) -> void:
	var fr: Array = world.road_frame(int(v["k"]), 0.5)
	var lamp := _glow(Color(1.0, 0.7, 0.2), 1.8)
	for n in 5:
		var f: Array = world.road_frame(int(v["k"]), 0.40 + n * 0.055)
		var rt := (f[1] as Vector3).cross(Vector3.UP).normalized()
		for s in [-1.0, 1.0]:
			var p: Vector3 = (f[0] as Vector3) + rt * s * 16.0
			p.y = world.height_at(p.x, p.z) - 0.4
			_solid(_model("obelisk", p, _rng.randf() * 0.2, 1.0, {"MAT_Gold": lamp}), 16.0)
			world.add_exclusion(p.x, p.z, 7.0)
	var eye: Vector3 = world.road_frame(int(v["k"]), 0.31)[0]
	eye.y = world.height_at(eye.x, eye.z)
	var at: Vector3 = fr[0]
	at.y = world.height_at(at.x, at.z) + 8.0
	_spot("Avenue of Suns", eye, at)


func _crystals(v: Dictionary, col: Color, glow: float, title: String) -> void:
	var meshes := Assets.meshes("crystals")
	if meshes.is_empty():
		return
	var mat := Assets.prop_material(col.darkened(0.82), col.darkened(0.25), col.lightened(0.55), Color(0.1, 0.1, 0.1), 0.9, 0.08)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("rim", 1.2)
	mat.set_shader_parameter("rim_col", col.lightened(0.4))
	mat.set_shader_parameter("detail", 0.3)
	if title == "Obsidian Field":     # black volcanic glass with ember-red edges
		mat = Assets.prop_material(Color(0.012, 0.008, 0.012), Color(0.05, 0.03, 0.045), Color(0.55, 0.10, 0.03), Color(0.1, 0.1, 0.1), 0.6, 0.08)
		mat.set_shader_parameter("rim", 1.6)
		mat.set_shader_parameter("rim_col", Color(1.0, 0.30, 0.05))
		mat.set_shader_parameter("glow", 0.0)
	var at: Vector3 = v["eye"] + (v["dir"] as Vector3) * 46.0
	for i in 26:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * 30.0
		var p := at + Vector3(cos(a) * r, 0, sin(a) * r)
		if world.road_weight(p.x, p.z) > 0.1:
			continue
		p.y = world.height_at(p.x, p.z) - 0.2
		var s := 4.4 if i == 0 else _rng.randf_range(0.45, 1.5)
		if i == 0:
			p = Vector3(at.x, world.height_at(at.x, at.z), at.z)
		_solid(_mesh(meshes[i % meshes.size()], mat, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), p)))
	var ol := OmniLight3D.new()
	ol.light_color = col
	ol.light_energy = 2.5 if title != "Obsidian Field" else 1.2
	ol.omni_range = 34.0
	ol.position = at + Vector3(0, world.height_at(at.x, at.z) + 6.0, 0)
	ol.position.y = world.height_at(at.x, at.z) + 6.0
	add_child(ol)
	world.add_exclusion(at.x, at.z, 30.0)
	_clear({"eye": v["eye"], "at": at}, 20.0)
	at.y = world.height_at(at.x, at.z)
	_spot(title, v["eye"], at + Vector3(0, 7.0, 0))


func _hoodoos(v: Dictionary) -> void:
	var meshes := Assets.meshes("pillars")
	if meshes.is_empty():
		return
	var mat := _rock_mat()
	var at: Vector3 = v["eye"] + (v["dir"] as Vector3) * 68.0
	for i in 22:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * 36.0
		var p := at + Vector3(cos(a) * r, 0, sin(a) * r)
		if world.road_weight(p.x, p.z) > 0.05:
			continue
		p.y = world.height_at(p.x, p.z) - 0.5
		var s := _rng.randf_range(1.2, 3.0)
		_solid(_mesh(meshes[i % meshes.size()], mat, Transform3D(Basis(Vector3.UP, a).scaled(Vector3(s * 0.8, s, s * 0.8)), p)), 7.0 * s)
	world.add_exclusion(at.x, at.z, 40.0)
	_clear({"eye": v["eye"], "at": at}, 24.0)
	at.y = world.height_at(at.x, at.z)
	_spot("Stone Cathedral", v["eye"], at + Vector3(0, 12.0, 0))


func _lighthouse(v: Dictionary) -> void:
	var at: Vector3 = v["at"]
	var wl: float = world.water_level
	var base := Vector3(at.x, maxf(at.y, wl + 0.3) - 0.5, at.z)
	var rocks := Assets.meshes("rocks")
	_solid(_mesh(rocks[1], _rock_mat(), Transform3D(Basis.from_scale(Vector3(8.0, 3.0, 8.0)), base + Vector3(0, -1.8, 0))))
	_solid(_model("lighthouse", base, _yaw_to(base, v["eye"]), 1.25), 26.0)
	_clear(v, 20.0)
	var pivot := Node3D.new()
	pivot.position = base + Vector3(0, 27.0, 0)
	add_child(pivot)
	_spin.append([pivot, 0.55])
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/beam.gdshader")
	bm.set_shader_parameter("beam_color", Color(1.0, 0.85, 0.55, 0.32))
	for s in [-1.0, 1.0]:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 5.5
		cm.height = 70.0
		cm.cap_top = false
		cm.cap_bottom = false
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = bm
		mi.rotation = Vector3(0, 0, s * PI / 2.0)
		mi.position = Vector3(s * 36.0, 0, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.85, 0.55)
		sl.light_energy = 8.0
		sl.spot_range = 130.0
		sl.spot_angle = 9.0
		sl.rotation = Vector3(-0.16, -s * PI / 2.0, 0)
		pivot.add_child(sl)
	_spot("Keeper's Light", v["eye"], base + Vector3(0, 16.0, 0))


func _bergs(v: Dictionary) -> void:
	var lake: Vector3 = world.lake
	var rocks := Assets.meshes("rocks")
	var mat := Assets.prop_material(Color(0.24, 0.52, 0.74), Color(0.70, 0.90, 1.0), Color(0.97, 0.99, 1.0), Color(0.3, 0.4, 0.5), 1.0, 0.15)
	mat.set_shader_parameter("rim", 1.0)
	mat.set_shader_parameter("glow", 0.06)
	var wl: float = world.water_level
	var c := Vector3(lake.x, wl, lake.y) if lake.z > 0.0 else v["at"] as Vector3
	for i in 14:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(12.0, maxf(20.0, lake.z * 0.82))
		var p := c + Vector3(cos(a) * r, -0.5, sin(a) * r)
		var s := _rng.randf_range(0.9, 3.4)
		_solid(_mesh(rocks[i % rocks.size()], mat, Transform3D(Basis(Vector3.UP, a).scaled(Vector3(s, s * _rng.randf_range(0.6, 1.5), s)), p)))
	var eye: Vector3 = v["eye"]
	var e2 := _shore(1.25)
	_clear({"eye": e2, "at": c}, 18.0)
	_spot("Drifting Ice", e2, c + Vector3(0, 2.0, 0))


func _seastacks(v: Dictionary) -> void:
	var lake: Vector3 = world.lake
	var rocks := Assets.meshes("rocks")
	var palms := Assets.meshes("palms")
	var wl: float = world.water_level
	var c := Vector3(lake.x, wl, lake.y) if lake.z > 0.0 else v["at"] as Vector3
	var rm := _rock_mat()
	var fl: Dictionary = _map["flora"]
	var lm := Assets.prop_material(fl["lo"], fl["hi"], fl["top"], fl["bark"], 0.3, 0.8, 0.14, 0.8, true)
	for i in 7:
		var a := i * TAU / 7.0 + 0.4
		var p := c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(16.0, lake.z * 0.72)
		var s := _rng.randf_range(2.6, 5.5)
		var tall := _rng.randf_range(1.6, 2.6)
		_solid(_mesh(rocks[i % rocks.size()], rm, Transform3D(Basis(Vector3.UP, a).scaled(Vector3(s, s * tall, s)), p)), s * tall)
		if not palms.is_empty() and i % 2 == 0:
			_mesh(palms[i % palms.size()], lm, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * 1.7), p + Vector3(0, s * tall * 0.80, 0)))
	var e2 := _shore(-1.25)
	_clear({"eye": e2, "at": c}, 20.0)
	_spot("Emerald Stacks", e2, c + Vector3(0, 6.0, 0))


func _volcano_view(v: Dictionary, dir: Vector3) -> void:
	_spot("Heart of Fire", v["eye"], dir * 1170.0 + Vector3(0, 260.0, 0))


func _sky_lanterns(v: Dictionary) -> void:
	var at: Vector3 = v["eye"] + (v["dir"] as Vector3) * 75.0
	at.y = maxf(world.height_at(at.x, at.z), world.water_level) + 3.0
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 0.95, 0.7)
	_flock(box, at, 130, Vector3(55, 8, 55), Color(1.0, 0.55, 0.18), 1.0, 3.4)
	_clear({"eye": v["eye"], "at": at}, 14.0)
	_spot("Lantern Rise", v["eye"], at + Vector3(0, 26.0, 0))


func _flock(mesh: Mesh, centre: Vector3, count: int, spread: Vector3, col: Color, mode: float, energy: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var off := Vector3(_rng.randf_range(-1, 1) * spread.x, _rng.randf_range(0, 1) * spread.y, _rng.randf_range(-1, 1) * spread.z)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, off))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flock.gdshader")
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("energy", energy)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 200, 400))
	add_child(mi)


func _birds(night: bool) -> void:
	if night or _map["water_kind"] == "lava":
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		for p in [Vector3(0, 0, 0.35), Vector3(s * 1.5, 0, -0.3), Vector3(0, 0, -0.15)]:
			st.add_vertex(p)
	var m := st.commit()
	for i in 2:
		var a := _rng.randf() * TAU
		_flock(m, Vector3(cos(a) * 180.0, 75.0 + i * 20.0, sin(a) * 180.0), 16, Vector3(8, 4, 8), Color(0.08, 0.08, 0.1), 0.0, 1.0)


func _balloons(v: Dictionary) -> void:
	var profile := [Vector2(1.1, 0.0), Vector2(2.6, 1.8), Vector2(4.6, 4.6), Vector2(5.5, 7.4), Vector2(5.2, 9.8), Vector2(3.8, 11.8), Vector2(1.8, 12.9), Vector2(0.02, 13.2)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		for s in 32:
			var a0 := TAU * s / 32.0
			var a1 := TAU * (s + 1) / 32.0
			var p0: Vector2 = profile[i]
			var p1: Vector2 = profile[i + 1]
			var q := [Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x), Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x), Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x), Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_smooth_group(0)
				st.add_vertex(q[k])
	st.index()
	st.generate_normals()
	var env := st.commit()
	var cols := [[Color(0.92, 0.18, 0.12), Color(1.0, 0.85, 0.5)], [Color(0.1, 0.45, 0.85), Color(0.95, 0.95, 0.9)], [Color(0.95, 0.55, 0.05), Color(0.45, 0.1, 0.55)], [Color(0.05, 0.6, 0.45), Color(1.0, 0.9, 0.3)]]
	var shader: Shader = load("res://shaders/balloon.gdshader")
	var mid: Vector3 = v["eye"] + (v["dir"] as Vector3) * 130.0
	mid.y = world.height_at(mid.x, mid.z) + 48.0
	for n in 7:
		var root := Node3D.new()
		add_child(root)
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("col_a", cols[n % 4][0])
		m.set_shader_parameter("col_b", cols[n % 4][1])
		m.set_shader_parameter("burner", 1.4 if _map["night"] else 0.25)
		var mi := MeshInstance3D.new()
		mi.mesh = env
		mi.material_override = m
		root.add_child(mi)
		var bk := BoxMesh.new()
		bk.size = Vector3(1.4, 1.1, 1.4)
		var bmi := MeshInstance3D.new()
		bmi.mesh = bk
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.3, 0.18, 0.08)
		bmi.material_override = wood
		bmi.position.y = -2.4
		root.add_child(bmi)
		for x in [-0.65, 0.65]:
			var rope := BoxMesh.new()
			rope.size = Vector3(0.05, 2.4, 0.05)
			var rmi := MeshInstance3D.new()
			rmi.mesh = rope
			rmi.material_override = wood
			rmi.position = Vector3(x, -0.8, 0)
			root.add_child(rmi)
		var s := 1.0 + _rng.randf() * 0.5
		root.scale = Vector3.ONE * s
		var off := Vector3(_rng.randf_range(-80, 80), _rng.randf_range(-16, 36), _rng.randf_range(-70, 70))
		if n == 0:
			off = Vector3(0, -8, 0)
		_drift.append([root, mid + off, 14.0, 0.03 + _rng.randf() * 0.03, _rng.randf() * TAU])
		root.position = mid + off
	_spot("Balloon Fiesta", v["eye"], mid + Vector3(0, 6.0, 0))


# ------------------------------------------------------------------ horizon
func _ridge(noise: FastNoiseLite, a: float, style: String, t: float) -> float:
	var p := Vector2(cos(a), sin(a)) * 420.0
	var n := noise.get_noise_2d(p.x, p.y)
	var n2 := noise.get_noise_2d(p.x * 3.1 + t * 210.0, p.y * 3.1 - t * 160.0)
	var env := sin(clampf(t, 0.0, 1.0) * PI)
	var h := 0.0
	match style:
		"alps": h = (70.0 + pow(1.0 - absf(n), 2.4) * 210.0 + n2 * 55.0)
		"fjord": h = (60.0 + pow(1.0 - absf(n), 3.0) * 250.0 + n2 * 40.0)
		"mesa":
			h = 60.0 + clampf(n * 3.0, -0.4, 1.0) * 120.0 + n2 * 14.0
			h = lerpf(h, floorf(h / 34.0) * 34.0, 0.8)
		"dunes": h = 55.0 + n * 60.0 + sin(a * 23.0 + n * 6.0) * 12.0
		"fuji": h = 55.0 + absf(n) * 90.0 + n2 * 14.0
		"volcano": h = 55.0 + pow(1.0 - absf(n), 2.0) * 110.0 + n2 * 45.0
		"karst": h = 25.0 + pow(clampf(n * 2.2 + n2 * 0.8, 0.0, 1.0), 0.5) * 175.0
	return maxf(h, 8.0) * pow(env, 0.8)


func _backdrop(style: String, peak_dir: Vector3) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = Net.world_seed + 404 + Net.map_idx
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_octaves = 4
	var rock: Color = _map["mount"]
	var peak: Color = _map["peak"]
	var low: Color = (_map["flora"]["lo"] as Color).lerp(rock, 0.4)
	var rot: Vector3 = _map["sun_rot"]
	var sd := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))).z
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/backdrop.gdshader")
	mat.set_shader_parameter("sun_dir", sd)
	mat.set_shader_parameter("sun_col", _map["sun"] if not _map["night"] else Color(0.40, 0.52, 0.85))
	var sky_cols: Array = world.sky_colors(_map)
	mat.set_shader_parameter("mid_col", sky_cols[0])
	mat.set_shader_parameter("hor_col", _map["sky_hor"])
	if style in ["alps", "fjord"]:
		mat.set_shader_parameter("snow_line", 128.0)
		mat.set_shader_parameter("snow_col", peak)
	mat.set_shader_parameter("shade", (_map["sky_top"] as Color).lerp(Color(0.5, 0.55, 0.65), 0.35))
	mat.set_shader_parameter("haze_amt", 0.24 if _map["night"] else 0.34)
	mat.set_shader_parameter("mask_tex", GfxTex.mask())
	var seg := 480
	var rings := 22
	var near_pts: Array = []
	# two ranges give depth: a near, darker one and a taller one behind it
	for layer in [[800.0, 990.0, 0.55, 0.0], [960.0, 1240.0, 1.0, 1.7]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pts: Array = []
		for j in rings + 1:
			var t := float(j) / rings
			for i in seg:
				var a := TAU * i / seg
				var r: float = lerpf(layer[0], layer[1], t) + noise.get_noise_2d(i * 9.0, j * 31.0) * 26.0
				var h := _ridge(noise, a + float(layer[3]), style, t) * float(layer[2])
				if style != "dunes" and style != "mesa":
					# crags and gullies: ridged detail that grows with height
					var c1 := 1.0 - absf(noise.get_noise_2d(cos(a) * 2100.0 + t * 300.0, sin(a) * 2100.0))
					h += (c1 * c1 - 0.6) * minf(h, 150.0) * 0.22 * sin(t * PI)
				pts.append(Vector3(cos(a) * r, h - 14.0, sin(a) * r))
		var cols: Array = []
		for p in pts:
			var v: Vector3 = p
			var k := smoothstep(20.0, 80.0, v.y)
			var c := low.lerp(rock, k)
			if style == "mesa":
				c = c.lerp(peak, 0.55 * (0.5 + 0.5 * sin(v.y * 0.19)))
			elif style == "dunes":
				c = rock.lerp(peak, smoothstep(20.0, 100.0, v.y))
			elif style == "karst":
				c = low.lerp(peak, smoothstep(30.0, 90.0, v.y)).lerp(rock, smoothstep(120.0, 170.0, v.y))
			cols.append(c)
		for i in pts.size():
			st.set_color(cols[i])
			st.add_vertex(pts[i])
		for j in rings:
			for i in seg:
				var a := j * seg + i
				var b := j * seg + (i + 1) % seg
				for k: int in [a, a + seg, b, b, a + seg, b + seg]:
					st.add_index(k)
		st.generate_normals()
		if near_pts.is_empty():
			near_pts = pts
		_mesh(st.commit(), mat, Transform3D.IDENTITY, false)
	if style in ["alps", "fjord", "fuji", "karst"]:
		_far_forest(mat, near_pts, seg, rings, low)
	if style == "fuji":
		_cone(mat, peak_dir * 1170.0, 420.0, 440.0, Color(0.30, 0.31, 0.50), peak, 0.0)
	elif style == "volcano":
		var at := peak_dir * 1170.0
		_cone(mat, at, 420.0, 420.0, rock, Color(0.20, 0.12, 0.11), 1.0)
		var top := at + Vector3(0, 410.0, 0)
		_mist(top, Vector3(24, 6, 24), 60, 46.0, Color(0.16, 0.11, 0.11, 0.55), 17.0)
		_mist(top, Vector3(20, 2, 20), 50, 3.0, Color(1.0, 0.45, 0.08, 0.95), 26.0)


## Thousands of small conifers on the near range: one draw call that turns bare slopes into forest.
func _far_forest(mat: Material, pts: Array, seg: int, rings: int, low: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 5
	for tier in [[0.0, 0.34, 0.62], [0.30, 0.25, 1.0]]:
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			for v: Vector3 in [Vector3(cos(a0) * tier[1], tier[0], sin(a0) * tier[1]), Vector3(0, tier[2], 0), Vector3(cos(a1) * tier[1], tier[0], sin(a1) * tier[1])]:
				st.set_color(Color.WHITE)
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var clump := FastNoiseLite.new()
	clump.seed = Net.world_seed + 909
	clump.frequency = 0.012
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	for _n in 30000:
		if xfs.size() >= 7000:
			break
		var i := _rng.randi() % seg
		var j := _rng.randi() % rings
		var a := j * seg + i
		var b := j * seg + (i + 1) % seg
		var p: Vector3 = (pts[a] as Vector3).lerp(pts[b], _rng.randf()).lerp((pts[a + seg] as Vector3).lerp(pts[b + seg], _rng.randf()), _rng.randf())
		if p.y > 92.0 or p.y < -6.0 or clump.get_noise_2d(p.x, p.z) < -0.12:
			continue
		var h := _rng.randf_range(13.0, 24.0)
		xfs.append(Transform3D(Basis.from_scale(Vector3(h, h, h)), p - Vector3(0, 2.0, 0)))
		cols.append(low.darkened(_rng.randf_range(0.05, 0.4)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## One great cone: ribbed flanks, a jagged snow line (or lava streams running down from a glowing crater).
func _cone(mat: Material, at: Vector3, radius: float, height: float, rock: Color, cap: Color, lava: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 120
	var rings := 22
	var pts: Array = []
	var cols: Array = []
	for j in rings + 1:
		var t := float(j) / rings
		for i in seg:
			var a := TAU * i / seg
			var rib := sin(a * 17.0 + sin(a * 5.0) * 2.0) * 0.035 + sin(a * 41.0) * 0.014
			var r := radius * pow(1.0 - t, 1.55) * (1.0 + rib * (1.0 - t * 0.5) * 2.0) + radius * 0.075
			var y := height * t - 16.0
			pts.append(at + Vector3(cos(a) * r, y, sin(a) * r))
			var snow_at := 0.64 + 0.07 * sin(a * 9.0) + 0.05 * sin(a * 23.0 + 1.0)
			var c := rock.lerp(cap, smoothstep(snow_at - 0.015, snow_at + 0.015, t)) if lava < 0.5 else rock.lerp(cap, t)
			if lava > 0.5:
				var stream := absf(sin(a * 4.0 + sin(t * 9.0 + a) * 0.8))
				if (stream < 0.10 and t > 0.28 + 0.2 * sin(a * 7.0)) or t > 0.965:
					c.a = 0.05
			cols.append(c)
	for j in rings:
		for i in seg:
			var a := j * seg + i
			var b := j * seg + (i + 1) % seg
			var c2 := a + seg
			var d := b + seg
			for k in [a, c2, b, b, c2, d]:
				st.set_smooth_group(-1)
				st.set_color(cols[k])
				st.add_vertex(pts[k])
	# closing crater / summit
	var centre := at + Vector3(0, height - (30.0 if lava > 0.5 else -4.0), 0)
	for i in seg:
		var a := rings * seg + i
		var b := rings * seg + (i + 1) % seg
		var cc: Color = cols[a]
		for pair in [[centre, Color(cap.r, cap.g, cap.b, 0.0 if lava > 0.5 else 1.0)], [pts[b], cols[b]], [pts[a], cc]]:
			st.set_smooth_group(-1)
			st.set_color(pair[1])
			st.add_vertex(pair[0])
	st.generate_normals()
	_mesh(st.commit(), mat, Transform3D.IDENTITY, false)
