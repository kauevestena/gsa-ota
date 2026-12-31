extends SceneTree

const Geometry = preload("res://science/port_works_geometry.gd")
const FIXTURES := "res://tests/fixtures/hist-10-works-geometry/"
# Fixtures copied byte-for-byte from gsa-spec 1c7573cab350d82a91e25497c2aaf70538a2f0d9.

func _initialize() -> void:
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + "inputs.json"))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + "expected.json"))
	if not inputs is Dictionary or not expected is Dictionary:
		_fail("HIST-10 worksite geometry fixtures are unreadable")
		return
	if inputs.suite != expected.suite or inputs.area_id != Geometry.AREA_ID or \
			inputs.cases.size() != 14 or expected.geometry.size() != 14 or \
			expected.station_count != Geometry.STATION_COUNT or expected.station_witnesses.size() != 8:
		_fail("HIST-10 worksite geometry fixture counts do not match")
		return
	var stations := {}
	for i in Geometry.STATION_COUNT:
		var station := Geometry.station_enu(i)
		var key := "%0.2f:%0.2f:%0.2f" % [station[0], station[1], station[2]]
		stations[key] = true
	if stations.size() != Geometry.STATION_COUNT:
		_fail("A worksite station was duplicated at a corner")
		return
	for key: String in expected.station_witnesses:
		var actual := Geometry.station_enu(key.to_int())
		if actual != PackedFloat64Array(expected.station_witnesses[key]):
			_fail("Worksite station mismatch: " + key)
			return
	for row: Dictionary in inputs.cases:
		var point := PackedFloat64Array(row.point_enu_m)
		var pad: Variant = Geometry.upload_pad_at(point)
		var actual := [Geometry.nearest_station(point), pad, \
			Geometry.is_survey_lane(point, row.get("lane_tolerance_m", 0.0))]
		var want: Array = expected.geometry[row.id]
		if actual[0] != int(want[0]) or actual[2] != want[2] or \
				(want[1] == null and pad != null) or (want[1] != null and pad != int(want[1])):
			_fail("%s: got %s, expected %s" % [row.id, actual, want])
			return
	if not Geometry.station_enu(-1).is_empty() or not Geometry.station_enu(40).is_empty() or \
			Geometry.nearest_station(PackedFloat64Array()) != -1 or \
			Geometry.is_survey_lane(PackedFloat64Array([INF, 7401360.0, 100.0])):
		_fail("Invalid geometry inputs must not resolve to a station or lane")
		return
	print("GSA_OTA_HIST10_WORKS_GEOMETRY_PASS 14")
	quit()


func _fail(detail: String) -> void:
	push_error(detail)
	quit(1)
