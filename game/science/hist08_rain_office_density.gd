extends RefCounted
## Original post-recipe Office geometry, not live capture or a delivery verdict.
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const CELL := 2.0
const EAST_CELLS := 150
const NORTH_CELLS := 2
const CELLS := EAST_CELLS * NORTH_CELLS
const AREA := CELLS * CELL * CELL
const CELL_POINTS := 20
const MIN_COVERAGE := 0.90
const MIN_DENSITY := 5.0
const EAST_KEY_ORIGIN := int(Avenue.WEST * 1e5) - 1
const NORTH_KEY_ORIGIN := int((Avenue.NORTH - Avenue.HALF_WIDTH) * 1e5) - 1
const UP_KEY_ORIGIN := int((Avenue.ROAD_UP - Avenue.OFFICE_UP_TOLERANCE) * 1e5) - 1
const BOUNDED_KEY := (Avenue.EAST - Avenue.WEST) * 1e5 < (1 << 25) - 4 \
	and 2.0 * Avenue.HALF_WIDTH * 1e5 < (1 << 19) - 4 \
	and 2.0 * Avenue.OFFICE_UP_TOLERANCE * 1e5 < (1 << 17) - 4


static func _round_even(value: float) -> int:
	var before := floori(value)
	var fraction := value - before
	return before + int(fraction > 0.5 or (fraction == 0.5 and before % 2 != 0))


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _valid(row: Dictionary) -> bool:
	var p: Variant = row.get("position_enu_m")
	var id: Variant = row.get("id")
	var time_s: Variant = row.get("time_s")
	var ordinal: Variant = row.get("number")
	return p is Array and p.size() == 3 and _finite_number(p[0]) and _finite_number(p[1]) \
		and _finite_number(p[2]) and _finite_number(id) and floorf(id) == id and absf(id) < 9007199254740992.0 \
		and _finite_number(time_s) and absf(time_s) * 1e9 < 9007199254740992.0 \
		and _finite_number(ordinal) and floorf(ordinal) == ordinal and ordinal >= 1 and ordinal <= 3


static func _measured_key(time_s: float, p: Array, number: int) -> Variant:
	# Preserve the exact banker's-rounding arithmetic without four
	# interpreted helper calls for every measured identity.
	var scaled_t := time_s * 1e9
	var scaled_x: float = p[0] * 1e5
	var scaled_y: float = p[1] * 1e5
	var scaled_z: float = p[2] * 1e5
	var t := floori(scaled_t)
	var x := floori(scaled_x)
	var y := floori(scaled_y)
	var z := floori(scaled_z)
	var ft := scaled_t - t
	var fx := scaled_x - x
	var fy := scaled_y - y
	var fz := scaled_z - z
	t += int(ft > 0.5 or (ft == 0.5 and t % 2 != 0))
	x += int(fx > 0.5 or (fx == 0.5 and x % 2 != 0))
	y += int(fy > 0.5 or (fy == 0.5 and y % 2 != 0))
	z += int(fz > 0.5 or (fz == 0.5 and z % 2 != 0))
	if not BOUNDED_KEY:
		return "%d:%d:%d:%d:%d" % [t, x, y, z, number]
	# The crop bounds each rebased coordinate; keep the rounded time
	# exact in two words and the three coordinates plus return in two.
	var spatial := (((x - EAST_KEY_ORIGIN) << 19) | (y - NORTH_KEY_ORIGIN)) << 19
	spatial |= ((z - UP_KEY_ORIGIN) << 2) | number
	return Vector4i(t & 0xffffffff, t >> 32, spatial & 0xffffffff, spatial >> 32)


static func review(points: Array) -> Dictionary:
	return _review(points, [], [], false)


static func _review_with_samples(points: Array) -> Dictionary:
	return _review_collect(points, false)


# The cumulative review has already validated each incoming record and
# asks the original filter for its *derived*, already cropped IDs. The
# raw/public path still checks records and office bounds normally.
static func _review_cropped_validated(points: Array) -> Dictionary:
	return _review_collect(points, true)


# Cumulative-only cropped path: preserve every density/identity row,
# collecting only possible easting candidates for the exact panel checks.
static func _review_cropped_panel_candidates_validated(points: Array) -> Dictionary:
	if not _three_checks:
		return _review_collect(points, true)
	var in_office: Array[Dictionary] = []
	var cloud_unique: Array[Dictionary] = []
	var report := _review_panels(points, in_office, cloud_unique)
	return {"density": report, "in_office": in_office, "cloud_unique": cloud_unique}


const PANEL_WINDOW := Avenue.CHECK_PANEL_HALF_WIDTH_M
const PANEL_FIRST_LOW := Avenue.CHECKS[0][0] - PANEL_WINDOW
const PANEL_FIRST_HIGH := Avenue.CHECKS[0][0] + PANEL_WINDOW
const PANEL_SECOND_LOW := Avenue.CHECKS[1][0] - PANEL_WINDOW
const PANEL_SECOND_HIGH := Avenue.CHECKS[1][0] + PANEL_WINDOW
const PANEL_THIRD_LOW := Avenue.CHECKS[2][0] - PANEL_WINDOW
const PANEL_THIRD_HIGH := Avenue.CHECKS[2][0] + PANEL_WINDOW
static var _three_checks := Avenue.CHECKS.size() == 3

