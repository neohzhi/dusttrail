extends Node
## Career profile (autoload "Profile"): XP / level, cash, truck upgrades, personal bests, lifetime stats and
## daily challenges. Saved to user://profile.cfg. Purely local, works offline.

signal changed
signal level_up(level: int)
signal photo_taken(spot_id: String)
signal notice(text: String, kind: String)       # "xp", "cash", "challenge", "level", "record"

const PATH := "user://profile.cfg"
const MAX_UP := 5
const UPGRADES := [
	{"id": "engine", "name": "Engine", "desc": "+4% power and top speed per level"},
	{"id": "grip", "name": "Tyres", "desc": "+4% grip per level"},
	{"id": "susp", "name": "Suspension", "desc": "Softer landings, sharper steering"},
	{"id": "nitro", "name": "Nitro", "desc": "Bigger boost tank, faster refill"},
	{"id": "winch", "name": "Winch", "desc": "Stronger, faster, longer-lasting grapple winch"},
]
## Paint unlocks by player level (index = colour index in truck_defs.gd).
const PAINT_LEVELS := [1, 1, 2, 4, 6, 9]

const CHALLENGES := [
	{"id": "coins", "text": "Collect %d coins", "stat": "coins", "targets": [12, 24, 40], "max": false},
	{"id": "air", "text": "Spend %d seconds airborne", "stat": "air_s", "targets": [15, 30, 60], "max": false},
	{"id": "drift", "text": "Drift %d metres", "stat": "drift_m", "targets": [250, 600, 1200], "max": false},
	{"id": "flips", "text": "Land %d flips", "stat": "flips", "targets": [2, 4, 8], "max": false},
	{"id": "dist", "text": "Drive %d km", "stat": "km", "targets": [3, 6, 12], "max": false},
	{"id": "pads", "text": "Hit %d nitro pads", "stat": "pads", "targets": [5, 10, 20], "max": false},
	{"id": "beacons", "text": "Claim %d beacons", "stat": "beacons", "targets": [3, 6, 12], "max": false},
	{"id": "races", "text": "Finish %d race(s)", "stat": "races", "targets": [1, 2, 3], "max": false},
	{"id": "combo", "text": "Bank a %d point style combo", "stat": "combo_max", "targets": [400, 1000, 2500], "max": true},
	{"id": "speed", "text": "Reach %d km/h", "stat": "top_kmh", "targets": [90, 110, 130], "max": true},
]

var xp := 0
var cash := 0
var stats: Dictionary = {}
var upgrades: Dictionary = {}       # truck index (String) -> [engine, grip, susp, nitro, winch]
var looks: Dictionary = {}          # truck index (String) -> TruckLook array (custom colours + finish)
var records: Dictionary = {}        # "m<map>s<seed>" -> best lap seconds
var challenges: Dictionary = {"date": "", "list": []}
var photos: Array = []             # photo spot ids ever captured ("map:index")
var runs := 0
var _dirty := false
var _save_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_all()
	_roll_challenges()
	runs += 1
	_dirty = true


func _process(delta: float) -> void:
	_save_t += delta
	if _dirty and _save_t > 4.0:
		save_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _dirty:
			save_all()


# ------------------------------------------------------------------ levels / xp / cash
static func xp_for_level(lv: int) -> int:
	return 120 * (lv - 1) * (lv - 1) + 60 * (lv - 1)


func level() -> int:
	var lv := 1
	while xp >= xp_for_level(lv + 1) and lv < 99:
		lv += 1
	return lv


## 0..1 progress inside the current level.
func level_progress() -> float:
	var lv := level()
	var a := xp_for_level(lv)
	var b := xp_for_level(lv + 1)
	return clampf(float(xp - a) / float(maxi(1, b - a)), 0.0, 1.0)


