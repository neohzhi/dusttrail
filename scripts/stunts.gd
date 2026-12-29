extends Node3D
## Things to jump, boost and collect (all generated from the world seed, so every player sees the same course):
##  - stunt ramps (kickers) beside the race line and a small stunt park near the start
##  - nitro pads: drive over one for a burst of speed and a boost refill
##  - coin lines and coin arcs over the ramps (cash + style)
## Collisions, pads and coins are evaluated on each PC for its own truck only, so nothing here is networked.

signal coin_collected(total_chain: int)
signal pad_hit
signal ramp_ready

const Assets := preload("res://scripts/assets.gd")
const GfxTex := preload("res://scripts/gfx_tex.gd")
const Fx := preload("res://scripts/fx.gd")
const Maps := preload("res://scripts/maps.gd")

const COIN_RESPAWN := 110.0
const SAMPLE := 1.4        # spacing of set-piece footprint samples, m
const PASS_UNDER := 0.35   # a truck simply rolls over anything lower than this above the ground
const PASS_OVER := 10.0    # and a jump never reaches anything higher than this

var world: Node3D
var ramps: Array = []              # {pos: Vector3, dir: Vector3, len, wid, hgt}
var pads: Array = []               # {pos, dir, node, cd}
var _coin_pos: PackedVector3Array = PackedVector3Array()
var _coin_alive: Array = []
var _coin_back: Array = []         # respawn time (seconds, game clock) per coin, 0 = alive
var _coin_mm: MultiMesh
var _coin_mmi: MultiMeshInstance3D
var _clock := 0.0
var _chain := 0
var _chain_t := 0.0
var _scan := 0
var _rng := RandomNumberGenerator.new()
var _pad_mat: ShaderMaterial
var _ramp_mat: StandardMaterial3D
var _blocked: Dictionary = {}   # 2 m ground cells (Vector2i) covered by a solid set piece
var _blocked_near: Dictionary = {}


func setup(w: Node3D) -> void:
	world = w
	_rng.seed = Net.world_seed * 31 + 7777 + Net.map_idx * 13
	_ramp_mat = StandardMaterial3D.new()
	_ramp_mat.vertex_color_use_as_albedo = true
	_ramp_mat.roughness = 0.75
	_pad_mat = ShaderMaterial.new()
	_pad_mat.shader = load("res://shaders/boost_pad.gdshader")
	_map_set_pieces()
	_place_ramps()
	_place_pads()
	_place_coins()
	_build_coin_mesh()


# ------------------------------------------------------------------ placement
## Set pieces (torii, lanterns, arches and other landmarks) have collision but no entry in
## world.props_near(). Note which ground they cover, so no ramp, pad or coin lands in one.
func _map_set_pieces() -> void:
	var ground: Dictionary = {}   # terrain height per 2 m patch, shared by many triangles
	for node in world.find_children("*", "StaticBody3D", true, false):
		if not node.has_meta("label"):
			continue          # terrain and other plain colliders
		for child in node.get_children():
			var cs := child as CollisionShape3D
			if cs == null or not cs.shape is ConcavePolygonShape3D:
				continue
			var faces := (cs.shape as ConcavePolygonShape3D).get_faces()
			var xf := (node as StaticBody3D).global_transform * cs.transform
			for i in range(0, faces.size(), 3):
				var j := i + 1
				_mark_triangle(xf * faces[i], xf * faces[j], xf * faces[j + 1], ground)


func _mark_triangle(a: Vector3, b: Vector3, c: Vector3, ground: Dictionary) -> void:
	var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
	var steps := maxi(1, ceili(longest / SAMPLE))
	var mid := (a + b + c) / 3.0
	var patch := Vector2i(floori(mid.x * 0.5), floori(mid.z * 0.5))
	if not ground.has(patch):
		ground[patch] = float(world.height_at(mid.x, mid.z))
	var floor_y: float = ground[patch]
	for i in steps + 1:
		for j in steps + 1 - i:
			var p := a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
			if p.y - floor_y > PASS_UNDER and p.y - floor_y < PASS_OVER:
				_blocked[Vector2i(floori(p.x * 0.5), floori(p.z * 0.5))] = true
				_blocked_near[Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))] = true


