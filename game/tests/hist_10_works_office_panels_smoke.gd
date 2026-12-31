extends SceneTree

const Review := preload("res://science/port_works_office_panels.gd")
const DATA := "res://tests/fixtures/hist-10-works-office-panels/"
const CENTRES := [[500270.0,7401360.0,.04],[500320.0,7401410.0,.08],
	[500270.0,7401460.0,.12],[500220.0,7401410.0,.06]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://campaign/hist_10_works_height_inputs.json"))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA + "expected.json"))
	if not inputs is Dictionary or not expected is Dictionary or inputs.suite != expected.suite \
			or inputs.cases.size() != 6:
		_fail("Missing shared HIST-10 panel cases")
		return
	for row: Dictionary in inputs.cases:
		var points := _samples(row)
		var before := points.duplicate(true)
		var actual := Review.review(points)
		var want: Dictionary = expected.cases[row.id]
		for field: String in ["absolute", "relative", "relative_pair_count"]:
			if actual.get(field) != want[field]:
				_fail("HIST-10 panel review mismatched " + row.id + ": " + field)
				return
		if points != before or actual.plane_counts != want.plane_counts.map(func(n): return int(n)) or \
				(want.relative_rmse_m == null and actual.relative_rmse_m != null) or \
				(want.relative_rmse_m != null and (actual.relative_rmse_m == null \
				or absf(actual.relative_rmse_m - want.relative_rmse_m) > 1e-12)):
			_fail("HIST-10 panel rows or values mismatched " + row.id)
			return

	var points := _samples(inputs.cases[0])
	var offsets := [.25,-.25,.25,-.25,0.0]
	for i in offsets.size():
		points[i].up += offsets[i]
	var review := Review.review(points)
	if review.absolute != "failed" or review.relative != "passed":
		_fail("Opposing absolute residuals must not cancel in absolute RMSE")
		return
	points[0].east = CENTRES[0][0] + .8
	points[0].north = CENTRES[0][1] - .8
	points[0].up = 99.575 + .4
	if Review.review(points).plane_counts[0] != 5:
		_fail("Original panel bounds must be inclusive")
		return
	points[0].up += 1e-9
	if Review.review(points).plane_counts[0] != 4:
		_fail("Outside the original panel window must not enter the metrics")
		return
	points[0].up = INF
	if not Review.review(points).is_empty() or Review._round_even(-1.5) != -2 or Review._round_even(.5) != 0:
		_fail("Invalid coordinates must not enter review; preserve nearest even keys")
		return
	print("GSA_OTA_HIST10_OFFICE_PANELS_PASS six original panel cases")
	quit()


func _samples(row: Dictionary) -> Array:
	var points: Array = []
	for panel in CENTRES.size():
		var c: Array = CENTRES[panel]
		for epoch in 5:
			if panel == 2 and epoch == 4 and row.get("omit_north_last", false):
				continue
			var timestamp := 3 if panel == 2 and epoch == 4 and row.get("north_last_shares_key", false) else epoch
			points.append({"id":panel * 5 + epoch, "east":c[0], "north":c[1],
				"up":99.575 + c[2] + row.residuals_m[panel], "time_s":timestamp * .01, "return_number":1})
	return points


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
