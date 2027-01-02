extends Node
## Builds every map for real and checks the things that have gone wrong before:
##   godot --headless res://tests/world_test.tscn          (add  -- --maps=2  for one map)
## Buildings: the ground never covers a floor and never leaves a gap under a foundation.
## Minimap: each mode shows its own targets (photo spots in Photo Safari, beacons while exploring, none otherwise).
var main: Node
var _fails := 0


func _ready() -> void:
	var maps := range(8)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--maps="):
			maps = Array(a.get_slice("=", 1).split(",")).map(func(s): return int(s))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	for m: int in maps:
		await _load(m)
		_check_buildings(m)
		_check_marks(m)
		_check_rush(m)
		_check_scatter(m)
		await _check_player_list(m)
	print("WORLD DONE  failures=%d" % _fails)
	main._back_to_menu("")
	await get_tree().process_frame
	get_tree().root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(1 if _fails > 0 else 0)


func _load(m: int) -> void:
	if Net.in_game:
		Net.host_change_world("free", m, 1337, 2, false)
	else:
		Net.host_game("Test", 1337, "free", 2, m)
	var done := [false]
	await get_tree().process_frame
	main._world.built.connect(func(): done[0] = true)
	while not done[0]:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("  FAIL  ", what)


func _check_buildings(m: int) -> void:
	var world: Node3D = main._world
	var count := 0
	var worst_bury := 0.0
	for n: Node in get_tree().get_nodes_in_group("grounded"):
		if not world.is_ancestor_of(n):
			continue
		count += 1
		var node := n as Node3D
		var plot: Array = n.get_meta("plot")
		var foot: Vector3 = plot[0]
		var at := node.global_position
		var fit: Vector2 = world.ground_fit(at.x, at.z, node.global_rotation.y, foot.x, foot.y, foot.z)
		worst_bury = maxf(worst_bury, fit.y - float(plot[1]))
		_expect(fit.y <= float(plot[1]) + 0.1, "map %d: %s buried %.2f m at %s" % [m, n.name, fit.y - float(plot[1]), at])
		_expect(fit.x >= float(plot[2]) - 0.05, "map %d: %s floats over a %.2f m gap" % [m, n.name, float(plot[2]) - fit.x])
	print("  map %d buildings=%d worst_ground_above_floor=%.2f m" % [m, count, worst_bury])


## Rush: a driver holding 95 km/h must not be able to play forever, and the first leg must be reachable.
func _check_rush(m: int) -> void:
	var world: Node3D = main._world
	var rounds := preload("res://scripts/rounds.gd")
	var legs: Array = []
	for p in world.K:
		legs.append(world.leg_length(p))
	var clock: float = rounds.RUSH_START
	var gate := 0
	var first: float = legs[0] / 20.0
	_expect(first < clock - 5.0, "map %d: first rush gate takes %.0f s of %.0f" % [m, first, clock])
	while gate < 200:
		clock -= float(legs[gate % world.K]) / 26.4
		if clock <= 0.0:
			break
		gate += 1
		clock += rounds.rush_bonus(world.leg_length(gate), gate)
	print("  map %d legs %.0f-%.0f m; a steady 95 km/h driver lasts %d gates" % [m, legs.min(), legs.max(), gate])
	_expect(gate >= 5 and gate < 60, "map %d: rush lasts %d gates at 95 km/h" % [m, gate])


## Ground clutter must be tiled: a batch reaching across the map defeats both culling and its visibility range.
func _check_scatter(m: int) -> void:
	var world: Node3D = main._world
	var widest := 0.0
	var count := 0
	for n: Node in get_tree().get_nodes_in_group("scatter"):
		if world.is_ancestor_of(n):
			count += 1
			var mm := (n as MultiMeshInstance3D).multimesh
			for k in mm.instance_count:
				var at := mm.get_instance_transform(k).origin
				widest = maxf(widest, Vector2(at.x, at.z).length())
	if count > 0:          # headless builds keep no instance data only if the map scatters nothing
		_expect(widest < 272.0, "map %d: a scatter batch spans %.0f m from its anchor" % [m, widest])


## The top-left list stays short however many are on the road.
func _check_player_list(m: int) -> void:
	var world: Node3D = main._world
	var before: Dictionary = Net.players.duplicate()
	for i in 12:
		Net.players[900 + i] = "Very Long Driver Name %d" % i
	for i in 3:
		await get_tree().process_frame
	var text: String = world._score_rtl.get_parsed_text()
	_expect(text.split("\n").size() <= 5, "map %d: player list has %d lines" % [m, text.split("\n").size()])
	_expect(text.contains("more"), "map %d: player list does not say how many are hidden" % m)
	_expect(text.contains("Test"), "map %d: player list leaves out the local player" % m)
	Net.players = before


func _check_marks(m: int) -> void:
	var world: Node3D = main._world
	var photo: Array = world.map_marks("photo")
	_expect(photo.size() == world.vistas.spots.size(), "map %d: photo marks != photo spots" % m)
	for i in photo.size():
		_expect((photo[i]["pos"] as Vector3).is_equal_approx(world.vistas.spots[i]["pos"]), "map %d: photo mark %d misplaced" % [m, i])
	_expect(world.map_marks("free").size() == world._beacon_pos.size(), "map %d: explore marks != beacons" % m)
	_expect(world.map_marks("coins").is_empty(), "map %d: coin rush should show no beacon marks" % m)