func _near_set_piece(p: Vector3, r: float) -> bool:
	var any := false    # coarse pass first: most of the map has no set piece at all
	for i in range(floori((p.x - r - 1.0) / 16.0), floori((p.x + r + 1.0) / 16.0) + 1):
		for j in range(floori((p.z - r - 1.0) / 16.0), floori((p.z + r + 1.0) / 16.0) + 1):
			any = any or _blocked_near.has(Vector2i(i, j))
	if not any:
		return false
	var centre := Vector2i(floori(p.x * 0.5), floori(p.z * 0.5))
	var reach := ceili(r * 0.5)
	var limit := (r + 1.0) * (r + 1.0)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			if 4 * (dx * dx + dz * dz) <= limit and _blocked.has(centre + Vector2i(dx, dz)):
				return true
	return false


## A spot is usable when it is dry, nearly flat, away from gates and other stunts, and no tree / rock
## is on the ramp, on the run-up before it, or on the landing zone after it.
func _ground_ok(p: Vector3, dir: Vector3, length: float, width: float, flat: float = 0.7, run_up: float = 9.0, landing: float = 24.0) -> bool:
	var h := float(world.height_at(p.x, p.z))
	if h < float(world.water_level) + 1.0:
		return false
	var right := dir.cross(Vector3.UP).normalized()
	var worst := 0.0
	for f in [0.0, 0.5, 1.0]:
		for s in [-0.5, 0.0, 0.5]:
			var q: Vector3 = p + dir * length * f + right * width * s
			var qh := float(world.height_at(q.x, q.z))
			if qh < float(world.water_level) + 0.6:
				return false
			worst = maxf(worst, absf(qh - h))
	if worst > flat or world._near_gate(p):
		return false
	var clear := width * 0.5 + 1.6
	var d := -run_up
	while d <= length + landing:
		var q2: Vector3 = p + dir * d
		var r := clear if d < length + 6.0 else 4.5
		if world.props_near(q2.x, q2.z, r):
			return false
		if _in_ramp_zone(q2, 20.0 if length > 10.0 else 6.0):
			return false
		var q2h := float(world.height_at(q2.x, q2.z))
		if d <= length + 2.0 and (absf(q2h - h) > 1.6 or float(world._normal_y(q2.x, q2.z)) < 0.88):
			return false
		if d < length and world._surface_from(q2.x, q2.z, q2h, world._normal_y(q2.x, q2.z)) == Maps.MUD:
			return false
		if d > length and float(world.height_at(q2.x, q2.z)) < float(world.water_level) + 0.3:
			return false
		d += 2.5
	for r2 in ramps:
		if (r2["pos"] as Vector3).distance_to(p) < (26.0 if length > 10.0 else 14.0):
			return false
	for pd in pads:
		if (pd["pos"] as Vector3).distance_to(p) < (14.0 if length > 10.0 else 9.0):
			return false
	# last, as it is the costliest: nothing solid on the run-up, the ramp or the landing
	d = -run_up
	while d <= length + landing:
		if _near_set_piece(p + dir * d, clear if d < length + 6.0 else 4.5):
			return false
		d += 2.0
	return true


## True when a point lies on an existing ramp, on its run-up, or (up to `after` m) beyond its lip.
func _in_ramp_zone(q: Vector3, after: float) -> bool:
	for rr in ramps:
		var rd: Dictionary = rr
		var dir: Vector3 = rd["dir"]
		var rel: Vector3 = q - (rd["pos"] as Vector3)
		var along := rel.x * dir.x + rel.z * dir.z
		var lat := rel.x * dir.z - rel.z * dir.x
		if along > -12.0 and along < float(rd["len"]) + after and absf(lat) < float(rd["wid"]) * 0.5 + 3.0:
			return true
	return false


