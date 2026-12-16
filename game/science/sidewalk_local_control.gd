extends RefCounted
## Translation-only local camera adjustment, from original CityLocalControlAdjustment.
## Three distinct published controls support the fit. Withheld checks never enter.
## Calculations use scalar binary64, including E/N/U; Vector3 would round absolute ENU.
const Camera = preload("res://science/camera_kernel.gd")

static func _dot(a: Variant, b: Variant) -> float:
	return float(a[0]) * b[0] + float(a[1]) * b[1] + float(a[2]) * b[2]


static func _valid(value: Variant, size: int) -> bool:
	if not (value is Array or value is PackedFloat64Array) or value.size() != size:
		return false
	for component: Variant in value:
		if not (component is int or component is float) or not is_finite(float(component)):
			return false
	return true


static func fit(origin: Variant, axes: Array, calibration: Dictionary,
		observations: Array, published_controls: Dictionary) -> Dictionary:
	if not _valid(origin, 3) or axes.size() != 3:
		return {"reason": "invalid_pose"}
	for axis: Variant in axes:
		if not _valid(axis, 3) or absf(_dot(axis, axis) - 1.0) > 1e-8:
			return {"reason": "invalid_pose"}
	if maxf(absf(_dot(axes[0], axes[1])), maxf(absf(_dot(axes[0], axes[2])), absf(_dot(axes[1], axes[2])))) > 1e-8:
		return {"reason": "invalid_pose"}
	var first_cross := [axes[0][1] * axes[1][2] - axes[0][2] * axes[1][1],
		axes[0][2] * axes[1][0] - axes[0][0] * axes[1][2],
		axes[0][0] * axes[1][1] - axes[0][1] * axes[1][0]]
	if _dot(first_cross, axes[2]) < 1.0 - 1e-8:
		return {"reason": "invalid_pose"}
	var rows: Array[Array] = []
	var seen := {}
	var sum_x := 0.0
	var sum_y := 0.0
	for observation: Variant in observations:
		if not observation is Dictionary:
			continue
		var id: Variant = observation.get("id")
		if not id is String or not published_controls.has(id) or seen.has(id):
			continue
		var control: Variant = published_controls[id]
		seen[id] = true
		if not _valid(control, 3):
			return {"reason": "invalid_control"}
		var undistorted: Dictionary = Camera.ray(calibration, observation.get("pixel"))
		if not undistorted.has("direction") or undistorted.direction[2] <= 1e-6:
			continue
		var direction: Array = undistorted.direction
		var x: float = direction[0] / direction[2]
		var y: float = direction[1] / direction[2]
		var delta := [control[0] - origin[0], control[1] - origin[1], control[2] - origin[2]]
		rows.append([_dot(delta, axes[0]), _dot(delta, axes[1]), _dot(delta, axes[2]), x, y])
		sum_x += x
		sum_y += y
	if rows.size() < 3:
		return {"reason": "need_controls"}
	var mean_x := sum_x / rows.size()
	var mean_y := sum_y / rows.size()
	var num := 0.0
	var den := 0.0
	for row in rows:
		var dx: float = row[3] - mean_x
		var dy: float = row[4] - mean_y
		num += dx * (row[0] - row[3] * row[2]) + dy * (row[1] - row[4] * row[2])
		den += dx * dx + dy * dy
	if den < 0.0025:
		return {"reason": "weak_geometry"}
	var tz := -num / den
	var tx := 0.0
	var ty := 0.0
	for row in rows:
		tx += row[0] - row[3] * (row[2] - tz)
		ty += row[1] - row[4] * (row[2] - tz)
	tx /= rows.size()
	ty /= rows.size()
	var magnitude := sqrt(tx * tx + ty * ty + tz * tz)
	if not is_finite(magnitude) or magnitude > 3.0:
		return {"reason": "correction_limit"}
	for row in rows:
		var depth: float = row[2] - tz
		if depth <= 0.0 or absf((row[0] - tx) / depth - row[3]) * calibration.fx > 3.0 				or absf((row[1] - ty) / depth - row[4]) * calibration.fy > 3.0:
			return {"reason": "reprojection"}
	var corrected := PackedFloat64Array(origin)
	for i in 3:
		corrected[i] += axes[0][i] * tx + axes[1][i] * ty + axes[2][i] * tz
	return {"origin": corrected, "count": rows.size(), "correction_m": magnitude}
