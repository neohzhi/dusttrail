extends Node3D
## Needs a real renderer (not --headless). Frees every truck wearing a hologram override, the case that used to print
## `Parameter "material" is null`. run_tests.sh fails on that line.
const TruckDefs := preload("res://scripts/truck_defs.gd")
const Teardown := preload("res://scripts/teardown.gd")


func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 3, 12)
	add_child(cam)
	var raw := "--raw" in OS.get_cmdline_user_args()      # --raw shows the errors without the fix
	for t in TruckDefs.TRUCKS.size():
		var truck := TruckDefs.build_preview(TruckDefs.get_def(t), TruckDefs.COLORS[t])
		add_child(truck)
		var holo := StandardMaterial3D.new()
		holo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var stack: Array = [truck]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is GeometryInstance3D:
				(n as GeometryInstance3D).material_override = holo
			stack.append_array(n.get_children())
		holo = null
		for i in 3:
			await get_tree().process_frame
		if not raw:
			Teardown.release(truck)
		truck.queue_free()
		for i in 3:
			await get_tree().process_frame
	print("TEARDOWN DONE")
	get_tree().quit()