func _add_ramp(p: Vector3, dir: Vector3, length: float, width: float, height: float) -> void:
	# base sits on the highest ground under the footprint; the sides are skirted down into the hill
	var right := dir.cross(Vector3.UP).normalized()
	var top := p.y
	for f in [0.0, 0.5, 1.0]:
		for s in [-0.5, 0.0, 0.5]:
			var q: Vector3 = p + dir * length * f + right * width * s
			top = maxf(top, float(world.height_at(q.x, q.z)))
	var base := Vector3(p.x, top - 0.05, p.z)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mesh := _ramp_mesh(length, width, height)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var deck := ShaderMaterial.new()
	deck.shader = load("res://shaders/ramp.gdshader")
	deck.set_shader_parameter("mask_tex", GfxTex.mask())
	deck.set_shader_parameter("normal_tex", GfxTex.normal_map())
	deck.set_shader_parameter("ramp_len", length)
	deck.set_shader_parameter("ramp_wid", width)
	mi.material_override = deck
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), base)
	# lip markers with lamps and pennants so ramps read from far away
	for sx in [-1.0, 1.0]:
		var post := Assets.part("marker", "Marker")
		if post != null:
			post.position = Vector3(sx * (width * 0.5 + 0.12), height - 0.05, length - 0.12)
			body.add_child(post)
	ramps.append({"pos": base, "dir": dir, "len": length, "wid": width, "hgt": height})
	var ez := -8.0
	while ez <= length + 2.0:
		var ep: Vector3 = base + dir * ez
		world.add_exclusion(ep.x, ep.z, width * 0.5 + 1.4)
		ez += 3.0


## Hardware around a boost pad, every piece seated on the ground: lit side rails, raised chevrons and corner
## emitters. All of it is low enough to drive straight over, so none of it is solid.
func _dress_pad(p: Vector3, dir: Vector3) -> void:
	var right := dir.cross(Vector3.UP).normalized()
	for side in [-2.72, 2.72]:
		for f in [-3.0, -1.0, 1.0, 3.0]:
			_seat_part("Rail", p + dir * f + right * side, dir, side > 0.0)
	for f in [-2.3, 0.0, 2.3]:
		_seat_part("Arrow", p + dir * f, dir, false)
	for side in [-2.72, 2.72]:
		for f in [-4.35, 4.35]:
			_seat_part("Emitter", p + dir * f + right * side, dir, false)


## Place a boost-pad part on the terrain, pitched and rolled with the ground under it.
func _seat_part(part: String, at: Vector3, dir: Vector3, flip: bool) -> void:
	var mi := Assets.part("boostpad", part)
	if mi == null:
		return
	var right := dir.cross(Vector3.UP).normalized()
	var fwd := Vector3(dir.x * 1.6, world.height_at(at.x + dir.x * 0.8, at.z + dir.z * 0.8) - world.height_at(at.x - dir.x * 0.8, at.z - dir.z * 0.8), dir.z * 1.6).normalized()
	var side := Vector3(right.x * 1.6, world.height_at(at.x + right.x * 0.8, at.z + right.z * 0.8) - world.height_at(at.x - right.x * 0.8, at.z - right.z * 0.8), right.z * 1.6).normalized()
	var up := side.cross(fwd).normalized()
	var x := up.cross(fwd).normalized()
	var b := Basis(x, up, fwd)
	if flip:
		b = b * Basis(Vector3.UP, PI)
	mi.transform = Transform3D(b, Vector3(at.x, world.height_at(at.x, at.z) + 0.04, at.z))
	mi.visibility_range_end = 260.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Curved kicker: low entry, steeper lip. Local space: +Z is the climbing direction, y=0 is the base plane.
func _ramp_mesh(length: float, width: float, height: float) -> ArrayMesh:
	var segs := 10
	var hw := width * 0.5
	var skirt := 3.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yel := Color(0.95, 0.72, 0.12)
	var blk := Color(0.16, 0.16, 0.18)
	# entry apron: a long shallow wedge that sinks into the ground, so wherever the terrain in front of the
	# ramp is lower than its base the wedge meets it flush (no kerb to get stuck on)
	_quad(st, Vector3(-hw, -2.4, -8.0), Vector3(hw, -2.4, -8.0), Vector3(hw, 0.0, 0.0), Vector3(-hw, 0.0, 0.0), blk)
	_quad(st, Vector3(-hw, -skirt, -8.0), Vector3(-hw, -2.4, -8.0), Vector3(-hw, 0.0, 0.0), Vector3(-hw, -skirt, 0.0), blk)
	_quad(st, Vector3(hw, -2.4, -8.0), Vector3(hw, -skirt, -8.0), Vector3(hw, -skirt, 0.0), Vector3(hw, 0.0, 0.0), blk)
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var z0 := length * t0
		var z1 := length * t1
		var y0 := height * pow(t0, 1.7)
		var y1 := height * pow(t1, 1.7)
		var col := yel if i % 2 == 0 else blk
		# top surface
		_quad(st, Vector3(-hw, y0, z0), Vector3(hw, y0, z0), Vector3(hw, y1, z1), Vector3(-hw, y1, z1), col)
		# side walls (down to -skirt)
		_quad(st, Vector3(-hw, -skirt, z0), Vector3(-hw, y0, z0), Vector3(-hw, y1, z1), Vector3(-hw, -skirt, z1), col.darkened(0.25))
		_quad(st, Vector3(hw, y0, z0), Vector3(hw, -skirt, z0), Vector3(hw, -skirt, z1), Vector3(hw, y1, z1), col.darkened(0.25))
	# back wall (the vertical lip face)
	_quad(st, Vector3(hw, -skirt, length), Vector3(-hw, -skirt, length), Vector3(-hw, height, length), Vector3(hw, height, length), blk)
	st.generate_normals()
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)


