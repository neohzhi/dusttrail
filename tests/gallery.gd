extends Node
## One road-level beauty shot per map at High, for comparing looks before and after a change (needs a renderer):
##   godot res://tests/gallery.tscn -- --map=0 --out=/tmp/shot
var main: Node


func _ready() -> void:
	var m := 0
	var out := "user://gallery"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			m = int(a.get_slice("=", 1))
		elif a.begins_with("--out="):
			out = a.get_slice("=", 1)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	Settings.data["quality"] = 2
	Settings.data["adaptive"] = false
	Net.host_game("Shot", 1337, "free", 2, m)
	var done := [false]
	await get_tree().process_frame
	main._world.built.connect(func(): done[0] = true)
	while not done[0]:
		await get_tree().process_frame
	var w: Node3D = main._world
	var car: Node3D = w._local_car
	var from: Vector3 = w._cp_pos[1]
	from.y = float(w.height_at(from.x, from.z)) + 1.0
	var d: Vector3 = w.road_aim(from, 1, 50.0) - from
	car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), from))
	for i in 36:                       # with --fixed-fps 5 this is 7 s of game time, past the map title
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%d.png" % [out, m])
	print("SHOT ", m)
	get_tree().quit()
