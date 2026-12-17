extends RefCounted
## Original HIST-10 range-only reference. Capture truth generates raw ranges;
## the independent Office solve receives only those ranges and the station.
const Geometry = preload("res://science/port_works_geometry.gd")
const FIELDS := ["origin", "east", "north", "up"]
const AXES := [4.0, -7.6, 4.0]

static func observe(position: PackedFloat64Array, heading: float, tick: int) -> Dictionary:
	var station := Geometry.nearest_station(position)
	if station < 0 or not is_finite(heading):
		return {}
	var anchor := Geometry.station_enu(station)
	var east := 0.8 * cos(heading)
	var north := 0.8 * sin(heading)
	return {"corridor": Geometry.AREA_ID, "station": station,
		"front": _ranges(position[0] + east, position[1] + north, position[2], anchor, tick, 0),
		"rear": _ranges(position[0] - east, position[1] - north, position[2], anchor, tick, 4)}


static func solve(observation: Dictionary, time_s: float) -> Dictionary:
	if observation.get("corridor") != Geometry.AREA_ID or observation.get("zupt_portal") != null or not is_finite(time_s):
		return {}
	var id: Variant = observation.get("station")
	if not (id is int or id is float) or not is_finite(float(id)) or id < 0 \
			or id >= Geometry.STATION_COUNT or float(id) != floorf(float(id)):
		return {}
	var anchor := Geometry.station_enu(int(id))
	var front := _locate(observation.get("front"), anchor)
	var rear := _locate(observation.get("rear"), anchor)
	if front.is_empty() or rear.is_empty():
		return {}
	var east := front[0] - rear[0]
	var north := front[1] - rear[1]
	var up := front[2] - rear[2]
	var length := sqrt(east * east + north * north + up * up)
	if length < 1.5 or length > 1.7:
		return {}
	var center := PackedFloat64Array([(front[0] + rear[0]) * 0.5,
		(front[1] + rear[1]) * 0.5, (front[2] + rear[2]) * 0.5])
	if not Geometry.is_survey_lane(center, 0.1):
		return {}
	return {"position_enu_m": center, "heading_rad": atan2(north, east), "time_s": time_s}


static func _ranges(e: float, n: float, u: float, anchor: PackedFloat64Array, tick: int, salt: int) -> Dictionary:
	var out := {}
	for i in 4:
		var de := e - (anchor[0] + (AXES[0] if i == 1 else 0.0))
		var dn := n - (anchor[1] + (AXES[1] if i == 2 else 0.0))
		var du := u - (anchor[2] + (AXES[2] if i == 3 else 0.0))
		out[FIELDS[i]] = sqrt(de * de + dn * dn + du * du) \
			+ 0.0015 * sin(tick * 0.37 + (salt + i) * 2.17)
	return out


static func _locate(record: Variant, anchor: PackedFloat64Array) -> PackedFloat64Array:
	if not record is Dictionary:
		return PackedFloat64Array()
	for field: String in FIELDS:
		var value: Variant = record.get(field)
		if not (value is int or value is float) or not is_finite(float(value)) or value <= 0.0 or value >= 25.0:
			return PackedFloat64Array()
	var r := float(record.origin)
	var result := PackedFloat64Array()
	for i in 3:
		var q := float(record[FIELDS[i + 1]])
		var axis: float = AXES[i]
		result.append(anchor[i] + (r * r - q * q + axis * axis) / (2.0 * axis))
	return result
