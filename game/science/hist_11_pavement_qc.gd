extends RefCounted
## The original HIST-11 pavement checks on prepared section observations.
## No cloud decision, acquisition, upload protection, save, or settlement.
const PREFIX := "cq.failure.pavement_"
const LIMITS := [0.020, 0.005, 3.0, 0.50]
const METRICS := ["elevation_rmse", "cross_slope", "rut_depth", "iri_roughness"]
const SLACK := 1.0e-12
const COVERAGE_MIN := 0.95
const POINT_MIN := 15


static func review(reference: Array, observations: Array) -> Dictionary:
	if reference.is_empty():
		return {}
	var selected := {}
	for row: Variant in observations:
		if not row is Dictionary or not (row.get("section_id") is String) \
				or row.section_id.strip_edges().is_empty():
			continue
		var points: Variant = row.get("point_count")
		if not _finite(points) or floorf(points) != points:
			return {}
		var old: Dictionary = selected.get(row.section_id, {})
		if old.is_empty() or points > old.point_count:
			selected[row.section_id] = row
	var sums := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	var recollect: Array[String] = []
	var fails: Array[String] = []
	var covered := 0
	for truth: Variant in reference:
		if not truth is Dictionary or not (truth.get("section_id") is String):
			return {}
		var obs: Dictionary = selected.get(truth.section_id, {})
		if obs.is_empty() or obs.point_count < POINT_MIN:
			recollect.append(truth.section_id)
			continue
		if not _metric_row(obs.get("values")) or not _metric_row(truth.get("values")):
			return {}
		covered += 1
		for i in METRICS.size():
			var delta: float = obs.values[i] - truth.values[i]
			sums[i] += delta * delta
			if not is_finite(sums[i]):
				return {}
	var coverage := float(covered) / reference.size()
	var passes := covered > 0 and coverage + SLACK >= COVERAGE_MIN
	if not passes:
		fails.append(PREFIX + "coverage")
	var errors: Array = []
	for i in METRICS.size():
		var rmse: Variant = sqrt(sums[i] / covered) if covered > 0 else null
		errors.append(rmse)
		if rmse == null or rmse > LIMITS[i] + SLACK:
			passes = false
			fails.append(PREFIX + METRICS[i])
	if not recollect.is_empty():
		fails.append(PREFIX + "section_sparse_or_missing")
	fails.sort()
	return {"passes": passes, "covered": covered, "coverage": coverage,
		"rmse": errors, "failure_keys": fails, "recollect_sections": recollect}


static func _finite(x: Variant) -> bool:
	return (x is float or x is int) and is_finite(x)


static func _metric_row(row: Variant) -> bool:
	if (not row is Array and not row is PackedFloat64Array) or row.size() != METRICS.size():
		return false
	for value: Variant in row:
		if not _finite(value):
			return false
	return true
