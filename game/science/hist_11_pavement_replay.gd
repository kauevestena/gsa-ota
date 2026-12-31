extends RefCounted
## Office's prepared pavement path, before combining pavement with cloud QC.
const Strip := preload("res://science/hist_11_strip_support.gd")
const Fit := preload("res://science/hist_11_pavement_fit.gd")
const Quality := preload("res://science/hist_11_pavement_qc.gd")
const HALF_PROFILE_M := 1.25


static func review(sector: Dictionary, lidar: Array, cameras: Array) -> Dictionary:
	return _review(sector, lidar, cameras, true)


static func _review(sector: Dictionary, lidar: Array, cameras: Array, validated_bins: bool) -> Dictionary:
	var count := int(sector.section_count)
	var lidar_bins: Dictionary = {}
	var camera_bins: Dictionary = {}
	for row: Dictionary in lidar:
		_add_row(lidar_bins, row, count)
	for row: Dictionary in cameras:
		_add_row(camera_bins, row, count)
	var observations := {}
	var support_gaps := {}
	var rows: Array = []
	var references: Array = []
	for index in count:
		var id := "%s_strip_0_st_%03d" % [sector.id, index]
		var chainage := index + 0.5
		references.append({"section_id": id, "values": [sector.base_up_m, sector.crossfall, 0.0, 1.2]})
		var station_points: Array = lidar_bins.get(index, [])
		var station_cameras: Array = camera_bins.get(index, [])
		var support := Strip._review_validated_bins(index, station_points, station_cameras) if validated_bins else Strip.review(index, station_points, station_cameras)
		if support.is_empty():
			return {}
		if support.gap_reason != null:
			support_gaps[index] = support.gap_reason
			continue
		var wide: Array = []
		for p: Dictionary in station_points:
			if not p.synthetic_rain and absf(p.offset_m) <= HALF_PROFILE_M:
				wide.append([sector.start_east_m + p.chainage_m, sector.north_m + p.offset_m, p.up_m])
		var fit := Fit.observe([sector.start_east_m + chainage, sector.north_m], false,
			_round_rut(support.rut_mm), wide)
		if fit.is_empty():
			continue
		fit.erase("grade_fraction")
		fit.erase("fit_vertical_rmse_m")
		fit.section_id = id
		fit.chainage_m = chainage
		observations[index] = fit
		rows.append({"section_id": id, "point_count": fit.lidar_count, "values": [
			fit.elevation_m, fit.crossfall_fraction, fit.rut_depth_mm, fit.simulated_iri_m_per_km]})
	return {"observations": observations, "support_gaps": support_gaps, "quality": Quality.review(references, rows)}


static func _round_rut(value: float) -> float:
	# The original Math.Round(value, 3) rounds midpoint ties to even.
	var scaled := value * 1000.0
	var lower := floorf(scaled)
	if scaled - lower == 0.5:
		return (lower + fposmod(lower, 2.0)) / 1000.0
	return roundf(scaled) / 1000.0


static func _add_row(bins: Dictionary, row: Dictionary, count: int) -> void:
	var chainage: Variant = row.get("chainage_m")
	if (chainage is int or chainage is float) and is_finite(chainage) and chainage >= 0.0 and chainage < count:
		var key := int(chainage)
		if not bins.has(key):
			bins[key] = []
		bins[key].append(row)
