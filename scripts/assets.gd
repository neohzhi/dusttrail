extends RefCounted
## Runtime loader for the Blender-authored GLB models in res://models (no editor import step needed).
## Vertex colours carry baked data for the prop shader: R = ambient occlusion, G = top mask (moss / snow / sand),
## B = tone variation, A = 1 for the main surface / 0 for bark.

const DIR := "res://models/"
const GfxTex := preload("res://scripts/gfx_tex.gd")
static var rim_color := Color(0.6, 0.7, 0.9)    # set per map by the world: sky light catching silhouettes
static var _scenes: Dictionary = {}
static var _meshes: Dictionary = {}
static var _hulls: Dictionary = {}
static var _prop_shader: Shader
static var _leaf_shader: Shader


static func _read(file: String) -> Node:
	var path := DIR + file + ".glb"
	if not FileAccess.file_exists(path):
		push_warning("model missing: " + path)
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_buffer(bytes, "", st) != OK:
		push_warning("model failed to parse: " + path)
		return null
	return doc.generate_scene(st)


## Parsed scene root (cached; do not add to the tree - use instance()).
static func scene(file: String) -> Node:
	if not _scenes.has(file):
		_scenes[file] = _read(file)
	return _scenes[file]


## The cached templates are Nodes that never enter the tree, so nothing else frees them, and every
## mesh and material they hold is reported as leaked when the game closes. Call once, at shutdown.
static func clear_cache() -> void:
	for template: Node in _scenes.values():
		if template != null:
			template.free()
	_scenes.clear()
	_meshes.clear()
	_hulls.clear()
	_dressed.clear()


static func instance(file: String) -> Node3D:
	var s := scene(file)
	return (s.duplicate() as Node3D) if s != null else null


static func _walk(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n)
	for c in n.get_children():
		_walk(c, out)


## All MeshInstance3D nodes of a file, in file order.
static func mesh_nodes(file: String) -> Array:
	var out: Array = []
	var s := scene(file)
	if s != null:
		_walk(s, out)
	return out


## Shared Mesh resources of a file (one per exported object), e.g. the 6 rock variants.
static func meshes(file: String) -> Array:
	if not _meshes.has(file):
		var arr: Array = []
		for n in mesh_nodes(file):
			arr.append((n as MeshInstance3D).mesh)
		_meshes[file] = arr
	return _meshes[file]


## Simplified convex hull of a model, computed once per run (simplifying is slow: ~50 ms a rock).
static func hull(m: Mesh) -> ConvexPolygonShape3D:
	if not _hulls.has(m):
		_hulls[m] = m.create_convex_shape(true, true)
	return _hulls[m]


## Rock version of the prop material: layered, cracked and topped with whatever the map's ground grows.
static func rock_material(lo: Color, hi: Color, top: Color, top_amt: float = 0.85) -> ShaderMaterial:
	var m := prop_material(lo, hi, top, Color(0.2, 0.15, 0.1), top_amt)
	m.shader = load("res://shaders/rock.gdshader")
	var i := Net.map_idx
	m.set_shader_parameter("moss_col", Color(["4c8a26", "cfa95e", "eef4ff", "b06a2a", "4f9a2e", "cfe2ee", "2a1a14", "3f9a2c"][i]))
	m.set_shader_parameter("moss_amt", [0.95, 0.45, 1.0, 0.3, 0.9, 0.85, 0.0, 0.95][i])
	return m


static func prop_material(lo: Color, hi: Color, top: Color, alt: Color, top_amt: float = 0.8, rough: float = 0.92, wind: float = 0.0, ao_k: float = 1.0, leaf: bool = false, alt2: Color = Color(0.86, 0.85, 0.80)) -> ShaderMaterial:
	if _prop_shader == null:
		_prop_shader = load("res://shaders/prop.gdshader")
		_leaf_shader = load("res://shaders/leaf.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _leaf_shader if leaf else _prop_shader
	m.set_shader_parameter("col_alt2", alt2)
	m.set_shader_parameter("normal_tex", GfxTex.normal_map())
	m.set_shader_parameter("mask_tex", GfxTex.mask())
	m.set_shader_parameter("rim_col", rim_color)
	m.set_shader_parameter("col_flower", top)
	m.set_shader_parameter("translucency", 0.35 if leaf else 0.0)
	m.set_shader_parameter("col_lo", lo)
	m.set_shader_parameter("col_hi", hi)
	m.set_shader_parameter("col_top", top)
	m.set_shader_parameter("col_alt", alt)
	m.set_shader_parameter("top_amt", top_amt)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("wind", wind)
	m.set_shader_parameter("ao_k", ao_k)
	return m


static var _dressed: Dictionary = {}


## Dress a glTF scene for gameplay: vertex colours drive albedo (baked AO), and `swap` replaces materials by glTF name
## (e.g. "MAT_GateLED" -> the live gate-state material).
static func dress(root: Node, swap: Dictionary = {}) -> void:
	var nodes: Array = []
	_walk(root, nodes)
	for n in nodes:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var sm: Material = mi.mesh.surface_get_material(s)
			var key := sm.resource_name if sm != null else ""
			if swap.has(key):
				mi.set_surface_override_material(s, swap[key])
			elif sm is BaseMaterial3D:
				var id := sm.get_instance_id()
				if not _dressed.has(id):
					var c := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
					c.vertex_color_use_as_albedo = true
					c.roughness = maxf(c.roughness, 0.05)
					_dressed[id] = c
				mi.set_surface_override_material(s, _dressed[id])


## Instance a file (optionally only the named nodes) as one Node3D with game materials applied.
static func make(file: String, swap: Dictionary = {}) -> Node3D:
	var n := instance(file)
	if n != null:
		dress(n, swap)
	return n


## Instance one named object of a multi-object file (e.g. "trackside" -> "Barrier").
static func part(file: String, node_name: String, swap: Dictionary = {}) -> MeshInstance3D:
	for n in mesh_nodes(file):
		if (n as Node).name == node_name:
			var mi := MeshInstance3D.new()
			mi.mesh = (n as MeshInstance3D).mesh
			mi.transform = (n as Node3D).transform
			mi.name = node_name
			var tmp := Node3D.new()
			tmp.add_child(mi)
			dress(tmp, swap)
			tmp.remove_child(mi)
			tmp.free()
			return mi
	return null