func add_xp(n: int, quiet: bool = false) -> void:
	if n <= 0:
		return
	var before := level()
	xp += n
	_dirty = true
	if not quiet:
		notice.emit("+%d XP" % n, "xp")
	var after := level()
	if after > before:
		level_up.emit(after)
		var unlocked := ""
		for i in PAINT_LEVELS.size():
			if int(PAINT_LEVELS[i]) == after:
				unlocked = "   (new paint unlocked)"
		notice.emit("LEVEL %d%s" % [after, unlocked], "level")
	changed.emit()


func add_cash(n: int, quiet: bool = false) -> void:
	if n == 0:
		return
	cash = maxi(0, cash + n)
	_dirty = true
	if not quiet and n > 0:
		notice.emit("+$%d" % n, "cash")
	changed.emit()


func paint_unlocked(i: int) -> bool:
	return level() >= int(PAINT_LEVELS[clampi(i, 0, PAINT_LEVELS.size() - 1)])


func paint_unlock_level(i: int) -> int:
	return int(PAINT_LEVELS[clampi(i, 0, PAINT_LEVELS.size() - 1)])


# ------------------------------------------------------------------ upgrades
func up_levels(truck: int) -> Array:
	var k := str(truck)
	if not upgrades.has(k):
		upgrades[k] = [0, 0, 0, 0, 0]
	return upgrades[k]


func up_level(truck: int, idx: int) -> int:
	return int((up_levels(truck))[idx])


func up_cost(truck: int, idx: int) -> int:
	var lv := up_level(truck, idx)
	if lv >= MAX_UP:
		return 0
	return int(round(180.0 * pow(float(lv + 1), 1.45) / 10.0)) * 10


func buy_upgrade(truck: int, idx: int) -> bool:
	var c := up_cost(truck, idx)
	if c <= 0 or cash < c:
		return false
	cash -= c
	(up_levels(truck))[idx] = up_level(truck, idx) + 1
	_dirty = true
	changed.emit()
	save_all()
	return true


## Multipliers applied to the truck (local player only; remote trucks are just shown).
func engine_mult(truck: int) -> float:
	return 1.0 + 0.04 * float(up_level(truck, 0))


func grip_mult(truck: int) -> float:
	return 1.0 + 0.04 * float(up_level(truck, 1))


func susp_level(truck: int) -> int:
	return up_level(truck, 2)


func nitro_level(truck: int) -> int:
	return up_level(truck, 3)


func winch_level(truck: int) -> int:
	return up_level(truck, 4)


func save_look(truck: int, look: Array) -> void:
	looks[str(truck)] = look.duplicate()
	_dirty = true


# ------------------------------------------------------------------ stats / records
func stat(key: String) -> float:
	return float(stats.get(key, 0.0))


## Add to a lifetime stat and to every daily challenge that tracks it.
func stat_add(key: String, amount: float) -> void:
	if amount <= 0.0:
		return
	stats[key] = stat(key) + amount
	_dirty = true
	_advance(key, amount, false)


## Record a "best so far" stat (combo size, top speed ...).
func stat_max(key: String, value: float) -> void:
	if value > stat(key):
		stats[key] = value
		_dirty = true
	_advance(key, value, true)


func _advance(key: String, v: float, is_max: bool) -> void:
	var list: Array = challenges["list"]
	for c in list:
		var d: Dictionary = c
		if bool(d["done"]) or str(d["stat"]) != key:
			continue
		d["prog"] = maxf(float(d["prog"]), v) if is_max else float(d["prog"]) + v
		if float(d["prog"]) >= float(d["target"]):
			d["done"] = true
			add_cash(int(d["cash"]), true)
			add_xp(int(d["xp"]), true)
			notice.emit("CHALLENGE COMPLETE   %s   +$%d  +%d XP" % [str(d["text"]), int(d["cash"]), int(d["xp"])], "challenge")
			changed.emit()


func record_key(map_idx: int, seed_v: int) -> String:
	return "m%ds%d" % [map_idx, seed_v]