func _place_ramps() -> void:
	var K: int = world._cp_pos.size()
	# kickers on and beside the road: two per straight, one on the centre line, one just off it
	for k in K:
		for slot in 2:
			for _try in 40:
				var t := (0.16 + 0.12 * slot * 0) + (0.12 + 0.30 * float(slot)) + _rng.randf() * 0.18
				var fr: Array = world.road_frame(k, t)
				var dir: Vector3 = fr[1]
				var right := dir.cross(Vector3.UP).normalized()
				var side := _rng.randf_range(-3.0, 3.0) if slot == 0 else (_rng.randf_range(11.0, 22.0) * (1.0 if _rng.randf() < 0.5 else -1.0))
				var p: Vector3 = (fr[0] as Vector3) + right * side
				p.y = float(world.height_at(p.x, p.z))
				var ln := 15.0 if slot == 0 else 13.0
				if _ground_ok(p, dir, ln, 9.0, 1.0, 12.0, 22.0):
					_add_ramp(p, dir, ln, 9.0, 3.4 if slot == 0 else 3.8)
					break
	# a stunt park on the flat ground around the map centre (free-roam spawn)
	var park := [
		[Vector3(0, 0, -78), Vector3(0, 0, 1), 16.0, 9.0, 4.4],
		[Vector3(-70, 0, 8), Vector3(1, 0, 0), 12.0, 8.0, 3.0],
		[Vector3(70, 0, 8), Vector3(-1, 0, 0), 12.0, 8.0, 3.0],
		[Vector3(0, 0, 86), Vector3(0, 0, -1), 14.0, 8.0, 3.6],
	]
	for pk in park:
		var d: Vector3 = pk[1]
		for _try in 30:
			var p: Vector3 = pk[0]
			if _try > 0:
				p += Vector3(_rng.randf_range(-14.0, 14.0), 0, _rng.randf_range(-14.0, 14.0))
			p.y = float(world.height_at(p.x, p.z))
			if _ground_ok(p, d, float(pk[2]), float(pk[3]), 1.0, 12.0, 16.0):
				_add_ramp(p, d, float(pk[2]), float(pk[3]), float(pk[4]))
				break


func _place_pads() -> void:
	var K: int = world._cp_pos.size()
	for k in K:
		for slot in 2:
			for _try in 20:
				var fr: Array = world.road_frame(k, 0.30 + 0.38 * float(slot) + _rng.randf() * 0.1)
				var dir: Vector3 = fr[1]
				var right := dir.cross(Vector3.UP).normalized()
				var p: Vector3 = (fr[0] as Vector3) + right * _rng.randf_range(-4.0, 4.0)
				p.y = float(world.height_at(p.x, p.z))
				if _pad_ok(p, dir):
					_add_pad(p, dir)
					break
	for q in [Vector3(-14, 0, -16), Vector3(14, 0, -16)]:
		var pp: Vector3 = q
		pp.y = float(world.height_at(pp.x, pp.z))
		if _pad_ok(pp, Vector3(0, 0, -1)):
			_add_pad(pp, Vector3(0, 0, -1))


func _pad_ok(p: Vector3, dir: Vector3) -> bool:
	if not _ground_ok(p, dir, 7.0, 5.0, 1.0, 10.0, 8.0):
		return false
	var right := dir.cross(Vector3.UP).normalized()
	for f in [-4.0, 0.0, 4.0]:
		for sd in [-2.5, 0.0, 2.5]:
			var q: Vector3 = p + dir * f + right * sd
			if world.props_near(q.x, q.z, 1.4):
				return false
	return true


