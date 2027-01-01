extends Node
## Networking autoload: ENet host/join, LAN discovery (UDP broadcast), shared game state
## (loadouts, beacons, race, winches). Works with no internet - same network / cable is enough.

signal players_changed
signal state_changed
signal game_started(world_seed: int)
signal connection_failed
signal disconnected
signal hosts_changed
signal horn(peer_id: int)

const GAME_PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 4
const MAGIC := "DTL1"          # discovery tag (3.0 keeps it: the lobby shows each host's version; all players should run the same build)
const VERSION := "1.0.0"         # shown in the lobby list (optional 5th field of the discovery packet)
const BEACON_COUNT := 8
const CP_COUNT := 8

const TruckDefs := preload("res://scripts/truck_defs.gd")
const MapsDef := preload("res://scripts/maps.gd")
const Modes := preload("res://scripts/modes.gd")
const TruckLook := preload("res://scripts/truck_look.gd")

var players: Dictionary = {}        # peer id -> name
var loadouts: Dictionary = {}       # peer id -> [truck index, colour index, look]
var my_look: Array = []
var beacons: Dictionary = {}        # beacon index -> peer id
var scores: Dictionary = {}         # peer id -> beacon points
var winches: Dictionary = {}        # peer id -> [fired_at_msec, anchor point] while that player's grapple is out
var race: Dictionary = {"mode": "free", "state": "idle", "laps": 3, "progress": {}, "finish": {}, "wins": {}}
var remote_states: Dictionary = {}
var found_hosts: Dictionary = {}

var my_name: String = "Driver"
var my_truck: int = 1
var my_color: int = 0
var world_seed: int = 1337
var map_idx: int = 0
var tod_sel: int = -1      # time of day picked in the menu: -1 = from the seed, 0 day, 1 golden hour, 2 dawn, 3 night
var is_host: bool = false
var in_game: bool = false

# dev / test flags
var ui_open: bool = false
var autodrive: bool = false
var test_stunt: bool = false
var autosteer: float = 0.0
var selftest_seconds: float = 0.0
var test_spawn_x: float = 0.0
var test_teleport_race: bool = false
var test_autorace: bool = false
var test_swap: int = -1
var test_cam: int = -1
var test_mech := false
var test_camtest: bool = false
var test_camhold: bool = false
var test_lookback: bool = false
var test_claim: bool = false

var _tx := PacketPeerUDP.new()
var _rx := PacketPeerUDP.new()
var _hosting := false
var _listening := false
var _bcast_timer := 0.0
var _reset_timer := -1.0
var _seq := 0
var _race_timer := 0.0
var _race_clock := 0.0
var _first_finish := -1.0
var _done_timer := 0.0


func _ready() -> void:
	setup_inputs()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_ok)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)


# ---------------------------------------------------------------- hosting / joining
func host_game(p_name: String, p_seed: int, mode: String = "free", laps: int = 3, map: int = 0) -> Error:
	my_name = clean_name(p_name)
	world_seed = p_seed
	map_idx = clampi(map, 0, MapsDef.MAPS.size() - 1)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_host = true
	players = {1: my_name}
	loadouts = {1: _clamp_loadout(my_truck, my_color, my_look if not my_look.is_empty() else TruckLook.for_player(my_truck, my_color))}
	beacons = {}
	scores = {}
	winches = {}
	race = {"mode": mode, "state": "idle", "laps": clampi(laps, 1, 9), "progress": {}, "finish": {}, "wins": {}}
	ai_race = false
	bot_ids = []
	_hosting = true
	in_game = true
	stop_listening()
	game_started.emit(world_seed)
	return OK


func join_game(ip: String, p_name: String) -> Error:
	my_name = clean_name(p_name)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, GAME_PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_host = false
	return OK


func leave() -> void:
	_hosting = false
	in_game = false
	is_host = false
	bot_ids.clear()
	players.clear()
	loadouts.clear()
	beacons.clear()
	scores.clear()
	winches.clear()
	remote_states.clear()
	race = {"mode": "free", "state": "idle", "laps": 3, "progress": {}, "finish": {}, "wins": {}}
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null


