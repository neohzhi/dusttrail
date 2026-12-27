extends SubViewportContainer
## Home-screen backdrop: the same workshop bay as the garage with the player's truck on the dais, slowly orbiting.

const Garage3D := preload("res://scripts/garage3d.gd")
const TruckLook := preload("res://scripts/truck_look.gd")
const TruckDefs := preload("res://scripts/truck_defs.gd")

var _vp: SubViewport
var _g3d: Node3D


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_ensure()
	visibility_changed.connect(_sync_updates)


func _ensure() -> void:
	if _g3d != null:
		return
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	add_child(_vp)
	_g3d = Garage3D.new()
	_vp.add_child(_g3d)
	_sync_updates()


func _sync_updates() -> void:
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func show_truck(truck: int, color: int) -> void:
	_ensure()
	_g3d.set_truck(truck, TruckLook.for_player(truck, color), false)
	_g3d.go_shot("hero", true)
	# longer and taller rigs (Nomad, Monster) get a wider framing so they clear the side panels
	var d: Dictionary = TruckDefs.TRUCKS[truck]
	var bulk := maxf(0.0, (d["body"] as Vector3).z - 4.1) * 1.6 + maxf(0.0, float(d["wr"]) - 0.6) * 1.8
	_g3d.zoom(-0.8 - bulk * 1.5)       # negative = step back
	_g3d.camera.h_offset = 0.45 + bulk * 0.35


func _process(_delta: float) -> void:
	_sync_updates()
	if _g3d != null and is_visible_in_tree():
		_g3d._idle = 60.0      # keeps the showroom camera gently circling
