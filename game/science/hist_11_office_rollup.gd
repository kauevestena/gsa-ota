extends RefCounted
## Display summary for the already evaluated four sectors. Not acceptance.
const SECTORS := ["old_center", "port", "waterfront", "serra"]
const MINIMUM := ["lidar_coverage", "lidar_density_points_per_m2", "pavement_coverage"]
const STATUSES := ["passed", "failed", "insufficient_data"]


static func summarize(reports: Array, upload_failure: Variant, format_failure: Variant) -> Dictionary:
	var by_id: Dictionary = {}
	for report in reports:
		if not report is Dictionary or report.get("sector") not in SECTORS or by_id.has(report.sector):
			return {}
		if not report.get("cloud") is Array or not report.get("pavement") is Array \
				or not report.get("reasons") is Array or not report.get("areas") is Array:
			return {}
		by_id[report.sector] = report
	var selected: Dictionary = {}
	var order: Array[String] = []
	var reasons: Array = []
	var areas: Array = []
	for sector: String in SECTORS:
		if not by_id.has(sector):
			continue
		var report: Dictionary = by_id[sector]
		for group: Array in [report.cloud, report.pavement]:
			for row in group:
				if not row is Array or row.size() != 3 or not row[0] is String or row[1] not in STATUSES:
					return {}
				if row[2] != null and (typeof(row[2]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(row[2])):
					return {}
				var name: String = row[0]
				var item := [name, sector, row[1], row[2]]
				if not selected.has(name):
					order.append(name)
					selected[name] = item
				elif _prioritize(name, item, selected[name]):
					selected[name] = item
		for reason in report.reasons:
			if reason not in reasons:
				reasons.append(reason)
		areas.append_array(report.areas)
	for reason in [upload_failure, format_failure]:
		if reason != null and reason not in reasons:
			reasons.append(reason)
	var rows: Array = []
	for name: String in order:
		rows.append(selected[name])
	return {"metric_rows": rows, "reasons": reasons, "areas": areas}


static func _prioritize(name: String, candidate: Array, current: Array) -> bool:
	var candidate_passed: bool = candidate[2] == "passed"
	var current_passed: bool = current[2] == "passed"
	if candidate_passed != current_passed:
		return not candidate_passed
	if candidate[3] == null:
		return current[3] != null
	if current[3] == null or current[3] == candidate[3]:
		return false
	return candidate[3] < current[3] if name in MINIMUM else candidate[3] > current[3]
