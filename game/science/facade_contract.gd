extends RefCounted
## Custody, product processing and settlement for the fixed synthetic Gate B
## calibration. This service does not know the capture scene or reference truth.

const Camera := preload("res://science/camera_kernel.gd")
const Capture := preload("res://science/facade_capture.gd")
const FEATURES := ["facade-a", "facade-b", "facade-c"]
const REWARD := 400
const MAX_OBSERVATIONS := 120
const SAVE_PREFIX_CHAR_LIMIT := 65_536
const CANONICAL_RECORD_FIELDS := 12

var _observations: Dictionary = {}
var _pending_observations: Array[Dictionary] = []
var _cached_product: Dictionary = {}
var _feature_fits: Dictionary = {}
var _settled := false
# Accepted records are immutable. Keep only the ordered, canonical JSON
# body already emitted for this session; never cache its paid flag.
var _save_prefix := ""
var _save_count := 0
var _save_cache_eligible := true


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
	var accepted := observation.duplicate(true)
	# Unknown extension fields may carry values that aren't plain JSON data.
	if accepted.size() != CANONICAL_RECORD_FIELDS and _save_cache_eligible:
		_save_cache_eligible = false
		_save_prefix = ""
		_save_count = 0
	_observations[id] = accepted
	_pending_observations.append(accepted)
	_cached_product.clear()
	return "accepted"


func process() -> Dictionary:
	# The measured product depends only on retained observations, not
	# on the reward ledger. Never expose cached arrays to callers.
	if _cached_product.is_empty():
		_cached_product = _process_observations()
	return _cached_product.duplicate(true)


func _process_observations() -> Dictionary:
	for feature in FEATURES:
		if not _feature_fits.has(feature):
			_feature_fits[feature] = FeatureFit.new()
	# Each retained record has exactly one position in the acceptance order.
	# Advance each panel's fitted rays and ordered cell membership together.
	for observation in _pending_observations:
		if not observation.qualified:
			continue
		var fit: FeatureFit = _feature_fits[observation.feature]
		fit.append_ray(Capture.make_ray(observation))
		for cell in observation.cells:
			fit.cells[int(cell)] = true
	_pending_observations.clear()
	var points: Dictionary = {}
	var area := 0
	var cell_ids: Dictionary = {}
	var qualified := 0
	for feature in FEATURES:
		var fit: FeatureFit = _feature_fits[feature]
		qualified += fit.rays.size()
		area += fit.cells.size()
		cell_ids[feature] = fit.cells.keys()
		if not fit.best.is_empty():
			points[feature] = fit.best.enu_m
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
	# Keep the canonical direct path for the first three-observation capture.
	if not _save_cache_eligible or _observations.size() <= 3:
		return _encode_save(_settled, _observations)
	if _save_count != _observations.size():
		var records := _observations.values()
		var tail := PackedStringArray()
		for index in range(_save_count, records.size()):
			tail.append(JSON.stringify(records[index], "", true, true))
		var suffix := ("" if _save_count == 0 else ",") + ",".join(tail)
		var body := _save_prefix + suffix
		if body.length() > SAVE_PREFIX_CHAR_LIMIT:
			_save_cache_eligible = false
			_save_prefix = ""
			_save_count = 0
			return _wrap_save(body)
		_save_prefix = body
		_save_count = records.size()
	return _wrap_save(_save_prefix)


func _wrap_save(body: String) -> String:
	return "{\"observations\":[" + body + "],\"settled\":" + \
		("true" if _settled else "false") + ",\"version\":1}"


func settlement_rollback() -> Callable:
	# Settlement changes only the paid flag, not measurements or their
	# cached solution. On a failed disk write restore exactly that flag.
	var settled := _settled
	return func() -> void: _settled = settled


func capture_rollback() -> Callable:
	# Records are never mutated after acceptance. Capture only the ordered
	# membership and settlement here; format the old save if a write fails.
	var before := _observations.duplicate()
	var settled := _settled
	return func() -> bool: return restore_json(_encode_save(settled, before))


static func _encode_save(settled: bool, observations: Dictionary) -> String:
	return JSON.stringify({"version": 1, "settled": settled, "observations": observations.values()},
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
	var eligible := true
	for observation in saved.observations:
		if not observation is Dictionary or not _valid_observation(observation) or accepted.has(observation.id):
			return false
		accepted[observation.id] = observation
		eligible = eligible and observation.size() == CANONICAL_RECORD_FIELDS
	if saved.settled and accepted.size() < 2 * FEATURES.size():
		return false
	_observations = accepted
	_save_prefix = ""
	_save_count = 0
	_save_cache_eligible = eligible
	_pending_observations.assign(accepted.values())
	_feature_fits.clear()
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
	if not Capture.accepts_pixel(o.get("pixel")) or not o.get("cells") is Array:
		return false
	var seen: Dictionary = {}
	for cell in o.cells:
		if not _finite_number(cell) or cell != int(cell) or cell < 1 or cell > 4 or seen.has(int(cell)):
			return false
		seen[int(cell)] = true
	return true


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


class FeatureFit:
	var cells: Dictionary = {}
	var rays: Array[Dictionary] = []
	var unit_directions: Array[PackedFloat64Array] = []
	# These are references to the same immutable accepted origin arrays.
	# Preserve Variant integer subtraction as well as ordinary doubles;
	# converting large integer coordinates to packed floats could round.
	var origins: Array[Array] = []
	var best: Dictionary = {}
	var baseline_squared := 0.0
	var first_index := -1

	func append_ray(b: Dictionary) -> void:
		# Only the new pairs can change the current result. Match the old
		# lexicographic (i,j) choice even when adding an equal-baseline pair
		# with an earlier first view. At the same i, the new j is always last.
		var origin_b: Array = b.origin
		var east_b: Variant = origin_b[0]
		var north_b: Variant = origin_b[1]
		var up_b: Variant = origin_b[2]
		var unit_b := Camera._unit(PackedFloat64Array(b.direction))
		for i in rays.size():
			var origin_a: Array = origins[i]
			var east: float = east_b - origin_a[0]
			var north: float = north_b - origin_a[1]
			var up: float = up_b - origin_a[2]
			var distance := east * east + north * north + up * up
			if distance < 1.0 or distance < baseline_squared or \
					(distance == baseline_squared and i >= first_index):
				continue
			# Reuse the exact normalization and angular rule of the
			# public solver. Skip only a pair that cannot produce a fit;
			# preserve eligibility, tie order, and the full accepted solve.
			var unit_a := unit_directions[i]
			if not unit_a.is_empty() and not unit_b.is_empty():
				var cosine := clampf(Camera._dot(unit_a, unit_b), -1.0, 1.0)
				if Camera._insufficient_parallax(cosine):
					continue
			var solved := Camera._triangulate_units(origin_a, origin_b, unit_a, unit_b)
			if solved.get("ray_separation_m", INF) <= 0.10:
				best = solved
				baseline_squared = distance
				first_index = i
		rays.append(b)
		origins.append(origin_b)
		unit_directions.append(unit_b)
