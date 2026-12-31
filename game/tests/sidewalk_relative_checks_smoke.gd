extends SceneTree

const Checks = preload("res://science/sidewalk_relative_checks.gd")
const FILE := "res://tests/fixtures/hist-03-relative-pairs/cases.json"


func _initialize() -> void:
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not fixture is Dictionary or fixture.relative_rmse_limit_m != Checks.LIMIT_M \
			or fixture.contract_id != "contract_hist_03" or fixture.cases.size() != 5:
		push_error("Missing shared HIST-03 relative-check witness set")
		quit(1)
		return
	for example: Dictionary in fixture.cases:
		var result := Checks.evaluate(fixture.reference_enu_m, example.measured_enu_m, fixture.pairs)
		var expected: Dictionary = example.expected
		var actual_value: Variant = result.relative_rmse_m
		var expected_value: Variant = expected.relative_rmse_m
		var correct: bool = actual_value == expected_value if expected_value == null else \
			actual_value is float and absf(actual_value - expected_value) <= 1e-12
		if result.state != expected.state or result.evaluated_pairs != expected.evaluated_pairs or not correct:
			push_error("Original relative checks differ for " + example.id)
			quit(1)
			return
	var malformed := Checks.evaluate({}, {}, [{"from": "a", "to": "b", "measure": "spatial_distance"}])
	if malformed.state != "invalid_pair":
		push_error("Do not silently use 3D length for horizontal width")
		quit(1)
		return
	print("GSA_OTA_HIST03_RELATIVE_PAIR_METRIC_PASS 5")
	quit()
