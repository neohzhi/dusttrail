extends RefCounted
## Tiny section profiler for dev builds (`--perf=N`). Disabled (near zero cost) unless Prof.on is set.
static var on := false
static var _acc: Dictionary = {}
static var _t0: Dictionary = {}


static func b(label: String) -> void:
	if on:
		_t0[label] = Time.get_ticks_usec()


static func e(label: String) -> void:
	if on and _t0.has(label):
		var d := Time.get_ticks_usec() - int(_t0[label])
		var a: Array = _acc.get(label, [0, 0])
		a[0] += d
		a[1] += 1
		_acc[label] = a


static func report(frames: int) -> void:
	var keys: Array = _acc.keys()
	keys.sort_custom(func(x, y): return _acc[x][0] > _acc[y][0])
	for k in keys:
		var a: Array = _acc[k]
		print("PROF %-26s calls=%6d  total=%8.1f ms  avg/call=%7.1f us  per-frame=%6.3f ms" % [k, a[1], a[0] / 1000.0, float(a[0]) / maxf(1.0, a[1]), a[0] / 1000.0 / maxf(1.0, frames)])
