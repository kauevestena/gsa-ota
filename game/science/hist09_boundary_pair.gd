extends RefCounted
## Original Serra Office per-mark review on already reduced ENU occupations.
## GDScript floats stay double precision; do not round coordinates through Vector3.


# Original station-shots use radians from east and elevation from the horizon.
# Keep the addition in doubles. A rejected reading has no reduced coordinates.
static func reduce_shot(site_id: String, stations: Array, shot: Dictionary) -> Variant:
	var index: Variant = shot.get("station_index")
	var tick: Variant = shot.get("physics_tick")
	var time: Variant = shot.get("timestamp_s")
	var slope: Variant = shot.get("slope_m")
	var azimuth: Variant = shot.get("azimuth_rad")
	var elevation: Variant = shot.get("elevation_rad")
	if shot.get("monument_id") != site_id or (index != 0 and index != 1) \
			or not _finite_number(tick) or tick <= 0 or float(tick) != floorf(tick) \
			or not _finite_number(time) or time < 0 \
			or not _finite_number(slope) or slope <= 0 or slope > 30 \
			or not _finite_number(azimuth) or azimuth < -PI or azimuth > PI \
			or not _finite_number(elevation) or elevation < -PI / 2.0 or elevation > PI / 2.0:
		return null
	if int(index) >= stations.size() or not _finite_point(stations[int(index)]):
		return null
	var ground: Array = stations[int(index)]
	var horizontal := float(slope) * cos(float(elevation))
	return [ground[0] + horizontal * cos(float(azimuth)), ground[1] + horizontal * sin(float(azimuth)),
		ground[2] + 1.45 + float(slope) * sin(float(elevation))]


static func review_raw(site_id: String, published: Array, stations: Array, raw_shots: Array) -> Dictionary:
	var occupations: Array = []
	for raw: Variant in raw_shots:
		if not raw is Dictionary:
			continue
		var reduced: Variant = reduce_shot(site_id, stations, raw)
		if reduced != null:
			occupations.append({"station": "A" if raw.station_index == 0 else "B",
				"tick": raw.physics_tick, "point_enu_m": reduced})
	return review(published, occupations)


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
