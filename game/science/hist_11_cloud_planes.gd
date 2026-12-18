extends RefCounted
## Original Great Survey reference-plane checks on retained unique ENU points.
## Scalar floats preserve double precision at the authored map coordinates.
const LIMIT_M := 0.050
const NUMERICAL_SLACK_M := 1.0e-12
const HALF_WIDTH_M := 1.25
const HALF_LENGTH_M := 1.0
const HALF_HEIGHT_M := 0.4
const SECTORS := {
	"final_sector_old_center": ["old", 500560.0, 7400596.0, 100.06, 0.0, 0.015],
	"final_sector_port": ["port", 500540.0, 7401556.0, 100.06, 0.0, -0.018],
	"final_sector_waterfront": ["waterfront", 501560.0, 7400716.0, 100.06, 0.0, 0.020],
	"final_sector_serra": ["serra", 501520.0, 7401608.0, 131.704, 0.028, 0.028],
}


static func patches(sector_id: String) -> Array[Dictionary]:
	var sector: Array = SECTORS.get(sector_id, [])
	if sector.is_empty():
		return []
	var grade: float = sector[4]
	var crossfall: float = sector[5]
	var length := sqrt(1.0 + grade * grade + crossfall * crossfall)
	var normal := PackedFloat64Array([-grade / length, -crossfall / length, 1.0 / length])
	var refs: Array[Dictionary] = []
	for chainage in [16, 48]:
		refs.append({
			"id": "cp_final_%s_%02d" % [sector[0], refs.size() + 1],
			"chainage_m": chainage,
			"center_enu_m": PackedFloat64Array([sector[1] + chainage, sector[2], sector[3] + grade * chainage]),
			"normal_enu": normal.duplicate(),
		})
	return refs


static func review(sector_id: String, unique_points: Array) -> Dictionary:
	var refs := patches(sector_id)
	if refs.is_empty():
		return {}
	for point: Variant in unique_points:
		if not _valid(point):
			return {}
	var results: Array[Dictionary] = []
	var recollect := {}
	for ref: Dictionary in refs:
		var center: PackedFloat64Array = ref.center_enu_m
		var n: PackedFloat64Array = ref.normal_enu
		var count := 0
		var sum := 0.0
		var peak := 0.0
		for point: Variant in unique_points:
			var east: float = point[0]
			var north: float = point[1]
			var up: float = point[2]
			if east < center[0] - HALF_LENGTH_M or east > center[0] + HALF_LENGTH_M \
					or north < center[1] - HALF_WIDTH_M or north > center[1] + HALF_WIDTH_M \
					or up < center[2] - HALF_HEIGHT_M or up > center[2] + HALF_HEIGHT_M:
				continue
			var residual := n[0] * (east - center[0]) + n[1] * (north - center[1]) + n[2] * (up - center[2])
			sum += residual * residual
			peak = maxf(peak, absf(residual))
			count += 1
		var rmse: Variant = sqrt(sum / count) if count > 0 else null
		var passes: bool = count > 0 and is_finite(rmse) and rmse <= LIMIT_M + NUMERICAL_SLACK_M
		if not passes:
			recollect[ref.id] = "cq.failure.plane_no_samples" if count == 0 else "cq.failure.plane_rmse_exceeded"
		results.append({"id": ref.id, "sample_count": count, "rmse_m": rmse,
			"max_abs_m": peak, "allowed_rmse_m": LIMIT_M, "passed": passes})
	return {"passes": recollect.is_empty(), "patches": results, "recollect": recollect}


static func _valid(point: Variant) -> bool:
	if (not point is Array and not point is PackedFloat64Array) or point.size() != 3:
		return false
	for value: Variant in point:
		if (not value is float and not value is int) or not is_finite(value):
			return false
	return true