func best_lap(map_idx: int, seed_v: int) -> float:
	return float(records.get(record_key(map_idx, seed_v), INF))


## Returns true when `t` is a new personal best for this map + seed.
func submit_lap(map_idx: int, seed_v: int, t: float) -> bool:
	var k := record_key(map_idx, seed_v)
	if t <= 0.5:
		return false
	if float(records.get(k, INF)) > t:
		records[k] = t
		_dirty = true
		save_all()
		return true
	return false


## A vista was framed and captured. The first time pays out.
func capture_spot(id: String, title: String) -> void:
	if not photos.has(id):
		photos.append(id)
		add_cash(150, true)
		add_xp(90, true)
		notice.emit("VISTA CAPTURED   %s   +$150  +90 XP" % title, "record")
		save_all()
	photo_taken.emit(id)


func photos_on_map(map_idx: int) -> int:
	var n := 0
	for p in photos:
		if str(p).begins_with("%d:" % map_idx):
			n += 1
	return n


# ------------------------------------------------------------------ daily challenges
func _roll_challenges() -> void:
	var today := Time.get_date_string_from_system()
	var list: Array = challenges.get("list", [])
	if str(challenges.get("date", "")) == today and list.size() == 3:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(today)
	var pool: Array = []
	for i in CHALLENGES.size():
		pool.append(i)
	var out: Array = []
	for slot in 3:
		var pi := rng.randi() % pool.size()
		var tpl: Dictionary = CHALLENGES[int(pool[pi])]
		pool.remove_at(pi)
		var tier := clampi(slot, 0, 2)
		var target: int = int((tpl["targets"] as Array)[tier])
		out.append({
			"id": str(tpl["id"]), "stat": str(tpl["stat"]), "target": target, "prog": 0.0, "done": false,
			"text": str(tpl["text"]) % target, "cash": 80 + 70 * tier, "xp": 60 + 50 * tier,
		})
	challenges = {"date": today, "list": out}
	_dirty = true


# ------------------------------------------------------------------ persistence
func save_all() -> void:
	_dirty = false
	_save_t = 0.0
	var cf := ConfigFile.new()
	cf.set_value("p", "xp", xp)
	cf.set_value("p", "cash", cash)
	cf.set_value("p", "runs", runs)
	cf.set_value("p", "stats", stats)
	cf.set_value("p", "upgrades", upgrades)
	cf.set_value("p", "looks", looks)
	cf.set_value("p", "records", records)
	cf.set_value("p", "photos", photos)
	cf.set_value("p", "challenges", challenges)
	cf.save(PATH)


func load_all() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	xp = maxi(0, int(cf.get_value("p", "xp", 0)))
	cash = maxi(0, int(cf.get_value("p", "cash", 0)))
	runs = int(cf.get_value("p", "runs", 0))
	var st: Variant = cf.get_value("p", "stats", {})
	stats = st if st is Dictionary else {}
	var up: Variant = cf.get_value("p", "upgrades", {})
	upgrades = up if up is Dictionary else {}
	var lk: Variant = cf.get_value("p", "looks", {})
	looks = lk if lk is Dictionary else {}
	for k in upgrades.keys():
		var a: Variant = upgrades[k]
		if not (a is Array) or (a as Array).size() != 5:
			upgrades[k] = [0, 0, 0, 0, 0]
	var rc: Variant = cf.get_value("p", "records", {})
	records = rc if rc is Dictionary else {}
	var ph: Variant = cf.get_value("p", "photos", [])
	photos = ph if ph is Array else []
	var ch: Variant = cf.get_value("p", "challenges", {})
	challenges = ch if ch is Dictionary else {"date": "", "list": []}


func reset_all() -> void:
	xp = 0
	cash = 0
	stats = {}
	upgrades = {}
	looks = {}
	records = {}
	photos = []
	challenges = {"date": "", "list": []}
	_roll_challenges()
	save_all()
	changed.emit()
