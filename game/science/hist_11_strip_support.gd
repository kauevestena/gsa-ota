extends RefCounted
## Prepared HIST-11 centre-strip station support, before wide fitting and
## corridor-level pavement QC. Inputs are relative metres and camera records.
const STRIP_HALF_M := 0.125
const LIDAR_EDGE_SLACK := 1.0e-6
const LENS_LIMIT := 0.20
const LENS_USE_SLACK := 1.0e-9
const MIN_JOINT_SUPPORT := 4


static func review(index: int, lidar: Array, camera: Array) -> Dictionary:
	if index < 0:
		return {}
	return _review(index, lidar, camera, false)


# Only the pavement replay's internal, freshly built station bins may
# skip the repeated chainage membership check. Direct callers continue
# to validate every row using the original public review above.
static func _review_validated_bins(index: int, lidar: Array, camera: Array) -> Dictionary:
	if index < 0:
		return {}
	return _review(index, lidar, camera, true)


static func _review(index: int, lidar: Array, camera: Array, in_station: bool) -> Dictionary:
	var points := 0
	var frames := 0
	var sum_rut := 0.0
	var obstructed := false
	var occluded := false
	for row: Variant in lidar:
		if (in_station or _in_station(index, row)) and row.get("synthetic_rain") == false \
				and _finite(row.get("offset_m")) and absf(row.offset_m) <= STRIP_HALF_M + LIDAR_EDGE_SLACK:
			points += 1
	for record: Variant in camera:
		if (not in_station and not _in_station(index, record)) or record.get("strip_index") != 0:
			continue
		var lens: Variant = record.get("lens_obstruction")
		var blocked: Variant = record.get("occluded")
		var rut: Variant = record.get("rut_mm")
		if not _finite(lens) or not blocked is bool or not _finite(rut):
			return {}
		# Original gap reasons inspect all matching frames with a strict
		# threshold; usability has its own slightly padded comparison.
		obstructed = obstructed or lens > LENS_LIMIT
		occluded = occluded or blocked
		if not blocked and lens <= LENS_LIMIT + LENS_USE_SLACK:
			frames += 1
			sum_rut += rut
			if not is_finite(sum_rut):
				return {}
	var result := {"section_chainage_m": index + 0.5, "lidar_count": points,
		"usable_camera_count": frames, "support_count": points + frames,
		"gap_reason": null, "rut_mm": null}
	if points == 0 or frames == 0 or points + frames < MIN_JOINT_SUPPORT:
		if obstructed:
			result.gap_reason = "pavement.gap.lens_obstructed"
		elif occluded:
			result.gap_reason = "pavement.gap.occluded"
		else:
			result.gap_reason = "pavement.gap.insufficient_samples"
	else:
		# The later station replay carries the original 3-decimal rounding.
		result.rut_mm = sum_rut / frames
	return result


static func _in_station(index: int, record: Variant) -> bool:
	if not record is Dictionary or not _finite(record.get("chainage_m")):
		return false
	return record.chainage_m >= index and record.chainage_m < index + 1


static func _finite(x: Variant) -> bool:
	return (x is float or x is int) and is_finite(x)
