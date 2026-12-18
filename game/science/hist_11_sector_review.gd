extends RefCounted
## Prepared-evidence Office boundary. No sensor synthesis, custody, or settlement.
const SECTORS := [
	"final_sector_old_center", "final_sector_port",
	"final_sector_waterfront", "final_sector_serra",
]
const TITLES := ["Old Center", "Port", "Waterfront", "Serra"]


static func review(protected_batches: Array, quality: Array) -> Dictionary:
	# Only the caller's protected batches can count. Pending vehicle records
	# and unknown sector IDs have no path into this decision.
	var uploaded := {}
	for batch in protected_batches:
		if not batch is Dictionary:
			continue
		var id: Variant = batch.get("sector_id")
		var count: Variant = batch.get("lidar_slice_count")
		if id in SECTORS and (count is int or count is float) and is_finite(float(count)) \
				and float(count) > 0.0 and floorf(float(count)) == float(count):
			uploaded[id] = true
	var report_by_sector := {}
	var ambiguous := {}
	for current in quality:
		if not current is Dictionary:
			continue
		var id: Variant = current.get("id")
		if id not in SECTORS:
			continue
		if report_by_sector.has(id):
			ambiguous[id] = true
		else:
			report_by_sector[id] = current
	var uploaded_ids: Array[String] = []
	var passed_ids: Array[String] = []
	var rows: Array[Dictionary] = []
	for i in SECTORS.size():
		var id: String = SECTORS[i]
		var has_upload := uploaded.has(id)
		var qc: Dictionary = report_by_sector.get(id, {})
		var has_review := not qc.is_empty() and not ambiguous.has(id)
		var cloud_pass: Variant = qc.get("cloud_pass")
		var pavement_pass: Variant = qc.get("pavement_pass")
		has_review = has_review and cloud_pass is bool and pavement_pass is bool
		var reason := ""
		if not has_upload:
			reason = "missing_upload"
		elif not has_review:
			reason = "missing_review"
		elif not cloud_pass:
			reason = "cloud_review"
		elif not pavement_pass:
			reason = "pavement_review"
		if has_upload:
			uploaded_ids.append(id)
		if reason.is_empty():
			passed_ids.append(id)
		rows.append({"id": id, "title": TITLES[i], "reason": reason, "uploaded": has_upload,
			"cloud_pass": has_review and cloud_pass, "pavement_pass": has_review and pavement_pass})
	return {"passed": passed_ids.size() == SECTORS.size(), "uploaded_ids": uploaded_ids,
		"passed_ids": passed_ids, "sectors": rows}
