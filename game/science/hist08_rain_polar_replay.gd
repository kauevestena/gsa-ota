extends RefCounted
## Project already recorded polar returns; no live capture, review credit, or storage.
const RangePose := preload("res://science/hist08_rain_ranges.gd")
const Recipe := preload("res://science/hist08_rain_filter.gd")
const PROFILES := ["lidar-bench", "lidar-l5", "lidar-l6"]


static func replay(slice: Dictionary, filtered: bool) -> Dictionary:
	var tick: Variant = slice.get("tick")
	if not _finite(tick) or tick != floorf(tick) or tick < 1 or tick >= 8796093022208:
		return {}
	var time_s := float(tick) / 60.0
	if not _finite(slice.get("time_s")) or absf(float(slice.time_s) - time_s) > 1e-14 \
			or slice.get("rack_calibrated") != true or not str(slice.get("profile_id")) in PROFILES:
		return {}
	var mount: Variant = slice.get("mount")
	if not mount is Dictionary or mount.get("time_offset_s") != 0 \
			or not _array(mount.get("lever_arm_body_m"), 3) or not _array(mount.get("sensor_to_body_xyzw"), 4):
		return {}
	var m: Array = mount.sensor_to_body_xyzw
	var norm := sqrt(m[0]*m[0] + m[1]*m[1] + m[2]*m[2] + m[3]*m[3])
	if not is_finite(norm) or norm <= 0.0:
		return {}
	var unit := PackedFloat64Array([m[0]/norm,m[1]/norm,m[2]/norm,m[3]/norm])
	var packet: Variant = slice.get("rain_ranges")
	var returns: Variant = slice.get("returns")
	if not packet is Dictionary or not returns is Array or returns.is_empty() or returns.size() > 256:
		return {}
	var pose := RangePose.solve(packet, time_s)
	if pose.is_empty():
		return {}
	var enu: PackedFloat64Array = pose.position_enu_m
	var heading: float = pose.heading_rad
	var cosine := cos(heading)
	var sine := sin(heading)
	var lever: Array = mount.lever_arm_body_m
	var points: Array[Dictionary] = []
	var recipe: Array[Dictionary] = []
	for i in returns.size():
		var r: Variant = returns[i]
		if not _measured(r):
			return {}
		var xy := float(r.range_m) * cos(r.elevation_rad)
		var body := _rotate(PackedFloat64Array([xy*cos(r.azimuth_rad), xy*sin(r.azimuth_rad),
			float(r.range_m)*sin(r.elevation_rad)]),unit)
		for axis in 3:
			body[axis] += float(lever[axis])
		var at := [enu[0] + cosine*body[0] - sine*body[1],
			enu[1] + sine*body[0] + cosine*body[1], enu[2] + body[2]]
		if not _array(at,3):
			return {}
		var sample_id: int = int(tick)*1024 + int(i)
		points.append({"id": sample_id, "position_enu_m": at, "time_s": time_s,
			"intensity": r.intensity, "number": int(r.number), "rain": r.rain})
		recipe.append({"id": str(sample_id), "position_enu_m": at, "intensity": r.intensity})
	return {"samples": points, "report": Recipe.review_original(recipe,filtered)}


static func _rotate(v: PackedFloat64Array, q: PackedFloat64Array) -> PackedFloat64Array:
	# Keep original ENU and sub-metre offsets in binary64 even when Godot
	# was built with float32 Vector3 and Quaternion types.
	var x := 2.0*(q[1]*v[2] - q[2]*v[1])
	var y := 2.0*(q[2]*v[0] - q[0]*v[2])
	var z := 2.0*(q[0]*v[1] - q[1]*v[0])
	return PackedFloat64Array([v[0] + q[3]*x + q[1]*z - q[2]*y,
		v[1] + q[3]*y + q[2]*x - q[0]*z, v[2] + q[3]*z + q[0]*y - q[1]*x])


static func _measured(v: Variant) -> bool:
	if not v is Dictionary or not v.get("rain") is bool:
		return false
	for key: String in ["azimuth_rad","elevation_rad","range_m","intensity","number","total"]:
		if not _finite(v.get(key)):
			return false
	return (v.range_m > 0 and v.intensity >= 0 and v.intensity <= 1
		and v.total == floorf(v.total) and v.total >= 1 and v.total <= 3
		and v.number == floorf(v.number) and v.number >= 1 and v.number <= v.total)


static func _array(v: Variant, count: int) -> bool:
	if not v is Array or v.size() != count:
		return false
	for a: Variant in v:
		if not _finite(a):
			return false
	return true


static func _finite(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))
