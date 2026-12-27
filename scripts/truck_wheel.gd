extends Node3D
## One corner of a truck: suspension mount and live contact state. The node sits at the hub, so its
## visual child follows suspension travel, steering and spin. truck_physics.gd applies all forces.

var mount := Vector3.ZERO  # top of the suspension, car space
var radius := 0.4
var front := false
var driven := true

var grounded := false
var length := 0.0  # current suspension length, mount to hub
var load_n := 0.0  # force carried by the spring this tick
var normal := Vector3.UP
var contact := Vector3.ZERO
var surface_grip := 1.0

var _spin := 0.0
var _spin_rate := 0.0


func is_in_contact() -> bool:
	return grounded


## Moves the visual wheel. `ground_speed` is the speed along the wheel while touching the ground;
## a lifted wheel eases towards `free_rate` (rad/s).
func animate(
	delta: float, steer: float, ground_speed: float, free_rate: float, locked: bool
) -> void:
	if locked:
		_spin_rate = 0.0
	elif grounded:
		_spin_rate = ground_speed / radius
	else:
		_spin_rate = move_toward(_spin_rate, free_rate, 40.0 * delta)
	_spin = wrapf(_spin + _spin_rate * delta, -PI, PI)
	position = mount + Vector3.DOWN * length
	basis = Basis(Vector3.UP, steer if front else 0.0) * Basis(Vector3.RIGHT, _spin)


func reset(rest_length: float) -> void:
	grounded = false
	length = rest_length
	load_n = 0.0
	normal = Vector3.UP
	surface_grip = 1.0
	_spin_rate = 0.0
	position = mount + Vector3.DOWN * length
