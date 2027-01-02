extends Node
## Renderer cost of one fixed view per map (needs a real renderer, not --headless):
##   godot res://tests/perf_probe.tscn -- --map=0
## Prints draw calls and triangles at High, then what each kind of object contributes.
var main: Node


func _ready() -> void:
	var m := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			m = int(a.get_slice("=", 1))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	Settings.data["quality"] = 2          # High, in memory only
	Settings.data["adaptive"] = false
	Net.host_game("Perf", 1337, "free", 2, m)
	var done := [false]
	await get_tree().process_frame
	main._world.built.connect(func(): done[0] = true)
	while not done[0]:
		await get_tree().process_frame
	var w: Node3D = main._world
	var car: Node3D = w._local_car
	var from: Vector3 = w._cp_pos[0]
	from.y = float(w.height_at(from.x, from.z)) + 1.0
	var d: Vector3 = w.road_aim(from, 0, 60.0) - from
	car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), from))
	for i in 14:
		await get_tree().process_frame
	await _report(m, "high")
	# what each kind of thing costs: hide it, count what disappears
	var groups := {}
	var stack: Array = [w]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is GeometryInstance3D):
			continue
		var top: Node = n
		while top.get_parent() != w:
			top = top.get_parent()
		var owner_script: Script = top.get_script()
		var tag := owner_script.resource_path.get_file().get_basename() if owner_script != null else String(top.name).rstrip("0123456789@_")
		if tag.begins_with("") and tag == "":
			tag = top.get_class()
		var kind := "other:" + tag
		if n.is_in_group("scatter"):
			kind = "bushes"
		elif w._flora != null and w._flora.is_ancestor_of(n):
			kind = "grass+rim forest"
		elif n in w._prop_mmis:
			var mesh: Mesh = (n as MultiMeshInstance3D).multimesh.mesh
			var path := mesh.resource_path + mesh.resource_name
			kind = "rocks" if path.to_lower().contains("rock") else "trees+props"
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh and n.get_parent().name == "Terrain":
			kind = "terrain"
		if not groups.has(kind):
			groups[kind] = []
		(groups[kind] as Array).append(n)
	var base := await _count()
	for kind: String in groups:
		var shown: Array = (groups[kind] as Array).filter(func(x): return (x as Node3D).visible)
		for x: Node3D in shown:
			x.visible = false
		var left := await _count()
		for x: Node3D in shown:
			x.visible = true
		if base.x - left.x > 12:
			print("COST %-26s draws=%5d tris=%8d nodes=%d" % [kind, base.x - left.x, base.y - left.y, shown.size()])
	get_tree().quit()


func _count() -> Vector2i:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _report(m: int, tag: String) -> void:
	await RenderingServer.frame_post_draw
	print("PERF map=%d %-8s draws=%d tris=%d objects=%d" % [m, tag,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
