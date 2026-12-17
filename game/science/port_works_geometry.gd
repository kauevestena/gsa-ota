extends RefCounted
## Original HIST-10 numerical reference; not a placement for the OTA level.
## Keep absolute ENU in binary64 until subtracting a local map origin.

const AREA_ID := "port_clandestine_perimeter"
const WEST_E := 500220.0
const EAST_E := 500320.0
const SOUTH_N := 7401360.0
const NORTH_N := 7401460.0
const ROAD_UP := 100.0
const SIDE_M := 100.0
const STATIONS_PER_SIDE := 10
const STATION_COUNT := 4 * STATIONS_PER_SIDE
const STATION_UP := 0.28
const PAD_RADIUS := 5.0
const DRIVE_HALF_WIDTH := 3.0

static func station_enu(index: int) -> PackedFloat64Array:
	if index < 0 or index >= STATION_COUNT:
		return PackedFloat64Array()
	var distance := float(index % STATIONS_PER_SIDE) * SIDE_M / STATIONS_PER_SIDE
	var up := ROAD_UP + STATION_UP
	if index < STATIONS_PER_SIDE:
		return PackedFloat64Array([WEST_E + distance, SOUTH_N, up])
	if index < 2 * STATIONS_PER_SIDE:
		return PackedFloat64Array([EAST_E, SOUTH_N + distance, up])
	if index < 3 * STATIONS_PER_SIDE:
		return PackedFloat64Array([EAST_E - distance, NORTH_N, up])
	return PackedFloat64Array([WEST_E, NORTH_N - distance, up])


static func nearest_station(point: PackedFloat64Array) -> int:
	if not _valid(point):
		return -1
	var nearest := 0
	var nearest_squared := INF
	for i in STATION_COUNT:
		var target := station_enu(i)
		var distance := _distance_squared(point, target[0], target[1], target[2])
		# A strictly closer station replaces the first; exact ties keep it.
		if distance < nearest_squared:
			nearest = i
			nearest_squared = distance
	return nearest


static func upload_pad_at(point: PackedFloat64Array) -> Variant:
	if not _valid(point):
		return null
	if _distance_squared(point, EAST_E + 7.0, SOUTH_N, ROAD_UP) <= PAD_RADIUS * PAD_RADIUS:
		return 0
	if _distance_squared(point, WEST_E - 7.0, NORTH_N, ROAD_UP) <= PAD_RADIUS * PAD_RADIUS:
		return 1
	return null


static func is_survey_lane(point: PackedFloat64Array, tolerance := 0.0) -> bool:
	if not _valid(point) or not is_finite(tolerance) or tolerance < 0.0:
		return false
	var width := DRIVE_HALF_WIDTH + tolerance
	var e := point[0]
	var n := point[1]
	var u := point[2]
	if u < 98.0 - tolerance or u > 103.0 + tolerance or e < WEST_E - width \
			or e > EAST_E + width or n < SOUTH_N - width or n > NORTH_N + width:
		return false
	return minf(minf(absf(e - WEST_E), absf(e - EAST_E)), \
		minf(absf(n - SOUTH_N), absf(n - NORTH_N))) <= width


static func _valid(point: PackedFloat64Array) -> bool:
	return point.size() == 3 and is_finite(point[0]) and is_finite(point[1]) and is_finite(point[2])


static func _distance_squared(point: PackedFloat64Array, e: float, n: float, u: float) -> float:
	var de := point[0] - e
	var dn := point[1] - n
	var du := point[2] - u
	return de * de + dn * dn + du * du
