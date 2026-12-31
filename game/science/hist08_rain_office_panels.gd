extends RefCounted
## Original check-panel metrics on bounded prepared post-recipe returns.
## Not the coverage/density calculation or an Office acceptance decision.
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const Density := preload("res://science/hist08_rain_office_density.gd")
const WINDOW := Avenue.CHECK_PANEL_HALF_WIDTH_M
const ABSOLUTE_MAX := 0.20
const RELATIVE_MAX := 0.10
const RELATIVE_MIN := 5


static func review(points: Array) -> Dictionary:
	return _review(points) if points.size() <= 256 else {}


static func review_full_prepared(points: Array) -> Dictionary:
	return _review(points) if points.size() <= 7200 else {}


static func _review(points: Array) -> Dictionary:
	var in_office: Array[Dictionary] = []
	var cloud_unique: Array[Dictionary] = []
	var ids := {}
	var keys := {}
	for row: Variant in points:
		if not row is Dictionary or not Density._valid(row):
			return {}
		if not Avenue.office_contains(row.position_enu_m):
			continue
		in_office.append(row)
		var id := int(row.id)
		if ids.has(id):
			continue
		ids[id] = true
		var key: Variant = Density._measured_key(row.time_s, row.position_enu_m, int(row.number))
		if not keys.has(key):
			keys[key] = true
			cloud_unique.append(row)
	return _compare(in_office, cloud_unique)


static func _compare(in_office: Array[Dictionary], cloud_unique: Array[Dictionary], office_count := -1) -> Dictionary:
	var plane_counts: Array[int] = []
	var estimates: Array = []
	var worst := 0.0
	var missing_plane := false
	for ref: Array in Avenue.CHECKS:
		# The window is fixed for this panel; keep the original inclusive bounds.
		var east_low: float = ref[0] - WINDOW
		var east_high: float = ref[0] + WINDOW
		var north_low: float = ref[1] - WINDOW
		var north_high: float = ref[1] + WINDOW
		var count := 0
		var square_sum := 0.0
		for row in cloud_unique:
			var p: Array = row.position_enu_m
			if p[0] >= east_low and p[0] <= east_high and p[1] >= north_low and p[1] <= north_high:
				var error: float = p[2] - ref[2]
				square_sum += error * error
				count += 1
		plane_counts.append(count)
		if count > 0:
			worst = maxf(worst, sqrt(square_sum / count))
		else:
			missing_plane = true
		# The original relative estimates count distinct IDs per panel,
		# not the cloud-wide rounded measurement identity used by planes.
		var panel_ids := {}
		var height_sum := 0.0
		for row in in_office:
			var p: Array = row.position_enu_m
			if p[0] >= east_low and p[0] <= east_high and p[1] >= north_low and p[1] <= north_high:
				var id := int(row.id)
				if not panel_ids.has(id):
					panel_ids[id] = true
					height_sum += float(p[2])
		estimates.append(height_sum / panel_ids.size() if panel_ids.size() >= RELATIVE_MIN else null)
	var pairs := 0
	var pair_squares := 0.0
	for i in range(Avenue.CHECKS.size() - 1):
		if estimates[i] == null or estimates[i + 1] == null:
			break
		var expected: float = Avenue.CHECKS[i + 1][2] - Avenue.CHECKS[i][2]
		var difference: float = estimates[i + 1] - estimates[i] - expected
		pair_squares += difference * difference
		pairs += 1
	var relative: Variant = sqrt(pair_squares / pairs) if pairs == 2 else null
	return {"in_office": in_office.size() if office_count < 0 else office_count, "plane_counts": plane_counts,
		"absolute_status": "passed" if not missing_plane and worst <= ABSOLUTE_MAX + 1e-12 else "failed",
		"worst_plane_rmse_m": worst if not missing_plane else null,
		"relative_status": "insufficient_data" if relative == null else (
			"passed" if relative <= RELATIVE_MAX + 1e-12 else "failed"),
		"relative_rmse_m": relative, "relative_pair_count": pairs}


static func prepared_example(residuals: Array, extra: Array = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if residuals.size() != Avenue.CHECKS.size():
		return result
	for i in Avenue.CHECKS.size():
		var ref: Array = Avenue.CHECKS[i]
		for j in residuals[i].size():
			_append(result, [ref[0] - 0.4 + j * 0.2, ref[1], ref[2] + residuals[i][j]])
	for p: Array in extra:
		_append(result, p.duplicate())
	return result


static func _append(rows: Array[Dictionary], p: Array) -> void:
	var id := rows.size() + 1
	rows.append({"id": id, "time_s": 1.0 + id / 60.0, "number": 1, "position_enu_m": p})
