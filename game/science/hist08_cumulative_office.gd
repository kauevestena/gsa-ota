extends RefCounted
## Prepared, read-only comparison. The caller supplies only georeferenced
## protected batches, in recorded order. The evaluator grants no custody.
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const Filter := preload("res://science/hist08_rain_filter.gd")
const Density := preload("res://science/hist08_rain_office_density.gd")
const Panels := preload("res://science/hist08_rain_office_panels.gd")
const PROTECTED := {
	"west": [0, 150, 0, true],
	"middle": [150, 225, 1, false],
	"east": [225, 300, 2, false],
}
const LIMIT := 7200


static func review(raw: Array, protected_batches: int, filtered: bool) -> Dictionary:
	if raw.size() > LIMIT or protected_batches < 0 or protected_batches > 256:
		return {}
	if protected_batches == 0:
		return {"witness": [0, null, 0, null, null, false, "city.office.requires_lidar"],
			"retained_ids": [], "derived_ids": []} if raw.is_empty() else {}
	var filter_rows: Array = []
	for row: Variant in raw:
		if not row is Dictionary or not Density._valid(row):
			return {}
		var intensity: Variant = row.get("intensity")
		if not Density._finite_number(intensity) or intensity < 0.0 or intensity > 1.0:
			return {}
		# The recipe needs unique scratch IDs, independent of scientific
		# duplicate handling in the two downstream metrics.
		var key := str(filter_rows.size())
		filter_rows.append({"id": key, "position_enu_m": row.position_enu_m, "intensity": intensity})
	var recipe := Filter.review_original(filter_rows, filtered)
	if recipe.is_empty():
		return {}
	var kept: Array = []
	var retained_ids: Array = []
	var derived_ids: Array = []
	for key: String in recipe.retained_ids:
		retained_ids.append(int(raw[int(key)].id))
	for key: String in recipe.derived_ids:
		kept.append(raw[int(key)])
		derived_ids.append(int(raw[int(key)].id))
	# Both calculations use the same cloud-wide identity, but relative
	# elevations need every cropped row (including repeated sample keys).
	var derived := Density._review_cropped_validated(kept)
	if derived.is_empty():
		return {}
	var density: Dictionary = derived.density
	var panels := Panels._compare(derived.in_office, derived.cloud_unique)
	var geometry: bool = density.coverage_pass and density.mean_density_pass \
		and panels.absolute_status == "passed" and panels.relative_status == "passed"
	var eligible: bool = filtered and not raw.is_empty() and geometry
	var outcome := "settlement_eligible" if eligible else (
		"city.rain_survey.cloud_rework" if filtered else "city.rain_survey.apply_filter")
	return {"witness": [raw.size(), recipe.removed_by_recipe, kept.size(), density.covered,
		geometry, eligible, outcome], "retained_ids": retained_ids, "derived_ids": derived_ids}


static func prepared(names: Array) -> Array:
	var rows := []
	for name: String in names:
		var batch: Array = PROTECTED[name]
		for cell in range(batch[0], batch[1]):
			for hit in 20:
				_append(rows, [Avenue.WEST + floori(float(cell) / 2) * 2 + 0.125 + (hit % 6) * 0.25,
					Avenue.NORTH - Avenue.HALF_WIDTH + (cell % 2) * 2 + 0.125 + floori(hit / 6.0) * 0.25,
					Avenue.ROAD_UP])
		var ref: Array = Avenue.CHECKS[batch[2]]
		for offset: float in [-0.30, -0.15, 0.0, 0.15, 0.30]:
			_append(rows, [ref[0] + offset, ref[1], ref[2]])
		if batch[3]:
			_append(rows, [Avenue.WEST + 100, Avenue.NORTH, Avenue.ROAD_UP + 1.8])
	return rows


static func _append(rows: Array, p: Array) -> void:
	var id := rows.size() + 1
	rows.append({"id": id, "time_s": 1.0 + id / 60.0, "number": 1,
		"intensity": 0.75, "position_enu_m": p})
