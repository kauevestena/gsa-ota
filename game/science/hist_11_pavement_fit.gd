extends RefCounted
## Fits one prepared Office station. The caller provides retained LiDAR in
## the original one-metre, full-width bin; centre-strip support stays separate.
const MIN_POINTS := 15
const MIN_DETERMINANT := 1.0e-8
const VERTICAL_NOISE_FLOOR_M := 0.004


static func observe(center: Array, explicit_gap: bool, rut_mm: Variant, points: Array) -> Dictionary:
	if explicit_gap or points.size() < MIN_POINTS or center.size() != 2 \
			or not _number(center[0]) or not _number(center[1]) or not _number(rut_mm):
		return {}
	# GDScript float is double precision; do not put full ENU into Vector3.
	var count := points.size()
	var e0 := 0.0
	var n0 := 0.0
	var z0 := 0.0
	for p: Variant in points:
		if not p is Array or p.size() != 3 or not _number(p[0]) or not _number(p[1]) or not _number(p[2]):
			return {}
		e0 += p[0]
		n0 += p[1]
		z0 += p[2]
	e0 /= count
	n0 /= count
	z0 /= count
	var ee := 0.0
	var nn := 0.0
	var en := 0.0
	var ez := 0.0
	var nz := 0.0
	for p: Array in points:
		var e := float(p[0]) - e0
		var n := float(p[1]) - n0
		var z := float(p[2]) - z0
		ee += e * e
		nn += n * n
		en += e * n
		ez += e * z
		nz += n * z
	var determinant := ee * nn - en * en
	if not is_finite(determinant) or determinant <= MIN_DETERMINANT:
		return {}
	var grade := (ez * nn - nz * en) / determinant
	var crossfall := (nz * ee - ez * en) / determinant
	var residual_sum := 0.0
	for p: Array in points:
		var residual := float(p[2]) - z0 - grade * (float(p[0]) - e0) - crossfall * (float(p[1]) - n0)
		residual_sum += residual * residual
	var variance := residual_sum / count
	var elevation := z0 + grade * (float(center[0]) - e0) + crossfall * (float(center[1]) - n0)
	var roughness := 1.2 + 100.0 * sqrt(maxf(0.0, variance - VERTICAL_NOISE_FLOOR_M * VERTICAL_NOISE_FLOOR_M))
	if not is_finite(elevation) or not is_finite(variance) or not is_finite(roughness):
		return {}
	return {"elevation_m": elevation, "grade_fraction": grade, "crossfall_fraction": crossfall,
		"fit_vertical_rmse_m": sqrt(variance), "rut_depth_mm": rut_mm,
		"simulated_iri_m_per_km": roughness, "lidar_count": count}


static func _number(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x)
