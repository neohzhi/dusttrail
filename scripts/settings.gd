extends Node
## Player settings (saved to user://settings.cfg) and key rebinding.

signal changed

const Assets := preload("res://scripts/assets.gd")
const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]

var data: Dictionary = {
	"quality": 2, "mouse_sens": 1.0, "invert_y": false, "cam_shake": true, "mph": false,
	"master": 0.8, "engine": 0.8, "sfx": 0.8, "music": 0.7, "bots": 3, "post_fx": true, "fullscreen": false, "vsync": true,
	"player_name": "Driver", "fov": 0.0, "hints": true, "show_fps": false, "fx": true, "adaptive": true,
}
var rebinds: Dictionary = {}   # action -> {"kind": "key"|"mouse", "code": int}


func _ready() -> void:
	load_all()
	_apply_rebinds()
	apply_system()


## Autoloads leave the tree after the game scene, so nothing is still reading the model templates.
func _exit_tree() -> void:
	Assets.clear_cache()


func v(key: String) -> Variant:
	return data[key]


func set_v(key: String, value: Variant) -> void:
	data[key] = value
	if key in ["fullscreen", "vsync", "master"]:
		apply_system()
	save_all()
	changed.emit()


func quality() -> int:
	return int(data["quality"])


func grass_density() -> float:
	return [0.22, 0.55, 1.0, 1.5][quality()]


func shadows_on() -> bool:
	return quality() >= 1


func msaa() -> int:
	return [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][quality()]


func particles_on() -> bool:
	return quality() >= 1


## Detail level for the extra world effects (tyre tracks, weather, splashes): 0 = off ... 3 = Ultra.
func fx_level() -> int:
	return 0 if (not bool(data["fx"]) or gov_level >= 3) else quality()


## Particle count for the weather layer by quality (Low = none).
func weather_amount() -> int:
	return int([0, 140, 260, 420][fx_level()] * [1.0, 1.0, 0.5, 0.0][gov_level])


## Runtime level of the adaptive-performance governor (0 = full detail ... 3 = lowest). Never saved.
var gov_level := 0


func advanced_gfx() -> bool:
	# SSAO / volumetric fog etc. need the Forward+ or Mobile renderer
	return quality() >= 2 and RenderingServer.get_rendering_device() != null


func apply_system() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if bool(data["fullscreen"]) else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(data["vsync"]) else DisplayServer.VSYNC_DISABLED)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(data["master"]))))


func save_all() -> void:
	var cf := ConfigFile.new()
	for k in data.keys():
		cf.set_value("settings", k, data[k])
	for a in rebinds.keys():
		cf.set_value("bindings", a, rebinds[a])
	cf.save(PATH)


func load_all() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in data.keys():
		if cf.has_section_key("settings", k):
			data[k] = cf.get_value("settings", k)
	if cf.has_section("bindings"):
		for a in cf.get_section_keys("bindings"):
			rebinds[a] = cf.get_value("bindings", a)


func _apply_rebinds() -> void:
	for a in rebinds.keys():
		if InputMap.has_action(a):
			_replace_event(a, rebinds[a])


func _replace_event(action: String, b: Dictionary) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey or e is InputEventMouseButton:
			InputMap.action_erase_event(action, e)
	if b["kind"] == "key":
		var k := InputEventKey.new()
		k.physical_keycode = int(b["code"])
		InputMap.action_add_event(action, k)
	else:
		var m := InputEventMouseButton.new()
		m.button_index = int(b["code"])
		InputMap.action_add_event(action, m)


## Rebind the keyboard/mouse binding of an action (gamepad bindings are kept).
func rebind(action: String, event: InputEvent) -> void:
	var b := {}
	if event is InputEventKey:
		b = {"kind": "key", "code": int((event as InputEventKey).physical_keycode)}
	elif event is InputEventMouseButton:
		b = {"kind": "mouse", "code": int((event as InputEventMouseButton).button_index)}
	else:
		return
	rebinds[action] = b
	_replace_event(action, b)
	_bt_cache.clear()
	save_all()
	changed.emit()


func reset_bindings() -> void:
	rebinds.clear()
	_bt_cache.clear()
	Net.setup_inputs(true)
	save_all()
	changed.emit()


var _bt_cache: Dictionary = {}


## Human readable name for the first keyboard/mouse binding of an action (cached; the cache is dropped on any change).
func binding_text(action: String) -> String:
	if _bt_cache.has(action):
		return _bt_cache[action]
	var headless := DisplayServer.get_name() == "headless"
	var parts: Array = []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var pk: Key = (e as InputEventKey).physical_keycode
			parts.append(OS.get_keycode_string(pk if headless else DisplayServer.keyboard_get_keycode_from_physical(pk)))
		elif e is InputEventMouseButton:
			parts.append({1: "Left Mouse", 2: "Right Mouse", 3: "Middle Mouse", 4: "Wheel Up", 5: "Wheel Down"}.get((e as InputEventMouseButton).button_index, "Mouse"))
	var out: String = " / ".join(parts) if parts.size() > 0 else "-"
	_bt_cache[action] = out
	return out