# A bounded distribution hint changes only which exact collection path is
# faster. A cloud concentrated at the three checks does not need prefiltering.
static func _prefer_panel_candidates(points: Array) -> bool:
	if not _three_checks or points.size() < 128:
		return false
	var nearby := 0
	for k in 16:
		var i := mini(points.size() - 1, floori(float(k) * points.size() / 16.0))
		var x: float = points[i].position_enu_m[0]
		if (x >= PANEL_FIRST_LOW and x <= PANEL_FIRST_HIGH) \
				or (x >= PANEL_SECOND_LOW and x <= PANEL_SECOND_HIGH) \
				or (x >= PANEL_THIRD_LOW and x <= PANEL_THIRD_HIGH):
			nearby += 1
	return nearby < 12


static func _review_collect(points: Array, cropped_validated: bool) -> Dictionary:
	var in_office: Array[Dictionary] = []
	var cloud_unique: Array[Dictionary] = []
	var report := _review(points, in_office, cloud_unique, true, cropped_validated)
	return {} if report.is_empty() else {
		"density": report, "in_office": in_office, "cloud_unique": cloud_unique}


static func _review(points: Array, in_office: Array[Dictionary],
		cloud_unique: Array[Dictionary], collect_samples: bool, cropped_validated := false) -> Dictionary:
	var counts := PackedInt32Array()
	counts.resize(CELLS)
	var ids: Dictionary[int, bool] = {}
	var measured := {}
	var in_support := 0
	for row: Variant in points:
		if not cropped_validated and (not row is Dictionary or not _valid(row)):
			return {}
		var p: Array = row.position_enu_m
		if not cropped_validated and not Avenue.office_contains(p):
			continue
		in_support += 1
		if collect_samples:
			in_office.append(row)
		var id := int(row.id)
		if ids.has(id):
			continue
		ids[id] = true
		var key: Variant = _measured_key(row.time_s, p, int(row.number))
		if measured.has(key):
			continue
		measured[key] = true
		if collect_samples:
			cloud_unique.append(row)
		var east := mini(EAST_CELLS - 1, floori((p[0] - Avenue.WEST) / CELL))
		var north := mini(NORTH_CELLS - 1, floori((p[1] - Avenue.NORTH + Avenue.HALF_WIDTH) / CELL))
		counts[east * NORTH_CELLS + north] += 1
	return _density_report(counts, measured.size(), in_support)


# The original public/fallback loop stays unchanged. This hot path is
# admitted only with already validated and cropped rows from the cumulative review.
static func _review_panels(points: Array, in_office: Array[Dictionary],
		cloud_unique: Array[Dictionary]) -> Dictionary:
	var counts := PackedInt32Array()
	counts.resize(CELLS)
	var ids: Dictionary[int, bool] = {}
	var measured := {}
	var in_support := 0
	for row: Variant in points:
		var p: Array = row.position_enu_m
		in_support += 1
		var easting: float = p[0]
		var collect_row := ((easting >= PANEL_FIRST_LOW and easting <= PANEL_FIRST_HIGH) \
			or (easting >= PANEL_SECOND_LOW and easting <= PANEL_SECOND_HIGH) \
			or (easting >= PANEL_THIRD_LOW and easting <= PANEL_THIRD_HIGH))
		if collect_row:
			in_office.append(row)
		var id := int(row.id)
		if ids.has(id):
			continue
		ids[id] = true
		var key: Variant = _measured_key(row.time_s, p, int(row.number))
		if measured.has(key):
			continue
		measured[key] = true
		if collect_row:
			cloud_unique.append(row)
		var east := mini(EAST_CELLS - 1, floori((easting - Avenue.WEST) / CELL))
		var north := mini(NORTH_CELLS - 1, floori((p[1] - Avenue.NORTH + Avenue.HALF_WIDTH) / CELL))
		counts[east * NORTH_CELLS + north] += 1
	return _density_report(counts, measured.size(), in_support)


static func _density_report(counts: PackedInt32Array, unique: int, in_support: int) -> Dictionary:
	var occupied: Array = []
	var gaps: Array[int] = []
	var covered := 0
	for i in CELLS:
		var east := floori(float(i) / NORTH_CELLS)
		var count := counts[i]
		if count > 0:
			occupied.append([east, i % NORTH_CELLS, count])
		if count >= CELL_POINTS:
			covered += 1
		else:
			var start := floori(east * CELL / 25.0) * 25
			if gaps.is_empty() or gaps.back() != start:
				gaps.append(start)
	var coverage := float(covered) / CELLS
	var density := unique / AREA
	return {"in_support": in_support, "unique": unique, "covered": covered, "useful_cells": CELLS,
		"useful_area_m2": AREA, "coverage": coverage, "mean_density": density,
		"coverage_pass": unique > 0 and coverage + 1e-12 >= MIN_COVERAGE,
		"mean_density_pass": unique > 0 and density + 1e-12 >= MIN_DENSITY,
		"occupied_cells": occupied, "gap_section_starts_m": gaps}


static func prepared_example(cells: int, count_per_cell: int) -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	if cells < 0 or cells > CELLS or count_per_cell < 0 or count_per_cell > 24:
		return points
	for i in cells:
		for j in count_per_cell:
			var id := points.size() + 1
			points.append({"id": id, "time_s": 1.0 + id / 60.0, "number": 1, "position_enu_m": [
				Avenue.WEST + floori(float(i) / NORTH_CELLS) * CELL + 0.125 + (j % 6) * 0.25,
				Avenue.NORTH - Avenue.HALF_WIDTH + (i % NORTH_CELLS) * CELL + 0.125 + floori(j / 6.0) * 0.25,
				Avenue.ROAD_UP]})
	return points