func _on_peer_connected(id: int) -> void:
	if is_host:
		if not bot_ids.is_empty():
			host_clear_bots()
		_rpc_start.rpc_id(id, world_seed, map_idx, tod_sel)


func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	loadouts.erase(id)
	winches.erase(id)
	remote_states.erase(id)
	if is_host:
		(race["progress"] as Dictionary).erase(id)
		_broadcast_state()
	else:
		players_changed.emit()


func _on_connected_ok() -> void:
	_rpc_register.rpc_id(1, my_name, my_truck, my_color, my_look if not my_look.is_empty() else TruckLook.for_player(my_truck, my_color))


func _on_connection_failed() -> void:
	leave()
	connection_failed.emit()


func _on_server_lost() -> void:
	leave()
	disconnected.emit()


@rpc("authority", "reliable")
func _rpc_start(seed_value: int, map: int, tod: int = -1) -> void:
	world_seed = seed_value
	tod_sel = clampi(tod, -1, 3)
	map_idx = clampi(map, 0, MapsDef.MAPS.size() - 1)
	players = {}
	in_game = true
	game_started.emit(seed_value)


@rpc("any_peer", "reliable")
func _rpc_register(p_name: String, truck: int, color: int, look: Array = []) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	players[id] = unique_name(clean_name(p_name), id)
	loadouts[id] = _clamp_loadout(truck, color, look)
	if race["state"] == "racing" or race["state"] == "countdown":
		race["progress"][id] = 0
	_broadcast_state()


@rpc("authority", "reliable")
func _rpc_state(p: Dictionary, l: Dictionary, b: Dictionary, s: Dictionary, r: Dictionary, w: Dictionary) -> void:
	players = p
	loadouts = l
	beacons = b
	scores = s
	race = r
	winches = w
	players_changed.emit()
	state_changed.emit()


func _broadcast_state() -> void:
	if not is_inside_tree():
		return
	_rpc_state.rpc(players, loadouts, beacons, scores, race, winches)
	players_changed.emit()
	state_changed.emit()


func my_id() -> int:
	# multiplayer.get_unique_id() raises an engine error when no peer is assigned (e.g. right after leaving)
	if multiplayer != null and multiplayer.multiplayer_peer != null:
		return multiplayer.get_unique_id()
	return 1


# ---------------------------------------------------------------- helpers (names, loadouts, ping)
func _clamp_loadout(truck: int, color: int, look: Variant = null) -> Array:
	var ci := clampi(color, 0, TruckDefs.COLORS.size() - 1)
	return [clampi(truck, 0, TruckDefs.TRUCKS.size() - 1), ci, TruckLook.sanitize(look, ci)]


## Paint colour of a player's truck (custom paint if they made one) - used by tags, feeds and the minimap.
func color_of(id: int) -> Color:
	var lo: Array = loadouts.get(id, [1, 0])
	if lo.size() > 2 and lo[2] is Array and (lo[2] as Array).size() >= 1:
		return TruckLook.unpack(int((lo[2] as Array)[0]))
	return TruckDefs.COLORS[clampi(int(lo[1]), 0, TruckDefs.COLORS.size() - 1)]


## Trim, strip control characters and limit the length of a player name.
static func clean_name(n: String) -> String:
	var out := ""
	for i in n.length():
		var c := n.unicode_at(i)
		if c >= 32 and c != 127:
			out += n[i]
	out = out.strip_edges().substr(0, 16).strip_edges()
	return out if out != "" else "Driver"


## Names are shown inside BBCode labels: neutralise tags so a name can never restyle or break the HUD.
static func bb(n: String) -> String:
	return n.replace("[", "[lb]")


