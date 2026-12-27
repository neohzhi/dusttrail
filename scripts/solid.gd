extends RefCounted
## Collision built from the very triangles that are drawn, so nothing solid is ever invisible and no box or
## cylinder sticks out past a model. Scale is baked into the shape (physics does not support non-uniform scale).

static var _faces: Dictionary = {}


static func faces_of(mesh: Mesh) -> PackedVector3Array:
	var id := mesh.get_instance_id()
	if not _faces.has(id):
		_faces[id] = mesh.get_faces()
	return _faces[id]


## Static body matching `mesh` drawn with transform `xf`.
static func mesh_body(parent: Node3D, mesh: Mesh, xf: Transform3D, label: String = "Landmark") -> StaticBody3D:
	return _body(parent, _xformed(faces_of(mesh), Transform3D(Basis.from_scale(xf.basis.get_scale()), Vector3.ZERO)), Transform3D(xf.basis.orthonormalized(), xf.origin), label)


## Static body matching every mesh under `node` (a placed model). Call after the node is positioned.
static func node_body(parent: Node3D, node: Node3D, label: String = "Landmark") -> StaticBody3D:
	var sc := node.transform.basis.get_scale()
	var faces := PackedVector3Array()
	var stack: Array = [[node, Transform3D(Basis.from_scale(sc), Vector3.ZERO)]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var t: Transform3D = it[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			faces.append_array(_xformed(faces_of((n as MeshInstance3D).mesh), t))
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, t * (c as Node3D).transform])
	return _body(parent, faces, Transform3D(node.transform.basis.orthonormalized(), node.position), label)


static func _xformed(src: PackedVector3Array, t: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(src.size())
	# a mirrored transform (scale -1) flips the winding, which would turn the shape inside out
	var flip := t.basis.determinant() < 0.0
	for i in src.size():
		var j := i
		if flip and i % 3 != 0:
			j = i + 1 if i % 3 == 1 else i - 1
		out[i] = t * src[j]
	return out


static func _body(parent: Node3D, faces: PackedVector3Array, xf: Transform3D, label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xf
	body.set_meta("label", label)
	if not faces.is_empty():
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = false
		sh.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		body.add_child(cs)
	parent.add_child(body)
	return body


## Switch every static collider below `root` on or off together with its visibility.
static func set_solid(root: Node, on: bool) -> void:
	for c in root.get_children():
		if c is StaticBody3D:
			(c as StaticBody3D).collision_layer = 1 if on else 0
			(c as StaticBody3D).collision_mask = 1 if on else 0
		set_solid(c, on)
