extends RefCounted
## Original Serra Office per-mark review on already reduced ENU occupations.
## GDScript floats stay double precision; do not round coordinates through Vector3.


static func review(published: Array, occupations: Array) -> Dictionary:
	if not _finite_point(published):
		return {}
	var latest := {}
	for observation: Variant in occupations:
		if not (observation is Dictionary):
			return {}
		var station: Variant = observation.get("station")
		var tick: Variant = observation.get("tick")
		if (station != "A" and station != "B") or not _finite_number(tick) \
				or tick <= 0 or float(tick) != floorf(tick) or not _finite_point(observation.get("point_enu_m")):
			return {}
		if not latest.has(station) or tick > latest[station]["tick"]:
			latest[station] = observation
	var a: Dictionary = latest.get("A", {})
	var b: Dictionary = latest.get("B", {})
	var output := {"station_ticks": [a.get("tick"), b.get("tick")], "mean_enu_m": null,
		"repeat_3d_m": null, "horizontal_offset_m": null, "resolved": false, "displaced": false}
	if a.is_empty() or b.is_empty():
		return output
	var mean: Array[float] = []
	var repeat_squared := 0.0
	var horizontal_squared := 0.0
	for axis in 3:
		var av: float = a["point_enu_m"][axis]
		var bv: float = b["point_enu_m"][axis]
		var average := (av + bv) * 0.5
		mean.append(average)
		var difference := av - bv
		repeat_squared += difference * difference
		if axis < 2:
			var offset: float = average - published[axis]
			horizontal_squared += offset * offset
	var repeat_distance := sqrt(repeat_squared)
	var horizontal_distance := sqrt(horizontal_squared)
	if not _finite_point(mean) or not is_finite(repeat_distance) or not is_finite(horizontal_distance):
		return {}
	output["mean_enu_m"] = mean
	output["repeat_3d_m"] = repeat_distance
	output["horizontal_offset_m"] = horizontal_distance
	output["resolved"] = repeat_distance <= 0.08
	output["displaced"] = output["resolved"] and horizontal_distance >= 1.5
	return output


static func _finite_point(value: Variant) -> bool:
	if not (value is Array and value.size() == 3):
		return false
	for axis in 3:
		if not _finite_number(value[axis]):
			return false
	return true


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
