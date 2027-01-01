extends Node
## Headless AI pace check:  godot --headless --fixed-fps 60 res://tests/ai_bench.tscn -- --maps=0,1,2 --secs=75
## Runs three AI trucks on a real circuit and reports gates passed, speeds, winch / drift use and rescues.
var main: Node


func _ready() -> void:
	var maps := [0, 1, 2]
	var secs := 75.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--maps="):
			maps = Array(a.get_slice("=", 1).split(",")).map(func(s): return int(s))
		elif a.begins_with("--level="):
			Settings.data["ai_level"] = int(a.get_slice("=", 1))     # in memory only, never saved
		elif a.begins_with("--secs="):
			secs = float(a.get_slice("=", 1))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	var total := 0
	for m: int in maps:
		total += await _race(m, secs)
	print("BENCH total_gates=%d" % total)
	get_tree().quit(0 if total > 0 else 1)


func _race(m: int, secs: float) -> int:
	if Net.in_game:
		main._back_to_menu("")
		await get_tree().process_frame
	Net.host_game("Bench", 1337, "race", 9, m)
	Net.host_add_bots(3)
	var done := [false]
	await get_tree().process_frame
	main._world.built.connect(func(): done[0] = true)
	while not done[0]:
		await get_tree().process_frame
	Net.host_start_race()
	while str(Net.race["state"]) != "racing":
		await get_tree().physics_frame
	var frames := int(secs * 60.0)
	var speed := 0.0
	var top := 0.0
	var winch := 0
	var drift := 0
	var rescues := 0
	var samples := 0
	var last: Dictionary = {}
	for f in frames:
		await get_tree().physics_frame
		var lead := 0
		for id: int in Net.bot_ids:
			lead = maxi(lead, int(Net.race["progress"].get(id, 0)))
		Net.race["progress"][1] = lead          # pretend the player keeps pace, so no rubber band skews the figure
		for id: int in Net.bot_ids:
			var car = main._world._cars.get(id)
			if car == null:
				continue
			var v: float = car.linear_velocity.length()
			speed += v
			top = maxf(top, v)
			samples += 1
			winch += 1 if car.winch_kind >= 0 else 0
			drift += 1 if car.drifting else 0
			if last.has(id) and car.global_position.distance_to(last[id]) > 8.0:
				rescues += 1
			last[id] = car.global_position
	var gates := 0
	for id: int in Net.bot_ids:
		gates += int(Net.race["progress"].get(id, 0))
	var n := maxf(1.0, float(samples))
	print("BENCH map=%d gates=%d avg_kmh=%.0f top_kmh=%.0f winch=%.0f%% drift=%.0f%% rescues=%d" % [
		m, gates, speed / n * 3.6, top * 3.6, 100.0 * winch / n, 100.0 * drift / n, rescues])
	return gates