## Make `n` unique among the current players (appends " 2", " 3" ... ).
func unique_name(n: String, for_id: int) -> String:
	var taken: Array = []
	for k in players.keys():
		if int(k) != for_id:
			taken.append(str(players[k]).to_lower())
	if not taken.has(n.to_lower()):
		return n
	for i in range(2, 9):
		var cand := "%s %d" % [n.substr(0, 13), i]
		if not taken.has(cand.to_lower()):
			return cand
	return n


## Round-trip time in ms to the host (client) or to the slowest client (host); -1 when unknown.
func ping_ms() -> int:
	var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if mp == null or not in_game:
		return -1
	if is_host:
		var worst := -1
		for id in players.keys():
			if int(id) == 1:
				continue
			var pk := mp.get_peer(int(id))
			if pk != null:
				worst = maxi(worst, int(pk.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
		return worst
	var hp := mp.get_peer(1)
	return int(hp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if hp != null else -1


# ---------------------------------------------------------------- garage
func set_loadout(truck: int, color: int, look: Variant = null) -> void:
	my_truck = truck
	my_color = color
	my_look = TruckLook.sanitize(look, color) if look != null else TruckLook.for_player(truck, color)
	if not in_game:
		return
	if is_host:
		loadouts[1] = _clamp_loadout(truck, color, my_look)
		_broadcast_state()
	elif multiplayer.multiplayer_peer != null:
		_rpc_loadout.rpc_id(1, truck, color, my_look)


@rpc("any_peer", "reliable")
func _rpc_loadout(truck: int, color: int, look: Array = []) -> void:
	if is_host:
		loadouts[multiplayer.get_remote_sender_id()] = _clamp_loadout(truck, color, look)
		_broadcast_state()


# ---------------------------------------------------------------- beacons (free roam)
func claim_beacon(idx: int) -> void:
	if beacons.has(idx):
		return
	if is_host:
		_host_award(idx, 1)
	elif multiplayer.multiplayer_peer != null:
		_rpc_claim.rpc_id(1, idx)


@rpc("any_peer", "reliable")
func _rpc_claim(idx: int) -> void:
	if is_host:
		_host_award(idx, multiplayer.get_remote_sender_id())


func _host_award(idx: int, id: int) -> void:
	if beacons.has(idx) or idx < 0 or idx >= BEACON_COUNT or race["mode"] != "free":
		return
	beacons[idx] = id
	scores[id] = int(scores.get(id, 0)) + 1
	_broadcast_state()
	if beacons.size() >= BEACON_COUNT:
		_reset_timer = 10.0


# ---------------------------------------------------------------- race
func host_set_mode(mode: String) -> void:
	if not is_host or race["mode"] == mode:
		return
	race["mode"] = mode
	race["state"] = "idle"
	race["progress"] = {}
	race["finish"] = {}
	race["score"] = {}
	race["out"] = {}
	_broadcast_state()


## Host: restart everybody in a new mode / map / seed (used by the pause menu's "Change game" page).
func host_change_world(mode: String, map: int, seed_v: int, laps: int, ai: bool = false) -> void:
	if not is_host:
		return
	world_seed = seed_v
	map_idx = clampi(map, 0, MapsDef.MAPS.size() - 1)
	beacons = {}
	scores = {}
	winches = {}
	race = {"mode": mode, "state": "idle", "laps": clampi(laps, 1, 9), "progress": {}, "finish": {}, "wins": race.get("wins", {})}
	ai_race = ai and bool(Modes.get_mode(mode)["bots"]) and real_player_count() == 1
	if not ai_race:
		host_clear_bots(false)
	if multiplayer.multiplayer_peer != null:
		_rpc_start.rpc(world_seed, map_idx, tod_sel)
	game_started.emit(world_seed)
	_broadcast_state()


## --- AI racers (solo only): negative ids, simulated on the host PC, never sent over the network.
const BOT_NAMES := ["Dusty", "Rusty", "Ember", "Gravel"]
var bot_ids: Array = []
var ai_race := false        # true only when the player chose "SOLO vs AI" (or ticked it when changing game): bots never appear by themselves


func real_player_count() -> int:
	return players.size() - bot_ids.size()


func host_add_bots(n: int) -> void:
	if not is_host or real_player_count() != 1:
		return
	host_clear_bots(false)
	for i in clampi(n, 0, 4):
		var id := -(i + 1)
		players[id] = "%s (AI)" % BOT_NAMES[i]
		loadouts[id] = [(i * 2 + 1) % 4, (i * 2 + 2) % 6]
		bot_ids.append(id)


func host_clear_bots(broadcast: bool = true) -> void:
	for id in bot_ids:
		players.erase(id)
		loadouts.erase(id)
		scores.erase(id)
		(race["progress"] as Dictionary).erase(id)
		(race["finish"] as Dictionary).erase(id)
	bot_ids.clear()
	if broadcast and is_host:
		_broadcast_state()


## --- Crown Chase: hold the crown to score, ram the holder to steal it. Simulated on the host only.
## The state rides inside the existing race dictionary (race["crown"]), so no extra RPCs are needed.
const CROWN_GOAL := 100.0
var my_state: Dictionary = {}
var _crown_imm := 0.0
var _crown_sync := 0.0


func crown() -> Dictionary:
	if not race.has("crown"):
		race["crown"] = {"holder": 0, "pts": {}, "winner": 0, "reset": 0.0}
	return race["crown"]


func _state_of(id: int) -> Dictionary:
	if id == my_id():
		return my_state
	return remote_states.get(id, {})


func _crown_tick(delta: float) -> void:
	if str(race["mode"]) != "crown":
		return
	var c := crown()
	if int(c["winner"]) != 0:
		c["reset"] = float(c["reset"]) - delta
		if float(c["reset"]) <= 0.0:
			c["pts"] = {}
			c["winner"] = 0
			c["holder"] = 0
			_broadcast_state()
		return
	var ids: Array = players.keys()
	if ids.is_empty():
		return
	var holder := int(c["holder"])
	if not players.has(holder):
		ids.sort()
		holder = int(ids[randi() % ids.size()])
		c["holder"] = holder
		_crown_imm = 3.0
		_broadcast_state()
	_crown_imm -= delta
	var pts: Dictionary = c["pts"]
	pts[holder] = float(pts.get(holder, 0.0)) + delta
	_crown_sync -= delta
	if _crown_sync <= 0.0:
		_crown_sync = 0.5
		_broadcast_state()
	if float(pts[holder]) >= CROWN_GOAL:
		c["winner"] = holder
		c["reset"] = 12.0
		race["wins"][holder] = int(race["wins"].get(holder, 0)) + 1
		_broadcast_state()
		return
	if _crown_imm <= 0.0 and ids.size() >= 2:
		var hs := _state_of(holder)
		if hs.is_empty():
			return
		var hp: Vector3 = hs["pos"]
		var hv: Vector3 = hs["vel"]
		for id in ids:
			if int(id) == holder:
				continue
			var os := _state_of(int(id))
			if os.is_empty():
				continue
			var op: Vector3 = os["pos"]
			if hp.distance_to(op) < 4.4 and (hv - (os["vel"] as Vector3)).length() > 3.5:
				c["holder"] = int(id)
				_crown_imm = 3.0
				_broadcast_state()
				break


func host_start_race() -> void:
	if not is_host or not Modes.has_round(str(race["mode"])):
		return
	if race["state"] == "countdown" or race["state"] == "racing":
		return
	if str(race["mode"]) == "elim" and real_player_count() == 1:
		ai_race = true          # elimination needs rivals
	if ai_race and bot_ids.is_empty() and real_player_count() == 1:
		host_add_bots(maxi(int(Settings.v("bots")), 3))
	var prog := {}
	for id in players.keys():
		prog[id] = 0
	race["progress"] = prog
	if str(race["mode"]) == "elim":
		race["laps"] = maxi(1, players.size() - 1)
	race["finish"] = {}
	race["score"] = {}
	race["out"] = {}
	race["winner"] = 0
	race["state"] = "countdown"
	_race_timer = 4.0
	_race_clock = 0.0
	_first_finish = -1.0
	_broadcast_state()


func claim_checkpoint(p: int) -> void:
	if is_host:
		_host_cp(1, p)
	elif multiplayer.multiplayer_peer != null:
		_rpc_cp.rpc_id(1, p)


@rpc("any_peer", "reliable")
func _rpc_cp(p: int) -> void:
	if is_host:
		_host_cp(multiplayer.get_remote_sender_id(), p)


func _host_cp(id: int, p: int) -> void:
	if race["state"] != "racing" or race.get("out", {}).has(id):
		return
	var prog: Dictionary = race["progress"]
	var fin: Dictionary = race["finish"]
	if int(prog.get(id, 0)) != p or fin.has(id):
		return
	prog[id] = p + 1
	var mode := str(race["mode"])
	if mode == "elim":
		if (p + 1) % CP_COUNT == 0:
			_eliminate((p + 1) / CP_COUNT)
	elif mode != "rush" and p + 1 >= CP_COUNT * int(race["laps"]):
		fin[id] = _race_clock
		if _first_finish < 0.0:
			_first_finish = _race_clock
	_broadcast_state()


func _race_tick(delta: float) -> void:
	match str(race["state"]):
		"countdown":
			_race_timer -= delta
			if _race_timer <= 0.0:
				race["state"] = "racing"
				_race_clock = 0.0
				_broadcast_state()
		"racing":
			_race_clock += delta
			var mode := str(race["mode"])
			var fin: Dictionary = race["finish"]
			var out: Dictionary = race.get("out", {})
			var everyone := fin.size() + out.size() >= players.size() and players.size() > 0
			var over := everyone
			var secs := float(Modes.get_mode(mode)["secs"])
			if secs > 0.0:
				over = _race_clock >= secs or everyone
			elif mode != "rush" and _first_finish >= 0.0 and _race_clock - _first_finish > 45.0:
				over = true
			if over:
				_end_round()
		"done":
			_done_timer -= delta
			if _done_timer <= 0.0:
				race["state"] = "idle"
				host_clear_bots(false)
				_broadcast_state()


## Winner of the round: fastest finish for races, the survivor for elimination, the highest score otherwise.
func _end_round() -> void:
	var mode := str(race["mode"])
	race["state"] = "done"
	_done_timer = 15.0
	var best := 0
	if mode == "race" or mode == "trial" or mode == "elim":
		var best_t := INF
		for id in (race["finish"] as Dictionary).keys():
			if float(race["finish"][id]) < best_t:
				best_t = float(race["finish"][id])
				best = int(id)
	else:
		var top := 0.0
		for id in (race["score"] as Dictionary).keys():
			if float(race["score"][id]) > top:
				top = float(race["score"][id])
				best = int(id)
	race["winner"] = best
	if best != 0 and players.size() > 1:
		race["wins"][best] = int(race["wins"].get(best, 0)) + 1
	_broadcast_state()


## Elimination: once per lap completed by the leader, the driver furthest behind is out.
func _eliminate(lap: int) -> void:
	var out: Dictionary = race["out"]
	if lap <= out.size():
		return
	var prog: Dictionary = race["progress"]
	var last := 0
	var worst := 1 << 30
	for id in players.keys():
		if not out.has(id) and int(prog.get(id, 0)) < worst:
			worst = int(prog.get(id, 0))
			last = int(id)
	if last == 0:
		return
	out[last] = _race_clock
	if players.size() - out.size() == 1:
		for id in players.keys():
			if not out.has(id):
				race["finish"][id] = _race_clock
		_end_round()


## Score rounds: every PC reports its own total (coins, style points, photos); `done` retires a driver early.
func report_score(value: int, done: bool = false) -> void:
	if is_host:
		_host_score(my_id(), value, done)
	elif multiplayer.multiplayer_peer != null:
		_rpc_score.rpc_id(1, value, done)


@rpc("any_peer", "reliable")
func _rpc_score(value: int, done: bool) -> void:
	if is_host:
		_host_score(multiplayer.get_remote_sender_id(), value, done)


func _host_score(id: int, value: int, done: bool) -> void:
	if race["state"] != "racing" or not players.has(id) or (race["finish"] as Dictionary).has(id):
		return
	race["score"][id] = clampi(value, 0, 9999999)
	if done:
		race["finish"][id] = _race_clock
	_broadcast_state()


func round_clock() -> float:
	return _race_clock


# ---------------------------------------------------------------- winch
## `bot` is an AI racer's id (negative): its rope exists on the host only and is never sent over the network.
func set_grapple(on: bool, point: Vector3 = Vector3.ZERO, bot: int = 0) -> void:
	if bot < 0:
		if on:
			winches[bot] = [Time.get_ticks_msec(), point]
		else:
			winches.erase(bot)
		return
	if on:
		winches[my_id()] = [Time.get_ticks_msec(), point]
	else:
		winches.erase(my_id())
	if multiplayer.multiplayer_peer != null and in_game:
		_rpc_grapple.rpc(on, point)


@rpc("any_peer", "reliable")
func _rpc_grapple(on: bool, point: Vector3) -> void:
	var id := multiplayer.get_remote_sender_id()
	if on and is_finite(point.x) and is_finite(point.y) and is_finite(point.z):
		winches[id] = [Time.get_ticks_msec(), point]
	else:
		winches.erase(id)


func send_horn() -> void:
	if multiplayer.multiplayer_peer != null and in_game:
		_rpc_horn.rpc()


@rpc("any_peer", "unreliable")
func _rpc_horn() -> void:
	horn.emit(multiplayer.get_remote_sender_id())


# ---------------------------------------------------------------- car state relay
func send_car_state(pos: Vector3, rot: Quaternion, vel: Vector3, steer: float = 0.0, flags: int = 0) -> void:
	if multiplayer.multiplayer_peer == null or not in_game:
		return
	_seq += 1
	my_state = {"pos": pos, "vel": vel}
	_rpc_car.rpc(pos, rot, vel, _seq, steer, flags)


@rpc("any_peer", "unreliable_ordered")
func _rpc_car(pos: Vector3, rot: Quaternion, vel: Vector3, seq: int, steer: float, flags: int) -> void:
	remote_states[multiplayer.get_remote_sender_id()] = {"pos": pos, "rot": rot, "vel": vel, "seq": seq, "steer": steer, "flags": flags}


# ---------------------------------------------------------------- LAN discovery
func start_listening() -> void:
	if _listening:
		return
	_rx = PacketPeerUDP.new()
	if _rx.bind(DISCOVERY_PORT) == OK:
		_listening = true


func stop_listening() -> void:
	if _listening:
		_rx.close()
		_listening = false
	found_hosts.clear()


func local_ips() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s: String = a
		if s.split(".").size() == 4 and not s.begins_with("127."):
			out.append(s)
	return out


func _broadcast_targets() -> Array:
	var t: Array = ["255.255.255.255", "127.0.0.1"]
	for a in local_ips():
		var s: String = a
		var p := s.split(".")
		var bc: String = "169.254.255.255" if s.begins_with("169.254.") else "%s.%s.%s.255" % [p[0], p[1], p[2]]
		if not t.has(bc):
			t.append(bc)
	return t


func _broadcast() -> void:
	var msg := ("%s|%s|%d|%d|%s" % [MAGIC, my_name.replace("|", "/"), players.size(), MAX_PLAYERS, VERSION]).to_utf8_buffer()
	_tx.set_broadcast_enabled(true)
	for addr in _broadcast_targets():
		_tx.set_dest_address(addr, DISCOVERY_PORT)
		_tx.put_packet(msg)


func _process(delta: float) -> void:
	if _hosting:
		_bcast_timer -= delta
		if _bcast_timer <= 0.0:
			_bcast_timer = 1.0
			_broadcast()
		if _reset_timer > 0.0:
			_reset_timer -= delta
			if _reset_timer <= 0.0:
				_reset_timer = -1.0
				beacons.clear()
				_broadcast_state()
		_race_tick(delta)
		_crown_tick(delta)
	if _listening:
		var changed := false
		while _rx.get_available_packet_count() > 0:
			var txt := _rx.get_packet().get_string_from_utf8()
			var ip := _rx.get_packet_ip()
			var parts := txt.split("|")
			if parts.size() >= 4 and parts[0] == MAGIC:
				found_hosts[ip] = {"name": clean_name(parts[1]), "players": int(parts[2]), "max": int(parts[3]), "ver": parts[4] if parts.size() >= 5 else "1.x", "seen": Time.get_ticks_msec()}
				changed = true
		var now := Time.get_ticks_msec()
		for k in found_hosts.keys():
			if now - int(found_hosts[k]["seen"]) > 4000:
				found_hosts.erase(k)
				changed = true
		if changed:
			hosts_changed.emit()


# ---------------------------------------------------------------- input map (modern PC driving-game layout)
## Default bindings. `force` wipes existing events first (used by "Reset to defaults").
func setup_inputs(force: bool = false) -> void:
	var defs := {
		"throttle": [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"brake": [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"steer_left": [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)],
		"steer_right": [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)],
		"handbrake": [_key(KEY_SPACE), _joy_btn(JOY_BUTTON_A)],
		"boost": [_key(KEY_SHIFT), _joy_btn(JOY_BUTTON_Y)],
		"gear_low": [_key(KEY_Q), _joy_btn(JOY_BUTTON_LEFT_SHOULDER)],
		"gear_high": [_key(KEY_E), _joy_btn(JOY_BUTTON_RIGHT_SHOULDER)],
		"reset_car": [_key(KEY_R), _joy_btn(JOY_BUTTON_B)],
		"recover": [_key(KEY_T)],
		"grapple": [_mouse_btn(MOUSE_BUTTON_LEFT), _joy_btn(JOY_BUTTON_X)],
		"look_back": [_key(KEY_B), _mouse_btn(MOUSE_BUTTON_RIGHT), _joy_btn(JOY_BUTTON_RIGHT_STICK)],
		"cam_next": [_key(KEY_C)],
		"cam_reset": [_key(KEY_V), _mouse_btn(MOUSE_BUTTON_MIDDLE)],
		"cam_left": [_axis(JOY_AXIS_RIGHT_X, -1.0)],
		"cam_right": [_axis(JOY_AXIS_RIGHT_X, 1.0)],
		"cam_up": [_axis(JOY_AXIS_RIGHT_Y, -1.0)],
		"cam_down": [_axis(JOY_AXIS_RIGHT_Y, 1.0)],
		"horn": [_key(KEY_H), _joy_btn(JOY_BUTTON_LEFT_STICK)],
		"headlights": [_key(KEY_L), _joy_btn(JOY_BUTTON_DPAD_DOWN)],
		"scoreboard": [_key(KEY_TAB), _joy_btn(JOY_BUTTON_BACK)],
		"map": [_key(KEY_M), _joy_btn(JOY_BUTTON_DPAD_RIGHT)],
		"garage": [_key(KEY_G)],
		"pause": [_key(KEY_ESCAPE), _joy_btn(JOY_BUTTON_START)],
		"start_race": [_key(KEY_ENTER), _key(KEY_KP_ENTER)],
		"toggle_help": [_key(KEY_F1)],
		"fullscreen": [_key(KEY_F11)],
		"screenshot": [_key(KEY_F12)],
		"photo": [_key(KEY_P), _joy_btn(JOY_BUTTON_DPAD_UP)],
	}
	for a in defs.keys():
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.2)
		elif force:
			InputMap.action_erase_events(a)
		else:
			continue
		for e in defs[a]:
			InputMap.action_add_event(a, e)


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


func _joy_btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _mouse_btn(b: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e
