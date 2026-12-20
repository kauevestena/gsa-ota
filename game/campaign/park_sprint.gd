extends RefCounted
## The original prepared Park Sprint score. This reducer owns no scene, inputs,
## player records, money, mission or vehicle behavior.

# Double-precision GDScript floats in local east/north metres. These are
# offsets from the original start, not points in the OTA world.
const GATES := [[0.0, 0.0], [44.0, -6.6], [96.0, -0.2], [148.0, -7.6], [200.0, -1.4]]
const MAX_SPEED := {"bicycle": 6.0, "handcart": 2.0}
const GATE_HALF_WIDTH := 2.05

var _platform := ""
var _state := "ready"
var _medal := "none"
var _gate := 0
var _samples := 0
var _stable := 0
var _seconds := 0.0
var _missed_index := -1
var _missed_offset := 0.0


# Positive-duration prepared ticks: heading/phase in radians, speed in m/s.
static func body_roll(mode: String, riding: bool, old_heading: float, heading: float,
		dt: float, speed: float, steer: float, old_bank: float) -> float:
	if mode != "bicycle" or not riding:
		return clampf(0.03 * steer * absf(speed), -0.14, 0.14)
	var delta := heading - old_heading
	var wrapped := fmod(delta, TAU)
	# Match the original IEEE remainder at exact half-turn ties.
	if absf(wrapped) > PI or (absf(wrapped) == PI and int(floorf(absf(delta) / TAU)) % 2 == 1):
		wrapped -= -TAU if wrapped < 0.0 else TAU
	var lean := atan(speed * (wrapped / dt) / 9.80665)
	return old_bank + (lean - old_bank) * (1.0 - exp(-dt / 0.085))


# Prepared stress is after rest/startle updates. Residuals are radians until
# the existing score boundary. Keep doubles in an array, not a Vector3.
static func head_attitude(stress: float, phase: float, dt: float, body_pitch: float,
		body_roll_rad: float) -> Array[float]:
	var next_phase := fposmod(phase + TAU * 4.5 * dt, TAU)
	var amplitude := deg_to_rad(5.0) * clampf((stress - 60.0) / 40.0, 0.0, 1.0)
	var compensation := deg_to_rad(45.0)
	return [
		body_pitch - clampf(body_pitch, -compensation, compensation) + amplitude * sin(next_phase),
		body_roll_rad - clampf(body_roll_rad, -compensation, compensation) + 0.7 * amplitude * cos(next_phase),
		next_phase,
	]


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


func missed_gate() -> Dictionary:
	if _missed_index < 0:
		return {}
	return {"index": _missed_index, "offset": _missed_offset, "half_width": GATE_HALF_WIDTH}


func step(dt: float, before: Array, after: Array, platform: String,
		pitch_deg: float, roll_deg: float, fled: bool) -> bool:
	if _state != "ready" and _state != "riding":
		return true
	if not is_finite(dt) or dt < 0.0 or not _point(before) or not _point(after) 			or not is_finite(pitch_deg) or not is_finite(roll_deg):
		return false
	var target: Array = GATES[_gate]
	var crosses: bool = before[0] < target[0] and after[0] >= target[0]
	var fraction: float = (target[0] - before[0]) / (after[0] - before[0]) if crosses else 0.0
	var lateral: float = before[1] + (after[1] - before[1]) * fraction - target[1] if crosses else 0.0
	var inside: bool = crosses and absf(lateral) <= GATE_HALF_WIDTH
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
			# Report the crossing, not the endpoint of the physics step.
			_missed_index = _gate
			_missed_offset = lateral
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