func _add_pad(p: Vector3, dir: Vector3) -> void:
	var node := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5.0, 8.0)
	pm.subdivide_width = 4
	pm.subdivide_depth = 6
	node.mesh = pm
	node.material_override = _pad_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	# conform the pad to the ground: lay the vertices on the terrain height
	var xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), p)
	node.global_transform = xf
	var arr := pm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var wv: Vector3 = xf * verts[i]
		verts[i].y = float(world.height_at(wv.x, wv.z)) - p.y + 0.12
	arr[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	node.mesh = am
	_dress_pad(p, dir)
	pads.append({"pos": p, "dir": dir, "node": node, "cd": 0.0})
	for f in [-3.0, 0.0, 3.0]:
		world.add_exclusion(p.x + dir.x * f, p.z + dir.z * f, 4.2)


func _place_coins() -> void:
	var K: int = world._cp_pos.size()
	# long coin trails down the road between gates
	for k in K:
		var t0 := 0.08 + _rng.randf() * 0.1
		var lane := _rng.randf_range(-4.0, 4.0)
		for i in 14:
			var fr: Array = world.road_frame(k, t0 + float(i) * 0.018)
			var right := (fr[1] as Vector3).cross(Vector3.UP).normalized()
			var p: Vector3 = (fr[0] as Vector3) + right * (lane + sin(float(i) * 0.5) * 1.5)
			_add_coin(Vector3(p.x, float(world.height_at(p.x, p.z)) + 1.3, p.z))
	# arcs over every ramp: where a truck launched from the lip would fly
	for r in ramps:
		var rd: Dictionary = r
		var d: Vector3 = rd["dir"]
		var lip: Vector3 = (rd["pos"] as Vector3) + d * float(rd["len"]) + Vector3(0, float(rd["hgt"]), 0)
		for i in 6:
			var f := 5.0 + float(i) * 4.2
			var arc := sin(float(i) / 5.0 * PI) * 3.4
			var p2 := lip + d * f
			_add_coin(Vector3(p2.x, maxf(float(world.height_at(p2.x, p2.z)) + 1.4, lip.y + 1.0 + arc), p2.z))
	# a ring of coins around the stunt park centre
	for i in 10:
		var a2 := TAU * float(i) / 10.0
		var q := Vector3(cos(a2) * 14.0, 0, sin(a2) * 14.0 + 8.0)
		_add_coin(Vector3(q.x, float(world.height_at(q.x, q.z)) + 1.3, q.z))
	# scattered rewards for free roam: little arcs hidden in the hills
	for i in 40:
		var a3 := _rng.randf() * TAU
		var r3 := float(world.HALF) * _rng.randf_range(0.15, 0.85)
		var c := Vector3(cos(a3) * r3, 0, sin(a3) * r3)
		for j in 5:
			var q2 := c + Vector3(float(j) * 3.4, 0, sin(float(j)) * 2.0)
			_add_coin(Vector3(q2.x, float(world.height_at(q2.x, q2.z)) + 1.3, q2.z))


func _add_coin(p: Vector3) -> void:
	if world.props_near(p.x, p.z, 1.6) or float(world.height_at(p.x, p.z)) < float(world.water_level) + 0.3:
		return
	if _near_set_piece(p, 1.0):
		return
	_coin_pos.append(p)
	_coin_alive.append(true)
	_coin_back.append(0.0)


func _build_coin_mesh() -> void:
	# a struck gold coin: raised rim, recessed face and a centre boss (spins in the shader)
	var st := SurfaceTool.new()
	var face := CylinderMesh.new()
	face.top_radius = 0.46
	face.bottom_radius = 0.46
	face.height = 0.09
	face.radial_segments = 24
	face.rings = 1
	var rim := TorusMesh.new()
	rim.inner_radius = 0.43
	rim.outer_radius = 0.58
	rim.rings = 24
	rim.ring_segments = 8
	var boss := CylinderMesh.new()
	boss.top_radius = 0.19
	boss.bottom_radius = 0.19
	boss.height = 0.18
	boss.radial_segments = 6
	boss.rings = 1
	var upright := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)
	for part in [face, rim, boss]:
		st.append_from(part, 0, upright)
	var cm := st.commit()
	_coin_mm = MultiMesh.new()
	_coin_mm.transform_format = MultiMesh.TRANSFORM_3D
	_coin_mm.mesh = cm
	_coin_mm.instance_count = _coin_pos.size()
	# stand the coin up (its face points along +X so the spin shader shows it from every side)
	var stand := Basis.IDENTITY
	for i in _coin_pos.size():
		_coin_mm.set_instance_transform(i, Transform3D(stand, _coin_pos[i]))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/coin.gdshader")
	_coin_mmi = MultiMeshInstance3D.new()
	_coin_mmi.multimesh = _coin_mm
	_coin_mmi.material_override = mat
	_coin_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coin_mmi.custom_aabb = AABB(Vector3(-760, -80, -760), Vector3(1520, 420, 1520))
	add_child(_coin_mmi)


