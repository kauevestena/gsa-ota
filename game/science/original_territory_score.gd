extends RefCounted
## Original score/idle-clock projection; semantic samples only.
## No map placement, encounter, save or mission side effects.
var _scores: Dictionary = {}
var _idle: Dictionary = {}
var _order: Array[String] = []

static func _finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _zone_id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()

func configure(zones: Variant) -> bool:
	if not zones is Array:
		return false
	var next_order: Array[String] = []
	for id: Variant in zones:
		if not _zone_id(id) or next_order.has(id):
			return false
		next_order.append(id)
	_order.clear()
	_scores.clear()
	_idle.clear()
	for id: String in next_order:
		_register(id)
	return true

func _register(id: String) -> void:
	_order.append(id)
	_scores[id] = 0.0
	_idle[id] = 0.0

func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in _order:
		result.append({"zone_id": id, "score": _scores[id], "idle_s": _idle[id]})
	return result

func advance(sample: Variant) -> Variant:
	if not sample is Dictionary:
		return null
	var zone: Variant = sample.get("zone")
	var dt: Variant = sample.get("dt_s")
	var gain: Variant = sample.get("gain_multiplier")
	var active: Variant = sample.get("active_capture")
	var suppressed: Variant = sample.get("suppressed")
	if (zone != null and not _zone_id(zone)) or not _finite(dt) or dt <= 0 \
			or not _finite(gain) or gain < 0 or gain > 1 or not active is bool or not suppressed is bool:
		return null
	if zone != null and not suppressed and not active and not is_finite(float(_idle.get(zone, 0.0)) + float(dt)):
		return null
	if zone != null and not _scores.has(zone):
		_register(zone)
	for id: String in _order:
		if id != zone:
			_scores[id] = maxf(0.0, float(_scores[id]) - 2.0 * float(dt))
			_idle[id] = 0.0
		elif suppressed:
			_scores[id] = maxf(0.0, float(_scores[id]) - 2.0 * float(dt))
		elif active:
			_idle[id] = 0.0
			_scores[id] = minf(100.0, float(_scores[id]) + float(dt) * float(gain))
		else:
			_idle[id] = float(_idle[id]) + float(dt)
			if _idle[id] >= 10.0:
				_scores[id] = maxf(0.0, float(_scores[id]) - 2.0 * float(dt))
	return snapshot()
