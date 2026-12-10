extends RefCounted
## Custody, product processing and settlement for the fixed synthetic Gate B
## calibration. This service does not know the capture scene or reference truth.

const Camera := preload("res://science/camera_kernel.gd")
const Capture := preload("res://science/facade_capture.gd")
const FEATURES := ["facade-a", "facade-b", "facade-c"]
const REWARD := 400
const MAX_OBSERVATIONS := 120

var _observations: Dictionary = {}
var _cached_product: Dictionary = {}
var _settled := false


func submit(observation: Dictionary) -> String:
	if not _valid_observation(observation):
		return "invalid_observation"
	var id: String = observation.id
	if _observations.has(id):
		return "duplicate" if _observations[id] == observation else "conflicting_id"
	if _settled:
		return "already_settled"
	if _observations.size() >= MAX_OBSERVATIONS:
		return "observation_limit"
	_observations[id] = observation.duplicate(true)
	_cached_product.clear()
	return "accepted"


func process() -> Dictionary:
	# The measured product depends only on retained observations, not
	# on the reward ledger. Never expose cached arrays to callers.
	if _cached_product.is_empty():
		_cached_product = _process_observations()
	return _cached_product.duplicate(true)


func _process_observations() -> Dictionary:
	var points: Dictionary = {}
	var area := 0
	var cell_ids: Dictionary = {}
	var qualified := 0
	for feature in FEATURES:
		var samples: Array[Dictionary] = []
		var cells: Dictionary = {}
		for observation: Dictionary in _observations.values():
			if observation.feature != feature or not observation.qualified:
				continue
			samples.append(Capture.make_ray(observation))
			qualified += 1
			for cell in observation.cells:
				cells[int(cell)] = true
		area += cells.size()
		cell_ids[feature] = cells.keys()
		var solved := _best_pair(samples)
		if not solved.is_empty():
			points[feature] = solved.enu_m
	return {"points": points, "area_m2": area, "qualified": qualified, "total": _observations.size(), "cell_ids": cell_ids}


## qc is the internal evaluator's decision for the current product.
func settle(qc: String) -> String:
	if _settled:
		return "already_settled"
	if qc == "approved":
		var product := process()
		if product.points.size() != FEATURES.size():
			return "missing_features"
		if product.area_m2 < 12 * 0.90:
			return "coverage_limit"
		if float(product.qualified) / product.total < 0.80:
			return "quality_limit"
		_settled = true
	return qc


func is_settled() -> bool:
	return _settled


func ledger() -> int:
	return REWARD if _settled else 0


func save_json() -> String:
	return JSON.stringify({"version": 1, "settled": _settled, "observations": _observations.values()},
		"", true, true)


func restore_json(serialized: String) -> bool:
	var parser := JSON.new()
	if parser.parse(serialized) != OK:
		return false
	var saved: Variant = parser.data
	if not saved is Dictionary or saved.get("version") != 1 or not saved.get("settled") is bool:
		return false
	if not saved.get("observations") is Array or saved.observations.size() > MAX_OBSERVATIONS:
		return false
	var accepted: Dictionary = {}
	for observation in saved.observations:
		if not observation is Dictionary or not _valid_observation(observation) or accepted.has(observation.id):
			return false
		accepted[observation.id] = observation
	if saved.settled and accepted.size() < 2 * FEATURES.size():
		return false
	_observations = accepted
	_cached_product.clear()
	_settled = saved.settled
	return true


static func _valid_observation(o: Dictionary) -> bool:
	if not o.get("id") is String or o.id.is_empty() or not FEATURES.has(o.get("feature")):
		return false
	if o.get("calibration") != Capture.CALIBRATION_ID or o.get("orientation") != Capture.PLATFORM:
		return false
	if o.get("pose_source") != "ideal" or o.get("exposure_s") != Capture.EXPOSURE_S:
		return false
	if not _finite_number(o.get("time_s")) or o.time_s < 0.0 or not o.get("qualified") is bool:
		return false
	if not _finite_number(o.get("blur_px")) or o.blur_px < 0.0 or (o.qualified and o.blur_px > Capture.MAX_BLUR_PX):
		return false
	if not o.get("center_enu_m") is Array or o.center_enu_m.size() != 3:
		return false
	for coordinate in o.center_enu_m:
		if not _finite_number(coordinate):
			return false
	if Camera.ray(Capture.INTRINSICS, o.get("pixel")).has("reason") or not o.get("cells") is Array:
		return false
	var seen: Dictionary = {}
	for cell in o.cells:
		if not _finite_number(cell) or cell != int(cell) or cell < 1 or cell > 4 or seen.has(int(cell)):
			return false
		seen[int(cell)] = true
	return true


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _best_pair(samples: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	var best_baseline := 0.0
	for i in range(samples.size()):
		for j in range(i + 1, samples.size()):
			var a := samples[i]
			var b := samples[j]
			var baseline_squared := 0.0
			for axis in range(3):
				var component: float = b.origin[axis] - a.origin[axis]
				baseline_squared += component * component
			if baseline_squared < 1.0 or baseline_squared <= best_baseline:
				continue
			var solved := Camera.triangulate(a, b)
			if solved.get("ray_separation_m", INF) <= 0.10:
				best = solved
				best_baseline = baseline_squared
	return best
