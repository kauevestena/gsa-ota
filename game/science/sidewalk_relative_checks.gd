extends RefCounted
## Original HIST-03 independent checkpoint metric; no inventory or delivery approval.
## One pair defines A then B. Width is horizontal distance; curb height is signed B.up - A.up.

const LIMIT_M := 0.20


static func evaluate(reference: Dictionary, estimate: Dictionary, pairs: Array) -> Dictionary:
	var sum_squared := 0.0
	var count := 0
	for row: Variant in pairs:
		if not row is Dictionary or not row.get("from") is String or not row.get("to") is String \
				or row.get("measure") not in ["horizontal_distance", "height_difference"]:
			return {"state": "invalid_pair", "evaluated_pairs": 0, "relative_rmse_m": null}
		var first: String = row["from"]
		var second: String = row["to"]
		var a_ref: Variant = reference.get(first)
		var b_ref: Variant = reference.get(second)
		var a_est: Variant = estimate.get(first)
		var b_est: Variant = estimate.get(second)
		if not _coordinates(a_ref) or not _coordinates(b_ref) or not _coordinates(a_est) or not _coordinates(b_est):
			continue
		var error := _measure(a_est, b_est, row.measure) - _measure(a_ref, b_ref, row.measure)
		if not is_finite(error):
			continue
		sum_squared += error * error
		count += 1
	if count == 0:
		return {"state": "insufficient_data", "evaluated_pairs": 0, "relative_rmse_m": null}
	var rmse := sqrt(sum_squared / float(count))
	return {"state": "passed" if rmse <= LIMIT_M + 1e-12 else "failed",
		"evaluated_pairs": count, "relative_rmse_m": rmse}


static func _coordinates(value: Variant) -> bool:
	if not (value is Array or value is PackedFloat64Array) or value.size() != 3:
		return false
	for axis: Variant in value:
		if not (axis is int or axis is float) or not is_finite(float(axis)):
			return false
	return true


static func _measure(a: Variant, b: Variant, kind: String) -> float:
	if kind == "height_difference":
		return float(b[2]) - float(a[2])
	var east := float(b[0]) - float(a[0])
	var north := float(b[1]) - float(a[1])
	return sqrt(east * east + north * north)