# ------------------------------------------------------------------ runtime
func _physics_process(delta: float) -> void:
	if not Net.in_game or world == null:
		return
	_clock += delta
	var car: Node3D = world._local_car
	if car == null or not is_instance_valid(car):
		return
	var cp: Vector3 = car.global_position
	# --- coins: scan a slice per frame (distance check only)
	var n := _coin_pos.size()
	if n > 0:
		var stand := Basis.IDENTITY
		var per := 40
		for _i in per:
			_scan = (_scan + 1) % n
			if _coin_alive[_scan]:
				var cpos: Vector3 = _coin_pos[_scan]
				if cpos.distance_squared_to(cp + Vector3(0, 0.6, 0)) < 7.5:
					_coin_alive[_scan] = false
					_coin_back[_scan] = _clock + COIN_RESPAWN
					_coin_mm.set_instance_transform(_scan, Transform3D(stand.scaled(Vector3.ZERO), cpos))
					_collect(cpos)
			elif _clock >= float(_coin_back[_scan]):
				_coin_alive[_scan] = true
				_coin_mm.set_instance_transform(_scan, Transform3D(stand, _coin_pos[_scan]))
	if _chain_t > 0.0:
		_chain_t -= delta
		if _chain_t <= 0.0:
			_chain = 0
	# --- nitro pads
	for pd in pads:
		var d: Dictionary = pd
		d["cd"] = maxf(0.0, float(d["cd"]) - delta)
		if float(d["cd"]) > 0.0:
			continue
		var off: Vector3 = cp - (d["pos"] as Vector3)
		if absf(off.y) > 3.0:
			continue
		var dir: Vector3 = d["dir"]
		var right := dir.cross(Vector3.UP).normalized()
		if absf(off.dot(dir)) < 4.4 and absf(off.dot(right)) < 2.9:
			d["cd"] = 2.2
			_hit_pad(car, d)


func _collect(at: Vector3) -> void:
	_chain += 1
	_chain_t = 1.4
	Fx.pop(world, at, Color(1.0, 0.8, 0.2), 0.5)
	coin_collected.emit(_chain)
	Profile.stat_add("coins", 1.0)
	Profile.add_cash(2, true)


func _hit_pad(car: Node3D, d: Dictionary) -> void:
	var dir: Vector3 = d["dir"]
	var fwd: Vector3 = car.global_transform.basis.z
	fwd.y = 0.0
	# push along the truck's own heading when it crosses the pad roughly the right way, else along the pad
	var push := (fwd.normalized() if fwd.dot(dir) > 0.2 else dir)
	var rb := car as RigidBody3D
	var v := rb.linear_velocity
	var add := push * 11.0
	rb.linear_velocity = v + add
	if "boost_energy" in car:
		car.boost_energy = minf(100.0, float(car.boost_energy) + 30.0)
	Fx.ring_pulse(world, d["pos"], Color(0.3, 0.9, 1.0), 6.0, 0.6)
	Profile.stat_add("pads", 1.0)
	pad_hit.emit()


## Nearest ramp ahead of a position (used by the HUD hint); returns {} when none is near.
func ramp_near(p: Vector3, maxd: float = 40.0) -> Dictionary:
	var best: Dictionary = {}
	var bd := maxd
	for r in ramps:
		var rd: Dictionary = r
		var dd := (rd["pos"] as Vector3).distance_to(p)
		if dd < bd:
			bd = dd
			best = rd
	return best
