extends RefCounted
## The original prepared Park Sprint score. This reducer owns no scene, inputs,
## player records, money, mission or vehicle behavior.

# Double-precision GDScript floats in local east/north metres. These are
# offsets from the original start, not points in the OTA world.
const GATES := [[0.0, 0.0], [44.0, -6.6], [96.0, -0.2], [148.0, -7.6], [200.0, -1.4]]
const MAX_SPEED := {"bicycle": 6.0, "handcart": 2.0}

var _platform := ""
var _state := "ready"
var _medal := "none"
var _gate := 0
var _samples := 0
var _stable := 0
var _seconds := 0.0


static func medal_limits(platform: String) -> Array[int]:
	if not MAX_SPEED.has(platform):
		return []
	var time := 200.0 / (float(MAX_SPEED[platform]) * 1.9)
	return [ceili(time * 1.12), ceili(time * 1.32)]


static func _point(value: Array) -> bool:
	if value.size() < 2:
		return false
	for i in 2:
		if not (value[i] is float or value[i] is int) or not is_finite(float(value[i])):
			return false
	return true


func summary() -> Dictionary:
	return {"state": _state, "medal": _medal, "gate": _gate, "samples": _samples,
		"stable": _stable, "seconds": _seconds}


func step(dt: float, before: Array, after: Array, platform: String,
		pitch_deg: float, roll_deg: float, fled: bool) -> bool:
	if _state != "ready" and _state != "riding":
		return true
	if not is_finite(dt) or dt < 0.0 or not _point(before) or not _point(after) 			or not is_finite(pitch_deg) or not is_finite(roll_deg):
		return false
	var target: Array = GATES[_gate]
	var crosses: bool = before[0] < target[0] and after[0] >= target[0]
	var fraction: float = (target[0] - before[0]) / (after[0] - before[0]) if crosses else 0.0
	var inside: bool = crosses and absf(before[1] + (after[1] - before[1]) * fraction - target[1]) <= 2.05
	if _state == "ready":
		if not inside or not MAX_SPEED.has(platform) or fled:
			return true
		_state = "riding"
		_platform = platform
		_gate += 1
		dt *= 1.0 - fraction
	else:
		if platform != _platform or fled:
			_state = "lost_partner"
			return true
		if absf(after[1]) > 13.0 or after[0] < -12.0:
			_state = "left_course"
			return true
		if crosses and not inside:
			_state = "missed_gate"
			return true
		if inside:
			_gate += 1
			if _gate == GATES.size():
				dt *= fraction
	_seconds += dt
	if dt > 0.0:
		_samples += 1
		if absf(pitch_deg) <= 5.0 and absf(roll_deg) <= 5.0:
			_stable += 1
	if _gate != GATES.size():
		return true
	if _samples > 0 and float(_stable) / _samples < 0.95:
		_state = "unsteady"
		return true
	_state = "finished"
	var limits := medal_limits(platform)
	_medal = "gold" if _seconds <= limits[0] else ("silver" if _seconds <= limits[1] else "bronze")
	return true
