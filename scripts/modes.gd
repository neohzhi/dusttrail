extends RefCounted
## Every game mode in one table: the menus, the host rules and the HUD all read from here.
## kind: "open" (no round), "track" (checkpoint laps) or "score" (timed round with points).

const LIST := [
	{"id": "free", "name": "Free Roam", "tag": "EXPLORE", "kind": "open", "laps": false, "bots": false, "secs": 0, "color": Color("7ddc6a"),
		"desc": "No clock. Hunt beacons, catch airdrops, hit speed traps and collect photo spots.",
		"goal": "Explore. Press ENTER for nothing: just drive."},
	{"id": "race", "name": "Circuit Race", "tag": "RACE", "kind": "track", "laps": true, "bots": true, "secs": 0, "color": Color("ff5a2c"),
		"desc": "Checkpoint laps on a graded road. Alone? AI rivals line up beside you.",
		"goal": "First across the line wins."},
	{"id": "elim", "name": "Elimination", "tag": "SURVIVE", "kind": "track", "laps": false, "bots": true, "secs": 0, "color": Color("ff3b63"),
		"desc": "Every time the leader completes a lap, the driver in last place is out.",
		"goal": "Be the last truck running."},
	{"id": "trial", "name": "Time Trial", "tag": "SOLO", "kind": "track", "laps": true, "bots": false, "secs": 0, "color": Color("3fd8ff"),
		"desc": "Just you, the clock and the ghost of your best lap.",
		"goal": "Set the fastest lap. Gold, silver and bronze to earn."},
	{"id": "rush", "name": "Checkpoint Rush", "tag": "SURVIVAL", "kind": "track", "laps": false, "bots": false, "secs": 0, "color": Color("ffb020"),
		"desc": "30 seconds on the clock. Each gate buys a little more, and a little less every time.",
		"goal": "Pass as many gates as you can."},
	{"id": "coins", "name": "Coin Rush", "tag": "2:30", "kind": "score", "laps": false, "bots": false, "secs": 150, "color": Color("ffd84a"),
		"desc": "Coin lines, ramp arcs and boost pads. Chain pickups for bonus points.",
		"goal": "Grab the most coins before time runs out."},
	{"id": "stunt", "name": "Stunt Attack", "tag": "2:00", "kind": "score", "laps": false, "bots": false, "secs": 120, "color": Color("c56bff"),
		"desc": "Jumps, flips, drifts and near misses. Land clean to bank the combo.",
		"goal": "Score the most style points."},
	{"id": "photo", "name": "Photo Safari", "tag": "SIGHTSEEING", "kind": "score", "laps": false, "bots": false, "secs": 420, "color": Color("5ee6c4"),
		"desc": "Find every photo spot, frame the view and take the shot before the light goes.",
		"goal": "Photograph all the vistas as fast as you can."},
	{"id": "crown", "name": "Crown Chase", "tag": "2+ PLAYERS", "kind": "open", "laps": false, "bots": false, "secs": 0, "color": Color("f3c13a"),
		"desc": "Hold the crown to score. Ram the holder to steal it. LAN party favourite.",
		"goal": "First to 100 seconds with the crown."},
]


static func index_of(id: String) -> int:
	for i in LIST.size():
		if str(LIST[i]["id"]) == id:
			return i
	return 0


static func get_mode(id: String) -> Dictionary:
	return LIST[index_of(id)]


static func is_track(id: String) -> bool:
	return str(get_mode(id)["kind"]) == "track"


## Modes that run in rounds (countdown, running, results).
static func has_round(id: String) -> bool:
	return str(get_mode(id)["kind"]) != "open"
