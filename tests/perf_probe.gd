extends Node
## Renderer cost of one fixed view per map (needs a real renderer, not --headless):
##   godot res://tests/perf_probe.tscn -- --map=0
## Prints draw calls and triangles at High, then with sun shadows off, and what casts the shadows.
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
	for i in 40:
		await get_tree().process_frame
	await _report(m, "high")
	var sun: DirectionalLight3D = w._sun
	sun.shadow_enabled = false
	for i in 4:
		await get_tree().process_frame
	await _report(m, "noshadow")
	sun.shadow_enabled = true
	# the heaviest geometry in the world, * = also drawn again for shadows
	var tally := {}
	var stack: Array = [w]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is GeometryInstance3D):
			continue
		var mesh: Mesh = null
		var copies := 1
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
			copies = (n as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null:
			continue
		var tris := 0
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null and idx.size() > 0 else arr[Mesh.ARRAY_VERTEX].size()) / 3
		var casts := "" if (n as GeometryInstance3D).cast_shadow == 0 else "*"
		var key := "%s%s:%s" % [casts, n.get_class().left(5), mesh.resource_name if mesh.resource_name != "" else str(n.get_parent().name).rstrip("0123456789@")]
		var e: Array = tally.get(key, [0, 0, 0.0])
		tally[key] = [e[0] + 1, e[1] + tris * copies, maxf(e[2], (n as GeometryInstance3D).visibility_range_end)]
	var keys := tally.keys()
	keys.sort_custom(func(a, b): return tally[a][1] > tally[b][1])
	for k in keys.slice(0, 14):
		print("MESH %-34s nodes=%4d tris=%8d range=%.0f" % [k, tally[k][0], tally[k][1], tally[k][2]])
	get_tree().quit()


func _report(m: int, tag: String) -> void:
	await RenderingServer.frame_post_draw
	print("PERF map=%d %-8s draws=%d tris=%d objects=%d" % [m, tag,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
