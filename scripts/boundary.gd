extends Node3D
## The edge of the playable area: a timber fence on stone posts with boulders at its foot, a solid wall behind it, and
## a gentle push back before you reach it. The steep, simple rim of the world starts beyond, out of arm's reach.

const Assets := preload("res://scripts/assets.gd")
const TerrainGen := preload("res://scripts/terrain_gen.gd")

const RADIUS := 470.0
const SOFT := 24.0       # metres before the fence where the push back starts

var world: Node3D


## Keep a truck inside: a force towards the middle that grows as it nears the fence. Returns how deep it is (0..1).
static func push_back(car: RigidBody3D) -> float:
	var p := car.global_position
	var r := sqrt(p.x * p.x + p.z * p.z)
	if r < RADIUS - SOFT:
		return 0.0
	var out := Vector3(p.x, 0, p.z) / r
	var k := clampf((r - (RADIUS - SOFT)) / SOFT, 0.0, 1.0)
	var away := maxf(car.linear_velocity.dot(out), 0.0)
	car.apply_central_force(-out * car.mass * (k * k * 16.0 + away * k * 2.2))
	return k


func setup(w: Node3D) -> void:
	world = w
	_wall()
	_fence()
	_boulders()


func _ground(a: float, r: float) -> Vector3:
	var x := cos(a) * r
	var z := sin(a) * r
	return Vector3(x, maxf(float(world.height_at(x, z)), world.water_level - 0.3), z)


func _wall() -> void:
	var body := StaticBody3D.new()
	body.set_meta("label", "Boundary")
	var n := 96
	var width := TAU * (RADIUS + 2.0) / n + 0.6
	for i in n:
		var a := TAU * i / n
		var p := _ground(a, RADIUS + 2.0)
		var box := BoxShape3D.new()
		box.size = Vector3(width, 90.0, 2.0)
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 - a), Vector3(p.x, p.y + 30.0, p.z))
		body.add_child(cs)
	add_child(body)


func _fence() -> void:
	var rail := SurfaceTool.new()
	rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(rail, Vector3(0.5, 0.55, 0), Vector3(1.0, 0.14, 0.10), Color(0.30, 0.17, 0.08))
	_box(rail, Vector3(0.5, 1.05, 0), Vector3(1.0, 0.14, 0.10), Color(0.34, 0.20, 0.09))
	_box(rail, Vector3(0.0, 0.62, 0), Vector3(0.06, 1.35, 0.20), Color(0.25, 0.14, 0.07))
	_box(rail, Vector3(0.5, 0.62, 0), Vector3(0.05, 1.25, 0.16), Color(0.27, 0.15, 0.07))
	var post := SurfaceTool.new()
	post.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(post, Vector3(0, 0.6, 0), Vector3(0.62, 1.8, 0.62), Color(0.36, 0.33, 0.28))
	_box(post, Vector3(0, 1.6, 0), Vector3(0.82, 0.22, 0.82), Color(0.48, 0.45, 0.39))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	var segs := int(TAU * RADIUS / 3.2)
	var rails: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	for i in segs:
		var p0 := _ground(TAU * i / segs, RADIUS)
		var p1 := _ground(TAU * (i + 1) / segs, RADIUS)
		var along := p1 - p0
		var side := along.cross(Vector3.UP).normalized()
		rails.append(Transform3D(Basis(along, Vector3.UP, side), p0))
		if i % 6 == 0:
			posts.append(Transform3D(Basis(Vector3.UP, atan2(side.x, side.z)), p0))
	for pair: Array in [[rail, rails], [post, posts]]:
		var st: SurfaceTool = pair[0]
		st.generate_normals()
		_multi(st.commit(), mat, pair[1], 260.0)


func _boulders() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.world_seed + 4040
	var m: Dictionary = world.get("_map")
	var rc: Color = m["rock_col"]
	var mat := Assets.rock_material((rc * 0.62).clamp(), (rc * 1.4).clamp(), m["rock_top"], 0.85)
	var meshes: Array = [_stone(rng), _stone(rng), _stone(rng)]   # 80 triangles each: hundreds stand in a row
	var lists: Array = []
	for i in meshes.size():
		lists.append([] as Array[Transform3D])
	for i in 520:
		var a := TAU * (i + rng.randf() * 0.7) / 520.0
		var p := _ground(a, RADIUS + rng.randf_range(0.8, 4.5))
		var s := rng.randf_range(0.7, 2.1)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.6, 1.1), s))
		(lists[i % lists.size()] as Array).append(Transform3D(basis, p))
	for i in lists.size():
		_multi(meshes[i], mat, lists[i], 320.0)


## A lumpy low-poly boulder (icosahedron split once), coloured for shaders/rock.gdshader.
static func _stone(rng: RandomNumberGenerator) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		v.append(p.normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var jitter: Dictionary = {}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for f: Array in faces:
		var a: Vector3 = v[f[0]]
		var b: Vector3 = v[f[1]]
		var c: Vector3 = v[f[2]]
		var ab := (a + b).normalized()
		var bc := (b + c).normalized()
		var ca := (c + a).normalized()
		for tri: Array in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			for k: int in [0, 2, 1]:
				var p: Vector3 = tri[k]
				var key := Vector3i((p * 100.0).round())
				if not jitter.has(key):
					jitter[key] = rng.randf_range(0.74, 1.24)
				var q: Vector3 = p * float(jitter[key])
				st.set_color(Color(clampf(0.75 + q.y * 0.3, 0.5, 1.0), 0.15, 0.5 + 0.2 * sin(q.x * 5.0)))
				st.add_vertex(Vector3(q.x, q.y * 0.75 + 0.25, q.z))
	st.generate_normals()
	return st.commit()


## Instances are split into eight arcs so the far side of the ring is never drawn.
func _multi(mesh: Mesh, mat: Material, xfs: Array, reach: float) -> void:
	var per := int(ceil(xfs.size() / 8.0))
	for k in 8:
		var part: Array = xfs.slice(k * per, (k + 1) * per)
		if part.is_empty():
			continue
		var mid := Vector3.ZERO
		for xf: Transform3D in part:
			mid += xf.origin
		mid /= part.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = part.size()
		for i in part.size():
			var xf: Transform3D = part[i]
			xf.origin -= mid
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = mid
		mmi.material_override = mat
		mmi.visibility_range_end = reach + 190.0      # measured from the arc's middle
		add_child(mmi)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var v: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				v.append(c + Vector3(x * h.x, y * h.y, z * h.z))
	for f: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.add_vertex(v[f[k]])
